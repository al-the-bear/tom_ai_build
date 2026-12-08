// D4rt Bridge - Generated file, do not edit
// Sources: 36 files
// Generated: 2026-12-08T13:04:23.666782 by tom_d4rt_generator 1.72.0

// ignore_for_file: unused_import, deprecated_member_use, prefer_function_declarations_over_variables, implementation_imports, sort_child_properties_last, non_constant_identifier_names, avoid_function_literals_in_foreach_calls, invalid_use_of_protected_member, unnecessary_non_null_assertion, invalid_use_of_visible_for_testing_member, unnecessary_cast, unused_local_variable, no_leading_underscores_for_local_identifiers, prefer_is_empty, unnecessary_question_mark, unreachable_switch_case, unintended_html_in_doc_comment, empty_constructor_bodies, prefer_const_constructors_in_immutables, prefer_final_fields, unused_field, must_call_super, no_logic_in_create_state, use_key_in_widget_constructors, annotate_overrides, non_const_argument_for_const_parameter, unnecessary_import

import 'package:tom_d4rt/d4rt.dart';
import 'package:tom_d4rt/tom_d4rt.dart';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_1;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_2;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_3;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_4;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_5;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_6;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_7;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_8;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_9;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_10;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_11;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_12;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_13;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_14;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_15;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_16;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_17;
import 'package:tom_som_dart_runtime/src/spec_links_validator.dart'
    as $tom_som_dart_runtime_18;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_19;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_20;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_21;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_22;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_23;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_24;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_25;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_26;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_27;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_28;
import 'package:tom_som_dart_runtime/src/spec_review_annotations.dart'
    as $tom_som_dart_runtime_29;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_30;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_31;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_32;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_33;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_34;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_35;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    as $tom_som_dart_runtime_36;

/// Bridge class for som_runtime module.
class SomRuntimeBridge {
  /// Returns all bridge class definitions.
  ///
  /// Eager — building every class. Prefer [bridgeClassThunks] +
  /// [bridgeClassTypes] for lazy registration (Step #17); this remains
  /// for diagnostics and callers that need the full list.
  static List<BridgedClass> bridgeClasses() {
    return [
      _createDocSpecsViolationBridge(),
      _createDocSpecsSectionBridge(),
      _createDocSpecsDocumentBridge(),
      _createDocSpecsPatternCheckBridge(),
      _createDocSpecsSubsectionRuleBridge(),
      _createDocSpecsSectionTypeBridge(),
      _createDocSpecsFormFieldBridge(),
      _createDocSpecsFormTypeBridge(),
      _createDocSpecsDocumentSectionBridge(),
      _createDocSpecsSchemaBridge(),
      _createDocSpecsValidatorBridge(),
      _createSpecAnswerEntryBridge(),
      _createSpecAnswerCountsBridge(),
      _createSpecAnswerExtractBridge(),
      _createSpecAnswerRenderOptionsBridge(),
      _createSpecParagraphBridge(),
      _createSpecQuestionOptionBridge(),
      _createSpecMarkVoteBridge(),
      _createSpecIndividualAnswerBridge(),
      _createSpecConflictAlternativeBridge(),
      _createSpecReviewAnnotationBridge(),
      _createSpecReviewAnnotationCountsBridge(),
      _createSpecQuestionDraftBridge(),
      _createSpecMarkEntryBridge(),
      _createSpecMarkOutcomeBridge(),
      _createSpecMarkIssueBridge(),
      _createSpecConflictOutcomeBridge(),
      _createSpecMarkReportBridge(),
      _createSpecReviewAnnotationErrorBridge(),
      _createSpecReviewAnnotationsBridge(),
      _createSpecMarkedChangeBridge(),
      _createSpecReviewMemberBridge(),
      _createSpecReviewedCopyBridge(),
      _createSpecReviewMergeOptionsBridge(),
      _createSpecReviewMergeErrorBridge(),
      _createSpecMergeReviewerBridge(),
      _createSpecMergeConflictBridge(),
      _createSpecMergeVotesBridge(),
      _createSpecMergeUnanimousBridge(),
      _createSpecMergeAnswersBridge(),
      _createSpecMergeCommentBridge(),
      _createSpecMergeAdditionBridge(),
      _createSpecMergeGuestQuestionBridge(),
      _createSpecMergeRevisionBridge(),
      _createSpecReviewMergeReportBridge(),
      _createSpecReviewMergeResultBridge(),
      _createSpecChipBridge(),
      _createSpecRowExtrasBridge(),
      _createCodeSpecsRoutingBridge(),
      _createCodeSpecsExtractEntryBridge(),
      _createCodeSpecsSliceBridge(),
      _createCodeSpecsStepBridge(),
      _createCodeSpecsFieldRefBridge(),
      _createCodeSpecsRequiredArgumentBridge(),
      _createCodeSpecsCarrierBridge(),
      _createCodeSpecsAreaBridge(),
      _createCodeSpecsAreaCatalogBridge(),
      _createCodeSpecsExtractBridge(),
      _createCodeSpecsExtractErrorBridge(),
      _createCodeSpecsExtractorBridge(),
      _createSpecGenerationUnitMappingBridge(),
      _createSpecGenerationUnitBridge(),
      _createSpecImpactRowBridge(),
      _createSpecImpactRootWalkBridge(),
      _createSpecImpactFolderBridge(),
      _createSpecImpactLevelDocumentBridge(),
      _createSpecImpactLevelBridge(),
      _createCodeSpecsGateFindingBridge(),
      _createCodeSpecsGateCheckResultBridge(),
      _createCodeSpecsGateReportBridge(),
      _createCodeSpecsGateBridge(),
      _createCodeSpecsRecordErrorBridge(),
      _createCodeSpecsGateGapBridge(),
      _createCodeSpecsGateEntryBridge(),
      _createCodeSpecsGateRecordBridge(),
      _createCodeSpecsExcludedAreaBridge(),
      _createCodeSpecsExtractSetBridge(),
      _createSomNodeBridge(),
      _createSomScalarBridge(),
      _createSomListBridge(),
      _createSomVersionExceptionBridge(),
      _createSpecDocumentBridge(),
      _createSpecListItemMoveBridge(),
      _createSpecDocumentStateBridge(),
      _createSpecAssemblyOverlapBridge(),
      _createSpecDocumentAssemblyBridge(),
      _createSpecMarkdownRejectionBridge(),
      _createSpecMarkdownResultBridge(),
      _createSpecMarkdownImportBridge(),
      _createSpecDocumentMarkdownBridge(),
      _createMarkdownFenceTrackerBridge(),
      _createSpecMarkdownRenditionBridge(),
      _createSpecSetRenditionMemberBridge(),
      _createSpecDocumentSetErrorBridge(),
      _createSpecSyncPairBridge(),
      _createSpecDocumentSetBridge(),
      _createSpecSyncPlaceBridge(),
      _createSpecSyncFindingBridge(),
      _createSpecSyncReportBridge(),
      _createSpecRenameErrorBridge(),
      _createSpecRenameChangeBridge(),
      _createSpecBackfillErrorBridge(),
      _createSpecBackfillChangeBridge(),
      _createSpecBackfillLeftBridge(),
      _createSpecBackfillResultBridge(),
      _createSpecPrefillErrorBridge(),
      _createSpecPrefillResultBridge(),
      _createSpecStripUsageErrorBridge(),
      _createSpecStripOptionsBridge(),
      _createSpecReadableSourceBridge(),
      _createSpecReadableHeaderBridge(),
      _createSpecStripPieceBridge(),
      _createSpecAppendixEntryBridge(),
      _createSpecStripTextResultBridge(),
      _createSpecStripValueRefBridge(),
      _createSpecStrippedValueBridge(),
      _createSpecStripKeptBridge(),
      _createSpecStripFindingBridge(),
      _createSpecStripResultBridge(),
      _createSpecDocumentStripBridge(),
      _createSpecStripMergePlacedBridge(),
      _createSpecStripMergeConflictBridge(),
      _createSpecStripValueMergeBridge(),
      _createSpecStripMergedValueBridge(),
      _createSpecStripMergeRefusalBridge(),
      _createSpecStripMergeResultBridge(),
      _createSpecStripMergeBridge(),
      _createSpecYamlFormatExceptionBridge(),
      _createSpecYamlContentsBridge(),
      _createSpecDocumentYamlBridge(),
      _createSpecEditorBridge(),
      _createSomContentTypeMetaBridge(),
      _createSomFormFieldMetaBridge(),
      _createSomFormMetaBridge(),
      _createSomDocMetaBridge(),
      _createSomMetaExtraBridge(),
      _createSomMetaNodeBridge(),
      _createSomMetaTreeBridge(),
      _createSomMetaRefBridge(),
      _createSomListMetaRefBridge(),
      _createSpecAnnotationBridge(),
      _createFormFieldSpecBridge(),
      _createKindLinkBridge(),
      _createNoArtifactLinkBridge(),
      _createSpecListRelationBridge(),
      _createSpecSyncBridge(),
      _createSpecSummaryOfBridge(),
      _createSpecDerivationBridge(),
      _createSpecInverseOfBridge(),
      _createSpecExtractsLinksBridge(),
      _createSpecSameAsBridge(),
      _createStandardReferencesBridge(),
      _createSpecFieldBridge(),
      _createOneOfGroupBridge(),
      _createSpecClassBridge(),
      _createSpecRootBridge(),
      _createSpecModelStampCheckBridge(),
      _createSpecModelBridge(),
      _createAnnotatedSpecNodeBridge(),
      _createNotationElementBridge(),
      _createNotationFindingBridge(),
      _createNotationScanBridge(),
      _createSpecCreationErrorBridge(),
      _createSpecNodeCreatorBridge(),
      _createSpecDeriveChangeBridge(),
      _createSpecDeriveResultBridge(),
      _createSpecPlaceExceptionBridge(),
      _createSpecPlaceBridge(),
      _createSpecPlaceResolutionBridge(),
      _createSpecPlaceFilterBridge(),
      _createSpecSameAsBindingBridge(),
      _createSpecSectionPositionBridge(),
      _createSpecNodeProjectionBridge(),
      _createSpecQueryMatchBridge(),
      _createSpecQueryBridge(),
      _createSpecQueryEngineBridge(),
      _createSpecQueryCursorBridge(),
      _createSpecSectionIdCollisionBridge(),
      _createSpecResolutionBridge(),
      _createSpecReflectionBridge(),
      _createSpecSerializationOrderBridge(),
      _createSpecMatchSpanBridge(),
      _createSomPatternErrorBridge(),
      _createSomTextPatternBridge(),
      _createSpecValidationErrorBridge(),
      _createSpecDeprecatedFieldBridge(),
    ];
  }

  /// Returns deferred factory thunks keyed by class name.
  ///
  /// Each thunk builds one class's [BridgedClass] on demand. Plugs into
  /// the interpreter's lazy registry via [registerBridges] (Step #17).
  static Map<String, BridgedClass Function()> bridgeClassThunks() {
    return {
      'DocSpecsViolation': _createDocSpecsViolationBridge,
      'DocSpecsSection': _createDocSpecsSectionBridge,
      'DocSpecsDocument': _createDocSpecsDocumentBridge,
      'DocSpecsPatternCheck': _createDocSpecsPatternCheckBridge,
      'DocSpecsSubsectionRule': _createDocSpecsSubsectionRuleBridge,
      'DocSpecsSectionType': _createDocSpecsSectionTypeBridge,
      'DocSpecsFormField': _createDocSpecsFormFieldBridge,
      'DocSpecsFormType': _createDocSpecsFormTypeBridge,
      'DocSpecsDocumentSection': _createDocSpecsDocumentSectionBridge,
      'DocSpecsSchema': _createDocSpecsSchemaBridge,
      'DocSpecsValidator': _createDocSpecsValidatorBridge,
      'SpecAnswerEntry': _createSpecAnswerEntryBridge,
      'SpecAnswerCounts': _createSpecAnswerCountsBridge,
      'SpecAnswerExtract': _createSpecAnswerExtractBridge,
      'SpecAnswerRenderOptions': _createSpecAnswerRenderOptionsBridge,
      'SpecParagraph': _createSpecParagraphBridge,
      'SpecQuestionOption': _createSpecQuestionOptionBridge,
      'SpecMarkVote': _createSpecMarkVoteBridge,
      'SpecIndividualAnswer': _createSpecIndividualAnswerBridge,
      'SpecConflictAlternative': _createSpecConflictAlternativeBridge,
      'SpecReviewAnnotation': _createSpecReviewAnnotationBridge,
      'SpecReviewAnnotationCounts': _createSpecReviewAnnotationCountsBridge,
      'SpecQuestionDraft': _createSpecQuestionDraftBridge,
      'SpecMarkEntry': _createSpecMarkEntryBridge,
      'SpecMarkOutcome': _createSpecMarkOutcomeBridge,
      'SpecMarkIssue': _createSpecMarkIssueBridge,
      'SpecConflictOutcome': _createSpecConflictOutcomeBridge,
      'SpecMarkReport': _createSpecMarkReportBridge,
      'SpecReviewAnnotationError': _createSpecReviewAnnotationErrorBridge,
      'SpecReviewAnnotations': _createSpecReviewAnnotationsBridge,
      'SpecMarkedChange': _createSpecMarkedChangeBridge,
      'SpecReviewMember': _createSpecReviewMemberBridge,
      'SpecReviewedCopy': _createSpecReviewedCopyBridge,
      'SpecReviewMergeOptions': _createSpecReviewMergeOptionsBridge,
      'SpecReviewMergeError': _createSpecReviewMergeErrorBridge,
      'SpecMergeReviewer': _createSpecMergeReviewerBridge,
      'SpecMergeConflict': _createSpecMergeConflictBridge,
      'SpecMergeVotes': _createSpecMergeVotesBridge,
      'SpecMergeUnanimous': _createSpecMergeUnanimousBridge,
      'SpecMergeAnswers': _createSpecMergeAnswersBridge,
      'SpecMergeComment': _createSpecMergeCommentBridge,
      'SpecMergeAddition': _createSpecMergeAdditionBridge,
      'SpecMergeGuestQuestion': _createSpecMergeGuestQuestionBridge,
      'SpecMergeRevision': _createSpecMergeRevisionBridge,
      'SpecReviewMergeReport': _createSpecReviewMergeReportBridge,
      'SpecReviewMergeResult': _createSpecReviewMergeResultBridge,
      'SpecChip': _createSpecChipBridge,
      'SpecRowExtras': _createSpecRowExtrasBridge,
      'CodeSpecsRouting': _createCodeSpecsRoutingBridge,
      'CodeSpecsExtractEntry': _createCodeSpecsExtractEntryBridge,
      'CodeSpecsSlice': _createCodeSpecsSliceBridge,
      'CodeSpecsStep': _createCodeSpecsStepBridge,
      'CodeSpecsFieldRef': _createCodeSpecsFieldRefBridge,
      'CodeSpecsRequiredArgument': _createCodeSpecsRequiredArgumentBridge,
      'CodeSpecsCarrier': _createCodeSpecsCarrierBridge,
      'CodeSpecsArea': _createCodeSpecsAreaBridge,
      'CodeSpecsAreaCatalog': _createCodeSpecsAreaCatalogBridge,
      'CodeSpecsExtract': _createCodeSpecsExtractBridge,
      'CodeSpecsExtractError': _createCodeSpecsExtractErrorBridge,
      'CodeSpecsExtractor': _createCodeSpecsExtractorBridge,
      'SpecGenerationUnitMapping': _createSpecGenerationUnitMappingBridge,
      'SpecGenerationUnit': _createSpecGenerationUnitBridge,
      'SpecImpactRow': _createSpecImpactRowBridge,
      'SpecImpactRootWalk': _createSpecImpactRootWalkBridge,
      'SpecImpactFolder': _createSpecImpactFolderBridge,
      'SpecImpactLevelDocument': _createSpecImpactLevelDocumentBridge,
      'SpecImpactLevel': _createSpecImpactLevelBridge,
      'CodeSpecsGateFinding': _createCodeSpecsGateFindingBridge,
      'CodeSpecsGateCheckResult': _createCodeSpecsGateCheckResultBridge,
      'CodeSpecsGateReport': _createCodeSpecsGateReportBridge,
      'CodeSpecsGate': _createCodeSpecsGateBridge,
      'CodeSpecsRecordError': _createCodeSpecsRecordErrorBridge,
      'CodeSpecsGateGap': _createCodeSpecsGateGapBridge,
      'CodeSpecsGateEntry': _createCodeSpecsGateEntryBridge,
      'CodeSpecsGateRecord': _createCodeSpecsGateRecordBridge,
      'CodeSpecsExcludedArea': _createCodeSpecsExcludedAreaBridge,
      'CodeSpecsExtractSet': _createCodeSpecsExtractSetBridge,
      'SomNode': _createSomNodeBridge,
      'SomScalar': _createSomScalarBridge,
      'SomList': _createSomListBridge,
      'SomVersionException': _createSomVersionExceptionBridge,
      'SpecDocument': _createSpecDocumentBridge,
      'SpecListItemMove': _createSpecListItemMoveBridge,
      'SpecDocumentState': _createSpecDocumentStateBridge,
      'SpecAssemblyOverlap': _createSpecAssemblyOverlapBridge,
      'SpecDocumentAssembly': _createSpecDocumentAssemblyBridge,
      'SpecMarkdownRejection': _createSpecMarkdownRejectionBridge,
      'SpecMarkdownResult': _createSpecMarkdownResultBridge,
      'SpecMarkdownImport': _createSpecMarkdownImportBridge,
      'SpecDocumentMarkdown': _createSpecDocumentMarkdownBridge,
      'MarkdownFenceTracker': _createMarkdownFenceTrackerBridge,
      'SpecMarkdownRendition': _createSpecMarkdownRenditionBridge,
      'SpecSetRenditionMember': _createSpecSetRenditionMemberBridge,
      'SpecDocumentSetError': _createSpecDocumentSetErrorBridge,
      'SpecSyncPair': _createSpecSyncPairBridge,
      'SpecDocumentSet': _createSpecDocumentSetBridge,
      'SpecSyncPlace': _createSpecSyncPlaceBridge,
      'SpecSyncFinding': _createSpecSyncFindingBridge,
      'SpecSyncReport': _createSpecSyncReportBridge,
      'SpecRenameError': _createSpecRenameErrorBridge,
      'SpecRenameChange': _createSpecRenameChangeBridge,
      'SpecBackfillError': _createSpecBackfillErrorBridge,
      'SpecBackfillChange': _createSpecBackfillChangeBridge,
      'SpecBackfillLeft': _createSpecBackfillLeftBridge,
      'SpecBackfillResult': _createSpecBackfillResultBridge,
      'SpecPrefillError': _createSpecPrefillErrorBridge,
      'SpecPrefillResult': _createSpecPrefillResultBridge,
      'SpecStripUsageError': _createSpecStripUsageErrorBridge,
      'SpecStripOptions': _createSpecStripOptionsBridge,
      'SpecReadableSource': _createSpecReadableSourceBridge,
      'SpecReadableHeader': _createSpecReadableHeaderBridge,
      'SpecStripPiece': _createSpecStripPieceBridge,
      'SpecAppendixEntry': _createSpecAppendixEntryBridge,
      'SpecStripTextResult': _createSpecStripTextResultBridge,
      'SpecStripValueRef': _createSpecStripValueRefBridge,
      'SpecStrippedValue': _createSpecStrippedValueBridge,
      'SpecStripKept': _createSpecStripKeptBridge,
      'SpecStripFinding': _createSpecStripFindingBridge,
      'SpecStripResult': _createSpecStripResultBridge,
      'SpecDocumentStrip': _createSpecDocumentStripBridge,
      'SpecStripMergePlaced': _createSpecStripMergePlacedBridge,
      'SpecStripMergeConflict': _createSpecStripMergeConflictBridge,
      'SpecStripValueMerge': _createSpecStripValueMergeBridge,
      'SpecStripMergedValue': _createSpecStripMergedValueBridge,
      'SpecStripMergeRefusal': _createSpecStripMergeRefusalBridge,
      'SpecStripMergeResult': _createSpecStripMergeResultBridge,
      'SpecStripMerge': _createSpecStripMergeBridge,
      'SpecYamlFormatException': _createSpecYamlFormatExceptionBridge,
      'SpecYamlContents': _createSpecYamlContentsBridge,
      'SpecDocumentYaml': _createSpecDocumentYamlBridge,
      'SpecEditor': _createSpecEditorBridge,
      'SomContentTypeMeta': _createSomContentTypeMetaBridge,
      'SomFormFieldMeta': _createSomFormFieldMetaBridge,
      'SomFormMeta': _createSomFormMetaBridge,
      'SomDocMeta': _createSomDocMetaBridge,
      'SomMetaExtra': _createSomMetaExtraBridge,
      'SomMetaNode': _createSomMetaNodeBridge,
      'SomMetaTree': _createSomMetaTreeBridge,
      'SomMetaRef': _createSomMetaRefBridge,
      'SomListMetaRef': _createSomListMetaRefBridge,
      'SpecAnnotation': _createSpecAnnotationBridge,
      'FormFieldSpec': _createFormFieldSpecBridge,
      'KindLink': _createKindLinkBridge,
      'NoArtifactLink': _createNoArtifactLinkBridge,
      'SpecListRelation': _createSpecListRelationBridge,
      'SpecSync': _createSpecSyncBridge,
      'SpecSummaryOf': _createSpecSummaryOfBridge,
      'SpecDerivation': _createSpecDerivationBridge,
      'SpecInverseOf': _createSpecInverseOfBridge,
      'SpecExtractsLinks': _createSpecExtractsLinksBridge,
      'SpecSameAs': _createSpecSameAsBridge,
      'StandardReferences': _createStandardReferencesBridge,
      'SpecField': _createSpecFieldBridge,
      'OneOfGroup': _createOneOfGroupBridge,
      'SpecClass': _createSpecClassBridge,
      'SpecRoot': _createSpecRootBridge,
      'SpecModelStampCheck': _createSpecModelStampCheckBridge,
      'SpecModel': _createSpecModelBridge,
      'AnnotatedSpecNode': _createAnnotatedSpecNodeBridge,
      'NotationElement': _createNotationElementBridge,
      'NotationFinding': _createNotationFindingBridge,
      'NotationScan': _createNotationScanBridge,
      'SpecCreationError': _createSpecCreationErrorBridge,
      'SpecNodeCreator': _createSpecNodeCreatorBridge,
      'SpecDeriveChange': _createSpecDeriveChangeBridge,
      'SpecDeriveResult': _createSpecDeriveResultBridge,
      'SpecPlaceException': _createSpecPlaceExceptionBridge,
      'SpecPlace': _createSpecPlaceBridge,
      'SpecPlaceResolution': _createSpecPlaceResolutionBridge,
      'SpecPlaceFilter': _createSpecPlaceFilterBridge,
      'SpecSameAsBinding': _createSpecSameAsBindingBridge,
      'SpecSectionPosition': _createSpecSectionPositionBridge,
      'SpecNodeProjection': _createSpecNodeProjectionBridge,
      'SpecQueryMatch': _createSpecQueryMatchBridge,
      'SpecQuery': _createSpecQueryBridge,
      'SpecQueryEngine': _createSpecQueryEngineBridge,
      'SpecQueryCursor': _createSpecQueryCursorBridge,
      'SpecSectionIdCollision': _createSpecSectionIdCollisionBridge,
      'SpecResolution': _createSpecResolutionBridge,
      'SpecReflection': _createSpecReflectionBridge,
      'SpecSerializationOrder': _createSpecSerializationOrderBridge,
      'SpecMatchSpan': _createSpecMatchSpanBridge,
      'SomPatternError': _createSomPatternErrorBridge,
      'SomTextPattern': _createSomTextPatternBridge,
      'SpecValidationError': _createSpecValidationErrorBridge,
      'SpecDeprecatedField': _createSpecDeprecatedFieldBridge,
    };
  }

  /// Returns native [Type]s keyed by class name, parallel to
  /// [bridgeClassThunks] (Step #17). Used to register the native-type
  /// lookup thunk without building the BridgedClass.
  static Map<String, Type> bridgeClassTypes() {
    return {
      'DocSpecsViolation': $tom_som_dart_runtime_1.DocSpecsViolation,
      'DocSpecsSection': $tom_som_dart_runtime_1.DocSpecsSection,
      'DocSpecsDocument': $tom_som_dart_runtime_1.DocSpecsDocument,
      'DocSpecsPatternCheck': $tom_som_dart_runtime_1.DocSpecsPatternCheck,
      'DocSpecsSubsectionRule': $tom_som_dart_runtime_1.DocSpecsSubsectionRule,
      'DocSpecsSectionType': $tom_som_dart_runtime_1.DocSpecsSectionType,
      'DocSpecsFormField': $tom_som_dart_runtime_1.DocSpecsFormField,
      'DocSpecsFormType': $tom_som_dart_runtime_1.DocSpecsFormType,
      'DocSpecsDocumentSection':
          $tom_som_dart_runtime_1.DocSpecsDocumentSection,
      'DocSpecsSchema': $tom_som_dart_runtime_1.DocSpecsSchema,
      'DocSpecsValidator': $tom_som_dart_runtime_1.DocSpecsValidator,
      'SpecAnswerEntry': $tom_som_dart_runtime_4.SpecAnswerEntry,
      'SpecAnswerCounts': $tom_som_dart_runtime_4.SpecAnswerCounts,
      'SpecAnswerExtract': $tom_som_dart_runtime_4.SpecAnswerExtract,
      'SpecAnswerRenderOptions':
          $tom_som_dart_runtime_4.SpecAnswerRenderOptions,
      'SpecParagraph': $tom_som_dart_runtime_29.SpecParagraph,
      'SpecQuestionOption': $tom_som_dart_runtime_29.SpecQuestionOption,
      'SpecMarkVote': $tom_som_dart_runtime_29.SpecMarkVote,
      'SpecIndividualAnswer': $tom_som_dart_runtime_29.SpecIndividualAnswer,
      'SpecConflictAlternative':
          $tom_som_dart_runtime_29.SpecConflictAlternative,
      'SpecReviewAnnotation': $tom_som_dart_runtime_29.SpecReviewAnnotation,
      'SpecReviewAnnotationCounts':
          $tom_som_dart_runtime_29.SpecReviewAnnotationCounts,
      'SpecQuestionDraft': $tom_som_dart_runtime_29.SpecQuestionDraft,
      'SpecMarkEntry': $tom_som_dart_runtime_29.SpecMarkEntry,
      'SpecMarkOutcome': $tom_som_dart_runtime_29.SpecMarkOutcome,
      'SpecMarkIssue': $tom_som_dart_runtime_29.SpecMarkIssue,
      'SpecConflictOutcome': $tom_som_dart_runtime_29.SpecConflictOutcome,
      'SpecMarkReport': $tom_som_dart_runtime_29.SpecMarkReport,
      'SpecReviewAnnotationError':
          $tom_som_dart_runtime_29.SpecReviewAnnotationError,
      'SpecReviewAnnotations': $tom_som_dart_runtime_29.SpecReviewAnnotations,
      'SpecMarkedChange': $tom_som_dart_runtime_29.SpecMarkedChange,
      'SpecReviewMember': $tom_som_dart_runtime_30.SpecReviewMember,
      'SpecReviewedCopy': $tom_som_dart_runtime_30.SpecReviewedCopy,
      'SpecReviewMergeOptions': $tom_som_dart_runtime_30.SpecReviewMergeOptions,
      'SpecReviewMergeError': $tom_som_dart_runtime_30.SpecReviewMergeError,
      'SpecMergeReviewer': $tom_som_dart_runtime_30.SpecMergeReviewer,
      'SpecMergeConflict': $tom_som_dart_runtime_30.SpecMergeConflict,
      'SpecMergeVotes': $tom_som_dart_runtime_30.SpecMergeVotes,
      'SpecMergeUnanimous': $tom_som_dart_runtime_30.SpecMergeUnanimous,
      'SpecMergeAnswers': $tom_som_dart_runtime_30.SpecMergeAnswers,
      'SpecMergeComment': $tom_som_dart_runtime_30.SpecMergeComment,
      'SpecMergeAddition': $tom_som_dart_runtime_30.SpecMergeAddition,
      'SpecMergeGuestQuestion': $tom_som_dart_runtime_30.SpecMergeGuestQuestion,
      'SpecMergeRevision': $tom_som_dart_runtime_30.SpecMergeRevision,
      'SpecReviewMergeReport': $tom_som_dart_runtime_30.SpecReviewMergeReport,
      'SpecReviewMergeResult': $tom_som_dart_runtime_30.SpecReviewMergeResult,
      'SpecChip': $tom_som_dart_runtime_3.SpecChip,
      'SpecRowExtras': $tom_som_dart_runtime_3.SpecRowExtras,
      'CodeSpecsRouting': $tom_som_dart_runtime_5.CodeSpecsRouting,
      'CodeSpecsExtractEntry': $tom_som_dart_runtime_5.CodeSpecsExtractEntry,
      'CodeSpecsSlice': $tom_som_dart_runtime_5.CodeSpecsSlice,
      'CodeSpecsStep': $tom_som_dart_runtime_5.CodeSpecsStep,
      'CodeSpecsFieldRef': $tom_som_dart_runtime_5.CodeSpecsFieldRef,
      'CodeSpecsRequiredArgument':
          $tom_som_dart_runtime_5.CodeSpecsRequiredArgument,
      'CodeSpecsCarrier': $tom_som_dart_runtime_5.CodeSpecsCarrier,
      'CodeSpecsArea': $tom_som_dart_runtime_5.CodeSpecsArea,
      'CodeSpecsAreaCatalog': $tom_som_dart_runtime_5.CodeSpecsAreaCatalog,
      'CodeSpecsExtract': $tom_som_dart_runtime_5.CodeSpecsExtract,
      'CodeSpecsExtractError': $tom_som_dart_runtime_5.CodeSpecsExtractError,
      'CodeSpecsExtractor': $tom_som_dart_runtime_5.CodeSpecsExtractor,
      'SpecGenerationUnitMapping':
          $tom_som_dart_runtime_16.SpecGenerationUnitMapping,
      'SpecGenerationUnit': $tom_som_dart_runtime_16.SpecGenerationUnit,
      'SpecImpactRow': $tom_som_dart_runtime_17.SpecImpactRow,
      'SpecImpactRootWalk': $tom_som_dart_runtime_17.SpecImpactRootWalk,
      'SpecImpactFolder': $tom_som_dart_runtime_17.SpecImpactFolder,
      'SpecImpactLevelDocument':
          $tom_som_dart_runtime_17.SpecImpactLevelDocument,
      'SpecImpactLevel': $tom_som_dart_runtime_17.SpecImpactLevel,
      'CodeSpecsGateFinding': $tom_som_dart_runtime_6.CodeSpecsGateFinding,
      'CodeSpecsGateCheckResult':
          $tom_som_dart_runtime_6.CodeSpecsGateCheckResult,
      'CodeSpecsGateReport': $tom_som_dart_runtime_6.CodeSpecsGateReport,
      'CodeSpecsGate': $tom_som_dart_runtime_6.CodeSpecsGate,
      'CodeSpecsRecordError': $tom_som_dart_runtime_7.CodeSpecsRecordError,
      'CodeSpecsGateGap': $tom_som_dart_runtime_7.CodeSpecsGateGap,
      'CodeSpecsGateEntry': $tom_som_dart_runtime_7.CodeSpecsGateEntry,
      'CodeSpecsGateRecord': $tom_som_dart_runtime_7.CodeSpecsGateRecord,
      'CodeSpecsExcludedArea': $tom_som_dart_runtime_7.CodeSpecsExcludedArea,
      'CodeSpecsExtractSet': $tom_som_dart_runtime_7.CodeSpecsExtractSet,
      'SomNode': $tom_som_dart_runtime_2.SomNode,
      'SomScalar': $tom_som_dart_runtime_2.SomScalar,
      'SomList': $tom_som_dart_runtime_2.SomList,
      'SomVersionException': $tom_som_dart_runtime_2.SomVersionException,
      'SpecDocument': $tom_som_dart_runtime_8.SpecDocument,
      'SpecListItemMove': $tom_som_dart_runtime_8.SpecListItemMove,
      'SpecDocumentState': $tom_som_dart_runtime_8.SpecDocumentState,
      'SpecAssemblyOverlap': $tom_som_dart_runtime_9.SpecAssemblyOverlap,
      'SpecDocumentAssembly': $tom_som_dart_runtime_9.SpecDocumentAssembly,
      'SpecMarkdownRejection': $tom_som_dart_runtime_10.SpecMarkdownRejection,
      'SpecMarkdownResult': $tom_som_dart_runtime_10.SpecMarkdownResult,
      'SpecMarkdownImport': $tom_som_dart_runtime_10.SpecMarkdownImport,
      'SpecDocumentMarkdown': $tom_som_dart_runtime_10.SpecDocumentMarkdown,
      'MarkdownFenceTracker': $tom_som_dart_runtime_10.MarkdownFenceTracker,
      'SpecMarkdownRendition': $tom_som_dart_runtime_10.SpecMarkdownRendition,
      'SpecSetRenditionMember': $tom_som_dart_runtime_12.SpecSetRenditionMember,
      'SpecDocumentSetError': $tom_som_dart_runtime_11.SpecDocumentSetError,
      'SpecSyncPair': $tom_som_dart_runtime_11.SpecSyncPair,
      'SpecDocumentSet': $tom_som_dart_runtime_11.SpecDocumentSet,
      'SpecSyncPlace': $tom_som_dart_runtime_11.SpecSyncPlace,
      'SpecSyncFinding': $tom_som_dart_runtime_11.SpecSyncFinding,
      'SpecSyncReport': $tom_som_dart_runtime_11.SpecSyncReport,
      'SpecRenameError': $tom_som_dart_runtime_11.SpecRenameError,
      'SpecRenameChange': $tom_som_dart_runtime_11.SpecRenameChange,
      'SpecBackfillError': $tom_som_dart_runtime_11.SpecBackfillError,
      'SpecBackfillChange': $tom_som_dart_runtime_11.SpecBackfillChange,
      'SpecBackfillLeft': $tom_som_dart_runtime_11.SpecBackfillLeft,
      'SpecBackfillResult': $tom_som_dart_runtime_11.SpecBackfillResult,
      'SpecPrefillError': $tom_som_dart_runtime_11.SpecPrefillError,
      'SpecPrefillResult': $tom_som_dart_runtime_11.SpecPrefillResult,
      'SpecStripUsageError': $tom_som_dart_runtime_13.SpecStripUsageError,
      'SpecStripOptions': $tom_som_dart_runtime_13.SpecStripOptions,
      'SpecReadableSource': $tom_som_dart_runtime_13.SpecReadableSource,
      'SpecReadableHeader': $tom_som_dart_runtime_13.SpecReadableHeader,
      'SpecStripPiece': $tom_som_dart_runtime_13.SpecStripPiece,
      'SpecAppendixEntry': $tom_som_dart_runtime_13.SpecAppendixEntry,
      'SpecStripTextResult': $tom_som_dart_runtime_13.SpecStripTextResult,
      'SpecStripValueRef': $tom_som_dart_runtime_13.SpecStripValueRef,
      'SpecStrippedValue': $tom_som_dart_runtime_13.SpecStrippedValue,
      'SpecStripKept': $tom_som_dart_runtime_13.SpecStripKept,
      'SpecStripFinding': $tom_som_dart_runtime_13.SpecStripFinding,
      'SpecStripResult': $tom_som_dart_runtime_13.SpecStripResult,
      'SpecDocumentStrip': $tom_som_dart_runtime_13.SpecDocumentStrip,
      'SpecStripMergePlaced': $tom_som_dart_runtime_13.SpecStripMergePlaced,
      'SpecStripMergeConflict': $tom_som_dart_runtime_13.SpecStripMergeConflict,
      'SpecStripValueMerge': $tom_som_dart_runtime_13.SpecStripValueMerge,
      'SpecStripMergedValue': $tom_som_dart_runtime_13.SpecStripMergedValue,
      'SpecStripMergeRefusal': $tom_som_dart_runtime_13.SpecStripMergeRefusal,
      'SpecStripMergeResult': $tom_som_dart_runtime_13.SpecStripMergeResult,
      'SpecStripMerge': $tom_som_dart_runtime_13.SpecStripMerge,
      'SpecYamlFormatException':
          $tom_som_dart_runtime_14.SpecYamlFormatException,
      'SpecYamlContents': $tom_som_dart_runtime_14.SpecYamlContents,
      'SpecDocumentYaml': $tom_som_dart_runtime_14.SpecDocumentYaml,
      'SpecEditor': $tom_som_dart_runtime_15.SpecEditor,
      'SomContentTypeMeta': $tom_som_dart_runtime_19.SomContentTypeMeta,
      'SomFormFieldMeta': $tom_som_dart_runtime_19.SomFormFieldMeta,
      'SomFormMeta': $tom_som_dart_runtime_19.SomFormMeta,
      'SomDocMeta': $tom_som_dart_runtime_19.SomDocMeta,
      'SomMetaExtra': $tom_som_dart_runtime_19.SomMetaExtra,
      'SomMetaNode': $tom_som_dart_runtime_19.SomMetaNode,
      'SomMetaTree': $tom_som_dart_runtime_19.SomMetaTree,
      'SomMetaRef': $tom_som_dart_runtime_19.SomMetaRef,
      'SomListMetaRef': $tom_som_dart_runtime_19.SomListMetaRef,
      'SpecAnnotation': $tom_som_dart_runtime_22.SpecAnnotation,
      'FormFieldSpec': $tom_som_dart_runtime_22.FormFieldSpec,
      'KindLink': $tom_som_dart_runtime_22.KindLink,
      'NoArtifactLink': $tom_som_dart_runtime_22.NoArtifactLink,
      'SpecListRelation': $tom_som_dart_runtime_22.SpecListRelation,
      'SpecSync': $tom_som_dart_runtime_22.SpecSync,
      'SpecSummaryOf': $tom_som_dart_runtime_22.SpecSummaryOf,
      'SpecDerivation': $tom_som_dart_runtime_22.SpecDerivation,
      'SpecInverseOf': $tom_som_dart_runtime_22.SpecInverseOf,
      'SpecExtractsLinks': $tom_som_dart_runtime_22.SpecExtractsLinks,
      'SpecSameAs': $tom_som_dart_runtime_22.SpecSameAs,
      'StandardReferences': $tom_som_dart_runtime_22.StandardReferences,
      'SpecField': $tom_som_dart_runtime_22.SpecField,
      'OneOfGroup': $tom_som_dart_runtime_22.OneOfGroup,
      'SpecClass': $tom_som_dart_runtime_22.SpecClass,
      'SpecRoot': $tom_som_dart_runtime_22.SpecRoot,
      'SpecModelStampCheck': $tom_som_dart_runtime_22.SpecModelStampCheck,
      'SpecModel': $tom_som_dart_runtime_22.SpecModel,
      'AnnotatedSpecNode': $tom_som_dart_runtime_22.AnnotatedSpecNode,
      'NotationElement': $tom_som_dart_runtime_24.NotationElement,
      'NotationFinding': $tom_som_dart_runtime_24.NotationFinding,
      'NotationScan': $tom_som_dart_runtime_24.NotationScan,
      'SpecCreationError': $tom_som_dart_runtime_23.SpecCreationError,
      'SpecNodeCreator': $tom_som_dart_runtime_23.SpecNodeCreator,
      'SpecDeriveChange': $tom_som_dart_runtime_18.SpecDeriveChange,
      'SpecDeriveResult': $tom_som_dart_runtime_18.SpecDeriveResult,
      'SpecPlaceException': $tom_som_dart_runtime_26.SpecPlaceException,
      'SpecPlace': $tom_som_dart_runtime_26.SpecPlace,
      'SpecPlaceResolution': $tom_som_dart_runtime_26.SpecPlaceResolution,
      'SpecPlaceFilter': $tom_som_dart_runtime_26.SpecPlaceFilter,
      'SpecSameAsBinding': $tom_som_dart_runtime_26.SpecSameAsBinding,
      'SpecSectionPosition': $tom_som_dart_runtime_26.SpecSectionPosition,
      'SpecNodeProjection': $tom_som_dart_runtime_27.SpecNodeProjection,
      'SpecQueryMatch': $tom_som_dart_runtime_27.SpecQueryMatch,
      'SpecQuery': $tom_som_dart_runtime_27.SpecQuery,
      'SpecQueryEngine': $tom_som_dart_runtime_27.SpecQueryEngine,
      'SpecQueryCursor': $tom_som_dart_runtime_27.SpecQueryCursor,
      'SpecSectionIdCollision': $tom_som_dart_runtime_32.SpecSectionIdCollision,
      'SpecResolution': $tom_som_dart_runtime_28.SpecResolution,
      'SpecReflection': $tom_som_dart_runtime_28.SpecReflection,
      'SpecSerializationOrder': $tom_som_dart_runtime_33.SpecSerializationOrder,
      'SpecMatchSpan': $tom_som_dart_runtime_34.SpecMatchSpan,
      'SomPatternError': $tom_som_dart_runtime_34.SomPatternError,
      'SomTextPattern': $tom_som_dart_runtime_34.SomTextPattern,
      'SpecValidationError': $tom_som_dart_runtime_36.SpecValidationError,
      'SpecDeprecatedField': $tom_som_dart_runtime_36.SpecDeprecatedField,
    };
  }

  /// Returns a map of class names to their canonical source URIs.
  ///
  /// Used for deduplication when the same class is exported through
  /// multiple barrels (e.g., tom_core_kernel and tom_core_server).
  static Map<String, String> classSourceUris() {
    return {
      'DocSpecsViolation':
          'package:tom_som_dart_runtime/src/docspecs_validator.dart',
      'DocSpecsSection':
          'package:tom_som_dart_runtime/src/docspecs_validator.dart',
      'DocSpecsDocument':
          'package:tom_som_dart_runtime/src/docspecs_validator.dart',
      'DocSpecsPatternCheck':
          'package:tom_som_dart_runtime/src/docspecs_validator.dart',
      'DocSpecsSubsectionRule':
          'package:tom_som_dart_runtime/src/docspecs_validator.dart',
      'DocSpecsSectionType':
          'package:tom_som_dart_runtime/src/docspecs_validator.dart',
      'DocSpecsFormField':
          'package:tom_som_dart_runtime/src/docspecs_validator.dart',
      'DocSpecsFormType':
          'package:tom_som_dart_runtime/src/docspecs_validator.dart',
      'DocSpecsDocumentSection':
          'package:tom_som_dart_runtime/src/docspecs_validator.dart',
      'DocSpecsSchema':
          'package:tom_som_dart_runtime/src/docspecs_validator.dart',
      'DocSpecsValidator':
          'package:tom_som_dart_runtime/src/docspecs_validator.dart',
      'SpecAnswerEntry': 'package:tom_som_dart_runtime/src/spec_answers.dart',
      'SpecAnswerCounts': 'package:tom_som_dart_runtime/src/spec_answers.dart',
      'SpecAnswerExtract': 'package:tom_som_dart_runtime/src/spec_answers.dart',
      'SpecAnswerRenderOptions':
          'package:tom_som_dart_runtime/src/spec_answers.dart',
      'SpecParagraph':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecQuestionOption':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecMarkVote':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecIndividualAnswer':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecConflictAlternative':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecReviewAnnotation':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecReviewAnnotationCounts':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecQuestionDraft':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecMarkEntry':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecMarkOutcome':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecMarkIssue':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecConflictOutcome':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecMarkReport':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecReviewAnnotationError':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecReviewAnnotations':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecMarkedChange':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecReviewMember':
          'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'SpecReviewedCopy':
          'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'SpecReviewMergeOptions':
          'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'SpecReviewMergeError':
          'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'SpecMergeReviewer':
          'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'SpecMergeConflict':
          'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'SpecMergeVotes':
          'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'SpecMergeUnanimous':
          'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'SpecMergeAnswers':
          'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'SpecMergeComment':
          'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'SpecMergeAddition':
          'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'SpecMergeGuestQuestion':
          'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'SpecMergeRevision':
          'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'SpecReviewMergeReport':
          'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'SpecReviewMergeResult':
          'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'SpecChip':
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
      'SpecRowExtras':
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
      'CodeSpecsRouting':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'CodeSpecsExtractEntry':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'CodeSpecsSlice':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'CodeSpecsStep':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'CodeSpecsFieldRef':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'CodeSpecsRequiredArgument':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'CodeSpecsCarrier':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'CodeSpecsArea':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'CodeSpecsAreaCatalog':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'CodeSpecsExtract':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'CodeSpecsExtractError':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'CodeSpecsExtractor':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'SpecGenerationUnitMapping':
          'package:tom_som_dart_runtime/src/spec_generation_units.dart',
      'SpecGenerationUnit':
          'package:tom_som_dart_runtime/src/spec_generation_units.dart',
      'SpecImpactRow': 'package:tom_som_dart_runtime/src/spec_impact_walk.dart',
      'SpecImpactRootWalk':
          'package:tom_som_dart_runtime/src/spec_impact_walk.dart',
      'SpecImpactFolder':
          'package:tom_som_dart_runtime/src/spec_impact_walk.dart',
      'SpecImpactLevelDocument':
          'package:tom_som_dart_runtime/src/spec_impact_walk.dart',
      'SpecImpactLevel':
          'package:tom_som_dart_runtime/src/spec_impact_walk.dart',
      'CodeSpecsGateFinding':
          'package:tom_som_dart_runtime/src/spec_codespecs_gate.dart',
      'CodeSpecsGateCheckResult':
          'package:tom_som_dart_runtime/src/spec_codespecs_gate.dart',
      'CodeSpecsGateReport':
          'package:tom_som_dart_runtime/src/spec_codespecs_gate.dart',
      'CodeSpecsGate':
          'package:tom_som_dart_runtime/src/spec_codespecs_gate.dart',
      'CodeSpecsRecordError':
          'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
      'CodeSpecsGateGap':
          'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
      'CodeSpecsGateEntry':
          'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
      'CodeSpecsGateRecord':
          'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
      'CodeSpecsExcludedArea':
          'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
      'CodeSpecsExtractSet':
          'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
      'SomNode': 'package:tom_som_dart_runtime/src/som_facade.dart',
      'SomScalar': 'package:tom_som_dart_runtime/src/som_facade.dart',
      'SomList': 'package:tom_som_dart_runtime/src/som_facade.dart',
      'SomVersionException': 'package:tom_som_dart_runtime/src/som_facade.dart',
      'SpecDocument': 'package:tom_som_dart_runtime/src/spec_document.dart',
      'SpecListItemMove': 'package:tom_som_dart_runtime/src/spec_document.dart',
      'SpecDocumentState':
          'package:tom_som_dart_runtime/src/spec_document.dart',
      'SpecAssemblyOverlap':
          'package:tom_som_dart_runtime/src/spec_document_assembly.dart',
      'SpecDocumentAssembly':
          'package:tom_som_dart_runtime/src/spec_document_assembly.dart',
      'SpecMarkdownRejection':
          'package:tom_som_dart_runtime/src/spec_document_markdown.dart',
      'SpecMarkdownResult':
          'package:tom_som_dart_runtime/src/spec_document_markdown.dart',
      'SpecMarkdownImport':
          'package:tom_som_dart_runtime/src/spec_document_markdown.dart',
      'SpecDocumentMarkdown':
          'package:tom_som_dart_runtime/src/spec_document_markdown.dart',
      'MarkdownFenceTracker':
          'package:tom_som_dart_runtime/src/spec_document_markdown.dart',
      'SpecMarkdownRendition':
          'package:tom_som_dart_runtime/src/spec_document_markdown.dart',
      'SpecSetRenditionMember':
          'package:tom_som_dart_runtime/src/spec_document_set_rendition.dart',
      'SpecDocumentSetError':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecSyncPair': 'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecDocumentSet':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecSyncPlace':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecSyncFinding':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecSyncReport':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecRenameError':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecRenameChange':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecBackfillError':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecBackfillChange':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecBackfillLeft':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecBackfillResult':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecPrefillError':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecPrefillResult':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecStripUsageError':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecStripOptions':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecReadableSource':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecReadableHeader':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecStripPiece':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecAppendixEntry':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecStripTextResult':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecStripValueRef':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecStrippedValue':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecStripKept':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecStripFinding':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecStripResult':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecDocumentStrip':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecStripMergePlaced':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecStripMergeConflict':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecStripValueMerge':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecStripMergedValue':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecStripMergeRefusal':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecStripMergeResult':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecStripMerge':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'SpecYamlFormatException':
          'package:tom_som_dart_runtime/src/spec_document_yaml.dart',
      'SpecYamlContents':
          'package:tom_som_dart_runtime/src/spec_document_yaml.dart',
      'SpecDocumentYaml':
          'package:tom_som_dart_runtime/src/spec_document_yaml.dart',
      'SpecEditor': 'package:tom_som_dart_runtime/src/spec_editor.dart',
      'SomContentTypeMeta': 'package:tom_som_dart_runtime/src/spec_meta.dart',
      'SomFormFieldMeta': 'package:tom_som_dart_runtime/src/spec_meta.dart',
      'SomFormMeta': 'package:tom_som_dart_runtime/src/spec_meta.dart',
      'SomDocMeta': 'package:tom_som_dart_runtime/src/spec_meta.dart',
      'SomMetaExtra': 'package:tom_som_dart_runtime/src/spec_meta.dart',
      'SomMetaNode': 'package:tom_som_dart_runtime/src/spec_meta.dart',
      'SomMetaTree': 'package:tom_som_dart_runtime/src/spec_meta.dart',
      'SomMetaRef': 'package:tom_som_dart_runtime/src/spec_meta.dart',
      'SomListMetaRef': 'package:tom_som_dart_runtime/src/spec_meta.dart',
      'SpecAnnotation': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'FormFieldSpec': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'KindLink': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'NoArtifactLink': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'SpecListRelation': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'SpecSync': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'SpecSummaryOf': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'SpecDerivation': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'SpecInverseOf': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'SpecExtractsLinks': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'SpecSameAs': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'StandardReferences': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'SpecField': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'OneOfGroup': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'SpecClass': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'SpecRoot': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'SpecModelStampCheck': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'SpecModel': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'AnnotatedSpecNode': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'NotationElement': 'package:tom_som_dart_runtime/src/spec_notation.dart',
      'NotationFinding': 'package:tom_som_dart_runtime/src/spec_notation.dart',
      'NotationScan': 'package:tom_som_dart_runtime/src/spec_notation.dart',
      'SpecCreationError':
          'package:tom_som_dart_runtime/src/spec_node_creation.dart',
      'SpecNodeCreator':
          'package:tom_som_dart_runtime/src/spec_node_creation.dart',
      'SpecDeriveChange':
          'package:tom_som_dart_runtime/src/spec_links_validator.dart',
      'SpecDeriveResult':
          'package:tom_som_dart_runtime/src/spec_links_validator.dart',
      'SpecPlaceException': 'package:tom_som_dart_runtime/src/spec_place.dart',
      'SpecPlace': 'package:tom_som_dart_runtime/src/spec_place.dart',
      'SpecPlaceResolution': 'package:tom_som_dart_runtime/src/spec_place.dart',
      'SpecPlaceFilter': 'package:tom_som_dart_runtime/src/spec_place.dart',
      'SpecSameAsBinding': 'package:tom_som_dart_runtime/src/spec_place.dart',
      'SpecSectionPosition': 'package:tom_som_dart_runtime/src/spec_place.dart',
      'SpecNodeProjection': 'package:tom_som_dart_runtime/src/spec_query.dart',
      'SpecQueryMatch': 'package:tom_som_dart_runtime/src/spec_query.dart',
      'SpecQuery': 'package:tom_som_dart_runtime/src/spec_query.dart',
      'SpecQueryEngine': 'package:tom_som_dart_runtime/src/spec_query.dart',
      'SpecQueryCursor': 'package:tom_som_dart_runtime/src/spec_query.dart',
      'SpecSectionIdCollision':
          'package:tom_som_dart_runtime/src/spec_section_id.dart',
      'SpecResolution': 'package:tom_som_dart_runtime/src/spec_reflection.dart',
      'SpecReflection': 'package:tom_som_dart_runtime/src/spec_reflection.dart',
      'SpecSerializationOrder':
          'package:tom_som_dart_runtime/src/spec_serialization_order.dart',
      'SpecMatchSpan':
          'package:tom_som_dart_runtime/src/spec_text_pattern.dart',
      'SomPatternError':
          'package:tom_som_dart_runtime/src/spec_text_pattern.dart',
      'SomTextPattern':
          'package:tom_som_dart_runtime/src/spec_text_pattern.dart',
      'SpecValidationError':
          'package:tom_som_dart_runtime/src/spec_validator.dart',
      'SpecDeprecatedField':
          'package:tom_som_dart_runtime/src/spec_validator.dart',
    };
  }

  /// Returns a map of class names to their flattened (transitive)
  /// native supertype names (superclasses, interfaces and mixins).
  ///
  /// Fed to `BridgedClass.registerSupertypes` so interpreted subclasses
  /// of bridged classes pass `is`/subtype checks against bridged
  /// ancestors and the interface-proxy supertype walk resolves up the
  /// chain.
  static Map<String, List<String>> classSupertypes() {
    return {
      'SpecReviewAnnotationError': ['Exception'],
      'SpecReviewedCopy': ['SpecReviewMember'],
      'SpecReviewMergeError': ['Exception'],
      'SpecMergeReviewer': ['SpecReviewMember'],
      'CodeSpecsExtractError': ['Exception'],
      'CodeSpecsRecordError': ['Exception'],
      'SomScalar': ['SomNode'],
      'SomVersionException': ['Exception'],
      'SpecDocumentSetError': ['Exception'],
      'SpecRenameError': ['Exception'],
      'SpecBackfillError': ['Exception'],
      'SpecPrefillError': ['Exception'],
      'SpecStripUsageError': ['Exception'],
      'SpecYamlFormatException': ['Exception'],
      'SomListMetaRef': ['SomMetaRef'],
      'SpecField': ['AnnotatedSpecNode'],
      'SpecClass': ['AnnotatedSpecNode'],
      'SpecCreationError': ['Exception'],
      'SpecPlaceException': ['Exception'],
      'SpecSectionIdCollision': ['Exception'],
      'SomPatternError': ['Exception'],
    };
  }

  /// Returns a map of type alias names to their target class names.
  ///
  /// Type aliases like `typedef MaterialStateProperty<T> = WidgetStateProperty<T>`
  /// are registered so that code using the alias name can resolve to the
  /// bridged class under its canonical name.
  static Map<String, String> classAliases() {
    return {};
  }

  /// Returns the list of function typedef names declared in this library.
  ///
  /// Function typedefs like `typedef VoidCallback = void Function()` are
  /// registered so that they can be used as type arguments in D4rt scripts.
  static List<String> functionTypedefs() {
    return [];
  }

  /// Positional arity of each function typedef in [functionTypedefs].
  static Map<String, ({int required, int max})> functionTypedefArity() {
    return {};
  }

  /// Returns all bridged enum definitions.
  static List<BridgedEnumDefinition> bridgedEnums() {
    return [
      BridgedEnumDefinition<$tom_som_dart_runtime_1.DocSpecsViolationRule>(
        name: 'DocSpecsViolationRule',
        values: $tom_som_dart_runtime_1.DocSpecsViolationRule.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_4.SpecAnswerKind>(
        name: 'SpecAnswerKind',
        values: $tom_som_dart_runtime_4.SpecAnswerKind.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_29.SpecReviewAnnotationKind>(
        name: 'SpecReviewAnnotationKind',
        values: $tom_som_dart_runtime_29.SpecReviewAnnotationKind.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_29.SpecMarkKind>(
        name: 'SpecMarkKind',
        values: $tom_som_dart_runtime_29.SpecMarkKind.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_29.SpecVote>(
        name: 'SpecVote',
        values: $tom_som_dart_runtime_29.SpecVote.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_29.SpecMarkDecision>(
        name: 'SpecMarkDecision',
        values: $tom_som_dart_runtime_29.SpecMarkDecision.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_3.SpecChipRole>(
        name: 'SpecChipRole',
        values: $tom_som_dart_runtime_3.SpecChipRole.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_5.CodeSpecsRoutingVerdict>(
        name: 'CodeSpecsRoutingVerdict',
        values: $tom_som_dart_runtime_5.CodeSpecsRoutingVerdict.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_17.SpecImpactRowKind>(
        name: 'SpecImpactRowKind',
        values: $tom_som_dart_runtime_17.SpecImpactRowKind.values,
        getters: {
          'value': (visitor, target) =>
              (target as $tom_som_dart_runtime_17.SpecImpactRowKind).value,
        },
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_6.CodeSpecsGateCheck>(
        name: 'CodeSpecsGateCheck',
        values: $tom_som_dart_runtime_6.CodeSpecsGateCheck.values,
        getters: {
          'label': (visitor, target) =>
              (target as $tom_som_dart_runtime_6.CodeSpecsGateCheck).label,
        },
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_7.CodeSpecsGateVerdict>(
        name: 'CodeSpecsGateVerdict',
        values: $tom_som_dart_runtime_7.CodeSpecsGateVerdict.values,
        getters: {
          'word': (visitor, target) =>
              (target as $tom_som_dart_runtime_7.CodeSpecsGateVerdict).word,
        },
        staticMethods: {
          'parse': (visitor, positional, named, typeArgs) {
            return Function.apply(
              $tom_som_dart_runtime_7.CodeSpecsGateVerdict.parse,
              positional,
              named.map((k, v) => MapEntry(Symbol(k), v)),
            );
          },
        },
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_2.SomEditability>(
        name: 'SomEditability',
        values: $tom_som_dart_runtime_2.SomEditability.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_10.SpecMarkdownRejectReason>(
        name: 'SpecMarkdownRejectReason',
        values: $tom_som_dart_runtime_10.SpecMarkdownRejectReason.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_11.SpecSyncCode>(
        name: 'SpecSyncCode',
        values: $tom_som_dart_runtime_11.SpecSyncCode.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_11.SpecSyncResolution>(
        name: 'SpecSyncResolution',
        values: $tom_som_dart_runtime_11.SpecSyncResolution.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_11.SpecSyncHolder>(
        name: 'SpecSyncHolder',
        values: $tom_som_dart_runtime_11.SpecSyncHolder.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_11.SpecDocumentSetRefusal>(
        name: 'SpecDocumentSetRefusal',
        values: $tom_som_dart_runtime_11.SpecDocumentSetRefusal.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_19.SomMetaKind>(
        name: 'SomMetaKind',
        values: $tom_som_dart_runtime_19.SomMetaKind.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_22.SpecFieldKind>(
        name: 'SpecFieldKind',
        values: $tom_som_dart_runtime_22.SpecFieldKind.values,
        staticMethods: {
          'parse': (visitor, positional, named, typeArgs) {
            return Function.apply(
              $tom_som_dart_runtime_22.SpecFieldKind.parse,
              positional,
              named.map((k, v) => MapEntry(Symbol(k), v)),
            );
          },
        },
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_24.NotationElementType>(
        name: 'NotationElementType',
        values: $tom_som_dart_runtime_24.NotationElementType.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_24.NotationSeverity>(
        name: 'NotationSeverity',
        values: $tom_som_dart_runtime_24.NotationSeverity.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_24.NotationFindingCode>(
        name: 'NotationFindingCode',
        values: $tom_som_dart_runtime_24.NotationFindingCode.values,
        getters: {
          'severity': (visitor, target) =>
              (target as $tom_som_dart_runtime_24.NotationFindingCode).severity,
        },
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_23.SpecCreationCode>(
        name: 'SpecCreationCode',
        values: $tom_som_dart_runtime_23.SpecCreationCode.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_26.SpecPlaceKind>(
        name: 'SpecPlaceKind',
        values: $tom_som_dart_runtime_26.SpecPlaceKind.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_26.SpecPlaceProblem>(
        name: 'SpecPlaceProblem',
        values: $tom_som_dart_runtime_26.SpecPlaceProblem.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_27.SpecStateFilter>(
        name: 'SpecStateFilter',
        values: $tom_som_dart_runtime_27.SpecStateFilter.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_28.SpecNodeKind>(
        name: 'SpecNodeKind',
        values: $tom_som_dart_runtime_28.SpecNodeKind.values,
      ),
      BridgedEnumDefinition<$tom_som_dart_runtime_36.SpecValidationCode>(
        name: 'SpecValidationCode',
        values: $tom_som_dart_runtime_36.SpecValidationCode.values,
      ),
    ];
  }

  /// Returns a map of enum names to their canonical source URIs.
  ///
  /// Used for deduplication when the same enum is exported through
  /// multiple barrels (e.g., tom_core_kernel and tom_core_server).
  static Map<String, String> enumSourceUris() {
    return {
      'DocSpecsViolationRule':
          'package:tom_som_dart_runtime/src/docspecs_validator.dart',
      'SpecAnswerKind': 'package:tom_som_dart_runtime/src/spec_answers.dart',
      'SpecReviewAnnotationKind':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecMarkKind':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecVote':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecMarkDecision':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'SpecChipRole':
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
      'CodeSpecsRoutingVerdict':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'SpecImpactRowKind':
          'package:tom_som_dart_runtime/src/spec_impact_walk.dart',
      'CodeSpecsGateCheck':
          'package:tom_som_dart_runtime/src/spec_codespecs_gate.dart',
      'CodeSpecsGateVerdict':
          'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
      'SomEditability': 'package:tom_som_dart_runtime/src/som_facade.dart',
      'SpecMarkdownRejectReason':
          'package:tom_som_dart_runtime/src/spec_document_markdown.dart',
      'SpecSyncCode': 'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecSyncResolution':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecSyncHolder':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SpecDocumentSetRefusal':
          'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'SomMetaKind': 'package:tom_som_dart_runtime/src/spec_meta.dart',
      'SpecFieldKind': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'NotationElementType':
          'package:tom_som_dart_runtime/src/spec_notation.dart',
      'NotationSeverity': 'package:tom_som_dart_runtime/src/spec_notation.dart',
      'NotationFindingCode':
          'package:tom_som_dart_runtime/src/spec_notation.dart',
      'SpecCreationCode':
          'package:tom_som_dart_runtime/src/spec_node_creation.dart',
      'SpecPlaceKind': 'package:tom_som_dart_runtime/src/spec_place.dart',
      'SpecPlaceProblem': 'package:tom_som_dart_runtime/src/spec_place.dart',
      'SpecStateFilter': 'package:tom_som_dart_runtime/src/spec_query.dart',
      'SpecNodeKind': 'package:tom_som_dart_runtime/src/spec_reflection.dart',
      'SpecValidationCode':
          'package:tom_som_dart_runtime/src/spec_validator.dart',
    };
  }

  /// Returns all bridged extension definitions.
  static List<BridgedExtensionDefinition> bridgedExtensions() {
    return [];
  }

  /// Returns a map of extension identifiers to their canonical source URIs.
  static Map<String, String> extensionSourceUris() {
    return {};
  }

  /// GEN-107: Library re-exports declared by the bridged source
  /// libraries. Each tuple mirrors a Dart `export '…'` directive.
  /// Consumed by `registerBridges` via `D4rt.registerLibraryReExport`
  /// (mirrored on `D4rtRunner` in tom_d4rt_ast).
  static List<
    ({String source, String target, Set<String>? show, Set<String>? hide})
  >
  bridgeReExports() {
    return [
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/docspecs_validator.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_answers.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
        show: null,
        hide: {
          'ReviewMark',
          'ReviewPiece',
          'decideReviewMarks',
          'formatAttributionToken',
          'formatConflictBlock',
          'reviewMarks',
          'reviewPieces',
          'reviewTeamAnswers',
          'reviewTeamAnswerTimes',
          'setIndividualAnswerText',
          'transplantEdits',
          'withAttribution',
        },
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_review_merge.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_generation_units.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_impact_walk.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_codespecs_gate.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/som_facade.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_document.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_document_assembly.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_document_markdown.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target:
            'package:tom_som_dart_runtime/src/spec_document_set_rendition.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_document_set.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_document_strip.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_document_yaml.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_editor.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_meta.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_meta_bridge.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_meta_diff.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_model.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_notation.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_node_creation.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_paths.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_links_validator.dart',
        show: null,
        hide: {
          'specExpandPattern',
          'specResolveLinkPlace',
          'specResolvePlaceAt',
        },
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_place.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_query.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_section_id.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_reflection.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_schema_validation.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target:
            'package:tom_som_dart_runtime/src/spec_serialization_order.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_text_pattern.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_typed_values.dart',
        show: null,
        hide: null,
      ),
      (
        source: 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
        target: 'package:tom_som_dart_runtime/src/spec_validator.dart',
        show: null,
        hide: null,
      ),
    ];
  }

  /// Registers all bridges with an interpreter.
  ///
  /// [importPath] is the package import path that D4rt scripts will use
  /// to access these classes (e.g., 'package:my_package/my_package.dart').
  ///
  /// With [onlyOwnPackage] (a sub-package barrel, [subPackageBarrels]),
  /// only the declarations whose source is in [importPath]'s package are
  /// registered: a script importing that barrel sees what the package
  /// declares, not the whole module. (Without it, a module bridging one
  /// `package:characters` extension would put all of its classes under
  /// `package:characters/characters.dart`, which `widgets.dart` re-exports.)
  static void registerBridges(
    D4rt interpreter,
    String importPath, {
    bool onlyOwnPackage = false,
  }) {
    final String? ownPrefix = onlyOwnPackage
        ? 'package:${importPath.substring('package:'.length).split('/').first}/'
        : null;
    bool include(String? sourceUri) =>
        ownPrefix == null ||
        (sourceUri != null && sourceUri.startsWith(ownPrefix));
    // Step #17 — register deferred factory thunks (not pre-built
    // BridgedClass objects): a script touching N of the M classes
    // materializes ≈N (each thunk builds its class on first resolve).
    final classThunks = bridgeClassThunks();
    final classTypes = bridgeClassTypes();
    final classSources = classSourceUris();
    for (final entry in classThunks.entries) {
      if (!include(classSources[entry.key])) continue;
      interpreter.registerBridgedClassLazy(
        entry.key,
        classTypes[entry.key]!,
        entry.value,
        importPath,
        sourceUri: classSources[entry.key],
      );
    }

    // Register the flattened native supertype table so
    // interpreted subclasses pass subtype checks against bridged
    // ancestors. Idempotent — safe to call per barrel.
    BridgedClass.registerSupertypes(classSupertypes());

    // Register bridged enums with source URIs for deduplication
    final enums = bridgedEnums();
    final enumSources = enumSourceUris();
    for (final enumDef in enums) {
      if (!include(enumSources[enumDef.name])) continue;
      interpreter.registerBridgedEnum(
        enumDef,
        importPath,
        sourceUri: enumSources[enumDef.name],
      );
    }

    // Register global variables
    registerGlobalVariables(interpreter, importPath, include: include);

    // Register global functions with source URIs for deduplication
    final funcs = globalFunctions();
    final funcSources = globalFunctionSourceUris();
    final funcSigs = globalFunctionSignatures();
    for (final entry in funcs.entries) {
      if (!include(funcSources[entry.key])) continue;
      interpreter.registertopLevelFunction(
        entry.key,
        entry.value,
        importPath,
        sourceUri: funcSources[entry.key],
        signature: funcSigs[entry.key],
      );
    }

    // GEN-107: Register library re-exports
    for (final r in bridgeReExports()) {
      interpreter.registerLibraryReExport(
        r.source,
        r.target,
        show: r.show,
        hide: r.hide,
      );
    }
  }

  /// Registers all global variables with the interpreter.
  ///
  /// [importPath] is the package import path for library-scoped registration.
  /// Collects all registration errors and throws a single exception
  /// with all error details if any registrations fail.
  static void registerGlobalVariables(
    D4rt interpreter,
    String importPath, {
    bool Function(String? sourceUri)? include,
  }) {
    final errors = <String>[];

    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kSpecHeadlineField',
          $tom_som_dart_runtime_29.kSpecHeadlineField,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kSpecHeadlineField": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kListItemSegment',
          $tom_som_dart_runtime_3.kListItemSegment,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kListItemSegment": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kSectionContentSegment',
          $tom_som_dart_runtime_3.kSectionContentSegment,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kSectionContentSegment": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kOneOfSegment',
          $tom_som_dart_runtime_3.kOneOfSegment,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kOneOfSegment": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kProjectionLabel',
          $tom_som_dart_runtime_3.kProjectionLabel,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kProjectionLabel": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kProjectionExplanation',
          $tom_som_dart_runtime_3.kProjectionExplanation,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kProjectionExplanation": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kUnusedChipLabel',
          $tom_som_dart_runtime_3.kUnusedChipLabel,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kUnusedChipLabel": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kReferencesChipLabel',
          $tom_som_dart_runtime_3.kReferencesChipLabel,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kReferencesChipLabel": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kMultiParagraphChipLabel',
          $tom_som_dart_runtime_3.kMultiParagraphChipLabel,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        );
      } catch (e) {
        errors.add(
          'Failed to register variable "kMultiParagraphChipLabel": $e',
        );
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kSerializationOrderToggleLabel',
          $tom_som_dart_runtime_3.kSerializationOrderToggleLabel,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        );
      } catch (e) {
        errors.add(
          'Failed to register variable "kSerializationOrderToggleLabel": $e',
        );
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kRenderedAnnotations',
          $tom_som_dart_runtime_3.kRenderedAnnotations,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kRenderedAnnotations": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'projectionChip',
          $tom_som_dart_runtime_3.projectionChip,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "projectionChip": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'unusedChip',
          $tom_som_dart_runtime_3.unusedChip,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "unusedChip": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'referencesChip',
          $tom_som_dart_runtime_3.referencesChip,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "referencesChip": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'multiParagraphChip',
          $tom_som_dart_runtime_3.multiParagraphChip,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "multiParagraphChip": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kCodeSpecsExtractFormat',
          $tom_som_dart_runtime_5.kCodeSpecsExtractFormat,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kCodeSpecsExtractFormat": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kCodeSpecKindAnnotation',
          $tom_som_dart_runtime_5.kCodeSpecKindAnnotation,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kCodeSpecKindAnnotation": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kFollowUpKindAnnotation',
          $tom_som_dart_runtime_5.kFollowUpKindAnnotation,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kFollowUpKindAnnotation": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kNoArtifactAnnotation',
          $tom_som_dart_runtime_5.kNoArtifactAnnotation,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kNoArtifactAnnotation": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_generation_units.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kSpecStandardEmitters',
          $tom_som_dart_runtime_16.kSpecStandardEmitters,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_generation_units.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kSpecStandardEmitters": $e');
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kCodeSpecsGateRecordFile',
          $tom_som_dart_runtime_7.kCodeSpecsGateRecordFile,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
        );
      } catch (e) {
        errors.add(
          'Failed to register variable "kCodeSpecsGateRecordFile": $e',
        );
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kCodeSpecsGateRecordFormat',
          $tom_som_dart_runtime_7.kCodeSpecsGateRecordFormat,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
        );
      } catch (e) {
        errors.add(
          'Failed to register variable "kCodeSpecsGateRecordFormat": $e',
        );
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kCodeSpecsExtractFileSuffix',
          $tom_som_dart_runtime_7.kCodeSpecsExtractFileSuffix,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
        );
      } catch (e) {
        errors.add(
          'Failed to register variable "kCodeSpecsExtractFileSuffix": $e',
        );
      }
    }
    if (include == null ||
        include(
          'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
        )) {
      try {
        interpreter.registerGlobalVariable(
          'kCodeSpecsGateDescoped',
          $tom_som_dart_runtime_7.kCodeSpecsGateDescoped,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kCodeSpecsGateDescoped": $e');
      }
    }
    if (include == null ||
        include('package:tom_som_dart_runtime/src/spec_document_strip.dart')) {
      try {
        interpreter.registerGlobalVariable(
          'specStripKindNames',
          $tom_som_dart_runtime_13.specStripKindNames,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_document_strip.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "specStripKindNames": $e');
      }
    }
    if (include == null ||
        include('package:tom_som_dart_runtime/src/spec_document_strip.dart')) {
      try {
        interpreter.registerGlobalVariable(
          'specStripNotationKinds',
          $tom_som_dart_runtime_13.specStripNotationKinds,
          importPath,
          sourceUri:
              'package:tom_som_dart_runtime/src/spec_document_strip.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "specStripNotationKinds": $e');
      }
    }
    if (include == null ||
        include('package:tom_som_dart_runtime/src/spec_model.dart')) {
      try {
        interpreter.registerGlobalVariable(
          'defaultMaxSnapshotAge',
          $tom_som_dart_runtime_22.defaultMaxSnapshotAge,
          importPath,
          sourceUri: 'package:tom_som_dart_runtime/src/spec_model.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "defaultMaxSnapshotAge": $e');
      }
    }
    if (include == null ||
        include('package:tom_som_dart_runtime/src/spec_notation.dart')) {
      try {
        interpreter.registerGlobalVariable(
          'registeredNotationKinds',
          $tom_som_dart_runtime_24.registeredNotationKinds,
          importPath,
          sourceUri: 'package:tom_som_dart_runtime/src/spec_notation.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "registeredNotationKinds": $e');
      }
    }
    if (include == null ||
        include('package:tom_som_dart_runtime/src/spec_paths.dart')) {
      try {
        interpreter.registerGlobalVariable(
          'kSpecPathSeparator',
          $tom_som_dart_runtime_25.kSpecPathSeparator,
          importPath,
          sourceUri: 'package:tom_som_dart_runtime/src/spec_paths.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kSpecPathSeparator": $e');
      }
    }
    if (include == null ||
        include('package:tom_som_dart_runtime/src/spec_section_id.dart')) {
      try {
        interpreter.registerGlobalVariable(
          'kSectionIdSlot',
          $tom_som_dart_runtime_32.kSectionIdSlot,
          importPath,
          sourceUri: 'package:tom_som_dart_runtime/src/spec_section_id.dart',
        );
      } catch (e) {
        errors.add('Failed to register variable "kSectionIdSlot": $e');
      }
    }

    if (errors.isNotEmpty) {
      throw StateError(
        'Bridge registration errors (som_runtime):\n${errors.join("\n")}',
      );
    }
  }

  /// Returns a map of global function names to their native implementations.
  static Map<String, NativeFunctionImpl> globalFunctions() {
    return {
      'docSpecsIdTransform': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'docSpecsIdTransform');
        final id = D4.getRequiredArg<String>(
          positional,
          0,
          'id',
          'docSpecsIdTransform',
        );
        return $tom_som_dart_runtime_1.docSpecsIdTransform(id);
      },
      'bindDocSpecsMarkdown': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 3, 'bindDocSpecsMarkdown');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'bindDocSpecsMarkdown',
        );
        final document = D4
            .getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
              positional,
              1,
              'document',
              'bindDocSpecsMarkdown',
            );
        final text = D4.getRequiredArg<String>(
          positional,
          2,
          'text',
          'bindDocSpecsMarkdown',
        );
        return $tom_som_dart_runtime_1.bindDocSpecsMarkdown(
          model,
          document,
          text,
        );
      },
      'extractAnswers': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'extractAnswers');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'extractAnswers',
        );
        final doc = D4.getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
          positional,
          1,
          'doc',
          'extractAnswers',
        );
        final label = D4.getRequiredNamedArg<String>(
          named,
          'label',
          'extractAnswers',
        );
        final path = D4.getOptionalNamedArg<String?>(named, 'path');
        return $tom_som_dart_runtime_4.extractAnswers(
          model,
          doc,
          label: label,
          path: path,
        );
      },
      'renderAnswers': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'renderAnswers');
        final extracts = D4
            .getRequiredArg<List<$tom_som_dart_runtime_4.SpecAnswerExtract>>(
              positional,
              0,
              'extracts',
              'renderAnswers',
            );
        final options = D4
            .getNamedArgWithDefault<
              $tom_som_dart_runtime_4.SpecAnswerRenderOptions
            >(
              named,
              'options',
              const $tom_som_dart_runtime_4.SpecAnswerRenderOptions(),
            );
        return $tom_som_dart_runtime_4.renderAnswers(
          extracts,
          options: options,
        );
      },
      'isReviewMemberId': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'isReviewMemberId');
        final s = D4.getRequiredArg<String>(
          positional,
          0,
          's',
          'isReviewMemberId',
        );
        return $tom_som_dart_runtime_29.isReviewMemberId(s);
      },
      'isReviewTime': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'isReviewTime');
        final s = D4.getRequiredArg<String>(positional, 0, 's', 'isReviewTime');
        return $tom_som_dart_runtime_29.isReviewTime(s);
      },
      'normalizeReviewTime': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'normalizeReviewTime');
        final at = D4.getRequiredArg<String>(
          positional,
          0,
          'at',
          'normalizeReviewTime',
        );
        return $tom_som_dart_runtime_29.normalizeReviewTime(at);
      },
      'systemReviewTime': (visitor, positional, named, typeArgs) {
        final now = positional.isNotEmpty ? positional[0] as DateTime? : null;
        return $tom_som_dart_runtime_29.systemReviewTime(now);
      },
      'formatCommentBlock': (visitor, positional, named, typeArgs) {
        final id = D4.getRequiredNamedArg<String>(
          named,
          'id',
          'formatCommentBlock',
        );
        final text = D4.getRequiredNamedArg<String>(
          named,
          'text',
          'formatCommentBlock',
        );
        final author = D4.getOptionalNamedArg<String?>(named, 'author');
        final changedAt = D4.getOptionalNamedArg<String?>(named, 'changedAt');
        return $tom_som_dart_runtime_29.formatCommentBlock(
          id: id,
          text: text,
          author: author,
          changedAt: changedAt,
        );
      },
      'formatQuestionBlock': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'formatQuestionBlock');
        final q = D4.getRequiredArg<$tom_som_dart_runtime_29.SpecQuestionDraft>(
          positional,
          0,
          'q',
          'formatQuestionBlock',
        );
        final changedAt = D4.getOptionalNamedArg<String?>(named, 'changedAt');
        return $tom_som_dart_runtime_29.formatQuestionBlock(
          q,
          changedAt: changedAt,
        );
      },
      'applyInlineMarksText': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'applyInlineMarksText');
        final value = D4.getRequiredArg<String>(
          positional,
          0,
          'value',
          'applyInlineMarksText',
        );
        final accept = D4.getRequiredNamedArg<bool>(
          named,
          'accept',
          'applyInlineMarksText',
        );
        return $tom_som_dart_runtime_29.applyInlineMarksText(
          value,
          accept: accept,
        );
      },
      'decideAllMarksText': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'decideAllMarksText');
        final value = D4.getRequiredArg<String>(
          positional,
          0,
          'value',
          'decideAllMarksText',
        );
        final accept = D4.getRequiredNamedArg<bool>(
          named,
          'accept',
          'decideAllMarksText',
        );
        return $tom_som_dart_runtime_29.decideAllMarksText(
          value,
          accept: accept,
        );
      },
      'countAnnotationsText': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'countAnnotationsText');
        final value = D4.getRequiredArg<String>(
          positional,
          0,
          'value',
          'countAnnotationsText',
        );
        return $tom_som_dart_runtime_29.countAnnotationsText(value);
      },
      'annotationIssuesText': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'annotationIssuesText');
        final value = D4.getRequiredArg<String>(
          positional,
          0,
          'value',
          'annotationIssuesText',
        );
        return $tom_som_dart_runtime_29.annotationIssuesText(value);
      },
      'stripAnnotationsText': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'stripAnnotationsText');
        final value = D4.getRequiredArg<String>(
          positional,
          0,
          'value',
          'stripAnnotationsText',
        );
        return $tom_som_dart_runtime_29.stripAnnotationsText(value);
      },
      'markChangeText': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'markChangeText');
        final oldValue = D4.getRequiredArg<String>(
          positional,
          0,
          'oldValue',
          'markChangeText',
        );
        final newValue = D4.getRequiredArg<String>(
          positional,
          1,
          'newValue',
          'markChangeText',
        );
        return $tom_som_dart_runtime_29.markChangeText(oldValue, newValue);
      },
      'mergeReviews': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 3, 'mergeReviews');
        final base = D4.getRequiredArg<dynamic>(
          positional,
          0,
          'base',
          'mergeReviews',
        );
        final copies = D4
            .getRequiredArg<
              List<$tom_som_dart_runtime_30.SpecReviewedCopy<dynamic>>
            >(positional, 1, 'copies', 'mergeReviews');
        final options = D4
            .getRequiredArg<$tom_som_dart_runtime_30.SpecReviewMergeOptions>(
              positional,
              2,
              'options',
              'mergeReviews',
            );
        return $tom_som_dart_runtime_30.mergeReviews<dynamic>(
          base,
          copies,
          options,
        );
      },
      'formFieldChips': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'formFieldChips');
        final field = D4.getRequiredArg<$tom_som_dart_runtime_22.FormFieldSpec>(
          positional,
          0,
          'field',
          'formFieldChips',
        );
        return $tom_som_dart_runtime_3.formFieldChips(field);
      },
      'kindChips': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 3, 'kindChips');
        final codeSpec = D4.getRequiredArg<$tom_som_dart_runtime_22.KindLink?>(
          positional,
          0,
          'codeSpec',
          'kindChips',
        );
        final followUp = D4.getRequiredArg<$tom_som_dart_runtime_22.KindLink?>(
          positional,
          1,
          'followUp',
          'kindChips',
        );
        final noArtifact = D4
            .getRequiredArg<$tom_som_dart_runtime_22.NoArtifactLink?>(
              positional,
              2,
              'noArtifact',
              'kindChips',
            );
        return $tom_som_dart_runtime_3.kindChips(
          codeSpec,
          followUp,
          noArtifact,
        );
      },
      'codeSpecKindChips': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'codeSpecKindChips');
        final link = D4.getRequiredArg<$tom_som_dart_runtime_22.KindLink?>(
          positional,
          0,
          'link',
          'codeSpecKindChips',
        );
        final suppressUnmapped = D4.getNamedArgWithDefault<bool>(
          named,
          'suppressUnmapped',
          false,
        );
        return $tom_som_dart_runtime_3.codeSpecKindChips(
          link,
          suppressUnmapped: suppressUnmapped,
        );
      },
      'followUpKindChips': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'followUpKindChips');
        final link = D4.getRequiredArg<$tom_som_dart_runtime_22.KindLink?>(
          positional,
          0,
          'link',
          'followUpKindChips',
        );
        return $tom_som_dart_runtime_3.followUpKindChips(link);
      },
      'noArtifactChips': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'noArtifactChips');
        final link = D4
            .getRequiredArg<$tom_som_dart_runtime_22.NoArtifactLink?>(
              positional,
              0,
              'link',
              'noArtifactChips',
            );
        return $tom_som_dart_runtime_3.noArtifactChips(link);
      },
      'caseChips': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'caseChips');
        final field = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecField>(
          positional,
          0,
          'field',
          'caseChips',
        );
        return $tom_som_dart_runtime_3.caseChips(field);
      },
      'fieldChips': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'fieldChips');
        final field = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecField>(
          positional,
          0,
          'field',
          'fieldChips',
        );
        return $tom_som_dart_runtime_3.fieldChips(field);
      },
      'linkChips': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'linkChips');
        final node = D4
            .getRequiredArg<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
              positional,
              0,
              'node',
              'linkChips',
            );
        return $tom_som_dart_runtime_3.linkChips(node);
      },
      'oneOfChips': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'oneOfChips');
        final group = D4.getRequiredArg<$tom_som_dart_runtime_22.OneOfGroup>(
          positional,
          0,
          'group',
          'oneOfChips',
        );
        return $tom_som_dart_runtime_3.oneOfChips(group);
      },
      'isHandoffAway': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'isHandoffAway');
        final cls = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecClass>(
          positional,
          0,
          'cls',
          'isHandoffAway',
        );
        final rootType = D4.getRequiredArg<String>(
          positional,
          1,
          'rootType',
          'isHandoffAway',
        );
        final cutAtDetails = D4.getRequiredNamedArg<bool>(
          named,
          'cutAtDetails',
          'isHandoffAway',
        );
        final cutAtMaps = D4.getRequiredNamedArg<bool>(
          named,
          'cutAtMaps',
          'isHandoffAway',
        );
        return $tom_som_dart_runtime_3.isHandoffAway(
          cls,
          rootType,
          cutAtDetails: cutAtDetails,
          cutAtMaps: cutAtMaps,
        );
      },
      'pathToType': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 3, 'pathToType');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'pathToType',
        );
        final rootType = D4.getRequiredArg<String>(
          positional,
          1,
          'rootType',
          'pathToType',
        );
        final targetType = D4.getRequiredArg<String>(
          positional,
          2,
          'targetType',
          'pathToType',
        );
        return $tom_som_dart_runtime_3.pathToType(model, rootType, targetType);
      },
      'codeSpecsClassRouting': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'codeSpecsClassRouting');
        final cls = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecClass>(
          positional,
          0,
          'cls',
          'codeSpecsClassRouting',
        );
        final path = D4.getRequiredArg<String>(
          positional,
          1,
          'path',
          'codeSpecsClassRouting',
        );
        return $tom_som_dart_runtime_5.codeSpecsClassRouting(cls, path);
      },
      'codeSpecsFieldRouting': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'codeSpecsFieldRouting');
        final cls = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecClass>(
          positional,
          0,
          'cls',
          'codeSpecsFieldRouting',
        );
        final field = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecField>(
          positional,
          1,
          'field',
          'codeSpecsFieldRouting',
        );
        return $tom_som_dart_runtime_5.codeSpecsFieldRouting(cls, field);
      },
      'codeSpecsYamlString': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'codeSpecsYamlString');
        final value = D4.getRequiredArg<String>(
          positional,
          0,
          'value',
          'codeSpecsYamlString',
        );
        return $tom_som_dart_runtime_5.codeSpecsYamlString(value);
      },
      'specGenerationUnits': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'specGenerationUnits');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'specGenerationUnits',
        );
        final doc = D4.getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
          positional,
          1,
          'doc',
          'specGenerationUnits',
        );
        return $tom_som_dart_runtime_16.specGenerationUnits(model, doc);
      },
      'specDefaultUnits': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'specDefaultUnits');
        final units = D4
            .getRequiredArg<List<$tom_som_dart_runtime_16.SpecGenerationUnit>>(
              positional,
              0,
              'units',
              'specDefaultUnits',
            );
        final areaCode = D4.getRequiredArg<String>(
          positional,
          1,
          'areaCode',
          'specDefaultUnits',
        );
        return $tom_som_dart_runtime_16.specDefaultUnits(units, areaCode);
      },
      'specImpactWalk': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'specImpactWalk');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'specImpactWalk',
        );
        final documents = D4
            .getRequiredArg<Map<String, $tom_som_dart_runtime_8.SpecDocument>>(
              positional,
              1,
              'documents',
              'specImpactWalk',
            );
        return $tom_som_dart_runtime_17.specImpactWalk(model, documents);
      },
      'specImpactLevel': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 5, 'specImpactLevel');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'specImpactLevel',
        );
        final walk = D4
            .getRequiredArg<List<$tom_som_dart_runtime_17.SpecImpactRootWalk>>(
              positional,
              1,
              'walk',
              'specImpactLevel',
            );
        final listing = D4.getRequiredArg<List<String>>(
          positional,
          2,
          'listing',
          'specImpactLevel',
        );
        final tests = D4
            .getRequiredArg<List<$tom_som_dart_runtime_17.SpecImpactFolder>?>(
              positional,
              3,
              'tests',
              'specImpactLevel',
            );
        final code = D4
            .getRequiredArg<List<$tom_som_dart_runtime_17.SpecImpactFolder>?>(
              positional,
              4,
              'code',
              'specImpactLevel',
            );
        return $tom_som_dart_runtime_17.specImpactLevel(
          model,
          walk,
          listing,
          tests,
          code,
        );
      },
      'specImpactDocumentFiles': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'specImpactDocumentFiles');
        final listing = D4.getRequiredArg<List<String>>(
          positional,
          0,
          'listing',
          'specImpactDocumentFiles',
        );
        return $tom_som_dart_runtime_17.specImpactDocumentFiles(listing);
      },
      'specImpactWalkMarkdown': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'specImpactWalkMarkdown');
        final walk = D4
            .getRequiredArg<List<$tom_som_dart_runtime_17.SpecImpactRootWalk>>(
              positional,
              0,
              'walk',
              'specImpactWalkMarkdown',
            );
        final level = D4
            .getRequiredArg<$tom_som_dart_runtime_17.SpecImpactLevel?>(
              positional,
              1,
              'level',
              'specImpactWalkMarkdown',
            );
        return $tom_som_dart_runtime_17.specImpactWalkMarkdown(walk, level);
      },
      'parseCodeSpecsExtractYaml': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'parseCodeSpecsExtractYaml');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'parseCodeSpecsExtractYaml',
        );
        final source = D4.getNamedArgWithDefault<String>(named, 'source', '');
        return $tom_som_dart_runtime_7.parseCodeSpecsExtractYaml(
          text,
          source: source,
        );
      },
      'somEditabilityFor': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'somEditabilityFor');
        final generated = D4.getRequiredArg<String>(
          positional,
          0,
          'generated',
          'somEditabilityFor',
        );
        final documentVersion = D4.getRequiredArg<String?>(
          positional,
          1,
          'documentVersion',
          'somEditabilityFor',
        );
        return $tom_som_dart_runtime_2.somEditabilityFor(
          generated,
          documentVersion,
        );
      },
      'somWriteStamp': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'somWriteStamp');
        final generated = D4.getRequiredArg<String>(
          positional,
          0,
          'generated',
          'somWriteStamp',
        );
        final documentVersion = D4.getRequiredArg<String?>(
          positional,
          1,
          'documentVersion',
          'somWriteStamp',
        );
        final keepStamp = D4.getNamedArgWithDefault<bool>(
          named,
          'keepStamp',
          false,
        );
        return $tom_som_dart_runtime_2.somWriteStamp(
          generated,
          documentVersion,
          keepStamp: keepStamp,
        );
      },
      'checkSomModelVersion': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'checkSomModelVersion');
        final generated = D4.getRequiredArg<String>(
          positional,
          0,
          'generated',
          'checkSomModelVersion',
        );
        final documentVersion = D4.getRequiredArg<String?>(
          positional,
          1,
          'documentVersion',
          'checkSomModelVersion',
        );
        return $tom_som_dart_runtime_2.checkSomModelVersion(
          generated,
          documentVersion,
        );
      },
      'assembleSpecDocuments': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'assembleSpecDocuments');
        final fragments = D4
            .getRequiredArg<Map<String, $tom_som_dart_runtime_8.SpecDocument>>(
              positional,
              0,
              'fragments',
              'assembleSpecDocuments',
            );
        return $tom_som_dart_runtime_9.assembleSpecDocuments(fragments);
      },
      'specRenditionAnchors': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'specRenditionAnchors');
        final markdown = D4.getRequiredArg<String>(
          positional,
          0,
          'markdown',
          'specRenditionAnchors',
        );
        return $tom_som_dart_runtime_12.specRenditionAnchors(markdown);
      },
      'renderSpecDocumentSet': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'renderSpecDocumentSet');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'renderSpecDocumentSet',
        );
        final members = D4
            .getRequiredArg<
              List<$tom_som_dart_runtime_12.SpecSetRenditionMember>
            >(positional, 1, 'members', 'renderSpecDocumentSet');
        final render = D4.getOptionalNamedArg<Set<String>?>(named, 'render');
        final linkedMarkers = D4.getNamedArgWithDefault<bool>(
          named,
          'linkedMarkers',
          true,
        );
        final generatedParts = D4.getNamedArgWithDefault<bool>(
          named,
          'generatedParts',
          true,
        );
        final headingDivs = D4.getNamedArgWithDefault<bool>(
          named,
          'headingDivs',
          false,
        );
        return $tom_som_dart_runtime_12.renderSpecDocumentSet(
          model,
          members,
          render: render,
          linkedMarkers: linkedMarkers,
          generatedParts: generatedParts,
          headingDivs: headingDivs,
        );
      },
      'syncReport': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'syncReport');
        final set = D4.getRequiredArg<$tom_som_dart_runtime_11.SpecDocumentSet>(
          positional,
          0,
          'set',
          'syncReport',
        );
        final pairs = D4.getOptionalNamedArg<Set<String>?>(named, 'pairs');
        return $tom_som_dart_runtime_11.syncReport(set, pairs: pairs);
      },
      'renameId': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 3, 'renameId');
        final set = D4.getRequiredArg<$tom_som_dart_runtime_11.SpecDocumentSet>(
          positional,
          0,
          'set',
          'renameId',
        );
        final from = D4.getRequiredArg<String>(
          positional,
          1,
          'from',
          'renameId',
        );
        final to = D4.getRequiredArg<String>(positional, 2, 'to', 'renameId');
        return $tom_som_dart_runtime_11.renameId(set, from, to);
      },
      'backfill': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'backfill');
        final set = D4.getRequiredArg<$tom_som_dart_runtime_11.SpecDocumentSet>(
          positional,
          0,
          'set',
          'backfill',
        );
        final pairs = D4.getOptionalNamedArg<Set<String>?>(named, 'pairs');
        final path = D4.getOptionalNamedArg<String?>(named, 'path');
        final dryRun = D4.getNamedArgWithDefault<bool>(named, 'dryRun', false);
        final author = D4.getOptionalNamedArg<String?>(named, 'author');
        final date = D4.getOptionalNamedArg<String?>(named, 'date');
        return $tom_som_dart_runtime_11.backfill(
          set,
          pairs: pairs,
          path: path,
          dryRun: dryRun,
          author: author,
          date: date,
        );
      },
      'prefill': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'prefill');
        final set = D4.getRequiredArg<$tom_som_dart_runtime_11.SpecDocumentSet>(
          positional,
          0,
          'set',
          'prefill',
        );
        final rootType = D4.getRequiredArg<String>(
          positional,
          1,
          'rootType',
          'prefill',
        );
        final name = D4.getOptionalNamedArg<String?>(named, 'name');
        final pairs = D4.getOptionalNamedArg<Set<String>?>(named, 'pairs');
        final date = D4.getOptionalNamedArg<String?>(named, 'date');
        return $tom_som_dart_runtime_11.prefill(
          set,
          rootType,
          name: name,
          pairs: pairs,
          date: date,
        );
      },
      'stripNotationText': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'stripNotationText');
        final value = D4.getRequiredArg<String>(
          positional,
          0,
          'value',
          'stripNotationText',
        );
        final options = D4
            .getRequiredArg<$tom_som_dart_runtime_13.SpecStripOptions>(
              positional,
              1,
              'options',
              'stripNotationText',
            );
        return $tom_som_dart_runtime_13.stripNotationText(value, options);
      },
      'specStripMergeLabel': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'specStripMergeLabel');
        final ref = D4
            .getRequiredArg<$tom_som_dart_runtime_13.SpecStripValueRef>(
              positional,
              0,
              'ref',
              'specStripMergeLabel',
            );
        return $tom_som_dart_runtime_13.specStripMergeLabel(ref);
      },
      'mergeStrippedValue': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 4, 'mergeStrippedValue');
        final o = D4.getRequiredArg<String>(
          positional,
          0,
          'o',
          'mergeStrippedValue',
        );
        final b = D4.getRequiredArg<String>(
          positional,
          1,
          'b',
          'mergeStrippedValue',
        );
        final e = D4.getRequiredArg<String>(
          positional,
          2,
          'e',
          'mergeStrippedValue',
        );
        final pieces = D4
            .getRequiredArg<List<$tom_som_dart_runtime_13.SpecStripPiece>>(
              positional,
              3,
              'pieces',
              'mergeStrippedValue',
            );
        return $tom_som_dart_runtime_13.mergeStrippedValue(o, b, e, pieces);
      },
      'isPlainYamlScalar': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'isPlainYamlScalar');
        final value = D4.getRequiredArg<String>(
          positional,
          0,
          'value',
          'isPlainYamlScalar',
        );
        return $tom_som_dart_runtime_14.isPlainYamlScalar(value);
      },
      'buildSomMetaTree': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'buildSomMetaTree');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'buildSomMetaTree',
        );
        final rootType = D4.getOptionalNamedArg<String?>(named, 'rootType');
        return $tom_som_dart_runtime_20.buildSomMetaTree(
          model,
          rootType: rootType,
        );
      },
      'somMetaNodeDiff': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'somMetaNodeDiff');
        final a = D4.getRequiredArg<$tom_som_dart_runtime_19.SomMetaNode>(
          positional,
          0,
          'a',
          'somMetaNodeDiff',
        );
        final b = D4.getRequiredArg<$tom_som_dart_runtime_19.SomMetaNode>(
          positional,
          1,
          'b',
          'somMetaNodeDiff',
        );
        final at = D4.getNamedArgWithDefault<String>(named, 'at', '<root>');
        return $tom_som_dart_runtime_21.somMetaNodeDiff(a, b, at: at);
      },
      'somModelVersionString': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'somModelVersionString');
        final major = D4.getRequiredArg<int>(
          positional,
          0,
          'major',
          'somModelVersionString',
        );
        final label = D4.getRequiredArg<String?>(
          positional,
          1,
          'label',
          'somModelVersionString',
        );
        return $tom_som_dart_runtime_22.somModelVersionString(major, label);
      },
      'parseStampTimestamp': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'parseStampTimestamp');
        final raw = D4.getRequiredArg<String?>(
          positional,
          0,
          'raw',
          'parseStampTimestamp',
        );
        return $tom_som_dart_runtime_22.parseStampTimestamp(raw);
      },
      'scanNotation': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'scanNotation');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'scanNotation',
        );
        final tomSpecs = D4.getNamedArgWithDefault<bool>(
          named,
          'tomSpecs',
          false,
        );
        return $tom_som_dart_runtime_24.scanNotation(text, tomSpecs: tomSpecs);
      },
      'checkAddNode': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 4, 'checkAddNode');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'checkAddNode',
        );
        final document = D4
            .getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
              positional,
              1,
              'document',
              'checkAddNode',
            );
        final parentPath = D4.getRequiredArg<String>(
          positional,
          2,
          'parentPath',
          'checkAddNode',
        );
        final childSegment = D4.getRequiredArg<String>(
          positional,
          3,
          'childSegment',
          'checkAddNode',
        );
        final itemId = D4.getOptionalNamedArg<String?>(named, 'itemId');
        return $tom_som_dart_runtime_23.checkAddNode(
          model,
          document,
          parentPath,
          childSegment,
          itemId: itemId,
        );
      },
      'specPathJoin': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'specPathJoin');
        final parent = D4.getRequiredArg<String>(
          positional,
          0,
          'parent',
          'specPathJoin',
        );
        final segment = D4.getRequiredArg<String>(
          positional,
          1,
          'segment',
          'specPathJoin',
        );
        return $tom_som_dart_runtime_25.specPathJoin(parent, segment);
      },
      'specPathSegments': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'specPathSegments');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'specPathSegments',
        );
        return $tom_som_dart_runtime_25.specPathSegments(path);
      },
      'specParentPath': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'specParentPath');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'specParentPath',
        );
        return $tom_som_dart_runtime_25.specParentPath(path);
      },
      'listItemPath': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'listItemPath');
        final listPath = D4.getRequiredArg<String>(
          positional,
          0,
          'listPath',
          'listItemPath',
        );
        final seq = D4.getRequiredArg<int>(
          positional,
          1,
          'seq',
          'listItemPath',
        );
        return $tom_som_dart_runtime_25.listItemPath(listPath, seq);
      },
      'splitListItemSegment': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'splitListItemSegment');
        final segment = D4.getRequiredArg<String>(
          positional,
          0,
          'segment',
          'splitListItemSegment',
        );
        return $tom_som_dart_runtime_25.splitListItemSegment(segment);
      },
      'validateLinks': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'validateLinks');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'validateLinks',
        );
        final doc = D4.getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
          positional,
          1,
          'doc',
          'validateLinks',
        );
        return $tom_som_dart_runtime_18.validateLinks(model, doc);
      },
      'deriveFields': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'deriveFields');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'deriveFields',
        );
        final doc = D4.getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
          positional,
          1,
          'doc',
          'deriveFields',
        );
        final marked = D4.getNamedArgWithDefault<bool>(named, 'marked', true);
        final author = D4.getOptionalNamedArg<String?>(named, 'author');
        final at = D4.getOptionalNamedArg<String?>(named, 'at');
        final dryRun = D4.getNamedArgWithDefault<bool>(named, 'dryRun', false);
        final proposeUnbackedRows = D4.getNamedArgWithDefault<bool>(
          named,
          'proposeUnbackedRows',
          true,
        );
        final baseline = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_8.SpecDocument?>(
              named,
              'baseline',
            );
        final scope = D4.coerceListOrNull<String>(named['scope'], 'scope');
        return $tom_som_dart_runtime_18.deriveFields(
          model,
          doc,
          marked: marked,
          author: author,
          at: at,
          dryRun: dryRun,
          proposeUnbackedRows: proposeUnbackedRows,
          baseline: baseline,
          scope: scope,
        );
      },
      'specSameAsBindings': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'specSameAsBindings');
        final refl = D4.getRequiredArg<$tom_som_dart_runtime_28.SpecReflection>(
          positional,
          0,
          'refl',
          'specSameAsBindings',
        );
        final rootType = D4.getRequiredArg<String>(
          positional,
          1,
          'rootType',
          'specSameAsBindings',
        );
        return $tom_som_dart_runtime_26.specSameAsBindings(refl, rootType);
      },
      'specSectionPositions': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'specSectionPositions');
        final refl = D4.getRequiredArg<$tom_som_dart_runtime_28.SpecReflection>(
          positional,
          0,
          'refl',
          'specSectionPositions',
        );
        final rootType = D4.getRequiredArg<String>(
          positional,
          1,
          'rootType',
          'specSectionPositions',
        );
        return $tom_som_dart_runtime_26.specSectionPositions(refl, rootType);
      },
      'encodeTwoLetterDate': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'encodeTwoLetterDate');
        final date = D4.getRequiredArg<DateTime>(
          positional,
          0,
          'date',
          'encodeTwoLetterDate',
        );
        return $tom_som_dart_runtime_32.encodeTwoLetterDate(date);
      },
      'sectionIdPatternPrefix': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'sectionIdPatternPrefix');
        final pattern = D4.getRequiredArg<String>(
          positional,
          0,
          'pattern',
          'sectionIdPatternPrefix',
        );
        return $tom_som_dart_runtime_32.sectionIdPatternPrefix(pattern);
      },
      'effectiveListItemSectionId': (visitor, positional, named, typeArgs) {
        final storedId = D4.getRequiredNamedArg<String?>(
          named,
          'storedId',
          'effectiveListItemSectionId',
        );
        final pattern = D4.getRequiredNamedArg<String?>(
          named,
          'pattern',
          'effectiveListItemSectionId',
        );
        final position = D4.getRequiredNamedArg<int>(
          named,
          'position',
          'effectiveListItemSectionId',
        );
        final fallbackStem = D4.getRequiredNamedArg<String>(
          named,
          'fallbackStem',
          'effectiveListItemSectionId',
        );
        return $tom_som_dart_runtime_32.effectiveListItemSectionId(
          storedId: storedId,
          pattern: pattern,
          position: position,
          fallbackStem: fallbackStem,
        );
      },
      'generateListItemSectionId': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 3, 'generateListItemSectionId');
        final pattern = D4.getRequiredArg<String>(
          positional,
          0,
          'pattern',
          'generateListItemSectionId',
        );
        final date = D4.getRequiredArg<DateTime>(
          positional,
          1,
          'date',
          'generateListItemSectionId',
        );
        final existingIds = D4.getRequiredArg<Iterable<String>>(
          positional,
          2,
          'existingIds',
          'generateListItemSectionId',
        );
        return $tom_som_dart_runtime_32.generateListItemSectionId(
          pattern,
          date,
          existingIds,
        );
      },
      'validateSpecDocument': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 3, 'validateSpecDocument');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'validateSpecDocument',
        );
        final document = D4
            .getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
              positional,
              1,
              'document',
              'validateSpecDocument',
            );
        final schema = D4
            .getRequiredArg<$tom_som_dart_runtime_1.DocSpecsSchema>(
              positional,
              2,
              'schema',
              'validateSpecDocument',
            );
        final rootType = D4.getOptionalNamedArg<String?>(named, 'rootType');
        return $tom_som_dart_runtime_31.validateSpecDocument(
          model,
          document,
          schema,
          rootType: rootType,
        );
      },
      'somTypedReading': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'somTypedReading');
        final raw = D4.getRequiredArg<String?>(
          positional,
          0,
          'raw',
          'somTypedReading',
        );
        return $tom_som_dart_runtime_35.somTypedReading(raw);
      },
      'somParseInt': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'somParseInt');
        final raw = D4.getRequiredArg<String?>(
          positional,
          0,
          'raw',
          'somParseInt',
        );
        return $tom_som_dart_runtime_35.somParseInt(raw);
      },
      'somFormatInt': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'somFormatInt');
        final value = D4.getRequiredArg<int?>(
          positional,
          0,
          'value',
          'somFormatInt',
        );
        return $tom_som_dart_runtime_35.somFormatInt(value);
      },
      'somParseDouble': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'somParseDouble');
        final raw = D4.getRequiredArg<String?>(
          positional,
          0,
          'raw',
          'somParseDouble',
        );
        return $tom_som_dart_runtime_35.somParseDouble(raw);
      },
      'somFormatDouble': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'somFormatDouble');
        final value = D4.getRequiredArg<double?>(
          positional,
          0,
          'value',
          'somFormatDouble',
        );
        return $tom_som_dart_runtime_35.somFormatDouble(value);
      },
      'somParseNum': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'somParseNum');
        final raw = D4.getRequiredArg<String?>(
          positional,
          0,
          'raw',
          'somParseNum',
        );
        return $tom_som_dart_runtime_35.somParseNum(raw);
      },
      'somFormatNum': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'somFormatNum');
        final value = D4.getRequiredArg<num?>(
          positional,
          0,
          'value',
          'somFormatNum',
        );
        return $tom_som_dart_runtime_35.somFormatNum(value);
      },
      'somParseBool': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'somParseBool');
        final raw = D4.getRequiredArg<String?>(
          positional,
          0,
          'raw',
          'somParseBool',
        );
        return $tom_som_dart_runtime_35.somParseBool(raw);
      },
      'somFormatBool': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'somFormatBool');
        final value = D4.getRequiredArg<bool?>(
          positional,
          0,
          'value',
          'somFormatBool',
        );
        return $tom_som_dart_runtime_35.somFormatBool(value);
      },
      'somParseEnumName': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'somParseEnumName');
        final raw = D4.getRequiredArg<String?>(
          positional,
          0,
          'raw',
          'somParseEnumName',
        );
        final values = D4.getRequiredArg<List<String>>(
          positional,
          1,
          'values',
          'somParseEnumName',
        );
        return $tom_som_dart_runtime_35.somParseEnumName(raw, values);
      },
      'somFormatEnumName': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'somFormatEnumName');
        final name = D4.getRequiredArg<String?>(
          positional,
          0,
          'name',
          'somFormatEnumName',
        );
        final values = D4.getRequiredArg<List<String>>(
          positional,
          1,
          'values',
          'somFormatEnumName',
        );
        return $tom_som_dart_runtime_35.somFormatEnumName(name, values);
      },
      'somScalarBase': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'somScalarBase');
        final typeName = D4.getRequiredArg<String?>(
          positional,
          0,
          'typeName',
          'somScalarBase',
        );
        return $tom_som_dart_runtime_35.somScalarBase(typeName);
      },
      'somTypedTextReadable': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'somTypedTextReadable');
        final typeName = D4.getRequiredArg<String?>(
          positional,
          0,
          'typeName',
          'somTypedTextReadable',
        );
        final raw = D4.getRequiredArg<String?>(
          positional,
          1,
          'raw',
          'somTypedTextReadable',
        );
        return $tom_som_dart_runtime_35.somTypedTextReadable(typeName, raw);
      },
      'somIsTypedField': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'somIsTypedField');
        final typeName = D4.getRequiredArg<String?>(
          positional,
          0,
          'typeName',
          'somIsTypedField',
        );
        final enumValues = D4.getRequiredArg<List<String>>(
          positional,
          1,
          'enumValues',
          'somIsTypedField',
        );
        return $tom_som_dart_runtime_35.somIsTypedField(typeName, enumValues);
      },
      'validateDocument': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'validateDocument');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'validateDocument',
        );
        final doc = D4.getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
          positional,
          1,
          'doc',
          'validateDocument',
        );
        return $tom_som_dart_runtime_36.validateDocument(model, doc);
      },
      'specDerivedNumbers': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'specDerivedNumbers');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'specDerivedNumbers',
        );
        final doc = D4.getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
          positional,
          1,
          'doc',
          'specDerivedNumbers',
        );
        final readProposed = D4.getNamedArgWithDefault<bool>(
          named,
          'readProposed',
          false,
        );
        return $tom_som_dart_runtime_36.specDerivedNumbers(
          model,
          doc,
          readProposed: readProposed,
        );
      },
      'deprecatedFieldFindings': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'deprecatedFieldFindings');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'deprecatedFieldFindings',
        );
        final doc = D4.getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
          positional,
          1,
          'doc',
          'deprecatedFieldFindings',
        );
        return $tom_som_dart_runtime_36.deprecatedFieldFindings(model, doc);
      },
    };
  }

  /// Returns a map of global function names to their canonical source URIs.
  ///
  /// Used for deduplication when the same function is exported through
  /// multiple barrels (e.g., tom_core_kernel and tom_core_server).
  static Map<String, String> globalFunctionSourceUris() {
    return {
      'docSpecsIdTransform':
          'package:tom_som_dart_runtime/src/docspecs_validator.dart',
      'bindDocSpecsMarkdown':
          'package:tom_som_dart_runtime/src/docspecs_validator.dart',
      'extractAnswers': 'package:tom_som_dart_runtime/src/spec_answers.dart',
      'renderAnswers': 'package:tom_som_dart_runtime/src/spec_answers.dart',
      'isReviewMemberId':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'isReviewTime':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'normalizeReviewTime':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'systemReviewTime':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'formatCommentBlock':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'formatQuestionBlock':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'applyInlineMarksText':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'decideAllMarksText':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'countAnnotationsText':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'annotationIssuesText':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'stripAnnotationsText':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'markChangeText':
          'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'mergeReviews': 'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'formFieldChips':
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
      'kindChips':
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
      'codeSpecKindChips':
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
      'followUpKindChips':
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
      'noArtifactChips':
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
      'caseChips':
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
      'fieldChips':
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
      'linkChips':
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
      'oneOfChips':
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
      'isHandoffAway':
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
      'pathToType':
          'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
      'codeSpecsClassRouting':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'codeSpecsFieldRouting':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'codeSpecsYamlString':
          'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'specGenerationUnits':
          'package:tom_som_dart_runtime/src/spec_generation_units.dart',
      'specDefaultUnits':
          'package:tom_som_dart_runtime/src/spec_generation_units.dart',
      'specImpactWalk':
          'package:tom_som_dart_runtime/src/spec_impact_walk.dart',
      'specImpactLevel':
          'package:tom_som_dart_runtime/src/spec_impact_walk.dart',
      'specImpactDocumentFiles':
          'package:tom_som_dart_runtime/src/spec_impact_walk.dart',
      'specImpactWalkMarkdown':
          'package:tom_som_dart_runtime/src/spec_impact_walk.dart',
      'parseCodeSpecsExtractYaml':
          'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
      'somEditabilityFor': 'package:tom_som_dart_runtime/src/som_facade.dart',
      'somWriteStamp': 'package:tom_som_dart_runtime/src/som_facade.dart',
      'checkSomModelVersion':
          'package:tom_som_dart_runtime/src/som_facade.dart',
      'assembleSpecDocuments':
          'package:tom_som_dart_runtime/src/spec_document_assembly.dart',
      'specRenditionAnchors':
          'package:tom_som_dart_runtime/src/spec_document_set_rendition.dart',
      'renderSpecDocumentSet':
          'package:tom_som_dart_runtime/src/spec_document_set_rendition.dart',
      'syncReport': 'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'renameId': 'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'backfill': 'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'prefill': 'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'stripNotationText':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'specStripMergeLabel':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'mergeStrippedValue':
          'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'isPlainYamlScalar':
          'package:tom_som_dart_runtime/src/spec_document_yaml.dart',
      'buildSomMetaTree':
          'package:tom_som_dart_runtime/src/spec_meta_bridge.dart',
      'somMetaNodeDiff': 'package:tom_som_dart_runtime/src/spec_meta_diff.dart',
      'somModelVersionString':
          'package:tom_som_dart_runtime/src/spec_model.dart',
      'parseStampTimestamp': 'package:tom_som_dart_runtime/src/spec_model.dart',
      'scanNotation': 'package:tom_som_dart_runtime/src/spec_notation.dart',
      'checkAddNode':
          'package:tom_som_dart_runtime/src/spec_node_creation.dart',
      'specPathJoin': 'package:tom_som_dart_runtime/src/spec_paths.dart',
      'specPathSegments': 'package:tom_som_dart_runtime/src/spec_paths.dart',
      'specParentPath': 'package:tom_som_dart_runtime/src/spec_paths.dart',
      'listItemPath': 'package:tom_som_dart_runtime/src/spec_paths.dart',
      'splitListItemSegment':
          'package:tom_som_dart_runtime/src/spec_paths.dart',
      'validateLinks':
          'package:tom_som_dart_runtime/src/spec_links_validator.dart',
      'deriveFields':
          'package:tom_som_dart_runtime/src/spec_links_validator.dart',
      'specSameAsBindings': 'package:tom_som_dart_runtime/src/spec_place.dart',
      'specSectionPositions':
          'package:tom_som_dart_runtime/src/spec_place.dart',
      'encodeTwoLetterDate':
          'package:tom_som_dart_runtime/src/spec_section_id.dart',
      'sectionIdPatternPrefix':
          'package:tom_som_dart_runtime/src/spec_section_id.dart',
      'effectiveListItemSectionId':
          'package:tom_som_dart_runtime/src/spec_section_id.dart',
      'generateListItemSectionId':
          'package:tom_som_dart_runtime/src/spec_section_id.dart',
      'validateSpecDocument':
          'package:tom_som_dart_runtime/src/spec_schema_validation.dart',
      'somTypedReading':
          'package:tom_som_dart_runtime/src/spec_typed_values.dart',
      'somParseInt': 'package:tom_som_dart_runtime/src/spec_typed_values.dart',
      'somFormatInt': 'package:tom_som_dart_runtime/src/spec_typed_values.dart',
      'somParseDouble':
          'package:tom_som_dart_runtime/src/spec_typed_values.dart',
      'somFormatDouble':
          'package:tom_som_dart_runtime/src/spec_typed_values.dart',
      'somParseNum': 'package:tom_som_dart_runtime/src/spec_typed_values.dart',
      'somFormatNum': 'package:tom_som_dart_runtime/src/spec_typed_values.dart',
      'somParseBool': 'package:tom_som_dart_runtime/src/spec_typed_values.dart',
      'somFormatBool':
          'package:tom_som_dart_runtime/src/spec_typed_values.dart',
      'somParseEnumName':
          'package:tom_som_dart_runtime/src/spec_typed_values.dart',
      'somFormatEnumName':
          'package:tom_som_dart_runtime/src/spec_typed_values.dart',
      'somScalarBase':
          'package:tom_som_dart_runtime/src/spec_typed_values.dart',
      'somTypedTextReadable':
          'package:tom_som_dart_runtime/src/spec_typed_values.dart',
      'somIsTypedField':
          'package:tom_som_dart_runtime/src/spec_typed_values.dart',
      'validateDocument':
          'package:tom_som_dart_runtime/src/spec_validator.dart',
      'specDerivedNumbers':
          'package:tom_som_dart_runtime/src/spec_validator.dart',
      'deprecatedFieldFindings':
          'package:tom_som_dart_runtime/src/spec_validator.dart',
    };
  }

  /// Returns a map of global function names to their display signatures.
  static Map<String, String> globalFunctionSignatures() {
    return {
      'docSpecsIdTransform': 'String docSpecsIdTransform(String id)',
      'bindDocSpecsMarkdown':
          'SpecMarkdownResult bindDocSpecsMarkdown(SpecModel model, SpecDocument document, String text)',
      'extractAnswers':
          'SpecAnswerExtract extractAnswers(SpecModel model, SpecDocument doc, {required String label, String? path})',
      'renderAnswers':
          'String renderAnswers(List<SpecAnswerExtract> extracts, {SpecAnswerRenderOptions options = const SpecAnswerRenderOptions()})',
      'isReviewMemberId': 'bool isReviewMemberId(String s)',
      'isReviewTime': 'bool isReviewTime(String s)',
      'normalizeReviewTime': 'String normalizeReviewTime(String at)',
      'systemReviewTime': 'String systemReviewTime([DateTime? now])',
      'formatCommentBlock':
          'List<String> formatCommentBlock({required String id, required String text, String? author, String? changedAt})',
      'formatQuestionBlock':
          'List<String> formatQuestionBlock(SpecQuestionDraft q, {String? changedAt})',
      'applyInlineMarksText':
          'String applyInlineMarksText(String value, {required bool accept})',
      'decideAllMarksText':
          'String decideAllMarksText(String value, {required bool accept})',
      'countAnnotationsText': 'int countAnnotationsText(String value)',
      'annotationIssuesText': 'List<String> annotationIssuesText(String value)',
      'stripAnnotationsText': 'String stripAnnotationsText(String value)',
      'markChangeText':
          'SpecMarkedChange markChangeText(String oldValue, String newValue)',
      'mergeReviews':
          'SpecReviewMergeResult<D> mergeReviews(D base, List<SpecReviewedCopy<D>> copies, SpecReviewMergeOptions options)',
      'formFieldChips': 'List<SpecChip> formFieldChips(FormFieldSpec field)',
      'kindChips':
          'List<SpecChip> kindChips(KindLink? codeSpec, KindLink? followUp, NoArtifactLink? noArtifact)',
      'codeSpecKindChips':
          'List<SpecChip> codeSpecKindChips(KindLink? link, {bool suppressUnmapped = false})',
      'followUpKindChips': 'List<SpecChip> followUpKindChips(KindLink? link)',
      'noArtifactChips': 'List<SpecChip> noArtifactChips(NoArtifactLink? link)',
      'caseChips': 'List<SpecChip> caseChips(SpecField field)',
      'fieldChips': 'List<SpecChip> fieldChips(SpecField field)',
      'linkChips': 'List<SpecChip> linkChips(AnnotatedSpecNode node)',
      'oneOfChips': 'List<SpecChip> oneOfChips(OneOfGroup group)',
      'isHandoffAway':
          'bool isHandoffAway(SpecClass cls, String rootType, {required bool cutAtDetails, required bool cutAtMaps})',
      'pathToType':
          'Set<String> pathToType(SpecModel model, String rootType, String targetType)',
      'codeSpecsClassRouting':
          'CodeSpecsRouting codeSpecsClassRouting(SpecClass cls, String path)',
      'codeSpecsFieldRouting':
          'CodeSpecsRouting? codeSpecsFieldRouting(SpecClass cls, SpecField field)',
      'codeSpecsYamlString': 'String codeSpecsYamlString(String value)',
      'specGenerationUnits':
          'List<SpecGenerationUnit> specGenerationUnits(SpecModel model, SpecDocument doc)',
      'specDefaultUnits':
          'List<String> specDefaultUnits(List<SpecGenerationUnit> units, String areaCode)',
      'specImpactWalk':
          'List<SpecImpactRootWalk> specImpactWalk(SpecModel model, Map<String, SpecDocument> documents)',
      'specImpactLevel':
          'SpecImpactLevel specImpactLevel(SpecModel model, List<SpecImpactRootWalk> walk, List<String> listing, List<SpecImpactFolder>? tests, List<SpecImpactFolder>? code)',
      'specImpactDocumentFiles':
          'List<String> specImpactDocumentFiles(List<String> listing)',
      'specImpactWalkMarkdown':
          'String specImpactWalkMarkdown(List<SpecImpactRootWalk> walk, SpecImpactLevel? level)',
      'parseCodeSpecsExtractYaml':
          'CodeSpecsExtract parseCodeSpecsExtractYaml(String text, {String source = \'\'})',
      'somEditabilityFor':
          'SomEditability somEditabilityFor(String generated, String? documentVersion)',
      'somWriteStamp':
          'String? somWriteStamp(String generated, String? documentVersion, {bool keepStamp = false})',
      'checkSomModelVersion':
          'void checkSomModelVersion(String generated, String? documentVersion)',
      'assembleSpecDocuments':
          'SpecDocumentAssembly assembleSpecDocuments(Map<String, SpecDocument> fragments)',
      'specRenditionAnchors':
          'Set<String> specRenditionAnchors(String markdown)',
      'renderSpecDocumentSet':
          'Map<String, String> renderSpecDocumentSet(SpecModel model, List<SpecSetRenditionMember> members, {Set<String>? render, bool linkedMarkers = true, bool generatedParts = true, bool headingDivs = false})',
      'syncReport':
          'SpecSyncReport syncReport(SpecDocumentSet set, {Set<String>? pairs})',
      'renameId':
          'List<SpecRenameChange> renameId(SpecDocumentSet set, String from, String to)',
      'backfill':
          'SpecBackfillResult backfill(SpecDocumentSet set, {Set<String>? pairs, String? path, bool dryRun = false, String? author, String? date})',
      'prefill':
          'SpecPrefillResult prefill(SpecDocumentSet set, String rootType, {String? name, Set<String>? pairs, String? date})',
      'stripNotationText':
          'SpecStripTextResult stripNotationText(String value, SpecStripOptions options)',
      'specStripMergeLabel':
          'String specStripMergeLabel(SpecStripValueRef ref)',
      'mergeStrippedValue':
          'SpecStripValueMerge mergeStrippedValue(String o, String b, String e, List<SpecStripPiece> pieces)',
      'isPlainYamlScalar': 'bool isPlainYamlScalar(String value)',
      'buildSomMetaTree':
          'SomMetaTree buildSomMetaTree(SpecModel model, {String? rootType})',
      'somMetaNodeDiff':
          'String? somMetaNodeDiff(SomMetaNode a, SomMetaNode b, {String at = \'<root>\'})',
      'somModelVersionString':
          'String somModelVersionString(int major, String? label)',
      'parseStampTimestamp': 'DateTime? parseStampTimestamp(String? raw)',
      'scanNotation':
          'NotationScan scanNotation(String text, {bool tomSpecs = false})',
      'checkAddNode':
          'SpecCreationError? checkAddNode(SpecModel model, SpecDocument document, String parentPath, String childSegment, {String? itemId})',
      'specPathJoin': 'String specPathJoin(String parent, String segment)',
      'specPathSegments': 'List<String> specPathSegments(String path)',
      'specParentPath': 'String specParentPath(String path)',
      'listItemPath': 'String listItemPath(String listPath, int seq)',
      'splitListItemSegment':
          '({String base, int seq})? splitListItemSegment(String segment)',
      'validateLinks':
          'List<SpecValidationError> validateLinks(SpecModel model, SpecDocument doc)',
      'deriveFields':
          'SpecDeriveResult deriveFields(SpecModel model, SpecDocument doc, {bool marked = true, String? author, String? at, bool dryRun = false, bool proposeUnbackedRows = true, SpecDocument? baseline, Iterable<String>? scope})',
      'specSameAsBindings':
          'List<SpecSameAsBinding> specSameAsBindings(SpecReflection refl, String rootType)',
      'specSectionPositions':
          'List<SpecSectionPosition> specSectionPositions(SpecReflection refl, String rootType)',
      'encodeTwoLetterDate': 'String encodeTwoLetterDate(DateTime date)',
      'sectionIdPatternPrefix': 'String sectionIdPatternPrefix(String pattern)',
      'effectiveListItemSectionId':
          'String effectiveListItemSectionId({required String? storedId, required String? pattern, required int position, required String fallbackStem})',
      'generateListItemSectionId':
          'String generateListItemSectionId(String pattern, DateTime date, Iterable<String> existingIds)',
      'validateSpecDocument':
          'List<DocSpecsViolation> validateSpecDocument(SpecModel model, SpecDocument document, DocSpecsSchema schema, {String? rootType})',
      'somTypedReading': 'String? somTypedReading(String? raw)',
      'somParseInt': 'int? somParseInt(String? raw)',
      'somFormatInt': 'String somFormatInt(int? value)',
      'somParseDouble': 'double? somParseDouble(String? raw)',
      'somFormatDouble': 'String somFormatDouble(double? value)',
      'somParseNum': 'num? somParseNum(String? raw)',
      'somFormatNum': 'String somFormatNum(num? value)',
      'somParseBool': 'bool? somParseBool(String? raw)',
      'somFormatBool': 'String somFormatBool(bool? value)',
      'somParseEnumName':
          'String? somParseEnumName(String? raw, List<String> values)',
      'somFormatEnumName':
          'String somFormatEnumName(String? name, List<String> values)',
      'somScalarBase': 'String? somScalarBase(String? typeName)',
      'somTypedTextReadable':
          'bool somTypedTextReadable(String? typeName, String? raw)',
      'somIsTypedField':
          'bool somIsTypedField(String? typeName, List<String> enumValues)',
      'validateDocument':
          'List<SpecValidationError> validateDocument(SpecModel model, SpecDocument doc)',
      'specDerivedNumbers':
          'List<({String field, String path, String value})> specDerivedNumbers(SpecModel model, SpecDocument doc, {bool readProposed = false})',
      'deprecatedFieldFindings':
          'List<SpecDeprecatedField> deprecatedFieldFindings(SpecModel model, SpecDocument doc)',
    };
  }

  /// Returns the list of canonical source library URIs.
  ///
  /// These are the actual source locations of all elements in this bridge,
  /// used for deduplication when the same libraries are exported through
  /// multiple barrels.
  static List<String> sourceLibraries() {
    return [
      'package:tom_som_dart_runtime/src/docspecs_validator.dart',
      'package:tom_som_dart_runtime/src/som_facade.dart',
      'package:tom_som_dart_runtime/src/spec_annotation_display.dart',
      'package:tom_som_dart_runtime/src/spec_answers.dart',
      'package:tom_som_dart_runtime/src/spec_codespecs_extract.dart',
      'package:tom_som_dart_runtime/src/spec_codespecs_gate.dart',
      'package:tom_som_dart_runtime/src/spec_codespecs_records.dart',
      'package:tom_som_dart_runtime/src/spec_document.dart',
      'package:tom_som_dart_runtime/src/spec_document_assembly.dart',
      'package:tom_som_dart_runtime/src/spec_document_markdown.dart',
      'package:tom_som_dart_runtime/src/spec_document_set.dart',
      'package:tom_som_dart_runtime/src/spec_document_set_rendition.dart',
      'package:tom_som_dart_runtime/src/spec_document_strip.dart',
      'package:tom_som_dart_runtime/src/spec_document_yaml.dart',
      'package:tom_som_dart_runtime/src/spec_editor.dart',
      'package:tom_som_dart_runtime/src/spec_generation_units.dart',
      'package:tom_som_dart_runtime/src/spec_impact_walk.dart',
      'package:tom_som_dart_runtime/src/spec_links_validator.dart',
      'package:tom_som_dart_runtime/src/spec_meta.dart',
      'package:tom_som_dart_runtime/src/spec_meta_bridge.dart',
      'package:tom_som_dart_runtime/src/spec_meta_diff.dart',
      'package:tom_som_dart_runtime/src/spec_model.dart',
      'package:tom_som_dart_runtime/src/spec_node_creation.dart',
      'package:tom_som_dart_runtime/src/spec_notation.dart',
      'package:tom_som_dart_runtime/src/spec_paths.dart',
      'package:tom_som_dart_runtime/src/spec_place.dart',
      'package:tom_som_dart_runtime/src/spec_query.dart',
      'package:tom_som_dart_runtime/src/spec_reflection.dart',
      'package:tom_som_dart_runtime/src/spec_review_annotations.dart',
      'package:tom_som_dart_runtime/src/spec_review_merge.dart',
      'package:tom_som_dart_runtime/src/spec_schema_validation.dart',
      'package:tom_som_dart_runtime/src/spec_section_id.dart',
      'package:tom_som_dart_runtime/src/spec_serialization_order.dart',
      'package:tom_som_dart_runtime/src/spec_text_pattern.dart',
      'package:tom_som_dart_runtime/src/spec_typed_values.dart',
      'package:tom_som_dart_runtime/src/spec_validator.dart',
    ];
  }

  /// Returns the import statement needed for D4rt scripts.
  ///
  /// Use this in your D4rt initialization script to make all
  /// bridged classes available to scripts.
  static String getImportBlock() {
    return "import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';";
  }

  /// Returns barrel import URIs for sub-packages discovered through re-exports.
  ///
  /// When a module follows re-exports into sub-packages (e.g., dcli re-exports
  /// dcli_core), D4rt scripts may import those sub-packages directly.
  /// These barrels need to be registered with the interpreter separately
  /// so that module resolution finds content for those URIs.
  static List<String> subPackageBarrels() {
    return [];
  }

  /// Returns a list of bridged enum names.
  static List<String> get enumNames => [
    'DocSpecsViolationRule',
    'SpecAnswerKind',
    'SpecReviewAnnotationKind',
    'SpecMarkKind',
    'SpecVote',
    'SpecMarkDecision',
    'SpecChipRole',
    'CodeSpecsRoutingVerdict',
    'SpecImpactRowKind',
    'CodeSpecsGateCheck',
    'CodeSpecsGateVerdict',
    'SomEditability',
    'SpecMarkdownRejectReason',
    'SpecSyncCode',
    'SpecSyncResolution',
    'SpecSyncHolder',
    'SpecDocumentSetRefusal',
    'SomMetaKind',
    'SpecFieldKind',
    'NotationElementType',
    'NotationSeverity',
    'NotationFindingCode',
    'SpecCreationCode',
    'SpecPlaceKind',
    'SpecPlaceProblem',
    'SpecStateFilter',
    'SpecNodeKind',
    'SpecValidationCode',
  ];
}

// =============================================================================
// DocSpecsViolation Bridge
// =============================================================================

BridgedClass _createDocSpecsViolationBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_1.DocSpecsViolation,
    name: 'DocSpecsViolation',
    isAssignable: (v) => v is $tom_som_dart_runtime_1.DocSpecsViolation,
    constructors: {
      '': (visitor, positional, named) {
        final rule = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_1.DocSpecsViolationRule>(
              named,
              'rule',
              'DocSpecsViolation',
            );
        final line = D4.getRequiredNamedArg<int>(
          named,
          'line',
          'DocSpecsViolation',
        );
        final message = D4.getRequiredNamedArg<String>(
          named,
          'message',
          'DocSpecsViolation',
        );
        final sectionId = D4.getOptionalNamedArg<String?>(named, 'sectionId');
        final path = D4.getOptionalNamedArg<String?>(named, 'path');
        return $tom_som_dart_runtime_1.DocSpecsViolation(
          rule: rule,
          line: line,
          message: message,
          sectionId: sectionId,
          path: path,
        );
      },
    },
    getters: {
      'rule': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsViolation>(
            target,
            'DocSpecsViolation',
          )
          .rule,
      'sectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsViolation>(
            target,
            'DocSpecsViolation',
          )
          .sectionId,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsViolation>(
            target,
            'DocSpecsViolation',
          )
          .path,
      'line': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsViolation>(
            target,
            'DocSpecsViolation',
          )
          .line,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsViolation>(
            target,
            'DocSpecsViolation',
          )
          .message,
      'isWarning': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsViolation>(
            target,
            'DocSpecsViolation',
          )
          .isWarning,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_1.DocSpecsViolation>(
          target,
          'DocSpecsViolation',
        );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'DocSpecsViolation({required DocSpecsViolationRule rule, required int line, required String message, String? sectionId, String? path})',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'rule': 'DocSpecsViolationRule get rule',
      'sectionId': 'String? get sectionId',
      'path': 'String? get path',
      'line': 'int get line',
      'message': 'String get message',
      'isWarning': 'bool get isWarning',
    },
  );
}

// =============================================================================
// DocSpecsSection Bridge
// =============================================================================

BridgedClass _createDocSpecsSectionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_1.DocSpecsSection,
    name: 'DocSpecsSection',
    isAssignable: (v) => v is $tom_som_dart_runtime_1.DocSpecsSection,
    constructors: {
      '': (visitor, positional, named) {
        final id = D4.getRequiredNamedArg<String?>(
          named,
          'id',
          'DocSpecsSection',
        );
        final title = D4.getRequiredNamedArg<String>(
          named,
          'title',
          'DocSpecsSection',
        );
        final level = D4.getRequiredNamedArg<int>(
          named,
          'level',
          'DocSpecsSection',
        );
        final line = D4.getRequiredNamedArg<int>(
          named,
          'line',
          'DocSpecsSection',
        );
        return $tom_som_dart_runtime_1.DocSpecsSection(
          id: id,
          title: title,
          level: level,
          line: line,
        );
      },
    },
    getters: {
      'id': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSection>(
            target,
            'DocSpecsSection',
          )
          .id,
      'title': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSection>(
            target,
            'DocSpecsSection',
          )
          .title,
      'level': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSection>(
            target,
            'DocSpecsSection',
          )
          .level,
      'line': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSection>(
            target,
            'DocSpecsSection',
          )
          .line,
      'bodyLines': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSection>(
            target,
            'DocSpecsSection',
          )
          .bodyLines,
      'children': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSection>(
            target,
            'DocSpecsSection',
          )
          .children,
      'bodyStartLine': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSection>(
            target,
            'DocSpecsSection',
          )
          .bodyStartLine,
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSection>(
            target,
            'DocSpecsSection',
          )
          .text,
    },
    constructorSignatures: {
      '': 'DocSpecsSection({required String? id, required String title, required int level, required int line})',
    },
    getterSignatures: {
      'id': 'String? get id',
      'title': 'String get title',
      'level': 'int get level',
      'line': 'int get line',
      'bodyLines': 'List<String> get bodyLines',
      'children': 'List<DocSpecsSection> get children',
      'bodyStartLine': 'int get bodyStartLine',
      'text': 'String get text',
    },
  );
}

// =============================================================================
// DocSpecsDocument Bridge
// =============================================================================

BridgedClass _createDocSpecsDocumentBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_1.DocSpecsDocument,
    name: 'DocSpecsDocument',
    isAssignable: (v) => v is $tom_som_dart_runtime_1.DocSpecsDocument,
    constructors: {},
    getters: {
      'declaredSchema': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsDocument>(
            target,
            'DocSpecsDocument',
          )
          .declaredSchema,
      'sections': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsDocument>(
            target,
            'DocSpecsDocument',
          )
          .sections,
      'violations': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsDocument>(
            target,
            'DocSpecsDocument',
          )
          .violations,
      'allSections': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsDocument>(
            target,
            'DocSpecsDocument',
          )
          .allSections,
    },
    setters: {
      'declaredSchema': (visitor, target, value) =>
          D4
              .validateTarget<$tom_som_dart_runtime_1.DocSpecsDocument>(
                target,
                'DocSpecsDocument',
              )
              .declaredSchema = D4.extractBridgedArgOrNull<String>(
            value,
            'declaredSchema',
          ),
    },
    staticMethods: {
      'parse': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'parse');
        final text = D4.getRequiredArg<String>(positional, 0, 'text', 'parse');
        return $tom_som_dart_runtime_1.DocSpecsDocument.parse(text);
      },
      'stripOwnAnchor': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'stripOwnAnchor');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'stripOwnAnchor',
        );
        final id = D4.getRequiredArg<String>(
          positional,
          1,
          'id',
          'stripOwnAnchor',
        );
        return $tom_som_dart_runtime_1.DocSpecsDocument.stripOwnAnchor(
          text,
          id,
        );
      },
      'replaceSectionBody': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 3, 'replaceSectionBody');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'replaceSectionBody',
        );
        final sectionId = D4.getRequiredArg<String>(
          positional,
          1,
          'sectionId',
          'replaceSectionBody',
        );
        final body = D4.getRequiredArg<String>(
          positional,
          2,
          'body',
          'replaceSectionBody',
        );
        return $tom_som_dart_runtime_1.DocSpecsDocument.replaceSectionBody(
          text,
          sectionId,
          body,
        );
      },
    },
    getterSignatures: {
      'declaredSchema': 'String? get declaredSchema',
      'sections': 'List<DocSpecsSection> get sections',
      'violations': 'List<DocSpecsViolation> get violations',
      'allSections': 'Iterable<DocSpecsSection> get allSections',
    },
    setterSignatures: {'declaredSchema': 'set declaredSchema(dynamic value)'},
    staticMethodSignatures: {
      'parse': 'DocSpecsDocument parse(String text)',
      'stripOwnAnchor': 'String stripOwnAnchor(String text, String id)',
      'replaceSectionBody':
          'String replaceSectionBody(String text, String sectionId, String body)',
    },
  );
}

// =============================================================================
// DocSpecsPatternCheck Bridge
// =============================================================================

BridgedClass _createDocSpecsPatternCheckBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_1.DocSpecsPatternCheck,
    name: 'DocSpecsPatternCheck',
    isAssignable: (v) => v is $tom_som_dart_runtime_1.DocSpecsPatternCheck,
    constructors: {
      '': (visitor, positional, named) {
        final pattern = D4.getRequiredNamedArg<String>(
          named,
          'pattern',
          'DocSpecsPatternCheck',
        );
        final errorMessage = D4.getOptionalNamedArg<String?>(
          named,
          'errorMessage',
        );
        return $tom_som_dart_runtime_1.DocSpecsPatternCheck(
          pattern: pattern,
          errorMessage: errorMessage,
        );
      },
    },
    getters: {
      'pattern': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsPatternCheck>(
            target,
            'DocSpecsPatternCheck',
          )
          .pattern,
      'errorMessage': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsPatternCheck>(
            target,
            'DocSpecsPatternCheck',
          )
          .errorMessage,
    },
    methods: {
      'matches': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_1.DocSpecsPatternCheck>(
              target,
              'DocSpecsPatternCheck',
            );
        D4.requireMinArgs(positional, 1, 'matches');
        final value = D4.getRequiredArg<String>(
          positional,
          0,
          'value',
          'matches',
        );
        return t.matches(value);
      },
    },
    constructorSignatures: {
      '': 'DocSpecsPatternCheck({required String pattern, String? errorMessage})',
    },
    methodSignatures: {'matches': 'bool matches(String value)'},
    getterSignatures: {
      'pattern': 'String get pattern',
      'errorMessage': 'String? get errorMessage',
    },
  );
}

// =============================================================================
// DocSpecsSubsectionRule Bridge
// =============================================================================

BridgedClass _createDocSpecsSubsectionRuleBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_1.DocSpecsSubsectionRule,
    name: 'DocSpecsSubsectionRule',
    isAssignable: (v) => v is $tom_som_dart_runtime_1.DocSpecsSubsectionRule,
    constructors: {
      '': (visitor, positional, named) {
        final minCount = D4.getRequiredNamedArg<int>(
          named,
          'minCount',
          'DocSpecsSubsectionRule',
        );
        final maxCount = D4.getRequiredNamedArg<int?>(
          named,
          'maxCount',
          'DocSpecsSubsectionRule',
        );
        return $tom_som_dart_runtime_1.DocSpecsSubsectionRule(
          minCount: minCount,
          maxCount: maxCount,
        );
      },
    },
    getters: {
      'minCount': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSubsectionRule>(
            target,
            'DocSpecsSubsectionRule',
          )
          .minCount,
      'maxCount': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSubsectionRule>(
            target,
            'DocSpecsSubsectionRule',
          )
          .maxCount,
    },
    constructorSignatures: {
      '': 'DocSpecsSubsectionRule({required int minCount, required int? maxCount})',
    },
    getterSignatures: {
      'minCount': 'int get minCount',
      'maxCount': 'int? get maxCount',
    },
  );
}

// =============================================================================
// DocSpecsSectionType Bridge
// =============================================================================

BridgedClass _createDocSpecsSectionTypeBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_1.DocSpecsSectionType,
    name: 'DocSpecsSectionType',
    isAssignable: (v) => v is $tom_som_dart_runtime_1.DocSpecsSectionType,
    constructors: {
      '': (visitor, positional, named) {
        final name = D4.getRequiredNamedArg<String>(
          named,
          'name',
          'DocSpecsSectionType',
        );
        final prefix = D4.getRequiredNamedArg<String>(
          named,
          'prefix',
          'DocSpecsSectionType',
        );
        final patternCheckId = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_1.DocSpecsPatternCheck?>(
              named,
              'patternCheckId',
            );
        final subsectionTypes =
            named.containsKey('subsectionTypes') &&
                named['subsectionTypes'] != null
            ? D4.coerceMap<
                String,
                $tom_som_dart_runtime_1.DocSpecsSubsectionRule
              >(named['subsectionTypes'], 'subsectionTypes')
            : const <String, $tom_som_dart_runtime_1.DocSpecsSubsectionRule>{};
        final format = D4.getOptionalNamedArg<String?>(named, 'format');
        final textRequired = D4.getNamedArgWithDefault<bool>(
          named,
          'textRequired',
          false,
        );
        final minTextLength = D4.getOptionalNamedArg<int?>(
          named,
          'minTextLength',
        );
        final maxTextLength = D4.getOptionalNamedArg<int?>(
          named,
          'maxTextLength',
        );
        final description = D4.getOptionalNamedArg<String?>(
          named,
          'description',
        );
        final validationPrompt = D4.getOptionalNamedArg<String?>(
          named,
          'validationPrompt',
        );
        return $tom_som_dart_runtime_1.DocSpecsSectionType(
          name: name,
          prefix: prefix,
          patternCheckId: patternCheckId,
          subsectionTypes: subsectionTypes,
          format: format,
          textRequired: textRequired,
          minTextLength: minTextLength,
          maxTextLength: maxTextLength,
          description: description,
          validationPrompt: validationPrompt,
        );
      },
    },
    getters: {
      'name': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSectionType>(
            target,
            'DocSpecsSectionType',
          )
          .name,
      'prefix': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSectionType>(
            target,
            'DocSpecsSectionType',
          )
          .prefix,
      'patternCheckId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSectionType>(
            target,
            'DocSpecsSectionType',
          )
          .patternCheckId,
      'subsectionTypes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSectionType>(
            target,
            'DocSpecsSectionType',
          )
          .subsectionTypes,
      'format': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSectionType>(
            target,
            'DocSpecsSectionType',
          )
          .format,
      'textRequired': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSectionType>(
            target,
            'DocSpecsSectionType',
          )
          .textRequired,
      'minTextLength': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSectionType>(
            target,
            'DocSpecsSectionType',
          )
          .minTextLength,
      'maxTextLength': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSectionType>(
            target,
            'DocSpecsSectionType',
          )
          .maxTextLength,
      'description': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSectionType>(
            target,
            'DocSpecsSectionType',
          )
          .description,
      'validationPrompt': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSectionType>(
            target,
            'DocSpecsSectionType',
          )
          .validationPrompt,
    },
    constructorSignatures: {
      '': 'DocSpecsSectionType({required String name, required String prefix, DocSpecsPatternCheck? patternCheckId, Map<String, DocSpecsSubsectionRule> subsectionTypes = const {}, String? format, bool textRequired = false, int? minTextLength, int? maxTextLength, String? description, String? validationPrompt})',
    },
    getterSignatures: {
      'name': 'String get name',
      'prefix': 'String get prefix',
      'patternCheckId': 'DocSpecsPatternCheck? get patternCheckId',
      'subsectionTypes':
          'Map<String, DocSpecsSubsectionRule> get subsectionTypes',
      'format': 'String? get format',
      'textRequired': 'bool get textRequired',
      'minTextLength': 'int? get minTextLength',
      'maxTextLength': 'int? get maxTextLength',
      'description': 'String? get description',
      'validationPrompt': 'String? get validationPrompt',
    },
  );
}

// =============================================================================
// DocSpecsFormField Bridge
// =============================================================================

BridgedClass _createDocSpecsFormFieldBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_1.DocSpecsFormField,
    name: 'DocSpecsFormField',
    isAssignable: (v) => v is $tom_som_dart_runtime_1.DocSpecsFormField,
    constructors: {
      '': (visitor, positional, named) {
        final name = D4.getRequiredNamedArg<String>(
          named,
          'name',
          'DocSpecsFormField',
        );
        final required = D4.getNamedArgWithDefault<bool>(
          named,
          'required',
          false,
        );
        final description = D4.getOptionalNamedArg<String?>(
          named,
          'description',
        );
        final patternCheck = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_1.DocSpecsPatternCheck?>(
              named,
              'patternCheck',
            );
        return $tom_som_dart_runtime_1.DocSpecsFormField(
          name: name,
          required: required,
          description: description,
          patternCheck: patternCheck,
        );
      },
    },
    getters: {
      'name': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsFormField>(
            target,
            'DocSpecsFormField',
          )
          .name,
      'required': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsFormField>(
            target,
            'DocSpecsFormField',
          )
          .required,
      'description': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsFormField>(
            target,
            'DocSpecsFormField',
          )
          .description,
      'patternCheck': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsFormField>(
            target,
            'DocSpecsFormField',
          )
          .patternCheck,
    },
    constructorSignatures: {
      '': 'DocSpecsFormField({required String name, bool required = false, String? description, DocSpecsPatternCheck? patternCheck})',
    },
    getterSignatures: {
      'name': 'String get name',
      'required': 'bool get required',
      'description': 'String? get description',
      'patternCheck': 'DocSpecsPatternCheck? get patternCheck',
    },
  );
}

// =============================================================================
// DocSpecsFormType Bridge
// =============================================================================

BridgedClass _createDocSpecsFormTypeBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_1.DocSpecsFormType,
    name: 'DocSpecsFormType',
    isAssignable: (v) => v is $tom_som_dart_runtime_1.DocSpecsFormType,
    constructors: {
      '': (visitor, positional, named) {
        final name = D4.getRequiredNamedArg<String>(
          named,
          'name',
          'DocSpecsFormType',
        );
        if (!named.containsKey('fields') || named['fields'] == null) {
          throw ArgumentError(
            'DocSpecsFormType: Missing required named argument "fields"',
          );
        }
        final fields = D4.coerceList<$tom_som_dart_runtime_1.DocSpecsFormField>(
          named['fields'],
          'fields',
        );
        return $tom_som_dart_runtime_1.DocSpecsFormType(
          name: name,
          fields: fields,
        );
      },
    },
    getters: {
      'name': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsFormType>(
            target,
            'DocSpecsFormType',
          )
          .name,
      'fields': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsFormType>(
            target,
            'DocSpecsFormType',
          )
          .fields,
    },
    constructorSignatures: {
      '': 'DocSpecsFormType({required String name, required List<DocSpecsFormField> fields})',
    },
    getterSignatures: {
      'name': 'String get name',
      'fields': 'List<DocSpecsFormField> get fields',
    },
  );
}

// =============================================================================
// DocSpecsDocumentSection Bridge
// =============================================================================

BridgedClass _createDocSpecsDocumentSectionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_1.DocSpecsDocumentSection,
    name: 'DocSpecsDocumentSection',
    isAssignable: (v) => v is $tom_som_dart_runtime_1.DocSpecsDocumentSection,
    constructors: {
      '': (visitor, positional, named) {
        final sectionType = D4.getRequiredNamedArg<String>(
          named,
          'sectionType',
          'DocSpecsDocumentSection',
        );
        final optional = D4.getRequiredNamedArg<bool>(
          named,
          'optional',
          'DocSpecsDocumentSection',
        );
        final position = D4.getNamedArgWithDefault<String>(
          named,
          'position',
          'relative',
        );
        return $tom_som_dart_runtime_1.DocSpecsDocumentSection(
          sectionType: sectionType,
          optional: optional,
          position: position,
        );
      },
    },
    getters: {
      'sectionType': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsDocumentSection>(
            target,
            'DocSpecsDocumentSection',
          )
          .sectionType,
      'optional': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsDocumentSection>(
            target,
            'DocSpecsDocumentSection',
          )
          .optional,
      'position': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsDocumentSection>(
            target,
            'DocSpecsDocumentSection',
          )
          .position,
      'anyPosition': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsDocumentSection>(
            target,
            'DocSpecsDocumentSection',
          )
          .anyPosition,
    },
    staticGetters: {
      'positions': (visitor) =>
          $tom_som_dart_runtime_1.DocSpecsDocumentSection.positions,
    },
    constructorSignatures: {
      '': 'DocSpecsDocumentSection({required String sectionType, required bool optional, String position = \'relative\'})',
    },
    getterSignatures: {
      'sectionType': 'String get sectionType',
      'optional': 'bool get optional',
      'position': 'String get position',
      'anyPosition': 'bool get anyPosition',
    },
    staticGetterSignatures: {'positions': 'List<String> get positions'},
  );
}

// =============================================================================
// DocSpecsSchema Bridge
// =============================================================================

BridgedClass _createDocSpecsSchemaBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_1.DocSpecsSchema,
    name: 'DocSpecsSchema',
    isAssignable: (v) => v is $tom_som_dart_runtime_1.DocSpecsSchema,
    constructors: {},
    getters: {
      'schemaId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSchema>(
            target,
            'DocSpecsSchema',
          )
          .schemaId,
      'titleFormat': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSchema>(
            target,
            'DocSpecsSchema',
          )
          .titleFormat,
      'sectionTypes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSchema>(
            target,
            'DocSpecsSchema',
          )
          .sectionTypes,
      'sectionTypesByName': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSchema>(
            target,
            'DocSpecsSchema',
          )
          .sectionTypesByName,
      'formTypes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSchema>(
            target,
            'DocSpecsSchema',
          )
          .formTypes,
      'documentSections': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSchema>(
            target,
            'DocSpecsSchema',
          )
          .documentSections,
      'warnings': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSchema>(
            target,
            'DocSpecsSchema',
          )
          .warnings,
      'rootSectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsSchema>(
            target,
            'DocSpecsSchema',
          )
          .rootSectionId,
    },
    setters: {
      'schemaId': (visitor, target, value) =>
          D4
              .validateTarget<$tom_som_dart_runtime_1.DocSpecsSchema>(
                target,
                'DocSpecsSchema',
              )
              .schemaId = D4.extractBridgedArgOrNull<String>(
            value,
            'schemaId',
          ),
      'titleFormat': (visitor, target, value) =>
          D4
              .validateTarget<$tom_som_dart_runtime_1.DocSpecsSchema>(
                target,
                'DocSpecsSchema',
              )
              .titleFormat = D4.extractBridgedArgOrNull<String>(
            value,
            'titleFormat',
          ),
    },
    methods: {
      'resolveSectionType': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_1.DocSpecsSchema>(
          target,
          'DocSpecsSchema',
        );
        D4.requireMinArgs(positional, 1, 'resolveSectionType');
        final id = D4.getRequiredArg<String>(
          positional,
          0,
          'id',
          'resolveSectionType',
        );
        return t.resolveSectionType(id);
      },
    },
    staticMethods: {
      'fromYamlText': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'fromYamlText');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'fromYamlText',
        );
        return $tom_som_dart_runtime_1.DocSpecsSchema.fromYamlText(text);
      },
    },
    methodSignatures: {
      'resolveSectionType':
          'DocSpecsSectionType? resolveSectionType(String id)',
    },
    getterSignatures: {
      'schemaId': 'String? get schemaId',
      'titleFormat': 'String? get titleFormat',
      'sectionTypes': 'List<DocSpecsSectionType> get sectionTypes',
      'sectionTypesByName':
          'Map<String, DocSpecsSectionType> get sectionTypesByName',
      'formTypes': 'Map<String, DocSpecsFormType> get formTypes',
      'documentSections':
          'Map<String, DocSpecsDocumentSection> get documentSections',
      'warnings': 'List<String> get warnings',
      'rootSectionId': 'String? get rootSectionId',
    },
    setterSignatures: {
      'schemaId': 'set schemaId(dynamic value)',
      'titleFormat': 'set titleFormat(dynamic value)',
    },
    staticMethodSignatures: {
      'fromYamlText': 'DocSpecsSchema fromYamlText(String text)',
    },
  );
}

// =============================================================================
// DocSpecsValidator Bridge
// =============================================================================

BridgedClass _createDocSpecsValidatorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_1.DocSpecsValidator,
    name: 'DocSpecsValidator',
    isAssignable: (v) => v is $tom_som_dart_runtime_1.DocSpecsValidator,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'DocSpecsValidator');
        final schema = D4
            .getRequiredArg<$tom_som_dart_runtime_1.DocSpecsSchema>(
              positional,
              0,
              'schema',
              'DocSpecsValidator',
            );
        final tomSpecs = D4.getNamedArgWithDefault<bool>(
          named,
          'tomSpecs',
          false,
        );
        return $tom_som_dart_runtime_1.DocSpecsValidator(
          schema,
          tomSpecs: tomSpecs,
        );
      },
    },
    getters: {
      'schema': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsValidator>(
            target,
            'DocSpecsValidator',
          )
          .schema,
      'tomSpecs': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_1.DocSpecsValidator>(
            target,
            'DocSpecsValidator',
          )
          .tomSpecs,
    },
    methods: {
      'schemaMismatch': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_1.DocSpecsValidator>(
          target,
          'DocSpecsValidator',
        );
        D4.requireMinArgs(positional, 1, 'schemaMismatch');
        final doc = D4.getRequiredArg<$tom_som_dart_runtime_1.DocSpecsDocument>(
          positional,
          0,
          'doc',
          'schemaMismatch',
        );
        return t.schemaMismatch(doc);
      },
      'validateMarkdown': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_1.DocSpecsValidator>(
          target,
          'DocSpecsValidator',
        );
        D4.requireMinArgs(positional, 1, 'validateMarkdown');
        final markdown = D4.getRequiredArg<String>(
          positional,
          0,
          'markdown',
          'validateMarkdown',
        );
        return t.validateMarkdown(markdown);
      },
      'validate': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_1.DocSpecsValidator>(
          target,
          'DocSpecsValidator',
        );
        D4.requireMinArgs(positional, 1, 'validate');
        final doc = D4.getRequiredArg<$tom_som_dart_runtime_1.DocSpecsDocument>(
          positional,
          0,
          'doc',
          'validate',
        );
        return t.validate(doc);
      },
    },
    constructorSignatures: {
      '': 'DocSpecsValidator(DocSpecsSchema schema, {bool tomSpecs = false})',
    },
    methodSignatures: {
      'schemaMismatch': 'String? schemaMismatch(DocSpecsDocument doc)',
      'validateMarkdown':
          'List<DocSpecsViolation> validateMarkdown(String markdown)',
      'validate': 'List<DocSpecsViolation> validate(DocSpecsDocument doc)',
    },
    getterSignatures: {
      'schema': 'DocSpecsSchema get schema',
      'tomSpecs': 'bool get tomSpecs',
    },
  );
}

// =============================================================================
// SpecAnswerEntry Bridge
// =============================================================================

BridgedClass _createSpecAnswerEntryBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_4.SpecAnswerEntry,
    name: 'SpecAnswerEntry',
    isAssignable: (v) => v is $tom_som_dart_runtime_4.SpecAnswerEntry,
    constructors: {
      '': (visitor, positional, named) {
        final kind = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_4.SpecAnswerKind>(
              named,
              'kind',
              'SpecAnswerEntry',
            );
        final id = D4.getOptionalNamedArg<String?>(named, 'id');
        final section = D4.getRequiredNamedArg<String>(
          named,
          'section',
          'SpecAnswerEntry',
        );
        final line = D4.getRequiredNamedArg<int>(
          named,
          'line',
          'SpecAnswerEntry',
        );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecAnswerEntry',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final topic = D4.getOptionalNamedArg<String?>(named, 'topic');
        final combined = D4.getNamedArgWithDefault<bool>(
          named,
          'combined',
          false,
        );
        final text = D4.getNamedArgWithDefault<String>(named, 'text', '');
        final answer = D4.getNamedArgWithDefault<String>(named, 'answer', '');
        final author = D4.getOptionalNamedArg<String?>(named, 'author');
        final markKind = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_29.SpecMarkKind?>(
              named,
              'markKind',
            );
        final oldText = D4.getOptionalNamedArg<String?>(named, 'oldText');
        final newText = D4.getOptionalNamedArg<String?>(named, 'newText');
        final comment = D4.getOptionalNamedArg<String?>(named, 'comment');
        return $tom_som_dart_runtime_4.SpecAnswerEntry(
          kind: kind,
          id: id,
          section: section,
          line: line,
          path: path,
          field: field,
          topic: topic,
          combined: combined,
          text: text,
          answer: answer,
          author: author,
          markKind: markKind,
          oldText: oldText,
          newText: newText,
          comment: comment,
        );
      },
    },
    getters: {
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
            target,
            'SpecAnswerEntry',
          )
          .kind,
      'id': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
            target,
            'SpecAnswerEntry',
          )
          .id,
      'section': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
            target,
            'SpecAnswerEntry',
          )
          .section,
      'line': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
            target,
            'SpecAnswerEntry',
          )
          .line,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
            target,
            'SpecAnswerEntry',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
            target,
            'SpecAnswerEntry',
          )
          .field,
      'topic': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
            target,
            'SpecAnswerEntry',
          )
          .topic,
      'combined': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
            target,
            'SpecAnswerEntry',
          )
          .combined,
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
            target,
            'SpecAnswerEntry',
          )
          .text,
      'answer': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
            target,
            'SpecAnswerEntry',
          )
          .answer,
      'author': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
            target,
            'SpecAnswerEntry',
          )
          .author,
      'markKind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
            target,
            'SpecAnswerEntry',
          )
          .markKind,
      'oldText': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
            target,
            'SpecAnswerEntry',
          )
          .oldText,
      'newText': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
            target,
            'SpecAnswerEntry',
          )
          .newText,
      'comment': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
            target,
            'SpecAnswerEntry',
          )
          .comment,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_4.SpecAnswerEntry>(
          target,
          'SpecAnswerEntry',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecAnswerEntry({required SpecAnswerKind kind, String? id, required String section, required int line, required String path, String? field, String? topic, bool combined = false, String text = \'\', String answer = \'\', String? author, SpecMarkKind? markKind, String? oldText, String? newText, String? comment})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'kind': 'SpecAnswerKind get kind',
      'id': 'String? get id',
      'section': 'String get section',
      'line': 'int get line',
      'path': 'String get path',
      'field': 'String? get field',
      'topic': 'String? get topic',
      'combined': 'bool get combined',
      'text': 'String get text',
      'answer': 'String get answer',
      'author': 'String? get author',
      'markKind': 'SpecMarkKind? get markKind',
      'oldText': 'String? get oldText',
      'newText': 'String? get newText',
      'comment': 'String? get comment',
    },
  );
}

// =============================================================================
// SpecAnswerCounts Bridge
// =============================================================================

BridgedClass _createSpecAnswerCountsBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_4.SpecAnswerCounts,
    name: 'SpecAnswerCounts',
    isAssignable: (v) => v is $tom_som_dart_runtime_4.SpecAnswerCounts,
    constructors: {
      '': (visitor, positional, named) {
        final answered = D4.getNamedArgWithDefault<int>(named, 'answered', 0);
        final open = D4.getNamedArgWithDefault<int>(named, 'open', 0);
        final comments = D4.getNamedArgWithDefault<int>(named, 'comments', 0);
        final marks = D4.getNamedArgWithDefault<int>(named, 'marks', 0);
        return $tom_som_dart_runtime_4.SpecAnswerCounts(
          answered: answered,
          open: open,
          comments: comments,
          marks: marks,
        );
      },
    },
    getters: {
      'answered': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerCounts>(
            target,
            'SpecAnswerCounts',
          )
          .answered,
      'open': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerCounts>(
            target,
            'SpecAnswerCounts',
          )
          .open,
      'comments': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerCounts>(
            target,
            'SpecAnswerCounts',
          )
          .comments,
      'marks': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerCounts>(
            target,
            'SpecAnswerCounts',
          )
          .marks,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_4.SpecAnswerCounts>(
          target,
          'SpecAnswerCounts',
        );
        return t.toJson();
      },
      '+': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_4.SpecAnswerCounts>(
          target,
          'SpecAnswerCounts',
        );
        final other = D4
            .getRequiredArg<$tom_som_dart_runtime_4.SpecAnswerCounts>(
              positional,
              0,
              'other',
              'operator+',
            );
        return t + other;
      },
    },
    constructorSignatures: {
      '': 'const SpecAnswerCounts({int answered = 0, int open = 0, int comments = 0, int marks = 0})',
    },
    methodSignatures: {'toJson': 'Map<String, int> toJson()'},
    getterSignatures: {
      'answered': 'int get answered',
      'open': 'int get open',
      'comments': 'int get comments',
      'marks': 'int get marks',
    },
  );
}

// =============================================================================
// SpecAnswerExtract Bridge
// =============================================================================

BridgedClass _createSpecAnswerExtractBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_4.SpecAnswerExtract,
    name: 'SpecAnswerExtract',
    isAssignable: (v) => v is $tom_som_dart_runtime_4.SpecAnswerExtract,
    constructors: {
      '': (visitor, positional, named) {
        final label = D4.getRequiredNamedArg<String>(
          named,
          'label',
          'SpecAnswerExtract',
        );
        final qualifier = D4.getRequiredNamedArg<String>(
          named,
          'qualifier',
          'SpecAnswerExtract',
        );
        if (!named.containsKey('entries') || named['entries'] == null) {
          throw ArgumentError(
            'SpecAnswerExtract: Missing required named argument "entries"',
          );
        }
        final entries = D4.coerceList<$tom_som_dart_runtime_4.SpecAnswerEntry>(
          named['entries'],
          'entries',
        );
        return $tom_som_dart_runtime_4.SpecAnswerExtract(
          label: label,
          qualifier: qualifier,
          entries: entries,
        );
      },
    },
    getters: {
      'label': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerExtract>(
            target,
            'SpecAnswerExtract',
          )
          .label,
      'qualifier': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerExtract>(
            target,
            'SpecAnswerExtract',
          )
          .qualifier,
      'entries': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerExtract>(
            target,
            'SpecAnswerExtract',
          )
          .entries,
      'counts': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerExtract>(
            target,
            'SpecAnswerExtract',
          )
          .counts,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_4.SpecAnswerExtract>(
          target,
          'SpecAnswerExtract',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecAnswerExtract({required String label, required String qualifier, required List<SpecAnswerEntry> entries})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'label': 'String get label',
      'qualifier': 'String get qualifier',
      'entries': 'List<SpecAnswerEntry> get entries',
      'counts': 'SpecAnswerCounts get counts',
    },
  );
}

// =============================================================================
// SpecAnswerRenderOptions Bridge
// =============================================================================

BridgedClass _createSpecAnswerRenderOptionsBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_4.SpecAnswerRenderOptions,
    name: 'SpecAnswerRenderOptions',
    isAssignable: (v) => v is $tom_som_dart_runtime_4.SpecAnswerRenderOptions,
    constructors: {
      '': (visitor, positional, named) {
        final includeOpen = D4.getNamedArgWithDefault<bool>(
          named,
          'includeOpen',
          false,
        );
        final includeMarks = D4.getNamedArgWithDefault<bool>(
          named,
          'includeMarks',
          false,
        );
        final title = D4.getNamedArgWithDefault<String>(
          named,
          'title',
          'Answers',
        );
        return $tom_som_dart_runtime_4.SpecAnswerRenderOptions(
          includeOpen: includeOpen,
          includeMarks: includeMarks,
          title: title,
        );
      },
    },
    getters: {
      'includeOpen': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerRenderOptions>(
            target,
            'SpecAnswerRenderOptions',
          )
          .includeOpen,
      'includeMarks': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerRenderOptions>(
            target,
            'SpecAnswerRenderOptions',
          )
          .includeMarks,
      'title': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_4.SpecAnswerRenderOptions>(
            target,
            'SpecAnswerRenderOptions',
          )
          .title,
    },
    constructorSignatures: {
      '': 'const SpecAnswerRenderOptions({bool includeOpen = false, bool includeMarks = false, String title = \'Answers\'})',
    },
    getterSignatures: {
      'includeOpen': 'bool get includeOpen',
      'includeMarks': 'bool get includeMarks',
      'title': 'String get title',
    },
  );
}

// =============================================================================
// SpecParagraph Bridge
// =============================================================================

BridgedClass _createSpecParagraphBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecParagraph,
    name: 'SpecParagraph',
    isAssignable: (v) => v is $tom_som_dart_runtime_29.SpecParagraph,
    constructors: {
      '': (visitor, positional, named) {
        final index = D4.getRequiredNamedArg<int>(
          named,
          'index',
          'SpecParagraph',
        );
        final startLine = D4.getRequiredNamedArg<int>(
          named,
          'startLine',
          'SpecParagraph',
        );
        final endLine = D4.getRequiredNamedArg<int>(
          named,
          'endLine',
          'SpecParagraph',
        );
        final text = D4.getRequiredNamedArg<String>(
          named,
          'text',
          'SpecParagraph',
        );
        final annotation = D4.getOptionalNamedArg<String?>(named, 'annotation');
        return $tom_som_dart_runtime_29.SpecParagraph(
          index: index,
          startLine: startLine,
          endLine: endLine,
          text: text,
          annotation: annotation,
        );
      },
    },
    getters: {
      'index': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecParagraph>(
            target,
            'SpecParagraph',
          )
          .index,
      'startLine': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecParagraph>(
            target,
            'SpecParagraph',
          )
          .startLine,
      'endLine': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecParagraph>(
            target,
            'SpecParagraph',
          )
          .endLine,
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecParagraph>(
            target,
            'SpecParagraph',
          )
          .text,
      'annotation': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecParagraph>(
            target,
            'SpecParagraph',
          )
          .annotation,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_29.SpecParagraph>(
          target,
          'SpecParagraph',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecParagraph({required int index, required int startLine, required int endLine, required String text, String? annotation})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'index': 'int get index',
      'startLine': 'int get startLine',
      'endLine': 'int get endLine',
      'text': 'String get text',
      'annotation': 'String? get annotation',
    },
  );
}

// =============================================================================
// SpecQuestionOption Bridge
// =============================================================================

BridgedClass _createSpecQuestionOptionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecQuestionOption,
    name: 'SpecQuestionOption',
    isAssignable: (v) => v is $tom_som_dart_runtime_29.SpecQuestionOption,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecQuestionOption');
        final letter = D4.getRequiredArg<String>(
          positional,
          0,
          'letter',
          'SpecQuestionOption',
        );
        final text = D4.getRequiredArg<String>(
          positional,
          1,
          'text',
          'SpecQuestionOption',
        );
        final bold = D4.getNamedArgWithDefault<bool>(named, 'bold', false);
        return $tom_som_dart_runtime_29.SpecQuestionOption(
          letter,
          text,
          bold: bold,
        );
      },
    },
    getters: {
      'letter': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecQuestionOption>(
            target,
            'SpecQuestionOption',
          )
          .letter,
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecQuestionOption>(
            target,
            'SpecQuestionOption',
          )
          .text,
      'bold': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecQuestionOption>(
            target,
            'SpecQuestionOption',
          )
          .bold,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecQuestionOption>(
              target,
              'SpecQuestionOption',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecQuestionOption(String letter, String text, {bool bold = false})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'letter': 'String get letter',
      'text': 'String get text',
      'bold': 'bool get bold',
    },
  );
}

// =============================================================================
// SpecMarkVote Bridge
// =============================================================================

BridgedClass _createSpecMarkVoteBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecMarkVote,
    name: 'SpecMarkVote',
    isAssignable: (v) => v is $tom_som_dart_runtime_29.SpecMarkVote,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecMarkVote');
        final member = D4.getRequiredArg<String>(
          positional,
          0,
          'member',
          'SpecMarkVote',
        );
        final vote = D4.getRequiredArg<$tom_som_dart_runtime_29.SpecVote>(
          positional,
          1,
          'vote',
          'SpecMarkVote',
        );
        return $tom_som_dart_runtime_29.SpecMarkVote(member, vote);
      },
    },
    getters: {
      'member': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkVote>(
            target,
            'SpecMarkVote',
          )
          .member,
      'vote': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkVote>(
            target,
            'SpecMarkVote',
          )
          .vote,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_29.SpecMarkVote>(
          target,
          'SpecMarkVote',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecMarkVote(String member, SpecVote vote)',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'member': 'String get member',
      'vote': 'SpecVote get vote',
    },
  );
}

// =============================================================================
// SpecIndividualAnswer Bridge
// =============================================================================

BridgedClass _createSpecIndividualAnswerBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecIndividualAnswer,
    name: 'SpecIndividualAnswer',
    isAssignable: (v) => v is $tom_som_dart_runtime_29.SpecIndividualAnswer,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecIndividualAnswer');
        if (positional.isEmpty) {
          throw ArgumentError(
            'SpecIndividualAnswer: Missing required argument "members" at position 0',
          );
        }
        final members = D4.coerceList<String>(positional[0], 'members');
        final answer = D4.getRequiredArg<String>(
          positional,
          1,
          'answer',
          'SpecIndividualAnswer',
        );
        final changedAt = D4.getOptionalNamedArg<String?>(named, 'changedAt');
        return $tom_som_dart_runtime_29.SpecIndividualAnswer(
          members,
          answer,
          changedAt: changedAt,
        );
      },
    },
    getters: {
      'members': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecIndividualAnswer>(
            target,
            'SpecIndividualAnswer',
          )
          .members,
      'answer': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecIndividualAnswer>(
            target,
            'SpecIndividualAnswer',
          )
          .answer,
      'changedAt': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecIndividualAnswer>(
            target,
            'SpecIndividualAnswer',
          )
          .changedAt,
      'answerLetter': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecIndividualAnswer>(
            target,
            'SpecIndividualAnswer',
          )
          .answerLetter,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecIndividualAnswer>(
              target,
              'SpecIndividualAnswer',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecIndividualAnswer(List<String> members, String answer, {String? changedAt})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'members': 'List<String> get members',
      'answer': 'String get answer',
      'changedAt': 'String? get changedAt',
      'answerLetter': 'String? get answerLetter',
    },
  );
}

// =============================================================================
// SpecConflictAlternative Bridge
// =============================================================================

BridgedClass _createSpecConflictAlternativeBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecConflictAlternative,
    name: 'SpecConflictAlternative',
    isAssignable: (v) => v is $tom_som_dart_runtime_29.SpecConflictAlternative,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 3, 'SpecConflictAlternative');
        final letter = D4.getRequiredArg<String>(
          positional,
          0,
          'letter',
          'SpecConflictAlternative',
        );
        if (positional.length <= 1) {
          throw ArgumentError(
            'SpecConflictAlternative: Missing required argument "members" at position 1',
          );
        }
        final members = D4.coerceList<String>(positional[1], 'members');
        final text = D4.getRequiredArg<String>(
          positional,
          2,
          'text',
          'SpecConflictAlternative',
        );
        return $tom_som_dart_runtime_29.SpecConflictAlternative(
          letter,
          members,
          text,
        );
      },
    },
    getters: {
      'letter': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecConflictAlternative>(
            target,
            'SpecConflictAlternative',
          )
          .letter,
      'members': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecConflictAlternative>(
            target,
            'SpecConflictAlternative',
          )
          .members,
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecConflictAlternative>(
            target,
            'SpecConflictAlternative',
          )
          .text,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecConflictAlternative>(
              target,
              'SpecConflictAlternative',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecConflictAlternative(String letter, List<String> members, String text)',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'letter': 'String get letter',
      'members': 'List<String> get members',
      'text': 'String get text',
    },
  );
}

// =============================================================================
// SpecReviewAnnotation Bridge
// =============================================================================

BridgedClass _createSpecReviewAnnotationBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecReviewAnnotation,
    name: 'SpecReviewAnnotation',
    isAssignable: (v) => v is $tom_som_dart_runtime_29.SpecReviewAnnotation,
    constructors: {
      '': (visitor, positional, named) {
        final kind = D4
            .getRequiredNamedArg<
              $tom_som_dart_runtime_29.SpecReviewAnnotationKind
            >(named, 'kind', 'SpecReviewAnnotation');
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecReviewAnnotation',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final line = D4.getRequiredNamedArg<int>(
          named,
          'line',
          'SpecReviewAnnotation',
        );
        final id = D4.getOptionalNamedArg<String?>(named, 'id');
        final qualifiedId = D4.getOptionalNamedArg<String?>(
          named,
          'qualifiedId',
        );
        final author = D4.getOptionalNamedArg<String?>(named, 'author');
        final text = D4.getNamedArgWithDefault<String>(named, 'text', '');
        final context = D4.getNamedArgWithDefault<String>(named, 'context', '');
        final topic = D4.getOptionalNamedArg<String?>(named, 'topic');
        final starred = D4.getNamedArgWithDefault<bool>(
          named,
          'starred',
          false,
        );
        final combined = D4.getNamedArgWithDefault<bool>(
          named,
          'combined',
          false,
        );
        final answer = D4.getNamedArgWithDefault<String>(named, 'answer', '');
        final options = named.containsKey('options') && named['options'] != null
            ? D4.coerceList<$tom_som_dart_runtime_29.SpecQuestionOption>(
                named['options'],
                'options',
              )
            : const <$tom_som_dart_runtime_29.SpecQuestionOption>[];
        final recommended = D4.getOptionalNamedArg<String?>(
          named,
          'recommended',
        );
        final markKind = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_29.SpecMarkKind?>(
              named,
              'markKind',
            );
        final newText = D4.getOptionalNamedArg<String?>(named, 'newText');
        final comment = D4.getOptionalNamedArg<String?>(named, 'comment');
        final authors = named.containsKey('authors') && named['authors'] != null
            ? D4.coerceList<String>(named['authors'], 'authors')
            : const <String>[];
        final votes = named.containsKey('votes') && named['votes'] != null
            ? D4.coerceList<$tom_som_dart_runtime_29.SpecMarkVote>(
                named['votes'],
                'votes',
              )
            : const <$tom_som_dart_runtime_29.SpecMarkVote>[];
        final answers = named.containsKey('answers') && named['answers'] != null
            ? D4.coerceList<$tom_som_dart_runtime_29.SpecIndividualAnswer>(
                named['answers'],
                'answers',
              )
            : const <$tom_som_dart_runtime_29.SpecIndividualAnswer>[];
        final base = D4.getNamedArgWithDefault<String>(named, 'base', '');
        final alternatives =
            named.containsKey('alternatives') && named['alternatives'] != null
            ? D4.coerceList<$tom_som_dart_runtime_29.SpecConflictAlternative>(
                named['alternatives'],
                'alternatives',
              )
            : const <$tom_som_dart_runtime_29.SpecConflictAlternative>[];
        final changedAt = D4.getOptionalNamedArg<String?>(named, 'changedAt');
        final answerChangedAt = D4.getOptionalNamedArg<String?>(
          named,
          'answerChangedAt',
        );
        return $tom_som_dart_runtime_29.SpecReviewAnnotation(
          kind: kind,
          path: path,
          field: field,
          line: line,
          id: id,
          qualifiedId: qualifiedId,
          author: author,
          text: text,
          context: context,
          topic: topic,
          starred: starred,
          combined: combined,
          answer: answer,
          options: options,
          recommended: recommended,
          markKind: markKind,
          newText: newText,
          comment: comment,
          authors: authors,
          votes: votes,
          answers: answers,
          base: base,
          alternatives: alternatives,
          changedAt: changedAt,
          answerChangedAt: answerChangedAt,
        );
      },
    },
    getters: {
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .kind,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .field,
      'line': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .line,
      'id': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .id,
      'qualifiedId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .qualifiedId,
      'author': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .author,
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .text,
      'context': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .context,
      'topic': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .topic,
      'starred': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .starred,
      'combined': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .combined,
      'answer': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .answer,
      'options': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .options,
      'recommended': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .recommended,
      'markKind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .markKind,
      'newText': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .newText,
      'comment': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .comment,
      'authors': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .authors,
      'votes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .votes,
      'answers': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .answers,
      'changedAt': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .changedAt,
      'answerChangedAt': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .answerChangedAt,
      'base': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .base,
      'alternatives': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .alternatives,
      'answerLetter': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .answerLetter,
      'decisionLetter': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .decisionLetter,
      'open': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .open,
      'unresolved': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
            target,
            'SpecReviewAnnotation',
          )
          .unresolved,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotation>(
              target,
              'SpecReviewAnnotation',
            );
        final team = D4.getNamedArgWithDefault<bool>(named, 'team', false);
        return t.toJson(team: team);
      },
    },
    constructorSignatures: {
      '': 'const SpecReviewAnnotation({required SpecReviewAnnotationKind kind, required String path, String? field, required int line, String? id, String? qualifiedId, String? author, String text = \'\', String context = \'\', String? topic, bool starred = false, bool combined = false, String answer = \'\', List<SpecQuestionOption> options = const [], String? recommended, SpecMarkKind? markKind, String? newText, String? comment, List<String> authors = const [], List<SpecMarkVote> votes = const [], List<SpecIndividualAnswer> answers = const [], String base = \'\', List<SpecConflictAlternative> alternatives = const [], String? changedAt, String? answerChangedAt})',
    },
    methodSignatures: {
      'toJson': 'Map<String, Object?> toJson({bool team = false})',
    },
    getterSignatures: {
      'kind': 'SpecReviewAnnotationKind get kind',
      'path': 'String get path',
      'field': 'String? get field',
      'line': 'int get line',
      'id': 'String? get id',
      'qualifiedId': 'String? get qualifiedId',
      'author': 'String? get author',
      'text': 'String get text',
      'context': 'String get context',
      'topic': 'String? get topic',
      'starred': 'bool get starred',
      'combined': 'bool get combined',
      'answer': 'String get answer',
      'options': 'List<SpecQuestionOption> get options',
      'recommended': 'String? get recommended',
      'markKind': 'SpecMarkKind? get markKind',
      'newText': 'String? get newText',
      'comment': 'String? get comment',
      'authors': 'List<String> get authors',
      'votes': 'List<SpecMarkVote> get votes',
      'answers': 'List<SpecIndividualAnswer> get answers',
      'changedAt': 'String? get changedAt',
      'answerChangedAt': 'String? get answerChangedAt',
      'base': 'String get base',
      'alternatives': 'List<SpecConflictAlternative> get alternatives',
      'answerLetter': 'String? get answerLetter',
      'decisionLetter': 'String? get decisionLetter',
      'open': 'bool get open',
      'unresolved': 'bool get unresolved',
    },
  );
}

// =============================================================================
// SpecReviewAnnotationCounts Bridge
// =============================================================================

BridgedClass _createSpecReviewAnnotationCountsBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecReviewAnnotationCounts,
    name: 'SpecReviewAnnotationCounts',
    isAssignable: (v) =>
        v is $tom_som_dart_runtime_29.SpecReviewAnnotationCounts,
    constructors: {
      '': (visitor, positional, named) {
        final questions = D4.getNamedArgWithDefault<int>(named, 'questions', 0);
        final openQuestions = D4.getNamedArgWithDefault<int>(
          named,
          'openQuestions',
          0,
        );
        final answeredQuestions = D4.getNamedArgWithDefault<int>(
          named,
          'answeredQuestions',
          0,
        );
        final comments = D4.getNamedArgWithDefault<int>(named, 'comments', 0);
        final marks = D4.getNamedArgWithDefault<int>(named, 'marks', 0);
        final unresolvedQuestions = D4.getNamedArgWithDefault<int>(
          named,
          'unresolvedQuestions',
          0,
        );
        final conflicts = D4.getNamedArgWithDefault<int>(named, 'conflicts', 0);
        final openConflicts = D4.getNamedArgWithDefault<int>(
          named,
          'openConflicts',
          0,
        );
        return $tom_som_dart_runtime_29.SpecReviewAnnotationCounts(
          questions: questions,
          openQuestions: openQuestions,
          answeredQuestions: answeredQuestions,
          comments: comments,
          marks: marks,
          unresolvedQuestions: unresolvedQuestions,
          conflicts: conflicts,
          openConflicts: openConflicts,
        );
      },
    },
    getters: {
      'questions': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotationCounts>(
            target,
            'SpecReviewAnnotationCounts',
          )
          .questions,
      'openQuestions': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotationCounts>(
            target,
            'SpecReviewAnnotationCounts',
          )
          .openQuestions,
      'answeredQuestions': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotationCounts>(
            target,
            'SpecReviewAnnotationCounts',
          )
          .answeredQuestions,
      'comments': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotationCounts>(
            target,
            'SpecReviewAnnotationCounts',
          )
          .comments,
      'marks': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotationCounts>(
            target,
            'SpecReviewAnnotationCounts',
          )
          .marks,
      'unresolvedQuestions': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotationCounts>(
            target,
            'SpecReviewAnnotationCounts',
          )
          .unresolvedQuestions,
      'conflicts': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotationCounts>(
            target,
            'SpecReviewAnnotationCounts',
          )
          .conflicts,
      'openConflicts': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotationCounts>(
            target,
            'SpecReviewAnnotationCounts',
          )
          .openConflicts,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<
              $tom_som_dart_runtime_29.SpecReviewAnnotationCounts
            >(target, 'SpecReviewAnnotationCounts');
        final team = D4.getNamedArgWithDefault<bool>(named, 'team', false);
        return t.toJson(team: team);
      },
    },
    constructorSignatures: {
      '': 'const SpecReviewAnnotationCounts({int questions = 0, int openQuestions = 0, int answeredQuestions = 0, int comments = 0, int marks = 0, int unresolvedQuestions = 0, int conflicts = 0, int openConflicts = 0})',
    },
    methodSignatures: {
      'toJson': 'Map<String, int> toJson({bool team = false})',
    },
    getterSignatures: {
      'questions': 'int get questions',
      'openQuestions': 'int get openQuestions',
      'answeredQuestions': 'int get answeredQuestions',
      'comments': 'int get comments',
      'marks': 'int get marks',
      'unresolvedQuestions': 'int get unresolvedQuestions',
      'conflicts': 'int get conflicts',
      'openConflicts': 'int get openConflicts',
    },
  );
}

// =============================================================================
// SpecQuestionDraft Bridge
// =============================================================================

BridgedClass _createSpecQuestionDraftBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecQuestionDraft,
    name: 'SpecQuestionDraft',
    isAssignable: (v) => v is $tom_som_dart_runtime_29.SpecQuestionDraft,
    constructors: {
      '': (visitor, positional, named) {
        final id = D4.getRequiredNamedArg<String>(
          named,
          'id',
          'SpecQuestionDraft',
        );
        final topic = D4.getRequiredNamedArg<String>(
          named,
          'topic',
          'SpecQuestionDraft',
        );
        final text = D4.getRequiredNamedArg<String>(
          named,
          'text',
          'SpecQuestionDraft',
        );
        final options = named.containsKey('options') && named['options'] != null
            ? D4.coerceList<String>(named['options'], 'options')
            : const <String>[];
        final recommendation = D4.getNamedArgWithDefault<String>(
          named,
          'recommendation',
          '',
        );
        final assumption = D4.getNamedArgWithDefault<String>(
          named,
          'assumption',
          '',
        );
        final starred = D4.getNamedArgWithDefault<bool>(
          named,
          'starred',
          false,
        );
        final recommended = D4.getOptionalNamedArg<String?>(
          named,
          'recommended',
        );
        return $tom_som_dart_runtime_29.SpecQuestionDraft(
          id: id,
          topic: topic,
          text: text,
          options: options,
          recommendation: recommendation,
          assumption: assumption,
          starred: starred,
          recommended: recommended,
        );
      },
      'fromJson': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecQuestionDraft');
        if (positional.isEmpty) {
          throw ArgumentError(
            'SpecQuestionDraft: Missing required argument "j" at position 0',
          );
        }
        final j = D4.coerceMap<String, dynamic>(positional[0], 'j');
        return $tom_som_dart_runtime_29.SpecQuestionDraft.fromJson(j);
      },
    },
    getters: {
      'id': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecQuestionDraft>(
            target,
            'SpecQuestionDraft',
          )
          .id,
      'topic': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecQuestionDraft>(
            target,
            'SpecQuestionDraft',
          )
          .topic,
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecQuestionDraft>(
            target,
            'SpecQuestionDraft',
          )
          .text,
      'options': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecQuestionDraft>(
            target,
            'SpecQuestionDraft',
          )
          .options,
      'recommendation': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecQuestionDraft>(
            target,
            'SpecQuestionDraft',
          )
          .recommendation,
      'assumption': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecQuestionDraft>(
            target,
            'SpecQuestionDraft',
          )
          .assumption,
      'starred': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecQuestionDraft>(
            target,
            'SpecQuestionDraft',
          )
          .starred,
      'recommended': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecQuestionDraft>(
            target,
            'SpecQuestionDraft',
          )
          .recommended,
    },
    constructorSignatures: {
      '': 'const SpecQuestionDraft({required String id, required String topic, required String text, List<String> options = const [], String recommendation = \'\', String assumption = \'\', bool starred = false, String? recommended})',
      'fromJson': 'factory SpecQuestionDraft.fromJson(Map<String, dynamic> j)',
    },
    getterSignatures: {
      'id': 'String get id',
      'topic': 'String get topic',
      'text': 'String get text',
      'options': 'List<String> get options',
      'recommendation': 'String get recommendation',
      'assumption': 'String get assumption',
      'starred': 'bool get starred',
      'recommended': 'String? get recommended',
    },
  );
}

// =============================================================================
// SpecMarkEntry Bridge
// =============================================================================

BridgedClass _createSpecMarkEntryBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecMarkEntry,
    name: 'SpecMarkEntry',
    isAssignable: (v) => v is $tom_som_dart_runtime_29.SpecMarkEntry,
    constructors: {
      '': (visitor, positional, named) {
        final id = D4.getRequiredNamedArg<String>(named, 'id', 'SpecMarkEntry');
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecMarkEntry',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final line = D4.getRequiredNamedArg<int>(
          named,
          'line',
          'SpecMarkEntry',
        );
        final markKind = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_29.SpecMarkKind>(
              named,
              'markKind',
              'SpecMarkEntry',
            );
        final oldText = D4.getRequiredNamedArg<String>(
          named,
          'oldText',
          'SpecMarkEntry',
        );
        final newText = D4.getRequiredNamedArg<String>(
          named,
          'newText',
          'SpecMarkEntry',
        );
        final comment = D4.getOptionalNamedArg<String?>(named, 'comment');
        final markup = D4.getRequiredNamedArg<String>(
          named,
          'markup',
          'SpecMarkEntry',
        );
        final context = D4.getRequiredNamedArg<String>(
          named,
          'context',
          'SpecMarkEntry',
        );
        final authors = named.containsKey('authors') && named['authors'] != null
            ? D4.coerceList<String>(named['authors'], 'authors')
            : const <String>[];
        final votes = named.containsKey('votes') && named['votes'] != null
            ? D4.coerceList<$tom_som_dart_runtime_29.SpecMarkVote>(
                named['votes'],
                'votes',
              )
            : const <$tom_som_dart_runtime_29.SpecMarkVote>[];
        final quotedChange = D4.coerceMapOrNull<String, Object?>(
          named['quotedChange'],
          'quotedChange',
        );
        final commentId = D4.getOptionalNamedArg<String?>(named, 'commentId');
        final changeId = D4.getOptionalNamedArg<String?>(named, 'changeId');
        final changedAt = D4.getOptionalNamedArg<String?>(named, 'changedAt');
        return $tom_som_dart_runtime_29.SpecMarkEntry(
          id: id,
          path: path,
          field: field,
          line: line,
          markKind: markKind,
          oldText: oldText,
          newText: newText,
          comment: comment,
          markup: markup,
          context: context,
          authors: authors,
          votes: votes,
          quotedChange: quotedChange,
          commentId: commentId,
          changeId: changeId,
          changedAt: changedAt,
        );
      },
    },
    getters: {
      'id': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .id,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .field,
      'line': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .line,
      'markKind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .markKind,
      'oldText': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .oldText,
      'newText': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .newText,
      'comment': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .comment,
      'markup': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .markup,
      'context': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .context,
      'authors': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .authors,
      'votes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .votes,
      'quotedChange': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .quotedChange,
      'commentId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .commentId,
      'changedAt': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .changedAt,
      'changeId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
            target,
            'SpecMarkEntry',
          )
          .changeId,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_29.SpecMarkEntry>(
          target,
          'SpecMarkEntry',
        );
        final team = D4.getNamedArgWithDefault<bool>(named, 'team', false);
        return t.toJson(team: team);
      },
    },
    constructorSignatures: {
      '': 'const SpecMarkEntry({required String id, required String path, String? field, required int line, required SpecMarkKind markKind, required String oldText, required String newText, String? comment, required String markup, required String context, List<String> authors = const [], List<SpecMarkVote> votes = const [], Map<String, Object?>? quotedChange, String? commentId, String? changeId, String? changedAt})',
    },
    methodSignatures: {
      'toJson': 'Map<String, Object?> toJson({bool team = false})',
    },
    getterSignatures: {
      'id': 'String get id',
      'path': 'String get path',
      'field': 'String? get field',
      'line': 'int get line',
      'markKind': 'SpecMarkKind get markKind',
      'oldText': 'String get oldText',
      'newText': 'String get newText',
      'comment': 'String? get comment',
      'markup': 'String get markup',
      'context': 'String get context',
      'authors': 'List<String> get authors',
      'votes': 'List<SpecMarkVote> get votes',
      'quotedChange': 'Map<String, Object?>? get quotedChange',
      'commentId': 'String? get commentId',
      'changedAt': 'String? get changedAt',
      'changeId': 'String? get changeId',
    },
  );
}

// =============================================================================
// SpecMarkOutcome Bridge
// =============================================================================

BridgedClass _createSpecMarkOutcomeBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecMarkOutcome,
    name: 'SpecMarkOutcome',
    isAssignable: (v) => v is $tom_som_dart_runtime_29.SpecMarkOutcome,
    constructors: {
      '': (visitor, positional, named) {
        final id = D4.getRequiredNamedArg<String>(
          named,
          'id',
          'SpecMarkOutcome',
        );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecMarkOutcome',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final line = D4.getRequiredNamedArg<int>(
          named,
          'line',
          'SpecMarkOutcome',
        );
        final markKind = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_29.SpecMarkKind>(
              named,
              'markKind',
              'SpecMarkOutcome',
            );
        final decision = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_29.SpecMarkDecision>(
              named,
              'decision',
              'SpecMarkOutcome',
            );
        final markup = D4.getRequiredNamedArg<String>(
          named,
          'markup',
          'SpecMarkOutcome',
        );
        final result = D4.getRequiredNamedArg<String>(
          named,
          'result',
          'SpecMarkOutcome',
        );
        return $tom_som_dart_runtime_29.SpecMarkOutcome(
          id: id,
          path: path,
          field: field,
          line: line,
          markKind: markKind,
          decision: decision,
          markup: markup,
          result: result,
        );
      },
    },
    getters: {
      'id': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkOutcome>(
            target,
            'SpecMarkOutcome',
          )
          .id,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkOutcome>(
            target,
            'SpecMarkOutcome',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkOutcome>(
            target,
            'SpecMarkOutcome',
          )
          .field,
      'line': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkOutcome>(
            target,
            'SpecMarkOutcome',
          )
          .line,
      'markKind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkOutcome>(
            target,
            'SpecMarkOutcome',
          )
          .markKind,
      'decision': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkOutcome>(
            target,
            'SpecMarkOutcome',
          )
          .decision,
      'markup': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkOutcome>(
            target,
            'SpecMarkOutcome',
          )
          .markup,
      'result': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkOutcome>(
            target,
            'SpecMarkOutcome',
          )
          .result,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_29.SpecMarkOutcome>(
          target,
          'SpecMarkOutcome',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecMarkOutcome({required String id, required String path, String? field, required int line, required SpecMarkKind markKind, required SpecMarkDecision decision, required String markup, required String result})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'id': 'String get id',
      'path': 'String get path',
      'field': 'String? get field',
      'line': 'int get line',
      'markKind': 'SpecMarkKind get markKind',
      'decision': 'SpecMarkDecision get decision',
      'markup': 'String get markup',
      'result': 'String get result',
    },
  );
}

// =============================================================================
// SpecMarkIssue Bridge
// =============================================================================

BridgedClass _createSpecMarkIssueBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecMarkIssue,
    name: 'SpecMarkIssue',
    isAssignable: (v) => v is $tom_som_dart_runtime_29.SpecMarkIssue,
    constructors: {
      '': (visitor, positional, named) {
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecMarkIssue',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final line = D4.getRequiredNamedArg<int>(
          named,
          'line',
          'SpecMarkIssue',
        );
        final issue = D4.getRequiredNamedArg<String>(
          named,
          'issue',
          'SpecMarkIssue',
        );
        return $tom_som_dart_runtime_29.SpecMarkIssue(
          path: path,
          field: field,
          line: line,
          issue: issue,
        );
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkIssue>(
            target,
            'SpecMarkIssue',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkIssue>(
            target,
            'SpecMarkIssue',
          )
          .field,
      'line': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkIssue>(
            target,
            'SpecMarkIssue',
          )
          .line,
      'issue': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkIssue>(
            target,
            'SpecMarkIssue',
          )
          .issue,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_29.SpecMarkIssue>(
          target,
          'SpecMarkIssue',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecMarkIssue({required String path, String? field, required int line, required String issue})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'path': 'String get path',
      'field': 'String? get field',
      'line': 'int get line',
      'issue': 'String get issue',
    },
  );
}

// =============================================================================
// SpecConflictOutcome Bridge
// =============================================================================

BridgedClass _createSpecConflictOutcomeBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecConflictOutcome,
    name: 'SpecConflictOutcome',
    isAssignable: (v) => v is $tom_som_dart_runtime_29.SpecConflictOutcome,
    constructors: {
      '': (visitor, positional, named) {
        final id = D4.getRequiredNamedArg<String>(
          named,
          'id',
          'SpecConflictOutcome',
        );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecConflictOutcome',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final line = D4.getRequiredNamedArg<int>(
          named,
          'line',
          'SpecConflictOutcome',
        );
        final decision = D4.getRequiredNamedArg<String>(
          named,
          'decision',
          'SpecConflictOutcome',
        );
        final result = D4.getRequiredNamedArg<String>(
          named,
          'result',
          'SpecConflictOutcome',
        );
        return $tom_som_dart_runtime_29.SpecConflictOutcome(
          id: id,
          path: path,
          field: field,
          line: line,
          decision: decision,
          result: result,
        );
      },
    },
    getters: {
      'id': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecConflictOutcome>(
            target,
            'SpecConflictOutcome',
          )
          .id,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecConflictOutcome>(
            target,
            'SpecConflictOutcome',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecConflictOutcome>(
            target,
            'SpecConflictOutcome',
          )
          .field,
      'line': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecConflictOutcome>(
            target,
            'SpecConflictOutcome',
          )
          .line,
      'decision': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecConflictOutcome>(
            target,
            'SpecConflictOutcome',
          )
          .decision,
      'result': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecConflictOutcome>(
            target,
            'SpecConflictOutcome',
          )
          .result,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecConflictOutcome>(
              target,
              'SpecConflictOutcome',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecConflictOutcome({required String id, required String path, String? field, required int line, required String decision, required String result})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'id': 'String get id',
      'path': 'String get path',
      'field': 'String? get field',
      'line': 'int get line',
      'decision': 'String get decision',
      'result': 'String get result',
    },
  );
}

// =============================================================================
// SpecMarkReport Bridge
// =============================================================================

BridgedClass _createSpecMarkReportBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecMarkReport,
    name: 'SpecMarkReport',
    isAssignable: (v) => v is $tom_som_dart_runtime_29.SpecMarkReport,
    constructors: {
      '': (visitor, positional, named) {
        final applied = named.containsKey('applied') && named['applied'] != null
            ? D4.coerceList<$tom_som_dart_runtime_29.SpecMarkOutcome>(
                named['applied'],
                'applied',
              )
            : const <$tom_som_dart_runtime_29.SpecMarkOutcome>[];
        final malformed =
            named.containsKey('malformed') && named['malformed'] != null
            ? D4.coerceList<$tom_som_dart_runtime_29.SpecMarkIssue>(
                named['malformed'],
                'malformed',
              )
            : const <$tom_som_dart_runtime_29.SpecMarkIssue>[];
        final conflicts = D4
            .coerceListOrNull<$tom_som_dart_runtime_29.SpecConflictOutcome>(
              named['conflicts'],
              'conflicts',
            );
        return $tom_som_dart_runtime_29.SpecMarkReport(
          applied: applied,
          malformed: malformed,
          conflicts: conflicts,
        );
      },
    },
    getters: {
      'applied': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkReport>(
            target,
            'SpecMarkReport',
          )
          .applied,
      'malformed': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkReport>(
            target,
            'SpecMarkReport',
          )
          .malformed,
      'conflicts': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkReport>(
            target,
            'SpecMarkReport',
          )
          .conflicts,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_29.SpecMarkReport>(
          target,
          'SpecMarkReport',
        );
        final team = D4.getNamedArgWithDefault<bool>(named, 'team', false);
        return t.toJson(team: team);
      },
    },
    constructorSignatures: {
      '': 'const SpecMarkReport({List<SpecMarkOutcome> applied = const [], List<SpecMarkIssue> malformed = const [], List<SpecConflictOutcome>? conflicts})',
    },
    methodSignatures: {
      'toJson': 'Map<String, Object?> toJson({bool team = false})',
    },
    getterSignatures: {
      'applied': 'List<SpecMarkOutcome> get applied',
      'malformed': 'List<SpecMarkIssue> get malformed',
      'conflicts': 'List<SpecConflictOutcome>? get conflicts',
    },
  );
}

// =============================================================================
// SpecReviewAnnotationError Bridge
// =============================================================================

BridgedClass _createSpecReviewAnnotationErrorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecReviewAnnotationError,
    name: 'SpecReviewAnnotationError',
    isAssignable: (v) =>
        v is $tom_som_dart_runtime_29.SpecReviewAnnotationError,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecReviewAnnotationError');
        final message = D4.getRequiredArg<String>(
          positional,
          0,
          'message',
          'SpecReviewAnnotationError',
        );
        return $tom_som_dart_runtime_29.SpecReviewAnnotationError(message);
      },
    },
    getters: {
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotationError>(
            target,
            'SpecReviewAnnotationError',
          )
          .message,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotationError>(
              target,
              'SpecReviewAnnotationError',
            );
        return t.toString();
      },
    },
    constructorSignatures: {'': 'SpecReviewAnnotationError(String message)'},
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {'message': 'String get message'},
  );
}

// =============================================================================
// SpecReviewAnnotations Bridge
// =============================================================================

BridgedClass _createSpecReviewAnnotationsBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecReviewAnnotations,
    name: 'SpecReviewAnnotations',
    isAssignable: (v) => v is $tom_som_dart_runtime_29.SpecReviewAnnotations,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecReviewAnnotations');
        final doc = D4.getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
          positional,
          0,
          'doc',
          'SpecReviewAnnotations',
        );
        final qualifier = D4.getOptionalNamedArg<String?>(named, 'qualifier');
        final clockRaw = named['clock'];
        return $tom_som_dart_runtime_29.SpecReviewAnnotations(
          doc,
          qualifier: qualifier,
          clock: clockRaw == null
              ? null
              : (() {
                      return D4.callInterpreterCallback(visitor!, clockRaw, [])
                          as String;
                    })
                    as String Function(),
        );
      },
    },
    getters: {
      'doc': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
            target,
            'SpecReviewAnnotations',
          )
          .doc,
      'qualifier': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
            target,
            'SpecReviewAnnotations',
          )
          .qualifier,
      'clock': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
            target,
            'SpecReviewAnnotations',
          )
          .clock,
    },
    methods: {
      'list': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        return t.list();
      },
      'counts': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        return t.counts();
      },
      'nextCommentId': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        final floor = D4.getNamedArgWithDefault<int>(named, 'floor', 0);
        return t.nextCommentId(floor: floor);
      },
      'assignCommentIds': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        final floor = D4.getNamedArgWithDefault<int>(named, 'floor', 0);
        return t.assignCommentIds(floor: floor);
      },
      'insertComment': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'insertComment',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final afterParagraph = D4.getRequiredNamedArg<int>(
          named,
          'afterParagraph',
          'insertComment',
        );
        final text = D4.getRequiredNamedArg<String>(
          named,
          'text',
          'insertComment',
        );
        final author = D4.getOptionalNamedArg<String?>(named, 'author');
        final id = D4.getOptionalNamedArg<String?>(named, 'id');
        final at = D4.getOptionalNamedArg<String?>(named, 'at');
        return t.insertComment(
          path: path,
          field: field,
          afterParagraph: afterParagraph,
          text: text,
          author: author,
          id: id,
          at: at,
        );
      },
      'insertQuestion': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'insertQuestion',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final afterParagraph = D4.getRequiredNamedArg<int>(
          named,
          'afterParagraph',
          'insertQuestion',
        );
        final question = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_29.SpecQuestionDraft>(
              named,
              'question',
              'insertQuestion',
            );
        final at = D4.getOptionalNamedArg<String?>(named, 'at');
        t.insertQuestion(
          path: path,
          field: field,
          afterParagraph: afterParagraph,
          question: question,
          at: at,
        );
        return null;
      },
      'insertQuestionAfterComment':
          (visitor, target, positional, named, typeArgs) {
            final t = D4
                .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
                  target,
                  'SpecReviewAnnotations',
                );
            D4.requireMinArgs(positional, 2, 'insertQuestionAfterComment');
            final commentId = D4.getRequiredArg<String>(
              positional,
              0,
              'commentId',
              'insertQuestionAfterComment',
            );
            final question = D4
                .getRequiredArg<$tom_som_dart_runtime_29.SpecQuestionDraft>(
                  positional,
                  1,
                  'question',
                  'insertQuestionAfterComment',
                );
            final at = D4.getOptionalNamedArg<String?>(named, 'at');
            t.insertQuestionAfterComment(commentId, question, at: at);
            return null;
          },
      'setAnswer': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        D4.requireMinArgs(positional, 2, 'setAnswer');
        final questionId = D4.getRequiredArg<String>(
          positional,
          0,
          'questionId',
          'setAnswer',
        );
        final answer = D4.getRequiredArg<String>(
          positional,
          1,
          'answer',
          'setAnswer',
        );
        final author = D4.getOptionalNamedArg<String?>(named, 'author');
        final at = D4.getOptionalNamedArg<String?>(named, 'at');
        t.setAnswer(questionId, answer, author: author, at: at);
        return null;
      },
      'editComment': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        D4.requireMinArgs(positional, 2, 'editComment');
        final commentId = D4.getRequiredArg<String>(
          positional,
          0,
          'commentId',
          'editComment',
        );
        final text = D4.getRequiredArg<String>(
          positional,
          1,
          'text',
          'editComment',
        );
        final at = D4.getOptionalNamedArg<String?>(named, 'at');
        t.editComment(commentId, text, at: at);
        return null;
      },
      'resolve': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        D4.requireMinArgs(positional, 1, 'resolve');
        final id = D4.getRequiredArg<String>(positional, 0, 'id', 'resolve');
        t.resolve(id);
        return null;
      },
      'applyMark': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        final path = D4.getRequiredNamedArg<String>(named, 'path', 'applyMark');
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final index = D4.getRequiredNamedArg<int>(named, 'index', 'applyMark');
        final accept = D4.getNamedArgWithDefault<bool>(named, 'accept', true);
        t.applyMark(path: path, field: field, index: index, accept: accept);
        return null;
      },
      'revision': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        return t.revision();
      },
      'listMarks': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        final path = D4.getOptionalNamedArg<String?>(named, 'path');
        return t.listMarks(path: path);
      },
      'decideMarks': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        D4.requireMinArgs(positional, 1, 'decideMarks');
        if (positional.isEmpty) {
          throw ArgumentError(
            'decideMarks: Missing required argument "decisions" at position 0',
          );
        }
        final decisions = D4
            .coerceMap<String, $tom_som_dart_runtime_29.SpecMarkDecision>(
              positional[0],
              'decisions',
            );
        final revision = D4.getRequiredNamedArg<String>(
          named,
          'revision',
          'decideMarks',
        );
        return t.decideMarks(decisions, revision: revision);
      },
      'acceptAllMarks': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        final path = D4.getOptionalNamedArg<String?>(named, 'path');
        return t.acceptAllMarks(path: path);
      },
      'rejectAllMarks': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        final path = D4.getOptionalNamedArg<String?>(named, 'path');
        return t.rejectAllMarks(path: path);
      },
      'commentChange': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        D4.requireMinArgs(positional, 2, 'commentChange');
        final markId = D4.getRequiredArg<String>(
          positional,
          0,
          'markId',
          'commentChange',
        );
        final text = D4.getRequiredArg<String>(
          positional,
          1,
          'text',
          'commentChange',
        );
        final author = D4.getOptionalNamedArg<String?>(named, 'author');
        final revision = D4.getOptionalNamedArg<String?>(named, 'revision');
        final at = D4.getOptionalNamedArg<String?>(named, 'at');
        return t.commentChange(
          markId,
          text,
          author: author,
          revision: revision,
          at: at,
        );
      },
      'editMarkComment': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        D4.requireMinArgs(positional, 2, 'editMarkComment');
        final markId = D4.getRequiredArg<String>(
          positional,
          0,
          'markId',
          'editMarkComment',
        );
        final text = D4.getRequiredArg<String>(
          positional,
          1,
          'text',
          'editMarkComment',
        );
        final revision = D4.getOptionalNamedArg<String?>(named, 'revision');
        final at = D4.getOptionalNamedArg<String?>(named, 'at');
        t.editMarkComment(markId, text, revision: revision, at: at);
        return null;
      },
      'removeAllAnnotations': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        return t.removeAllAnnotations();
      },
      'setMarked': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        final path = D4.getRequiredNamedArg<String>(named, 'path', 'setMarked');
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final text = D4.getRequiredNamedArg<String>(named, 'text', 'setMarked');
        final author = D4.getOptionalNamedArg<String?>(named, 'author');
        final at = D4.getOptionalNamedArg<String?>(named, 'at');
        return t.setMarked(
          path: path,
          field: field,
          text: text,
          author: author,
          at: at,
        );
      },
      'markAgainst': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'markAgainst',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final earlier = D4.getRequiredNamedArg<String>(
          named,
          'earlier',
          'markAgainst',
        );
        final author = D4.getOptionalNamedArg<String?>(named, 'author');
        final at = D4.getOptionalNamedArg<String?>(named, 'at');
        return t.markAgainst(
          path: path,
          field: field,
          earlier: earlier,
          author: author,
          at: at,
        );
      },
      'paragraphs': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'paragraphs',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        return t.paragraphs(path: path, field: field);
      },
      'stripped': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        return t.stripped();
      },
      'validate': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_29.SpecReviewAnnotations>(
              target,
              'SpecReviewAnnotations',
            );
        return t.validate();
      },
    },
    constructorSignatures: {
      '': 'SpecReviewAnnotations(SpecDocument doc, {String? qualifier, String Function()? clock})',
    },
    methodSignatures: {
      'list': 'List<SpecReviewAnnotation> list()',
      'counts': 'SpecReviewAnnotationCounts counts()',
      'nextCommentId': 'String nextCommentId({int floor = 0})',
      'assignCommentIds': 'List<String> assignCommentIds({int floor = 0})',
      'insertComment':
          'String insertComment({required String path, String? field, required int afterParagraph, required String text, String? author, String? id, String? at})',
      'insertQuestion':
          'void insertQuestion({required String path, String? field, required int afterParagraph, required SpecQuestionDraft question, String? at})',
      'insertQuestionAfterComment':
          'void insertQuestionAfterComment(String commentId, SpecQuestionDraft question, {String? at})',
      'setAnswer':
          'void setAnswer(String questionId, String answer, {String? author, String? at})',
      'editComment':
          'void editComment(String commentId, String text, {String? at})',
      'resolve': 'void resolve(String id)',
      'applyMark':
          'void applyMark({required String path, String? field, required int index, bool accept = true})',
      'revision': 'String revision()',
      'listMarks': 'List<SpecMarkEntry> listMarks({String? path})',
      'decideMarks':
          'SpecMarkReport decideMarks(Map<String, SpecMarkDecision> decisions, {required String revision})',
      'acceptAllMarks': 'SpecMarkReport acceptAllMarks({String? path})',
      'rejectAllMarks': 'SpecMarkReport rejectAllMarks({String? path})',
      'commentChange':
          'String commentChange(String markId, String text, {String? author, String? revision, String? at})',
      'editMarkComment':
          'void editMarkComment(String markId, String text, {String? revision, String? at})',
      'removeAllAnnotations': 'SpecMarkReport removeAllAnnotations()',
      'setMarked':
          'SpecMarkedChange setMarked({required String path, String? field, required String text, String? author, String? at})',
      'markAgainst':
          'SpecMarkedChange markAgainst({required String path, String? field, required String earlier, String? author, String? at})',
      'paragraphs':
          'List<SpecParagraph> paragraphs({required String path, String? field})',
      'stripped': 'SpecDocument stripped()',
      'validate': 'List<SpecValidationError> validate()',
    },
    getterSignatures: {
      'doc': 'SpecDocument get doc',
      'qualifier': 'String? get qualifier',
      'clock': 'String Function()? get clock',
    },
  );
}

// =============================================================================
// SpecMarkedChange Bridge
// =============================================================================

BridgedClass _createSpecMarkedChangeBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_29.SpecMarkedChange,
    name: 'SpecMarkedChange',
    isAssignable: (v) => v is $tom_som_dart_runtime_29.SpecMarkedChange,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecMarkedChange');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'SpecMarkedChange',
        );
        final exact = D4.getRequiredNamedArg<bool>(
          named,
          'exact',
          'SpecMarkedChange',
        );
        return $tom_som_dart_runtime_29.SpecMarkedChange(text, exact: exact);
      },
    },
    getters: {
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkedChange>(
            target,
            'SpecMarkedChange',
          )
          .text,
      'exact': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_29.SpecMarkedChange>(
            target,
            'SpecMarkedChange',
          )
          .exact,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_29.SpecMarkedChange>(
          target,
          'SpecMarkedChange',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecMarkedChange(String text, {required bool exact})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {'text': 'String get text', 'exact': 'bool get exact'},
  );
}

// =============================================================================
// SpecReviewMember Bridge
// =============================================================================

BridgedClass _createSpecReviewMemberBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_30.SpecReviewMember,
    name: 'SpecReviewMember',
    isAssignable: (v) => v is $tom_som_dart_runtime_30.SpecReviewMember,
    constructors: {
      '': (visitor, positional, named) {
        final memberId = D4.getRequiredNamedArg<String>(
          named,
          'memberId',
          'SpecReviewMember',
        );
        final displayName = D4.getRequiredNamedArg<String>(
          named,
          'displayName',
          'SpecReviewMember',
        );
        final role = D4.getRequiredNamedArg<String>(
          named,
          'role',
          'SpecReviewMember',
        );
        return $tom_som_dart_runtime_30.SpecReviewMember(
          memberId: memberId,
          displayName: displayName,
          role: role,
        );
      },
      'fromJson': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecReviewMember');
        if (positional.isEmpty) {
          throw ArgumentError(
            'SpecReviewMember: Missing required argument "j" at position 0',
          );
        }
        final j = D4.coerceMap<String, dynamic>(positional[0], 'j');
        return $tom_som_dart_runtime_30.SpecReviewMember.fromJson(j);
      },
    },
    getters: {
      'memberId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMember>(
            target,
            'SpecReviewMember',
          )
          .memberId,
      'displayName': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMember>(
            target,
            'SpecReviewMember',
          )
          .displayName,
      'role': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMember>(
            target,
            'SpecReviewMember',
          )
          .role,
    },
    constructorSignatures: {
      '': 'const SpecReviewMember({required String memberId, required String displayName, required String role})',
      'fromJson': 'factory SpecReviewMember.fromJson(Map<String, dynamic> j)',
    },
    getterSignatures: {
      'memberId': 'String get memberId',
      'displayName': 'String get displayName',
      'role': 'String get role',
    },
  );
}

// =============================================================================
// SpecReviewedCopy Bridge
// =============================================================================

BridgedClass _createSpecReviewedCopyBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_30.SpecReviewedCopy,
    name: 'SpecReviewedCopy',
    isAssignable: (v) => v is $tom_som_dart_runtime_30.SpecReviewedCopy,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        final memberId = D4.getRequiredNamedArg<String>(
          named,
          'memberId',
          'SpecReviewedCopy',
        );
        final displayName = D4.getRequiredNamedArg<String>(
          named,
          'displayName',
          'SpecReviewedCopy',
        );
        final role = D4.getRequiredNamedArg<String>(
          named,
          'role',
          'SpecReviewedCopy',
        );
        final document = D4.getRequiredNamedArg<dynamic>(
          named,
          'document',
          'SpecReviewedCopy',
        );
        return $tom_som_dart_runtime_30.SpecReviewedCopy(
          memberId: memberId,
          displayName: displayName,
          role: role,
          document: document,
        );
      },
    },
    getters: {
      'memberId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewedCopy>(
            target,
            'SpecReviewedCopy',
          )
          .memberId,
      'displayName': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewedCopy>(
            target,
            'SpecReviewedCopy',
          )
          .displayName,
      'role': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewedCopy>(
            target,
            'SpecReviewedCopy',
          )
          .role,
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewedCopy>(
            target,
            'SpecReviewedCopy',
          )
          .document,
    },
    constructorSignatures: {
      '': 'const SpecReviewedCopy({required String memberId, required String displayName, required String role, required D document})',
    },
    getterSignatures: {
      'memberId': 'String get memberId',
      'displayName': 'String get displayName',
      'role': 'String get role',
      'document': 'D get document',
    },
  );
}

// =============================================================================
// SpecReviewMergeOptions Bridge
// =============================================================================

BridgedClass _createSpecReviewMergeOptionsBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_30.SpecReviewMergeOptions,
    name: 'SpecReviewMergeOptions',
    isAssignable: (v) => v is $tom_som_dart_runtime_30.SpecReviewMergeOptions,
    constructors: {
      '': (visitor, positional, named) {
        if (!named.containsKey('team') || named['team'] == null) {
          throw ArgumentError(
            'SpecReviewMergeOptions: Missing required named argument "team"',
          );
        }
        final team = D4.coerceList<$tom_som_dart_runtime_30.SpecReviewMember>(
          named['team'],
          'team',
        );
        final date = D4.getRequiredNamedArg<String>(
          named,
          'date',
          'SpecReviewMergeOptions',
        );
        final author = D4.getRequiredNamedArg<String>(
          named,
          'author',
          'SpecReviewMergeOptions',
        );
        final questionPrefix = D4.getNamedArgWithDefault<String>(
          named,
          'questionPrefix',
          'RQ',
        );
        final model = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_22.SpecModel?>(
              named,
              'model',
            );
        return $tom_som_dart_runtime_30.SpecReviewMergeOptions(
          team: team,
          date: date,
          author: author,
          questionPrefix: questionPrefix,
          model: model,
        );
      },
    },
    getters: {
      'team': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeOptions>(
            target,
            'SpecReviewMergeOptions',
          )
          .team,
      'date': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeOptions>(
            target,
            'SpecReviewMergeOptions',
          )
          .date,
      'author': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeOptions>(
            target,
            'SpecReviewMergeOptions',
          )
          .author,
      'questionPrefix': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeOptions>(
            target,
            'SpecReviewMergeOptions',
          )
          .questionPrefix,
      'model': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeOptions>(
            target,
            'SpecReviewMergeOptions',
          )
          .model,
    },
    constructorSignatures: {
      '': 'const SpecReviewMergeOptions({required List<SpecReviewMember> team, required String date, required String author, String questionPrefix = \'RQ\', SpecModel? model})',
    },
    getterSignatures: {
      'team': 'List<SpecReviewMember> get team',
      'date': 'String get date',
      'author': 'String get author',
      'questionPrefix': 'String get questionPrefix',
      'model': 'SpecModel? get model',
    },
  );
}

// =============================================================================
// SpecReviewMergeError Bridge
// =============================================================================

BridgedClass _createSpecReviewMergeErrorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_30.SpecReviewMergeError,
    name: 'SpecReviewMergeError',
    isAssignable: (v) => v is $tom_som_dart_runtime_30.SpecReviewMergeError,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecReviewMergeError');
        final message = D4.getRequiredArg<String>(
          positional,
          0,
          'message',
          'SpecReviewMergeError',
        );
        return $tom_som_dart_runtime_30.SpecReviewMergeError(message);
      },
    },
    getters: {
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeError>(
            target,
            'SpecReviewMergeError',
          )
          .message,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeError>(
              target,
              'SpecReviewMergeError',
            );
        return t.toString();
      },
    },
    constructorSignatures: {'': 'SpecReviewMergeError(String message)'},
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {'message': 'String get message'},
  );
}

// =============================================================================
// SpecMergeReviewer Bridge
// =============================================================================

BridgedClass _createSpecMergeReviewerBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_30.SpecMergeReviewer,
    name: 'SpecMergeReviewer',
    isAssignable: (v) => v is $tom_som_dart_runtime_30.SpecMergeReviewer,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        final memberId = D4.getRequiredNamedArg<String>(
          named,
          'memberId',
          'SpecMergeReviewer',
        );
        final displayName = D4.getRequiredNamedArg<String>(
          named,
          'displayName',
          'SpecMergeReviewer',
        );
        final role = D4.getRequiredNamedArg<String>(
          named,
          'role',
          'SpecMergeReviewer',
        );
        final guest = D4.getRequiredNamedArg<bool>(
          named,
          'guest',
          'SpecMergeReviewer',
        );
        return $tom_som_dart_runtime_30.SpecMergeReviewer(
          memberId: memberId,
          displayName: displayName,
          role: role,
          guest: guest,
        );
      },
    },
    getters: {
      'memberId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeReviewer>(
            target,
            'SpecMergeReviewer',
          )
          .memberId,
      'displayName': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeReviewer>(
            target,
            'SpecMergeReviewer',
          )
          .displayName,
      'role': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeReviewer>(
            target,
            'SpecMergeReviewer',
          )
          .role,
      'guest': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeReviewer>(
            target,
            'SpecMergeReviewer',
          )
          .guest,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_30.SpecMergeReviewer>(
          target,
          'SpecMergeReviewer',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecMergeReviewer({required String memberId, required String displayName, required String role, required bool guest})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'memberId': 'String get memberId',
      'displayName': 'String get displayName',
      'role': 'String get role',
      'guest': 'bool get guest',
    },
  );
}

// =============================================================================
// SpecMergeConflict Bridge
// =============================================================================

BridgedClass _createSpecMergeConflictBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_30.SpecMergeConflict,
    name: 'SpecMergeConflict',
    isAssignable: (v) => v is $tom_som_dart_runtime_30.SpecMergeConflict,
    constructors: {
      '': (visitor, positional, named) {
        final id = D4.getRequiredNamedArg<String>(
          named,
          'id',
          'SpecMergeConflict',
        );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecMergeConflict',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final paragraph = D4.getOptionalNamedArg<int?>(named, 'paragraph');
        if (!named.containsKey('members') || named['members'] == null) {
          throw ArgumentError(
            'SpecMergeConflict: Missing required named argument "members"',
          );
        }
        final members = D4.coerceList<String>(named['members'], 'members');
        return $tom_som_dart_runtime_30.SpecMergeConflict(
          id: id,
          path: path,
          field: field,
          paragraph: paragraph,
          members: members,
        );
      },
    },
    getters: {
      'id': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeConflict>(
            target,
            'SpecMergeConflict',
          )
          .id,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeConflict>(
            target,
            'SpecMergeConflict',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeConflict>(
            target,
            'SpecMergeConflict',
          )
          .field,
      'paragraph': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeConflict>(
            target,
            'SpecMergeConflict',
          )
          .paragraph,
      'members': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeConflict>(
            target,
            'SpecMergeConflict',
          )
          .members,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_30.SpecMergeConflict>(
          target,
          'SpecMergeConflict',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecMergeConflict({required String id, required String path, String? field, int? paragraph, required List<String> members})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'id': 'String get id',
      'path': 'String get path',
      'field': 'String? get field',
      'paragraph': 'int? get paragraph',
      'members': 'List<String> get members',
    },
  );
}

// =============================================================================
// SpecMergeVotes Bridge
// =============================================================================

BridgedClass _createSpecMergeVotesBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_30.SpecMergeVotes,
    name: 'SpecMergeVotes',
    isAssignable: (v) => v is $tom_som_dart_runtime_30.SpecMergeVotes,
    constructors: {
      '': (visitor, positional, named) {
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecMergeVotes',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final markup = D4.getRequiredNamedArg<String>(
          named,
          'markup',
          'SpecMergeVotes',
        );
        if (!named.containsKey('votes') || named['votes'] == null) {
          throw ArgumentError(
            'SpecMergeVotes: Missing required named argument "votes"',
          );
        }
        final votes = D4.coerceList<$tom_som_dart_runtime_29.SpecMarkVote>(
          named['votes'],
          'votes',
        );
        return $tom_som_dart_runtime_30.SpecMergeVotes(
          path: path,
          field: field,
          markup: markup,
          votes: votes,
        );
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeVotes>(
            target,
            'SpecMergeVotes',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeVotes>(
            target,
            'SpecMergeVotes',
          )
          .field,
      'markup': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeVotes>(
            target,
            'SpecMergeVotes',
          )
          .markup,
      'votes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeVotes>(
            target,
            'SpecMergeVotes',
          )
          .votes,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_30.SpecMergeVotes>(
          target,
          'SpecMergeVotes',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecMergeVotes({required String path, String? field, required String markup, required List<SpecMarkVote> votes})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'path': 'String get path',
      'field': 'String? get field',
      'markup': 'String get markup',
      'votes': 'List<SpecMarkVote> get votes',
    },
  );
}

// =============================================================================
// SpecMergeUnanimous Bridge
// =============================================================================

BridgedClass _createSpecMergeUnanimousBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_30.SpecMergeUnanimous,
    name: 'SpecMergeUnanimous',
    isAssignable: (v) => v is $tom_som_dart_runtime_30.SpecMergeUnanimous,
    constructors: {
      '': (visitor, positional, named) {
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecMergeUnanimous',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final markup = D4.getRequiredNamedArg<String>(
          named,
          'markup',
          'SpecMergeUnanimous',
        );
        final decision = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_29.SpecVote>(
              named,
              'decision',
              'SpecMergeUnanimous',
            );
        final result = D4.getRequiredNamedArg<String>(
          named,
          'result',
          'SpecMergeUnanimous',
        );
        return $tom_som_dart_runtime_30.SpecMergeUnanimous(
          path: path,
          field: field,
          markup: markup,
          decision: decision,
          result: result,
        );
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeUnanimous>(
            target,
            'SpecMergeUnanimous',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeUnanimous>(
            target,
            'SpecMergeUnanimous',
          )
          .field,
      'markup': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeUnanimous>(
            target,
            'SpecMergeUnanimous',
          )
          .markup,
      'decision': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeUnanimous>(
            target,
            'SpecMergeUnanimous',
          )
          .decision,
      'result': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeUnanimous>(
            target,
            'SpecMergeUnanimous',
          )
          .result,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_30.SpecMergeUnanimous>(
              target,
              'SpecMergeUnanimous',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecMergeUnanimous({required String path, String? field, required String markup, required SpecVote decision, required String result})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'path': 'String get path',
      'field': 'String? get field',
      'markup': 'String get markup',
      'decision': 'SpecVote get decision',
      'result': 'String get result',
    },
  );
}

// =============================================================================
// SpecMergeAnswers Bridge
// =============================================================================

BridgedClass _createSpecMergeAnswersBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_30.SpecMergeAnswers,
    name: 'SpecMergeAnswers',
    isAssignable: (v) => v is $tom_som_dart_runtime_30.SpecMergeAnswers,
    constructors: {
      '': (visitor, positional, named) {
        final questionId = D4.getRequiredNamedArg<String>(
          named,
          'questionId',
          'SpecMergeAnswers',
        );
        if (!named.containsKey('members') || named['members'] == null) {
          throw ArgumentError(
            'SpecMergeAnswers: Missing required named argument "members"',
          );
        }
        final members = D4.coerceList<String>(named['members'], 'members');
        return $tom_som_dart_runtime_30.SpecMergeAnswers(
          questionId: questionId,
          members: members,
        );
      },
    },
    getters: {
      'questionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeAnswers>(
            target,
            'SpecMergeAnswers',
          )
          .questionId,
      'members': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeAnswers>(
            target,
            'SpecMergeAnswers',
          )
          .members,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_30.SpecMergeAnswers>(
          target,
          'SpecMergeAnswers',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecMergeAnswers({required String questionId, required List<String> members})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'questionId': 'String get questionId',
      'members': 'List<String> get members',
    },
  );
}

// =============================================================================
// SpecMergeComment Bridge
// =============================================================================

BridgedClass _createSpecMergeCommentBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_30.SpecMergeComment,
    name: 'SpecMergeComment',
    isAssignable: (v) => v is $tom_som_dart_runtime_30.SpecMergeComment,
    constructors: {
      '': (visitor, positional, named) {
        final id = D4.getRequiredNamedArg<String>(
          named,
          'id',
          'SpecMergeComment',
        );
        final author = D4.getRequiredNamedArg<String>(
          named,
          'author',
          'SpecMergeComment',
        );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecMergeComment',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        return $tom_som_dart_runtime_30.SpecMergeComment(
          id: id,
          author: author,
          path: path,
          field: field,
        );
      },
    },
    getters: {
      'id': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeComment>(
            target,
            'SpecMergeComment',
          )
          .id,
      'author': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeComment>(
            target,
            'SpecMergeComment',
          )
          .author,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeComment>(
            target,
            'SpecMergeComment',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeComment>(
            target,
            'SpecMergeComment',
          )
          .field,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_30.SpecMergeComment>(
          target,
          'SpecMergeComment',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecMergeComment({required String id, required String author, required String path, String? field})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'id': 'String get id',
      'author': 'String get author',
      'path': 'String get path',
      'field': 'String? get field',
    },
  );
}

// =============================================================================
// SpecMergeAddition Bridge
// =============================================================================

BridgedClass _createSpecMergeAdditionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_30.SpecMergeAddition,
    name: 'SpecMergeAddition',
    isAssignable: (v) => v is $tom_som_dart_runtime_30.SpecMergeAddition,
    constructors: {
      '': (visitor, positional, named) {
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecMergeAddition',
        );
        if (!named.containsKey('members') || named['members'] == null) {
          throw ArgumentError(
            'SpecMergeAddition: Missing required named argument "members"',
          );
        }
        final members = D4.coerceList<String>(named['members'], 'members');
        return $tom_som_dart_runtime_30.SpecMergeAddition(
          path: path,
          members: members,
        );
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeAddition>(
            target,
            'SpecMergeAddition',
          )
          .path,
      'members': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeAddition>(
            target,
            'SpecMergeAddition',
          )
          .members,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_30.SpecMergeAddition>(
          target,
          'SpecMergeAddition',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecMergeAddition({required String path, required List<String> members})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'path': 'String get path',
      'members': 'List<String> get members',
    },
  );
}

// =============================================================================
// SpecMergeGuestQuestion Bridge
// =============================================================================

BridgedClass _createSpecMergeGuestQuestionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_30.SpecMergeGuestQuestion,
    name: 'SpecMergeGuestQuestion',
    isAssignable: (v) => v is $tom_som_dart_runtime_30.SpecMergeGuestQuestion,
    constructors: {
      '': (visitor, positional, named) {
        final id = D4.getRequiredNamedArg<String>(
          named,
          'id',
          'SpecMergeGuestQuestion',
        );
        final memberId = D4.getRequiredNamedArg<String>(
          named,
          'memberId',
          'SpecMergeGuestQuestion',
        );
        final path = D4.getOptionalNamedArg<String?>(named, 'path');
        return $tom_som_dart_runtime_30.SpecMergeGuestQuestion(
          id: id,
          memberId: memberId,
          path: path,
        );
      },
    },
    getters: {
      'id': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeGuestQuestion>(
            target,
            'SpecMergeGuestQuestion',
          )
          .id,
      'memberId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeGuestQuestion>(
            target,
            'SpecMergeGuestQuestion',
          )
          .memberId,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeGuestQuestion>(
            target,
            'SpecMergeGuestQuestion',
          )
          .path,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_30.SpecMergeGuestQuestion>(
              target,
              'SpecMergeGuestQuestion',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecMergeGuestQuestion({required String id, required String memberId, String? path})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'id': 'String get id',
      'memberId': 'String get memberId',
      'path': 'String? get path',
    },
  );
}

// =============================================================================
// SpecMergeRevision Bridge
// =============================================================================

BridgedClass _createSpecMergeRevisionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_30.SpecMergeRevision,
    name: 'SpecMergeRevision',
    isAssignable: (v) => v is $tom_som_dart_runtime_30.SpecMergeRevision,
    constructors: {
      '': (visitor, positional, named) {
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecMergeRevision',
        );
        final version = D4.getRequiredNamedArg<String>(
          named,
          'version',
          'SpecMergeRevision',
        );
        return $tom_som_dart_runtime_30.SpecMergeRevision(
          path: path,
          version: version,
        );
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeRevision>(
            target,
            'SpecMergeRevision',
          )
          .path,
      'version': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecMergeRevision>(
            target,
            'SpecMergeRevision',
          )
          .version,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_30.SpecMergeRevision>(
          target,
          'SpecMergeRevision',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecMergeRevision({required String path, required String version})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'path': 'String get path',
      'version': 'String get version',
    },
  );
}

// =============================================================================
// SpecReviewMergeReport Bridge
// =============================================================================

BridgedClass _createSpecReviewMergeReportBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_30.SpecReviewMergeReport,
    name: 'SpecReviewMergeReport',
    isAssignable: (v) => v is $tom_som_dart_runtime_30.SpecReviewMergeReport,
    constructors: {
      '': (visitor, positional, named) {
        return $tom_som_dart_runtime_30.SpecReviewMergeReport();
      },
    },
    getters: {
      'reviewers': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeReport>(
            target,
            'SpecReviewMergeReport',
          )
          .reviewers,
      'conflicts': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeReport>(
            target,
            'SpecReviewMergeReport',
          )
          .conflicts,
      'votes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeReport>(
            target,
            'SpecReviewMergeReport',
          )
          .votes,
      'unanimous': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeReport>(
            target,
            'SpecReviewMergeReport',
          )
          .unanimous,
      'answers': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeReport>(
            target,
            'SpecReviewMergeReport',
          )
          .answers,
      'comments': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeReport>(
            target,
            'SpecReviewMergeReport',
          )
          .comments,
      'additions': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeReport>(
            target,
            'SpecReviewMergeReport',
          )
          .additions,
      'guestQuestions': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeReport>(
            target,
            'SpecReviewMergeReport',
          )
          .guestQuestions,
      'revision': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeReport>(
            target,
            'SpecReviewMergeReport',
          )
          .revision,
    },
    setters: {
      'revision': (visitor, target, value) =>
          D4
              .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeReport>(
                target,
                'SpecReviewMergeReport',
              )
              .revision = D4
              .extractBridgedArgOrNull<
                $tom_som_dart_runtime_30.SpecMergeRevision
              >(value, 'revision'),
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeReport>(
              target,
              'SpecReviewMergeReport',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {'': 'SpecReviewMergeReport()'},
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'reviewers': 'List<SpecMergeReviewer> get reviewers',
      'conflicts': 'List<SpecMergeConflict> get conflicts',
      'votes': 'List<SpecMergeVotes> get votes',
      'unanimous': 'List<SpecMergeUnanimous> get unanimous',
      'answers': 'List<SpecMergeAnswers> get answers',
      'comments': 'List<SpecMergeComment> get comments',
      'additions': 'List<SpecMergeAddition> get additions',
      'guestQuestions': 'List<SpecMergeGuestQuestion> get guestQuestions',
      'revision': 'SpecMergeRevision? get revision',
    },
    setterSignatures: {'revision': 'set revision(dynamic value)'},
  );
}

// =============================================================================
// SpecReviewMergeResult Bridge
// =============================================================================

BridgedClass _createSpecReviewMergeResultBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_30.SpecReviewMergeResult,
    name: 'SpecReviewMergeResult',
    isAssignable: (v) => v is $tom_som_dart_runtime_30.SpecReviewMergeResult,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecReviewMergeResult');
        final merged = D4.getRequiredArg<dynamic>(
          positional,
          0,
          'merged',
          'SpecReviewMergeResult',
        );
        final report = D4
            .getRequiredArg<$tom_som_dart_runtime_30.SpecReviewMergeReport>(
              positional,
              1,
              'report',
              'SpecReviewMergeResult',
            );
        // GEN-075: Preserve generic type parameter from runtime value
        switch (merged) {
          case double _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<double>(
              merged,
              report,
            );
          case int _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<int>(
              merged,
              report,
            );
          case String _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<String>(
              merged,
              report,
            );
          case bool _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<bool>(
              merged,
              report,
            );
          case $tom_som_dart_runtime_5.CodeSpecsExtractError _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_5.CodeSpecsExtractError
            >(merged, report);
          case $tom_som_dart_runtime_7.CodeSpecsRecordError _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_7.CodeSpecsRecordError
            >(merged, report);
          case $tom_som_dart_runtime_19.SomListMetaRef _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_19.SomListMetaRef
            >(merged, report);
          case $tom_som_dart_runtime_34.SomPatternError _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_34.SomPatternError
            >(merged, report);
          case $tom_som_dart_runtime_2.SomScalar _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_2.SomScalar
            >(merged, report);
          case $tom_som_dart_runtime_2.SomVersionException _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_2.SomVersionException
            >(merged, report);
          case $tom_som_dart_runtime_11.SpecBackfillError _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_11.SpecBackfillError
            >(merged, report);
          case $tom_som_dart_runtime_22.SpecClass _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.SpecClass
            >(merged, report);
          case $tom_som_dart_runtime_23.SpecCreationError _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_23.SpecCreationError
            >(merged, report);
          case $tom_som_dart_runtime_11.SpecDocumentSetError _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_11.SpecDocumentSetError
            >(merged, report);
          case $tom_som_dart_runtime_22.SpecField _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.SpecField
            >(merged, report);
          case $tom_som_dart_runtime_30.SpecMergeReviewer _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_30.SpecMergeReviewer
            >(merged, report);
          case $tom_som_dart_runtime_26.SpecPlaceException _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_26.SpecPlaceException
            >(merged, report);
          case $tom_som_dart_runtime_11.SpecPrefillError _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_11.SpecPrefillError
            >(merged, report);
          case $tom_som_dart_runtime_11.SpecRenameError _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_11.SpecRenameError
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecReviewAnnotationError _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecReviewAnnotationError
            >(merged, report);
          case $tom_som_dart_runtime_30.SpecReviewMergeError _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_30.SpecReviewMergeError
            >(merged, report);
          case $tom_som_dart_runtime_30.SpecReviewedCopy _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_30.SpecReviewedCopy
            >(merged, report);
          case $tom_som_dart_runtime_32.SpecSectionIdCollision _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_32.SpecSectionIdCollision
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStripUsageError _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStripUsageError
            >(merged, report);
          case $tom_som_dart_runtime_14.SpecYamlFormatException _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_14.SpecYamlFormatException
            >(merged, report);
          case $tom_som_dart_runtime_22.AnnotatedSpecNode _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.AnnotatedSpecNode
            >(merged, report);
          case $tom_som_dart_runtime_5.CodeSpecsArea _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_5.CodeSpecsArea
            >(merged, report);
          case $tom_som_dart_runtime_5.CodeSpecsAreaCatalog _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_5.CodeSpecsAreaCatalog
            >(merged, report);
          case $tom_som_dart_runtime_5.CodeSpecsCarrier _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_5.CodeSpecsCarrier
            >(merged, report);
          case $tom_som_dart_runtime_7.CodeSpecsExcludedArea _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_7.CodeSpecsExcludedArea
            >(merged, report);
          case $tom_som_dart_runtime_5.CodeSpecsExtract _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_5.CodeSpecsExtract
            >(merged, report);
          case $tom_som_dart_runtime_5.CodeSpecsExtractEntry _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_5.CodeSpecsExtractEntry
            >(merged, report);
          case $tom_som_dart_runtime_7.CodeSpecsExtractSet _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_7.CodeSpecsExtractSet
            >(merged, report);
          case $tom_som_dart_runtime_5.CodeSpecsExtractor _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_5.CodeSpecsExtractor
            >(merged, report);
          case $tom_som_dart_runtime_5.CodeSpecsFieldRef _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_5.CodeSpecsFieldRef
            >(merged, report);
          case $tom_som_dart_runtime_6.CodeSpecsGate _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_6.CodeSpecsGate
            >(merged, report);
          case $tom_som_dart_runtime_6.CodeSpecsGateCheckResult _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_6.CodeSpecsGateCheckResult
            >(merged, report);
          case $tom_som_dart_runtime_7.CodeSpecsGateEntry _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_7.CodeSpecsGateEntry
            >(merged, report);
          case $tom_som_dart_runtime_6.CodeSpecsGateFinding _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_6.CodeSpecsGateFinding
            >(merged, report);
          case $tom_som_dart_runtime_7.CodeSpecsGateGap _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_7.CodeSpecsGateGap
            >(merged, report);
          case $tom_som_dart_runtime_7.CodeSpecsGateRecord _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_7.CodeSpecsGateRecord
            >(merged, report);
          case $tom_som_dart_runtime_6.CodeSpecsGateReport _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_6.CodeSpecsGateReport
            >(merged, report);
          case $tom_som_dart_runtime_5.CodeSpecsRequiredArgument _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_5.CodeSpecsRequiredArgument
            >(merged, report);
          case $tom_som_dart_runtime_5.CodeSpecsRouting _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_5.CodeSpecsRouting
            >(merged, report);
          case $tom_som_dart_runtime_5.CodeSpecsSlice _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_5.CodeSpecsSlice
            >(merged, report);
          case $tom_som_dart_runtime_5.CodeSpecsStep _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_5.CodeSpecsStep
            >(merged, report);
          case $tom_som_dart_runtime_1.DocSpecsDocument _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_1.DocSpecsDocument
            >(merged, report);
          case $tom_som_dart_runtime_1.DocSpecsDocumentSection _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_1.DocSpecsDocumentSection
            >(merged, report);
          case $tom_som_dart_runtime_1.DocSpecsFormField _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_1.DocSpecsFormField
            >(merged, report);
          case $tom_som_dart_runtime_1.DocSpecsFormType _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_1.DocSpecsFormType
            >(merged, report);
          case $tom_som_dart_runtime_1.DocSpecsPatternCheck _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_1.DocSpecsPatternCheck
            >(merged, report);
          case $tom_som_dart_runtime_1.DocSpecsSchema _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_1.DocSpecsSchema
            >(merged, report);
          case $tom_som_dart_runtime_1.DocSpecsSection _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_1.DocSpecsSection
            >(merged, report);
          case $tom_som_dart_runtime_1.DocSpecsSectionType _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_1.DocSpecsSectionType
            >(merged, report);
          case $tom_som_dart_runtime_1.DocSpecsSubsectionRule _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_1.DocSpecsSubsectionRule
            >(merged, report);
          case $tom_som_dart_runtime_1.DocSpecsValidator _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_1.DocSpecsValidator
            >(merged, report);
          case $tom_som_dart_runtime_1.DocSpecsViolation _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_1.DocSpecsViolation
            >(merged, report);
          case $tom_som_dart_runtime_22.FormFieldSpec _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.FormFieldSpec
            >(merged, report);
          case $tom_som_dart_runtime_22.KindLink _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.KindLink
            >(merged, report);
          case $tom_som_dart_runtime_10.MarkdownFenceTracker _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_10.MarkdownFenceTracker
            >(merged, report);
          case $tom_som_dart_runtime_22.NoArtifactLink _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.NoArtifactLink
            >(merged, report);
          case $tom_som_dart_runtime_24.NotationElement _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_24.NotationElement
            >(merged, report);
          case $tom_som_dart_runtime_24.NotationFinding _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_24.NotationFinding
            >(merged, report);
          case $tom_som_dart_runtime_24.NotationScan _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_24.NotationScan
            >(merged, report);
          case $tom_som_dart_runtime_22.OneOfGroup _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.OneOfGroup
            >(merged, report);
          case $tom_som_dart_runtime_19.SomContentTypeMeta _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_19.SomContentTypeMeta
            >(merged, report);
          case $tom_som_dart_runtime_19.SomDocMeta _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_19.SomDocMeta
            >(merged, report);
          case $tom_som_dart_runtime_19.SomFormFieldMeta _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_19.SomFormFieldMeta
            >(merged, report);
          case $tom_som_dart_runtime_19.SomFormMeta _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_19.SomFormMeta
            >(merged, report);
          case $tom_som_dart_runtime_2.SomList _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_2.SomList
            >(merged, report);
          case $tom_som_dart_runtime_19.SomMetaExtra _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_19.SomMetaExtra
            >(merged, report);
          case $tom_som_dart_runtime_19.SomMetaNode _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_19.SomMetaNode
            >(merged, report);
          case $tom_som_dart_runtime_19.SomMetaRef _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_19.SomMetaRef
            >(merged, report);
          case $tom_som_dart_runtime_19.SomMetaTree _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_19.SomMetaTree
            >(merged, report);
          case $tom_som_dart_runtime_2.SomNode _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_2.SomNode
            >(merged, report);
          case $tom_som_dart_runtime_34.SomTextPattern _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_34.SomTextPattern
            >(merged, report);
          case $tom_som_dart_runtime_22.SpecAnnotation _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.SpecAnnotation
            >(merged, report);
          case $tom_som_dart_runtime_4.SpecAnswerCounts _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_4.SpecAnswerCounts
            >(merged, report);
          case $tom_som_dart_runtime_4.SpecAnswerEntry _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_4.SpecAnswerEntry
            >(merged, report);
          case $tom_som_dart_runtime_4.SpecAnswerExtract _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_4.SpecAnswerExtract
            >(merged, report);
          case $tom_som_dart_runtime_4.SpecAnswerRenderOptions _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_4.SpecAnswerRenderOptions
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecAppendixEntry _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecAppendixEntry
            >(merged, report);
          case $tom_som_dart_runtime_9.SpecAssemblyOverlap _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_9.SpecAssemblyOverlap
            >(merged, report);
          case $tom_som_dart_runtime_11.SpecBackfillChange _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_11.SpecBackfillChange
            >(merged, report);
          case $tom_som_dart_runtime_11.SpecBackfillLeft _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_11.SpecBackfillLeft
            >(merged, report);
          case $tom_som_dart_runtime_11.SpecBackfillResult _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_11.SpecBackfillResult
            >(merged, report);
          case $tom_som_dart_runtime_3.SpecChip _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_3.SpecChip
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecConflictAlternative _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecConflictAlternative
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecConflictOutcome _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecConflictOutcome
            >(merged, report);
          case $tom_som_dart_runtime_36.SpecDeprecatedField _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_36.SpecDeprecatedField
            >(merged, report);
          case $tom_som_dart_runtime_22.SpecDerivation _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.SpecDerivation
            >(merged, report);
          case $tom_som_dart_runtime_18.SpecDeriveChange _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_18.SpecDeriveChange
            >(merged, report);
          case $tom_som_dart_runtime_18.SpecDeriveResult _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_18.SpecDeriveResult
            >(merged, report);
          case $tom_som_dart_runtime_8.SpecDocument _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_8.SpecDocument
            >(merged, report);
          case $tom_som_dart_runtime_9.SpecDocumentAssembly _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_9.SpecDocumentAssembly
            >(merged, report);
          case $tom_som_dart_runtime_10.SpecDocumentMarkdown _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_10.SpecDocumentMarkdown
            >(merged, report);
          case $tom_som_dart_runtime_11.SpecDocumentSet _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_11.SpecDocumentSet
            >(merged, report);
          case $tom_som_dart_runtime_8.SpecDocumentState _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_8.SpecDocumentState
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecDocumentStrip _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecDocumentStrip
            >(merged, report);
          case $tom_som_dart_runtime_14.SpecDocumentYaml _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_14.SpecDocumentYaml
            >(merged, report);
          case $tom_som_dart_runtime_15.SpecEditor _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_15.SpecEditor
            >(merged, report);
          case $tom_som_dart_runtime_22.SpecExtractsLinks _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.SpecExtractsLinks
            >(merged, report);
          case $tom_som_dart_runtime_16.SpecGenerationUnit _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_16.SpecGenerationUnit
            >(merged, report);
          case $tom_som_dart_runtime_16.SpecGenerationUnitMapping _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_16.SpecGenerationUnitMapping
            >(merged, report);
          case $tom_som_dart_runtime_17.SpecImpactFolder _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_17.SpecImpactFolder
            >(merged, report);
          case $tom_som_dart_runtime_17.SpecImpactLevel _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_17.SpecImpactLevel
            >(merged, report);
          case $tom_som_dart_runtime_17.SpecImpactLevelDocument _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_17.SpecImpactLevelDocument
            >(merged, report);
          case $tom_som_dart_runtime_17.SpecImpactRootWalk _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_17.SpecImpactRootWalk
            >(merged, report);
          case $tom_som_dart_runtime_17.SpecImpactRow _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_17.SpecImpactRow
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecIndividualAnswer _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecIndividualAnswer
            >(merged, report);
          case $tom_som_dart_runtime_22.SpecInverseOf _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.SpecInverseOf
            >(merged, report);
          case $tom_som_dart_runtime_8.SpecListItemMove _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_8.SpecListItemMove
            >(merged, report);
          case $tom_som_dart_runtime_22.SpecListRelation _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.SpecListRelation
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecMarkEntry _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecMarkEntry
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecMarkIssue _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecMarkIssue
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecMarkOutcome _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecMarkOutcome
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecMarkReport _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecMarkReport
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecMarkVote _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecMarkVote
            >(merged, report);
          case $tom_som_dart_runtime_10.SpecMarkdownImport _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_10.SpecMarkdownImport
            >(merged, report);
          case $tom_som_dart_runtime_10.SpecMarkdownRejection _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_10.SpecMarkdownRejection
            >(merged, report);
          case $tom_som_dart_runtime_10.SpecMarkdownRendition _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_10.SpecMarkdownRendition
            >(merged, report);
          case $tom_som_dart_runtime_10.SpecMarkdownResult _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_10.SpecMarkdownResult
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecMarkedChange _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecMarkedChange
            >(merged, report);
          case $tom_som_dart_runtime_34.SpecMatchSpan _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_34.SpecMatchSpan
            >(merged, report);
          case $tom_som_dart_runtime_30.SpecMergeAddition _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_30.SpecMergeAddition
            >(merged, report);
          case $tom_som_dart_runtime_30.SpecMergeAnswers _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_30.SpecMergeAnswers
            >(merged, report);
          case $tom_som_dart_runtime_30.SpecMergeComment _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_30.SpecMergeComment
            >(merged, report);
          case $tom_som_dart_runtime_30.SpecMergeConflict _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_30.SpecMergeConflict
            >(merged, report);
          case $tom_som_dart_runtime_30.SpecMergeGuestQuestion _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_30.SpecMergeGuestQuestion
            >(merged, report);
          case $tom_som_dart_runtime_30.SpecMergeRevision _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_30.SpecMergeRevision
            >(merged, report);
          case $tom_som_dart_runtime_30.SpecMergeUnanimous _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_30.SpecMergeUnanimous
            >(merged, report);
          case $tom_som_dart_runtime_30.SpecMergeVotes _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_30.SpecMergeVotes
            >(merged, report);
          case $tom_som_dart_runtime_22.SpecModel _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.SpecModel
            >(merged, report);
          case $tom_som_dart_runtime_22.SpecModelStampCheck _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.SpecModelStampCheck
            >(merged, report);
          case $tom_som_dart_runtime_23.SpecNodeCreator _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_23.SpecNodeCreator
            >(merged, report);
          case $tom_som_dart_runtime_27.SpecNodeProjection _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_27.SpecNodeProjection
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecParagraph _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecParagraph
            >(merged, report);
          case $tom_som_dart_runtime_26.SpecPlace _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_26.SpecPlace
            >(merged, report);
          case $tom_som_dart_runtime_26.SpecPlaceFilter _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_26.SpecPlaceFilter
            >(merged, report);
          case $tom_som_dart_runtime_26.SpecPlaceResolution _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_26.SpecPlaceResolution
            >(merged, report);
          case $tom_som_dart_runtime_11.SpecPrefillResult _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_11.SpecPrefillResult
            >(merged, report);
          case $tom_som_dart_runtime_27.SpecQuery _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_27.SpecQuery
            >(merged, report);
          case $tom_som_dart_runtime_27.SpecQueryCursor _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_27.SpecQueryCursor
            >(merged, report);
          case $tom_som_dart_runtime_27.SpecQueryEngine _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_27.SpecQueryEngine
            >(merged, report);
          case $tom_som_dart_runtime_27.SpecQueryMatch _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_27.SpecQueryMatch
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecQuestionDraft _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecQuestionDraft
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecQuestionOption _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecQuestionOption
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecReadableHeader _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecReadableHeader
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecReadableSource _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecReadableSource
            >(merged, report);
          case $tom_som_dart_runtime_28.SpecReflection _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_28.SpecReflection
            >(merged, report);
          case $tom_som_dart_runtime_11.SpecRenameChange _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_11.SpecRenameChange
            >(merged, report);
          case $tom_som_dart_runtime_28.SpecResolution _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_28.SpecResolution
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecReviewAnnotation _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecReviewAnnotation
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecReviewAnnotationCounts _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecReviewAnnotationCounts
            >(merged, report);
          case $tom_som_dart_runtime_29.SpecReviewAnnotations _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_29.SpecReviewAnnotations
            >(merged, report);
          case $tom_som_dart_runtime_30.SpecReviewMember _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_30.SpecReviewMember
            >(merged, report);
          case $tom_som_dart_runtime_30.SpecReviewMergeOptions _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_30.SpecReviewMergeOptions
            >(merged, report);
          case $tom_som_dart_runtime_30.SpecReviewMergeReport _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_30.SpecReviewMergeReport
            >(merged, report);
          case $tom_som_dart_runtime_22.SpecRoot _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.SpecRoot
            >(merged, report);
          case $tom_som_dart_runtime_3.SpecRowExtras _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_3.SpecRowExtras
            >(merged, report);
          case $tom_som_dart_runtime_22.SpecSameAs _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.SpecSameAs
            >(merged, report);
          case $tom_som_dart_runtime_26.SpecSameAsBinding _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_26.SpecSameAsBinding
            >(merged, report);
          case $tom_som_dart_runtime_26.SpecSectionPosition _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_26.SpecSectionPosition
            >(merged, report);
          case $tom_som_dart_runtime_33.SpecSerializationOrder _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_33.SpecSerializationOrder
            >(merged, report);
          case $tom_som_dart_runtime_12.SpecSetRenditionMember _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_12.SpecSetRenditionMember
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStripFinding _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStripFinding
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStripKept _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStripKept
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStripMerge _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStripMerge
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStripMergeConflict _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStripMergeConflict
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStripMergePlaced _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStripMergePlaced
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStripMergeRefusal _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStripMergeRefusal
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStripMergeResult _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStripMergeResult
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStripMergedValue _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStripMergedValue
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStripOptions _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStripOptions
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStripPiece _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStripPiece
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStripResult _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStripResult
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStripTextResult _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStripTextResult
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStripValueMerge _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStripValueMerge
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStripValueRef _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStripValueRef
            >(merged, report);
          case $tom_som_dart_runtime_13.SpecStrippedValue _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_13.SpecStrippedValue
            >(merged, report);
          case $tom_som_dart_runtime_22.SpecSummaryOf _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.SpecSummaryOf
            >(merged, report);
          case $tom_som_dart_runtime_22.SpecSync _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.SpecSync
            >(merged, report);
          case $tom_som_dart_runtime_11.SpecSyncFinding _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_11.SpecSyncFinding
            >(merged, report);
          case $tom_som_dart_runtime_11.SpecSyncPair _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_11.SpecSyncPair
            >(merged, report);
          case $tom_som_dart_runtime_11.SpecSyncPlace _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_11.SpecSyncPlace
            >(merged, report);
          case $tom_som_dart_runtime_11.SpecSyncReport _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_11.SpecSyncReport
            >(merged, report);
          case $tom_som_dart_runtime_36.SpecValidationError _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_36.SpecValidationError
            >(merged, report);
          case $tom_som_dart_runtime_14.SpecYamlContents _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_14.SpecYamlContents
            >(merged, report);
          case $tom_som_dart_runtime_22.StandardReferences _:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult<
              $tom_som_dart_runtime_22.StandardReferences
            >(merged, report);
          default:
            return $tom_som_dart_runtime_30.SpecReviewMergeResult(
              merged,
              report,
            );
        }
      },
    },
    getters: {
      'merged': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeResult>(
            target,
            'SpecReviewMergeResult',
          )
          .merged,
      'report': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_30.SpecReviewMergeResult>(
            target,
            'SpecReviewMergeResult',
          )
          .report,
    },
    constructorSignatures: {
      '': 'const SpecReviewMergeResult(D merged, SpecReviewMergeReport report)',
    },
    getterSignatures: {
      'merged': 'D get merged',
      'report': 'SpecReviewMergeReport get report',
    },
  );
}

// =============================================================================
// SpecChip Bridge
// =============================================================================

BridgedClass _createSpecChipBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_3.SpecChip,
    name: 'SpecChip',
    isAssignable: (v) => v is $tom_som_dart_runtime_3.SpecChip,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecChip');
        final label = D4.getRequiredArg<String>(
          positional,
          0,
          'label',
          'SpecChip',
        );
        final role = D4.getRequiredArg<$tom_som_dart_runtime_3.SpecChipRole>(
          positional,
          1,
          'role',
          'SpecChip',
        );
        final tooltip = D4.getOptionalNamedArg<String?>(named, 'tooltip');
        return $tom_som_dart_runtime_3.SpecChip(label, role, tooltip: tooltip);
      },
    },
    getters: {
      'label': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_3.SpecChip>(target, 'SpecChip')
          .label,
      'role': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_3.SpecChip>(target, 'SpecChip')
          .role,
      'tooltip': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_3.SpecChip>(target, 'SpecChip')
          .tooltip,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_3.SpecChip>(
          target,
          'SpecChip',
        );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SpecChip(String label, SpecChipRole role, {String? tooltip})',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'label': 'String get label',
      'role': 'SpecChipRole get role',
      'tooltip': 'String? get tooltip',
    },
  );
}

// =============================================================================
// SpecRowExtras Bridge
// =============================================================================

BridgedClass _createSpecRowExtrasBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_3.SpecRowExtras,
    name: 'SpecRowExtras',
    isAssignable: (v) => v is $tom_som_dart_runtime_3.SpecRowExtras,
    constructors: {
      '': (visitor, positional, named) {
        final unused = D4.getNamedArgWithDefault<bool>(named, 'unused', false);
        final comment = D4.getOptionalNamedArg<String?>(named, 'comment');
        final headline = D4.getOptionalNamedArg<String?>(named, 'headline');
        final sectionIdPattern = D4.getOptionalNamedArg<String?>(
          named,
          'sectionIdPattern',
        );
        final reference = D4.getOptionalNamedArg<String?>(named, 'reference');
        final standardReferences = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_22.StandardReferences?>(
              named,
              'standardReferences',
            );
        final serializationOrder = D4.getOptionalNamedArg<int?>(
          named,
          'serializationOrder',
        );
        return $tom_som_dart_runtime_3.SpecRowExtras(
          unused: unused,
          comment: comment,
          headline: headline,
          sectionIdPattern: sectionIdPattern,
          reference: reference,
          standardReferences: standardReferences,
          serializationOrder: serializationOrder,
        );
      },
      'of': (visitor, positional, named) {
        final field = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_22.SpecField?>(
              named,
              'field',
            );
        final cls = D4.getOptionalNamedArg<$tom_som_dart_runtime_22.SpecClass?>(
          named,
          'cls',
        );
        return $tom_som_dart_runtime_3.SpecRowExtras.of(field: field, cls: cls);
      },
    },
    getters: {
      'unused': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_3.SpecRowExtras>(
            target,
            'SpecRowExtras',
          )
          .unused,
      'comment': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_3.SpecRowExtras>(
            target,
            'SpecRowExtras',
          )
          .comment,
      'headline': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_3.SpecRowExtras>(
            target,
            'SpecRowExtras',
          )
          .headline,
      'sectionIdPattern': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_3.SpecRowExtras>(
            target,
            'SpecRowExtras',
          )
          .sectionIdPattern,
      'reference': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_3.SpecRowExtras>(
            target,
            'SpecRowExtras',
          )
          .reference,
      'standardReferences': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_3.SpecRowExtras>(
            target,
            'SpecRowExtras',
          )
          .standardReferences,
      'serializationOrder': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_3.SpecRowExtras>(
            target,
            'SpecRowExtras',
          )
          .serializationOrder,
      'hasReferences': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_3.SpecRowExtras>(
            target,
            'SpecRowExtras',
          )
          .hasReferences,
    },
    staticGetters: {
      'none': (visitor) => $tom_som_dart_runtime_3.SpecRowExtras.none,
    },
    constructorSignatures: {
      '': 'const SpecRowExtras({bool unused = false, String? comment, String? headline, String? sectionIdPattern, String? reference, StandardReferences? standardReferences, int? serializationOrder})',
      'of': 'factory SpecRowExtras.of({SpecField? field, SpecClass? cls})',
    },
    getterSignatures: {
      'unused': 'bool get unused',
      'comment': 'String? get comment',
      'headline': 'String? get headline',
      'sectionIdPattern': 'String? get sectionIdPattern',
      'reference': 'String? get reference',
      'standardReferences': 'StandardReferences? get standardReferences',
      'serializationOrder': 'int? get serializationOrder',
      'hasReferences': 'bool get hasReferences',
    },
    staticGetterSignatures: {'none': 'SpecRowExtras get none'},
  );
}

// =============================================================================
// CodeSpecsRouting Bridge
// =============================================================================

BridgedClass _createCodeSpecsRoutingBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_5.CodeSpecsRouting,
    name: 'CodeSpecsRouting',
    isAssignable: (v) => v is $tom_som_dart_runtime_5.CodeSpecsRouting,
    constructors: {
      '': (visitor, positional, named) {
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'CodeSpecsRouting',
        );
        final className = D4.getRequiredNamedArg<String>(
          named,
          'className',
          'CodeSpecsRouting',
        );
        final verdict = D4
            .getRequiredNamedArg<
              $tom_som_dart_runtime_5.CodeSpecsRoutingVerdict
            >(named, 'verdict', 'CodeSpecsRouting');
        final values = named.containsKey('values') && named['values'] != null
            ? D4.coerceList<String>(named['values'], 'values')
            : const <String>[];
        final note = D4.getOptionalNamedArg<String?>(named, 'note');
        final declaredAt = D4.getNamedArgWithDefault<String>(
          named,
          'declaredAt',
          '',
        );
        return $tom_som_dart_runtime_5.CodeSpecsRouting(
          path: path,
          className: className,
          verdict: verdict,
          values: values,
          note: note,
          declaredAt: declaredAt,
        );
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRouting>(
            target,
            'CodeSpecsRouting',
          )
          .path,
      'className': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRouting>(
            target,
            'CodeSpecsRouting',
          )
          .className,
      'verdict': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRouting>(
            target,
            'CodeSpecsRouting',
          )
          .verdict,
      'values': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRouting>(
            target,
            'CodeSpecsRouting',
          )
          .values,
      'note': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRouting>(
            target,
            'CodeSpecsRouting',
          )
          .note,
      'declaredAt': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRouting>(
            target,
            'CodeSpecsRouting',
          )
          .declaredAt,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_5.CodeSpecsRouting>(
          target,
          'CodeSpecsRouting',
        );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const CodeSpecsRouting({required String path, required String className, required CodeSpecsRoutingVerdict verdict, List<String> values = const [], String? note, String declaredAt = \'\'})',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'path': 'String get path',
      'className': 'String get className',
      'verdict': 'CodeSpecsRoutingVerdict get verdict',
      'values': 'List<String> get values',
      'note': 'String? get note',
      'declaredAt': 'String get declaredAt',
    },
  );
}

// =============================================================================
// CodeSpecsExtractEntry Bridge
// =============================================================================

BridgedClass _createCodeSpecsExtractEntryBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_5.CodeSpecsExtractEntry,
    name: 'CodeSpecsExtractEntry',
    isAssignable: (v) => v is $tom_som_dart_runtime_5.CodeSpecsExtractEntry,
    constructors: {
      '': (visitor, positional, named) {
        final areaCode = D4.getRequiredNamedArg<String>(
          named,
          'areaCode',
          'CodeSpecsExtractEntry',
        );
        final sectionId = D4.getRequiredNamedArg<String>(
          named,
          'sectionId',
          'CodeSpecsExtractEntry',
        );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'CodeSpecsExtractEntry',
        );
        final className = D4.getRequiredNamedArg<String>(
          named,
          'className',
          'CodeSpecsExtractEntry',
        );
        final fieldName = D4.getRequiredNamedArg<String>(
          named,
          'fieldName',
          'CodeSpecsExtractEntry',
        );
        final routedBy = D4.getRequiredNamedArg<String>(
          named,
          'routedBy',
          'CodeSpecsExtractEntry',
        );
        final routedAt = D4.getRequiredNamedArg<String>(
          named,
          'routedAt',
          'CodeSpecsExtractEntry',
        );
        final value = D4.getRequiredNamedArg<String>(
          named,
          'value',
          'CodeSpecsExtractEntry',
        );
        final headline = D4.getOptionalNamedArg<String?>(named, 'headline');
        final instanceId = D4.getOptionalNamedArg<String?>(named, 'instanceId');
        final formField = D4.getOptionalNamedArg<String?>(named, 'formField');
        final routingNote = D4.getOptionalNamedArg<String?>(
          named,
          'routingNote',
        );
        final units = named.containsKey('units') && named['units'] != null
            ? D4.coerceList<String>(named['units'], 'units')
            : const <String>[];
        return $tom_som_dart_runtime_5.CodeSpecsExtractEntry(
          areaCode: areaCode,
          sectionId: sectionId,
          path: path,
          className: className,
          fieldName: fieldName,
          routedBy: routedBy,
          routedAt: routedAt,
          value: value,
          headline: headline,
          instanceId: instanceId,
          formField: formField,
          routingNote: routingNote,
          units: units,
        );
      },
    },
    getters: {
      'areaCode': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractEntry>(
            target,
            'CodeSpecsExtractEntry',
          )
          .areaCode,
      'sectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractEntry>(
            target,
            'CodeSpecsExtractEntry',
          )
          .sectionId,
      'headline': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractEntry>(
            target,
            'CodeSpecsExtractEntry',
          )
          .headline,
      'instanceId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractEntry>(
            target,
            'CodeSpecsExtractEntry',
          )
          .instanceId,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractEntry>(
            target,
            'CodeSpecsExtractEntry',
          )
          .path,
      'className': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractEntry>(
            target,
            'CodeSpecsExtractEntry',
          )
          .className,
      'fieldName': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractEntry>(
            target,
            'CodeSpecsExtractEntry',
          )
          .fieldName,
      'formField': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractEntry>(
            target,
            'CodeSpecsExtractEntry',
          )
          .formField,
      'routedBy': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractEntry>(
            target,
            'CodeSpecsExtractEntry',
          )
          .routedBy,
      'routedAt': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractEntry>(
            target,
            'CodeSpecsExtractEntry',
          )
          .routedAt,
      'routingNote': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractEntry>(
            target,
            'CodeSpecsExtractEntry',
          )
          .routingNote,
      'units': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractEntry>(
            target,
            'CodeSpecsExtractEntry',
          )
          .units,
      'value': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractEntry>(
            target,
            'CodeSpecsExtractEntry',
          )
          .value,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractEntry>(
              target,
              'CodeSpecsExtractEntry',
            );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const CodeSpecsExtractEntry({required String areaCode, required String sectionId, required String path, required String className, required String fieldName, required String routedBy, required String routedAt, required String value, String? headline, String? instanceId, String? formField, String? routingNote, List<String> units = const []})',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'areaCode': 'String get areaCode',
      'sectionId': 'String get sectionId',
      'headline': 'String? get headline',
      'instanceId': 'String? get instanceId',
      'path': 'String get path',
      'className': 'String get className',
      'fieldName': 'String get fieldName',
      'formField': 'String? get formField',
      'routedBy': 'String get routedBy',
      'routedAt': 'String get routedAt',
      'routingNote': 'String? get routingNote',
      'units': 'List<String> get units',
      'value': 'String get value',
    },
  );
}

// =============================================================================
// CodeSpecsSlice Bridge
// =============================================================================

BridgedClass _createCodeSpecsSliceBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_5.CodeSpecsSlice,
    name: 'CodeSpecsSlice',
    isAssignable: (v) => v is $tom_som_dart_runtime_5.CodeSpecsSlice,
    constructors: {
      '': (visitor, positional, named) {
        final number = D4.getRequiredNamedArg<int>(
          named,
          'number',
          'CodeSpecsSlice',
        );
        final title = D4.getRequiredNamedArg<String>(
          named,
          'title',
          'CodeSpecsSlice',
        );
        final project = D4.getRequiredNamedArg<String>(
          named,
          'project',
          'CodeSpecsSlice',
        );
        final cites = named.containsKey('cites') && named['cites'] != null
            ? D4.coerceList<int>(named['cites'], 'cites')
            : const <int>[];
        return $tom_som_dart_runtime_5.CodeSpecsSlice(
          number: number,
          title: title,
          project: project,
          cites: cites,
        );
      },
      'fromJson': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'CodeSpecsSlice');
        if (positional.isEmpty) {
          throw ArgumentError(
            'CodeSpecsSlice: Missing required argument "j" at position 0',
          );
        }
        final j = D4.coerceMap<String, dynamic>(positional[0], 'j');
        return $tom_som_dart_runtime_5.CodeSpecsSlice.fromJson(j);
      },
    },
    getters: {
      'number': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsSlice>(
            target,
            'CodeSpecsSlice',
          )
          .number,
      'title': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsSlice>(
            target,
            'CodeSpecsSlice',
          )
          .title,
      'project': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsSlice>(
            target,
            'CodeSpecsSlice',
          )
          .project,
      'cites': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsSlice>(
            target,
            'CodeSpecsSlice',
          )
          .cites,
    },
    constructorSignatures: {
      '': 'const CodeSpecsSlice({required int number, required String title, required String project, List<int> cites = const []})',
      'fromJson': 'factory CodeSpecsSlice.fromJson(Map<String, dynamic> j)',
    },
    getterSignatures: {
      'number': 'int get number',
      'title': 'String get title',
      'project': 'String get project',
      'cites': 'List<int> get cites',
    },
  );
}

// =============================================================================
// CodeSpecsStep Bridge
// =============================================================================

BridgedClass _createCodeSpecsStepBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_5.CodeSpecsStep,
    name: 'CodeSpecsStep',
    isAssignable: (v) => v is $tom_som_dart_runtime_5.CodeSpecsStep,
    constructors: {
      '': (visitor, positional, named) {
        final number = D4.getRequiredNamedArg<int>(
          named,
          'number',
          'CodeSpecsStep',
        );
        final slice = D4.getRequiredNamedArg<int>(
          named,
          'slice',
          'CodeSpecsStep',
        );
        final title = D4.getNamedArgWithDefault<String>(named, 'title', '');
        final placedBy = D4.getNamedArgWithDefault<String>(
          named,
          'placedBy',
          '',
        );
        final areaCodes =
            named.containsKey('areaCodes') && named['areaCodes'] != null
            ? D4.coerceList<String>(named['areaCodes'], 'areaCodes')
            : const <String>[];
        return $tom_som_dart_runtime_5.CodeSpecsStep(
          number: number,
          slice: slice,
          title: title,
          placedBy: placedBy,
          areaCodes: areaCodes,
        );
      },
      'fromJson': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'CodeSpecsStep');
        if (positional.isEmpty) {
          throw ArgumentError(
            'CodeSpecsStep: Missing required argument "j" at position 0',
          );
        }
        final j = D4.coerceMap<String, dynamic>(positional[0], 'j');
        return $tom_som_dart_runtime_5.CodeSpecsStep.fromJson(j);
      },
    },
    getters: {
      'number': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsStep>(
            target,
            'CodeSpecsStep',
          )
          .number,
      'title': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsStep>(
            target,
            'CodeSpecsStep',
          )
          .title,
      'slice': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsStep>(
            target,
            'CodeSpecsStep',
          )
          .slice,
      'placedBy': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsStep>(
            target,
            'CodeSpecsStep',
          )
          .placedBy,
      'areaCodes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsStep>(
            target,
            'CodeSpecsStep',
          )
          .areaCodes,
    },
    constructorSignatures: {
      '': 'const CodeSpecsStep({required int number, required int slice, String title = \'\', String placedBy = \'\', List<String> areaCodes = const []})',
      'fromJson': 'factory CodeSpecsStep.fromJson(Map<String, dynamic> j)',
    },
    getterSignatures: {
      'number': 'int get number',
      'title': 'String get title',
      'slice': 'int get slice',
      'placedBy': 'String get placedBy',
      'areaCodes': 'List<String> get areaCodes',
    },
  );
}

// =============================================================================
// CodeSpecsFieldRef Bridge
// =============================================================================

BridgedClass _createCodeSpecsFieldRefBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_5.CodeSpecsFieldRef,
    name: 'CodeSpecsFieldRef',
    isAssignable: (v) => v is $tom_som_dart_runtime_5.CodeSpecsFieldRef,
    constructors: {
      '': (visitor, positional, named) {
        final className = D4.getRequiredNamedArg<String>(
          named,
          'className',
          'CodeSpecsFieldRef',
        );
        final member = D4.getRequiredNamedArg<String>(
          named,
          'member',
          'CodeSpecsFieldRef',
        );
        final formField = D4.getOptionalNamedArg<String?>(named, 'formField');
        return $tom_som_dart_runtime_5.CodeSpecsFieldRef(
          className: className,
          member: member,
          formField: formField,
        );
      },
      'fromJson': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'CodeSpecsFieldRef');
        if (positional.isEmpty) {
          throw ArgumentError(
            'CodeSpecsFieldRef: Missing required argument "j" at position 0',
          );
        }
        final j = D4.coerceMap<String, dynamic>(positional[0], 'j');
        return $tom_som_dart_runtime_5.CodeSpecsFieldRef.fromJson(j);
      },
    },
    getters: {
      'className': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsFieldRef>(
            target,
            'CodeSpecsFieldRef',
          )
          .className,
      'member': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsFieldRef>(
            target,
            'CodeSpecsFieldRef',
          )
          .member,
      'formField': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsFieldRef>(
            target,
            'CodeSpecsFieldRef',
          )
          .formField,
      'source': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsFieldRef>(
            target,
            'CodeSpecsFieldRef',
          )
          .source,
    },
    constructorSignatures: {
      '': 'const CodeSpecsFieldRef({required String className, required String member, String? formField})',
      'fromJson': 'factory CodeSpecsFieldRef.fromJson(Map<String, dynamic> j)',
    },
    getterSignatures: {
      'className': 'String get className',
      'member': 'String get member',
      'formField': 'String? get formField',
      'source': 'String get source',
    },
  );
}

// =============================================================================
// CodeSpecsRequiredArgument Bridge
// =============================================================================

BridgedClass _createCodeSpecsRequiredArgumentBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_5.CodeSpecsRequiredArgument,
    name: 'CodeSpecsRequiredArgument',
    isAssignable: (v) => v is $tom_som_dart_runtime_5.CodeSpecsRequiredArgument,
    constructors: {
      '': (visitor, positional, named) {
        final area = D4.getRequiredNamedArg<String>(
          named,
          'area',
          'CodeSpecsRequiredArgument',
        );
        final marker = D4.getRequiredNamedArg<String>(
          named,
          'marker',
          'CodeSpecsRequiredArgument',
        );
        final argument = D4.getRequiredNamedArg<String>(
          named,
          'argument',
          'CodeSpecsRequiredArgument',
        );
        final field = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_5.CodeSpecsFieldRef>(
              named,
              'field',
              'CodeSpecsRequiredArgument',
            );
        final resolvesTo = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_5.CodeSpecsFieldRef?>(
              named,
              'resolvesTo',
            );
        final when = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_5.CodeSpecsFieldRef?>(
              named,
              'when',
            );
        final whenEquals = D4.getOptionalNamedArg<String?>(named, 'whenEquals');
        return $tom_som_dart_runtime_5.CodeSpecsRequiredArgument(
          area: area,
          marker: marker,
          argument: argument,
          field: field,
          resolvesTo: resolvesTo,
          when: when,
          whenEquals: whenEquals,
        );
      },
      'fromJson': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'CodeSpecsRequiredArgument');
        if (positional.isEmpty) {
          throw ArgumentError(
            'CodeSpecsRequiredArgument: Missing required argument "j" at position 0',
          );
        }
        final j = D4.coerceMap<String, dynamic>(positional[0], 'j');
        return $tom_som_dart_runtime_5.CodeSpecsRequiredArgument.fromJson(j);
      },
    },
    getters: {
      'area': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRequiredArgument>(
            target,
            'CodeSpecsRequiredArgument',
          )
          .area,
      'marker': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRequiredArgument>(
            target,
            'CodeSpecsRequiredArgument',
          )
          .marker,
      'argument': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRequiredArgument>(
            target,
            'CodeSpecsRequiredArgument',
          )
          .argument,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRequiredArgument>(
            target,
            'CodeSpecsRequiredArgument',
          )
          .field,
      'resolvesTo': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRequiredArgument>(
            target,
            'CodeSpecsRequiredArgument',
          )
          .resolvesTo,
      'when': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRequiredArgument>(
            target,
            'CodeSpecsRequiredArgument',
          )
          .when,
      'whenEquals': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRequiredArgument>(
            target,
            'CodeSpecsRequiredArgument',
          )
          .whenEquals,
      'className': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRequiredArgument>(
            target,
            'CodeSpecsRequiredArgument',
          )
          .className,
      'member': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRequiredArgument>(
            target,
            'CodeSpecsRequiredArgument',
          )
          .member,
      'formField': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRequiredArgument>(
            target,
            'CodeSpecsRequiredArgument',
          )
          .formField,
      'source': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsRequiredArgument>(
            target,
            'CodeSpecsRequiredArgument',
          )
          .source,
    },
    constructorSignatures: {
      '': 'const CodeSpecsRequiredArgument({required String area, required String marker, required String argument, required CodeSpecsFieldRef field, CodeSpecsFieldRef? resolvesTo, CodeSpecsFieldRef? when, String? whenEquals})',
      'fromJson':
          'factory CodeSpecsRequiredArgument.fromJson(Map<String, dynamic> j)',
    },
    getterSignatures: {
      'area': 'String get area',
      'marker': 'String get marker',
      'argument': 'String get argument',
      'field': 'CodeSpecsFieldRef get field',
      'resolvesTo': 'CodeSpecsFieldRef? get resolvesTo',
      'when': 'CodeSpecsFieldRef? get when',
      'whenEquals': 'String? get whenEquals',
      'className': 'String get className',
      'member': 'String get member',
      'formField': 'String? get formField',
      'source': 'String get source',
    },
  );
}

// =============================================================================
// CodeSpecsCarrier Bridge
// =============================================================================

BridgedClass _createCodeSpecsCarrierBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_5.CodeSpecsCarrier,
    name: 'CodeSpecsCarrier',
    isAssignable: (v) => v is $tom_som_dart_runtime_5.CodeSpecsCarrier,
    constructors: {
      '': (visitor, positional, named) {
        final field = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_5.CodeSpecsFieldRef>(
              named,
              'field',
              'CodeSpecsCarrier',
            );
        final introducedBy = D4.getNamedArgWithDefault<String>(
          named,
          'introducedBy',
          '',
        );
        return $tom_som_dart_runtime_5.CodeSpecsCarrier(
          field: field,
          introducedBy: introducedBy,
        );
      },
      'fromJson': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'CodeSpecsCarrier');
        if (positional.isEmpty) {
          throw ArgumentError(
            'CodeSpecsCarrier: Missing required argument "j" at position 0',
          );
        }
        final j = D4.coerceMap<String, dynamic>(positional[0], 'j');
        return $tom_som_dart_runtime_5.CodeSpecsCarrier.fromJson(j);
      },
    },
    getters: {
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsCarrier>(
            target,
            'CodeSpecsCarrier',
          )
          .field,
      'introducedBy': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsCarrier>(
            target,
            'CodeSpecsCarrier',
          )
          .introducedBy,
      'className': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsCarrier>(
            target,
            'CodeSpecsCarrier',
          )
          .className,
      'member': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsCarrier>(
            target,
            'CodeSpecsCarrier',
          )
          .member,
      'formField': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsCarrier>(
            target,
            'CodeSpecsCarrier',
          )
          .formField,
      'source': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsCarrier>(
            target,
            'CodeSpecsCarrier',
          )
          .source,
    },
    constructorSignatures: {
      '': 'const CodeSpecsCarrier({required CodeSpecsFieldRef field, String introducedBy = \'\'})',
      'fromJson': 'factory CodeSpecsCarrier.fromJson(Map<String, dynamic> j)',
    },
    getterSignatures: {
      'field': 'CodeSpecsFieldRef get field',
      'introducedBy': 'String get introducedBy',
      'className': 'String get className',
      'member': 'String get member',
      'formField': 'String? get formField',
      'source': 'String get source',
    },
  );
}

// =============================================================================
// CodeSpecsArea Bridge
// =============================================================================

BridgedClass _createCodeSpecsAreaBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_5.CodeSpecsArea,
    name: 'CodeSpecsArea',
    isAssignable: (v) => v is $tom_som_dart_runtime_5.CodeSpecsArea,
    constructors: {
      '': (visitor, positional, named) {
        final code = D4.getRequiredNamedArg<String>(
          named,
          'code',
          'CodeSpecsArea',
        );
        final canonicalId = D4.getRequiredNamedArg<String>(
          named,
          'canonicalId',
          'CodeSpecsArea',
        );
        final part = D4.getRequiredNamedArg<String>(
          named,
          'part',
          'CodeSpecsArea',
        );
        final annotations =
            named.containsKey('annotations') && named['annotations'] != null
            ? D4.coerceList<String>(named['annotations'], 'annotations')
            : const <String>[];
        final builtOn = D4.getNamedArgWithDefault<String>(named, 'builtOn', '');
        final attributeSurface = D4.getNamedArgWithDefault<String>(
          named,
          'attributeSurface',
          '',
        );
        final slices = named.containsKey('slices') && named['slices'] != null
            ? D4.coerceList<int>(named['slices'], 'slices')
            : const <int>[];
        final authoringSteps =
            named.containsKey('authoringSteps') &&
                named['authoringSteps'] != null
            ? D4.coerceList<int>(named['authoringSteps'], 'authoringSteps')
            : const <int>[];
        final active = D4.getNamedArgWithDefault<bool>(named, 'active', true);
        return $tom_som_dart_runtime_5.CodeSpecsArea(
          code: code,
          canonicalId: canonicalId,
          part: part,
          annotations: annotations,
          builtOn: builtOn,
          attributeSurface: attributeSurface,
          slices: slices,
          authoringSteps: authoringSteps,
          active: active,
        );
      },
      'fromJson': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'CodeSpecsArea');
        if (positional.isEmpty) {
          throw ArgumentError(
            'CodeSpecsArea: Missing required argument "j" at position 0',
          );
        }
        final j = D4.coerceMap<String, dynamic>(positional[0], 'j');
        return $tom_som_dart_runtime_5.CodeSpecsArea.fromJson(j);
      },
    },
    getters: {
      'code': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsArea>(
            target,
            'CodeSpecsArea',
          )
          .code,
      'canonicalId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsArea>(
            target,
            'CodeSpecsArea',
          )
          .canonicalId,
      'part': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsArea>(
            target,
            'CodeSpecsArea',
          )
          .part,
      'annotations': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsArea>(
            target,
            'CodeSpecsArea',
          )
          .annotations,
      'builtOn': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsArea>(
            target,
            'CodeSpecsArea',
          )
          .builtOn,
      'attributeSurface': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsArea>(
            target,
            'CodeSpecsArea',
          )
          .attributeSurface,
      'slices': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsArea>(
            target,
            'CodeSpecsArea',
          )
          .slices,
      'authoringSteps': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsArea>(
            target,
            'CodeSpecsArea',
          )
          .authoringSteps,
      'active': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsArea>(
            target,
            'CodeSpecsArea',
          )
          .active,
      'kindValue': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsArea>(
            target,
            'CodeSpecsArea',
          )
          .kindValue,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_5.CodeSpecsArea>(
          target,
          'CodeSpecsArea',
        );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const CodeSpecsArea({required String code, required String canonicalId, required String part, List<String> annotations = const [], String builtOn = \'\', String attributeSurface = \'\', List<int> slices = const [], List<int> authoringSteps = const [], bool active = true})',
      'fromJson': 'factory CodeSpecsArea.fromJson(Map<String, dynamic> j)',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'code': 'String get code',
      'canonicalId': 'String get canonicalId',
      'part': 'String get part',
      'annotations': 'List<String> get annotations',
      'builtOn': 'String get builtOn',
      'attributeSurface': 'String get attributeSurface',
      'slices': 'List<int> get slices',
      'authoringSteps': 'List<int> get authoringSteps',
      'active': 'bool get active',
      'kindValue': 'String get kindValue',
    },
  );
}

// =============================================================================
// CodeSpecsAreaCatalog Bridge
// =============================================================================

BridgedClass _createCodeSpecsAreaCatalogBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_5.CodeSpecsAreaCatalog,
    name: 'CodeSpecsAreaCatalog',
    isAssignable: (v) => v is $tom_som_dart_runtime_5.CodeSpecsAreaCatalog,
    constructors: {
      '': (visitor, positional, named) {
        final source = D4.getNamedArgWithDefault<String>(named, 'source', '');
        final slices = named.containsKey('slices') && named['slices'] != null
            ? D4.coerceList<$tom_som_dart_runtime_5.CodeSpecsSlice>(
                named['slices'],
                'slices',
              )
            : const <$tom_som_dart_runtime_5.CodeSpecsSlice>[];
        final areas = named.containsKey('areas') && named['areas'] != null
            ? D4.coerceList<$tom_som_dart_runtime_5.CodeSpecsArea>(
                named['areas'],
                'areas',
              )
            : const <$tom_som_dart_runtime_5.CodeSpecsArea>[];
        final steps = named.containsKey('steps') && named['steps'] != null
            ? D4.coerceList<$tom_som_dart_runtime_5.CodeSpecsStep>(
                named['steps'],
                'steps',
              )
            : const <$tom_som_dart_runtime_5.CodeSpecsStep>[];
        final requiredArguments =
            named.containsKey('requiredArguments') &&
                named['requiredArguments'] != null
            ? D4.coerceList<$tom_som_dart_runtime_5.CodeSpecsRequiredArgument>(
                named['requiredArguments'],
                'requiredArguments',
              )
            : const <$tom_som_dart_runtime_5.CodeSpecsRequiredArgument>[];
        final carriers =
            named.containsKey('carriers') && named['carriers'] != null
            ? D4.coerceList<$tom_som_dart_runtime_5.CodeSpecsCarrier>(
                named['carriers'],
                'carriers',
              )
            : const <$tom_som_dart_runtime_5.CodeSpecsCarrier>[];
        final hasGateTables = D4.getNamedArgWithDefault<bool>(
          named,
          'hasGateTables',
          false,
        );
        return $tom_som_dart_runtime_5.CodeSpecsAreaCatalog(
          source: source,
          slices: slices,
          areas: areas,
          steps: steps,
          requiredArguments: requiredArguments,
          carriers: carriers,
          hasGateTables: hasGateTables,
        );
      },
      'fromJson': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'CodeSpecsAreaCatalog');
        if (positional.isEmpty) {
          throw ArgumentError(
            'CodeSpecsAreaCatalog: Missing required argument "j" at position 0',
          );
        }
        final j = D4.coerceMap<String, dynamic>(positional[0], 'j');
        return $tom_som_dart_runtime_5.CodeSpecsAreaCatalog.fromJson(j);
      },
    },
    getters: {
      'source': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
            target,
            'CodeSpecsAreaCatalog',
          )
          .source,
      'slices': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
            target,
            'CodeSpecsAreaCatalog',
          )
          .slices,
      'areas': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
            target,
            'CodeSpecsAreaCatalog',
          )
          .areas,
      'steps': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
            target,
            'CodeSpecsAreaCatalog',
          )
          .steps,
      'requiredArguments': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
            target,
            'CodeSpecsAreaCatalog',
          )
          .requiredArguments,
      'carriers': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
            target,
            'CodeSpecsAreaCatalog',
          )
          .carriers,
      'hasGateTables': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
            target,
            'CodeSpecsAreaCatalog',
          )
          .hasGateTables,
      'activeAreas': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
            target,
            'CodeSpecsAreaCatalog',
          )
          .activeAreas,
    },
    methods: {
      'stepNumbered': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
              target,
              'CodeSpecsAreaCatalog',
            );
        D4.requireMinArgs(positional, 1, 'stepNumbered');
        final number = D4.getRequiredArg<int>(
          positional,
          0,
          'number',
          'stepNumbered',
        );
        return t.stepNumbered(number);
      },
      'stepsFor': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
              target,
              'CodeSpecsAreaCatalog',
            );
        D4.requireMinArgs(positional, 1, 'stepsFor');
        final area = D4.getRequiredArg<$tom_som_dart_runtime_5.CodeSpecsArea>(
          positional,
          0,
          'area',
          'stepsFor',
        );
        return t.stepsFor(area);
      },
      'byCode': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
              target,
              'CodeSpecsAreaCatalog',
            );
        D4.requireMinArgs(positional, 1, 'byCode');
        final code = D4.getRequiredArg<String>(positional, 0, 'code', 'byCode');
        return t.byCode(code);
      },
      'byPart': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
              target,
              'CodeSpecsAreaCatalog',
            );
        D4.requireMinArgs(positional, 1, 'byPart');
        final value = D4.getRequiredArg<String>(
          positional,
          0,
          'value',
          'byPart',
        );
        return t.byPart(value);
      },
      'sliceNumbered': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
              target,
              'CodeSpecsAreaCatalog',
            );
        D4.requireMinArgs(positional, 1, 'sliceNumbered');
        final number = D4.getRequiredArg<int>(
          positional,
          0,
          'number',
          'sliceNumbered',
        );
        return t.sliceNumbered(number);
      },
      'projectsFor': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
              target,
              'CodeSpecsAreaCatalog',
            );
        D4.requireMinArgs(positional, 1, 'projectsFor');
        final area = D4.getRequiredArg<$tom_som_dart_runtime_5.CodeSpecsArea>(
          positional,
          0,
          'area',
          'projectsFor',
        );
        return t.projectsFor(area);
      },
      'citableAreaCodes': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
              target,
              'CodeSpecsAreaCatalog',
            );
        D4.requireMinArgs(positional, 1, 'citableAreaCodes');
        final area = D4.getRequiredArg<$tom_som_dart_runtime_5.CodeSpecsArea>(
          positional,
          0,
          'area',
          'citableAreaCodes',
        );
        return t.citableAreaCodes(area);
      },
    },
    constructorSignatures: {
      '': 'const CodeSpecsAreaCatalog({String source = \'\', List<CodeSpecsSlice> slices = const [], List<CodeSpecsArea> areas = const [], List<CodeSpecsStep> steps = const [], List<CodeSpecsRequiredArgument> requiredArguments = const [], List<CodeSpecsCarrier> carriers = const [], bool hasGateTables = false})',
      'fromJson':
          'factory CodeSpecsAreaCatalog.fromJson(Map<String, dynamic> j)',
    },
    methodSignatures: {
      'stepNumbered': 'CodeSpecsStep? stepNumbered(int number)',
      'stepsFor': 'List<CodeSpecsStep> stepsFor(CodeSpecsArea area)',
      'byCode': 'CodeSpecsArea? byCode(String code)',
      'byPart': 'CodeSpecsArea? byPart(String value)',
      'sliceNumbered': 'CodeSpecsSlice? sliceNumbered(int number)',
      'projectsFor': 'List<String> projectsFor(CodeSpecsArea area)',
      'citableAreaCodes': 'List<String> citableAreaCodes(CodeSpecsArea area)',
    },
    getterSignatures: {
      'source': 'String get source',
      'slices': 'List<CodeSpecsSlice> get slices',
      'areas': 'List<CodeSpecsArea> get areas',
      'steps': 'List<CodeSpecsStep> get steps',
      'requiredArguments':
          'List<CodeSpecsRequiredArgument> get requiredArguments',
      'carriers': 'List<CodeSpecsCarrier> get carriers',
      'hasGateTables': 'bool get hasGateTables',
      'activeAreas': 'List<CodeSpecsArea> get activeAreas',
    },
  );
}

// =============================================================================
// CodeSpecsExtract Bridge
// =============================================================================

BridgedClass _createCodeSpecsExtractBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_5.CodeSpecsExtract,
    name: 'CodeSpecsExtract',
    isAssignable: (v) => v is $tom_som_dart_runtime_5.CodeSpecsExtract,
    constructors: {
      '': (visitor, positional, named) {
        final area = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_5.CodeSpecsArea>(
              named,
              'area',
              'CodeSpecsExtract',
            );
        final documentRoot = D4.getRequiredNamedArg<String>(
          named,
          'documentRoot',
          'CodeSpecsExtract',
        );
        final catalogSource = D4.getNamedArgWithDefault<String>(
          named,
          'catalogSource',
          '',
        );
        final citableParts =
            named.containsKey('citableParts') && named['citableParts'] != null
            ? D4.coerceList<String>(named['citableParts'], 'citableParts')
            : const <String>[];
        final projects =
            named.containsKey('projects') && named['projects'] != null
            ? D4.coerceList<String>(named['projects'], 'projects')
            : const <String>[];
        final entries = named.containsKey('entries') && named['entries'] != null
            ? D4.coerceList<$tom_som_dart_runtime_5.CodeSpecsExtractEntry>(
                named['entries'],
                'entries',
              )
            : const <$tom_som_dart_runtime_5.CodeSpecsExtractEntry>[];
        return $tom_som_dart_runtime_5.CodeSpecsExtract(
          area: area,
          documentRoot: documentRoot,
          catalogSource: catalogSource,
          citableParts: citableParts,
          projects: projects,
          entries: entries,
        );
      },
      'fromYaml': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'CodeSpecsExtract');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'CodeSpecsExtract',
        );
        final source = D4.getNamedArgWithDefault<String>(named, 'source', '');
        return $tom_som_dart_runtime_5.CodeSpecsExtract.fromYaml(
          text,
          source: source,
        );
      },
    },
    getters: {
      'area': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtract>(
            target,
            'CodeSpecsExtract',
          )
          .area,
      'catalogSource': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtract>(
            target,
            'CodeSpecsExtract',
          )
          .catalogSource,
      'documentRoot': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtract>(
            target,
            'CodeSpecsExtract',
          )
          .documentRoot,
      'citableParts': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtract>(
            target,
            'CodeSpecsExtract',
          )
          .citableParts,
      'projects': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtract>(
            target,
            'CodeSpecsExtract',
          )
          .projects,
      'entries': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtract>(
            target,
            'CodeSpecsExtract',
          )
          .entries,
      'fileStem': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtract>(
            target,
            'CodeSpecsExtract',
          )
          .fileStem,
    },
    methods: {
      'toYaml': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtract>(
          target,
          'CodeSpecsExtract',
        );
        return t.toYaml();
      },
      'toMarkdown': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtract>(
          target,
          'CodeSpecsExtract',
        );
        return t.toMarkdown();
      },
    },
    constructorSignatures: {
      '': 'const CodeSpecsExtract({required CodeSpecsArea area, required String documentRoot, String catalogSource = \'\', List<String> citableParts = const [], List<String> projects = const [], List<CodeSpecsExtractEntry> entries = const []})',
      'fromYaml':
          'factory CodeSpecsExtract.fromYaml(String text, {String source = \'\'})',
    },
    methodSignatures: {
      'toYaml': 'String toYaml()',
      'toMarkdown': 'String toMarkdown()',
    },
    getterSignatures: {
      'area': 'CodeSpecsArea get area',
      'catalogSource': 'String get catalogSource',
      'documentRoot': 'String get documentRoot',
      'citableParts': 'List<String> get citableParts',
      'projects': 'List<String> get projects',
      'entries': 'List<CodeSpecsExtractEntry> get entries',
      'fileStem': 'String get fileStem',
    },
  );
}

// =============================================================================
// CodeSpecsExtractError Bridge
// =============================================================================

BridgedClass _createCodeSpecsExtractErrorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_5.CodeSpecsExtractError,
    name: 'CodeSpecsExtractError',
    isAssignable: (v) => v is $tom_som_dart_runtime_5.CodeSpecsExtractError,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        final message = D4.getRequiredNamedArg<String>(
          named,
          'message',
          'CodeSpecsExtractError',
        );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'CodeSpecsExtractError',
        );
        final className = D4.getRequiredNamedArg<String>(
          named,
          'className',
          'CodeSpecsExtractError',
        );
        return $tom_som_dart_runtime_5.CodeSpecsExtractError(
          message: message,
          path: path,
          className: className,
        );
      },
    },
    getters: {
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractError>(
            target,
            'CodeSpecsExtractError',
          )
          .message,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractError>(
            target,
            'CodeSpecsExtractError',
          )
          .path,
      'className': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractError>(
            target,
            'CodeSpecsExtractError',
          )
          .className,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractError>(
              target,
              'CodeSpecsExtractError',
            );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const CodeSpecsExtractError({required String message, required String path, required String className})',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'message': 'String get message',
      'path': 'String get path',
      'className': 'String get className',
    },
  );
}

// =============================================================================
// CodeSpecsExtractor Bridge
// =============================================================================

BridgedClass _createCodeSpecsExtractorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_5.CodeSpecsExtractor,
    name: 'CodeSpecsExtractor',
    isAssignable: (v) => v is $tom_som_dart_runtime_5.CodeSpecsExtractor,
    constructors: {
      '': (visitor, positional, named) {
        final model = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_22.SpecModel>(
              named,
              'model',
              'CodeSpecsExtractor',
            );
        final document = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_8.SpecDocument>(
              named,
              'document',
              'CodeSpecsExtractor',
            );
        final catalog = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
              named,
              'catalog',
              'CodeSpecsExtractor',
            );
        final rootType = D4.getOptionalNamedArg<String?>(named, 'rootType');
        return $tom_som_dart_runtime_5.CodeSpecsExtractor(
          model: model,
          document: document,
          catalog: catalog,
          rootType: rootType,
        );
      },
    },
    getters: {
      'model': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractor>(
            target,
            'CodeSpecsExtractor',
          )
          .model,
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractor>(
            target,
            'CodeSpecsExtractor',
          )
          .document,
      'catalog': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractor>(
            target,
            'CodeSpecsExtractor',
          )
          .catalog,
      'root': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractor>(
            target,
            'CodeSpecsExtractor',
          )
          .root,
    },
    methods: {
      'routings': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractor>(
          target,
          'CodeSpecsExtractor',
        );
        return t.routings();
      },
      'extractAll': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractor>(
          target,
          'CodeSpecsExtractor',
        );
        return t.extractAll();
      },
      'extractFor': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_5.CodeSpecsExtractor>(
          target,
          'CodeSpecsExtractor',
        );
        D4.requireMinArgs(positional, 1, 'extractFor');
        final areaCode = D4.getRequiredArg<String>(
          positional,
          0,
          'areaCode',
          'extractFor',
        );
        return t.extractFor(areaCode);
      },
    },
    constructorSignatures: {
      '': 'CodeSpecsExtractor({required SpecModel model, required SpecDocument document, required CodeSpecsAreaCatalog catalog, String? rootType})',
    },
    methodSignatures: {
      'routings': 'List<CodeSpecsRouting> routings()',
      'extractAll': 'List<CodeSpecsExtract> extractAll()',
      'extractFor': 'CodeSpecsExtract? extractFor(String areaCode)',
    },
    getterSignatures: {
      'model': 'SpecModel get model',
      'document': 'SpecDocument get document',
      'catalog': 'CodeSpecsAreaCatalog get catalog',
      'root': 'SpecRoot get root',
    },
  );
}

// =============================================================================
// SpecGenerationUnitMapping Bridge
// =============================================================================

BridgedClass _createSpecGenerationUnitMappingBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_16.SpecGenerationUnitMapping,
    name: 'SpecGenerationUnitMapping',
    isAssignable: (v) =>
        v is $tom_som_dart_runtime_16.SpecGenerationUnitMapping,
    constructors: {
      '': (visitor, positional, named) {
        final area = D4.getRequiredNamedArg<String>(
          named,
          'area',
          'SpecGenerationUnitMapping',
        );
        final mapping = D4.getRequiredNamedArg<String>(
          named,
          'mapping',
          'SpecGenerationUnitMapping',
        );
        return $tom_som_dart_runtime_16.SpecGenerationUnitMapping(
          area: area,
          mapping: mapping,
        );
      },
    },
    getters: {
      'area': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_16.SpecGenerationUnitMapping>(
            target,
            'SpecGenerationUnitMapping',
          )
          .area,
      'mapping': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_16.SpecGenerationUnitMapping>(
            target,
            'SpecGenerationUnitMapping',
          )
          .mapping,
    },
    constructorSignatures: {
      '': 'const SpecGenerationUnitMapping({required String area, required String mapping})',
    },
    getterSignatures: {
      'area': 'String get area',
      'mapping': 'String get mapping',
    },
  );
}

// =============================================================================
// SpecGenerationUnit Bridge
// =============================================================================

BridgedClass _createSpecGenerationUnitBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_16.SpecGenerationUnit,
    name: 'SpecGenerationUnit',
    isAssignable: (v) => v is $tom_som_dart_runtime_16.SpecGenerationUnit,
    constructors: {
      '': (visitor, positional, named) {
        final unitId = D4.getRequiredNamedArg<String>(
          named,
          'unitId',
          'SpecGenerationUnit',
        );
        final kind = D4.getRequiredNamedArg<String>(
          named,
          'kind',
          'SpecGenerationUnit',
        );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecGenerationUnit',
        );
        if (!named.containsKey('mappings') || named['mappings'] == null) {
          throw ArgumentError(
            'SpecGenerationUnit: Missing required named argument "mappings"',
          );
        }
        final mappings = D4
            .coerceList<$tom_som_dart_runtime_16.SpecGenerationUnitMapping>(
              named['mappings'],
              'mappings',
            );
        final emitters =
            named.containsKey('emitters') && named['emitters'] != null
            ? D4.coerceList<String>(named['emitters'], 'emitters')
            : const <String>[];
        return $tom_som_dart_runtime_16.SpecGenerationUnit(
          unitId: unitId,
          kind: kind,
          path: path,
          mappings: mappings,
          emitters: emitters,
        );
      },
    },
    getters: {
      'unitId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_16.SpecGenerationUnit>(
            target,
            'SpecGenerationUnit',
          )
          .unitId,
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_16.SpecGenerationUnit>(
            target,
            'SpecGenerationUnit',
          )
          .kind,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_16.SpecGenerationUnit>(
            target,
            'SpecGenerationUnit',
          )
          .path,
      'mappings': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_16.SpecGenerationUnit>(
            target,
            'SpecGenerationUnit',
          )
          .mappings,
      'emitters': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_16.SpecGenerationUnit>(
            target,
            'SpecGenerationUnit',
          )
          .emitters,
    },
    methods: {
      'maps': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_16.SpecGenerationUnit>(
              target,
              'SpecGenerationUnit',
            );
        D4.requireMinArgs(positional, 1, 'maps');
        final areaCode = D4.getRequiredArg<String>(
          positional,
          0,
          'areaCode',
          'maps',
        );
        return t.maps(areaCode);
      },
      'mappingFor': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_16.SpecGenerationUnit>(
              target,
              'SpecGenerationUnit',
            );
        D4.requireMinArgs(positional, 1, 'mappingFor');
        final areaCode = D4.getRequiredArg<String>(
          positional,
          0,
          'areaCode',
          'mappingFor',
        );
        return t.mappingFor(areaCode);
      },
    },
    constructorSignatures: {
      '': 'const SpecGenerationUnit({required String unitId, required String kind, required String path, required List<SpecGenerationUnitMapping> mappings, List<String> emitters = const []})',
    },
    methodSignatures: {
      'maps': 'bool maps(String areaCode)',
      'mappingFor': 'String? mappingFor(String areaCode)',
    },
    getterSignatures: {
      'unitId': 'String get unitId',
      'kind': 'String get kind',
      'path': 'String get path',
      'mappings': 'List<SpecGenerationUnitMapping> get mappings',
      'emitters': 'List<String> get emitters',
    },
  );
}

// =============================================================================
// SpecImpactRow Bridge
// =============================================================================

BridgedClass _createSpecImpactRowBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_17.SpecImpactRow,
    name: 'SpecImpactRow',
    isAssignable: (v) => v is $tom_som_dart_runtime_17.SpecImpactRow,
    constructors: {
      '': (visitor, positional, named) {
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecImpactRow',
        );
        final chain = D4.getRequiredNamedArg<String>(
          named,
          'chain',
          'SpecImpactRow',
        );
        final kind = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_17.SpecImpactRowKind>(
              named,
              'kind',
              'SpecImpactRow',
            );
        final className = D4.getRequiredNamedArg<String>(
          named,
          'className',
          'SpecImpactRow',
        );
        final depth = D4.getRequiredNamedArg<int>(
          named,
          'depth',
          'SpecImpactRow',
        );
        final filled = D4.getRequiredNamedArg<bool>(
          named,
          'filled',
          'SpecImpactRow',
        );
        final values = D4.getRequiredNamedArg<int>(
          named,
          'values',
          'SpecImpactRow',
        );
        final items = D4.getRequiredNamedArg<int?>(
          named,
          'items',
          'SpecImpactRow',
        );
        final routing = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_5.CodeSpecsRouting>(
              named,
              'routing',
              'SpecImpactRow',
            );
        return $tom_som_dart_runtime_17.SpecImpactRow(
          path: path,
          chain: chain,
          kind: kind,
          className: className,
          depth: depth,
          filled: filled,
          values: values,
          items: items,
          routing: routing,
        );
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactRow>(
            target,
            'SpecImpactRow',
          )
          .path,
      'chain': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactRow>(
            target,
            'SpecImpactRow',
          )
          .chain,
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactRow>(
            target,
            'SpecImpactRow',
          )
          .kind,
      'className': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactRow>(
            target,
            'SpecImpactRow',
          )
          .className,
      'depth': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactRow>(
            target,
            'SpecImpactRow',
          )
          .depth,
      'filled': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactRow>(
            target,
            'SpecImpactRow',
          )
          .filled,
      'values': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactRow>(
            target,
            'SpecImpactRow',
          )
          .values,
      'items': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactRow>(
            target,
            'SpecImpactRow',
          )
          .items,
      'routing': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactRow>(
            target,
            'SpecImpactRow',
          )
          .routing,
      'routingValues': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactRow>(
            target,
            'SpecImpactRow',
          )
          .routingValues,
      'routingDeclaredAt': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactRow>(
            target,
            'SpecImpactRow',
          )
          .routingDeclaredAt,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_17.SpecImpactRow>(
          target,
          'SpecImpactRow',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'SpecImpactRow({required String path, required String chain, required SpecImpactRowKind kind, required String className, required int depth, required bool filled, required int values, required int? items, required CodeSpecsRouting routing})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'path': 'String get path',
      'chain': 'String get chain',
      'kind': 'SpecImpactRowKind get kind',
      'className': 'String get className',
      'depth': 'int get depth',
      'filled': 'bool get filled',
      'values': 'int get values',
      'items': 'int? get items',
      'routing': 'String get routing',
      'routingValues': 'List<String> get routingValues',
      'routingDeclaredAt': 'String get routingDeclaredAt',
    },
  );
}

// =============================================================================
// SpecImpactRootWalk Bridge
// =============================================================================

BridgedClass _createSpecImpactRootWalkBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_17.SpecImpactRootWalk,
    name: 'SpecImpactRootWalk',
    isAssignable: (v) => v is $tom_som_dart_runtime_17.SpecImpactRootWalk,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 4, 'SpecImpactRootWalk');
        final type = D4.getRequiredArg<String>(
          positional,
          0,
          'type',
          'SpecImpactRootWalk',
        );
        final sectionId = D4.getRequiredArg<String>(
          positional,
          1,
          'sectionId',
          'SpecImpactRootWalk',
        );
        final present = D4.getRequiredArg<bool>(
          positional,
          2,
          'present',
          'SpecImpactRootWalk',
        );
        if (positional.length <= 3) {
          throw ArgumentError(
            'SpecImpactRootWalk: Missing required argument "rows" at position 3',
          );
        }
        final rows = D4.coerceList<$tom_som_dart_runtime_17.SpecImpactRow>(
          positional[3],
          'rows',
        );
        return $tom_som_dart_runtime_17.SpecImpactRootWalk(
          type,
          sectionId,
          present,
          rows,
        );
      },
    },
    getters: {
      'type': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactRootWalk>(
            target,
            'SpecImpactRootWalk',
          )
          .type,
      'sectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactRootWalk>(
            target,
            'SpecImpactRootWalk',
          )
          .sectionId,
      'present': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactRootWalk>(
            target,
            'SpecImpactRootWalk',
          )
          .present,
      'rows': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactRootWalk>(
            target,
            'SpecImpactRootWalk',
          )
          .rows,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_17.SpecImpactRootWalk>(
              target,
              'SpecImpactRootWalk',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'SpecImpactRootWalk(String type, String sectionId, bool present, List<SpecImpactRow> rows)',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'type': 'String get type',
      'sectionId': 'String get sectionId',
      'present': 'bool get present',
      'rows': 'List<SpecImpactRow> get rows',
    },
  );
}

// =============================================================================
// SpecImpactFolder Bridge
// =============================================================================

BridgedClass _createSpecImpactFolderBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_17.SpecImpactFolder,
    name: 'SpecImpactFolder',
    isAssignable: (v) => v is $tom_som_dart_runtime_17.SpecImpactFolder,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecImpactFolder');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'SpecImpactFolder',
        );
        final present = D4.getRequiredArg<bool>(
          positional,
          1,
          'present',
          'SpecImpactFolder',
        );
        return $tom_som_dart_runtime_17.SpecImpactFolder(path, present);
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactFolder>(
            target,
            'SpecImpactFolder',
          )
          .path,
      'present': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactFolder>(
            target,
            'SpecImpactFolder',
          )
          .present,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_17.SpecImpactFolder>(
          target,
          'SpecImpactFolder',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecImpactFolder(String path, bool present)',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'path': 'String get path',
      'present': 'bool get present',
    },
  );
}

// =============================================================================
// SpecImpactLevelDocument Bridge
// =============================================================================

BridgedClass _createSpecImpactLevelDocumentBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_17.SpecImpactLevelDocument,
    name: 'SpecImpactLevelDocument',
    isAssignable: (v) => v is $tom_som_dart_runtime_17.SpecImpactLevelDocument,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 3, 'SpecImpactLevelDocument');
        final type = D4.getRequiredArg<String>(
          positional,
          0,
          'type',
          'SpecImpactLevelDocument',
        );
        final sectionId = D4.getRequiredArg<String>(
          positional,
          1,
          'sectionId',
          'SpecImpactLevelDocument',
        );
        final present = D4.getRequiredArg<bool>(
          positional,
          2,
          'present',
          'SpecImpactLevelDocument',
        );
        return $tom_som_dart_runtime_17.SpecImpactLevelDocument(
          type,
          sectionId,
          present,
        );
      },
    },
    getters: {
      'type': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactLevelDocument>(
            target,
            'SpecImpactLevelDocument',
          )
          .type,
      'sectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactLevelDocument>(
            target,
            'SpecImpactLevelDocument',
          )
          .sectionId,
      'present': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactLevelDocument>(
            target,
            'SpecImpactLevelDocument',
          )
          .present,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_17.SpecImpactLevelDocument>(
              target,
              'SpecImpactLevelDocument',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecImpactLevelDocument(String type, String sectionId, bool present)',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'type': 'String get type',
      'sectionId': 'String get sectionId',
      'present': 'bool get present',
    },
  );
}

// =============================================================================
// SpecImpactLevel Bridge
// =============================================================================

BridgedClass _createSpecImpactLevelBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_17.SpecImpactLevel,
    name: 'SpecImpactLevel',
    isAssignable: (v) => v is $tom_som_dart_runtime_17.SpecImpactLevel,
    constructors: {
      '': (visitor, positional, named) {
        if (!named.containsKey('documents') || named['documents'] == null) {
          throw ArgumentError(
            'SpecImpactLevel: Missing required named argument "documents"',
          );
        }
        final documents = D4
            .coerceList<$tom_som_dart_runtime_17.SpecImpactLevelDocument>(
              named['documents'],
              'documents',
            );
        final projectIdea = D4.getRequiredNamedArg<bool>(
          named,
          'projectIdea',
          'SpecImpactLevel',
        );
        final extracts = D4.getRequiredNamedArg<int>(
          named,
          'extracts',
          'SpecImpactLevel',
        );
        final gateRecord = D4.getRequiredNamedArg<bool>(
          named,
          'gateRecord',
          'SpecImpactLevel',
        );
        final ir = D4.getRequiredNamedArg<int>(named, 'ir', 'SpecImpactLevel');
        if (!named.containsKey('gates') || named['gates'] == null) {
          throw ArgumentError(
            'SpecImpactLevel: Missing required named argument "gates"',
          );
        }
        final gates = D4.coerceList<String>(named['gates'], 'gates');
        if (!named.containsKey('tests')) {
          throw ArgumentError(
            'SpecImpactLevel: Missing required named argument "tests"',
          );
        }
        final tests = D4
            .coerceListOrNull<$tom_som_dart_runtime_17.SpecImpactFolder>(
              named['tests'],
              'tests',
            );
        if (!named.containsKey('code')) {
          throw ArgumentError(
            'SpecImpactLevel: Missing required named argument "code"',
          );
        }
        final code = D4
            .coerceListOrNull<$tom_som_dart_runtime_17.SpecImpactFolder>(
              named['code'],
              'code',
            );
        if (!named.containsKey('phasesReached') ||
            named['phasesReached'] == null) {
          throw ArgumentError(
            'SpecImpactLevel: Missing required named argument "phasesReached"',
          );
        }
        final phasesReached = D4.coerceList<int>(
          named['phasesReached'],
          'phasesReached',
        );
        if (!named.containsKey('phasesLeftOut') ||
            named['phasesLeftOut'] == null) {
          throw ArgumentError(
            'SpecImpactLevel: Missing required named argument "phasesLeftOut"',
          );
        }
        final phasesLeftOut = D4.coerceList<int>(
          named['phasesLeftOut'],
          'phasesLeftOut',
        );
        return $tom_som_dart_runtime_17.SpecImpactLevel(
          documents: documents,
          projectIdea: projectIdea,
          extracts: extracts,
          gateRecord: gateRecord,
          ir: ir,
          gates: gates,
          tests: tests,
          code: code,
          phasesReached: phasesReached,
          phasesLeftOut: phasesLeftOut,
        );
      },
    },
    getters: {
      'documents': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactLevel>(
            target,
            'SpecImpactLevel',
          )
          .documents,
      'projectIdea': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactLevel>(
            target,
            'SpecImpactLevel',
          )
          .projectIdea,
      'extracts': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactLevel>(
            target,
            'SpecImpactLevel',
          )
          .extracts,
      'gateRecord': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactLevel>(
            target,
            'SpecImpactLevel',
          )
          .gateRecord,
      'ir': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactLevel>(
            target,
            'SpecImpactLevel',
          )
          .ir,
      'gates': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactLevel>(
            target,
            'SpecImpactLevel',
          )
          .gates,
      'tests': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactLevel>(
            target,
            'SpecImpactLevel',
          )
          .tests,
      'code': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactLevel>(
            target,
            'SpecImpactLevel',
          )
          .code,
      'phasesReached': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactLevel>(
            target,
            'SpecImpactLevel',
          )
          .phasesReached,
      'phasesLeftOut': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_17.SpecImpactLevel>(
            target,
            'SpecImpactLevel',
          )
          .phasesLeftOut,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_17.SpecImpactLevel>(
          target,
          'SpecImpactLevel',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecImpactLevel({required List<SpecImpactLevelDocument> documents, required bool projectIdea, required int extracts, required bool gateRecord, required int ir, required List<String> gates, required List<SpecImpactFolder>? tests, required List<SpecImpactFolder>? code, required List<int> phasesReached, required List<int> phasesLeftOut})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'documents': 'List<SpecImpactLevelDocument> get documents',
      'projectIdea': 'bool get projectIdea',
      'extracts': 'int get extracts',
      'gateRecord': 'bool get gateRecord',
      'ir': 'int get ir',
      'gates': 'List<String> get gates',
      'tests': 'List<SpecImpactFolder>? get tests',
      'code': 'List<SpecImpactFolder>? get code',
      'phasesReached': 'List<int> get phasesReached',
      'phasesLeftOut': 'List<int> get phasesLeftOut',
    },
  );
}

// =============================================================================
// CodeSpecsGateFinding Bridge
// =============================================================================

BridgedClass _createCodeSpecsGateFindingBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_6.CodeSpecsGateFinding,
    name: 'CodeSpecsGateFinding',
    isAssignable: (v) => v is $tom_som_dart_runtime_6.CodeSpecsGateFinding,
    constructors: {
      '': (visitor, positional, named) {
        final check = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_6.CodeSpecsGateCheck>(
              named,
              'check',
              'CodeSpecsGateFinding',
            );
        final code = D4.getRequiredNamedArg<String>(
          named,
          'code',
          'CodeSpecsGateFinding',
        );
        final location = D4.getRequiredNamedArg<String>(
          named,
          'location',
          'CodeSpecsGateFinding',
        );
        final message = D4.getRequiredNamedArg<String>(
          named,
          'message',
          'CodeSpecsGateFinding',
        );
        return $tom_som_dart_runtime_6.CodeSpecsGateFinding(
          check: check,
          code: code,
          location: location,
          message: message,
        );
      },
    },
    getters: {
      'check': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGateFinding>(
            target,
            'CodeSpecsGateFinding',
          )
          .check,
      'code': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGateFinding>(
            target,
            'CodeSpecsGateFinding',
          )
          .code,
      'location': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGateFinding>(
            target,
            'CodeSpecsGateFinding',
          )
          .location,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGateFinding>(
            target,
            'CodeSpecsGateFinding',
          )
          .message,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGateFinding>(
              target,
              'CodeSpecsGateFinding',
            );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const CodeSpecsGateFinding({required CodeSpecsGateCheck check, required String code, required String location, required String message})',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'check': 'CodeSpecsGateCheck get check',
      'code': 'String get code',
      'location': 'String get location',
      'message': 'String get message',
    },
  );
}

// =============================================================================
// CodeSpecsGateCheckResult Bridge
// =============================================================================

BridgedClass _createCodeSpecsGateCheckResultBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_6.CodeSpecsGateCheckResult,
    name: 'CodeSpecsGateCheckResult',
    isAssignable: (v) => v is $tom_som_dart_runtime_6.CodeSpecsGateCheckResult,
    constructors: {
      '': (visitor, positional, named) {
        final check = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_6.CodeSpecsGateCheck>(
              named,
              'check',
              'CodeSpecsGateCheckResult',
            );
        final ran = D4.getNamedArgWithDefault<bool>(named, 'ran', true);
        final notRunReason = D4.getOptionalNamedArg<String?>(
          named,
          'notRunReason',
        );
        final findings =
            named.containsKey('findings') && named['findings'] != null
            ? D4.coerceList<$tom_som_dart_runtime_6.CodeSpecsGateFinding>(
                named['findings'],
                'findings',
              )
            : const <$tom_som_dart_runtime_6.CodeSpecsGateFinding>[];
        return $tom_som_dart_runtime_6.CodeSpecsGateCheckResult(
          check: check,
          ran: ran,
          notRunReason: notRunReason,
          findings: findings,
        );
      },
    },
    getters: {
      'check': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGateCheckResult>(
            target,
            'CodeSpecsGateCheckResult',
          )
          .check,
      'ran': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGateCheckResult>(
            target,
            'CodeSpecsGateCheckResult',
          )
          .ran,
      'notRunReason': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGateCheckResult>(
            target,
            'CodeSpecsGateCheckResult',
          )
          .notRunReason,
      'findings': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGateCheckResult>(
            target,
            'CodeSpecsGateCheckResult',
          )
          .findings,
      'passed': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGateCheckResult>(
            target,
            'CodeSpecsGateCheckResult',
          )
          .passed,
    },
    constructorSignatures: {
      '': 'const CodeSpecsGateCheckResult({required CodeSpecsGateCheck check, bool ran = true, String? notRunReason, List<CodeSpecsGateFinding> findings = const []})',
    },
    getterSignatures: {
      'check': 'CodeSpecsGateCheck get check',
      'ran': 'bool get ran',
      'notRunReason': 'String? get notRunReason',
      'findings': 'List<CodeSpecsGateFinding> get findings',
      'passed': 'bool get passed',
    },
  );
}

// =============================================================================
// CodeSpecsGateReport Bridge
// =============================================================================

BridgedClass _createCodeSpecsGateReportBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_6.CodeSpecsGateReport,
    name: 'CodeSpecsGateReport',
    isAssignable: (v) => v is $tom_som_dart_runtime_6.CodeSpecsGateReport,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'CodeSpecsGateReport');
        if (positional.isEmpty) {
          throw ArgumentError(
            'CodeSpecsGateReport: Missing required argument "results" at position 0',
          );
        }
        final results = D4
            .coerceList<$tom_som_dart_runtime_6.CodeSpecsGateCheckResult>(
              positional[0],
              'results',
            );
        if (positional.length <= 1) {
          throw ArgumentError(
            'CodeSpecsGateReport: Missing required argument "extracts" at position 1',
          );
        }
        final extracts = D4
            .coerceListOrNull<$tom_som_dart_runtime_5.CodeSpecsExtract>(
              positional[1],
              'extracts',
            );
        return $tom_som_dart_runtime_6.CodeSpecsGateReport(results, extracts);
      },
    },
    getters: {
      'results': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGateReport>(
            target,
            'CodeSpecsGateReport',
          )
          .results,
      'extracts': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGateReport>(
            target,
            'CodeSpecsGateReport',
          )
          .extracts,
      'passed': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGateReport>(
            target,
            'CodeSpecsGateReport',
          )
          .passed,
      'findings': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGateReport>(
            target,
            'CodeSpecsGateReport',
          )
          .findings,
    },
    methods: {
      '[]': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGateReport>(
              target,
              'CodeSpecsGateReport',
            );
        final index = D4
            .getRequiredArg<$tom_som_dart_runtime_6.CodeSpecsGateCheck>(
              positional,
              0,
              'index',
              'operator[]',
            );
        return t[index];
      },
    },
    constructorSignatures: {
      '': 'const CodeSpecsGateReport(List<CodeSpecsGateCheckResult> results, List<CodeSpecsExtract>? extracts)',
    },
    getterSignatures: {
      'results': 'List<CodeSpecsGateCheckResult> get results',
      'extracts': 'List<CodeSpecsExtract>? get extracts',
      'passed': 'bool get passed',
      'findings': 'List<CodeSpecsGateFinding> get findings',
    },
  );
}

// =============================================================================
// CodeSpecsGate Bridge
// =============================================================================

BridgedClass _createCodeSpecsGateBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_6.CodeSpecsGate,
    name: 'CodeSpecsGate',
    isAssignable: (v) => v is $tom_som_dart_runtime_6.CodeSpecsGate,
    constructors: {
      '': (visitor, positional, named) {
        final model = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_22.SpecModel>(
              named,
              'model',
              'CodeSpecsGate',
            );
        final document = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_8.SpecDocument>(
              named,
              'document',
              'CodeSpecsGate',
            );
        final catalog = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
              named,
              'catalog',
              'CodeSpecsGate',
            );
        final schema = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_1.DocSpecsSchema?>(
              named,
              'schema',
            );
        final rootType = D4.getOptionalNamedArg<String?>(named, 'rootType');
        return $tom_som_dart_runtime_6.CodeSpecsGate(
          model: model,
          document: document,
          catalog: catalog,
          schema: schema,
          rootType: rootType,
        );
      },
    },
    getters: {
      'model': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGate>(
            target,
            'CodeSpecsGate',
          )
          .model,
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGate>(
            target,
            'CodeSpecsGate',
          )
          .document,
      'catalog': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGate>(
            target,
            'CodeSpecsGate',
          )
          .catalog,
      'schema': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGate>(
            target,
            'CodeSpecsGate',
          )
          .schema,
      'rootType': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_6.CodeSpecsGate>(
            target,
            'CodeSpecsGate',
          )
          .rootType,
    },
    methods: {
      'run': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_6.CodeSpecsGate>(
          target,
          'CodeSpecsGate',
        );
        return t.run();
      },
    },
    constructorSignatures: {
      '': 'const CodeSpecsGate({required SpecModel model, required SpecDocument document, required CodeSpecsAreaCatalog catalog, DocSpecsSchema? schema, String? rootType})',
    },
    methodSignatures: {'run': 'CodeSpecsGateReport run()'},
    getterSignatures: {
      'model': 'SpecModel get model',
      'document': 'SpecDocument get document',
      'catalog': 'CodeSpecsAreaCatalog get catalog',
      'schema': 'DocSpecsSchema? get schema',
      'rootType': 'String? get rootType',
    },
  );
}

// =============================================================================
// CodeSpecsRecordError Bridge
// =============================================================================

BridgedClass _createCodeSpecsRecordErrorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_7.CodeSpecsRecordError,
    name: 'CodeSpecsRecordError',
    isAssignable: (v) => v is $tom_som_dart_runtime_7.CodeSpecsRecordError,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'CodeSpecsRecordError');
        final message = D4.getRequiredArg<String>(
          positional,
          0,
          'message',
          'CodeSpecsRecordError',
        );
        return $tom_som_dart_runtime_7.CodeSpecsRecordError(message);
      },
    },
    getters: {
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsRecordError>(
            target,
            'CodeSpecsRecordError',
          )
          .message,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_7.CodeSpecsRecordError>(
              target,
              'CodeSpecsRecordError',
            );
        return t.toString();
      },
    },
    constructorSignatures: {'': 'const CodeSpecsRecordError(String message)'},
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {'message': 'String get message'},
  );
}

// =============================================================================
// CodeSpecsGateGap Bridge
// =============================================================================

BridgedClass _createCodeSpecsGateGapBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_7.CodeSpecsGateGap,
    name: 'CodeSpecsGateGap',
    isAssignable: (v) => v is $tom_som_dart_runtime_7.CodeSpecsGateGap,
    constructors: {
      '': (visitor, positional, named) {
        final sectionId = D4.getRequiredNamedArg<String>(
          named,
          'sectionId',
          'CodeSpecsGateGap',
        );
        final required = D4.getRequiredNamedArg<String>(
          named,
          'required',
          'CodeSpecsGateGap',
        );
        final carrier = D4.getRequiredNamedArg<String>(
          named,
          'carrier',
          'CodeSpecsGateGap',
        );
        return $tom_som_dart_runtime_7.CodeSpecsGateGap(
          sectionId: sectionId,
          required: required,
          carrier: carrier,
        );
      },
    },
    getters: {
      'sectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsGateGap>(
            target,
            'CodeSpecsGateGap',
          )
          .sectionId,
      'required': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsGateGap>(
            target,
            'CodeSpecsGateGap',
          )
          .required,
      'carrier': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsGateGap>(
            target,
            'CodeSpecsGateGap',
          )
          .carrier,
      'line': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsGateGap>(
            target,
            'CodeSpecsGateGap',
          )
          .line,
    },
    constructorSignatures: {
      '': 'const CodeSpecsGateGap({required String sectionId, required String required, required String carrier})',
    },
    getterSignatures: {
      'sectionId': 'String get sectionId',
      'required': 'String get required',
      'carrier': 'String get carrier',
      'line': 'String get line',
    },
  );
}

// =============================================================================
// CodeSpecsGateEntry Bridge
// =============================================================================

BridgedClass _createCodeSpecsGateEntryBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_7.CodeSpecsGateEntry,
    name: 'CodeSpecsGateEntry',
    isAssignable: (v) => v is $tom_som_dart_runtime_7.CodeSpecsGateEntry,
    constructors: {
      '': (visitor, positional, named) {
        final area = D4.getRequiredNamedArg<String>(
          named,
          'area',
          'CodeSpecsGateEntry',
        );
        final verdict = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_7.CodeSpecsGateVerdict>(
              named,
              'verdict',
              'CodeSpecsGateEntry',
            );
        final resolution = D4.getOptionalNamedArg<String?>(named, 'resolution');
        final note = D4.getOptionalNamedArg<String?>(named, 'note');
        final gaps = named.containsKey('gaps') && named['gaps'] != null
            ? D4.coerceList<$tom_som_dart_runtime_7.CodeSpecsGateGap>(
                named['gaps'],
                'gaps',
              )
            : const <$tom_som_dart_runtime_7.CodeSpecsGateGap>[];
        return $tom_som_dart_runtime_7.CodeSpecsGateEntry(
          area: area,
          verdict: verdict,
          resolution: resolution,
          note: note,
          gaps: gaps,
        );
      },
    },
    getters: {
      'area': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsGateEntry>(
            target,
            'CodeSpecsGateEntry',
          )
          .area,
      'verdict': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsGateEntry>(
            target,
            'CodeSpecsGateEntry',
          )
          .verdict,
      'resolution': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsGateEntry>(
            target,
            'CodeSpecsGateEntry',
          )
          .resolution,
      'note': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsGateEntry>(
            target,
            'CodeSpecsGateEntry',
          )
          .note,
      'gaps': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsGateEntry>(
            target,
            'CodeSpecsGateEntry',
          )
          .gaps,
      'descoped': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsGateEntry>(
            target,
            'CodeSpecsGateEntry',
          )
          .descoped,
    },
    constructorSignatures: {
      '': 'const CodeSpecsGateEntry({required String area, required CodeSpecsGateVerdict verdict, String? resolution, String? note, List<CodeSpecsGateGap> gaps = const []})',
    },
    getterSignatures: {
      'area': 'String get area',
      'verdict': 'CodeSpecsGateVerdict get verdict',
      'resolution': 'String? get resolution',
      'note': 'String? get note',
      'gaps': 'List<CodeSpecsGateGap> get gaps',
      'descoped': 'bool get descoped',
    },
  );
}

// =============================================================================
// CodeSpecsGateRecord Bridge
// =============================================================================

BridgedClass _createCodeSpecsGateRecordBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_7.CodeSpecsGateRecord,
    name: 'CodeSpecsGateRecord',
    isAssignable: (v) => v is $tom_som_dart_runtime_7.CodeSpecsGateRecord,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'CodeSpecsGateRecord');
        if (positional.isEmpty) {
          throw ArgumentError(
            'CodeSpecsGateRecord: Missing required argument "verdicts" at position 0',
          );
        }
        final verdicts = D4
            .coerceList<$tom_som_dart_runtime_7.CodeSpecsGateEntry>(
              positional[0],
              'verdicts',
            );
        if (!named.containsKey('source')) {
          return $tom_som_dart_runtime_7.CodeSpecsGateRecord(verdicts);
        }
        if (named.containsKey('source')) {
          final source = D4.getRequiredNamedArg<String>(
            named,
            'source',
            'CodeSpecsGateRecord',
          );
          return $tom_som_dart_runtime_7.CodeSpecsGateRecord(
            verdicts,
            source: source,
          );
        }
        throw StateError(
          'Unreachable: all named parameter combinations should be covered',
        );
      },
      'fromYaml': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'CodeSpecsGateRecord');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'CodeSpecsGateRecord',
        );
        if (!named.containsKey('source')) {
          return $tom_som_dart_runtime_7.CodeSpecsGateRecord.fromYaml(text);
        }
        if (named.containsKey('source')) {
          final source = D4.getRequiredNamedArg<String>(
            named,
            'source',
            'CodeSpecsGateRecord',
          );
          return $tom_som_dart_runtime_7.CodeSpecsGateRecord.fromYaml(
            text,
            source: source,
          );
        }
        throw StateError(
          'Unreachable: all named parameter combinations should be covered',
        );
      },
    },
    getters: {
      'verdicts': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsGateRecord>(
            target,
            'CodeSpecsGateRecord',
          )
          .verdicts,
    },
    methods: {
      'verdictFor': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_7.CodeSpecsGateRecord>(
              target,
              'CodeSpecsGateRecord',
            );
        D4.requireMinArgs(positional, 1, 'verdictFor');
        final area = D4.getRequiredArg<String>(
          positional,
          0,
          'area',
          'verdictFor',
        );
        return t.verdictFor(area);
      },
      'checkAgainst': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_7.CodeSpecsGateRecord>(
              target,
              'CodeSpecsGateRecord',
            );
        D4.requireMinArgs(positional, 1, 'checkAgainst');
        final catalog = D4
            .getRequiredArg<$tom_som_dart_runtime_5.CodeSpecsAreaCatalog>(
              positional,
              0,
              'catalog',
              'checkAgainst',
            );
        if (!named.containsKey('source')) {
          t.checkAgainst(catalog);
          return null;
        }
        if (named.containsKey('source')) {
          final source = D4.getRequiredNamedArg<String>(
            named,
            'source',
            'checkAgainst',
          );
          t.checkAgainst(catalog, source: source);
          return null;
        }
        throw StateError(
          'Unreachable: all named parameter combinations should be covered',
        );
      },
      'withVerdict': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_7.CodeSpecsGateRecord>(
              target,
              'CodeSpecsGateRecord',
            );
        D4.requireMinArgs(positional, 1, 'withVerdict');
        final entry = D4
            .getRequiredArg<$tom_som_dart_runtime_7.CodeSpecsGateEntry>(
              positional,
              0,
              'entry',
              'withVerdict',
            );
        return t.withVerdict(entry);
      },
      'toYaml': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_7.CodeSpecsGateRecord>(
              target,
              'CodeSpecsGateRecord',
            );
        return t.toYaml();
      },
    },
    constructorSignatures: {
      '': 'CodeSpecsGateRecord(List<CodeSpecsGateEntry> verdicts, {String source = kCodeSpecsGateRecordFile})',
      'fromYaml':
          'factory CodeSpecsGateRecord.fromYaml(String text, {String source = kCodeSpecsGateRecordFile})',
    },
    methodSignatures: {
      'verdictFor': 'CodeSpecsGateEntry? verdictFor(String area)',
      'checkAgainst':
          'void checkAgainst(CodeSpecsAreaCatalog catalog, {String source = kCodeSpecsGateRecordFile})',
      'withVerdict':
          'CodeSpecsGateRecord withVerdict(CodeSpecsGateEntry entry)',
      'toYaml': 'String toYaml()',
    },
    getterSignatures: {'verdicts': 'List<CodeSpecsGateEntry> get verdicts'},
  );
}

// =============================================================================
// CodeSpecsExcludedArea Bridge
// =============================================================================

BridgedClass _createCodeSpecsExcludedAreaBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_7.CodeSpecsExcludedArea,
    name: 'CodeSpecsExcludedArea',
    isAssignable: (v) => v is $tom_som_dart_runtime_7.CodeSpecsExcludedArea,
    constructors: {
      '': (visitor, positional, named) {
        final area = D4.getRequiredNamedArg<String>(
          named,
          'area',
          'CodeSpecsExcludedArea',
        );
        final verdict = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_7.CodeSpecsGateVerdict>(
              named,
              'verdict',
              'CodeSpecsExcludedArea',
            );
        final descoped = D4.getNamedArgWithDefault<bool>(
          named,
          'descoped',
          false,
        );
        final entryCount = D4.getNamedArgWithDefault<int>(
          named,
          'entryCount',
          0,
        );
        final source = D4.getNamedArgWithDefault<String>(named, 'source', '');
        return $tom_som_dart_runtime_7.CodeSpecsExcludedArea(
          area: area,
          verdict: verdict,
          descoped: descoped,
          entryCount: entryCount,
          source: source,
        );
      },
    },
    getters: {
      'area': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsExcludedArea>(
            target,
            'CodeSpecsExcludedArea',
          )
          .area,
      'verdict': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsExcludedArea>(
            target,
            'CodeSpecsExcludedArea',
          )
          .verdict,
      'descoped': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsExcludedArea>(
            target,
            'CodeSpecsExcludedArea',
          )
          .descoped,
      'entryCount': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsExcludedArea>(
            target,
            'CodeSpecsExcludedArea',
          )
          .entryCount,
      'source': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsExcludedArea>(
            target,
            'CodeSpecsExcludedArea',
          )
          .source,
    },
    constructorSignatures: {
      '': 'const CodeSpecsExcludedArea({required String area, required CodeSpecsGateVerdict verdict, bool descoped = false, int entryCount = 0, String source = \'\'})',
    },
    getterSignatures: {
      'area': 'String get area',
      'verdict': 'CodeSpecsGateVerdict get verdict',
      'descoped': 'bool get descoped',
      'entryCount': 'int get entryCount',
      'source': 'String get source',
    },
  );
}

// =============================================================================
// CodeSpecsExtractSet Bridge
// =============================================================================

BridgedClass _createCodeSpecsExtractSetBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_7.CodeSpecsExtractSet,
    name: 'CodeSpecsExtractSet',
    isAssignable: (v) => v is $tom_som_dart_runtime_7.CodeSpecsExtractSet,
    constructors: {
      'fromFiles': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'CodeSpecsExtractSet');
        if (positional.isEmpty) {
          throw ArgumentError(
            'CodeSpecsExtractSet: Missing required argument "files" at position 0',
          );
        }
        final files = D4.coerceMap<String, String>(positional[0], 'files');
        return $tom_som_dart_runtime_7.CodeSpecsExtractSet.fromFiles(files);
      },
      'fromDirectory': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'CodeSpecsExtractSet');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'CodeSpecsExtractSet',
        );
        return $tom_som_dart_runtime_7.CodeSpecsExtractSet.fromDirectory(path);
      },
    },
    getters: {
      'extracts': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsExtractSet>(
            target,
            'CodeSpecsExtractSet',
          )
          .extracts,
      'sources': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsExtractSet>(
            target,
            'CodeSpecsExtractSet',
          )
          .sources,
      'excluded': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsExtractSet>(
            target,
            'CodeSpecsExtractSet',
          )
          .excluded,
      'gate': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_7.CodeSpecsExtractSet>(
            target,
            'CodeSpecsExtractSet',
          )
          .gate,
    },
    methods: {
      'byArea': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_7.CodeSpecsExtractSet>(
              target,
              'CodeSpecsExtractSet',
            );
        D4.requireMinArgs(positional, 1, 'byArea');
        final area = D4.getRequiredArg<String>(positional, 0, 'area', 'byArea');
        return t.byArea(area);
      },
      'entriesForSection': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_7.CodeSpecsExtractSet>(
              target,
              'CodeSpecsExtractSet',
            );
        D4.requireMinArgs(positional, 1, 'entriesForSection');
        final sectionId = D4.getRequiredArg<String>(
          positional,
          0,
          'sectionId',
          'entriesForSection',
        );
        return t.entriesForSection(sectionId);
      },
      'entriesAtPath': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_7.CodeSpecsExtractSet>(
              target,
              'CodeSpecsExtractSet',
            );
        D4.requireMinArgs(positional, 1, 'entriesAtPath');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'entriesAtPath',
        );
        return t.entriesAtPath(path);
      },
    },
    constructorSignatures: {
      'fromFiles':
          'factory CodeSpecsExtractSet.fromFiles(Map<String, String> files)',
      'fromDirectory': 'factory CodeSpecsExtractSet.fromDirectory(String path)',
    },
    methodSignatures: {
      'byArea': 'CodeSpecsExtract? byArea(String area)',
      'entriesForSection':
          'List<CodeSpecsExtractEntry> entriesForSection(String sectionId)',
      'entriesAtPath': 'List<CodeSpecsExtractEntry> entriesAtPath(String path)',
    },
    getterSignatures: {
      'extracts': 'List<CodeSpecsExtract> get extracts',
      'sources': 'List<String> get sources',
      'excluded': 'List<CodeSpecsExcludedArea> get excluded',
      'gate': 'CodeSpecsGateRecord? get gate',
    },
  );
}

// =============================================================================
// SomNode Bridge
// =============================================================================

BridgedClass _createSomNodeBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_2.SomNode,
    name: 'SomNode',
    isAssignable: (v) => v is $tom_som_dart_runtime_2.SomNode,
    isAbstract: true,
    constructors: {},
    getters: {
      'doc': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomNode>(target, 'SomNode')
          .doc,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomNode>(target, 'SomNode')
          .path,
      'isEmpty': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomNode>(target, 'SomNode')
          .isEmpty,
      'canHaveContent': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomNode>(target, 'SomNode')
          .canHaveContent,
      '\$sectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomNode>(target, 'SomNode')
          .$sectionId,
      '\$headline': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomNode>(target, 'SomNode')
          .$headline,
      '\$codeSpec': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomNode>(target, 'SomNode')
          .$codeSpec,
      '\$units': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomNode>(target, 'SomNode')
          .$units,
    },
    setters: {
      '\$sectionId': (visitor, target, value) =>
          D4
              .validateTarget<$tom_som_dart_runtime_2.SomNode>(
                target,
                'SomNode',
              )
              .$sectionId = D4.extractBridgedArg<String>(
            value,
            '\\\$sectionId',
          ),
      '\$headline': (visitor, target, value) =>
          D4
              .validateTarget<$tom_som_dart_runtime_2.SomNode>(
                target,
                'SomNode',
              )
              .$headline = D4.extractBridgedArgOrNull<String>(
            value,
            '\\\$headline',
          ),
      '\$codeSpec': (visitor, target, value) =>
          D4
              .validateTarget<$tom_som_dart_runtime_2.SomNode>(
                target,
                'SomNode',
              )
              .$codeSpec = D4.extractBridgedArgOrNull<String>(
            value,
            '\\\$codeSpec',
          ),
      '\$units': (visitor, target, value) =>
          D4
              .validateTarget<$tom_som_dart_runtime_2.SomNode>(
                target,
                'SomNode',
              )
              .$units = D4.extractBridgedArgOrNull<String>(
            value,
            '\\\$units',
          ),
    },
    getterSignatures: {
      'doc': 'SpecDocument get doc',
      'path': 'String get path',
      'isEmpty': 'bool get isEmpty',
      'canHaveContent': 'bool get canHaveContent',
      '\$sectionId': 'String? get \$sectionId',
      '\$headline': 'String? get \$headline',
      '\$codeSpec': 'String? get \$codeSpec',
      '\$units': 'String? get \$units',
    },
    setterSignatures: {
      '\$sectionId': 'set \$sectionId(String value)',
      '\$headline': 'set \$headline(String? value)',
      '\$codeSpec': 'set \$codeSpec(String? value)',
      '\$units': 'set \$units(String? value)',
    },
  );
}

// =============================================================================
// SomScalar Bridge
// =============================================================================

BridgedClass _createSomScalarBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_2.SomScalar,
    name: 'SomScalar',
    isAssignable: (v) => v is $tom_som_dart_runtime_2.SomScalar,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SomScalar');
        final doc = D4.getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
          positional,
          0,
          'doc',
          'SomScalar',
        );
        final path = D4.getRequiredArg<String>(
          positional,
          1,
          'path',
          'SomScalar',
        );
        return $tom_som_dart_runtime_2.SomScalar(doc, path);
      },
    },
    getters: {
      'doc': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomScalar>(
            target,
            'SomScalar',
          )
          .doc,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomScalar>(
            target,
            'SomScalar',
          )
          .path,
      'isEmpty': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomScalar>(
            target,
            'SomScalar',
          )
          .isEmpty,
      'canHaveContent': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomScalar>(
            target,
            'SomScalar',
          )
          .canHaveContent,
      '\$sectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomScalar>(
            target,
            'SomScalar',
          )
          .$sectionId,
      '\$headline': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomScalar>(
            target,
            'SomScalar',
          )
          .$headline,
      '\$codeSpec': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomScalar>(
            target,
            'SomScalar',
          )
          .$codeSpec,
      '\$units': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomScalar>(
            target,
            'SomScalar',
          )
          .$units,
      'value': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomScalar>(
            target,
            'SomScalar',
          )
          .value,
    },
    setters: {
      '\$sectionId': (visitor, target, value) =>
          D4
              .validateTarget<$tom_som_dart_runtime_2.SomScalar>(
                target,
                'SomScalar',
              )
              .$sectionId = D4.extractBridgedArg<String>(
            value,
            '\\\$sectionId',
          ),
      '\$headline': (visitor, target, value) =>
          D4
              .validateTarget<$tom_som_dart_runtime_2.SomScalar>(
                target,
                'SomScalar',
              )
              .$headline = D4.extractBridgedArgOrNull<String>(
            value,
            '\\\$headline',
          ),
      '\$codeSpec': (visitor, target, value) =>
          D4
              .validateTarget<$tom_som_dart_runtime_2.SomScalar>(
                target,
                'SomScalar',
              )
              .$codeSpec = D4.extractBridgedArgOrNull<String>(
            value,
            '\\\$codeSpec',
          ),
      '\$units': (visitor, target, value) =>
          D4
              .validateTarget<$tom_som_dart_runtime_2.SomScalar>(
                target,
                'SomScalar',
              )
              .$units = D4.extractBridgedArgOrNull<String>(
            value,
            '\\\$units',
          ),
      'value': (visitor, target, value) =>
          D4
              .validateTarget<$tom_som_dart_runtime_2.SomScalar>(
                target,
                'SomScalar',
              )
              .value = D4.extractBridgedArg<String>(
            value,
            'value',
          ),
    },
    constructorSignatures: {'': 'SomScalar(SpecDocument doc, String path)'},
    getterSignatures: {
      'doc': 'SpecDocument get doc',
      'path': 'String get path',
      'isEmpty': 'bool get isEmpty',
      'canHaveContent': 'bool get canHaveContent',
      '\$sectionId': 'String? get \$sectionId',
      '\$headline': 'String? get \$headline',
      '\$codeSpec': 'String? get \$codeSpec',
      '\$units': 'String? get \$units',
      'value': 'String get value',
    },
    setterSignatures: {
      '\$sectionId': 'set \$sectionId(String value)',
      '\$headline': 'set \$headline(String? value)',
      '\$codeSpec': 'set \$codeSpec(String? value)',
      '\$units': 'set \$units(String? value)',
      'value': 'set value(String value)',
    },
  );
}

// =============================================================================
// SomList Bridge
// =============================================================================

BridgedClass _createSomListBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_2.SomList,
    name: 'SomList',
    isAssignable: (v) => v is $tom_som_dart_runtime_2.SomList,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 3, 'SomList');
        final doc = D4.getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
          positional,
          0,
          'doc',
          'SomList',
        );
        final listPath = D4.getRequiredArg<String>(
          positional,
          1,
          'listPath',
          'SomList',
        );
        if (positional.length <= 2) {
          throw ArgumentError(
            'SomList: Missing required argument "_factory" at position 2',
          );
        }
        final factoryRaw = positional[2];
        final pattern = D4.getOptionalNamedArg<String?>(named, 'pattern');
        return $tom_som_dart_runtime_2.SomList(doc, listPath, (
          $tom_som_dart_runtime_8.SpecDocument p0,
          String p1,
        ) {
          return D4.castCallbackResult<dynamic>(
            D4.callInterpreterCallback(visitor!, factoryRaw, [p0, p1]),
          );
        }, pattern: pattern);
      },
    },
    getters: {
      'doc': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomList>(target, 'SomList')
          .doc,
      'listPath': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomList>(target, 'SomList')
          .listPath,
      'pattern': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomList>(target, 'SomList')
          .pattern,
      'length': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomList>(target, 'SomList')
          .length,
      'items': (visitor, target) =>
          (D4.validateTarget<$tom_som_dart_runtime_2.SomList>(target, 'SomList')
                  as dynamic)
              .items,
      'sectionIds': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomList>(target, 'SomList')
          .sectionIds,
      'contents': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomList>(target, 'SomList')
          .contents,
    },
    methods: {
      'add': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_2.SomList>(
          target,
          'SomList',
        );
        final sectionId = D4.getOptionalNamedArg<String?>(named, 'sectionId');
        final date = D4.getOptionalNamedArg<DateTime?>(named, 'date');
        return t.add(sectionId: sectionId, date: date);
      },
      'addContent': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_2.SomList>(
          target,
          'SomList',
        );
        D4.requireMinArgs(positional, 1, 'addContent');
        final content = D4.getRequiredArg<String>(
          positional,
          0,
          'content',
          'addContent',
        );
        final sectionId = D4.getOptionalNamedArg<String?>(named, 'sectionId');
        final date = D4.getOptionalNamedArg<DateTime?>(named, 'date');
        return t.addContent(content, sectionId: sectionId, date: date);
      },
      'removeAt': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_2.SomList>(
          target,
          'SomList',
        );
        D4.requireMinArgs(positional, 1, 'removeAt');
        final index = D4.getRequiredArg<int>(
          positional,
          0,
          'index',
          'removeAt',
        );
        t.removeAt(index);
        return null;
      },
      '[]': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_2.SomList>(
          target,
          'SomList',
        );
        final index = D4.getRequiredArg<int>(
          positional,
          0,
          'index',
          'operator[]',
        );
        return t[index];
      },
    },
    constructorSignatures: {
      '': 'SomList(SpecDocument doc, String listPath, T Function(SpecDocument doc, String itemPath) _factory, {String? pattern})',
    },
    methodSignatures: {
      'add': 'T add({String? sectionId, DateTime? date})',
      'addContent':
          'T addContent(String content, {String? sectionId, DateTime? date})',
      'removeAt': 'void removeAt(int index)',
    },
    getterSignatures: {
      'doc': 'SpecDocument get doc',
      'listPath': 'String get listPath',
      'pattern': 'String? get pattern',
      'length': 'int get length',
      'items': 'List<T> get items',
      'sectionIds': 'List<String> get sectionIds',
      'contents': 'Iterable<String> get contents',
    },
  );
}

// =============================================================================
// SomVersionException Bridge
// =============================================================================

BridgedClass _createSomVersionExceptionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_2.SomVersionException,
    name: 'SomVersionException',
    isAssignable: (v) => v is $tom_som_dart_runtime_2.SomVersionException,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SomVersionException');
        final message = D4.getRequiredArg<String>(
          positional,
          0,
          'message',
          'SomVersionException',
        );
        return $tom_som_dart_runtime_2.SomVersionException(message);
      },
    },
    getters: {
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_2.SomVersionException>(
            target,
            'SomVersionException',
          )
          .message,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_2.SomVersionException>(
              target,
              'SomVersionException',
            );
        return t.toString();
      },
    },
    constructorSignatures: {'': 'const SomVersionException(String message)'},
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {'message': 'String get message'},
  );
}

// =============================================================================
// SpecDocument Bridge
// =============================================================================

BridgedClass _createSpecDocumentBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_8.SpecDocument,
    name: 'SpecDocument',
    isAssignable: (v) => v is $tom_som_dart_runtime_8.SpecDocument,
    constructors: {
      '': (visitor, positional, named) {
        return $tom_som_dart_runtime_8.SpecDocument();
      },
    },
    getters: {
      'modelVersion': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
            target,
            'SpecDocument',
          )
          .modelVersion,
      'pathNormalizer': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
            target,
            'SpecDocument',
          )
          .pathNormalizer,
      'headlinePaths': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
            target,
            'SpecDocument',
          )
          .headlinePaths,
      'codeSpecPaths': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
            target,
            'SpecDocument',
          )
          .codeSpecPaths,
      'unitsPaths': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
            target,
            'SpecDocument',
          )
          .unitsPaths,
      'isEmpty': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
            target,
            'SpecDocument',
          )
          .isEmpty,
      'contentPaths': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
            target,
            'SpecDocument',
          )
          .contentPaths,
      'formPaths': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
            target,
            'SpecDocument',
          )
          .formPaths,
      'listPaths': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
            target,
            'SpecDocument',
          )
          .listPaths,
    },
    setters: {
      'modelVersion': (visitor, target, value) =>
          D4
              .validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
                target,
                'SpecDocument',
              )
              .modelVersion = D4.extractBridgedArgOrNull<String>(
            value,
            'modelVersion',
          ),
    },
    methods: {
      'installPathNormalizer': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'installPathNormalizer');
        if (positional.isEmpty) {
          throw ArgumentError(
            'installPathNormalizer: Missing required argument "normalizer" at position 0',
          );
        }
        final normalizerRaw = positional[0];
        t.installPathNormalizer(
          ((String p0) {
                return D4.callInterpreterCallback(visitor!, normalizerRaw, [p0])
                    as String;
              })
              as String Function(String),
        );
        return null;
      },
      'toMarkdown': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'toMarkdown');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'toMarkdown',
        );
        final rootType = D4.getOptionalNamedArg<String?>(named, 'rootType');
        return t.toMarkdown(model, rootType: rootType);
      },
      'toMarkdownWithMap': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'toMarkdownWithMap');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'toMarkdownWithMap',
        );
        final rootType = D4.getOptionalNamedArg<String?>(named, 'rootType');
        return t.toMarkdownWithMap(model, rootType: rootType);
      },
      'applyMarkdownResult': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'applyMarkdownResult');
        final result = D4
            .getRequiredArg<$tom_som_dart_runtime_10.SpecMarkdownResult>(
              positional,
              0,
              'result',
              'applyMarkdownResult',
            );
        final allowRejections = D4.getNamedArgWithDefault<bool>(
          named,
          'allowRejections',
          false,
        );
        t.applyMarkdownResult(result, allowRejections: allowRejections);
        return null;
      },
      'rootToExport': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'rootToExport');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'rootToExport',
        );
        final rootType = D4.getOptionalNamedArg<String?>(named, 'rootType');
        return t.rootToExport(model, rootType: rootType);
      },
      'content': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'content');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'content',
        );
        return t.content(path);
      },
      'hasContent': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'hasContent');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'hasContent',
        );
        return t.hasContent(path);
      },
      'setContent': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 2, 'setContent');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'setContent',
        );
        final value = D4.getRequiredArg<String>(
          positional,
          1,
          'value',
          'setContent',
        );
        t.setContent(path, value);
        return null;
      },
      'headline': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'headline');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'headline',
        );
        return t.headline(path);
      },
      'setHeadline': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 2, 'setHeadline');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'setHeadline',
        );
        final value = D4.getRequiredArg<String>(
          positional,
          1,
          'value',
          'setHeadline',
        );
        t.setHeadline(path, value);
        return null;
      },
      'codeSpec': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'codeSpec');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'codeSpec',
        );
        return t.codeSpec(path);
      },
      'setCodeSpec': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 2, 'setCodeSpec');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'setCodeSpec',
        );
        final value = D4.getRequiredArg<String>(
          positional,
          1,
          'value',
          'setCodeSpec',
        );
        t.setCodeSpec(path, value);
        return null;
      },
      'units': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'units');
        final path = D4.getRequiredArg<String>(positional, 0, 'path', 'units');
        return t.units(path);
      },
      'setUnits': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 2, 'setUnits');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'setUnits',
        );
        final value = D4.getRequiredArg<String>(
          positional,
          1,
          'value',
          'setUnits',
        );
        t.setUnits(path, value);
        return null;
      },
      'formField': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 2, 'formField');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'formField',
        );
        final field = D4.getRequiredArg<String>(
          positional,
          1,
          'field',
          'formField',
        );
        return t.formField(path, field);
      },
      'setFormField': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 3, 'setFormField');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'setFormField',
        );
        final field = D4.getRequiredArg<String>(
          positional,
          1,
          'field',
          'setFormField',
        );
        final value = D4.getRequiredArg<String>(
          positional,
          2,
          'value',
          'setFormField',
        );
        t.setFormField(path, field, value);
        return null;
      },
      'listItems': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'listItems');
        final listPath = D4.getRequiredArg<String>(
          positional,
          0,
          'listPath',
          'listItems',
        );
        return t.listItems(listPath);
      },
      'addListItem': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'addListItem');
        final listPath = D4.getRequiredArg<String>(
          positional,
          0,
          'listPath',
          'addListItem',
        );
        final sectionId = D4.getOptionalNamedArg<String?>(named, 'sectionId');
        return t.addListItem(listPath, sectionId: sectionId);
      },
      'itemSectionId': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'itemSectionId');
        final itemPath = D4.getRequiredArg<String>(
          positional,
          0,
          'itemPath',
          'itemSectionId',
        );
        return t.itemSectionId(itemPath);
      },
      'setItemSectionId': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 2, 'setItemSectionId');
        final itemPath = D4.getRequiredArg<String>(
          positional,
          0,
          'itemPath',
          'setItemSectionId',
        );
        final id = D4.getRequiredArg<String>(
          positional,
          1,
          'id',
          'setItemSectionId',
        );
        t.setItemSectionId(itemPath, id);
        return null;
      },
      'listItemSectionIds': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'listItemSectionIds');
        final listPath = D4.getRequiredArg<String>(
          positional,
          0,
          'listPath',
          'listItemSectionIds',
        );
        return t.listItemSectionIds(listPath);
      },
      'moveListItem': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 3, 'moveListItem');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'moveListItem',
        );
        final itemPath = D4.getRequiredArg<String>(
          positional,
          1,
          'itemPath',
          'moveListItem',
        );
        final toIndex = D4.getRequiredArg<int>(
          positional,
          2,
          'toIndex',
          'moveListItem',
        );
        final toList = D4.getOptionalNamedArg<String?>(named, 'toList');
        return t.moveListItem(model, itemPath, toIndex, toList: toList);
      },
      'removeListItem': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'removeListItem');
        final itemPath = D4.getRequiredArg<String>(
          positional,
          0,
          'itemPath',
          'removeListItem',
        );
        return t.removeListItem(itemPath);
      },
      'removeValuesUnder': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'removeValuesUnder');
        final prefix = D4.getRequiredArg<String>(
          positional,
          0,
          'prefix',
          'removeValuesUnder',
        );
        t.removeValuesUnder(prefix);
        return null;
      },
      'hasValuesUnder': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'hasValuesUnder');
        final prefix = D4.getRequiredArg<String>(
          positional,
          0,
          'prefix',
          'hasValuesUnder',
        );
        return t.hasValuesUnder(prefix);
      },
      'formFieldNames': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'formFieldNames');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'formFieldNames',
        );
        return t.formFieldNames(path);
      },
      'listItemCount': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'listItemCount');
        final listPath = D4.getRequiredArg<String>(
          positional,
          0,
          'listPath',
          'listItemCount',
        );
        return t.listItemCount(listPath);
      },
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        return t.toJson();
      },
      'loadJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'loadJson');
        final json = D4.getRequiredArg<Map>(positional, 0, 'json', 'loadJson');
        t.loadJson(json);
        return null;
      },
      'captureState': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        return t.captureState();
      },
      'restoreState': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocument>(
          target,
          'SpecDocument',
        );
        D4.requireMinArgs(positional, 1, 'restoreState');
        final state = D4
            .getRequiredArg<$tom_som_dart_runtime_8.SpecDocumentState>(
              positional,
              0,
              'state',
              'restoreState',
            );
        t.restoreState(state);
        return null;
      },
    },
    staticMethods: {
      'fromYaml': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'fromYaml');
        final yaml = D4.getRequiredArg<String>(
          positional,
          0,
          'yaml',
          'fromYaml',
        );
        final tree = D4.getRequiredArg<$tom_som_dart_runtime_19.SomMetaTree>(
          positional,
          1,
          'tree',
          'fromYaml',
        );
        return $tom_som_dart_runtime_8.SpecDocument.fromYaml(yaml, tree);
      },
      'fromFile': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'fromFile');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'fromFile',
        );
        final tree = D4.getRequiredArg<$tom_som_dart_runtime_19.SomMetaTree>(
          positional,
          1,
          'tree',
          'fromFile',
        );
        return $tom_som_dart_runtime_8.SpecDocument.fromFile(path, tree);
      },
      'assemble': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'assemble');
        if (positional.isEmpty) {
          throw ArgumentError(
            'assemble: Missing required argument "fragments" at position 0',
          );
        }
        final fragments = D4
            .coerceMap<String, $tom_som_dart_runtime_8.SpecDocument>(
              positional[0],
              'fragments',
            );
        return $tom_som_dart_runtime_8.SpecDocument.assemble(fragments);
      },
      'fromMarkdown': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'fromMarkdown');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'fromMarkdown',
        );
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          1,
          'model',
          'fromMarkdown',
        );
        return $tom_som_dart_runtime_8.SpecDocument.fromMarkdown(text, model);
      },
    },
    constructorSignatures: {'': 'SpecDocument()'},
    methodSignatures: {
      'installPathNormalizer':
          'void installPathNormalizer(String Function(String path) normalizer)',
      'toMarkdown': 'String toMarkdown(SpecModel model, {String? rootType})',
      'toMarkdownWithMap':
          'SpecMarkdownRendition toMarkdownWithMap(SpecModel model, {String? rootType})',
      'applyMarkdownResult':
          'void applyMarkdownResult(SpecMarkdownResult result, {bool allowRejections = false})',
      'rootToExport':
          'SpecRoot rootToExport(SpecModel model, {String? rootType})',
      'content': 'String? content(String path)',
      'hasContent': 'bool hasContent(String path)',
      'setContent': 'void setContent(String path, String value)',
      'headline': 'String? headline(String path)',
      'setHeadline': 'void setHeadline(String path, String value)',
      'codeSpec': 'String? codeSpec(String path)',
      'setCodeSpec': 'void setCodeSpec(String path, String value)',
      'units': 'String? units(String path)',
      'setUnits': 'void setUnits(String path, String value)',
      'formField': 'String? formField(String path, String field)',
      'setFormField':
          'void setFormField(String path, String field, String value)',
      'listItems': 'List<String> listItems(String listPath)',
      'addListItem': 'String addListItem(String listPath, {String? sectionId})',
      'itemSectionId': 'String? itemSectionId(String itemPath)',
      'setItemSectionId': 'void setItemSectionId(String itemPath, String id)',
      'listItemSectionIds': 'List<String> listItemSectionIds(String listPath)',
      'moveListItem':
          'SpecListItemMove moveListItem(SpecModel model, String itemPath, int toIndex, {String? toList})',
      'removeListItem': 'bool removeListItem(String itemPath)',
      'removeValuesUnder': 'void removeValuesUnder(String prefix)',
      'hasValuesUnder': 'bool hasValuesUnder(String prefix)',
      'formFieldNames': 'Iterable<String> formFieldNames(String path)',
      'listItemCount': 'int listItemCount(String listPath)',
      'toJson': 'Map<String, Object?> toJson()',
      'loadJson': 'void loadJson(Map json)',
      'captureState': 'SpecDocumentState captureState()',
      'restoreState': 'void restoreState(SpecDocumentState state)',
    },
    getterSignatures: {
      'modelVersion': 'String? get modelVersion',
      'pathNormalizer': 'String Function(String path)? get pathNormalizer',
      'headlinePaths': 'Iterable<String> get headlinePaths',
      'codeSpecPaths': 'Iterable<String> get codeSpecPaths',
      'unitsPaths': 'Iterable<String> get unitsPaths',
      'isEmpty': 'bool get isEmpty',
      'contentPaths': 'Iterable<String> get contentPaths',
      'formPaths': 'Iterable<String> get formPaths',
      'listPaths': 'Iterable<String> get listPaths',
    },
    setterSignatures: {'modelVersion': 'set modelVersion(dynamic value)'},
    staticMethodSignatures: {
      'fromYaml': 'SpecDocument fromYaml(String yaml, SomMetaTree tree)',
      'fromFile': 'SpecDocument fromFile(String path, SomMetaTree tree)',
      'assemble':
          'SpecDocumentAssembly assemble(Map<String, SpecDocument> fragments)',
      'fromMarkdown':
          'SpecMarkdownImport fromMarkdown(String text, SpecModel model)',
    },
  );
}

// =============================================================================
// SpecListItemMove Bridge
// =============================================================================

BridgedClass _createSpecListItemMoveBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_8.SpecListItemMove,
    name: 'SpecListItemMove',
    isAssignable: (v) => v is $tom_som_dart_runtime_8.SpecListItemMove,
    constructors: {
      '': (visitor, positional, named) {
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecListItemMove',
        );
        final renamed = named.containsKey('renamed') && named['renamed'] != null
            ? D4.coerceMap<String, String>(named['renamed'], 'renamed')
            : const <String, String>{};
        final pinnedIds =
            named.containsKey('pinnedIds') && named['pinnedIds'] != null
            ? D4.coerceMap<String, String>(named['pinnedIds'], 'pinnedIds')
            : const <String, String>{};
        return $tom_som_dart_runtime_8.SpecListItemMove(
          path: path,
          renamed: renamed,
          pinnedIds: pinnedIds,
        );
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_8.SpecListItemMove>(
            target,
            'SpecListItemMove',
          )
          .path,
      'renamed': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_8.SpecListItemMove>(
            target,
            'SpecListItemMove',
          )
          .renamed,
      'pinnedIds': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_8.SpecListItemMove>(
            target,
            'SpecListItemMove',
          )
          .pinnedIds,
    },
    constructorSignatures: {
      '': 'const SpecListItemMove({required String path, Map<String, String> renamed = const {}, Map<String, String> pinnedIds = const {}})',
    },
    getterSignatures: {
      'path': 'String get path',
      'renamed': 'Map<String, String> get renamed',
      'pinnedIds': 'Map<String, String> get pinnedIds',
    },
  );
}

// =============================================================================
// SpecDocumentState Bridge
// =============================================================================

BridgedClass _createSpecDocumentStateBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_8.SpecDocumentState,
    name: 'SpecDocumentState',
    isAssignable: (v) => v is $tom_som_dart_runtime_8.SpecDocumentState,
    constructors: {},
    getters: {
      'fingerprint': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_8.SpecDocumentState>(
            target,
            'SpecDocumentState',
          )
          .fingerprint,
    },
    methods: {
      'contentAt': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocumentState>(
          target,
          'SpecDocumentState',
        );
        D4.requireMinArgs(positional, 1, 'contentAt');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'contentAt',
        );
        return t.contentAt(path);
      },
      'formFieldAt': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_8.SpecDocumentState>(
          target,
          'SpecDocumentState',
        );
        D4.requireMinArgs(positional, 2, 'formFieldAt');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'formFieldAt',
        );
        final field = D4.getRequiredArg<String>(
          positional,
          1,
          'field',
          'formFieldAt',
        );
        return t.formFieldAt(path, field);
      },
    },
    methodSignatures: {
      'contentAt': 'String? contentAt(String path)',
      'formFieldAt': 'String? formFieldAt(String path, String field)',
    },
    getterSignatures: {'fingerprint': 'String get fingerprint'},
  );
}

// =============================================================================
// SpecAssemblyOverlap Bridge
// =============================================================================

BridgedClass _createSpecAssemblyOverlapBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_9.SpecAssemblyOverlap,
    name: 'SpecAssemblyOverlap',
    isAssignable: (v) => v is $tom_som_dart_runtime_9.SpecAssemblyOverlap,
    constructors: {
      '': (visitor, positional, named) {
        final store = D4.getRequiredNamedArg<String>(
          named,
          'store',
          'SpecAssemblyOverlap',
        );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecAssemblyOverlap',
        );
        if (!named.containsKey('fragments') || named['fragments'] == null) {
          throw ArgumentError(
            'SpecAssemblyOverlap: Missing required named argument "fragments"',
          );
        }
        final fragments = D4.coerceList<String>(
          named['fragments'],
          'fragments',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        return $tom_som_dart_runtime_9.SpecAssemblyOverlap(
          store: store,
          path: path,
          fragments: fragments,
          field: field,
        );
      },
    },
    getters: {
      'store': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_9.SpecAssemblyOverlap>(
            target,
            'SpecAssemblyOverlap',
          )
          .store,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_9.SpecAssemblyOverlap>(
            target,
            'SpecAssemblyOverlap',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_9.SpecAssemblyOverlap>(
            target,
            'SpecAssemblyOverlap',
          )
          .field,
      'fragments': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_9.SpecAssemblyOverlap>(
            target,
            'SpecAssemblyOverlap',
          )
          .fragments,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_9.SpecAssemblyOverlap>(
            target,
            'SpecAssemblyOverlap',
          )
          .message,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_9.SpecAssemblyOverlap>(
              target,
              'SpecAssemblyOverlap',
            );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SpecAssemblyOverlap({required String store, required String path, required List<String> fragments, String? field})',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'store': 'String get store',
      'path': 'String get path',
      'field': 'String? get field',
      'fragments': 'List<String> get fragments',
      'message': 'String get message',
    },
  );
}

// =============================================================================
// SpecDocumentAssembly Bridge
// =============================================================================

BridgedClass _createSpecDocumentAssemblyBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_9.SpecDocumentAssembly,
    name: 'SpecDocumentAssembly',
    isAssignable: (v) => v is $tom_som_dart_runtime_9.SpecDocumentAssembly,
    constructors: {
      '': (visitor, positional, named) {
        final document = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_8.SpecDocument?>(
              named,
              'document',
            );
        final overlaps =
            named.containsKey('overlaps') && named['overlaps'] != null
            ? D4.coerceList<$tom_som_dart_runtime_9.SpecAssemblyOverlap>(
                named['overlaps'],
                'overlaps',
              )
            : const <$tom_som_dart_runtime_9.SpecAssemblyOverlap>[];
        return $tom_som_dart_runtime_9.SpecDocumentAssembly(
          document: document,
          overlaps: overlaps,
        );
      },
    },
    getters: {
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_9.SpecDocumentAssembly>(
            target,
            'SpecDocumentAssembly',
          )
          .document,
      'overlaps': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_9.SpecDocumentAssembly>(
            target,
            'SpecDocumentAssembly',
          )
          .overlaps,
      'ok': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_9.SpecDocumentAssembly>(
            target,
            'SpecDocumentAssembly',
          )
          .ok,
    },
    constructorSignatures: {
      '': 'const SpecDocumentAssembly({SpecDocument? document, List<SpecAssemblyOverlap> overlaps = const []})',
    },
    getterSignatures: {
      'document': 'SpecDocument? get document',
      'overlaps': 'List<SpecAssemblyOverlap> get overlaps',
      'ok': 'bool get ok',
    },
  );
}

// =============================================================================
// SpecMarkdownRejection Bridge
// =============================================================================

BridgedClass _createSpecMarkdownRejectionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_10.SpecMarkdownRejection,
    name: 'SpecMarkdownRejection',
    isAssignable: (v) => v is $tom_som_dart_runtime_10.SpecMarkdownRejection,
    constructors: {
      '': (visitor, positional, named) {
        final line = D4.getRequiredNamedArg<int>(
          named,
          'line',
          'SpecMarkdownRejection',
        );
        final reason = D4
            .getRequiredNamedArg<
              $tom_som_dart_runtime_10.SpecMarkdownRejectReason
            >(named, 'reason', 'SpecMarkdownRejection');
        final message = D4.getRequiredNamedArg<String>(
          named,
          'message',
          'SpecMarkdownRejection',
        );
        final anchor = D4.getOptionalNamedArg<String?>(named, 'anchor');
        return $tom_som_dart_runtime_10.SpecMarkdownRejection(
          line: line,
          reason: reason,
          message: message,
          anchor: anchor,
        );
      },
    },
    getters: {
      'line': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownRejection>(
            target,
            'SpecMarkdownRejection',
          )
          .line,
      'reason': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownRejection>(
            target,
            'SpecMarkdownRejection',
          )
          .reason,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownRejection>(
            target,
            'SpecMarkdownRejection',
          )
          .message,
      'anchor': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownRejection>(
            target,
            'SpecMarkdownRejection',
          )
          .anchor,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownRejection>(
              target,
              'SpecMarkdownRejection',
            );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'SpecMarkdownRejection({required int line, required SpecMarkdownRejectReason reason, required String message, String? anchor})',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'line': 'int get line',
      'reason': 'SpecMarkdownRejectReason get reason',
      'message': 'String get message',
      'anchor': 'String? get anchor',
    },
  );
}

// =============================================================================
// SpecMarkdownResult Bridge
// =============================================================================

BridgedClass _createSpecMarkdownResultBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_10.SpecMarkdownResult,
    name: 'SpecMarkdownResult',
    isAssignable: (v) => v is $tom_som_dart_runtime_10.SpecMarkdownResult,
    constructors: {
      '': (visitor, positional, named) {
        if (!named.containsKey('content') || named['content'] == null) {
          throw ArgumentError(
            'SpecMarkdownResult: Missing required named argument "content"',
          );
        }
        final content = D4.coerceMap<String, String>(
          named['content'],
          'content',
        );
        if (!named.containsKey('forms') || named['forms'] == null) {
          throw ArgumentError(
            'SpecMarkdownResult: Missing required named argument "forms"',
          );
        }
        final forms = D4.coerceMap<String, Map<String, String>>(
          named['forms'],
          'forms',
        );
        if (!named.containsKey('lists') || named['lists'] == null) {
          throw ArgumentError(
            'SpecMarkdownResult: Missing required named argument "lists"',
          );
        }
        final lists = D4.coerceMap<String, Map<String, Object?>>(
          named['lists'],
          'lists',
        );
        if (!named.containsKey('rejections') || named['rejections'] == null) {
          throw ArgumentError(
            'SpecMarkdownResult: Missing required named argument "rejections"',
          );
        }
        final rejections = D4
            .coerceList<$tom_som_dart_runtime_10.SpecMarkdownRejection>(
              named['rejections'],
              'rejections',
            );
        if (!named.containsKey('rootPrefixes') ||
            named['rootPrefixes'] == null) {
          throw ArgumentError(
            'SpecMarkdownResult: Missing required named argument "rootPrefixes"',
          );
        }
        final rootPrefixes = D4.coerceSet<String>(
          named['rootPrefixes'],
          'rootPrefixes',
        );
        final headlines =
            named.containsKey('headlines') && named['headlines'] != null
            ? D4.coerceMap<String, String>(named['headlines'], 'headlines')
            : const <String, String>{};
        final codeSpecs =
            named.containsKey('codeSpecs') && named['codeSpecs'] != null
            ? D4.coerceMap<String, String>(named['codeSpecs'], 'codeSpecs')
            : const <String, String>{};
        final units = named.containsKey('units') && named['units'] != null
            ? D4.coerceMap<String, String>(named['units'], 'units')
            : const <String, String>{};
        final keptContent =
            named.containsKey('keptContent') && named['keptContent'] != null
            ? D4.coerceMap<String, String>(named['keptContent'], 'keptContent')
            : const <String, String>{};
        final readableHeader = D4.getOptionalNamedArg<String?>(
          named,
          'readableHeader',
        );
        return $tom_som_dart_runtime_10.SpecMarkdownResult(
          content: content,
          forms: forms,
          lists: lists,
          rejections: rejections,
          rootPrefixes: rootPrefixes,
          headlines: headlines,
          codeSpecs: codeSpecs,
          units: units,
          keptContent: keptContent,
          readableHeader: readableHeader,
        );
      },
    },
    getters: {
      'readableHeader': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownResult>(
            target,
            'SpecMarkdownResult',
          )
          .readableHeader,
      'content': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownResult>(
            target,
            'SpecMarkdownResult',
          )
          .content,
      'keptContent': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownResult>(
            target,
            'SpecMarkdownResult',
          )
          .keptContent,
      'forms': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownResult>(
            target,
            'SpecMarkdownResult',
          )
          .forms,
      'lists': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownResult>(
            target,
            'SpecMarkdownResult',
          )
          .lists,
      'headlines': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownResult>(
            target,
            'SpecMarkdownResult',
          )
          .headlines,
      'codeSpecs': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownResult>(
            target,
            'SpecMarkdownResult',
          )
          .codeSpecs,
      'units': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownResult>(
            target,
            'SpecMarkdownResult',
          )
          .units,
      'rejections': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownResult>(
            target,
            'SpecMarkdownResult',
          )
          .rejections,
      'rootPrefixes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownResult>(
            target,
            'SpecMarkdownResult',
          )
          .rootPrefixes,
      'isClean': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownResult>(
            target,
            'SpecMarkdownResult',
          )
          .isClean,
      'appliedCount': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownResult>(
            target,
            'SpecMarkdownResult',
          )
          .appliedCount,
    },
    constructorSignatures: {
      '': 'SpecMarkdownResult({required Map<String, String> content, required Map<String, Map<String, String>> forms, required Map<String, Map<String, Object?>> lists, required List<SpecMarkdownRejection> rejections, required Set<String> rootPrefixes, Map<String, String> headlines = const {}, Map<String, String> codeSpecs = const {}, Map<String, String> units = const {}, Map<String, String> keptContent = const {}, String? readableHeader})',
    },
    getterSignatures: {
      'readableHeader': 'String? get readableHeader',
      'content': 'Map<String, String> get content',
      'keptContent': 'Map<String, String> get keptContent',
      'forms': 'Map<String, Map<String, String>> get forms',
      'lists': 'Map<String, Map<String, Object?>> get lists',
      'headlines': 'Map<String, String> get headlines',
      'codeSpecs': 'Map<String, String> get codeSpecs',
      'units': 'Map<String, String> get units',
      'rejections': 'List<SpecMarkdownRejection> get rejections',
      'rootPrefixes': 'Set<String> get rootPrefixes',
      'isClean': 'bool get isClean',
      'appliedCount': 'int get appliedCount',
    },
  );
}

// =============================================================================
// SpecMarkdownImport Bridge
// =============================================================================

BridgedClass _createSpecMarkdownImportBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_10.SpecMarkdownImport,
    name: 'SpecMarkdownImport',
    isAssignable: (v) => v is $tom_som_dart_runtime_10.SpecMarkdownImport,
    constructors: {
      '': (visitor, positional, named) {
        final document = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_8.SpecDocument>(
              named,
              'document',
              'SpecMarkdownImport',
            );
        final result = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_10.SpecMarkdownResult>(
              named,
              'result',
              'SpecMarkdownImport',
            );
        return $tom_som_dart_runtime_10.SpecMarkdownImport(
          document: document,
          result: result,
        );
      },
    },
    getters: {
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownImport>(
            target,
            'SpecMarkdownImport',
          )
          .document,
      'result': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownImport>(
            target,
            'SpecMarkdownImport',
          )
          .result,
      'rejections': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownImport>(
            target,
            'SpecMarkdownImport',
          )
          .rejections,
    },
    constructorSignatures: {
      '': 'SpecMarkdownImport({required SpecDocument document, required SpecMarkdownResult result})',
    },
    getterSignatures: {
      'document': 'SpecDocument get document',
      'result': 'SpecMarkdownResult get result',
      'rejections': 'List<SpecMarkdownRejection> get rejections',
    },
  );
}

// =============================================================================
// SpecDocumentMarkdown Bridge
// =============================================================================

BridgedClass _createSpecDocumentMarkdownBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_10.SpecDocumentMarkdown,
    name: 'SpecDocumentMarkdown',
    isAssignable: (v) => v is $tom_som_dart_runtime_10.SpecDocumentMarkdown,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecDocumentMarkdown');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'SpecDocumentMarkdown',
        );
        final document = D4
            .getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
              positional,
              1,
              'document',
              'SpecDocumentMarkdown',
            );
        final fileStem = D4.getOptionalNamedArg<String?>(named, 'fileStem');
        final documentFiles =
            named.containsKey('documentFiles') && named['documentFiles'] != null
            ? D4.coerceMap<String, String>(
                named['documentFiles'],
                'documentFiles',
              )
            : const <String, String>{};
        final headingDivs = D4.getNamedArgWithDefault<bool>(
          named,
          'headingDivs',
          false,
        );
        final readableHeader = D4.getOptionalNamedArg<String?>(
          named,
          'readableHeader',
        );
        final linkedMarkers = D4.getNamedArgWithDefault<bool>(
          named,
          'linkedMarkers',
          true,
        );
        final generatedParts = D4.getNamedArgWithDefault<bool>(
          named,
          'generatedParts',
          true,
        );
        final linkTargets = D4.coerceMapOrNull<String, Set<String>>(
          named['linkTargets'],
          'linkTargets',
        );
        return $tom_som_dart_runtime_10.SpecDocumentMarkdown(
          model,
          document,
          fileStem: fileStem,
          documentFiles: documentFiles,
          headingDivs: headingDivs,
          readableHeader: readableHeader,
          linkedMarkers: linkedMarkers,
          generatedParts: generatedParts,
          linkTargets: linkTargets,
        );
      },
    },
    getters: {
      'linkTargets': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecDocumentMarkdown>(
            target,
            'SpecDocumentMarkdown',
          )
          .linkTargets,
      'generatedParts': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecDocumentMarkdown>(
            target,
            'SpecDocumentMarkdown',
          )
          .generatedParts,
      'linkedMarkers': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecDocumentMarkdown>(
            target,
            'SpecDocumentMarkdown',
          )
          .linkedMarkers,
      'headingDivs': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecDocumentMarkdown>(
            target,
            'SpecDocumentMarkdown',
          )
          .headingDivs,
      'readableHeader': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecDocumentMarkdown>(
            target,
            'SpecDocumentMarkdown',
          )
          .readableHeader,
      'fileStem': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecDocumentMarkdown>(
            target,
            'SpecDocumentMarkdown',
          )
          .fileStem,
      'documentFiles': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecDocumentMarkdown>(
            target,
            'SpecDocumentMarkdown',
          )
          .documentFiles,
      'model': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecDocumentMarkdown>(
            target,
            'SpecDocumentMarkdown',
          )
          .model,
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecDocumentMarkdown>(
            target,
            'SpecDocumentMarkdown',
          )
          .document,
    },
    methods: {
      'exportRoot': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_10.SpecDocumentMarkdown>(
              target,
              'SpecDocumentMarkdown',
            );
        D4.requireMinArgs(positional, 1, 'exportRoot');
        final root = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecRoot>(
          positional,
          0,
          'root',
          'exportRoot',
        );
        return t.exportRoot(root);
      },
      'exportRootWithMap': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_10.SpecDocumentMarkdown>(
              target,
              'SpecDocumentMarkdown',
            );
        D4.requireMinArgs(positional, 1, 'exportRootWithMap');
        final root = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecRoot>(
          positional,
          0,
          'root',
          'exportRootWithMap',
        );
        return t.exportRootWithMap(root);
      },
      'parse': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_10.SpecDocumentMarkdown>(
              target,
              'SpecDocumentMarkdown',
            );
        D4.requireMinArgs(positional, 1, 'parse');
        final text = D4.getRequiredArg<String>(positional, 0, 'text', 'parse');
        return t.parse(text);
      },
    },
    staticGetters: {
      'layoutTableHeader': (visitor) =>
          $tom_som_dart_runtime_10.SpecDocumentMarkdown.layoutTableHeader,
      'headingDivStyleStart': (visitor) =>
          $tom_som_dart_runtime_10.SpecDocumentMarkdown.headingDivStyleStart,
      'headingDivLine': (visitor) =>
          $tom_som_dart_runtime_10.SpecDocumentMarkdown.headingDivLine,
      'appendixMarker': (visitor) =>
          $tom_som_dart_runtime_10.SpecDocumentMarkdown.appendixMarker,
      'readableComment': (visitor) =>
          $tom_som_dart_runtime_10.SpecDocumentMarkdown.readableComment,
      'headingLine': (visitor) =>
          $tom_som_dart_runtime_10.SpecDocumentMarkdown.headingLine,
      'headlineComment': (visitor) =>
          $tom_som_dart_runtime_10.SpecDocumentMarkdown.headlineComment,
      'docspecComment': (visitor) =>
          $tom_som_dart_runtime_10.SpecDocumentMarkdown.docspecComment,
    },
    staticMethods: {
      'titleCase': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'titleCase');
        final name = D4.getRequiredArg<String>(
          positional,
          0,
          'name',
          'titleCase',
        );
        return $tom_som_dart_runtime_10.SpecDocumentMarkdown.titleCase(name);
      },
      'kebabCase': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'kebabCase');
        final title = D4.getRequiredArg<String>(
          positional,
          0,
          'title',
          'kebabCase',
        );
        return $tom_som_dart_runtime_10.SpecDocumentMarkdown.kebabCase(title);
      },
      'itemTitleStem': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'itemTitleStem');
        final elementClassName = D4.getRequiredArg<String>(
          positional,
          0,
          'elementClassName',
          'itemTitleStem',
        );
        return $tom_som_dart_runtime_10.SpecDocumentMarkdown.itemTitleStem(
          elementClassName,
        );
      },
      'formLabel': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'formLabel');
        final fieldName = D4.getRequiredArg<String>(
          positional,
          0,
          'fieldName',
          'formLabel',
        );
        return $tom_som_dart_runtime_10.SpecDocumentMarkdown.formLabel(
          fieldName,
        );
      },
      'wrappedParagraphJoined': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'wrappedParagraphJoined');
        final value = D4.getRequiredArg<String>(
          positional,
          0,
          'value',
          'wrappedParagraphJoined',
        );
        return $tom_som_dart_runtime_10
            .SpecDocumentMarkdown.wrappedParagraphJoined(value);
      },
      'headingDivIndent': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'headingDivIndent');
        final depth = D4.getRequiredArg<int>(
          positional,
          0,
          'depth',
          'headingDivIndent',
        );
        return $tom_som_dart_runtime_10.SpecDocumentMarkdown.headingDivIndent(
          depth,
        );
      },
      'headingDiv': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'headingDiv');
        final line = D4.getRequiredArg<String>(
          positional,
          0,
          'line',
          'headingDiv',
        );
        return $tom_som_dart_runtime_10.SpecDocumentMarkdown.headingDiv(line);
      },
      'itemStemOf': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'itemStemOf');
        final node = D4.getRequiredArg<$tom_som_dart_runtime_19.SomMetaNode>(
          positional,
          0,
          'node',
          'itemStemOf',
        );
        return $tom_som_dart_runtime_10.SpecDocumentMarkdown.itemStemOf(node);
      },
      'codeSpecOf': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'codeSpecOf');
        final region = D4.getRequiredArg<String>(
          positional,
          0,
          'region',
          'codeSpecOf',
        );
        return $tom_som_dart_runtime_10.SpecDocumentMarkdown.codeSpecOf(region);
      },
      'unitsOf': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'unitsOf');
        final region = D4.getRequiredArg<String>(
          positional,
          0,
          'region',
          'unitsOf',
        );
        return $tom_som_dart_runtime_10.SpecDocumentMarkdown.unitsOf(region);
      },
    },
    constructorSignatures: {
      '': 'SpecDocumentMarkdown(SpecModel model, SpecDocument document, {String? fileStem, Map<String, String> documentFiles = const {}, bool headingDivs = false, String? readableHeader, bool linkedMarkers = true, bool generatedParts = true, Map<String, Set<String>>? linkTargets})',
    },
    methodSignatures: {
      'exportRoot': 'String exportRoot(SpecRoot root)',
      'exportRootWithMap':
          'SpecMarkdownRendition exportRootWithMap(SpecRoot root)',
      'parse': 'SpecMarkdownResult parse(String text)',
    },
    getterSignatures: {
      'linkTargets': 'Map<String, Set<String>>? get linkTargets',
      'generatedParts': 'bool get generatedParts',
      'linkedMarkers': 'bool get linkedMarkers',
      'headingDivs': 'bool get headingDivs',
      'readableHeader': 'String? get readableHeader',
      'fileStem': 'String? get fileStem',
      'documentFiles': 'Map<String, String> get documentFiles',
      'model': 'SpecModel get model',
      'document': 'SpecDocument get document',
    },
    staticMethodSignatures: {
      'titleCase': 'String titleCase(String name)',
      'kebabCase': 'String kebabCase(String title)',
      'itemTitleStem': 'String itemTitleStem(String elementClassName)',
      'formLabel': 'String formLabel(String fieldName)',
      'wrappedParagraphJoined': 'String? wrappedParagraphJoined(String value)',
      'headingDivIndent': 'String headingDivIndent(int depth)',
      'headingDiv': '(int, String)? headingDiv(String line)',
      'itemStemOf': 'String itemStemOf(SomMetaNode node)',
      'codeSpecOf': 'String codeSpecOf(String region)',
      'unitsOf': 'String unitsOf(String region)',
    },
    staticGetterSignatures: {
      'layoutTableHeader': 'RegExp get layoutTableHeader',
      'headingDivStyleStart': 'String get headingDivStyleStart',
      'headingDivLine': 'RegExp get headingDivLine',
      'appendixMarker': 'String get appendixMarker',
      'readableComment': 'RegExp get readableComment',
      'headingLine': 'RegExp get headingLine',
      'headlineComment': 'RegExp get headlineComment',
      'docspecComment': 'RegExp get docspecComment',
    },
  );
}

// =============================================================================
// MarkdownFenceTracker Bridge
// =============================================================================

BridgedClass _createMarkdownFenceTrackerBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_10.MarkdownFenceTracker,
    name: 'MarkdownFenceTracker',
    isAssignable: (v) => v is $tom_som_dart_runtime_10.MarkdownFenceTracker,
    constructors: {
      '': (visitor, positional, named) {
        return $tom_som_dart_runtime_10.MarkdownFenceTracker();
      },
    },
    getters: {
      'inFence': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.MarkdownFenceTracker>(
            target,
            'MarkdownFenceTracker',
          )
          .inFence,
    },
    methods: {
      'feed': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_10.MarkdownFenceTracker>(
              target,
              'MarkdownFenceTracker',
            );
        D4.requireMinArgs(positional, 1, 'feed');
        final line = D4.getRequiredArg<String>(positional, 0, 'line', 'feed');
        t.feed(line);
        return null;
      },
    },
    constructorSignatures: {'': 'MarkdownFenceTracker()'},
    methodSignatures: {'feed': 'void feed(String line)'},
    getterSignatures: {'inFence': 'bool get inFence'},
  );
}

// =============================================================================
// SpecMarkdownRendition Bridge
// =============================================================================

BridgedClass _createSpecMarkdownRenditionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_10.SpecMarkdownRendition,
    name: 'SpecMarkdownRendition',
    isAssignable: (v) => v is $tom_som_dart_runtime_10.SpecMarkdownRendition,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecMarkdownRendition');
        final markdown = D4.getRequiredArg<String>(
          positional,
          0,
          'markdown',
          'SpecMarkdownRendition',
        );
        if (positional.length <= 1) {
          throw ArgumentError(
            'SpecMarkdownRendition: Missing required argument "headingPaths" at position 1',
          );
        }
        final headingPaths = D4.coerceMap<int, String>(
          positional[1],
          'headingPaths',
        );
        return $tom_som_dart_runtime_10.SpecMarkdownRendition(
          markdown,
          headingPaths,
        );
      },
    },
    getters: {
      'markdown': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownRendition>(
            target,
            'SpecMarkdownRendition',
          )
          .markdown,
      'headingPaths': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownRendition>(
            target,
            'SpecMarkdownRendition',
          )
          .headingPaths,
    },
    methods: {
      'pathAtLine': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_10.SpecMarkdownRendition>(
              target,
              'SpecMarkdownRendition',
            );
        D4.requireMinArgs(positional, 1, 'pathAtLine');
        final line = D4.getRequiredArg<int>(
          positional,
          0,
          'line',
          'pathAtLine',
        );
        return t.pathAtLine(line);
      },
    },
    constructorSignatures: {
      '': 'const SpecMarkdownRendition(String markdown, Map<int, String> headingPaths)',
    },
    methodSignatures: {'pathAtLine': 'String? pathAtLine(int line)'},
    getterSignatures: {
      'markdown': 'String get markdown',
      'headingPaths': 'Map<int, String> get headingPaths',
    },
  );
}

// =============================================================================
// SpecSetRenditionMember Bridge
// =============================================================================

BridgedClass _createSpecSetRenditionMemberBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_12.SpecSetRenditionMember,
    name: 'SpecSetRenditionMember',
    isAssignable: (v) => v is $tom_som_dart_runtime_12.SpecSetRenditionMember,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 3, 'SpecSetRenditionMember');
        final file = D4.getRequiredArg<String>(
          positional,
          0,
          'file',
          'SpecSetRenditionMember',
        );
        final document = D4
            .getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
              positional,
              1,
              'document',
              'SpecSetRenditionMember',
            );
        final root = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecRoot>(
          positional,
          2,
          'root',
          'SpecSetRenditionMember',
        );
        return $tom_som_dart_runtime_12.SpecSetRenditionMember(
          file,
          document,
          root,
        );
      },
    },
    getters: {
      'file': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_12.SpecSetRenditionMember>(
            target,
            'SpecSetRenditionMember',
          )
          .file,
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_12.SpecSetRenditionMember>(
            target,
            'SpecSetRenditionMember',
          )
          .document,
      'root': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_12.SpecSetRenditionMember>(
            target,
            'SpecSetRenditionMember',
          )
          .root,
    },
    constructorSignatures: {
      '': 'const SpecSetRenditionMember(String file, SpecDocument document, SpecRoot root)',
    },
    getterSignatures: {
      'file': 'String get file',
      'document': 'SpecDocument get document',
      'root': 'SpecRoot get root',
    },
  );
}

// =============================================================================
// SpecDocumentSetError Bridge
// =============================================================================

BridgedClass _createSpecDocumentSetErrorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_11.SpecDocumentSetError,
    name: 'SpecDocumentSetError',
    isAssignable: (v) => v is $tom_som_dart_runtime_11.SpecDocumentSetError,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 3, 'SpecDocumentSetError');
        final refusal = D4
            .getRequiredArg<$tom_som_dart_runtime_11.SpecDocumentSetRefusal>(
              positional,
              0,
              'refusal',
              'SpecDocumentSetError',
            );
        if (positional.length <= 1) {
          throw ArgumentError(
            'SpecDocumentSetError: Missing required argument "documents" at position 1',
          );
        }
        final documents = D4.coerceList<String>(positional[1], 'documents');
        final message = D4.getRequiredArg<String>(
          positional,
          2,
          'message',
          'SpecDocumentSetError',
        );
        final className = D4.getOptionalNamedArg<String?>(named, 'className');
        return $tom_som_dart_runtime_11.SpecDocumentSetError(
          refusal,
          documents,
          message,
          className: className,
        );
      },
    },
    getters: {
      'refusal': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecDocumentSetError>(
            target,
            'SpecDocumentSetError',
          )
          .refusal,
      'documents': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecDocumentSetError>(
            target,
            'SpecDocumentSetError',
          )
          .documents,
      'className': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecDocumentSetError>(
            target,
            'SpecDocumentSetError',
          )
          .className,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecDocumentSetError>(
            target,
            'SpecDocumentSetError',
          )
          .message,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_11.SpecDocumentSetError>(
              target,
              'SpecDocumentSetError',
            );
        return t.toJson();
      },
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_11.SpecDocumentSetError>(
              target,
              'SpecDocumentSetError',
            );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SpecDocumentSetError(SpecDocumentSetRefusal refusal, List<String> documents, String message, {String? className})',
    },
    methodSignatures: {
      'toJson': 'Map<String, Object?> toJson()',
      'toString': 'String toString()',
    },
    getterSignatures: {
      'refusal': 'SpecDocumentSetRefusal get refusal',
      'documents': 'List<String> get documents',
      'className': 'String? get className',
      'message': 'String get message',
    },
  );
}

// =============================================================================
// SpecSyncPair Bridge
// =============================================================================

BridgedClass _createSpecSyncPairBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_11.SpecSyncPair,
    name: 'SpecSyncPair',
    isAssignable: (v) => v is $tom_som_dart_runtime_11.SpecSyncPair,
    constructors: {
      '': (visitor, positional, named) {
        final className = D4.getRequiredNamedArg<String>(
          named,
          'className',
          'SpecSyncPair',
        );
        final sectionId = D4.getRequiredNamedArg<String>(
          named,
          'sectionId',
          'SpecSyncPair',
        );
        final blueprintAnchor = D4.getRequiredNamedArg<String>(
          named,
          'blueprintAnchor',
          'SpecSyncPair',
        );
        final detailAnchor = D4.getRequiredNamedArg<String>(
          named,
          'detailAnchor',
          'SpecSyncPair',
        );
        final detailRoot = D4.getRequiredNamedArg<String>(
          named,
          'detailRoot',
          'SpecSyncPair',
        );
        final sync = D4.getOptionalNamedArg<$tom_som_dart_runtime_22.SpecSync?>(
          named,
          'sync',
        );
        return $tom_som_dart_runtime_11.SpecSyncPair(
          className: className,
          sectionId: sectionId,
          blueprintAnchor: blueprintAnchor,
          detailAnchor: detailAnchor,
          detailRoot: detailRoot,
          sync: sync,
        );
      },
    },
    getters: {
      'className': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncPair>(
            target,
            'SpecSyncPair',
          )
          .className,
      'sectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncPair>(
            target,
            'SpecSyncPair',
          )
          .sectionId,
      'blueprintAnchor': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncPair>(
            target,
            'SpecSyncPair',
          )
          .blueprintAnchor,
      'detailAnchor': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncPair>(
            target,
            'SpecSyncPair',
          )
          .detailAnchor,
      'detailRoot': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncPair>(
            target,
            'SpecSyncPair',
          )
          .detailRoot,
      'sync': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncPair>(
            target,
            'SpecSyncPair',
          )
          .sync,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecSyncPair>(
          target,
          'SpecSyncPair',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecSyncPair({required String className, required String sectionId, required String blueprintAnchor, required String detailAnchor, required String detailRoot, SpecSync? sync})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'className': 'String get className',
      'sectionId': 'String get sectionId',
      'blueprintAnchor': 'String get blueprintAnchor',
      'detailAnchor': 'String get detailAnchor',
      'detailRoot': 'String get detailRoot',
      'sync': 'SpecSync? get sync',
    },
  );
}

// =============================================================================
// SpecDocumentSet Bridge
// =============================================================================

BridgedClass _createSpecDocumentSetBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_11.SpecDocumentSet,
    name: 'SpecDocumentSet',
    isAssignable: (v) => v is $tom_som_dart_runtime_11.SpecDocumentSet,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecDocumentSet');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'SpecDocumentSet',
        );
        if (positional.length <= 1) {
          throw ArgumentError(
            'SpecDocumentSet: Missing required argument "documents" at position 1',
          );
        }
        final documents = D4
            .coerceMap<String, $tom_som_dart_runtime_8.SpecDocument>(
              positional[1],
              'documents',
            );
        return $tom_som_dart_runtime_11.SpecDocumentSet(model, documents);
      },
    },
    getters: {
      'model': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecDocumentSet>(
            target,
            'SpecDocumentSet',
          )
          .model,
      'refl': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecDocumentSet>(
            target,
            'SpecDocumentSet',
          )
          .refl,
      'blueprintRoot': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecDocumentSet>(
            target,
            'SpecDocumentSet',
          )
          .blueprintRoot,
      'blueprint': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecDocumentSet>(
            target,
            'SpecDocumentSet',
          )
          .blueprint,
      'roots': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecDocumentSet>(
            target,
            'SpecDocumentSet',
          )
          .roots,
      'names': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecDocumentSet>(
            target,
            'SpecDocumentSet',
          )
          .names,
      'missingRoots': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecDocumentSet>(
            target,
            'SpecDocumentSet',
          )
          .missingRoots,
      'pairs': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecDocumentSet>(
            target,
            'SpecDocumentSet',
          )
          .pairs,
    },
    methods: {
      'document': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecDocumentSet>(
          target,
          'SpecDocumentSet',
        );
        D4.requireMinArgs(positional, 1, 'document');
        final rootType = D4.getRequiredArg<String>(
          positional,
          0,
          'rootType',
          'document',
        );
        return t.document(rootType);
      },
      'nameOf': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecDocumentSet>(
          target,
          'SpecDocumentSet',
        );
        D4.requireMinArgs(positional, 1, 'nameOf');
        final rootType = D4.getRequiredArg<String>(
          positional,
          0,
          'rootType',
          'nameOf',
        );
        return t.nameOf(rootType);
      },
      'put': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecDocumentSet>(
          target,
          'SpecDocumentSet',
        );
        D4.requireMinArgs(positional, 2, 'put');
        final name = D4.getRequiredArg<String>(positional, 0, 'name', 'put');
        final document = D4
            .getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
              positional,
              1,
              'document',
              'put',
            );
        t.put(name, document);
        return null;
      },
      'rootOf': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecDocumentSet>(
          target,
          'SpecDocumentSet',
        );
        D4.requireMinArgs(positional, 1, 'rootOf');
        final name = D4.getRequiredArg<String>(positional, 0, 'name', 'rootOf');
        return t.rootOf(name);
      },
      '[]': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecDocumentSet>(
          target,
          'SpecDocumentSet',
        );
        final index = D4.getRequiredArg<String>(
          positional,
          0,
          'index',
          'operator[]',
        );
        return t[index];
      },
    },
    staticMethods: {
      'load': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'load');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'load',
        );
        if (positional.length <= 1) {
          throw ArgumentError(
            'load: Missing required argument "files" at position 1',
          );
        }
        final files = D4.coerceList<String>(positional[1], 'files');
        return $tom_som_dart_runtime_11.SpecDocumentSet.load(model, files);
      },
      'fromFragments': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'fromFragments');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'fromFragments',
        );
        if (positional.length <= 1) {
          throw ArgumentError(
            'fromFragments: Missing required argument "fragments" at position 1',
          );
        }
        final fragments = D4
            .coerceMap<String, $tom_som_dart_runtime_8.SpecDocument>(
              positional[1],
              'fragments',
            );
        return $tom_som_dart_runtime_11.SpecDocumentSet.fromFragments(
          model,
          fragments,
        );
      },
    },
    constructorSignatures: {
      '': 'SpecDocumentSet(SpecModel model, Map<String, SpecDocument> documents)',
    },
    methodSignatures: {
      'document': 'SpecDocument? document(String rootType)',
      'nameOf': 'String? nameOf(String rootType)',
      'put': 'void put(String name, SpecDocument document)',
      'rootOf': 'String? rootOf(String name)',
    },
    getterSignatures: {
      'model': 'SpecModel get model',
      'refl': 'SpecReflection get refl',
      'blueprintRoot': 'String? get blueprintRoot',
      'blueprint': 'SpecDocument? get blueprint',
      'roots': 'Iterable<String> get roots',
      'names': 'List<String> get names',
      'missingRoots': 'List<String> get missingRoots',
      'pairs': 'List<SpecSyncPair> get pairs',
    },
    staticMethodSignatures: {
      'load': 'SpecDocumentSet load(SpecModel model, Iterable<String> files)',
      'fromFragments':
          'SpecDocumentSet fromFragments(SpecModel model, Map<String, SpecDocument> fragments)',
    },
  );
}

// =============================================================================
// SpecSyncPlace Bridge
// =============================================================================

BridgedClass _createSpecSyncPlaceBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_11.SpecSyncPlace,
    name: 'SpecSyncPlace',
    isAssignable: (v) => v is $tom_som_dart_runtime_11.SpecSyncPlace,
    constructors: {
      '': (visitor, positional, named) {
        final document = D4.getRequiredNamedArg<String?>(
          named,
          'document',
          'SpecSyncPlace',
        );
        final root = D4.getRequiredNamedArg<String>(
          named,
          'root',
          'SpecSyncPlace',
        );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecSyncPlace',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final value = D4.getOptionalNamedArg<String?>(named, 'value');
        final pendingMarks = D4.getNamedArgWithDefault<bool>(
          named,
          'pendingMarks',
          false,
        );
        return $tom_som_dart_runtime_11.SpecSyncPlace(
          document: document,
          root: root,
          path: path,
          field: field,
          value: value,
          pendingMarks: pendingMarks,
        );
      },
    },
    getters: {
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncPlace>(
            target,
            'SpecSyncPlace',
          )
          .document,
      'root': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncPlace>(
            target,
            'SpecSyncPlace',
          )
          .root,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncPlace>(
            target,
            'SpecSyncPlace',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncPlace>(
            target,
            'SpecSyncPlace',
          )
          .field,
      'value': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncPlace>(
            target,
            'SpecSyncPlace',
          )
          .value,
      'pendingMarks': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncPlace>(
            target,
            'SpecSyncPlace',
          )
          .pendingMarks,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecSyncPlace>(
          target,
          'SpecSyncPlace',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecSyncPlace({required String? document, required String root, required String path, String? field, String? value, bool pendingMarks = false})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'document': 'String? get document',
      'root': 'String get root',
      'path': 'String get path',
      'field': 'String? get field',
      'value': 'String? get value',
      'pendingMarks': 'bool get pendingMarks',
    },
  );
}

// =============================================================================
// SpecSyncFinding Bridge
// =============================================================================

BridgedClass _createSpecSyncFindingBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_11.SpecSyncFinding,
    name: 'SpecSyncFinding',
    isAssignable: (v) => v is $tom_som_dart_runtime_11.SpecSyncFinding,
    constructors: {
      '': (visitor, positional, named) {
        final code = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_11.SpecSyncCode>(
              named,
              'code',
              'SpecSyncFinding',
            );
        final pair = D4.getRequiredNamedArg<String>(
          named,
          'pair',
          'SpecSyncFinding',
        );
        final blueprint = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_11.SpecSyncPlace>(
              named,
              'blueprint',
              'SpecSyncFinding',
            );
        final detail = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_11.SpecSyncPlace>(
              named,
              'detail',
              'SpecSyncFinding',
            );
        final holder = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_11.SpecSyncHolder>(
              named,
              'holder',
              'SpecSyncFinding',
            );
        final resolution = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_11.SpecSyncResolution>(
              named,
              'resolution',
              'SpecSyncFinding',
            );
        final message = D4.getRequiredNamedArg<String>(
          named,
          'message',
          'SpecSyncFinding',
        );
        return $tom_som_dart_runtime_11.SpecSyncFinding(
          code: code,
          pair: pair,
          blueprint: blueprint,
          detail: detail,
          holder: holder,
          resolution: resolution,
          message: message,
        );
      },
    },
    getters: {
      'code': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncFinding>(
            target,
            'SpecSyncFinding',
          )
          .code,
      'pair': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncFinding>(
            target,
            'SpecSyncFinding',
          )
          .pair,
      'blueprint': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncFinding>(
            target,
            'SpecSyncFinding',
          )
          .blueprint,
      'detail': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncFinding>(
            target,
            'SpecSyncFinding',
          )
          .detail,
      'holder': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncFinding>(
            target,
            'SpecSyncFinding',
          )
          .holder,
      'resolution': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncFinding>(
            target,
            'SpecSyncFinding',
          )
          .resolution,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncFinding>(
            target,
            'SpecSyncFinding',
          )
          .message,
      'isInfo': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncFinding>(
            target,
            'SpecSyncFinding',
          )
          .isInfo,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecSyncFinding>(
          target,
          'SpecSyncFinding',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecSyncFinding({required SpecSyncCode code, required String pair, required SpecSyncPlace blueprint, required SpecSyncPlace detail, required SpecSyncHolder holder, required SpecSyncResolution resolution, required String message})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'code': 'SpecSyncCode get code',
      'pair': 'String get pair',
      'blueprint': 'SpecSyncPlace get blueprint',
      'detail': 'SpecSyncPlace get detail',
      'holder': 'SpecSyncHolder get holder',
      'resolution': 'SpecSyncResolution get resolution',
      'message': 'String get message',
      'isInfo': 'bool get isInfo',
    },
  );
}

// =============================================================================
// SpecSyncReport Bridge
// =============================================================================

BridgedClass _createSpecSyncReportBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_11.SpecSyncReport,
    name: 'SpecSyncReport',
    isAssignable: (v) => v is $tom_som_dart_runtime_11.SpecSyncReport,
    constructors: {
      '': (visitor, positional, named) {
        if (!named.containsKey('findings') || named['findings'] == null) {
          throw ArgumentError(
            'SpecSyncReport: Missing required named argument "findings"',
          );
        }
        final findings = D4
            .coerceList<$tom_som_dart_runtime_11.SpecSyncFinding>(
              named['findings'],
              'findings',
            );
        if (!named.containsKey('documentFindings') ||
            named['documentFindings'] == null) {
          throw ArgumentError(
            'SpecSyncReport: Missing required named argument "documentFindings"',
          );
        }
        final documentFindings = D4
            .coerceMap<
              String,
              List<$tom_som_dart_runtime_36.SpecValidationError>
            >(named['documentFindings'], 'documentFindings');
        if (!named.containsKey('notStarted') || named['notStarted'] == null) {
          throw ArgumentError(
            'SpecSyncReport: Missing required named argument "notStarted"',
          );
        }
        final notStarted = D4.coerceList<String>(
          named['notStarted'],
          'notStarted',
        );
        final notStartedPairs =
            named.containsKey('notStartedPairs') &&
                named['notStartedPairs'] != null
            ? D4.coerceList<String>(named['notStartedPairs'], 'notStartedPairs')
            : const <String>[];
        return $tom_som_dart_runtime_11.SpecSyncReport(
          findings: findings,
          documentFindings: documentFindings,
          notStarted: notStarted,
          notStartedPairs: notStartedPairs,
        );
      },
    },
    getters: {
      'findings': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncReport>(
            target,
            'SpecSyncReport',
          )
          .findings,
      'documentFindings': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncReport>(
            target,
            'SpecSyncReport',
          )
          .documentFindings,
      'notStarted': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncReport>(
            target,
            'SpecSyncReport',
          )
          .notStarted,
      'notStartedPairs': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncReport>(
            target,
            'SpecSyncReport',
          )
          .notStartedPairs,
      'clean': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecSyncReport>(
            target,
            'SpecSyncReport',
          )
          .clean,
    },
    methods: {
      'countsByCode': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecSyncReport>(
          target,
          'SpecSyncReport',
        );
        return t.countsByCode();
      },
      'countsByResolution': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecSyncReport>(
          target,
          'SpecSyncReport',
        );
        return t.countsByResolution();
      },
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecSyncReport>(
          target,
          'SpecSyncReport',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecSyncReport({required List<SpecSyncFinding> findings, required Map<String, List<SpecValidationError>> documentFindings, required List<String> notStarted, List<String> notStartedPairs = const []})',
    },
    methodSignatures: {
      'countsByCode': 'Map<String, int> countsByCode()',
      'countsByResolution': 'Map<String, int> countsByResolution()',
      'toJson': 'Map<String, Object?> toJson()',
    },
    getterSignatures: {
      'findings': 'List<SpecSyncFinding> get findings',
      'documentFindings':
          'Map<String, List<SpecValidationError>> get documentFindings',
      'notStarted': 'List<String> get notStarted',
      'notStartedPairs': 'List<String> get notStartedPairs',
      'clean': 'bool get clean',
    },
  );
}

// =============================================================================
// SpecRenameError Bridge
// =============================================================================

BridgedClass _createSpecRenameErrorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_11.SpecRenameError,
    name: 'SpecRenameError',
    isAssignable: (v) => v is $tom_som_dart_runtime_11.SpecRenameError,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecRenameError');
        if (positional.isEmpty) {
          throw ArgumentError(
            'SpecRenameError: Missing required argument "documents" at position 0',
          );
        }
        final documents = D4.coerceList<String>(positional[0], 'documents');
        final message = D4.getRequiredArg<String>(
          positional,
          1,
          'message',
          'SpecRenameError',
        );
        return $tom_som_dart_runtime_11.SpecRenameError(documents, message);
      },
    },
    getters: {
      'documents': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecRenameError>(
            target,
            'SpecRenameError',
          )
          .documents,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecRenameError>(
            target,
            'SpecRenameError',
          )
          .message,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecRenameError>(
          target,
          'SpecRenameError',
        );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SpecRenameError(List<String> documents, String message)',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'documents': 'List<String> get documents',
      'message': 'String get message',
    },
  );
}

// =============================================================================
// SpecRenameChange Bridge
// =============================================================================

BridgedClass _createSpecRenameChangeBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_11.SpecRenameChange,
    name: 'SpecRenameChange',
    isAssignable: (v) => v is $tom_som_dart_runtime_11.SpecRenameChange,
    constructors: {
      '': (visitor, positional, named) {
        final document = D4.getRequiredNamedArg<String>(
          named,
          'document',
          'SpecRenameChange',
        );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecRenameChange',
        );
        final kind = D4.getRequiredNamedArg<String>(
          named,
          'kind',
          'SpecRenameChange',
        );
        final oldValue = D4.getRequiredNamedArg<String>(
          named,
          'oldValue',
          'SpecRenameChange',
        );
        final newValue = D4.getRequiredNamedArg<String>(
          named,
          'newValue',
          'SpecRenameChange',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        return $tom_som_dart_runtime_11.SpecRenameChange(
          document: document,
          path: path,
          kind: kind,
          oldValue: oldValue,
          newValue: newValue,
          field: field,
        );
      },
    },
    getters: {
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecRenameChange>(
            target,
            'SpecRenameChange',
          )
          .document,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecRenameChange>(
            target,
            'SpecRenameChange',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecRenameChange>(
            target,
            'SpecRenameChange',
          )
          .field,
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecRenameChange>(
            target,
            'SpecRenameChange',
          )
          .kind,
      'oldValue': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecRenameChange>(
            target,
            'SpecRenameChange',
          )
          .oldValue,
      'newValue': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecRenameChange>(
            target,
            'SpecRenameChange',
          )
          .newValue,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecRenameChange>(
          target,
          'SpecRenameChange',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecRenameChange({required String document, required String path, required String kind, required String oldValue, required String newValue, String? field})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'document': 'String get document',
      'path': 'String get path',
      'field': 'String? get field',
      'kind': 'String get kind',
      'oldValue': 'String get oldValue',
      'newValue': 'String get newValue',
    },
  );
}

// =============================================================================
// SpecBackfillError Bridge
// =============================================================================

BridgedClass _createSpecBackfillErrorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_11.SpecBackfillError,
    name: 'SpecBackfillError',
    isAssignable: (v) => v is $tom_som_dart_runtime_11.SpecBackfillError,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 3, 'SpecBackfillError');
        final code = D4.getRequiredArg<String>(
          positional,
          0,
          'code',
          'SpecBackfillError',
        );
        if (positional.length <= 1) {
          throw ArgumentError(
            'SpecBackfillError: Missing required argument "places" at position 1',
          );
        }
        final places = D4.coerceList<$tom_som_dart_runtime_11.SpecSyncPlace>(
          positional[1],
          'places',
        );
        final message = D4.getRequiredArg<String>(
          positional,
          2,
          'message',
          'SpecBackfillError',
        );
        return $tom_som_dart_runtime_11.SpecBackfillError(
          code,
          places,
          message,
        );
      },
    },
    getters: {
      'code': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecBackfillError>(
            target,
            'SpecBackfillError',
          )
          .code,
      'places': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecBackfillError>(
            target,
            'SpecBackfillError',
          )
          .places,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecBackfillError>(
            target,
            'SpecBackfillError',
          )
          .message,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecBackfillError>(
          target,
          'SpecBackfillError',
        );
        return t.toJson();
      },
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecBackfillError>(
          target,
          'SpecBackfillError',
        );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SpecBackfillError(String code, List<SpecSyncPlace> places, String message)',
    },
    methodSignatures: {
      'toJson': 'Map<String, Object?> toJson()',
      'toString': 'String toString()',
    },
    getterSignatures: {
      'code': 'String get code',
      'places': 'List<SpecSyncPlace> get places',
      'message': 'String get message',
    },
  );
}

// =============================================================================
// SpecBackfillChange Bridge
// =============================================================================

BridgedClass _createSpecBackfillChangeBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_11.SpecBackfillChange,
    name: 'SpecBackfillChange',
    isAssignable: (v) => v is $tom_som_dart_runtime_11.SpecBackfillChange,
    constructors: {
      '': (visitor, positional, named) {
        final pair = D4.getRequiredNamedArg<String>(
          named,
          'pair',
          'SpecBackfillChange',
        );
        final kind = D4.getRequiredNamedArg<String>(
          named,
          'kind',
          'SpecBackfillChange',
        );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecBackfillChange',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final oldValue = D4.getNamedArgWithDefault<String>(
          named,
          'oldValue',
          '',
        );
        final newValue = D4.getNamedArgWithDefault<String>(
          named,
          'newValue',
          '',
        );
        return $tom_som_dart_runtime_11.SpecBackfillChange(
          pair: pair,
          kind: kind,
          path: path,
          field: field,
          oldValue: oldValue,
          newValue: newValue,
        );
      },
    },
    getters: {
      'pair': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecBackfillChange>(
            target,
            'SpecBackfillChange',
          )
          .pair,
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecBackfillChange>(
            target,
            'SpecBackfillChange',
          )
          .kind,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecBackfillChange>(
            target,
            'SpecBackfillChange',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecBackfillChange>(
            target,
            'SpecBackfillChange',
          )
          .field,
      'oldValue': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecBackfillChange>(
            target,
            'SpecBackfillChange',
          )
          .oldValue,
      'newValue': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecBackfillChange>(
            target,
            'SpecBackfillChange',
          )
          .newValue,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_11.SpecBackfillChange>(
              target,
              'SpecBackfillChange',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecBackfillChange({required String pair, required String kind, required String path, String? field, String oldValue = \'\', String newValue = \'\'})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'pair': 'String get pair',
      'kind': 'String get kind',
      'path': 'String get path',
      'field': 'String? get field',
      'oldValue': 'String get oldValue',
      'newValue': 'String get newValue',
    },
  );
}

// =============================================================================
// SpecBackfillLeft Bridge
// =============================================================================

BridgedClass _createSpecBackfillLeftBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_11.SpecBackfillLeft,
    name: 'SpecBackfillLeft',
    isAssignable: (v) => v is $tom_som_dart_runtime_11.SpecBackfillLeft,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecBackfillLeft');
        final finding = D4
            .getRequiredArg<$tom_som_dart_runtime_11.SpecSyncFinding>(
              positional,
              0,
              'finding',
              'SpecBackfillLeft',
            );
        final reason = D4.getRequiredArg<String>(
          positional,
          1,
          'reason',
          'SpecBackfillLeft',
        );
        return $tom_som_dart_runtime_11.SpecBackfillLeft(finding, reason);
      },
    },
    getters: {
      'finding': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecBackfillLeft>(
            target,
            'SpecBackfillLeft',
          )
          .finding,
      'reason': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecBackfillLeft>(
            target,
            'SpecBackfillLeft',
          )
          .reason,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecBackfillLeft>(
          target,
          'SpecBackfillLeft',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecBackfillLeft(SpecSyncFinding finding, String reason)',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'finding': 'SpecSyncFinding get finding',
      'reason': 'String get reason',
    },
  );
}

// =============================================================================
// SpecBackfillResult Bridge
// =============================================================================

BridgedClass _createSpecBackfillResultBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_11.SpecBackfillResult,
    name: 'SpecBackfillResult',
    isAssignable: (v) => v is $tom_som_dart_runtime_11.SpecBackfillResult,
    constructors: {
      '': (visitor, positional, named) {
        final blueprint = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_8.SpecDocument>(
              named,
              'blueprint',
              'SpecBackfillResult',
            );
        if (!named.containsKey('changes') || named['changes'] == null) {
          throw ArgumentError(
            'SpecBackfillResult: Missing required named argument "changes"',
          );
        }
        final changes = D4
            .coerceList<$tom_som_dart_runtime_11.SpecBackfillChange>(
              named['changes'],
              'changes',
            );
        if (!named.containsKey('left') || named['left'] == null) {
          throw ArgumentError(
            'SpecBackfillResult: Missing required named argument "left"',
          );
        }
        final left = D4.coerceList<$tom_som_dart_runtime_11.SpecBackfillLeft>(
          named['left'],
          'left',
        );
        return $tom_som_dart_runtime_11.SpecBackfillResult(
          blueprint: blueprint,
          changes: changes,
          left: left,
        );
      },
    },
    getters: {
      'blueprint': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecBackfillResult>(
            target,
            'SpecBackfillResult',
          )
          .blueprint,
      'changes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecBackfillResult>(
            target,
            'SpecBackfillResult',
          )
          .changes,
      'left': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecBackfillResult>(
            target,
            'SpecBackfillResult',
          )
          .left,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_11.SpecBackfillResult>(
              target,
              'SpecBackfillResult',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecBackfillResult({required SpecDocument blueprint, required List<SpecBackfillChange> changes, required List<SpecBackfillLeft> left})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'blueprint': 'SpecDocument get blueprint',
      'changes': 'List<SpecBackfillChange> get changes',
      'left': 'List<SpecBackfillLeft> get left',
    },
  );
}

// =============================================================================
// SpecPrefillError Bridge
// =============================================================================

BridgedClass _createSpecPrefillErrorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_11.SpecPrefillError,
    name: 'SpecPrefillError',
    isAssignable: (v) => v is $tom_som_dart_runtime_11.SpecPrefillError,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecPrefillError');
        final code = D4.getRequiredArg<String>(
          positional,
          0,
          'code',
          'SpecPrefillError',
        );
        final message = D4.getRequiredArg<String>(
          positional,
          1,
          'message',
          'SpecPrefillError',
        );
        return $tom_som_dart_runtime_11.SpecPrefillError(code, message);
      },
    },
    getters: {
      'code': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecPrefillError>(
            target,
            'SpecPrefillError',
          )
          .code,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecPrefillError>(
            target,
            'SpecPrefillError',
          )
          .message,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecPrefillError>(
          target,
          'SpecPrefillError',
        );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SpecPrefillError(String code, String message)',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'code': 'String get code',
      'message': 'String get message',
    },
  );
}

// =============================================================================
// SpecPrefillResult Bridge
// =============================================================================

BridgedClass _createSpecPrefillResultBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_11.SpecPrefillResult,
    name: 'SpecPrefillResult',
    isAssignable: (v) => v is $tom_som_dart_runtime_11.SpecPrefillResult,
    constructors: {
      '': (visitor, positional, named) {
        final document = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_8.SpecDocument>(
              named,
              'document',
              'SpecPrefillResult',
            );
        final name = D4.getRequiredNamedArg<String>(
          named,
          'name',
          'SpecPrefillResult',
        );
        final created = D4.getRequiredNamedArg<bool>(
          named,
          'created',
          'SpecPrefillResult',
        );
        if (!named.containsKey('filledPairs') || named['filledPairs'] == null) {
          throw ArgumentError(
            'SpecPrefillResult: Missing required named argument "filledPairs"',
          );
        }
        final filledPairs = D4.coerceList<String>(
          named['filledPairs'],
          'filledPairs',
        );
        if (!named.containsKey('skippedPairs') ||
            named['skippedPairs'] == null) {
          throw ArgumentError(
            'SpecPrefillResult: Missing required named argument "skippedPairs"',
          );
        }
        final skippedPairs = D4.coerceList<String>(
          named['skippedPairs'],
          'skippedPairs',
        );
        final derived = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_18.SpecDeriveResult>(
              named,
              'derived',
              'SpecPrefillResult',
            );
        if (!named.containsKey('findings') || named['findings'] == null) {
          throw ArgumentError(
            'SpecPrefillResult: Missing required named argument "findings"',
          );
        }
        final findings = D4
            .coerceList<$tom_som_dart_runtime_36.SpecValidationError>(
              named['findings'],
              'findings',
            );
        return $tom_som_dart_runtime_11.SpecPrefillResult(
          document: document,
          name: name,
          created: created,
          filledPairs: filledPairs,
          skippedPairs: skippedPairs,
          derived: derived,
          findings: findings,
        );
      },
    },
    getters: {
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecPrefillResult>(
            target,
            'SpecPrefillResult',
          )
          .document,
      'name': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecPrefillResult>(
            target,
            'SpecPrefillResult',
          )
          .name,
      'created': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecPrefillResult>(
            target,
            'SpecPrefillResult',
          )
          .created,
      'filledPairs': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecPrefillResult>(
            target,
            'SpecPrefillResult',
          )
          .filledPairs,
      'skippedPairs': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecPrefillResult>(
            target,
            'SpecPrefillResult',
          )
          .skippedPairs,
      'derived': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecPrefillResult>(
            target,
            'SpecPrefillResult',
          )
          .derived,
      'findings': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_11.SpecPrefillResult>(
            target,
            'SpecPrefillResult',
          )
          .findings,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_11.SpecPrefillResult>(
          target,
          'SpecPrefillResult',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecPrefillResult({required SpecDocument document, required String name, required bool created, required List<String> filledPairs, required List<String> skippedPairs, required SpecDeriveResult derived, required List<SpecValidationError> findings})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'document': 'SpecDocument get document',
      'name': 'String get name',
      'created': 'bool get created',
      'filledPairs': 'List<String> get filledPairs',
      'skippedPairs': 'List<String> get skippedPairs',
      'derived': 'SpecDeriveResult get derived',
      'findings': 'List<SpecValidationError> get findings',
    },
  );
}

// =============================================================================
// SpecStripUsageError Bridge
// =============================================================================

BridgedClass _createSpecStripUsageErrorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStripUsageError,
    name: 'SpecStripUsageError',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStripUsageError,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecStripUsageError');
        final message = D4.getRequiredArg<String>(
          positional,
          0,
          'message',
          'SpecStripUsageError',
        );
        return $tom_som_dart_runtime_13.SpecStripUsageError(message);
      },
    },
    getters: {
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripUsageError>(
            target,
            'SpecStripUsageError',
          )
          .message,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_13.SpecStripUsageError>(
              target,
              'SpecStripUsageError',
            );
        return t.toString();
      },
    },
    constructorSignatures: {'': 'const SpecStripUsageError(String message)'},
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {'message': 'String get message'},
  );
}

// =============================================================================
// SpecStripOptions Bridge
// =============================================================================

BridgedClass _createSpecStripOptionsBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStripOptions,
    name: 'SpecStripOptions',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStripOptions,
    constructors: {
      '': (visitor, positional, named) {
        final drop = named.containsKey('drop') && named['drop'] != null
            ? D4.coerceSet<String>(named['drop'], 'drop')
            : const <String>{};
        final unmark = named.containsKey('unmark') && named['unmark'] != null
            ? D4.coerceSet<String>(named['unmark'], 'unmark')
            : const <String>{};
        final appendix =
            named.containsKey('appendix') && named['appendix'] != null
            ? D4.coerceSet<String>(named['appendix'], 'appendix')
            : const <String>{};
        final appendixReferences = D4.getNamedArgWithDefault<bool>(
          named,
          'appendixReferences',
          false,
        );
        final headingDivs = D4.getNamedArgWithDefault<bool>(
          named,
          'headingDivs',
          false,
        );
        return $tom_som_dart_runtime_13.SpecStripOptions(
          drop: drop,
          unmark: unmark,
          appendix: appendix,
          appendixReferences: appendixReferences,
          headingDivs: headingDivs,
        );
      },
      'fromNames': (visitor, positional, named) {
        final drop = named.containsKey('drop') && named['drop'] != null
            ? D4.coerceList<String>(named['drop'], 'drop')
            : const <String>[];
        final unmark = named.containsKey('unmark') && named['unmark'] != null
            ? D4.coerceList<String>(named['unmark'], 'unmark')
            : const <String>[];
        final appendix =
            named.containsKey('appendix') && named['appendix'] != null
            ? D4.coerceList<String>(named['appendix'], 'appendix')
            : const <String>[];
        final appendixReferences = D4.getNamedArgWithDefault<bool>(
          named,
          'appendixReferences',
          false,
        );
        final headingDivs = D4.getNamedArgWithDefault<bool>(
          named,
          'headingDivs',
          false,
        );
        return $tom_som_dart_runtime_13.SpecStripOptions.fromNames(
          drop: drop,
          unmark: unmark,
          appendix: appendix,
          appendixReferences: appendixReferences,
          headingDivs: headingDivs,
        );
      },
    },
    getters: {
      'drop': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripOptions>(
            target,
            'SpecStripOptions',
          )
          .drop,
      'unmark': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripOptions>(
            target,
            'SpecStripOptions',
          )
          .unmark,
      'appendix': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripOptions>(
            target,
            'SpecStripOptions',
          )
          .appendix,
      'appendixReferences': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripOptions>(
            target,
            'SpecStripOptions',
          )
          .appendixReferences,
      'headingDivs': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripOptions>(
            target,
            'SpecStripOptions',
          )
          .headingDivs,
      'writesNoLinkedMarkers': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripOptions>(
            target,
            'SpecStripOptions',
          )
          .writesNoLinkedMarkers,
      'writesNoGeneratedParts': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripOptions>(
            target,
            'SpecStripOptions',
          )
          .writesNoGeneratedParts,
      'keeping': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripOptions>(
            target,
            'SpecStripOptions',
          )
          .keeping,
    },
    staticMethods: {
      'ordered': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'ordered');
        if (positional.isEmpty) {
          throw ArgumentError(
            'ordered: Missing required argument "names" at position 0',
          );
        }
        final names = D4.coerceSet<String>(positional[0], 'names');
        return $tom_som_dart_runtime_13.SpecStripOptions.ordered(names);
      },
    },
    constructorSignatures: {
      '': 'const SpecStripOptions({Set<String> drop = const {}, Set<String> unmark = const {}, Set<String> appendix = const {}, bool appendixReferences = false, bool headingDivs = false})',
      'fromNames':
          'factory SpecStripOptions.fromNames({Iterable<String> drop = const [], Iterable<String> unmark = const [], Iterable<String> appendix = const [], bool appendixReferences = false, bool headingDivs = false})',
    },
    getterSignatures: {
      'drop': 'Set<String> get drop',
      'unmark': 'Set<String> get unmark',
      'appendix': 'Set<String> get appendix',
      'appendixReferences': 'bool get appendixReferences',
      'headingDivs': 'bool get headingDivs',
      'writesNoLinkedMarkers': 'bool get writesNoLinkedMarkers',
      'writesNoGeneratedParts': 'bool get writesNoGeneratedParts',
      'keeping': 'SpecStripOptions get keeping',
    },
    staticMethodSignatures: {
      'ordered': 'List<String> ordered(Set<String> names)',
    },
  );
}

// =============================================================================
// SpecReadableSource Bridge
// =============================================================================

BridgedClass _createSpecReadableSourceBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecReadableSource,
    name: 'SpecReadableSource',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecReadableSource,
    constructors: {
      '': (visitor, positional, named) {
        final file = D4.getRequiredNamedArg<String>(
          named,
          'file',
          'SpecReadableSource',
        );
        final revision = D4.getOptionalNamedArg<String?>(named, 'revision');
        final commit = D4.getOptionalNamedArg<String?>(named, 'commit');
        final dirty = D4.getNamedArgWithDefault<bool>(named, 'dirty', false);
        return $tom_som_dart_runtime_13.SpecReadableSource(
          file: file,
          revision: revision,
          commit: commit,
          dirty: dirty,
        );
      },
    },
    getters: {
      'file': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecReadableSource>(
            target,
            'SpecReadableSource',
          )
          .file,
      'revision': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecReadableSource>(
            target,
            'SpecReadableSource',
          )
          .revision,
      'commit': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecReadableSource>(
            target,
            'SpecReadableSource',
          )
          .commit,
      'dirty': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecReadableSource>(
            target,
            'SpecReadableSource',
          )
          .dirty,
    },
    constructorSignatures: {
      '': 'const SpecReadableSource({required String file, String? revision, String? commit, bool dirty = false})',
    },
    getterSignatures: {
      'file': 'String get file',
      'revision': 'String? get revision',
      'commit': 'String? get commit',
      'dirty': 'bool get dirty',
    },
  );
}

// =============================================================================
// SpecReadableHeader Bridge
// =============================================================================

BridgedClass _createSpecReadableHeaderBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecReadableHeader,
    name: 'SpecReadableHeader',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecReadableHeader,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecReadableHeader');
        final options = D4
            .getRequiredArg<$tom_som_dart_runtime_13.SpecStripOptions>(
              positional,
              0,
              'options',
              'SpecReadableHeader',
            );
        final source = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_13.SpecReadableSource?>(
              named,
              'source',
            );
        return $tom_som_dart_runtime_13.SpecReadableHeader(
          options,
          source: source,
        );
      },
    },
    getters: {
      'options': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecReadableHeader>(
            target,
            'SpecReadableHeader',
          )
          .options,
      'source': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecReadableHeader>(
            target,
            'SpecReadableHeader',
          )
          .source,
    },
    methods: {
      'format': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_13.SpecReadableHeader>(
              target,
              'SpecReadableHeader',
            );
        return t.format();
      },
    },
    staticMethods: {
      'parse': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'parse');
        final line = D4.getRequiredArg<String>(positional, 0, 'line', 'parse');
        return $tom_som_dart_runtime_13.SpecReadableHeader.parse(line);
      },
    },
    constructorSignatures: {
      '': 'const SpecReadableHeader(SpecStripOptions options, {SpecReadableSource? source})',
    },
    methodSignatures: {'format': 'String format()'},
    getterSignatures: {
      'options': 'SpecStripOptions get options',
      'source': 'SpecReadableSource? get source',
    },
    staticMethodSignatures: {'parse': 'SpecReadableHeader? parse(String line)'},
  );
}

// =============================================================================
// SpecStripPiece Bridge
// =============================================================================

BridgedClass _createSpecStripPieceBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStripPiece,
    name: 'SpecStripPiece',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStripPiece,
    constructors: {
      '': (visitor, positional, named) {
        final anchor = D4.getRequiredNamedArg<int>(
          named,
          'anchor',
          'SpecStripPiece',
        );
        final origin = D4.getRequiredNamedArg<int>(
          named,
          'origin',
          'SpecStripPiece',
        );
        final removed = D4.getRequiredNamedArg<String>(
          named,
          'removed',
          'SpecStripPiece',
        );
        final inserted = D4.getRequiredNamedArg<String>(
          named,
          'inserted',
          'SpecStripPiece',
        );
        if (!named.containsKey('labels') || named['labels'] == null) {
          throw ArgumentError(
            'SpecStripPiece: Missing required named argument "labels"',
          );
        }
        final labels = D4.coerceList<String>(named['labels'], 'labels');
        return $tom_som_dart_runtime_13.SpecStripPiece(
          anchor: anchor,
          origin: origin,
          removed: removed,
          inserted: inserted,
          labels: labels,
        );
      },
    },
    getters: {
      'anchor': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripPiece>(
            target,
            'SpecStripPiece',
          )
          .anchor,
      'origin': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripPiece>(
            target,
            'SpecStripPiece',
          )
          .origin,
      'removed': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripPiece>(
            target,
            'SpecStripPiece',
          )
          .removed,
      'inserted': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripPiece>(
            target,
            'SpecStripPiece',
          )
          .inserted,
      'labels': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripPiece>(
            target,
            'SpecStripPiece',
          )
          .labels,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_13.SpecStripPiece>(
          target,
          'SpecStripPiece',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecStripPiece({required int anchor, required int origin, required String removed, required String inserted, required List<String> labels})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'anchor': 'int get anchor',
      'origin': 'int get origin',
      'removed': 'String get removed',
      'inserted': 'String get inserted',
      'labels': 'List<String> get labels',
    },
  );
}

// =============================================================================
// SpecAppendixEntry Bridge
// =============================================================================

BridgedClass _createSpecAppendixEntryBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecAppendixEntry,
    name: 'SpecAppendixEntry',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecAppendixEntry,
    constructors: {
      '': (visitor, positional, named) {
        final number = D4.getRequiredNamedArg<int>(
          named,
          'number',
          'SpecAppendixEntry',
        );
        final kind = D4.getRequiredNamedArg<String>(
          named,
          'kind',
          'SpecAppendixEntry',
        );
        final text = D4.getRequiredNamedArg<String>(
          named,
          'text',
          'SpecAppendixEntry',
        );
        final value = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_13.SpecStripValueRef?>(
              named,
              'value',
            );
        return $tom_som_dart_runtime_13.SpecAppendixEntry(
          number: number,
          kind: kind,
          text: text,
          value: value,
        );
      },
    },
    getters: {
      'number': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecAppendixEntry>(
            target,
            'SpecAppendixEntry',
          )
          .number,
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecAppendixEntry>(
            target,
            'SpecAppendixEntry',
          )
          .kind,
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecAppendixEntry>(
            target,
            'SpecAppendixEntry',
          )
          .text,
      'value': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecAppendixEntry>(
            target,
            'SpecAppendixEntry',
          )
          .value,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_13.SpecAppendixEntry>(
          target,
          'SpecAppendixEntry',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecAppendixEntry({required int number, required String kind, required String text, SpecStripValueRef? value})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'number': 'int get number',
      'kind': 'String get kind',
      'text': 'String get text',
      'value': 'SpecStripValueRef? get value',
    },
  );
}

// =============================================================================
// SpecStripTextResult Bridge
// =============================================================================

BridgedClass _createSpecStripTextResultBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStripTextResult,
    name: 'SpecStripTextResult',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStripTextResult,
    constructors: {
      '': (visitor, positional, named) {
        final text = D4.getRequiredNamedArg<String>(
          named,
          'text',
          'SpecStripTextResult',
        );
        if (!named.containsKey('pieces') || named['pieces'] == null) {
          throw ArgumentError(
            'SpecStripTextResult: Missing required named argument "pieces"',
          );
        }
        final pieces = D4.coerceList<$tom_som_dart_runtime_13.SpecStripPiece>(
          named['pieces'],
          'pieces',
        );
        if (!named.containsKey('dropped') || named['dropped'] == null) {
          throw ArgumentError(
            'SpecStripTextResult: Missing required named argument "dropped"',
          );
        }
        final dropped = D4.coerceMap<String, int>(named['dropped'], 'dropped');
        if (!named.containsKey('unmarked') || named['unmarked'] == null) {
          throw ArgumentError(
            'SpecStripTextResult: Missing required named argument "unmarked"',
          );
        }
        final unmarked = D4.coerceMap<String, int>(
          named['unmarked'],
          'unmarked',
        );
        if (!named.containsKey('appended') || named['appended'] == null) {
          throw ArgumentError(
            'SpecStripTextResult: Missing required named argument "appended"',
          );
        }
        final appended = D4.coerceMap<String, int>(
          named['appended'],
          'appended',
        );
        final marksDropped = D4.getRequiredNamedArg<int>(
          named,
          'marksDropped',
          'SpecStripTextResult',
        );
        if (!named.containsKey('appendix') || named['appendix'] == null) {
          throw ArgumentError(
            'SpecStripTextResult: Missing required named argument "appendix"',
          );
        }
        final appendix = D4
            .coerceList<$tom_som_dart_runtime_13.SpecAppendixEntry>(
              named['appendix'],
              'appendix',
            );
        if (!named.containsKey('findings') || named['findings'] == null) {
          throw ArgumentError(
            'SpecStripTextResult: Missing required named argument "findings"',
          );
        }
        final findings = D4
            .coerceList<$tom_som_dart_runtime_24.NotationFinding>(
              named['findings'],
              'findings',
            );
        return $tom_som_dart_runtime_13.SpecStripTextResult(
          text: text,
          pieces: pieces,
          dropped: dropped,
          unmarked: unmarked,
          appended: appended,
          marksDropped: marksDropped,
          appendix: appendix,
          findings: findings,
        );
      },
    },
    getters: {
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripTextResult>(
            target,
            'SpecStripTextResult',
          )
          .text,
      'pieces': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripTextResult>(
            target,
            'SpecStripTextResult',
          )
          .pieces,
      'dropped': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripTextResult>(
            target,
            'SpecStripTextResult',
          )
          .dropped,
      'unmarked': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripTextResult>(
            target,
            'SpecStripTextResult',
          )
          .unmarked,
      'appended': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripTextResult>(
            target,
            'SpecStripTextResult',
          )
          .appended,
      'marksDropped': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripTextResult>(
            target,
            'SpecStripTextResult',
          )
          .marksDropped,
      'appendix': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripTextResult>(
            target,
            'SpecStripTextResult',
          )
          .appendix,
      'findings': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripTextResult>(
            target,
            'SpecStripTextResult',
          )
          .findings,
      'refused': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripTextResult>(
            target,
            'SpecStripTextResult',
          )
          .refused,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_13.SpecStripTextResult>(
              target,
              'SpecStripTextResult',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecStripTextResult({required String text, required List<SpecStripPiece> pieces, required Map<String, int> dropped, required Map<String, int> unmarked, required Map<String, int> appended, required int marksDropped, required List<SpecAppendixEntry> appendix, required List<NotationFinding> findings})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'text': 'String get text',
      'pieces': 'List<SpecStripPiece> get pieces',
      'dropped': 'Map<String, int> get dropped',
      'unmarked': 'Map<String, int> get unmarked',
      'appended': 'Map<String, int> get appended',
      'marksDropped': 'int get marksDropped',
      'appendix': 'List<SpecAppendixEntry> get appendix',
      'findings': 'List<NotationFinding> get findings',
      'refused': 'bool get refused',
    },
  );
}

// =============================================================================
// SpecStripValueRef Bridge
// =============================================================================

BridgedClass _createSpecStripValueRefBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStripValueRef,
    name: 'SpecStripValueRef',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStripValueRef,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecStripValueRef');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'SpecStripValueRef',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final headline = D4.getNamedArgWithDefault<bool>(
          named,
          'headline',
          false,
        );
        return $tom_som_dart_runtime_13.SpecStripValueRef(
          path,
          field: field,
          headline: headline,
        );
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripValueRef>(
            target,
            'SpecStripValueRef',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripValueRef>(
            target,
            'SpecStripValueRef',
          )
          .field,
      'headline': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripValueRef>(
            target,
            'SpecStripValueRef',
          )
          .headline,
      'label': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripValueRef>(
            target,
            'SpecStripValueRef',
          )
          .label,
      'hashCode': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripValueRef>(
            target,
            'SpecStripValueRef',
          )
          .hashCode,
    },
    methods: {
      'read': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_13.SpecStripValueRef>(
          target,
          'SpecStripValueRef',
        );
        D4.requireMinArgs(positional, 1, 'read');
        final doc = D4.getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
          positional,
          0,
          'doc',
          'read',
        );
        return t.read(doc);
      },
      'write': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_13.SpecStripValueRef>(
          target,
          'SpecStripValueRef',
        );
        D4.requireMinArgs(positional, 2, 'write');
        final doc = D4.getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
          positional,
          0,
          'doc',
          'write',
        );
        final value = D4.getRequiredArg<String>(
          positional,
          1,
          'value',
          'write',
        );
        t.write(doc, value);
        return null;
      },
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_13.SpecStripValueRef>(
          target,
          'SpecStripValueRef',
        );
        return t.toJson();
      },
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_13.SpecStripValueRef>(
          target,
          'SpecStripValueRef',
        );
        return t.toString();
      },
      '==': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_13.SpecStripValueRef>(
          target,
          'SpecStripValueRef',
        );
        // GEN-103: Dart spec — non-null == null is always false.
        if (positional.isEmpty || positional[0] == null) return false;
        final other = D4.getRequiredArg<Object>(
          positional,
          0,
          'other',
          'operator==',
        );
        return t == other;
      },
    },
    constructorSignatures: {
      '': 'const SpecStripValueRef(String path, {String? field, bool headline = false})',
    },
    methodSignatures: {
      'read': 'String read(SpecDocument doc)',
      'write': 'void write(SpecDocument doc, String value)',
      'toJson': 'Map<String, Object?> toJson()',
      'toString': 'String toString()',
    },
    getterSignatures: {
      'path': 'String get path',
      'field': 'String? get field',
      'headline': 'bool get headline',
      'label': 'String get label',
      'hashCode': 'int get hashCode',
    },
  );
}

// =============================================================================
// SpecStrippedValue Bridge
// =============================================================================

BridgedClass _createSpecStrippedValueBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStrippedValue,
    name: 'SpecStrippedValue',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStrippedValue,
    constructors: {
      '': (visitor, positional, named) {
        final ref = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_13.SpecStripValueRef>(
              named,
              'ref',
              'SpecStrippedValue',
            );
        final original = D4.getRequiredNamedArg<String>(
          named,
          'original',
          'SpecStrippedValue',
        );
        final stripped = D4.getRequiredNamedArg<String>(
          named,
          'stripped',
          'SpecStrippedValue',
        );
        if (!named.containsKey('pieces') || named['pieces'] == null) {
          throw ArgumentError(
            'SpecStrippedValue: Missing required named argument "pieces"',
          );
        }
        final pieces = D4.coerceList<$tom_som_dart_runtime_13.SpecStripPiece>(
          named['pieces'],
          'pieces',
        );
        return $tom_som_dart_runtime_13.SpecStrippedValue(
          ref: ref,
          original: original,
          stripped: stripped,
          pieces: pieces,
        );
      },
    },
    getters: {
      'ref': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStrippedValue>(
            target,
            'SpecStrippedValue',
          )
          .ref,
      'original': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStrippedValue>(
            target,
            'SpecStrippedValue',
          )
          .original,
      'stripped': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStrippedValue>(
            target,
            'SpecStrippedValue',
          )
          .stripped,
      'pieces': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStrippedValue>(
            target,
            'SpecStrippedValue',
          )
          .pieces,
    },
    constructorSignatures: {
      '': 'const SpecStrippedValue({required SpecStripValueRef ref, required String original, required String stripped, required List<SpecStripPiece> pieces})',
    },
    getterSignatures: {
      'ref': 'SpecStripValueRef get ref',
      'original': 'String get original',
      'stripped': 'String get stripped',
      'pieces': 'List<SpecStripPiece> get pieces',
    },
  );
}

// =============================================================================
// SpecStripKept Bridge
// =============================================================================

BridgedClass _createSpecStripKeptBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStripKept,
    name: 'SpecStripKept',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStripKept,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecStripKept');
        final ref = D4
            .getRequiredArg<$tom_som_dart_runtime_13.SpecStripValueRef>(
              positional,
              0,
              'ref',
              'SpecStripKept',
            );
        final finding = D4.getRequiredArg<String>(
          positional,
          1,
          'finding',
          'SpecStripKept',
        );
        return $tom_som_dart_runtime_13.SpecStripKept(ref, finding);
      },
    },
    getters: {
      'ref': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripKept>(
            target,
            'SpecStripKept',
          )
          .ref,
      'finding': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripKept>(
            target,
            'SpecStripKept',
          )
          .finding,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_13.SpecStripKept>(
          target,
          'SpecStripKept',
        );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SpecStripKept(SpecStripValueRef ref, String finding)',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'ref': 'SpecStripValueRef get ref',
      'finding': 'String get finding',
    },
  );
}

// =============================================================================
// SpecStripFinding Bridge
// =============================================================================

BridgedClass _createSpecStripFindingBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStripFinding,
    name: 'SpecStripFinding',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStripFinding,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecStripFinding');
        final kind = D4.getRequiredArg<String>(
          positional,
          0,
          'kind',
          'SpecStripFinding',
        );
        final message = D4.getRequiredArg<String>(
          positional,
          1,
          'message',
          'SpecStripFinding',
        );
        final ref = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_13.SpecStripValueRef?>(
              named,
              'ref',
            );
        return $tom_som_dart_runtime_13.SpecStripFinding(
          kind,
          message,
          ref: ref,
        );
      },
    },
    getters: {
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripFinding>(
            target,
            'SpecStripFinding',
          )
          .kind,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripFinding>(
            target,
            'SpecStripFinding',
          )
          .message,
      'ref': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripFinding>(
            target,
            'SpecStripFinding',
          )
          .ref,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_13.SpecStripFinding>(
          target,
          'SpecStripFinding',
        );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SpecStripFinding(String kind, String message, {SpecStripValueRef? ref})',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'kind': 'String get kind',
      'message': 'String get message',
      'ref': 'SpecStripValueRef? get ref',
    },
  );
}

// =============================================================================
// SpecStripResult Bridge
// =============================================================================

BridgedClass _createSpecStripResultBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStripResult,
    name: 'SpecStripResult',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStripResult,
    constructors: {
      '': (visitor, positional, named) {
        final document = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_8.SpecDocument>(
              named,
              'document',
              'SpecStripResult',
            );
        if (!named.containsKey('values') || named['values'] == null) {
          throw ArgumentError(
            'SpecStripResult: Missing required named argument "values"',
          );
        }
        final values = D4
            .coerceList<$tom_som_dart_runtime_13.SpecStrippedValue>(
              named['values'],
              'values',
            );
        if (!named.containsKey('kept') || named['kept'] == null) {
          throw ArgumentError(
            'SpecStripResult: Missing required named argument "kept"',
          );
        }
        final kept = D4.coerceList<$tom_som_dart_runtime_13.SpecStripKept>(
          named['kept'],
          'kept',
        );
        if (!named.containsKey('removedItems') ||
            named['removedItems'] == null) {
          throw ArgumentError(
            'SpecStripResult: Missing required named argument "removedItems"',
          );
        }
        final removedItems = D4.coerceList<String>(
          named['removedItems'],
          'removedItems',
        );
        if (!named.containsKey('appendix') || named['appendix'] == null) {
          throw ArgumentError(
            'SpecStripResult: Missing required named argument "appendix"',
          );
        }
        final appendix = D4
            .coerceList<$tom_som_dart_runtime_13.SpecAppendixEntry>(
              named['appendix'],
              'appendix',
            );
        if (!named.containsKey('dropped') || named['dropped'] == null) {
          throw ArgumentError(
            'SpecStripResult: Missing required named argument "dropped"',
          );
        }
        final dropped = D4.coerceMap<String, int>(named['dropped'], 'dropped');
        if (!named.containsKey('unmarked') || named['unmarked'] == null) {
          throw ArgumentError(
            'SpecStripResult: Missing required named argument "unmarked"',
          );
        }
        final unmarked = D4.coerceMap<String, int>(
          named['unmarked'],
          'unmarked',
        );
        if (!named.containsKey('appended') || named['appended'] == null) {
          throw ArgumentError(
            'SpecStripResult: Missing required named argument "appended"',
          );
        }
        final appended = D4.coerceMap<String, int>(
          named['appended'],
          'appended',
        );
        final marksDropped = D4.getRequiredNamedArg<int>(
          named,
          'marksDropped',
          'SpecStripResult',
        );
        final readableHeader = D4.getRequiredNamedArg<String>(
          named,
          'readableHeader',
          'SpecStripResult',
        );
        final readable = D4.getRequiredNamedArg<String?>(
          named,
          'readable',
          'SpecStripResult',
        );
        if (!named.containsKey('findings') || named['findings'] == null) {
          throw ArgumentError(
            'SpecStripResult: Missing required named argument "findings"',
          );
        }
        final findings = D4
            .coerceList<$tom_som_dart_runtime_13.SpecStripFinding>(
              named['findings'],
              'findings',
            );
        return $tom_som_dart_runtime_13.SpecStripResult(
          document: document,
          values: values,
          kept: kept,
          removedItems: removedItems,
          appendix: appendix,
          dropped: dropped,
          unmarked: unmarked,
          appended: appended,
          marksDropped: marksDropped,
          readableHeader: readableHeader,
          readable: readable,
          findings: findings,
        );
      },
    },
    getters: {
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripResult>(
            target,
            'SpecStripResult',
          )
          .document,
      'values': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripResult>(
            target,
            'SpecStripResult',
          )
          .values,
      'kept': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripResult>(
            target,
            'SpecStripResult',
          )
          .kept,
      'removedItems': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripResult>(
            target,
            'SpecStripResult',
          )
          .removedItems,
      'appendix': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripResult>(
            target,
            'SpecStripResult',
          )
          .appendix,
      'dropped': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripResult>(
            target,
            'SpecStripResult',
          )
          .dropped,
      'unmarked': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripResult>(
            target,
            'SpecStripResult',
          )
          .unmarked,
      'appended': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripResult>(
            target,
            'SpecStripResult',
          )
          .appended,
      'marksDropped': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripResult>(
            target,
            'SpecStripResult',
          )
          .marksDropped,
      'readableHeader': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripResult>(
            target,
            'SpecStripResult',
          )
          .readableHeader,
      'readable': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripResult>(
            target,
            'SpecStripResult',
          )
          .readable,
      'findings': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripResult>(
            target,
            'SpecStripResult',
          )
          .findings,
      'ok': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripResult>(
            target,
            'SpecStripResult',
          )
          .ok,
      'report': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripResult>(
            target,
            'SpecStripResult',
          )
          .report,
    },
    constructorSignatures: {
      '': 'const SpecStripResult({required SpecDocument document, required List<SpecStrippedValue> values, required List<SpecStripKept> kept, required List<String> removedItems, required List<SpecAppendixEntry> appendix, required Map<String, int> dropped, required Map<String, int> unmarked, required Map<String, int> appended, required int marksDropped, required String readableHeader, required String? readable, required List<SpecStripFinding> findings})',
    },
    getterSignatures: {
      'document': 'SpecDocument get document',
      'values': 'List<SpecStrippedValue> get values',
      'kept': 'List<SpecStripKept> get kept',
      'removedItems': 'List<String> get removedItems',
      'appendix': 'List<SpecAppendixEntry> get appendix',
      'dropped': 'Map<String, int> get dropped',
      'unmarked': 'Map<String, int> get unmarked',
      'appended': 'Map<String, int> get appended',
      'marksDropped': 'int get marksDropped',
      'readableHeader': 'String get readableHeader',
      'readable': 'String? get readable',
      'findings': 'List<SpecStripFinding> get findings',
      'ok': 'bool get ok',
      'report': 'List<String> get report',
    },
  );
}

// =============================================================================
// SpecDocumentStrip Bridge
// =============================================================================

BridgedClass _createSpecDocumentStripBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecDocumentStrip,
    name: 'SpecDocumentStrip',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecDocumentStrip,
    isAbstract: true,
    constructors: {},
    staticMethods: {
      'strip': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'strip');
        final document = D4
            .getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
              positional,
              0,
              'document',
              'strip',
            );
        final options = D4
            .getRequiredArg<$tom_som_dart_runtime_13.SpecStripOptions>(
              positional,
              1,
              'options',
              'strip',
            );
        final model = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_22.SpecModel?>(
              named,
              'model',
            );
        final schema = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_1.DocSpecsSchema?>(
              named,
              'schema',
            );
        final rootType = D4.getOptionalNamedArg<String?>(named, 'rootType');
        final fileStem = D4.getOptionalNamedArg<String?>(named, 'fileStem');
        final documentFiles =
            named.containsKey('documentFiles') && named['documentFiles'] != null
            ? D4.coerceMap<String, String>(
                named['documentFiles'],
                'documentFiles',
              )
            : const <String, String>{};
        final linkTargets = D4.coerceMapOrNull<String, Set<String>>(
          named['linkTargets'],
          'linkTargets',
        );
        final source = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_13.SpecReadableSource?>(
              named,
              'source',
            );
        return $tom_som_dart_runtime_13.SpecDocumentStrip.strip(
          document,
          options,
          model: model,
          schema: schema,
          rootType: rootType,
          fileStem: fileStem,
          documentFiles: documentFiles,
          linkTargets: linkTargets,
          source: source,
        );
      },
    },
    staticMethodSignatures: {
      'strip':
          'SpecStripResult strip(SpecDocument document, SpecStripOptions options, {SpecModel? model, DocSpecsSchema? schema, String? rootType, String? fileStem, Map<String, String> documentFiles = const {}, Map<String, Set<String>>? linkTargets, SpecReadableSource? source})',
    },
  );
}

// =============================================================================
// SpecStripMergePlaced Bridge
// =============================================================================

BridgedClass _createSpecStripMergePlacedBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStripMergePlaced,
    name: 'SpecStripMergePlaced',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStripMergePlaced,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecStripMergePlaced');
        final piece = D4
            .getRequiredArg<$tom_som_dart_runtime_13.SpecStripPiece>(
              positional,
              0,
              'piece',
              'SpecStripMergePlaced',
            );
        final at = D4.getRequiredArg<int>(
          positional,
          1,
          'at',
          'SpecStripMergePlaced',
        );
        return $tom_som_dart_runtime_13.SpecStripMergePlaced(piece, at);
      },
    },
    getters: {
      'piece': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergePlaced>(
            target,
            'SpecStripMergePlaced',
          )
          .piece,
      'at': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergePlaced>(
            target,
            'SpecStripMergePlaced',
          )
          .at,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_13.SpecStripMergePlaced>(
              target,
              'SpecStripMergePlaced',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecStripMergePlaced(SpecStripPiece piece, int at)',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {'piece': 'SpecStripPiece get piece', 'at': 'int get at'},
  );
}

// =============================================================================
// SpecStripMergeConflict Bridge
// =============================================================================

BridgedClass _createSpecStripMergeConflictBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStripMergeConflict,
    name: 'SpecStripMergeConflict',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStripMergeConflict,
    constructors: {
      '': (visitor, positional, named) {
        final code = D4.getRequiredNamedArg<String>(
          named,
          'code',
          'SpecStripMergeConflict',
        );
        final message = D4.getRequiredNamedArg<String>(
          named,
          'message',
          'SpecStripMergeConflict',
        );
        final ref = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_13.SpecStripValueRef?>(
              named,
              'ref',
            );
        final piece = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_13.SpecStripPiece?>(
              named,
              'piece',
            );
        final excerptO = D4.getNamedArgWithDefault<String>(
          named,
          'excerptO',
          '',
        );
        final excerptB = D4.getNamedArgWithDefault<String>(
          named,
          'excerptB',
          '',
        );
        final excerptE = D4.getNamedArgWithDefault<String>(
          named,
          'excerptE',
          '',
        );
        return $tom_som_dart_runtime_13.SpecStripMergeConflict(
          code: code,
          message: message,
          ref: ref,
          piece: piece,
          excerptO: excerptO,
          excerptB: excerptB,
          excerptE: excerptE,
        );
      },
    },
    getters: {
      'code': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeConflict>(
            target,
            'SpecStripMergeConflict',
          )
          .code,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeConflict>(
            target,
            'SpecStripMergeConflict',
          )
          .message,
      'ref': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeConflict>(
            target,
            'SpecStripMergeConflict',
          )
          .ref,
      'piece': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeConflict>(
            target,
            'SpecStripMergeConflict',
          )
          .piece,
      'excerptO': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeConflict>(
            target,
            'SpecStripMergeConflict',
          )
          .excerptO,
      'excerptB': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeConflict>(
            target,
            'SpecStripMergeConflict',
          )
          .excerptB,
      'excerptE': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeConflict>(
            target,
            'SpecStripMergeConflict',
          )
          .excerptE,
      'reportLines': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeConflict>(
            target,
            'SpecStripMergeConflict',
          )
          .reportLines,
    },
    methods: {
      'about': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeConflict>(
              target,
              'SpecStripMergeConflict',
            );
        D4.requireMinArgs(positional, 1, 'about');
        final value = D4
            .getRequiredArg<$tom_som_dart_runtime_13.SpecStripValueRef>(
              positional,
              0,
              'value',
              'about',
            );
        return t.about(value);
      },
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeConflict>(
              target,
              'SpecStripMergeConflict',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecStripMergeConflict({required String code, required String message, SpecStripValueRef? ref, SpecStripPiece? piece, String excerptO = \'\', String excerptB = \'\', String excerptE = \'\'})',
    },
    methodSignatures: {
      'about': 'SpecStripMergeConflict about(SpecStripValueRef value)',
      'toJson': 'Map<String, Object?> toJson()',
    },
    getterSignatures: {
      'code': 'String get code',
      'message': 'String get message',
      'ref': 'SpecStripValueRef? get ref',
      'piece': 'SpecStripPiece? get piece',
      'excerptO': 'String get excerptO',
      'excerptB': 'String get excerptB',
      'excerptE': 'String get excerptE',
      'reportLines': 'List<String> get reportLines',
    },
  );
}

// =============================================================================
// SpecStripValueMerge Bridge
// =============================================================================

BridgedClass _createSpecStripValueMergeBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStripValueMerge,
    name: 'SpecStripValueMerge',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStripValueMerge,
    constructors: {
      '': (visitor, positional, named) {
        final text = D4.getRequiredNamedArg<String?>(
          named,
          'text',
          'SpecStripValueMerge',
        );
        final restored = D4.getRequiredNamedArg<int>(
          named,
          'restored',
          'SpecStripValueMerge',
        );
        if (!named.containsKey('placed') || named['placed'] == null) {
          throw ArgumentError(
            'SpecStripValueMerge: Missing required named argument "placed"',
          );
        }
        final placed = D4
            .coerceList<$tom_som_dart_runtime_13.SpecStripMergePlaced>(
              named['placed'],
              'placed',
            );
        if (!named.containsKey('conflicts') || named['conflicts'] == null) {
          throw ArgumentError(
            'SpecStripValueMerge: Missing required named argument "conflicts"',
          );
        }
        final conflicts = D4
            .coerceList<$tom_som_dart_runtime_13.SpecStripMergeConflict>(
              named['conflicts'],
              'conflicts',
            );
        return $tom_som_dart_runtime_13.SpecStripValueMerge(
          text: text,
          restored: restored,
          placed: placed,
          conflicts: conflicts,
        );
      },
    },
    getters: {
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripValueMerge>(
            target,
            'SpecStripValueMerge',
          )
          .text,
      'restored': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripValueMerge>(
            target,
            'SpecStripValueMerge',
          )
          .restored,
      'placed': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripValueMerge>(
            target,
            'SpecStripValueMerge',
          )
          .placed,
      'conflicts': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripValueMerge>(
            target,
            'SpecStripValueMerge',
          )
          .conflicts,
      'ok': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripValueMerge>(
            target,
            'SpecStripValueMerge',
          )
          .ok,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_13.SpecStripValueMerge>(
              target,
              'SpecStripValueMerge',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecStripValueMerge({required String? text, required int restored, required List<SpecStripMergePlaced> placed, required List<SpecStripMergeConflict> conflicts})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'text': 'String? get text',
      'restored': 'int get restored',
      'placed': 'List<SpecStripMergePlaced> get placed',
      'conflicts': 'List<SpecStripMergeConflict> get conflicts',
      'ok': 'bool get ok',
    },
  );
}

// =============================================================================
// SpecStripMergedValue Bridge
// =============================================================================

BridgedClass _createSpecStripMergedValueBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStripMergedValue,
    name: 'SpecStripMergedValue',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStripMergedValue,
    constructors: {
      '': (visitor, positional, named) {
        final ref = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_13.SpecStripValueRef>(
              named,
              'ref',
              'SpecStripMergedValue',
            );
        final text = D4.getRequiredNamedArg<String>(
          named,
          'text',
          'SpecStripMergedValue',
        );
        final restored = D4.getRequiredNamedArg<int>(
          named,
          'restored',
          'SpecStripMergedValue',
        );
        if (!named.containsKey('placed') || named['placed'] == null) {
          throw ArgumentError(
            'SpecStripMergedValue: Missing required named argument "placed"',
          );
        }
        final placed = D4
            .coerceList<$tom_som_dart_runtime_13.SpecStripMergePlaced>(
              named['placed'],
              'placed',
            );
        return $tom_som_dart_runtime_13.SpecStripMergedValue(
          ref: ref,
          text: text,
          restored: restored,
          placed: placed,
        );
      },
    },
    getters: {
      'ref': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergedValue>(
            target,
            'SpecStripMergedValue',
          )
          .ref,
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergedValue>(
            target,
            'SpecStripMergedValue',
          )
          .text,
      'restored': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergedValue>(
            target,
            'SpecStripMergedValue',
          )
          .restored,
      'placed': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergedValue>(
            target,
            'SpecStripMergedValue',
          )
          .placed,
    },
    constructorSignatures: {
      '': 'const SpecStripMergedValue({required SpecStripValueRef ref, required String text, required int restored, required List<SpecStripMergePlaced> placed})',
    },
    getterSignatures: {
      'ref': 'SpecStripValueRef get ref',
      'text': 'String get text',
      'restored': 'int get restored',
      'placed': 'List<SpecStripMergePlaced> get placed',
    },
  );
}

// =============================================================================
// SpecStripMergeRefusal Bridge
// =============================================================================

BridgedClass _createSpecStripMergeRefusalBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStripMergeRefusal,
    name: 'SpecStripMergeRefusal',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStripMergeRefusal,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 3, 'SpecStripMergeRefusal');
        final code = D4.getRequiredArg<String>(
          positional,
          0,
          'code',
          'SpecStripMergeRefusal',
        );
        final path = D4.getRequiredArg<String>(
          positional,
          1,
          'path',
          'SpecStripMergeRefusal',
        );
        final message = D4.getRequiredArg<String>(
          positional,
          2,
          'message',
          'SpecStripMergeRefusal',
        );
        return $tom_som_dart_runtime_13.SpecStripMergeRefusal(
          code,
          path,
          message,
        );
      },
    },
    getters: {
      'code': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeRefusal>(
            target,
            'SpecStripMergeRefusal',
          )
          .code,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeRefusal>(
            target,
            'SpecStripMergeRefusal',
          )
          .path,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeRefusal>(
            target,
            'SpecStripMergeRefusal',
          )
          .message,
      'reportLine': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeRefusal>(
            target,
            'SpecStripMergeRefusal',
          )
          .reportLine,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeRefusal>(
              target,
              'SpecStripMergeRefusal',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecStripMergeRefusal(String code, String path, String message)',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'code': 'String get code',
      'path': 'String get path',
      'message': 'String get message',
      'reportLine': 'String get reportLine',
    },
  );
}

// =============================================================================
// SpecStripMergeResult Bridge
// =============================================================================

BridgedClass _createSpecStripMergeResultBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStripMergeResult,
    name: 'SpecStripMergeResult',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStripMergeResult,
    constructors: {
      '': (visitor, positional, named) {
        final document = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_8.SpecDocument?>(
              named,
              'document',
              'SpecStripMergeResult',
            );
        final options = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_13.SpecStripOptions>(
              named,
              'options',
              'SpecStripMergeResult',
            );
        final stale = D4.getRequiredNamedArg<bool>(
          named,
          'stale',
          'SpecStripMergeResult',
        );
        if (!named.containsKey('merged') || named['merged'] == null) {
          throw ArgumentError(
            'SpecStripMergeResult: Missing required named argument "merged"',
          );
        }
        final merged = D4
            .coerceList<$tom_som_dart_runtime_13.SpecStripMergedValue>(
              named['merged'],
              'merged',
            );
        if (!named.containsKey('conflicts') || named['conflicts'] == null) {
          throw ArgumentError(
            'SpecStripMergeResult: Missing required named argument "conflicts"',
          );
        }
        final conflicts = D4
            .coerceList<$tom_som_dart_runtime_13.SpecStripMergeConflict>(
              named['conflicts'],
              'conflicts',
            );
        if (!named.containsKey('refusals') || named['refusals'] == null) {
          throw ArgumentError(
            'SpecStripMergeResult: Missing required named argument "refusals"',
          );
        }
        final refusals = D4
            .coerceList<$tom_som_dart_runtime_13.SpecStripMergeRefusal>(
              named['refusals'],
              'refusals',
            );
        return $tom_som_dart_runtime_13.SpecStripMergeResult(
          document: document,
          options: options,
          stale: stale,
          merged: merged,
          conflicts: conflicts,
          refusals: refusals,
        );
      },
    },
    getters: {
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeResult>(
            target,
            'SpecStripMergeResult',
          )
          .document,
      'options': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeResult>(
            target,
            'SpecStripMergeResult',
          )
          .options,
      'stale': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeResult>(
            target,
            'SpecStripMergeResult',
          )
          .stale,
      'merged': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeResult>(
            target,
            'SpecStripMergeResult',
          )
          .merged,
      'conflicts': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeResult>(
            target,
            'SpecStripMergeResult',
          )
          .conflicts,
      'refusals': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeResult>(
            target,
            'SpecStripMergeResult',
          )
          .refusals,
      'ok': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeResult>(
            target,
            'SpecStripMergeResult',
          )
          .ok,
      'exitCode': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeResult>(
            target,
            'SpecStripMergeResult',
          )
          .exitCode,
      'report': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_13.SpecStripMergeResult>(
            target,
            'SpecStripMergeResult',
          )
          .report,
    },
    constructorSignatures: {
      '': 'const SpecStripMergeResult({required SpecDocument? document, required SpecStripOptions options, required bool stale, required List<SpecStripMergedValue> merged, required List<SpecStripMergeConflict> conflicts, required List<SpecStripMergeRefusal> refusals})',
    },
    getterSignatures: {
      'document': 'SpecDocument? get document',
      'options': 'SpecStripOptions get options',
      'stale': 'bool get stale',
      'merged': 'List<SpecStripMergedValue> get merged',
      'conflicts': 'List<SpecStripMergeConflict> get conflicts',
      'refusals': 'List<SpecStripMergeRefusal> get refusals',
      'ok': 'bool get ok',
      'exitCode': 'int get exitCode',
      'report': 'List<String> get report',
    },
  );
}

// =============================================================================
// SpecStripMerge Bridge
// =============================================================================

BridgedClass _createSpecStripMergeBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_13.SpecStripMerge,
    name: 'SpecStripMerge',
    isAssignable: (v) => v is $tom_som_dart_runtime_13.SpecStripMerge,
    isAbstract: true,
    constructors: {},
    staticMethods: {
      'merge': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'merge');
        final original = D4
            .getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
              positional,
              0,
              'original',
              'merge',
            );
        final edited = D4.getRequiredArg<String>(
          positional,
          1,
          'edited',
          'merge',
        );
        final model = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_22.SpecModel>(
              named,
              'model',
              'merge',
            );
        final schema = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_1.DocSpecsSchema?>(
              named,
              'schema',
            );
        final rootType = D4.getOptionalNamedArg<String?>(named, 'rootType');
        final options = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_13.SpecStripOptions?>(
              named,
              'options',
            );
        final currentRevision = D4.getOptionalNamedArg<String?>(
          named,
          'currentRevision',
        );
        final base = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_8.SpecDocument?>(
              named,
              'base',
            );
        final loadBaseRaw = named['loadBase'];
        final loadBase = loadBaseRaw == null
            ? null
            : (($tom_som_dart_runtime_13.SpecReadableSource p0) {
                    return D4.extractBridgedArg<
                          $tom_som_dart_runtime_8.SpecDocument?
                        >(
                          D4.callInterpreterCallback(visitor!, loadBaseRaw, [
                            p0,
                          ]),
                          'callback',
                          visitor,
                        )
                        as $tom_som_dart_runtime_8.SpecDocument?;
                  })
                  as $tom_som_dart_runtime_8.SpecDocument? Function(
                    $tom_som_dart_runtime_13.SpecReadableSource,
                  );
        final fileStem = D4.getOptionalNamedArg<String?>(named, 'fileStem');
        final documentFiles =
            named.containsKey('documentFiles') && named['documentFiles'] != null
            ? D4.coerceMap<String, String>(
                named['documentFiles'],
                'documentFiles',
              )
            : const <String, String>{};
        return $tom_som_dart_runtime_13.SpecStripMerge.merge(
          original,
          edited,
          model: model,
          schema: schema,
          rootType: rootType,
          options: options,
          currentRevision: currentRevision,
          base: base,
          loadBase: loadBase,
          fileStem: fileStem,
          documentFiles: documentFiles,
        );
      },
      'gitShowFile': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'gitShowFile');
        final commit = D4.getRequiredArg<String>(
          positional,
          0,
          'commit',
          'gitShowFile',
        );
        final path = D4.getRequiredArg<String>(
          positional,
          1,
          'path',
          'gitShowFile',
        );
        return $tom_som_dart_runtime_13.SpecStripMerge.gitShowFile(
          commit,
          path,
        );
      },
    },
    staticMethodSignatures: {
      'merge':
          'SpecStripMergeResult merge(SpecDocument original, String edited, {required SpecModel model, DocSpecsSchema? schema, String? rootType, SpecStripOptions? options, String? currentRevision, SpecDocument? base, SpecDocument? Function(SpecReadableSource source)? loadBase, String? fileStem, Map<String, String> documentFiles = const {}})',
      'gitShowFile': 'String? gitShowFile(String commit, String path)',
    },
  );
}

// =============================================================================
// SpecYamlFormatException Bridge
// =============================================================================

BridgedClass _createSpecYamlFormatExceptionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_14.SpecYamlFormatException,
    name: 'SpecYamlFormatException',
    isAssignable: (v) => v is $tom_som_dart_runtime_14.SpecYamlFormatException,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecYamlFormatException');
        final message = D4.getRequiredArg<String>(
          positional,
          0,
          'message',
          'SpecYamlFormatException',
        );
        return $tom_som_dart_runtime_14.SpecYamlFormatException(message);
      },
    },
    getters: {
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_14.SpecYamlFormatException>(
            target,
            'SpecYamlFormatException',
          )
          .message,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_14.SpecYamlFormatException>(
              target,
              'SpecYamlFormatException',
            );
        return t.toString();
      },
    },
    constructorSignatures: {'': 'SpecYamlFormatException(String message)'},
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {'message': 'String get message'},
  );
}

// =============================================================================
// SpecYamlContents Bridge
// =============================================================================

BridgedClass _createSpecYamlContentsBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_14.SpecYamlContents,
    name: 'SpecYamlContents',
    isAssignable: (v) => v is $tom_som_dart_runtime_14.SpecYamlContents,
    constructors: {
      '': (visitor, positional, named) {
        final document = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_8.SpecDocument>(
              named,
              'document',
              'SpecYamlContents',
            );
        final review = D4.getOptionalNamedArg<Map?>(named, 'review');
        final modelVersion = D4.getOptionalNamedArg<String?>(
          named,
          'modelVersion',
        );
        return $tom_som_dart_runtime_14.SpecYamlContents(
          document: document,
          review: review,
          modelVersion: modelVersion,
        );
      },
    },
    getters: {
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_14.SpecYamlContents>(
            target,
            'SpecYamlContents',
          )
          .document,
      'review': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_14.SpecYamlContents>(
            target,
            'SpecYamlContents',
          )
          .review,
      'modelVersion': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_14.SpecYamlContents>(
            target,
            'SpecYamlContents',
          )
          .modelVersion,
    },
    constructorSignatures: {
      '': 'SpecYamlContents({required SpecDocument document, Map? review, String? modelVersion})',
    },
    getterSignatures: {
      'document': 'SpecDocument get document',
      'review': 'Map? get review',
      'modelVersion': 'String? get modelVersion',
    },
  );
}

// =============================================================================
// SpecDocumentYaml Bridge
// =============================================================================

BridgedClass _createSpecDocumentYamlBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_14.SpecDocumentYaml,
    name: 'SpecDocumentYaml',
    isAssignable: (v) => v is $tom_som_dart_runtime_14.SpecDocumentYaml,
    constructors: {
      '': (visitor, positional, named) {
        return $tom_som_dart_runtime_14.SpecDocumentYaml();
      },
    },
    staticGetters: {
      'formatVersion': (visitor) =>
          $tom_som_dart_runtime_14.SpecDocumentYaml.formatVersion,
    },
    staticMethods: {
      'encode': (visitor, positional, named, typeArgs) {
        final document = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_8.SpecDocument>(
              named,
              'document',
              'encode',
            );
        final tree = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_19.SomMetaTree>(
              named,
              'tree',
              'encode',
            );
        final modelVersion = D4.getOptionalNamedArg<String?>(
          named,
          'modelVersion',
        );
        final review = D4.getOptionalNamedArg<Map?>(named, 'review');
        return $tom_som_dart_runtime_14.SpecDocumentYaml.encode(
          document: document,
          tree: tree,
          modelVersion: modelVersion,
          review: review,
        );
      },
      'writeReviewPass': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'writeReviewPass');
        final b = D4.getRequiredArg<StringBuffer>(
          positional,
          0,
          'b',
          'writeReviewPass',
        );
        final review = D4.getRequiredArg<Map>(
          positional,
          1,
          'review',
          'writeReviewPass',
        );
        return $tom_som_dart_runtime_14.SpecDocumentYaml.writeReviewPass(
          b,
          review,
        );
      },
      'reviewScalar': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'reviewScalar');
        final value = D4.getRequiredArg<Object>(
          positional,
          0,
          'value',
          'reviewScalar',
        );
        return $tom_som_dart_runtime_14.SpecDocumentYaml.reviewScalar(value);
      },
      'staleReviewPaths': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 3, 'staleReviewPaths');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'staleReviewPaths',
        );
        final document = D4
            .getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
              positional,
              1,
              'document',
              'staleReviewPaths',
            );
        final review = D4.getRequiredArg<Map>(
          positional,
          2,
          'review',
          'staleReviewPaths',
        );
        return $tom_som_dart_runtime_14.SpecDocumentYaml.staleReviewPaths(
          model,
          document,
          review,
        );
      },
      'rekeyReview': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'rekeyReview');
        final review = D4.getRequiredArg<Map>(
          positional,
          0,
          'review',
          'rekeyReview',
        );
        if (positional.length <= 1) {
          throw ArgumentError(
            'rekeyReview: Missing required argument "renamed" at position 1',
          );
        }
        final renamed = D4.coerceMap<String, String>(positional[1], 'renamed');
        return $tom_som_dart_runtime_14.SpecDocumentYaml.rekeyReview(
          review,
          renamed,
        );
      },
      'writeHeader': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'writeHeader');
        final b = D4.getRequiredArg<StringBuffer>(
          positional,
          0,
          'b',
          'writeHeader',
        );
        final modelVersion = D4.getOptionalNamedArg<String?>(
          named,
          'modelVersion',
        );
        return $tom_som_dart_runtime_14.SpecDocumentYaml.writeHeader(
          b,
          modelVersion: modelVersion,
        );
      },
      'nodeKey': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'nodeKey');
        final node = D4.getRequiredArg<$tom_som_dart_runtime_19.SomMetaNode>(
          positional,
          0,
          'node',
          'nodeKey',
        );
        return $tom_som_dart_runtime_14.SpecDocumentYaml.nodeKey(node);
      },
      'writeScalar': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 4, 'writeScalar');
        final b = D4.getRequiredArg<StringBuffer>(
          positional,
          0,
          'b',
          'writeScalar',
        );
        final keyIndent = D4.getRequiredArg<int>(
          positional,
          1,
          'keyIndent',
          'writeScalar',
        );
        final key = D4.getRequiredArg<String>(
          positional,
          2,
          'key',
          'writeScalar',
        );
        final value = D4.getRequiredArg<String>(
          positional,
          3,
          'value',
          'writeScalar',
        );
        return $tom_som_dart_runtime_14.SpecDocumentYaml.writeScalar(
          b,
          keyIndent,
          key,
          value,
        );
      },
      'yamlKey': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'yamlKey');
        final key = D4.getRequiredArg<String>(positional, 0, 'key', 'yamlKey');
        return $tom_som_dart_runtime_14.SpecDocumentYaml.yamlKey(key);
      },
      'plainKey': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'plainKey');
        final key = D4.getRequiredArg<String>(positional, 0, 'key', 'plainKey');
        return $tom_som_dart_runtime_14.SpecDocumentYaml.plainKey(key);
      },
      'dedupEmptyLines': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'dedupEmptyLines');
        final value = D4.getRequiredArg<String>(
          positional,
          0,
          'value',
          'dedupEmptyLines',
        );
        return $tom_som_dart_runtime_14.SpecDocumentYaml.dedupEmptyLines(value);
      },
      'decode': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 2, 'decode');
        final yaml = D4.getRequiredArg<String>(positional, 0, 'yaml', 'decode');
        final tree = D4.getRequiredArg<$tom_som_dart_runtime_19.SomMetaTree>(
          positional,
          1,
          'tree',
          'decode',
        );
        return $tom_som_dart_runtime_14.SpecDocumentYaml.decode(yaml, tree);
      },
    },
    constructorSignatures: {'': 'SpecDocumentYaml()'},
    staticMethodSignatures: {
      'encode':
          'String encode({required SpecDocument document, required SomMetaTree tree, String? modelVersion, Map? review})',
      'writeReviewPass': 'void writeReviewPass(StringBuffer b, Map review)',
      'reviewScalar': 'String reviewScalar(Object value)',
      'staleReviewPaths':
          'List<String> staleReviewPaths(SpecModel model, SpecDocument document, Map review)',
      'rekeyReview':
          'Map<String, dynamic> rekeyReview(Map review, Map<String, String> renamed)',
      'writeHeader': 'void writeHeader(StringBuffer b, {String? modelVersion})',
      'nodeKey': 'String nodeKey(SomMetaNode node)',
      'writeScalar':
          'void writeScalar(StringBuffer b, int keyIndent, String key, String value)',
      'yamlKey': 'String yamlKey(String key)',
      'plainKey': 'String plainKey(String key)',
      'dedupEmptyLines': 'String dedupEmptyLines(String value)',
      'decode': 'SpecYamlContents decode(String yaml, SomMetaTree tree)',
    },
    staticGetterSignatures: {'formatVersion': 'int get formatVersion'},
  );
}

// =============================================================================
// SpecEditor Bridge
// =============================================================================

BridgedClass _createSpecEditorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_15.SpecEditor,
    name: 'SpecEditor',
    isAssignable: (v) => v is $tom_som_dart_runtime_15.SpecEditor,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecEditor');
        final document = D4
            .getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
              positional,
              0,
              'document',
              'SpecEditor',
            );
        final reflection = D4
            .getRequiredArg<$tom_som_dart_runtime_28.SpecReflection>(
              positional,
              1,
              'reflection',
              'SpecEditor',
            );
        return $tom_som_dart_runtime_15.SpecEditor(document, reflection);
      },
      'forModel': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecEditor');
        final document = D4
            .getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
              positional,
              0,
              'document',
              'SpecEditor',
            );
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          1,
          'model',
          'SpecEditor',
        );
        return $tom_som_dart_runtime_15.SpecEditor.forModel(document, model);
      },
    },
    getters: {
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_15.SpecEditor>(
            target,
            'SpecEditor',
          )
          .document,
      'reflection': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_15.SpecEditor>(
            target,
            'SpecEditor',
          )
          .reflection,
    },
    methods: {
      'resolve': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_15.SpecEditor>(
          target,
          'SpecEditor',
        );
        D4.requireMinArgs(positional, 1, 'resolve');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'resolve',
        );
        return t.resolve(path);
      },
      'value': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_15.SpecEditor>(
          target,
          'SpecEditor',
        );
        D4.requireMinArgs(positional, 1, 'value');
        final path = D4.getRequiredArg<String>(positional, 0, 'path', 'value');
        return t.value(path);
      },
      'setValue': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_15.SpecEditor>(
          target,
          'SpecEditor',
        );
        D4.requireMinArgs(positional, 2, 'setValue');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'setValue',
        );
        final v = D4.getRequiredArg<Object?>(positional, 1, 'v', 'setValue');
        t.setValue(path, v);
        return null;
      },
      'headline': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_15.SpecEditor>(
          target,
          'SpecEditor',
        );
        D4.requireMinArgs(positional, 1, 'headline');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'headline',
        );
        return t.headline(path);
      },
      'setHeadline': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_15.SpecEditor>(
          target,
          'SpecEditor',
        );
        D4.requireMinArgs(positional, 2, 'setHeadline');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'setHeadline',
        );
        final value = D4.getRequiredArg<String?>(
          positional,
          1,
          'value',
          'setHeadline',
        );
        t.setHeadline(path, value);
        return null;
      },
      'formValue': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_15.SpecEditor>(
          target,
          'SpecEditor',
        );
        D4.requireMinArgs(positional, 2, 'formValue');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'formValue',
        );
        final field = D4.getRequiredArg<String>(
          positional,
          1,
          'field',
          'formValue',
        );
        return t.formValue(path, field);
      },
      'setFormValue': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_15.SpecEditor>(
          target,
          'SpecEditor',
        );
        D4.requireMinArgs(positional, 3, 'setFormValue');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'setFormValue',
        );
        final field = D4.getRequiredArg<String>(
          positional,
          1,
          'field',
          'setFormValue',
        );
        final v = D4.getRequiredArg<Object?>(
          positional,
          2,
          'v',
          'setFormValue',
        );
        t.setFormValue(path, field, v);
        return null;
      },
      'formFields': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_15.SpecEditor>(
          target,
          'SpecEditor',
        );
        D4.requireMinArgs(positional, 1, 'formFields');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'formFields',
        );
        return t.formFields(path);
      },
      'addListItem': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_15.SpecEditor>(
          target,
          'SpecEditor',
        );
        D4.requireMinArgs(positional, 1, 'addListItem');
        final listPath = D4.getRequiredArg<String>(
          positional,
          0,
          'listPath',
          'addListItem',
        );
        final sectionId = D4.getOptionalNamedArg<String?>(named, 'sectionId');
        final now = D4.getOptionalNamedArg<DateTime?>(named, 'now');
        return t.addListItem(listPath, sectionId: sectionId, now: now);
      },
      'removeListItem': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_15.SpecEditor>(
          target,
          'SpecEditor',
        );
        D4.requireMinArgs(positional, 1, 'removeListItem');
        final itemPath = D4.getRequiredArg<String>(
          positional,
          0,
          'itemPath',
          'removeListItem',
        );
        return t.removeListItem(itemPath);
      },
      'clearSection': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_15.SpecEditor>(
          target,
          'SpecEditor',
        );
        D4.requireMinArgs(positional, 1, 'clearSection');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'clearSection',
        );
        t.clearSection(path);
        return null;
      },
    },
    constructorSignatures: {
      '': 'SpecEditor(SpecDocument document, SpecReflection reflection)',
      'forModel': 'SpecEditor.forModel(SpecDocument document, SpecModel model)',
    },
    methodSignatures: {
      'resolve': 'SpecResolution resolve(String path)',
      'value': 'Object? value(String path)',
      'setValue': 'void setValue(String path, Object? v)',
      'headline': 'String? headline(String path)',
      'setHeadline': 'void setHeadline(String path, String? value)',
      'formValue': 'Object? formValue(String path, String field)',
      'setFormValue': 'void setFormValue(String path, String field, Object? v)',
      'formFields': 'List<FormFieldSpec> formFields(String path)',
      'addListItem':
          'String addListItem(String listPath, {String? sectionId, DateTime? now})',
      'removeListItem': 'bool removeListItem(String itemPath)',
      'clearSection': 'void clearSection(String path)',
    },
    getterSignatures: {
      'document': 'SpecDocument get document',
      'reflection': 'SpecReflection get reflection',
    },
  );
}

// =============================================================================
// SomContentTypeMeta Bridge
// =============================================================================

BridgedClass _createSomContentTypeMetaBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_19.SomContentTypeMeta,
    name: 'SomContentTypeMeta',
    isAssignable: (v) => v is $tom_som_dart_runtime_19.SomContentTypeMeta,
    constructors: {
      '': (visitor, positional, named) {
        final type = D4.getRequiredNamedArg<String>(
          named,
          'type',
          'SomContentTypeMeta',
        );
        final description = D4.getRequiredNamedArg<String>(
          named,
          'description',
          'SomContentTypeMeta',
        );
        final mediaType = D4.getOptionalNamedArg<String?>(named, 'mediaType');
        final schema = D4.getOptionalNamedArg<String?>(named, 'schema');
        final shape = D4.getOptionalNamedArg<String?>(named, 'shape');
        final itemKey = D4.getOptionalNamedArg<String?>(named, 'itemKey');
        return $tom_som_dart_runtime_19.SomContentTypeMeta(
          type: type,
          description: description,
          mediaType: mediaType,
          schema: schema,
          shape: shape,
          itemKey: itemKey,
        );
      },
    },
    getters: {
      'type': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomContentTypeMeta>(
            target,
            'SomContentTypeMeta',
          )
          .type,
      'description': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomContentTypeMeta>(
            target,
            'SomContentTypeMeta',
          )
          .description,
      'mediaType': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomContentTypeMeta>(
            target,
            'SomContentTypeMeta',
          )
          .mediaType,
      'schema': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomContentTypeMeta>(
            target,
            'SomContentTypeMeta',
          )
          .schema,
      'shape': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomContentTypeMeta>(
            target,
            'SomContentTypeMeta',
          )
          .shape,
      'itemKey': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomContentTypeMeta>(
            target,
            'SomContentTypeMeta',
          )
          .itemKey,
      'isEmbedded': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomContentTypeMeta>(
            target,
            'SomContentTypeMeta',
          )
          .isEmbedded,
    },
    constructorSignatures: {
      '': 'const SomContentTypeMeta({required String type, required String description, String? mediaType, String? schema, String? shape, String? itemKey})',
    },
    getterSignatures: {
      'type': 'String get type',
      'description': 'String get description',
      'mediaType': 'String? get mediaType',
      'schema': 'String? get schema',
      'shape': 'String? get shape',
      'itemKey': 'String? get itemKey',
      'isEmbedded': 'bool get isEmbedded',
    },
  );
}

// =============================================================================
// SomFormFieldMeta Bridge
// =============================================================================

BridgedClass _createSomFormFieldMetaBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_19.SomFormFieldMeta,
    name: 'SomFormFieldMeta',
    isAssignable: (v) => v is $tom_som_dart_runtime_19.SomFormFieldMeta,
    constructors: {
      '': (visitor, positional, named) {
        final name = D4.getRequiredNamedArg<String>(
          named,
          'name',
          'SomFormFieldMeta',
        );
        final typeName = D4.getRequiredNamedArg<String>(
          named,
          'typeName',
          'SomFormFieldMeta',
        );
        final description = D4.getOptionalNamedArg<String?>(
          named,
          'description',
        );
        final required = D4.getNamedArgWithDefault<bool>(
          named,
          'required',
          false,
        );
        final hint = D4.getOptionalNamedArg<String?>(named, 'hint');
        final order = D4.getRequiredNamedArg<int>(
          named,
          'order',
          'SomFormFieldMeta',
        );
        final enumValues =
            named.containsKey('enumValues') && named['enumValues'] != null
            ? D4.coerceList<String>(named['enumValues'], 'enumValues')
            : const <String>[];
        final refersTo =
            named.containsKey('refersTo') && named['refersTo'] != null
            ? D4.coerceList<String>(named['refersTo'], 'refersTo')
            : const <String>[];
        final code = D4.getNamedArgWithDefault<bool>(named, 'code', false);
        final multiParagraph = D4.getNamedArgWithDefault<bool>(
          named,
          'multiParagraph',
          false,
        );
        final deprecated = D4.getOptionalNamedArg<String?>(named, 'deprecated');
        return $tom_som_dart_runtime_19.SomFormFieldMeta(
          name: name,
          typeName: typeName,
          description: description,
          required: required,
          hint: hint,
          order: order,
          enumValues: enumValues,
          refersTo: refersTo,
          code: code,
          multiParagraph: multiParagraph,
          deprecated: deprecated,
        );
      },
    },
    getters: {
      'name': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomFormFieldMeta>(
            target,
            'SomFormFieldMeta',
          )
          .name,
      'typeName': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomFormFieldMeta>(
            target,
            'SomFormFieldMeta',
          )
          .typeName,
      'description': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomFormFieldMeta>(
            target,
            'SomFormFieldMeta',
          )
          .description,
      'required': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomFormFieldMeta>(
            target,
            'SomFormFieldMeta',
          )
          .required,
      'hint': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomFormFieldMeta>(
            target,
            'SomFormFieldMeta',
          )
          .hint,
      'order': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomFormFieldMeta>(
            target,
            'SomFormFieldMeta',
          )
          .order,
      'enumValues': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomFormFieldMeta>(
            target,
            'SomFormFieldMeta',
          )
          .enumValues,
      'refersTo': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomFormFieldMeta>(
            target,
            'SomFormFieldMeta',
          )
          .refersTo,
      'code': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomFormFieldMeta>(
            target,
            'SomFormFieldMeta',
          )
          .code,
      'multiParagraph': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomFormFieldMeta>(
            target,
            'SomFormFieldMeta',
          )
          .multiParagraph,
      'deprecated': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomFormFieldMeta>(
            target,
            'SomFormFieldMeta',
          )
          .deprecated,
    },
    constructorSignatures: {
      '': 'const SomFormFieldMeta({required String name, required String typeName, String? description, bool required = false, String? hint, required int order, List<String> enumValues = const [], List<String> refersTo = const [], bool code = false, bool multiParagraph = false, String? deprecated})',
    },
    getterSignatures: {
      'name': 'String get name',
      'typeName': 'String get typeName',
      'description': 'String? get description',
      'required': 'bool get required',
      'hint': 'String? get hint',
      'order': 'int get order',
      'enumValues': 'List<String> get enumValues',
      'refersTo': 'List<String> get refersTo',
      'code': 'bool get code',
      'multiParagraph': 'bool get multiParagraph',
      'deprecated': 'String? get deprecated',
    },
  );
}

// =============================================================================
// SomFormMeta Bridge
// =============================================================================

BridgedClass _createSomFormMetaBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_19.SomFormMeta,
    name: 'SomFormMeta',
    isAssignable: (v) => v is $tom_som_dart_runtime_19.SomFormMeta,
    constructors: {
      '': (visitor, positional, named) {
        if (!named.containsKey('fields') || named['fields'] == null) {
          throw ArgumentError(
            'SomFormMeta: Missing required named argument "fields"',
          );
        }
        final fields = D4.coerceList<$tom_som_dart_runtime_19.SomFormFieldMeta>(
          named['fields'],
          'fields',
        );
        return $tom_som_dart_runtime_19.SomFormMeta(fields: fields);
      },
    },
    getters: {
      'fields': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomFormMeta>(
            target,
            'SomFormMeta',
          )
          .fields,
    },
    methods: {
      'fieldNamed': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_19.SomFormMeta>(
          target,
          'SomFormMeta',
        );
        D4.requireMinArgs(positional, 1, 'fieldNamed');
        final name = D4.getRequiredArg<String>(
          positional,
          0,
          'name',
          'fieldNamed',
        );
        return t.fieldNamed(name);
      },
    },
    constructorSignatures: {
      '': 'const SomFormMeta({required List<SomFormFieldMeta> fields})',
    },
    methodSignatures: {
      'fieldNamed': 'SomFormFieldMeta? fieldNamed(String name)',
    },
    getterSignatures: {'fields': 'List<SomFormFieldMeta> get fields'},
  );
}

// =============================================================================
// SomDocMeta Bridge
// =============================================================================

BridgedClass _createSomDocMetaBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_19.SomDocMeta,
    name: 'SomDocMeta',
    isAssignable: (v) => v is $tom_som_dart_runtime_19.SomDocMeta,
    constructors: {
      '': (visitor, positional, named) {
        final name = D4.getRequiredNamedArg<String>(
          named,
          'name',
          'SomDocMeta',
        );
        final description = D4.getRequiredNamedArg<String>(
          named,
          'description',
          'SomDocMeta',
        );
        final basedOn = named.containsKey('basedOn') && named['basedOn'] != null
            ? D4.coerceList<String>(named['basedOn'], 'basedOn')
            : const <String>[];
        return $tom_som_dart_runtime_19.SomDocMeta(
          name: name,
          description: description,
          basedOn: basedOn,
        );
      },
    },
    getters: {
      'name': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomDocMeta>(
            target,
            'SomDocMeta',
          )
          .name,
      'description': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomDocMeta>(
            target,
            'SomDocMeta',
          )
          .description,
      'basedOn': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomDocMeta>(
            target,
            'SomDocMeta',
          )
          .basedOn,
    },
    constructorSignatures: {
      '': 'const SomDocMeta({required String name, required String description, List<String> basedOn = const []})',
    },
    getterSignatures: {
      'name': 'String get name',
      'description': 'String get description',
      'basedOn': 'List<String> get basedOn',
    },
  );
}

// =============================================================================
// SomMetaExtra Bridge
// =============================================================================

BridgedClass _createSomMetaExtraBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_19.SomMetaExtra,
    name: 'SomMetaExtra',
    isAssignable: (v) => v is $tom_som_dart_runtime_19.SomMetaExtra,
    constructors: {
      '': (visitor, positional, named) {
        final annotation = D4.getRequiredNamedArg<String>(
          named,
          'annotation',
          'SomMetaExtra',
        );
        final args = named.containsKey('args') && named['args'] != null
            ? D4.coerceMap<String, Object?>(named['args'], 'args')
            : const <String, Object?>{};
        return $tom_som_dart_runtime_19.SomMetaExtra(
          annotation: annotation,
          args: args,
        );
      },
    },
    getters: {
      'annotation': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaExtra>(
            target,
            'SomMetaExtra',
          )
          .annotation,
      'args': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaExtra>(
            target,
            'SomMetaExtra',
          )
          .args,
    },
    constructorSignatures: {
      '': 'const SomMetaExtra({required String annotation, Map<String, Object?> args = const {}})',
    },
    getterSignatures: {
      'annotation': 'String get annotation',
      'args': 'Map<String, Object?> get args',
    },
  );
}

// =============================================================================
// SomMetaNode Bridge
// =============================================================================

BridgedClass _createSomMetaNodeBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_19.SomMetaNode,
    name: 'SomMetaNode',
    isAssignable: (v) => v is $tom_som_dart_runtime_19.SomMetaNode,
    constructors: {
      '': (visitor, positional, named) {
        final className = D4.getRequiredNamedArg<String>(
          named,
          'className',
          'SomMetaNode',
        );
        final memberName = D4.getOptionalNamedArg<String?>(named, 'memberName');
        final sectionId = D4.getOptionalNamedArg<String?>(named, 'sectionId');
        final classSectionId = D4.getOptionalNamedArg<String?>(
          named,
          'classSectionId',
        );
        final sectionIdPattern = D4.getOptionalNamedArg<String?>(
          named,
          'sectionIdPattern',
        );
        final kind = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_19.SomMetaKind>(
              named,
              'kind',
              'SomMetaNode',
            );
        final typeName = D4.getRequiredNamedArg<String>(
          named,
          'typeName',
          'SomMetaNode',
        );
        final serializationOrder = D4.getOptionalNamedArg<int?>(
          named,
          'serializationOrder',
        );
        final min = D4.getOptionalNamedArg<int?>(named, 'min');
        final unused = D4.getNamedArgWithDefault<bool>(named, 'unused', false);
        final contentType = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_19.SomContentTypeMeta?>(
              named,
              'contentType',
            );
        final contentHelp = D4.getOptionalNamedArg<String?>(
          named,
          'contentHelp',
        );
        final headline = D4.getOptionalNamedArg<String?>(named, 'headline');
        final comment = D4.getOptionalNamedArg<String?>(named, 'comment');
        final docComment = D4.getOptionalNamedArg<String?>(named, 'docComment');
        final classDocComment = D4.getOptionalNamedArg<String?>(
          named,
          'classDocComment',
        );
        final form = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_19.SomFormMeta?>(
              named,
              'form',
            );
        final document = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_19.SomDocMeta?>(
              named,
              'document',
            );
        final mapsTo = D4.getOptionalNamedArg<String?>(named, 'mapsTo');
        final detailedIn = D4.getOptionalNamedArg<String?>(named, 'detailedIn');
        final extra = named.containsKey('extra') && named['extra'] != null
            ? D4.coerceList<$tom_som_dart_runtime_19.SomMetaExtra>(
                named['extra'],
                'extra',
              )
            : const <$tom_som_dart_runtime_19.SomMetaExtra>[];
        final recursive = D4.getNamedArgWithDefault<bool>(
          named,
          'recursive',
          false,
        );
        final children =
            named.containsKey('children') && named['children'] != null
            ? D4.coerceList<$tom_som_dart_runtime_19.SomMetaNode>(
                named['children'],
                'children',
              )
            : const <$tom_som_dart_runtime_19.SomMetaNode>[];
        final elementNode = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_19.SomMetaNode?>(
              named,
              'elementNode',
            );
        return $tom_som_dart_runtime_19.SomMetaNode(
          className: className,
          memberName: memberName,
          sectionId: sectionId,
          classSectionId: classSectionId,
          sectionIdPattern: sectionIdPattern,
          kind: kind,
          typeName: typeName,
          serializationOrder: serializationOrder,
          min: min,
          unused: unused,
          contentType: contentType,
          contentHelp: contentHelp,
          headline: headline,
          comment: comment,
          docComment: docComment,
          classDocComment: classDocComment,
          form: form,
          document: document,
          mapsTo: mapsTo,
          detailedIn: detailedIn,
          extra: extra,
          recursive: recursive,
          children: children,
          elementNode: elementNode,
        );
      },
    },
    getters: {
      'className': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .className,
      'memberName': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .memberName,
      'sectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .sectionId,
      'classSectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .classSectionId,
      'sectionIdPattern': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .sectionIdPattern,
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .kind,
      'typeName': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .typeName,
      'serializationOrder': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .serializationOrder,
      'min': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .min,
      'unused': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .unused,
      'contentType': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .contentType,
      'contentHelp': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .contentHelp,
      'headline': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .headline,
      'comment': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .comment,
      'docComment': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .docComment,
      'classDocComment': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .classDocComment,
      'form': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .form,
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .document,
      'mapsTo': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .mapsTo,
      'detailedIn': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .detailedIn,
      'extra': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .extra,
      'recursive': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .recursive,
      'children': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .children,
      'elementNode': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .elementNode,
      'tree': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .tree,
      'parent': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .parent,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .path,
      'segment': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .segment,
      'debugName': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
            target,
            'SomMetaNode',
          )
          .debugName,
    },
    methods: {
      'itemPath': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
          target,
          'SomMetaNode',
        );
        D4.requireMinArgs(positional, 1, 'itemPath');
        final seq = D4.getRequiredArg<int>(positional, 0, 'seq', 'itemPath');
        return t.itemPath(seq);
      },
      'childByMember': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
          target,
          'SomMetaNode',
        );
        D4.requireMinArgs(positional, 1, 'childByMember');
        final name = D4.getRequiredArg<String>(
          positional,
          0,
          'name',
          'childByMember',
        );
        return t.childByMember(name);
      },
      'childBySegment': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_19.SomMetaNode>(
          target,
          'SomMetaNode',
        );
        D4.requireMinArgs(positional, 1, 'childBySegment');
        final seg = D4.getRequiredArg<String>(
          positional,
          0,
          'seg',
          'childBySegment',
        );
        return t.childBySegment(seg);
      },
    },
    constructorSignatures: {
      '': 'SomMetaNode({required String className, String? memberName, String? sectionId, String? classSectionId, String? sectionIdPattern, required SomMetaKind kind, required String typeName, int? serializationOrder, int? min, bool unused = false, SomContentTypeMeta? contentType, String? contentHelp, String? headline, String? comment, String? docComment, String? classDocComment, SomFormMeta? form, SomDocMeta? document, String? mapsTo, String? detailedIn, List<SomMetaExtra> extra = const [], bool recursive = false, List<SomMetaNode> children = const [], SomMetaNode? elementNode})',
    },
    methodSignatures: {
      'itemPath': 'String itemPath(int seq)',
      'childByMember': 'SomMetaNode? childByMember(String name)',
      'childBySegment': 'SomMetaNode? childBySegment(String seg)',
    },
    getterSignatures: {
      'className': 'String get className',
      'memberName': 'String? get memberName',
      'sectionId': 'String? get sectionId',
      'classSectionId': 'String? get classSectionId',
      'sectionIdPattern': 'String? get sectionIdPattern',
      'kind': 'SomMetaKind get kind',
      'typeName': 'String get typeName',
      'serializationOrder': 'int? get serializationOrder',
      'min': 'int? get min',
      'unused': 'bool get unused',
      'contentType': 'SomContentTypeMeta? get contentType',
      'contentHelp': 'String? get contentHelp',
      'headline': 'String? get headline',
      'comment': 'String? get comment',
      'docComment': 'String? get docComment',
      'classDocComment': 'String? get classDocComment',
      'form': 'SomFormMeta? get form',
      'document': 'SomDocMeta? get document',
      'mapsTo': 'String? get mapsTo',
      'detailedIn': 'String? get detailedIn',
      'extra': 'List<SomMetaExtra> get extra',
      'recursive': 'bool get recursive',
      'children': 'List<SomMetaNode> get children',
      'elementNode': 'SomMetaNode? get elementNode',
      'tree': 'SomMetaTree get tree',
      'parent': 'SomMetaNode? get parent',
      'path': 'String? get path',
      'segment': 'String get segment',
      'debugName': 'String get debugName',
    },
  );
}

// =============================================================================
// SomMetaTree Bridge
// =============================================================================

BridgedClass _createSomMetaTreeBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_19.SomMetaTree,
    name: 'SomMetaTree',
    isAssignable: (v) => v is $tom_som_dart_runtime_19.SomMetaTree,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SomMetaTree');
        final root = D4.getRequiredArg<$tom_som_dart_runtime_19.SomMetaNode>(
          positional,
          0,
          'root',
          'SomMetaTree',
        );
        return $tom_som_dart_runtime_19.SomMetaTree(root);
      },
    },
    getters: {
      'root': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaTree>(
            target,
            'SomMetaTree',
          )
          .root,
      'allNodes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaTree>(
            target,
            'SomMetaTree',
          )
          .allNodes,
    },
    methods: {
      'allById': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_19.SomMetaTree>(
          target,
          'SomMetaTree',
        );
        D4.requireMinArgs(positional, 1, 'allById');
        final sectionId = D4.getRequiredArg<String>(
          positional,
          0,
          'sectionId',
          'allById',
        );
        return t.allById(sectionId);
      },
      'byId': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_19.SomMetaTree>(
          target,
          'SomMetaTree',
        );
        D4.requireMinArgs(positional, 1, 'byId');
        final sectionId = D4.getRequiredArg<String>(
          positional,
          0,
          'sectionId',
          'byId',
        );
        return t.byId(sectionId);
      },
      'byPath': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_19.SomMetaTree>(
          target,
          'SomMetaTree',
        );
        D4.requireMinArgs(positional, 1, 'byPath');
        final path = D4.getRequiredArg<String>(positional, 0, 'path', 'byPath');
        return t.byPath(path);
      },
    },
    constructorSignatures: {'': 'SomMetaTree(SomMetaNode root)'},
    methodSignatures: {
      'allById': 'List<SomMetaNode> allById(String sectionId)',
      'byId': 'SomMetaNode? byId(String sectionId)',
      'byPath': 'SomMetaNode? byPath(String path)',
    },
    getterSignatures: {
      'root': 'SomMetaNode get root',
      'allNodes': 'Iterable<SomMetaNode> get allNodes',
    },
  );
}

// =============================================================================
// SomMetaRef Bridge
// =============================================================================

BridgedClass _createSomMetaRefBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_19.SomMetaRef,
    name: 'SomMetaRef',
    isAssignable: (v) => v is $tom_som_dart_runtime_19.SomMetaRef,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SomMetaRef');
        final tree = D4.getRequiredArg<$tom_som_dart_runtime_19.SomMetaTree>(
          positional,
          0,
          'tree',
          'SomMetaRef',
        );
        final path = D4.getRequiredArg<String>(
          positional,
          1,
          'path',
          'SomMetaRef',
        );
        return $tom_som_dart_runtime_19.SomMetaRef(tree, path);
      },
    },
    getters: {
      'tree': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaRef>(
            target,
            'SomMetaRef',
          )
          .tree,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaRef>(
            target,
            'SomMetaRef',
          )
          .path,
      'meta': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomMetaRef>(
            target,
            'SomMetaRef',
          )
          .meta,
    },
    constructorSignatures: {'': 'SomMetaRef(SomMetaTree tree, String path)'},
    getterSignatures: {
      'tree': 'SomMetaTree get tree',
      'path': 'String get path',
      'meta': 'SomMetaNode get meta',
    },
  );
}

// =============================================================================
// SomListMetaRef Bridge
// =============================================================================

BridgedClass _createSomListMetaRefBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_19.SomListMetaRef,
    name: 'SomListMetaRef',
    isAssignable: (v) => v is $tom_som_dart_runtime_19.SomListMetaRef,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 3, 'SomListMetaRef');
        final tree = D4.getRequiredArg<$tom_som_dart_runtime_19.SomMetaTree>(
          positional,
          0,
          'tree',
          'SomListMetaRef',
        );
        final path = D4.getRequiredArg<String>(
          positional,
          1,
          'path',
          'SomListMetaRef',
        );
        if (positional.length <= 2) {
          throw ArgumentError(
            'SomListMetaRef: Missing required argument "_element" at position 2',
          );
        }
        final elementRaw = positional[2];
        return $tom_som_dart_runtime_19.SomListMetaRef(tree, path, (
          $tom_som_dart_runtime_19.SomMetaTree p0,
          String p1,
        ) {
          return D4.castCallbackResult<dynamic>(
            D4.callInterpreterCallback(visitor!, elementRaw, [p0, p1]),
          );
        });
      },
    },
    getters: {
      'tree': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomListMetaRef>(
            target,
            'SomListMetaRef',
          )
          .tree,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomListMetaRef>(
            target,
            'SomListMetaRef',
          )
          .path,
      'meta': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_19.SomListMetaRef>(
            target,
            'SomListMetaRef',
          )
          .meta,
    },
    methods: {
      'item': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_19.SomListMetaRef>(
          target,
          'SomListMetaRef',
        );
        D4.requireMinArgs(positional, 1, 'item');
        final seq = D4.getRequiredArg<int>(positional, 0, 'seq', 'item');
        return t.item(seq);
      },
    },
    constructorSignatures: {
      '': 'SomListMetaRef(SomMetaTree tree, String path, E Function(SomMetaTree tree, String path) _element)',
    },
    methodSignatures: {'item': 'E item(int seq)'},
    getterSignatures: {
      'tree': 'SomMetaTree get tree',
      'path': 'String get path',
      'meta': 'SomMetaNode get meta',
    },
  );
}

// =============================================================================
// SpecAnnotation Bridge
// =============================================================================

BridgedClass _createSpecAnnotationBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.SpecAnnotation,
    name: 'SpecAnnotation',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.SpecAnnotation,
    constructors: {
      '': (visitor, positional, named) {
        final name = D4.getRequiredNamedArg<String>(
          named,
          'name',
          'SpecAnnotation',
        );
        final arguments =
            named.containsKey('arguments') && named['arguments'] != null
            ? D4.coerceMap<String, Object?>(named['arguments'], 'arguments')
            : const <String, Object?>{};
        return $tom_som_dart_runtime_22.SpecAnnotation(
          name: name,
          arguments: arguments,
        );
      },
      'fromJson': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecAnnotation');
        if (positional.isEmpty) {
          throw ArgumentError(
            'SpecAnnotation: Missing required argument "j" at position 0',
          );
        }
        final j = D4.coerceMap<String, dynamic>(positional[0], 'j');
        return $tom_som_dart_runtime_22.SpecAnnotation.fromJson(j);
      },
    },
    getters: {
      'name': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecAnnotation>(
            target,
            'SpecAnnotation',
          )
          .name,
      'arguments': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecAnnotation>(
            target,
            'SpecAnnotation',
          )
          .arguments,
    },
    methods: {
      'argument': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecAnnotation>(
          target,
          'SpecAnnotation',
        );
        D4.requireMinArgs(positional, 1, 'argument');
        final key = D4.getRequiredArg<String>(positional, 0, 'key', 'argument');
        return t.argument(key);
      },
    },
    staticMethods: {
      'listFromJson': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'listFromJson');
        final raw = D4.getRequiredArg<Object?>(
          positional,
          0,
          'raw',
          'listFromJson',
        );
        return $tom_som_dart_runtime_22.SpecAnnotation.listFromJson(raw);
      },
    },
    constructorSignatures: {
      '': 'const SpecAnnotation({required String name, Map<String, Object?> arguments = const {}})',
      'fromJson': 'factory SpecAnnotation.fromJson(Map<String, dynamic> j)',
    },
    methodSignatures: {'argument': 'Object? argument(String key)'},
    getterSignatures: {
      'name': 'String get name',
      'arguments': 'Map<String, Object?> get arguments',
    },
    staticMethodSignatures: {
      'listFromJson': 'List<SpecAnnotation> listFromJson(Object? raw)',
    },
  );
}

// =============================================================================
// FormFieldSpec Bridge
// =============================================================================

BridgedClass _createFormFieldSpecBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.FormFieldSpec,
    name: 'FormFieldSpec',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.FormFieldSpec,
    constructors: {
      '': (visitor, positional, named) {
        final name = D4.getRequiredNamedArg<String>(
          named,
          'name',
          'FormFieldSpec',
        );
        final label = D4.getRequiredNamedArg<String>(
          named,
          'label',
          'FormFieldSpec',
        );
        final type = D4.getRequiredNamedArg<String>(
          named,
          'type',
          'FormFieldSpec',
        );
        final hint = D4.getOptionalNamedArg<String?>(named, 'hint');
        final required = D4.getNamedArgWithDefault<bool>(
          named,
          'required',
          false,
        );
        final enumValues =
            named.containsKey('enumValues') && named['enumValues'] != null
            ? D4.coerceList<String>(named['enumValues'], 'enumValues')
            : const <String>[];
        final enumValueDocs =
            named.containsKey('enumValueDocs') && named['enumValueDocs'] != null
            ? D4.coerceMap<String, String>(
                named['enumValueDocs'],
                'enumValueDocs',
              )
            : const <String, String>{};
        final refersTo =
            named.containsKey('refersTo') && named['refersTo'] != null
            ? D4.coerceList<String>(named['refersTo'], 'refersTo')
            : const <String>[];
        final countOf = named.containsKey('countOf') && named['countOf'] != null
            ? D4.coerceList<String>(named['countOf'], 'countOf')
            : const <String>[];
        final multiple = D4.getNamedArgWithDefault<bool>(
          named,
          'multiple',
          false,
        );
        final productOf =
            named.containsKey('productOf') && named['productOf'] != null
            ? D4.coerceList<String>(named['productOf'], 'productOf')
            : const <String>[];
        final rankOf = D4.getOptionalNamedArg<String?>(named, 'rankOf');
        final code = D4.getNamedArgWithDefault<bool>(named, 'code', false);
        final multiParagraph = D4.getNamedArgWithDefault<bool>(
          named,
          'multiParagraph',
          false,
        );
        final derivedFrom = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_22.SpecDerivation?>(
              named,
              'derivedFrom',
            );
        final inverseOf = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_22.SpecInverseOf?>(
              named,
              'inverseOf',
            );
        final summaryOf = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_22.SpecSummaryOf?>(
              named,
              'summaryOf',
            );
        final deprecated = D4.getOptionalNamedArg<String?>(named, 'deprecated');
        return $tom_som_dart_runtime_22.FormFieldSpec(
          name: name,
          label: label,
          type: type,
          hint: hint,
          required: required,
          enumValues: enumValues,
          enumValueDocs: enumValueDocs,
          refersTo: refersTo,
          countOf: countOf,
          multiple: multiple,
          productOf: productOf,
          rankOf: rankOf,
          code: code,
          multiParagraph: multiParagraph,
          derivedFrom: derivedFrom,
          inverseOf: inverseOf,
          summaryOf: summaryOf,
          deprecated: deprecated,
        );
      },
      'fromJson': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'FormFieldSpec');
        if (positional.isEmpty) {
          throw ArgumentError(
            'FormFieldSpec: Missing required argument "j" at position 0',
          );
        }
        final j = D4.coerceMap<String, dynamic>(positional[0], 'j');
        return $tom_som_dart_runtime_22.FormFieldSpec.fromJson(j);
      },
    },
    getters: {
      'name': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .name,
      'label': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .label,
      'hint': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .hint,
      'type': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .type,
      'required': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .required,
      'enumValues': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .enumValues,
      'enumValueDocs': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .enumValueDocs,
      'refersTo': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .refersTo,
      'countOf': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .countOf,
      'multiple': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .multiple,
      'productOf': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .productOf,
      'rankOf': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .rankOf,
      'code': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .code,
      'multiParagraph': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .multiParagraph,
      'derivedFrom': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .derivedFrom,
      'inverseOf': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .inverseOf,
      'summaryOf': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .summaryOf,
      'deprecated': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .deprecated,
      'isDeprecated': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.FormFieldSpec>(
            target,
            'FormFieldSpec',
          )
          .isDeprecated,
    },
    constructorSignatures: {
      '': 'FormFieldSpec({required String name, required String label, required String type, String? hint, bool required = false, List<String> enumValues = const [], Map<String, String> enumValueDocs = const {}, List<String> refersTo = const [], List<String> countOf = const [], bool multiple = false, List<String> productOf = const [], String? rankOf, bool code = false, bool multiParagraph = false, SpecDerivation? derivedFrom, SpecInverseOf? inverseOf, SpecSummaryOf? summaryOf, String? deprecated})',
      'fromJson': 'factory FormFieldSpec.fromJson(Map<String, dynamic> j)',
    },
    getterSignatures: {
      'name': 'String get name',
      'label': 'String get label',
      'hint': 'String? get hint',
      'type': 'String get type',
      'required': 'bool get required',
      'enumValues': 'List<String> get enumValues',
      'enumValueDocs': 'Map<String, String> get enumValueDocs',
      'refersTo': 'List<String> get refersTo',
      'countOf': 'List<String> get countOf',
      'multiple': 'bool get multiple',
      'productOf': 'List<String> get productOf',
      'rankOf': 'String? get rankOf',
      'code': 'bool get code',
      'multiParagraph': 'bool get multiParagraph',
      'derivedFrom': 'SpecDerivation? get derivedFrom',
      'inverseOf': 'SpecInverseOf? get inverseOf',
      'summaryOf': 'SpecSummaryOf? get summaryOf',
      'deprecated': 'String? get deprecated',
      'isDeprecated': 'bool get isDeprecated',
    },
  );
}

// =============================================================================
// KindLink Bridge
// =============================================================================

BridgedClass _createKindLinkBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.KindLink,
    name: 'KindLink',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.KindLink,
    constructors: {
      '': (visitor, positional, named) {
        final kinds = named.containsKey('kinds') && named['kinds'] != null
            ? D4.coerceList<String>(named['kinds'], 'kinds')
            : const <String>[];
        final note = D4.getOptionalNamedArg<String?>(named, 'note');
        return $tom_som_dart_runtime_22.KindLink(kinds: kinds, note: note);
      },
      'fromAnnotation': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'KindLink');
        final annotation = D4
            .getRequiredArg<$tom_som_dart_runtime_22.SpecAnnotation>(
              positional,
              0,
              'annotation',
              'KindLink',
            );
        final listArgument = D4.getRequiredNamedArg<String>(
          named,
          'listArgument',
          'KindLink',
        );
        return $tom_som_dart_runtime_22.KindLink.fromAnnotation(
          annotation,
          listArgument: listArgument,
        );
      },
    },
    getters: {
      'kinds': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.KindLink>(target, 'KindLink')
          .kinds,
      'note': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.KindLink>(target, 'KindLink')
          .note,
    },
    constructorSignatures: {
      '': 'const KindLink({List<String> kinds = const [], String? note})',
      'fromAnnotation':
          'factory KindLink.fromAnnotation(SpecAnnotation annotation, {required String listArgument})',
    },
    getterSignatures: {
      'kinds': 'List<String> get kinds',
      'note': 'String? get note',
    },
  );
}

// =============================================================================
// NoArtifactLink Bridge
// =============================================================================

BridgedClass _createNoArtifactLinkBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.NoArtifactLink,
    name: 'NoArtifactLink',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.NoArtifactLink,
    constructors: {
      '': (visitor, positional, named) {
        final reason = D4.getRequiredNamedArg<String>(
          named,
          'reason',
          'NoArtifactLink',
        );
        final note = D4.getOptionalNamedArg<String?>(named, 'note');
        return $tom_som_dart_runtime_22.NoArtifactLink(
          reason: reason,
          note: note,
        );
      },
      'fromAnnotation': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'NoArtifactLink');
        final annotation = D4
            .getRequiredArg<$tom_som_dart_runtime_22.SpecAnnotation>(
              positional,
              0,
              'annotation',
              'NoArtifactLink',
            );
        return $tom_som_dart_runtime_22.NoArtifactLink.fromAnnotation(
          annotation,
        );
      },
    },
    getters: {
      'reason': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.NoArtifactLink>(
            target,
            'NoArtifactLink',
          )
          .reason,
      'note': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.NoArtifactLink>(
            target,
            'NoArtifactLink',
          )
          .note,
    },
    constructorSignatures: {
      '': 'const NoArtifactLink({required String reason, String? note})',
      'fromAnnotation':
          'factory NoArtifactLink.fromAnnotation(SpecAnnotation annotation)',
    },
    getterSignatures: {
      'reason': 'String get reason',
      'note': 'String? get note',
    },
  );
}

// =============================================================================
// SpecListRelation Bridge
// =============================================================================

BridgedClass _createSpecListRelationBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.SpecListRelation,
    name: 'SpecListRelation',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.SpecListRelation,
    constructors: {
      '': (visitor, positional, named) {
        final place = D4.getRequiredNamedArg<String>(
          named,
          'place',
          'SpecListRelation',
        );
        final relation = D4.getRequiredNamedArg<String>(
          named,
          'relation',
          'SpecListRelation',
        );
        final where = D4.getOptionalNamedArg<String?>(named, 'where');
        return $tom_som_dart_runtime_22.SpecListRelation(
          place: place,
          relation: relation,
          where: where,
        );
      },
      'fromArguments': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecListRelation');
        if (positional.isEmpty) {
          throw ArgumentError(
            'SpecListRelation: Missing required argument "a" at position 0',
          );
        }
        final a = D4.coerceMap<String, Object?>(positional[0], 'a');
        return $tom_som_dart_runtime_22.SpecListRelation.fromArguments(a);
      },
    },
    getters: {
      'place': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecListRelation>(
            target,
            'SpecListRelation',
          )
          .place,
      'relation': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecListRelation>(
            target,
            'SpecListRelation',
          )
          .relation,
      'where': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecListRelation>(
            target,
            'SpecListRelation',
          )
          .where,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecListRelation>(
          target,
          'SpecListRelation',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecListRelation({required String place, required String relation, String? where})',
      'fromArguments':
          'factory SpecListRelation.fromArguments(Map<String, Object?> a)',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'place': 'String get place',
      'relation': 'String get relation',
      'where': 'String? get where',
    },
  );
}

// =============================================================================
// SpecSync Bridge
// =============================================================================

BridgedClass _createSpecSyncBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.SpecSync,
    name: 'SpecSync',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.SpecSync,
    constructors: {
      '': (visitor, positional, named) {
        final document = D4.getRequiredNamedArg<String>(
          named,
          'document',
          'SpecSync',
        );
        final detailOnly =
            named.containsKey('detailOnly') && named['detailOnly'] != null
            ? D4.coerceList<String>(named['detailOnly'], 'detailOnly')
            : const <String>[];
        final heldHere =
            named.containsKey('heldHere') && named['heldHere'] != null
            ? D4.coerceList<String>(named['heldHere'], 'heldHere')
            : const <String>[];
        final relations =
            named.containsKey('relations') && named['relations'] != null
            ? D4.coerceList<$tom_som_dart_runtime_22.SpecListRelation>(
                named['relations'],
                'relations',
              )
            : const <$tom_som_dart_runtime_22.SpecListRelation>[];
        final note = D4.getOptionalNamedArg<String?>(named, 'note');
        return $tom_som_dart_runtime_22.SpecSync(
          document: document,
          detailOnly: detailOnly,
          heldHere: heldHere,
          relations: relations,
          note: note,
        );
      },
      'fromAnnotation': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecSync');
        final annotation = D4
            .getRequiredArg<$tom_som_dart_runtime_22.SpecAnnotation>(
              positional,
              0,
              'annotation',
              'SpecSync',
            );
        return $tom_som_dart_runtime_22.SpecSync.fromAnnotation(annotation);
      },
    },
    getters: {
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecSync>(target, 'SpecSync')
          .document,
      'detailOnly': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecSync>(target, 'SpecSync')
          .detailOnly,
      'heldHere': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecSync>(target, 'SpecSync')
          .heldHere,
      'relations': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecSync>(target, 'SpecSync')
          .relations,
      'note': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecSync>(target, 'SpecSync')
          .note,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecSync>(
          target,
          'SpecSync',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecSync({required String document, List<String> detailOnly = const [], List<String> heldHere = const [], List<SpecListRelation> relations = const [], String? note})',
      'fromAnnotation':
          'factory SpecSync.fromAnnotation(SpecAnnotation annotation)',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'document': 'String get document',
      'detailOnly': 'List<String> get detailOnly',
      'heldHere': 'List<String> get heldHere',
      'relations': 'List<SpecListRelation> get relations',
      'note': 'String? get note',
    },
  );
}

// =============================================================================
// SpecSummaryOf Bridge
// =============================================================================

BridgedClass _createSpecSummaryOfBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.SpecSummaryOf,
    name: 'SpecSummaryOf',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.SpecSummaryOf,
    constructors: {
      '': (visitor, positional, named) {
        final detail = D4.getRequiredNamedArg<String>(
          named,
          'detail',
          'SpecSummaryOf',
        );
        final document = D4.getOptionalNamedArg<String?>(named, 'document');
        final match = D4.getOptionalNamedArg<String?>(named, 'match');
        final relation = D4.getNamedArgWithDefault<String>(
          named,
          'relation',
          'subset',
        );
        final repeats = named.containsKey('repeats') && named['repeats'] != null
            ? D4.coerceMap<String, String>(named['repeats'], 'repeats')
            : const <String, String>{};
        final note = D4.getOptionalNamedArg<String?>(named, 'note');
        return $tom_som_dart_runtime_22.SpecSummaryOf(
          detail: detail,
          document: document,
          match: match,
          relation: relation,
          repeats: repeats,
          note: note,
        );
      },
      'fromArguments': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecSummaryOf');
        if (positional.isEmpty) {
          throw ArgumentError(
            'SpecSummaryOf: Missing required argument "a" at position 0',
          );
        }
        final a = D4.coerceMap<String, Object?>(positional[0], 'a');
        return $tom_som_dart_runtime_22.SpecSummaryOf.fromArguments(a);
      },
    },
    getters: {
      'detail': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecSummaryOf>(
            target,
            'SpecSummaryOf',
          )
          .detail,
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecSummaryOf>(
            target,
            'SpecSummaryOf',
          )
          .document,
      'match': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecSummaryOf>(
            target,
            'SpecSummaryOf',
          )
          .match,
      'relation': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecSummaryOf>(
            target,
            'SpecSummaryOf',
          )
          .relation,
      'repeats': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecSummaryOf>(
            target,
            'SpecSummaryOf',
          )
          .repeats,
      'note': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecSummaryOf>(
            target,
            'SpecSummaryOf',
          )
          .note,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecSummaryOf>(
          target,
          'SpecSummaryOf',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecSummaryOf({required String detail, String? document, String? match, String relation = \'subset\', Map<String, String> repeats = const {}, String? note})',
      'fromArguments':
          'factory SpecSummaryOf.fromArguments(Map<String, Object?> a)',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'detail': 'String get detail',
      'document': 'String? get document',
      'match': 'String? get match',
      'relation': 'String get relation',
      'repeats': 'Map<String, String> get repeats',
      'note': 'String? get note',
    },
  );
}

// =============================================================================
// SpecDerivation Bridge
// =============================================================================

BridgedClass _createSpecDerivationBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.SpecDerivation,
    name: 'SpecDerivation',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.SpecDerivation,
    constructors: {
      '': (visitor, positional, named) {
        final kind = D4.getRequiredNamedArg<String>(
          named,
          'kind',
          'SpecDerivation',
        );
        final source = D4.getRequiredNamedArg<String>(
          named,
          'source',
          'SpecDerivation',
        );
        final where = D4.getOptionalNamedArg<String?>(named, 'where');
        final take = named.containsKey('take') && named['take'] != null
            ? D4.coerceList<String>(named['take'], 'take')
            : const <String>[];
        final key = D4.getOptionalNamedArg<String?>(named, 'key');
        final by = D4.getOptionalNamedArg<String?>(named, 'by');
        final map = named.containsKey('map') && named['map'] != null
            ? D4.coerceMap<String, String>(named['map'], 'map')
            : const <String, String>{};
        final note = D4.getOptionalNamedArg<String?>(named, 'note');
        return $tom_som_dart_runtime_22.SpecDerivation(
          kind: kind,
          source: source,
          where: where,
          take: take,
          key: key,
          by: by,
          map: map,
          note: note,
        );
      },
      'fromArguments': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecDerivation');
        if (positional.isEmpty) {
          throw ArgumentError(
            'SpecDerivation: Missing required argument "a" at position 0',
          );
        }
        final a = D4.coerceMap<String, Object?>(positional[0], 'a');
        return $tom_som_dart_runtime_22.SpecDerivation.fromArguments(a);
      },
    },
    getters: {
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecDerivation>(
            target,
            'SpecDerivation',
          )
          .kind,
      'source': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecDerivation>(
            target,
            'SpecDerivation',
          )
          .source,
      'where': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecDerivation>(
            target,
            'SpecDerivation',
          )
          .where,
      'take': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecDerivation>(
            target,
            'SpecDerivation',
          )
          .take,
      'key': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecDerivation>(
            target,
            'SpecDerivation',
          )
          .key,
      'by': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecDerivation>(
            target,
            'SpecDerivation',
          )
          .by,
      'map': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecDerivation>(
            target,
            'SpecDerivation',
          )
          .map,
      'note': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecDerivation>(
            target,
            'SpecDerivation',
          )
          .note,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecDerivation>(
          target,
          'SpecDerivation',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecDerivation({required String kind, required String source, String? where, List<String> take = const [], String? key, String? by, Map<String, String> map = const {}, String? note})',
      'fromArguments':
          'factory SpecDerivation.fromArguments(Map<String, Object?> a)',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'kind': 'String get kind',
      'source': 'String get source',
      'where': 'String? get where',
      'take': 'List<String> get take',
      'key': 'String? get key',
      'by': 'String? get by',
      'map': 'Map<String, String> get map',
      'note': 'String? get note',
    },
  );
}

// =============================================================================
// SpecInverseOf Bridge
// =============================================================================

BridgedClass _createSpecInverseOfBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.SpecInverseOf,
    name: 'SpecInverseOf',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.SpecInverseOf,
    constructors: {
      '': (visitor, positional, named) {
        final fields = named.containsKey('fields') && named['fields'] != null
            ? D4.coerceList<String>(named['fields'], 'fields')
            : const <String>[];
        final where = D4.getOptionalNamedArg<String?>(named, 'where');
        return $tom_som_dart_runtime_22.SpecInverseOf(
          fields: fields,
          where: where,
        );
      },
      'fromArguments': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecInverseOf');
        if (positional.isEmpty) {
          throw ArgumentError(
            'SpecInverseOf: Missing required argument "a" at position 0',
          );
        }
        final a = D4.coerceMap<String, Object?>(positional[0], 'a');
        return $tom_som_dart_runtime_22.SpecInverseOf.fromArguments(a);
      },
    },
    getters: {
      'fields': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecInverseOf>(
            target,
            'SpecInverseOf',
          )
          .fields,
      'where': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecInverseOf>(
            target,
            'SpecInverseOf',
          )
          .where,
      'symmetric': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecInverseOf>(
            target,
            'SpecInverseOf',
          )
          .symmetric,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecInverseOf>(
          target,
          'SpecInverseOf',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecInverseOf({List<String> fields = const [], String? where})',
      'fromArguments':
          'factory SpecInverseOf.fromArguments(Map<String, Object?> a)',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'fields': 'List<String> get fields',
      'where': 'String? get where',
      'symmetric': 'bool get symmetric',
    },
  );
}

// =============================================================================
// SpecExtractsLinks Bridge
// =============================================================================

BridgedClass _createSpecExtractsLinksBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.SpecExtractsLinks,
    name: 'SpecExtractsLinks',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.SpecExtractsLinks,
    constructors: {
      '': (visitor, positional, named) {
        final from = named.containsKey('from') && named['from'] != null
            ? D4.coerceList<String>(named['from'], 'from')
            : const <String>[];
        final ref = D4.getRequiredNamedArg<String>(
          named,
          'ref',
          'SpecExtractsLinks',
        );
        final set = named.containsKey('set') && named['set'] != null
            ? D4.coerceMap<String, String>(named['set'], 'set')
            : const <String, String>{};
        final mode = D4.getNamedArgWithDefault<String>(
          named,
          'mode',
          'generate',
        );
        final note = D4.getOptionalNamedArg<String?>(named, 'note');
        return $tom_som_dart_runtime_22.SpecExtractsLinks(
          from: from,
          ref: ref,
          set: set,
          mode: mode,
          note: note,
        );
      },
      'fromAnnotation': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecExtractsLinks');
        final annotation = D4
            .getRequiredArg<$tom_som_dart_runtime_22.SpecAnnotation>(
              positional,
              0,
              'annotation',
              'SpecExtractsLinks',
            );
        return $tom_som_dart_runtime_22.SpecExtractsLinks.fromAnnotation(
          annotation,
        );
      },
    },
    getters: {
      'from': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecExtractsLinks>(
            target,
            'SpecExtractsLinks',
          )
          .from,
      'ref': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecExtractsLinks>(
            target,
            'SpecExtractsLinks',
          )
          .ref,
      'set': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecExtractsLinks>(
            target,
            'SpecExtractsLinks',
          )
          .set,
      'mode': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecExtractsLinks>(
            target,
            'SpecExtractsLinks',
          )
          .mode,
      'note': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecExtractsLinks>(
            target,
            'SpecExtractsLinks',
          )
          .note,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecExtractsLinks>(
          target,
          'SpecExtractsLinks',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecExtractsLinks({List<String> from = const [], required String ref, Map<String, String> set = const {}, String mode = \'generate\', String? note})',
      'fromAnnotation':
          'factory SpecExtractsLinks.fromAnnotation(SpecAnnotation annotation)',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'from': 'List<String> get from',
      'ref': 'String get ref',
      'set': 'Map<String, String> get set',
      'mode': 'String get mode',
      'note': 'String? get note',
    },
  );
}

// =============================================================================
// SpecSameAs Bridge
// =============================================================================

BridgedClass _createSpecSameAsBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.SpecSameAs,
    name: 'SpecSameAs',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.SpecSameAs,
    constructors: {
      '': (visitor, positional, named) {
        final holder = D4.getOptionalNamedArg<String?>(named, 'holder');
        final note = D4.getOptionalNamedArg<String?>(named, 'note');
        return $tom_som_dart_runtime_22.SpecSameAs(holder: holder, note: note);
      },
      'fromAnnotation': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecSameAs');
        final annotation = D4
            .getRequiredArg<$tom_som_dart_runtime_22.SpecAnnotation>(
              positional,
              0,
              'annotation',
              'SpecSameAs',
            );
        return $tom_som_dart_runtime_22.SpecSameAs.fromAnnotation(annotation);
      },
    },
    getters: {
      'holder': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecSameAs>(
            target,
            'SpecSameAs',
          )
          .holder,
      'note': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecSameAs>(
            target,
            'SpecSameAs',
          )
          .note,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecSameAs>(
          target,
          'SpecSameAs',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecSameAs({String? holder, String? note})',
      'fromAnnotation':
          'factory SpecSameAs.fromAnnotation(SpecAnnotation annotation)',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'holder': 'String? get holder',
      'note': 'String? get note',
    },
  );
}

// =============================================================================
// StandardReferences Bridge
// =============================================================================

BridgedClass _createStandardReferencesBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.StandardReferences,
    name: 'StandardReferences',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.StandardReferences,
    constructors: {
      '': (visitor, positional, named) {
        final standards =
            named.containsKey('standards') && named['standards'] != null
            ? D4.coerceList<String>(named['standards'], 'standards')
            : const <String>[];
        final connotation = D4.getOptionalNamedArg<String?>(
          named,
          'connotation',
        );
        return $tom_som_dart_runtime_22.StandardReferences(
          standards: standards,
          connotation: connotation,
        );
      },
    },
    getters: {
      'standards': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.StandardReferences>(
            target,
            'StandardReferences',
          )
          .standards,
      'connotation': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.StandardReferences>(
            target,
            'StandardReferences',
          )
          .connotation,
    },
    staticMethods: {
      'fromJson': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'fromJson');
        final raw = D4.getRequiredArg<Object?>(
          positional,
          0,
          'raw',
          'fromJson',
        );
        return $tom_som_dart_runtime_22.StandardReferences.fromJson(raw);
      },
    },
    constructorSignatures: {
      '': 'const StandardReferences({List<String> standards = const [], String? connotation})',
    },
    getterSignatures: {
      'standards': 'List<String> get standards',
      'connotation': 'String? get connotation',
    },
    staticMethodSignatures: {
      'fromJson': 'StandardReferences? fromJson(Object? raw)',
    },
  );
}

// =============================================================================
// SpecField Bridge
// =============================================================================

BridgedClass _createSpecFieldBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.SpecField,
    name: 'SpecField',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.SpecField,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        final name = D4.getRequiredNamedArg<String>(named, 'name', 'SpecField');
        final kind = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_22.SpecFieldKind>(
              named,
              'kind',
              'SpecField',
            );
        final doc = D4.getOptionalNamedArg<String?>(named, 'doc');
        final help = D4.getOptionalNamedArg<String?>(named, 'help');
        final headline = D4.getOptionalNamedArg<String?>(named, 'headline');
        final sectionId = D4.getOptionalNamedArg<String?>(named, 'sectionId');
        final sectionIdPattern = D4.getOptionalNamedArg<String?>(
          named,
          'sectionIdPattern',
        );
        final serializationOrder = D4.getOptionalNamedArg<int?>(
          named,
          'serializationOrder',
        );
        final elementType = D4.getOptionalNamedArg<String?>(
          named,
          'elementType',
        );
        final elementIsComplex = D4.getNamedArgWithDefault<bool>(
          named,
          'elementIsComplex',
          false,
        );
        final min = D4.getOptionalNamedArg<int?>(named, 'min');
        final contentType = D4.getOptionalNamedArg<String?>(
          named,
          'contentType',
        );
        final sectionType = D4.getOptionalNamedArg<String?>(
          named,
          'sectionType',
        );
        final enumType = D4.getOptionalNamedArg<String?>(named, 'enumType');
        final enumValues =
            named.containsKey('enumValues') && named['enumValues'] != null
            ? D4.coerceList<String>(named['enumValues'], 'enumValues')
            : const <String>[];
        final enumValueDocs =
            named.containsKey('enumValueDocs') && named['enumValueDocs'] != null
            ? D4.coerceMap<String, String>(
                named['enumValueDocs'],
                'enumValueDocs',
              )
            : const <String, String>{};
        final type = D4.getOptionalNamedArg<String?>(named, 'type');
        final formFields =
            named.containsKey('formFields') && named['formFields'] != null
            ? D4.coerceList<$tom_som_dart_runtime_22.FormFieldSpec>(
                named['formFields'],
                'formFields',
              )
            : const <$tom_som_dart_runtime_22.FormFieldSpec>[];
        final annotations =
            named.containsKey('annotations') && named['annotations'] != null
            ? D4.coerceList<$tom_som_dart_runtime_22.SpecAnnotation>(
                named['annotations'],
                'annotations',
              )
            : const <$tom_som_dart_runtime_22.SpecAnnotation>[];
        final standardReferences = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_22.StandardReferences?>(
              named,
              'standardReferences',
            );
        return $tom_som_dart_runtime_22.SpecField(
          name: name,
          kind: kind,
          doc: doc,
          help: help,
          headline: headline,
          sectionId: sectionId,
          sectionIdPattern: sectionIdPattern,
          serializationOrder: serializationOrder,
          elementType: elementType,
          elementIsComplex: elementIsComplex,
          min: min,
          contentType: contentType,
          sectionType: sectionType,
          enumType: enumType,
          enumValues: enumValues,
          enumValueDocs: enumValueDocs,
          type: type,
          formFields: formFields,
          annotations: annotations,
          standardReferences: standardReferences,
        );
      },
      'fromJson': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecField');
        if (positional.isEmpty) {
          throw ArgumentError(
            'SpecField: Missing required argument "j" at position 0',
          );
        }
        final j = D4.coerceMap<String, dynamic>(positional[0], 'j');
        return $tom_som_dart_runtime_22.SpecField.fromJson(j);
      },
    },
    getters: {
      'name': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .name,
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .kind,
      'doc': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .doc,
      'help': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .help,
      'headline': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .headline,
      'sectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .sectionId,
      'sectionIdPattern': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .sectionIdPattern,
      'serializationOrder': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .serializationOrder,
      'elementType': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .elementType,
      'elementIsComplex': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .elementIsComplex,
      'min': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .min,
      'contentType': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .contentType,
      'sectionType': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .sectionType,
      'enumType': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .enumType,
      'enumValues': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .enumValues,
      'enumValueDocs': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .enumValueDocs,
      'type': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .type,
      'formFields': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .formFields,
      'annotations': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .annotations,
      'standardReferences': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .standardReferences,
      'isExpandable': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .isExpandable,
      'caseValues': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .caseValues,
      'isCase': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .isCase,
      'isUnused': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .isUnused,
      'comment': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .comment,
      'reference': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .reference,
      'hasReferences': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .hasReferences,
      'codeSpecKind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .codeSpecKind,
      'followUpKind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .followUpKind,
      'noArtifact': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .noArtifact,
      'syncedWith': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .syncedWith,
      'summaryOf': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .summaryOf,
      'derivedFrom': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .derivedFrom,
      'extractsLinks': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .extractsLinks,
      'sameAs': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecField>(
            target,
            'SpecField',
          )
          .sameAs,
    },
    methods: {
      'annotation': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecField>(
          target,
          'SpecField',
        );
        D4.requireMinArgs(positional, 1, 'annotation');
        final name = D4.getRequiredArg<String>(
          positional,
          0,
          'name',
          'annotation',
        );
        return t.annotation(name);
      },
      'annotationsNamed': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecField>(
          target,
          'SpecField',
        );
        D4.requireMinArgs(positional, 1, 'annotationsNamed');
        final name = D4.getRequiredArg<String>(
          positional,
          0,
          'name',
          'annotationsNamed',
        );
        return t.annotationsNamed(name);
      },
      'hasAnnotation': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecField>(
          target,
          'SpecField',
        );
        D4.requireMinArgs(positional, 1, 'hasAnnotation');
        final name = D4.getRequiredArg<String>(
          positional,
          0,
          'name',
          'hasAnnotation',
        );
        return t.hasAnnotation(name);
      },
    },
    constructorSignatures: {
      '': 'SpecField({required String name, required SpecFieldKind kind, String? doc, String? help, String? headline, String? sectionId, String? sectionIdPattern, int? serializationOrder, String? elementType, bool elementIsComplex = false, int? min, String? contentType, String? sectionType, String? enumType, List<String> enumValues = const [], Map<String, String> enumValueDocs = const {}, String? type, List<FormFieldSpec> formFields = const [], List<SpecAnnotation> annotations = const [], StandardReferences? standardReferences})',
      'fromJson': 'factory SpecField.fromJson(Map<String, dynamic> j)',
    },
    methodSignatures: {
      'annotation': 'SpecAnnotation? annotation(String name)',
      'annotationsNamed': 'List<SpecAnnotation> annotationsNamed(String name)',
      'hasAnnotation': 'bool hasAnnotation(String name)',
    },
    getterSignatures: {
      'name': 'String get name',
      'kind': 'SpecFieldKind get kind',
      'doc': 'String? get doc',
      'help': 'String? get help',
      'headline': 'String? get headline',
      'sectionId': 'String? get sectionId',
      'sectionIdPattern': 'String? get sectionIdPattern',
      'serializationOrder': 'int? get serializationOrder',
      'elementType': 'String? get elementType',
      'elementIsComplex': 'bool get elementIsComplex',
      'min': 'int? get min',
      'contentType': 'String? get contentType',
      'sectionType': 'String? get sectionType',
      'enumType': 'String? get enumType',
      'enumValues': 'List<String> get enumValues',
      'enumValueDocs': 'Map<String, String> get enumValueDocs',
      'type': 'String? get type',
      'formFields': 'List<FormFieldSpec> get formFields',
      'annotations': 'List<SpecAnnotation> get annotations',
      'standardReferences': 'StandardReferences? get standardReferences',
      'isExpandable': 'bool get isExpandable',
      'caseValues': 'List<String> get caseValues',
      'isCase': 'bool get isCase',
      'isUnused': 'bool get isUnused',
      'comment': 'String? get comment',
      'reference': 'String? get reference',
      'hasReferences': 'bool get hasReferences',
      'codeSpecKind': 'KindLink? get codeSpecKind',
      'followUpKind': 'KindLink? get followUpKind',
      'noArtifact': 'NoArtifactLink? get noArtifact',
      'syncedWith': 'SpecSync? get syncedWith',
      'summaryOf': 'SpecSummaryOf? get summaryOf',
      'derivedFrom': 'SpecDerivation? get derivedFrom',
      'extractsLinks': 'List<SpecExtractsLinks> get extractsLinks',
      'sameAs': 'SpecSameAs? get sameAs',
    },
  );
}

// =============================================================================
// OneOfGroup Bridge
// =============================================================================

BridgedClass _createOneOfGroupBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.OneOfGroup,
    name: 'OneOfGroup',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.OneOfGroup,
    constructors: {
      '': (visitor, positional, named) {
        final discriminator = D4.getRequiredNamedArg<String>(
          named,
          'discriminator',
          'OneOfGroup',
        );
        if (!named.containsKey('caseFields') || named['caseFields'] == null) {
          throw ArgumentError(
            'OneOfGroup: Missing required named argument "caseFields"',
          );
        }
        final caseFields = D4.coerceList<$tom_som_dart_runtime_22.SpecField>(
          named['caseFields'],
          'caseFields',
        );
        final note = D4.getOptionalNamedArg<String?>(named, 'note');
        final discriminatorField = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_22.FormFieldSpec?>(
              named,
              'discriminatorField',
            );
        return $tom_som_dart_runtime_22.OneOfGroup(
          discriminator: discriminator,
          caseFields: caseFields,
          note: note,
          discriminatorField: discriminatorField,
        );
      },
    },
    getters: {
      'discriminator': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.OneOfGroup>(
            target,
            'OneOfGroup',
          )
          .discriminator,
      'note': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.OneOfGroup>(
            target,
            'OneOfGroup',
          )
          .note,
      'discriminatorField': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.OneOfGroup>(
            target,
            'OneOfGroup',
          )
          .discriminatorField,
      'caseFields': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.OneOfGroup>(
            target,
            'OneOfGroup',
          )
          .caseFields,
      'discriminatorValues': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.OneOfGroup>(
            target,
            'OneOfGroup',
          )
          .discriminatorValues,
      'coveredValues': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.OneOfGroup>(
            target,
            'OneOfGroup',
          )
          .coveredValues,
      'uncoveredValues': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.OneOfGroup>(
            target,
            'OneOfGroup',
          )
          .uncoveredValues,
      'hasDiscriminatorValues': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.OneOfGroup>(
            target,
            'OneOfGroup',
          )
          .hasDiscriminatorValues,
      'isComplete': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.OneOfGroup>(
            target,
            'OneOfGroup',
          )
          .isComplete,
    },
    constructorSignatures: {
      '': 'const OneOfGroup({required String discriminator, required List<SpecField> caseFields, String? note, FormFieldSpec? discriminatorField})',
    },
    getterSignatures: {
      'discriminator': 'String get discriminator',
      'note': 'String? get note',
      'discriminatorField': 'FormFieldSpec? get discriminatorField',
      'caseFields': 'List<SpecField> get caseFields',
      'discriminatorValues': 'List<String> get discriminatorValues',
      'coveredValues': 'List<String> get coveredValues',
      'uncoveredValues': 'List<String> get uncoveredValues',
      'hasDiscriminatorValues': 'bool get hasDiscriminatorValues',
      'isComplete': 'bool get isComplete',
    },
  );
}

// =============================================================================
// SpecClass Bridge
// =============================================================================

BridgedClass _createSpecClassBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.SpecClass,
    name: 'SpecClass',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.SpecClass,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        final name = D4.getRequiredNamedArg<String>(named, 'name', 'SpecClass');
        final sectionId = D4.getOptionalNamedArg<String?>(named, 'sectionId');
        final doc = D4.getOptionalNamedArg<String?>(named, 'doc');
        final help = D4.getOptionalNamedArg<String?>(named, 'help');
        final headline = D4.getOptionalNamedArg<String?>(named, 'headline');
        final mapsTo = D4.getOptionalNamedArg<String?>(named, 'mapsTo');
        final detailedIn = D4.getOptionalNamedArg<String?>(named, 'detailedIn');
        final fields = named.containsKey('fields') && named['fields'] != null
            ? D4.coerceList<$tom_som_dart_runtime_22.SpecField>(
                named['fields'],
                'fields',
              )
            : const <$tom_som_dart_runtime_22.SpecField>[];
        final annotations =
            named.containsKey('annotations') && named['annotations'] != null
            ? D4.coerceList<$tom_som_dart_runtime_22.SpecAnnotation>(
                named['annotations'],
                'annotations',
              )
            : const <$tom_som_dart_runtime_22.SpecAnnotation>[];
        final standardReferences = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_22.StandardReferences?>(
              named,
              'standardReferences',
            );
        return $tom_som_dart_runtime_22.SpecClass(
          name: name,
          sectionId: sectionId,
          doc: doc,
          help: help,
          headline: headline,
          mapsTo: mapsTo,
          detailedIn: detailedIn,
          fields: fields,
          annotations: annotations,
          standardReferences: standardReferences,
        );
      },
      'fromJson': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecClass');
        if (positional.isEmpty) {
          throw ArgumentError(
            'SpecClass: Missing required argument "j" at position 0',
          );
        }
        final j = D4.coerceMap<String, dynamic>(positional[0], 'j');
        return $tom_som_dart_runtime_22.SpecClass.fromJson(j);
      },
    },
    getters: {
      'name': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .name,
      'sectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .sectionId,
      'doc': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .doc,
      'help': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .help,
      'headline': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .headline,
      'mapsTo': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .mapsTo,
      'detailedIn': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .detailedIn,
      'fields': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .fields,
      'annotations': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .annotations,
      'standardReferences': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .standardReferences,
      'oneOf': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .oneOf,
      'isCodeSpecsProjection': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .isCodeSpecsProjection,
      'isUnused': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .isUnused,
      'comment': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .comment,
      'reference': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .reference,
      'hasReferences': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .hasReferences,
      'codeSpecKind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .codeSpecKind,
      'followUpKind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .followUpKind,
      'noArtifact': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .noArtifact,
      'syncedWith': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .syncedWith,
      'summaryOf': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .summaryOf,
      'derivedFrom': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .derivedFrom,
      'extractsLinks': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .extractsLinks,
      'sameAs': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecClass>(
            target,
            'SpecClass',
          )
          .sameAs,
    },
    methods: {
      'fieldNamed': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecClass>(
          target,
          'SpecClass',
        );
        D4.requireMinArgs(positional, 1, 'fieldNamed');
        final name = D4.getRequiredArg<String>(
          positional,
          0,
          'name',
          'fieldNamed',
        );
        return t.fieldNamed(name);
      },
      'formFieldNamed': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecClass>(
          target,
          'SpecClass',
        );
        D4.requireMinArgs(positional, 1, 'formFieldNamed');
        final name = D4.getRequiredArg<String>(
          positional,
          0,
          'name',
          'formFieldNamed',
        );
        return t.formFieldNamed(name);
      },
      'annotation': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecClass>(
          target,
          'SpecClass',
        );
        D4.requireMinArgs(positional, 1, 'annotation');
        final name = D4.getRequiredArg<String>(
          positional,
          0,
          'name',
          'annotation',
        );
        return t.annotation(name);
      },
      'annotationsNamed': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecClass>(
          target,
          'SpecClass',
        );
        D4.requireMinArgs(positional, 1, 'annotationsNamed');
        final name = D4.getRequiredArg<String>(
          positional,
          0,
          'name',
          'annotationsNamed',
        );
        return t.annotationsNamed(name);
      },
      'hasAnnotation': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecClass>(
          target,
          'SpecClass',
        );
        D4.requireMinArgs(positional, 1, 'hasAnnotation');
        final name = D4.getRequiredArg<String>(
          positional,
          0,
          'name',
          'hasAnnotation',
        );
        return t.hasAnnotation(name);
      },
    },
    constructorSignatures: {
      '': 'SpecClass({required String name, String? sectionId, String? doc, String? help, String? headline, String? mapsTo, String? detailedIn, List<SpecField> fields = const [], List<SpecAnnotation> annotations = const [], StandardReferences? standardReferences})',
      'fromJson': 'factory SpecClass.fromJson(Map<String, dynamic> j)',
    },
    methodSignatures: {
      'fieldNamed': 'SpecField? fieldNamed(String name)',
      'formFieldNamed': 'FormFieldSpec? formFieldNamed(String name)',
      'annotation': 'SpecAnnotation? annotation(String name)',
      'annotationsNamed': 'List<SpecAnnotation> annotationsNamed(String name)',
      'hasAnnotation': 'bool hasAnnotation(String name)',
    },
    getterSignatures: {
      'name': 'String get name',
      'sectionId': 'String? get sectionId',
      'doc': 'String? get doc',
      'help': 'String? get help',
      'headline': 'String? get headline',
      'mapsTo': 'String? get mapsTo',
      'detailedIn': 'String? get detailedIn',
      'fields': 'List<SpecField> get fields',
      'annotations': 'List<SpecAnnotation> get annotations',
      'standardReferences': 'StandardReferences? get standardReferences',
      'oneOf': 'OneOfGroup? get oneOf',
      'isCodeSpecsProjection': 'bool get isCodeSpecsProjection',
      'isUnused': 'bool get isUnused',
      'comment': 'String? get comment',
      'reference': 'String? get reference',
      'hasReferences': 'bool get hasReferences',
      'codeSpecKind': 'KindLink? get codeSpecKind',
      'followUpKind': 'KindLink? get followUpKind',
      'noArtifact': 'NoArtifactLink? get noArtifact',
      'syncedWith': 'SpecSync? get syncedWith',
      'summaryOf': 'SpecSummaryOf? get summaryOf',
      'derivedFrom': 'SpecDerivation? get derivedFrom',
      'extractsLinks': 'List<SpecExtractsLinks> get extractsLinks',
      'sameAs': 'SpecSameAs? get sameAs',
    },
  );
}

// =============================================================================
// SpecRoot Bridge
// =============================================================================

BridgedClass _createSpecRootBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.SpecRoot,
    name: 'SpecRoot',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.SpecRoot,
    constructors: {
      '': (visitor, positional, named) {
        final type = D4.getRequiredNamedArg<String>(named, 'type', 'SpecRoot');
        final title = D4.getRequiredNamedArg<String>(
          named,
          'title',
          'SpecRoot',
        );
        final sectionId = D4.getOptionalNamedArg<String?>(named, 'sectionId');
        final description = D4.getOptionalNamedArg<String?>(
          named,
          'description',
        );
        final doc = D4.getOptionalNamedArg<String?>(named, 'doc');
        return $tom_som_dart_runtime_22.SpecRoot(
          type: type,
          title: title,
          sectionId: sectionId,
          description: description,
          doc: doc,
        );
      },
      'fromJson': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecRoot');
        if (positional.isEmpty) {
          throw ArgumentError(
            'SpecRoot: Missing required argument "j" at position 0',
          );
        }
        final j = D4.coerceMap<String, dynamic>(positional[0], 'j');
        return $tom_som_dart_runtime_22.SpecRoot.fromJson(j);
      },
    },
    getters: {
      'type': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecRoot>(target, 'SpecRoot')
          .type,
      'title': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecRoot>(target, 'SpecRoot')
          .title,
      'sectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecRoot>(target, 'SpecRoot')
          .sectionId,
      'description': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecRoot>(target, 'SpecRoot')
          .description,
      'doc': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecRoot>(target, 'SpecRoot')
          .doc,
    },
    constructorSignatures: {
      '': 'SpecRoot({required String type, required String title, String? sectionId, String? description, String? doc})',
      'fromJson': 'factory SpecRoot.fromJson(Map<String, dynamic> j)',
    },
    getterSignatures: {
      'type': 'String get type',
      'title': 'String get title',
      'sectionId': 'String? get sectionId',
      'description': 'String? get description',
      'doc': 'String? get doc',
    },
  );
}

// =============================================================================
// SpecModelStampCheck Bridge
// =============================================================================

BridgedClass _createSpecModelStampCheckBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.SpecModelStampCheck,
    name: 'SpecModelStampCheck',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.SpecModelStampCheck,
    constructors: {
      '': (visitor, positional, named) {
        final age = D4.getRequiredNamedArg<Duration?>(
          named,
          'age',
          'SpecModelStampCheck',
        );
        final maxAge = D4.getRequiredNamedArg<Duration>(
          named,
          'maxAge',
          'SpecModelStampCheck',
        );
        final declaredClassCount = D4.getRequiredNamedArg<int?>(
          named,
          'declaredClassCount',
          'SpecModelStampCheck',
        );
        final actualClassCount = D4.getRequiredNamedArg<int>(
          named,
          'actualClassCount',
          'SpecModelStampCheck',
        );
        final declaredRootCount = D4.getRequiredNamedArg<int?>(
          named,
          'declaredRootCount',
          'SpecModelStampCheck',
        );
        final actualRootCount = D4.getRequiredNamedArg<int>(
          named,
          'actualRootCount',
          'SpecModelStampCheck',
        );
        return $tom_som_dart_runtime_22.SpecModelStampCheck(
          age: age,
          maxAge: maxAge,
          declaredClassCount: declaredClassCount,
          actualClassCount: actualClassCount,
          declaredRootCount: declaredRootCount,
          actualRootCount: actualRootCount,
        );
      },
    },
    getters: {
      'age': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModelStampCheck>(
            target,
            'SpecModelStampCheck',
          )
          .age,
      'maxAge': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModelStampCheck>(
            target,
            'SpecModelStampCheck',
          )
          .maxAge,
      'declaredClassCount': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModelStampCheck>(
            target,
            'SpecModelStampCheck',
          )
          .declaredClassCount,
      'actualClassCount': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModelStampCheck>(
            target,
            'SpecModelStampCheck',
          )
          .actualClassCount,
      'declaredRootCount': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModelStampCheck>(
            target,
            'SpecModelStampCheck',
          )
          .declaredRootCount,
      'actualRootCount': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModelStampCheck>(
            target,
            'SpecModelStampCheck',
          )
          .actualRootCount,
      'isAged': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModelStampCheck>(
            target,
            'SpecModelStampCheck',
          )
          .isAged,
      'classCountDisagrees': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModelStampCheck>(
            target,
            'SpecModelStampCheck',
          )
          .classCountDisagrees,
      'rootCountDisagrees': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModelStampCheck>(
            target,
            'SpecModelStampCheck',
          )
          .rootCountDisagrees,
      'countsDisagree': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModelStampCheck>(
            target,
            'SpecModelStampCheck',
          )
          .countsDisagree,
      'isStale': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModelStampCheck>(
            target,
            'SpecModelStampCheck',
          )
          .isStale,
      'warnings': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModelStampCheck>(
            target,
            'SpecModelStampCheck',
          )
          .warnings,
    },
    constructorSignatures: {
      '': 'const SpecModelStampCheck({required Duration? age, required Duration maxAge, required int? declaredClassCount, required int actualClassCount, required int? declaredRootCount, required int actualRootCount})',
    },
    getterSignatures: {
      'age': 'Duration? get age',
      'maxAge': 'Duration get maxAge',
      'declaredClassCount': 'int? get declaredClassCount',
      'actualClassCount': 'int get actualClassCount',
      'declaredRootCount': 'int? get declaredRootCount',
      'actualRootCount': 'int get actualRootCount',
      'isAged': 'bool get isAged',
      'classCountDisagrees': 'bool get classCountDisagrees',
      'rootCountDisagrees': 'bool get rootCountDisagrees',
      'countsDisagree': 'bool get countsDisagree',
      'isStale': 'bool get isStale',
      'warnings': 'List<String> get warnings',
    },
  );
}

// =============================================================================
// SpecModel Bridge
// =============================================================================

BridgedClass _createSpecModelBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.SpecModel,
    name: 'SpecModel',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.SpecModel,
    constructors: {
      '': (visitor, positional, named) {
        if (!named.containsKey('roots') || named['roots'] == null) {
          throw ArgumentError(
            'SpecModel: Missing required named argument "roots"',
          );
        }
        final roots = D4.coerceList<$tom_som_dart_runtime_22.SpecRoot>(
          named['roots'],
          'roots',
        );
        if (!named.containsKey('classes') || named['classes'] == null) {
          throw ArgumentError(
            'SpecModel: Missing required named argument "classes"',
          );
        }
        final classes = D4
            .coerceMap<String, $tom_som_dart_runtime_22.SpecClass>(
              named['classes'],
              'classes',
            );
        final modelVersion = D4.getNamedArgWithDefault<int>(
          named,
          'modelVersion',
          0,
        );
        final modelVersionLabel = D4.getOptionalNamedArg<String?>(
          named,
          'modelVersionLabel',
        );
        final generatedAt = D4.getOptionalNamedArg<DateTime?>(
          named,
          'generatedAt',
        );
        final metaSchemaVersion = D4.getOptionalNamedArg<int?>(
          named,
          'metaSchemaVersion',
        );
        final classCount = D4.getOptionalNamedArg<int?>(named, 'classCount');
        final rootCount = D4.getOptionalNamedArg<int?>(named, 'rootCount');
        final containerRoot = D4.getOptionalNamedArg<String?>(
          named,
          'containerRoot',
        );
        return $tom_som_dart_runtime_22.SpecModel(
          roots: roots,
          classes: classes,
          modelVersion: modelVersion,
          modelVersionLabel: modelVersionLabel,
          generatedAt: generatedAt,
          metaSchemaVersion: metaSchemaVersion,
          classCount: classCount,
          rootCount: rootCount,
          containerRoot: containerRoot,
        );
      },
      'fromJson': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecModel');
        if (positional.isEmpty) {
          throw ArgumentError(
            'SpecModel: Missing required argument "j" at position 0',
          );
        }
        final j = D4.coerceMap<String, dynamic>(positional[0], 'j');
        return $tom_som_dart_runtime_22.SpecModel.fromJson(j);
      },
    },
    getters: {
      'roots': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModel>(
            target,
            'SpecModel',
          )
          .roots,
      'classes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModel>(
            target,
            'SpecModel',
          )
          .classes,
      'modelVersion': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModel>(
            target,
            'SpecModel',
          )
          .modelVersion,
      'modelVersionLabel': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModel>(
            target,
            'SpecModel',
          )
          .modelVersionLabel,
      'generatedAt': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModel>(
            target,
            'SpecModel',
          )
          .generatedAt,
      'metaSchemaVersion': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModel>(
            target,
            'SpecModel',
          )
          .metaSchemaVersion,
      'classCount': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModel>(
            target,
            'SpecModel',
          )
          .classCount,
      'rootCount': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModel>(
            target,
            'SpecModel',
          )
          .rootCount,
      'containerRoot': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModel>(
            target,
            'SpecModel',
          )
          .containerRoot,
      'modelVersionString': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.SpecModel>(
            target,
            'SpecModel',
          )
          .modelVersionString,
    },
    methods: {
      'checkStamp': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecModel>(
          target,
          'SpecModel',
        );
        final now = D4.getOptionalNamedArg<DateTime?>(named, 'now');
        if (!named.containsKey('maxAge')) {
          return t.checkStamp(now: now);
        }
        if (named.containsKey('maxAge')) {
          final maxAge = D4.getRequiredNamedArg<Duration>(
            named,
            'maxAge',
            'checkStamp',
          );
          return t.checkStamp(now: now, maxAge: maxAge);
        }
        throw StateError(
          'Unreachable: all named parameter combinations should be covered',
        );
      },
      'classNamed': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecModel>(
          target,
          'SpecModel',
        );
        D4.requireMinArgs(positional, 1, 'classNamed');
        final name = D4.getRequiredArg<String?>(
          positional,
          0,
          'name',
          'classNamed',
        );
        return t.classNamed(name);
      },
      'isGenerationInput': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecModel>(
          target,
          'SpecModel',
        );
        D4.requireMinArgs(positional, 1, 'isGenerationInput');
        final root = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecRoot>(
          positional,
          0,
          'root',
          'isGenerationInput',
        );
        return t.isGenerationInput(root);
      },
      'rootByType': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.SpecModel>(
          target,
          'SpecModel',
        );
        D4.requireMinArgs(positional, 1, 'rootByType');
        final type = D4.getRequiredArg<String>(
          positional,
          0,
          'type',
          'rootByType',
        );
        return t.rootByType(type);
      },
    },
    constructorSignatures: {
      '': 'SpecModel({required List<SpecRoot> roots, required Map<String, SpecClass> classes, int modelVersion = 0, String? modelVersionLabel, DateTime? generatedAt, int? metaSchemaVersion, int? classCount, int? rootCount, String? containerRoot})',
      'fromJson': 'factory SpecModel.fromJson(Map<String, dynamic> j)',
    },
    methodSignatures: {
      'checkStamp':
          'SpecModelStampCheck checkStamp({Duration maxAge = defaultMaxSnapshotAge, DateTime? now})',
      'classNamed': 'SpecClass? classNamed(String? name)',
      'isGenerationInput': 'bool isGenerationInput(SpecRoot root)',
      'rootByType': 'SpecRoot rootByType(String type)',
    },
    getterSignatures: {
      'roots': 'List<SpecRoot> get roots',
      'classes': 'Map<String, SpecClass> get classes',
      'modelVersion': 'int get modelVersion',
      'modelVersionLabel': 'String? get modelVersionLabel',
      'generatedAt': 'DateTime? get generatedAt',
      'metaSchemaVersion': 'int? get metaSchemaVersion',
      'classCount': 'int? get classCount',
      'rootCount': 'int? get rootCount',
      'containerRoot': 'String? get containerRoot',
      'modelVersionString': 'String get modelVersionString',
    },
  );
}

// =============================================================================
// AnnotatedSpecNode Bridge
// =============================================================================

BridgedClass _createAnnotatedSpecNodeBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_22.AnnotatedSpecNode,
    name: 'AnnotatedSpecNode',
    isAssignable: (v) => v is $tom_som_dart_runtime_22.AnnotatedSpecNode,
    canBeUsedAsMixin: true,
    isAbstract: true,
    constructors: {},
    getters: {
      'annotations': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
            target,
            'AnnotatedSpecNode',
          )
          .annotations,
      'standardReferences': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
            target,
            'AnnotatedSpecNode',
          )
          .standardReferences,
      'isUnused': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
            target,
            'AnnotatedSpecNode',
          )
          .isUnused,
      'comment': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
            target,
            'AnnotatedSpecNode',
          )
          .comment,
      'reference': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
            target,
            'AnnotatedSpecNode',
          )
          .reference,
      'hasReferences': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
            target,
            'AnnotatedSpecNode',
          )
          .hasReferences,
      'codeSpecKind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
            target,
            'AnnotatedSpecNode',
          )
          .codeSpecKind,
      'followUpKind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
            target,
            'AnnotatedSpecNode',
          )
          .followUpKind,
      'noArtifact': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
            target,
            'AnnotatedSpecNode',
          )
          .noArtifact,
      'syncedWith': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
            target,
            'AnnotatedSpecNode',
          )
          .syncedWith,
      'summaryOf': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
            target,
            'AnnotatedSpecNode',
          )
          .summaryOf,
      'derivedFrom': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
            target,
            'AnnotatedSpecNode',
          )
          .derivedFrom,
      'extractsLinks': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
            target,
            'AnnotatedSpecNode',
          )
          .extractsLinks,
      'sameAs': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
            target,
            'AnnotatedSpecNode',
          )
          .sameAs,
    },
    methods: {
      'annotation': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
          target,
          'AnnotatedSpecNode',
        );
        D4.requireMinArgs(positional, 1, 'annotation');
        final name = D4.getRequiredArg<String>(
          positional,
          0,
          'name',
          'annotation',
        );
        return t.annotation(name);
      },
      'annotationsNamed': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
          target,
          'AnnotatedSpecNode',
        );
        D4.requireMinArgs(positional, 1, 'annotationsNamed');
        final name = D4.getRequiredArg<String>(
          positional,
          0,
          'name',
          'annotationsNamed',
        );
        return t.annotationsNamed(name);
      },
      'hasAnnotation': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_22.AnnotatedSpecNode>(
          target,
          'AnnotatedSpecNode',
        );
        D4.requireMinArgs(positional, 1, 'hasAnnotation');
        final name = D4.getRequiredArg<String>(
          positional,
          0,
          'name',
          'hasAnnotation',
        );
        return t.hasAnnotation(name);
      },
    },
    methodSignatures: {
      'annotation': 'SpecAnnotation? annotation(String name)',
      'annotationsNamed': 'List<SpecAnnotation> annotationsNamed(String name)',
      'hasAnnotation': 'bool hasAnnotation(String name)',
    },
    getterSignatures: {
      'annotations': 'List<SpecAnnotation> get annotations',
      'standardReferences': 'StandardReferences? get standardReferences',
      'isUnused': 'bool get isUnused',
      'comment': 'String? get comment',
      'reference': 'String? get reference',
      'hasReferences': 'bool get hasReferences',
      'codeSpecKind': 'KindLink? get codeSpecKind',
      'followUpKind': 'KindLink? get followUpKind',
      'noArtifact': 'NoArtifactLink? get noArtifact',
      'syncedWith': 'SpecSync? get syncedWith',
      'summaryOf': 'SpecSummaryOf? get summaryOf',
      'derivedFrom': 'SpecDerivation? get derivedFrom',
      'extractsLinks': 'List<SpecExtractsLinks> get extractsLinks',
      'sameAs': 'SpecSameAs? get sameAs',
    },
  );
}

// =============================================================================
// NotationElement Bridge
// =============================================================================

BridgedClass _createNotationElementBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_24.NotationElement,
    name: 'NotationElement',
    isAssignable: (v) => v is $tom_som_dart_runtime_24.NotationElement,
    constructors: {
      '': (visitor, positional, named) {
        final type = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_24.NotationElementType>(
              named,
              'type',
              'NotationElement',
            );
        final kind = D4.getRequiredNamedArg<String?>(
          named,
          'kind',
          'NotationElement',
        );
        if (!named.containsKey('classes') || named['classes'] == null) {
          throw ArgumentError(
            'NotationElement: Missing required named argument "classes"',
          );
        }
        final classes = D4.coerceList<String>(named['classes'], 'classes');
        final id = D4.getRequiredNamedArg<String?>(
          named,
          'id',
          'NotationElement',
        );
        if (!named.containsKey('attributes') || named['attributes'] == null) {
          throw ArgumentError(
            'NotationElement: Missing required named argument "attributes"',
          );
        }
        final attributes = D4.coerceMap<String, String>(
          named['attributes'],
          'attributes',
        );
        final shape = D4.getRequiredNamedArg<String?>(
          named,
          'shape',
          'NotationElement',
        );
        final start = D4.getRequiredNamedArg<int>(
          named,
          'start',
          'NotationElement',
        );
        final end = D4.getRequiredNamedArg<int>(
          named,
          'end',
          'NotationElement',
        );
        final contentStart = D4.getRequiredNamedArg<int>(
          named,
          'contentStart',
          'NotationElement',
        );
        final contentEnd = D4.getRequiredNamedArg<int>(
          named,
          'contentEnd',
          'NotationElement',
        );
        final line = D4.getRequiredNamedArg<int>(
          named,
          'line',
          'NotationElement',
        );
        final endLine = D4.getRequiredNamedArg<int>(
          named,
          'endLine',
          'NotationElement',
        );
        final closed = D4.getRequiredNamedArg<bool>(
          named,
          'closed',
          'NotationElement',
        );
        return $tom_som_dart_runtime_24.NotationElement(
          type: type,
          kind: kind,
          classes: classes,
          id: id,
          attributes: attributes,
          shape: shape,
          start: start,
          end: end,
          contentStart: contentStart,
          contentEnd: contentEnd,
          line: line,
          endLine: endLine,
          closed: closed,
        );
      },
    },
    getters: {
      'type': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationElement>(
            target,
            'NotationElement',
          )
          .type,
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationElement>(
            target,
            'NotationElement',
          )
          .kind,
      'classes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationElement>(
            target,
            'NotationElement',
          )
          .classes,
      'id': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationElement>(
            target,
            'NotationElement',
          )
          .id,
      'attributes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationElement>(
            target,
            'NotationElement',
          )
          .attributes,
      'shape': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationElement>(
            target,
            'NotationElement',
          )
          .shape,
      'start': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationElement>(
            target,
            'NotationElement',
          )
          .start,
      'end': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationElement>(
            target,
            'NotationElement',
          )
          .end,
      'contentStart': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationElement>(
            target,
            'NotationElement',
          )
          .contentStart,
      'contentEnd': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationElement>(
            target,
            'NotationElement',
          )
          .contentEnd,
      'line': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationElement>(
            target,
            'NotationElement',
          )
          .line,
      'endLine': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationElement>(
            target,
            'NotationElement',
          )
          .endLine,
      'closed': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationElement>(
            target,
            'NotationElement',
          )
          .closed,
      'children': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationElement>(
            target,
            'NotationElement',
          )
          .children,
      'isRegistered': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationElement>(
            target,
            'NotationElement',
          )
          .isRegistered,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_24.NotationElement>(
          target,
          'NotationElement',
        );
        D4.requireMinArgs(positional, 1, 'toJson');
        final text = D4.getRequiredArg<String>(positional, 0, 'text', 'toJson');
        return t.toJson(text);
      },
    },
    constructorSignatures: {
      '': 'NotationElement({required NotationElementType type, required String? kind, required List<String> classes, required String? id, required Map<String, String> attributes, required String? shape, required int start, required int end, required int contentStart, required int contentEnd, required int line, required int endLine, required bool closed})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson(String text)'},
    getterSignatures: {
      'type': 'NotationElementType get type',
      'kind': 'String? get kind',
      'classes': 'List<String> get classes',
      'id': 'String? get id',
      'attributes': 'Map<String, String> get attributes',
      'shape': 'String? get shape',
      'start': 'int get start',
      'end': 'int get end',
      'contentStart': 'int get contentStart',
      'contentEnd': 'int get contentEnd',
      'line': 'int get line',
      'endLine': 'int get endLine',
      'closed': 'bool get closed',
      'children': 'List<NotationElement> get children',
      'isRegistered': 'bool get isRegistered',
    },
  );
}

// =============================================================================
// NotationFinding Bridge
// =============================================================================

BridgedClass _createNotationFindingBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_24.NotationFinding,
    name: 'NotationFinding',
    isAssignable: (v) => v is $tom_som_dart_runtime_24.NotationFinding,
    constructors: {
      '': (visitor, positional, named) {
        final code = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_24.NotationFindingCode>(
              named,
              'code',
              'NotationFinding',
            );
        final offset = D4.getRequiredNamedArg<int>(
          named,
          'offset',
          'NotationFinding',
        );
        final line = D4.getRequiredNamedArg<int>(
          named,
          'line',
          'NotationFinding',
        );
        final message = D4.getRequiredNamedArg<String>(
          named,
          'message',
          'NotationFinding',
        );
        return $tom_som_dart_runtime_24.NotationFinding(
          code: code,
          offset: offset,
          line: line,
          message: message,
        );
      },
    },
    getters: {
      'code': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationFinding>(
            target,
            'NotationFinding',
          )
          .code,
      'offset': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationFinding>(
            target,
            'NotationFinding',
          )
          .offset,
      'line': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationFinding>(
            target,
            'NotationFinding',
          )
          .line,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationFinding>(
            target,
            'NotationFinding',
          )
          .message,
      'severity': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationFinding>(
            target,
            'NotationFinding',
          )
          .severity,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_24.NotationFinding>(
          target,
          'NotationFinding',
        );
        return t.toJson();
      },
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_24.NotationFinding>(
          target,
          'NotationFinding',
        );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const NotationFinding({required NotationFindingCode code, required int offset, required int line, required String message})',
    },
    methodSignatures: {
      'toJson': 'Map<String, Object?> toJson()',
      'toString': 'String toString()',
    },
    getterSignatures: {
      'code': 'NotationFindingCode get code',
      'offset': 'int get offset',
      'line': 'int get line',
      'message': 'String get message',
      'severity': 'NotationSeverity get severity',
    },
  );
}

// =============================================================================
// NotationScan Bridge
// =============================================================================

BridgedClass _createNotationScanBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_24.NotationScan,
    name: 'NotationScan',
    isAssignable: (v) => v is $tom_som_dart_runtime_24.NotationScan,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 3, 'NotationScan');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'NotationScan',
        );
        if (positional.length <= 1) {
          throw ArgumentError(
            'NotationScan: Missing required argument "elements" at position 1',
          );
        }
        final elements = D4
            .coerceList<$tom_som_dart_runtime_24.NotationElement>(
              positional[1],
              'elements',
            );
        if (positional.length <= 2) {
          throw ArgumentError(
            'NotationScan: Missing required argument "findings" at position 2',
          );
        }
        final findings = D4
            .coerceList<$tom_som_dart_runtime_24.NotationFinding>(
              positional[2],
              'findings',
            );
        return $tom_som_dart_runtime_24.NotationScan(text, elements, findings);
      },
    },
    getters: {
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationScan>(
            target,
            'NotationScan',
          )
          .text,
      'elements': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationScan>(
            target,
            'NotationScan',
          )
          .elements,
      'findings': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationScan>(
            target,
            'NotationScan',
          )
          .findings,
      'all': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationScan>(
            target,
            'NotationScan',
          )
          .all,
      'hasErrors': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_24.NotationScan>(
            target,
            'NotationScan',
          )
          .hasErrors,
    },
    constructorSignatures: {
      '': 'const NotationScan(String text, List<NotationElement> elements, List<NotationFinding> findings)',
    },
    getterSignatures: {
      'text': 'String get text',
      'elements': 'List<NotationElement> get elements',
      'findings': 'List<NotationFinding> get findings',
      'all': 'Iterable<NotationElement> get all',
      'hasErrors': 'bool get hasErrors',
    },
  );
}

// =============================================================================
// SpecCreationError Bridge
// =============================================================================

BridgedClass _createSpecCreationErrorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_23.SpecCreationError,
    name: 'SpecCreationError',
    isAssignable: (v) => v is $tom_som_dart_runtime_23.SpecCreationError,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        final parentPath = D4.getRequiredNamedArg<String>(
          named,
          'parentPath',
          'SpecCreationError',
        );
        final childSegment = D4.getRequiredNamedArg<String>(
          named,
          'childSegment',
          'SpecCreationError',
        );
        final code = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_23.SpecCreationCode>(
              named,
              'code',
              'SpecCreationError',
            );
        final message = D4.getRequiredNamedArg<String>(
          named,
          'message',
          'SpecCreationError',
        );
        return $tom_som_dart_runtime_23.SpecCreationError(
          parentPath: parentPath,
          childSegment: childSegment,
          code: code,
          message: message,
        );
      },
    },
    getters: {
      'parentPath': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_23.SpecCreationError>(
            target,
            'SpecCreationError',
          )
          .parentPath,
      'childSegment': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_23.SpecCreationError>(
            target,
            'SpecCreationError',
          )
          .childSegment,
      'code': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_23.SpecCreationError>(
            target,
            'SpecCreationError',
          )
          .code,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_23.SpecCreationError>(
            target,
            'SpecCreationError',
          )
          .message,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_23.SpecCreationError>(
          target,
          'SpecCreationError',
        );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SpecCreationError({required String parentPath, required String childSegment, required SpecCreationCode code, required String message})',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'parentPath': 'String get parentPath',
      'childSegment': 'String get childSegment',
      'code': 'SpecCreationCode get code',
      'message': 'String get message',
    },
  );
}

// =============================================================================
// SpecNodeCreator Bridge
// =============================================================================

BridgedClass _createSpecNodeCreatorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_23.SpecNodeCreator,
    name: 'SpecNodeCreator',
    isAssignable: (v) => v is $tom_som_dart_runtime_23.SpecNodeCreator,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecNodeCreator');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'SpecNodeCreator',
        );
        final document = D4
            .getRequiredArg<$tom_som_dart_runtime_8.SpecDocument>(
              positional,
              1,
              'document',
              'SpecNodeCreator',
            );
        return $tom_som_dart_runtime_23.SpecNodeCreator(model, document);
      },
    },
    getters: {
      'model': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_23.SpecNodeCreator>(
            target,
            'SpecNodeCreator',
          )
          .model,
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_23.SpecNodeCreator>(
            target,
            'SpecNodeCreator',
          )
          .document,
    },
    methods: {
      'add': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_23.SpecNodeCreator>(
          target,
          'SpecNodeCreator',
        );
        D4.requireMinArgs(positional, 2, 'add');
        final parentPath = D4.getRequiredArg<String>(
          positional,
          0,
          'parentPath',
          'add',
        );
        final childSegment = D4.getRequiredArg<String>(
          positional,
          1,
          'childSegment',
          'add',
        );
        final itemId = D4.getOptionalNamedArg<String?>(named, 'itemId');
        final date = D4.getOptionalNamedArg<DateTime?>(named, 'date');
        return t.add(parentPath, childSegment, itemId: itemId, date: date);
      },
    },
    constructorSignatures: {
      '': 'const SpecNodeCreator(SpecModel model, SpecDocument document)',
    },
    methodSignatures: {
      'add':
          'String add(String parentPath, String childSegment, {String? itemId, DateTime? date})',
    },
    getterSignatures: {
      'model': 'SpecModel get model',
      'document': 'SpecDocument get document',
    },
  );
}

// =============================================================================
// SpecDeriveChange Bridge
// =============================================================================

BridgedClass _createSpecDeriveChangeBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_18.SpecDeriveChange,
    name: 'SpecDeriveChange',
    isAssignable: (v) => v is $tom_som_dart_runtime_18.SpecDeriveChange,
    constructors: {
      '': (visitor, positional, named) {
        final step = D4.getRequiredNamedArg<int>(
          named,
          'step',
          'SpecDeriveChange',
        );
        final kind = D4.getRequiredNamedArg<String>(
          named,
          'kind',
          'SpecDeriveChange',
        );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecDeriveChange',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final oldValue = D4.getNamedArgWithDefault<String>(
          named,
          'oldValue',
          '',
        );
        final newValue = D4.getNamedArgWithDefault<String>(
          named,
          'newValue',
          '',
        );
        return $tom_som_dart_runtime_18.SpecDeriveChange(
          step: step,
          kind: kind,
          path: path,
          field: field,
          oldValue: oldValue,
          newValue: newValue,
        );
      },
    },
    getters: {
      'step': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_18.SpecDeriveChange>(
            target,
            'SpecDeriveChange',
          )
          .step,
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_18.SpecDeriveChange>(
            target,
            'SpecDeriveChange',
          )
          .kind,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_18.SpecDeriveChange>(
            target,
            'SpecDeriveChange',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_18.SpecDeriveChange>(
            target,
            'SpecDeriveChange',
          )
          .field,
      'oldValue': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_18.SpecDeriveChange>(
            target,
            'SpecDeriveChange',
          )
          .oldValue,
      'newValue': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_18.SpecDeriveChange>(
            target,
            'SpecDeriveChange',
          )
          .newValue,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_18.SpecDeriveChange>(
          target,
          'SpecDeriveChange',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecDeriveChange({required int step, required String kind, required String path, String? field, String oldValue = \'\', String newValue = \'\'})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'step': 'int get step',
      'kind': 'String get kind',
      'path': 'String get path',
      'field': 'String? get field',
      'oldValue': 'String get oldValue',
      'newValue': 'String get newValue',
    },
  );
}

// =============================================================================
// SpecDeriveResult Bridge
// =============================================================================

BridgedClass _createSpecDeriveResultBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_18.SpecDeriveResult,
    name: 'SpecDeriveResult',
    isAssignable: (v) => v is $tom_som_dart_runtime_18.SpecDeriveResult,
    constructors: {
      '': (visitor, positional, named) {
        final document = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_8.SpecDocument>(
              named,
              'document',
              'SpecDeriveResult',
            );
        if (!named.containsKey('changes') || named['changes'] == null) {
          throw ArgumentError(
            'SpecDeriveResult: Missing required named argument "changes"',
          );
        }
        final changes = D4
            .coerceList<$tom_som_dart_runtime_18.SpecDeriveChange>(
              named['changes'],
              'changes',
            );
        if (!named.containsKey('unresolved') || named['unresolved'] == null) {
          throw ArgumentError(
            'SpecDeriveResult: Missing required named argument "unresolved"',
          );
        }
        final unresolved = D4
            .coerceList<$tom_som_dart_runtime_36.SpecValidationError>(
              named['unresolved'],
              'unresolved',
            );
        final renamed = named.containsKey('renamed') && named['renamed'] != null
            ? D4.coerceMap<String, String>(named['renamed'], 'renamed')
            : const <String, String>{};
        return $tom_som_dart_runtime_18.SpecDeriveResult(
          document: document,
          changes: changes,
          unresolved: unresolved,
          renamed: renamed,
        );
      },
    },
    getters: {
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_18.SpecDeriveResult>(
            target,
            'SpecDeriveResult',
          )
          .document,
      'changes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_18.SpecDeriveResult>(
            target,
            'SpecDeriveResult',
          )
          .changes,
      'unresolved': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_18.SpecDeriveResult>(
            target,
            'SpecDeriveResult',
          )
          .unresolved,
      'renamed': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_18.SpecDeriveResult>(
            target,
            'SpecDeriveResult',
          )
          .renamed,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_18.SpecDeriveResult>(
          target,
          'SpecDeriveResult',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecDeriveResult({required SpecDocument document, required List<SpecDeriveChange> changes, required List<SpecValidationError> unresolved, Map<String, String> renamed = const {}})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'document': 'SpecDocument get document',
      'changes': 'List<SpecDeriveChange> get changes',
      'unresolved': 'List<SpecValidationError> get unresolved',
      'renamed': 'Map<String, String> get renamed',
    },
  );
}

// =============================================================================
// SpecPlaceException Bridge
// =============================================================================

BridgedClass _createSpecPlaceExceptionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_26.SpecPlaceException,
    name: 'SpecPlaceException',
    isAssignable: (v) => v is $tom_som_dart_runtime_26.SpecPlaceException,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 3, 'SpecPlaceException');
        final problem = D4
            .getRequiredArg<$tom_som_dart_runtime_26.SpecPlaceProblem>(
              positional,
              0,
              'problem',
              'SpecPlaceException',
            );
        final text = D4.getRequiredArg<String>(
          positional,
          1,
          'text',
          'SpecPlaceException',
        );
        final message = D4.getRequiredArg<String>(
          positional,
          2,
          'message',
          'SpecPlaceException',
        );
        return $tom_som_dart_runtime_26.SpecPlaceException(
          problem,
          text,
          message,
        );
      },
    },
    getters: {
      'problem': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceException>(
            target,
            'SpecPlaceException',
          )
          .problem,
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceException>(
            target,
            'SpecPlaceException',
          )
          .text,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceException>(
            target,
            'SpecPlaceException',
          )
          .message,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_26.SpecPlaceException>(
              target,
              'SpecPlaceException',
            );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SpecPlaceException(SpecPlaceProblem problem, String text, String message)',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'problem': 'SpecPlaceProblem get problem',
      'text': 'String get text',
      'message': 'String get message',
    },
  );
}

// =============================================================================
// SpecPlace Bridge
// =============================================================================

BridgedClass _createSpecPlaceBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_26.SpecPlace,
    name: 'SpecPlace',
    isAssignable: (v) => v is $tom_som_dart_runtime_26.SpecPlace,
    constructors: {
      '': (visitor, positional, named) {
        final text = D4.getRequiredNamedArg<String>(named, 'text', 'SpecPlace');
        final scoped = D4.getRequiredNamedArg<bool>(
          named,
          'scoped',
          'SpecPlace',
        );
        if (!named.containsKey('prefix') || named['prefix'] == null) {
          throw ArgumentError(
            'SpecPlace: Missing required named argument "prefix"',
          );
        }
        final prefix = D4.coerceList<String>(named['prefix'], 'prefix');
        final sectionId = D4.getRequiredNamedArg<String>(
          named,
          'sectionId',
          'SpecPlace',
        );
        final slot = D4.getOptionalNamedArg<String?>(named, 'slot');
        return $tom_som_dart_runtime_26.SpecPlace(
          text: text,
          scoped: scoped,
          prefix: prefix,
          sectionId: sectionId,
          slot: slot,
        );
      },
    },
    getters: {
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlace>(
            target,
            'SpecPlace',
          )
          .text,
      'scoped': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlace>(
            target,
            'SpecPlace',
          )
          .scoped,
      'prefix': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlace>(
            target,
            'SpecPlace',
          )
          .prefix,
      'sectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlace>(
            target,
            'SpecPlace',
          )
          .sectionId,
      'slot': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlace>(
            target,
            'SpecPlace',
          )
          .slot,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_26.SpecPlace>(
          target,
          'SpecPlace',
        );
        return t.toJson();
      },
      'resolve': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_26.SpecPlace>(
          target,
          'SpecPlace',
        );
        D4.requireMinArgs(positional, 2, 'resolve');
        final refl = D4.getRequiredArg<$tom_som_dart_runtime_28.SpecReflection>(
          positional,
          0,
          'refl',
          'resolve',
        );
        final anchor = D4.getRequiredArg<String>(
          positional,
          1,
          'anchor',
          'resolve',
        );
        return t.resolve(refl, anchor);
      },
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_26.SpecPlace>(
          target,
          'SpecPlace',
        );
        return t.toString();
      },
    },
    staticMethods: {
      'parse': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'parse');
        final text = D4.getRequiredArg<String>(positional, 0, 'text', 'parse');
        return $tom_som_dart_runtime_26.SpecPlace.parse(text);
      },
      'tryParse': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'tryParse');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'tryParse',
        );
        return $tom_som_dart_runtime_26.SpecPlace.tryParse(text);
      },
    },
    constructorSignatures: {
      '': 'const SpecPlace({required String text, required bool scoped, required List<String> prefix, required String sectionId, String? slot})',
    },
    methodSignatures: {
      'toJson': 'Map<String, Object?> toJson()',
      'resolve':
          'SpecPlaceResolution resolve(SpecReflection refl, String anchor)',
      'toString': 'String toString()',
    },
    getterSignatures: {
      'text': 'String get text',
      'scoped': 'bool get scoped',
      'prefix': 'List<String> get prefix',
      'sectionId': 'String get sectionId',
      'slot': 'String? get slot',
    },
    staticMethodSignatures: {
      'parse': 'SpecPlace parse(String text)',
      'tryParse': 'SpecPlace? tryParse(String text)',
    },
  );
}

// =============================================================================
// SpecPlaceResolution Bridge
// =============================================================================

BridgedClass _createSpecPlaceResolutionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_26.SpecPlaceResolution,
    name: 'SpecPlaceResolution',
    isAssignable: (v) => v is $tom_som_dart_runtime_26.SpecPlaceResolution,
    constructors: {
      '': (visitor, positional, named) {
        final place = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_26.SpecPlace>(
              named,
              'place',
              'SpecPlaceResolution',
            );
        final kind = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_26.SpecPlaceKind>(
              named,
              'kind',
              'SpecPlaceResolution',
            );
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecPlaceResolution',
        );
        final className = D4.getRequiredNamedArg<String>(
          named,
          'className',
          'SpecPlaceResolution',
        );
        if (!named.containsKey('sectionIds') || named['sectionIds'] == null) {
          throw ArgumentError(
            'SpecPlaceResolution: Missing required named argument "sectionIds"',
          );
        }
        final sectionIds = D4.coerceList<String>(
          named['sectionIds'],
          'sectionIds',
        );
        final formField = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_22.FormFieldSpec?>(
              named,
              'formField',
            );
        return $tom_som_dart_runtime_26.SpecPlaceResolution(
          place: place,
          kind: kind,
          path: path,
          className: className,
          sectionIds: sectionIds,
          formField: formField,
        );
      },
    },
    getters: {
      'place': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceResolution>(
            target,
            'SpecPlaceResolution',
          )
          .place,
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceResolution>(
            target,
            'SpecPlaceResolution',
          )
          .kind,
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceResolution>(
            target,
            'SpecPlaceResolution',
          )
          .path,
      'formField': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceResolution>(
            target,
            'SpecPlaceResolution',
          )
          .formField,
      'className': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceResolution>(
            target,
            'SpecPlaceResolution',
          )
          .className,
      'sectionIds': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceResolution>(
            target,
            'SpecPlaceResolution',
          )
          .sectionIds,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceResolution>(
            target,
            'SpecPlaceResolution',
          )
          .field,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_26.SpecPlaceResolution>(
              target,
              'SpecPlaceResolution',
            );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecPlaceResolution({required SpecPlace place, required SpecPlaceKind kind, required String path, required String className, required List<String> sectionIds, FormFieldSpec? formField})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'place': 'SpecPlace get place',
      'kind': 'SpecPlaceKind get kind',
      'path': 'String get path',
      'formField': 'FormFieldSpec? get formField',
      'className': 'String get className',
      'sectionIds': 'List<String> get sectionIds',
      'field': 'String? get field',
    },
  );
}

// =============================================================================
// SpecPlaceFilter Bridge
// =============================================================================

BridgedClass _createSpecPlaceFilterBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_26.SpecPlaceFilter,
    name: 'SpecPlaceFilter',
    isAssignable: (v) => v is $tom_som_dart_runtime_26.SpecPlaceFilter,
    constructors: {
      '': (visitor, positional, named) {
        final text = D4.getRequiredNamedArg<String>(
          named,
          'text',
          'SpecPlaceFilter',
        );
        final scoped = D4.getRequiredNamedArg<bool>(
          named,
          'scoped',
          'SpecPlaceFilter',
        );
        final sectionId = D4.getRequiredNamedArg<String>(
          named,
          'sectionId',
          'SpecPlaceFilter',
        );
        final field = D4.getOptionalNamedArg<String?>(named, 'field');
        final values = named.containsKey('values') && named['values'] != null
            ? D4.coerceList<String>(named['values'], 'values')
            : const <String>[];
        final parent = D4.getNamedArgWithDefault<bool>(named, 'parent', false);
        return $tom_som_dart_runtime_26.SpecPlaceFilter(
          text: text,
          scoped: scoped,
          sectionId: sectionId,
          field: field,
          values: values,
          parent: parent,
        );
      },
    },
    getters: {
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceFilter>(
            target,
            'SpecPlaceFilter',
          )
          .text,
      'scoped': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceFilter>(
            target,
            'SpecPlaceFilter',
          )
          .scoped,
      'parent': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceFilter>(
            target,
            'SpecPlaceFilter',
          )
          .parent,
      'sectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceFilter>(
            target,
            'SpecPlaceFilter',
          )
          .sectionId,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceFilter>(
            target,
            'SpecPlaceFilter',
          )
          .field,
      'values': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceFilter>(
            target,
            'SpecPlaceFilter',
          )
          .values,
      'place': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecPlaceFilter>(
            target,
            'SpecPlaceFilter',
          )
          .place,
    },
    methods: {
      'within': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_26.SpecPlaceFilter>(
          target,
          'SpecPlaceFilter',
        );
        D4.requireMinArgs(positional, 1, 'within');
        final owner = D4.getRequiredArg<String>(
          positional,
          0,
          'owner',
          'within',
        );
        return t.within(owner);
      },
      'matches': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_26.SpecPlaceFilter>(
          target,
          'SpecPlaceFilter',
        );
        D4.requireMinArgs(positional, 1, 'matches');
        if (positional.isEmpty) {
          throw ArgumentError(
            'matches: Missing required argument "stored" at position 0',
          );
        }
        final stored = D4.coerceList<String>(positional[0], 'stored');
        return t.matches(stored);
      },
      'resolve': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_26.SpecPlaceFilter>(
          target,
          'SpecPlaceFilter',
        );
        D4.requireMinArgs(positional, 2, 'resolve');
        final refl = D4.getRequiredArg<$tom_som_dart_runtime_28.SpecReflection>(
          positional,
          0,
          'refl',
          'resolve',
        );
        final anchor = D4.getRequiredArg<String>(
          positional,
          1,
          'anchor',
          'resolve',
        );
        return t.resolve(refl, anchor);
      },
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_26.SpecPlaceFilter>(
          target,
          'SpecPlaceFilter',
        );
        return t.toJson();
      },
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_26.SpecPlaceFilter>(
          target,
          'SpecPlaceFilter',
        );
        return t.toString();
      },
    },
    staticMethods: {
      'parse': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'parse');
        final text = D4.getRequiredArg<String>(positional, 0, 'text', 'parse');
        return $tom_som_dart_runtime_26.SpecPlaceFilter.parse(text);
      },
      'tryParseCount': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'tryParseCount');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'tryParseCount',
        );
        return $tom_som_dart_runtime_26.SpecPlaceFilter.tryParseCount(text);
      },
      'tryParse': (visitor, positional, named, typeArgs) {
        D4.requireMinArgs(positional, 1, 'tryParse');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'tryParse',
        );
        return $tom_som_dart_runtime_26.SpecPlaceFilter.tryParse(text);
      },
    },
    constructorSignatures: {
      '': 'const SpecPlaceFilter({required String text, required bool scoped, required String sectionId, String? field, List<String> values = const [], bool parent = false})',
    },
    methodSignatures: {
      'within': 'String? within(String owner)',
      'matches': 'bool matches(Iterable<String> stored)',
      'resolve':
          'SpecPlaceResolution resolve(SpecReflection refl, String anchor)',
      'toJson': 'Map<String, Object?> toJson()',
      'toString': 'String toString()',
    },
    getterSignatures: {
      'text': 'String get text',
      'scoped': 'bool get scoped',
      'parent': 'bool get parent',
      'sectionId': 'String get sectionId',
      'field': 'String? get field',
      'values': 'List<String> get values',
      'place': 'SpecPlace get place',
    },
    staticMethodSignatures: {
      'parse': 'SpecPlaceFilter parse(String text)',
      'tryParseCount': 'SpecPlaceFilter? tryParseCount(String text)',
      'tryParse': 'SpecPlaceFilter? tryParse(String text)',
    },
  );
}

// =============================================================================
// SpecSameAsBinding Bridge
// =============================================================================

BridgedClass _createSpecSameAsBindingBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_26.SpecSameAsBinding,
    name: 'SpecSameAsBinding',
    isAssignable: (v) => v is $tom_som_dart_runtime_26.SpecSameAsBinding,
    constructors: {
      '': (visitor, positional, named) {
        final root = D4.getRequiredNamedArg<String>(
          named,
          'root',
          'SpecSameAsBinding',
        );
        final className = D4.getRequiredNamedArg<String>(
          named,
          'className',
          'SpecSameAsBinding',
        );
        final copyPath = D4.getRequiredNamedArg<String>(
          named,
          'copyPath',
          'SpecSameAsBinding',
        );
        if (!named.containsKey('copySectionIds') ||
            named['copySectionIds'] == null) {
          throw ArgumentError(
            'SpecSameAsBinding: Missing required named argument "copySectionIds"',
          );
        }
        final copySectionIds = D4.coerceList<String>(
          named['copySectionIds'],
          'copySectionIds',
        );
        final holderPath = D4.getOptionalNamedArg<String?>(named, 'holderPath');
        final holderSectionIds = D4.coerceListOrNull<String>(
          named['holderSectionIds'],
          'holderSectionIds',
        );
        final problem = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_26.SpecPlaceProblem?>(
              named,
              'problem',
            );
        return $tom_som_dart_runtime_26.SpecSameAsBinding(
          root: root,
          className: className,
          copyPath: copyPath,
          copySectionIds: copySectionIds,
          holderPath: holderPath,
          holderSectionIds: holderSectionIds,
          problem: problem,
        );
      },
    },
    getters: {
      'root': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecSameAsBinding>(
            target,
            'SpecSameAsBinding',
          )
          .root,
      'className': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecSameAsBinding>(
            target,
            'SpecSameAsBinding',
          )
          .className,
      'copyPath': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecSameAsBinding>(
            target,
            'SpecSameAsBinding',
          )
          .copyPath,
      'copySectionIds': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecSameAsBinding>(
            target,
            'SpecSameAsBinding',
          )
          .copySectionIds,
      'holderPath': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecSameAsBinding>(
            target,
            'SpecSameAsBinding',
          )
          .holderPath,
      'holderSectionIds': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecSameAsBinding>(
            target,
            'SpecSameAsBinding',
          )
          .holderSectionIds,
      'problem': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecSameAsBinding>(
            target,
            'SpecSameAsBinding',
          )
          .problem,
    },
    methods: {
      'toJson': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_26.SpecSameAsBinding>(
          target,
          'SpecSameAsBinding',
        );
        return t.toJson();
      },
    },
    constructorSignatures: {
      '': 'const SpecSameAsBinding({required String root, required String className, required String copyPath, required List<String> copySectionIds, String? holderPath, List<String>? holderSectionIds, SpecPlaceProblem? problem})',
    },
    methodSignatures: {'toJson': 'Map<String, Object?> toJson()'},
    getterSignatures: {
      'root': 'String get root',
      'className': 'String get className',
      'copyPath': 'String get copyPath',
      'copySectionIds': 'List<String> get copySectionIds',
      'holderPath': 'String? get holderPath',
      'holderSectionIds': 'List<String>? get holderSectionIds',
      'problem': 'SpecPlaceProblem? get problem',
    },
  );
}

// =============================================================================
// SpecSectionPosition Bridge
// =============================================================================

BridgedClass _createSpecSectionPositionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_26.SpecSectionPosition,
    name: 'SpecSectionPosition',
    isAssignable: (v) => v is $tom_som_dart_runtime_26.SpecSectionPosition,
    constructors: {
      '': (visitor, positional, named) {
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecSectionPosition',
        );
        final className = D4.getRequiredNamedArg<String>(
          named,
          'className',
          'SpecSectionPosition',
        );
        if (!named.containsKey('sectionIds') || named['sectionIds'] == null) {
          throw ArgumentError(
            'SpecSectionPosition: Missing required named argument "sectionIds"',
          );
        }
        final sectionIds = D4.coerceList<String>(
          named['sectionIds'],
          'sectionIds',
        );
        final isMember = D4.getRequiredNamedArg<bool>(
          named,
          'isMember',
          'SpecSectionPosition',
        );
        final member = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_22.SpecField?>(
              named,
              'member',
            );
        return $tom_som_dart_runtime_26.SpecSectionPosition(
          path: path,
          className: className,
          sectionIds: sectionIds,
          isMember: isMember,
          member: member,
        );
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecSectionPosition>(
            target,
            'SpecSectionPosition',
          )
          .path,
      'className': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecSectionPosition>(
            target,
            'SpecSectionPosition',
          )
          .className,
      'sectionIds': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecSectionPosition>(
            target,
            'SpecSectionPosition',
          )
          .sectionIds,
      'member': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecSectionPosition>(
            target,
            'SpecSectionPosition',
          )
          .member,
      'isMember': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_26.SpecSectionPosition>(
            target,
            'SpecSectionPosition',
          )
          .isMember,
    },
    constructorSignatures: {
      '': 'const SpecSectionPosition({required String path, required String className, required List<String> sectionIds, required bool isMember, SpecField? member})',
    },
    getterSignatures: {
      'path': 'String get path',
      'className': 'String get className',
      'sectionIds': 'List<String> get sectionIds',
      'member': 'SpecField? get member',
      'isMember': 'bool get isMember',
    },
  );
}

// =============================================================================
// SpecNodeProjection Bridge
// =============================================================================

BridgedClass _createSpecNodeProjectionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_27.SpecNodeProjection,
    name: 'SpecNodeProjection',
    isAssignable: (v) => v is $tom_som_dart_runtime_27.SpecNodeProjection,
    constructors: {
      '': (visitor, positional, named) {
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecNodeProjection',
        );
        final kind = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_28.SpecNodeKind>(
              named,
              'kind',
              'SpecNodeProjection',
            );
        final classId = D4.getOptionalNamedArg<String?>(named, 'classId');
        final sectionId = D4.getOptionalNamedArg<String?>(named, 'sectionId');
        final mapsTo = D4.getOptionalNamedArg<String?>(named, 'mapsTo');
        final detailedIn = D4.getOptionalNamedArg<String?>(named, 'detailedIn');
        final headline = D4.getOptionalNamedArg<String?>(named, 'headline');
        final searchableStrings =
            named.containsKey('searchableStrings') &&
                named['searchableStrings'] != null
            ? D4.coerceList<String>(
                named['searchableStrings'],
                'searchableStrings',
              )
            : const <String>[];
        final hasValue = D4.getNamedArgWithDefault<bool>(
          named,
          'hasValue',
          false,
        );
        return $tom_som_dart_runtime_27.SpecNodeProjection(
          path: path,
          kind: kind,
          classId: classId,
          sectionId: sectionId,
          mapsTo: mapsTo,
          detailedIn: detailedIn,
          headline: headline,
          searchableStrings: searchableStrings,
          hasValue: hasValue,
        );
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecNodeProjection>(
            target,
            'SpecNodeProjection',
          )
          .path,
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecNodeProjection>(
            target,
            'SpecNodeProjection',
          )
          .kind,
      'classId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecNodeProjection>(
            target,
            'SpecNodeProjection',
          )
          .classId,
      'sectionId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecNodeProjection>(
            target,
            'SpecNodeProjection',
          )
          .sectionId,
      'mapsTo': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecNodeProjection>(
            target,
            'SpecNodeProjection',
          )
          .mapsTo,
      'detailedIn': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecNodeProjection>(
            target,
            'SpecNodeProjection',
          )
          .detailedIn,
      'headline': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecNodeProjection>(
            target,
            'SpecNodeProjection',
          )
          .headline,
      'searchableStrings': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecNodeProjection>(
            target,
            'SpecNodeProjection',
          )
          .searchableStrings,
      'hasValue': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecNodeProjection>(
            target,
            'SpecNodeProjection',
          )
          .hasValue,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_27.SpecNodeProjection>(
              target,
              'SpecNodeProjection',
            );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SpecNodeProjection({required String path, required SpecNodeKind kind, String? classId, String? sectionId, String? mapsTo, String? detailedIn, String? headline, List<String> searchableStrings = const [], bool hasValue = false})',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'path': 'String get path',
      'kind': 'SpecNodeKind get kind',
      'classId': 'String? get classId',
      'sectionId': 'String? get sectionId',
      'mapsTo': 'String? get mapsTo',
      'detailedIn': 'String? get detailedIn',
      'headline': 'String? get headline',
      'searchableStrings': 'List<String> get searchableStrings',
      'hasValue': 'bool get hasValue',
    },
  );
}

// =============================================================================
// SpecQueryMatch Bridge
// =============================================================================

BridgedClass _createSpecQueryMatchBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_27.SpecQueryMatch,
    name: 'SpecQueryMatch',
    isAssignable: (v) => v is $tom_som_dart_runtime_27.SpecQueryMatch,
    constructors: {
      '': (visitor, positional, named) {
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecQueryMatch',
        );
        final kind = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_28.SpecNodeKind>(
              named,
              'kind',
              'SpecQueryMatch',
            );
        final classId = D4.getOptionalNamedArg<String?>(named, 'classId');
        final headline = D4.getOptionalNamedArg<String?>(named, 'headline');
        final snippet = D4.getOptionalNamedArg<String?>(named, 'snippet');
        final matchSpans =
            named.containsKey('matchSpans') && named['matchSpans'] != null
            ? D4.coerceList<$tom_som_dart_runtime_34.SpecMatchSpan>(
                named['matchSpans'],
                'matchSpans',
              )
            : const <$tom_som_dart_runtime_34.SpecMatchSpan>[];
        return $tom_som_dart_runtime_27.SpecQueryMatch(
          path: path,
          kind: kind,
          classId: classId,
          headline: headline,
          snippet: snippet,
          matchSpans: matchSpans,
        );
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQueryMatch>(
            target,
            'SpecQueryMatch',
          )
          .path,
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQueryMatch>(
            target,
            'SpecQueryMatch',
          )
          .kind,
      'classId': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQueryMatch>(
            target,
            'SpecQueryMatch',
          )
          .classId,
      'headline': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQueryMatch>(
            target,
            'SpecQueryMatch',
          )
          .headline,
      'snippet': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQueryMatch>(
            target,
            'SpecQueryMatch',
          )
          .snippet,
      'matchSpans': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQueryMatch>(
            target,
            'SpecQueryMatch',
          )
          .matchSpans,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_27.SpecQueryMatch>(
          target,
          'SpecQueryMatch',
        );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SpecQueryMatch({required String path, required SpecNodeKind kind, String? classId, String? headline, String? snippet, List<SpecMatchSpan> matchSpans = const []})',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'path': 'String get path',
      'kind': 'SpecNodeKind get kind',
      'classId': 'String? get classId',
      'headline': 'String? get headline',
      'snippet': 'String? get snippet',
      'matchSpans': 'List<SpecMatchSpan> get matchSpans',
    },
  );
}

// =============================================================================
// SpecQuery Bridge
// =============================================================================

BridgedClass _createSpecQueryBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_27.SpecQuery,
    name: 'SpecQuery',
    isAssignable: (v) => v is $tom_som_dart_runtime_27.SpecQuery,
    constructors: {
      '': (visitor, positional, named) {
        final text = D4.getOptionalNamedArg<String?>(named, 'text');
        final regex = D4.getNamedArgWithDefault<bool>(named, 'regex', false);
        final caseInsensitive = D4.getNamedArgWithDefault<bool>(
          named,
          'caseInsensitive',
          false,
        );
        final kinds = D4.coerceSetOrNull<$tom_som_dart_runtime_28.SpecNodeKind>(
          named['kinds'],
          'kinds',
        );
        final className = D4.getOptionalNamedArg<String?>(named, 'className');
        final sectionIdExact = D4.getOptionalNamedArg<String?>(
          named,
          'sectionIdExact',
        );
        final sectionIdPrefix = D4.getOptionalNamedArg<String?>(
          named,
          'sectionIdPrefix',
        );
        final pathGlob = D4.getOptionalNamedArg<String?>(named, 'pathGlob');
        final mapsTo = D4.getOptionalNamedArg<String?>(named, 'mapsTo');
        final detailedIn = D4.getOptionalNamedArg<String?>(named, 'detailedIn');
        final state = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_27.SpecStateFilter?>(
              named,
              'state',
            );
        return $tom_som_dart_runtime_27.SpecQuery(
          text: text,
          regex: regex,
          caseInsensitive: caseInsensitive,
          kinds: kinds,
          className: className,
          sectionIdExact: sectionIdExact,
          sectionIdPrefix: sectionIdPrefix,
          pathGlob: pathGlob,
          mapsTo: mapsTo,
          detailedIn: detailedIn,
          state: state,
        );
      },
    },
    getters: {
      'text': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQuery>(
            target,
            'SpecQuery',
          )
          .text,
      'regex': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQuery>(
            target,
            'SpecQuery',
          )
          .regex,
      'caseInsensitive': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQuery>(
            target,
            'SpecQuery',
          )
          .caseInsensitive,
      'kinds': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQuery>(
            target,
            'SpecQuery',
          )
          .kinds,
      'className': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQuery>(
            target,
            'SpecQuery',
          )
          .className,
      'sectionIdExact': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQuery>(
            target,
            'SpecQuery',
          )
          .sectionIdExact,
      'sectionIdPrefix': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQuery>(
            target,
            'SpecQuery',
          )
          .sectionIdPrefix,
      'pathGlob': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQuery>(
            target,
            'SpecQuery',
          )
          .pathGlob,
      'mapsTo': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQuery>(
            target,
            'SpecQuery',
          )
          .mapsTo,
      'detailedIn': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQuery>(
            target,
            'SpecQuery',
          )
          .detailedIn,
      'state': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQuery>(
            target,
            'SpecQuery',
          )
          .state,
    },
    constructorSignatures: {
      '': 'const SpecQuery({String? text, bool regex = false, bool caseInsensitive = false, Set<SpecNodeKind>? kinds, String? className, String? sectionIdExact, String? sectionIdPrefix, String? pathGlob, String? mapsTo, String? detailedIn, SpecStateFilter? state})',
    },
    getterSignatures: {
      'text': 'String? get text',
      'regex': 'bool get regex',
      'caseInsensitive': 'bool get caseInsensitive',
      'kinds': 'Set<SpecNodeKind>? get kinds',
      'className': 'String? get className',
      'sectionIdExact': 'String? get sectionIdExact',
      'sectionIdPrefix': 'String? get sectionIdPrefix',
      'pathGlob': 'String? get pathGlob',
      'mapsTo': 'String? get mapsTo',
      'detailedIn': 'String? get detailedIn',
      'state': 'SpecStateFilter? get state',
    },
  );
}

// =============================================================================
// SpecQueryEngine Bridge
// =============================================================================

BridgedClass _createSpecQueryEngineBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_27.SpecQueryEngine,
    name: 'SpecQueryEngine',
    isAssignable: (v) => v is $tom_som_dart_runtime_27.SpecQueryEngine,
    constructors: {
      '': (visitor, positional, named) {
        final model = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_22.SpecModel>(
              named,
              'model',
              'SpecQueryEngine',
            );
        final document = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_8.SpecDocument>(
              named,
              'document',
              'SpecQueryEngine',
            );
        return $tom_som_dart_runtime_27.SpecQueryEngine(
          model: model,
          document: document,
        );
      },
    },
    getters: {
      'model': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQueryEngine>(
            target,
            'SpecQueryEngine',
          )
          .model,
      'document': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQueryEngine>(
            target,
            'SpecQueryEngine',
          )
          .document,
    },
    methods: {
      'query': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_27.SpecQueryEngine>(
          target,
          'SpecQueryEngine',
        );
        D4.requireMinArgs(positional, 1, 'query');
        final query = D4.getRequiredArg<$tom_som_dart_runtime_27.SpecQuery>(
          positional,
          0,
          'query',
          'query',
        );
        return t.query(query);
      },
      'projectNodes': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_27.SpecQueryEngine>(
          target,
          'SpecQueryEngine',
        );
        return t.projectNodes();
      },
      'projectNode': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_27.SpecQueryEngine>(
          target,
          'SpecQueryEngine',
        );
        D4.requireMinArgs(positional, 1, 'projectNode');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'projectNode',
        );
        return t.projectNode(path);
      },
    },
    constructorSignatures: {
      '': 'SpecQueryEngine({required SpecModel model, required SpecDocument document})',
    },
    methodSignatures: {
      'query': 'SpecQueryCursor query(SpecQuery query)',
      'projectNodes': 'Iterable<SpecNodeProjection> projectNodes()',
      'projectNode': 'SpecNodeProjection? projectNode(String path)',
    },
    getterSignatures: {
      'model': 'SpecModel get model',
      'document': 'SpecDocument get document',
    },
  );
}

// =============================================================================
// SpecQueryCursor Bridge
// =============================================================================

BridgedClass _createSpecQueryCursorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_27.SpecQueryCursor,
    name: 'SpecQueryCursor',
    isAssignable: (v) => v is $tom_som_dart_runtime_27.SpecQueryCursor,
    constructors: {},
    getters: {
      'count': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_27.SpecQueryCursor>(
            target,
            'SpecQueryCursor',
          )
          .count,
    },
    methods: {
      'next': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_27.SpecQueryCursor>(
          target,
          'SpecQueryCursor',
        );
        return t.next();
      },
      'take': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_27.SpecQueryCursor>(
          target,
          'SpecQueryCursor',
        );
        D4.requireMinArgs(positional, 1, 'take');
        final n = D4.getRequiredArg<int>(positional, 0, 'n', 'take');
        return t.take(n);
      },
      'toList': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_27.SpecQueryCursor>(
          target,
          'SpecQueryCursor',
        );
        return t.toList();
      },
    },
    methodSignatures: {
      'next': 'SpecQueryMatch? next()',
      'take': 'List<SpecQueryMatch> take(int n)',
      'toList': 'List<SpecQueryMatch> toList()',
    },
    getterSignatures: {'count': 'int get count'},
  );
}

// =============================================================================
// SpecSectionIdCollision Bridge
// =============================================================================

BridgedClass _createSpecSectionIdCollisionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_32.SpecSectionIdCollision,
    name: 'SpecSectionIdCollision',
    isAssignable: (v) => v is $tom_som_dart_runtime_32.SpecSectionIdCollision,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecSectionIdCollision');
        final id = D4.getRequiredArg<String>(
          positional,
          0,
          'id',
          'SpecSectionIdCollision',
        );
        final listPath = D4.getRequiredArg<String>(
          positional,
          1,
          'listPath',
          'SpecSectionIdCollision',
        );
        return $tom_som_dart_runtime_32.SpecSectionIdCollision(id, listPath);
      },
    },
    getters: {
      'id': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_32.SpecSectionIdCollision>(
            target,
            'SpecSectionIdCollision',
          )
          .id,
      'listPath': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_32.SpecSectionIdCollision>(
            target,
            'SpecSectionIdCollision',
          )
          .listPath,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_32.SpecSectionIdCollision>(
              target,
              'SpecSectionIdCollision',
            );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SpecSectionIdCollision(String id, String listPath)',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'id': 'String get id',
      'listPath': 'String get listPath',
    },
  );
}

// =============================================================================
// SpecResolution Bridge
// =============================================================================

BridgedClass _createSpecResolutionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_28.SpecResolution,
    name: 'SpecResolution',
    isAssignable: (v) => v is $tom_som_dart_runtime_28.SpecResolution,
    constructors: {
      '': (visitor, positional, named) {
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecResolution',
        );
        final kind = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_28.SpecNodeKind>(
              named,
              'kind',
              'SpecResolution',
            );
        final root = D4.getRequiredNamedArg<$tom_som_dart_runtime_22.SpecRoot>(
          named,
          'root',
          'SpecResolution',
        );
        final field = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_22.SpecField?>(
              named,
              'field',
            );
        final targetClass = D4
            .getOptionalNamedArg<$tom_som_dart_runtime_22.SpecClass?>(
              named,
              'targetClass',
            );
        return $tom_som_dart_runtime_28.SpecResolution(
          path: path,
          kind: kind,
          root: root,
          field: field,
          targetClass: targetClass,
        );
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_28.SpecResolution>(
            target,
            'SpecResolution',
          )
          .path,
      'kind': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_28.SpecResolution>(
            target,
            'SpecResolution',
          )
          .kind,
      'root': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_28.SpecResolution>(
            target,
            'SpecResolution',
          )
          .root,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_28.SpecResolution>(
            target,
            'SpecResolution',
          )
          .field,
      'targetClass': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_28.SpecResolution>(
            target,
            'SpecResolution',
          )
          .targetClass,
      'isValueLeaf': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_28.SpecResolution>(
            target,
            'SpecResolution',
          )
          .isValueLeaf,
    },
    constructorSignatures: {
      '': 'const SpecResolution({required String path, required SpecNodeKind kind, required SpecRoot root, SpecField? field, SpecClass? targetClass})',
    },
    getterSignatures: {
      'path': 'String get path',
      'kind': 'SpecNodeKind get kind',
      'root': 'SpecRoot get root',
      'field': 'SpecField? get field',
      'targetClass': 'SpecClass? get targetClass',
      'isValueLeaf': 'bool get isValueLeaf',
    },
  );
}

// =============================================================================
// SpecReflection Bridge
// =============================================================================

BridgedClass _createSpecReflectionBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_28.SpecReflection,
    name: 'SpecReflection',
    isAssignable: (v) => v is $tom_som_dart_runtime_28.SpecReflection,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecReflection');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'SpecReflection',
        );
        return $tom_som_dart_runtime_28.SpecReflection(model);
      },
    },
    getters: {
      'model': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_28.SpecReflection>(
            target,
            'SpecReflection',
          )
          .model,
      'roots': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_28.SpecReflection>(
            target,
            'SpecReflection',
          )
          .roots,
      'classes': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_28.SpecReflection>(
            target,
            'SpecReflection',
          )
          .classes,
    },
    methods: {
      'classNamed': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_28.SpecReflection>(
          target,
          'SpecReflection',
        );
        D4.requireMinArgs(positional, 1, 'classNamed');
        final name = D4.getRequiredArg<String?>(
          positional,
          0,
          'name',
          'classNamed',
        );
        return t.classNamed(name);
      },
      'fieldsOf': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_28.SpecReflection>(
          target,
          'SpecReflection',
        );
        D4.requireMinArgs(positional, 1, 'fieldsOf');
        final className = D4.getRequiredArg<String>(
          positional,
          0,
          'className',
          'fieldsOf',
        );
        return t.fieldsOf(className);
      },
      'annotationsOf': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_28.SpecReflection>(
          target,
          'SpecReflection',
        );
        D4.requireMinArgs(positional, 1, 'annotationsOf');
        final className = D4.getRequiredArg<String>(
          positional,
          0,
          'className',
          'annotationsOf',
        );
        return t.annotationsOf(className);
      },
      'fieldAnnotations': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_28.SpecReflection>(
          target,
          'SpecReflection',
        );
        D4.requireMinArgs(positional, 2, 'fieldAnnotations');
        final className = D4.getRequiredArg<String>(
          positional,
          0,
          'className',
          'fieldAnnotations',
        );
        final fieldName = D4.getRequiredArg<String>(
          positional,
          1,
          'fieldName',
          'fieldAnnotations',
        );
        return t.fieldAnnotations(className, fieldName);
      },
      'reachableClassNames': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_28.SpecReflection>(
          target,
          'SpecReflection',
        );
        D4.requireMinArgs(positional, 1, 'reachableClassNames');
        final typeName = D4.getRequiredArg<String>(
          positional,
          0,
          'typeName',
          'reachableClassNames',
        );
        return t.reachableClassNames(typeName);
      },
      'rootSegment': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_28.SpecReflection>(
          target,
          'SpecReflection',
        );
        D4.requireMinArgs(positional, 1, 'rootSegment');
        final root = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecRoot>(
          positional,
          0,
          'root',
          'rootSegment',
        );
        return t.rootSegment(root);
      },
      'fieldSegment': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_28.SpecReflection>(
          target,
          'SpecReflection',
        );
        D4.requireMinArgs(positional, 1, 'fieldSegment');
        final field = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecField>(
          positional,
          0,
          'field',
          'fieldSegment',
        );
        return t.fieldSegment(field);
      },
      'rootForSegment': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_28.SpecReflection>(
          target,
          'SpecReflection',
        );
        D4.requireMinArgs(positional, 1, 'rootForSegment');
        final segment = D4.getRequiredArg<String>(
          positional,
          0,
          'segment',
          'rootForSegment',
        );
        return t.rootForSegment(segment);
      },
      'resolve': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_28.SpecReflection>(
          target,
          'SpecReflection',
        );
        D4.requireMinArgs(positional, 1, 'resolve');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'resolve',
        );
        return t.resolve(path);
      },
    },
    constructorSignatures: {'': 'const SpecReflection(SpecModel model)'},
    methodSignatures: {
      'classNamed': 'SpecClass? classNamed(String? name)',
      'fieldsOf': 'List<SpecField> fieldsOf(String className)',
      'annotationsOf': 'List<SpecAnnotation> annotationsOf(String className)',
      'fieldAnnotations':
          'List<SpecAnnotation> fieldAnnotations(String className, String fieldName)',
      'reachableClassNames': 'Set<String> reachableClassNames(String typeName)',
      'rootSegment': 'String rootSegment(SpecRoot root)',
      'fieldSegment': 'String fieldSegment(SpecField field)',
      'rootForSegment': 'SpecRoot? rootForSegment(String segment)',
      'resolve': 'SpecResolution? resolve(String path)',
    },
    getterSignatures: {
      'model': 'SpecModel get model',
      'roots': 'Iterable<SpecRoot> get roots',
      'classes': 'Iterable<SpecClass> get classes',
    },
  );
}

// =============================================================================
// SpecSerializationOrder Bridge
// =============================================================================

BridgedClass _createSpecSerializationOrderBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_33.SpecSerializationOrder,
    name: 'SpecSerializationOrder',
    isAssignable: (v) => v is $tom_som_dart_runtime_33.SpecSerializationOrder,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SpecSerializationOrder');
        final model = D4.getRequiredArg<$tom_som_dart_runtime_22.SpecModel>(
          positional,
          0,
          'model',
          'SpecSerializationOrder',
        );
        return $tom_som_dart_runtime_33.SpecSerializationOrder(model);
      },
    },
    methods: {
      'orderKey': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_33.SpecSerializationOrder>(
              target,
              'SpecSerializationOrder',
            );
        D4.requireMinArgs(positional, 1, 'orderKey');
        final path = D4.getRequiredArg<String>(
          positional,
          0,
          'path',
          'orderKey',
        );
        return t.orderKey(path);
      },
      'orderPaths': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_33.SpecSerializationOrder>(
              target,
              'SpecSerializationOrder',
            );
        D4.requireMinArgs(positional, 1, 'orderPaths');
        if (positional.isEmpty) {
          throw ArgumentError(
            'orderPaths: Missing required argument "paths" at position 0',
          );
        }
        final paths = D4.coerceList<String>(positional[0], 'paths');
        return t.orderPaths(paths);
      },
      'orderFormFields': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_33.SpecSerializationOrder>(
              target,
              'SpecSerializationOrder',
            );
        D4.requireMinArgs(positional, 2, 'orderFormFields');
        final formPath = D4.getRequiredArg<String>(
          positional,
          0,
          'formPath',
          'orderFormFields',
        );
        if (positional.length <= 1) {
          throw ArgumentError(
            'orderFormFields: Missing required argument "fieldNames" at position 1',
          );
        }
        final fieldNames = D4.coerceList<String>(positional[1], 'fieldNames');
        return t.orderFormFields(formPath, fieldNames);
      },
    },
    constructorSignatures: {'': 'SpecSerializationOrder(SpecModel model)'},
    methodSignatures: {
      'orderKey': 'List<int> orderKey(String path)',
      'orderPaths': 'List<String> orderPaths(Iterable<String> paths)',
      'orderFormFields':
          'List<String> orderFormFields(String formPath, Iterable<String> fieldNames)',
    },
  );
}

// =============================================================================
// SpecMatchSpan Bridge
// =============================================================================

BridgedClass _createSpecMatchSpanBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_34.SpecMatchSpan,
    name: 'SpecMatchSpan',
    isAssignable: (v) => v is $tom_som_dart_runtime_34.SpecMatchSpan,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SpecMatchSpan');
        final start = D4.getRequiredArg<int>(
          positional,
          0,
          'start',
          'SpecMatchSpan',
        );
        final end = D4.getRequiredArg<int>(
          positional,
          1,
          'end',
          'SpecMatchSpan',
        );
        return $tom_som_dart_runtime_34.SpecMatchSpan(start, end);
      },
    },
    getters: {
      'start': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_34.SpecMatchSpan>(
            target,
            'SpecMatchSpan',
          )
          .start,
      'end': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_34.SpecMatchSpan>(
            target,
            'SpecMatchSpan',
          )
          .end,
      'hashCode': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_34.SpecMatchSpan>(
            target,
            'SpecMatchSpan',
          )
          .hashCode,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_34.SpecMatchSpan>(
          target,
          'SpecMatchSpan',
        );
        return t.toString();
      },
      '==': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_34.SpecMatchSpan>(
          target,
          'SpecMatchSpan',
        );
        // GEN-103: Dart spec — non-null == null is always false.
        if (positional.isEmpty || positional[0] == null) return false;
        final other = D4.getRequiredArg<Object>(
          positional,
          0,
          'other',
          'operator==',
        );
        return t == other;
      },
    },
    constructorSignatures: {'': 'const SpecMatchSpan(int start, int end)'},
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'start': 'int get start',
      'end': 'int get end',
      'hashCode': 'int get hashCode',
    },
  );
}

// =============================================================================
// SomPatternError Bridge
// =============================================================================

BridgedClass _createSomPatternErrorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_34.SomPatternError,
    name: 'SomPatternError',
    isAssignable: (v) => v is $tom_som_dart_runtime_34.SomPatternError,
    hierarchyDepth: 1,
    constructors: {
      '': (visitor, positional, named) {
        D4.requireMinArgs(positional, 2, 'SomPatternError');
        final pattern = D4.getRequiredArg<String>(
          positional,
          0,
          'pattern',
          'SomPatternError',
        );
        final message = D4.getRequiredArg<String>(
          positional,
          1,
          'message',
          'SomPatternError',
        );
        return $tom_som_dart_runtime_34.SomPatternError(pattern, message);
      },
    },
    getters: {
      'pattern': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_34.SomPatternError>(
            target,
            'SomPatternError',
          )
          .pattern,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_34.SomPatternError>(
            target,
            'SomPatternError',
          )
          .message,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_34.SomPatternError>(
          target,
          'SomPatternError',
        );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SomPatternError(String pattern, String message)',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'pattern': 'String get pattern',
      'message': 'String get message',
    },
  );
}

// =============================================================================
// SomTextPattern Bridge
// =============================================================================

BridgedClass _createSomTextPatternBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_34.SomTextPattern,
    name: 'SomTextPattern',
    isAssignable: (v) => v is $tom_som_dart_runtime_34.SomTextPattern,
    constructors: {
      'literal': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SomTextPattern');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'SomTextPattern',
        );
        final caseInsensitive = D4.getNamedArgWithDefault<bool>(
          named,
          'caseInsensitive',
          false,
        );
        return $tom_som_dart_runtime_34.SomTextPattern.literal(
          text,
          caseInsensitive: caseInsensitive,
        );
      },
      'compile': (visitor, positional, named) {
        D4.requireMinArgs(positional, 1, 'SomTextPattern');
        final source = D4.getRequiredArg<String>(
          positional,
          0,
          'source',
          'SomTextPattern',
        );
        final caseInsensitive = D4.getNamedArgWithDefault<bool>(
          named,
          'caseInsensitive',
          false,
        );
        return $tom_som_dart_runtime_34.SomTextPattern.compile(
          source,
          caseInsensitive: caseInsensitive,
        );
      },
    },
    methods: {
      'allMatches': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_34.SomTextPattern>(
          target,
          'SomTextPattern',
        );
        D4.requireMinArgs(positional, 1, 'allMatches');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'allMatches',
        );
        return t.allMatches(text);
      },
      'hasMatch': (visitor, target, positional, named, typeArgs) {
        final t = D4.validateTarget<$tom_som_dart_runtime_34.SomTextPattern>(
          target,
          'SomTextPattern',
        );
        D4.requireMinArgs(positional, 1, 'hasMatch');
        final text = D4.getRequiredArg<String>(
          positional,
          0,
          'text',
          'hasMatch',
        );
        return t.hasMatch(text);
      },
    },
    constructorSignatures: {
      'literal':
          'factory SomTextPattern.literal(String text, {bool caseInsensitive = false})',
      'compile':
          'factory SomTextPattern.compile(String source, {bool caseInsensitive = false})',
    },
    methodSignatures: {
      'allMatches': 'List<SpecMatchSpan> allMatches(String text)',
      'hasMatch': 'bool hasMatch(String text)',
    },
  );
}

// =============================================================================
// SpecValidationError Bridge
// =============================================================================

BridgedClass _createSpecValidationErrorBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_36.SpecValidationError,
    name: 'SpecValidationError',
    isAssignable: (v) => v is $tom_som_dart_runtime_36.SpecValidationError,
    constructors: {
      '': (visitor, positional, named) {
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecValidationError',
        );
        final code = D4
            .getRequiredNamedArg<$tom_som_dart_runtime_36.SpecValidationCode>(
              named,
              'code',
              'SpecValidationError',
            );
        final message = D4.getRequiredNamedArg<String>(
          named,
          'message',
          'SpecValidationError',
        );
        return $tom_som_dart_runtime_36.SpecValidationError(
          path: path,
          code: code,
          message: message,
        );
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_36.SpecValidationError>(
            target,
            'SpecValidationError',
          )
          .path,
      'code': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_36.SpecValidationError>(
            target,
            'SpecValidationError',
          )
          .code,
      'message': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_36.SpecValidationError>(
            target,
            'SpecValidationError',
          )
          .message,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_36.SpecValidationError>(
              target,
              'SpecValidationError',
            );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SpecValidationError({required String path, required SpecValidationCode code, required String message})',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'path': 'String get path',
      'code': 'SpecValidationCode get code',
      'message': 'String get message',
    },
  );
}

// =============================================================================
// SpecDeprecatedField Bridge
// =============================================================================

BridgedClass _createSpecDeprecatedFieldBridge() {
  return BridgedClass(
    nativeType: $tom_som_dart_runtime_36.SpecDeprecatedField,
    name: 'SpecDeprecatedField',
    isAssignable: (v) => v is $tom_som_dart_runtime_36.SpecDeprecatedField,
    constructors: {
      '': (visitor, positional, named) {
        final path = D4.getRequiredNamedArg<String>(
          named,
          'path',
          'SpecDeprecatedField',
        );
        final field = D4.getRequiredNamedArg<String>(
          named,
          'field',
          'SpecDeprecatedField',
        );
        final value = D4.getRequiredNamedArg<String>(
          named,
          'value',
          'SpecDeprecatedField',
        );
        final reason = D4.getRequiredNamedArg<String>(
          named,
          'reason',
          'SpecDeprecatedField',
        );
        return $tom_som_dart_runtime_36.SpecDeprecatedField(
          path: path,
          field: field,
          value: value,
          reason: reason,
        );
      },
    },
    getters: {
      'path': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_36.SpecDeprecatedField>(
            target,
            'SpecDeprecatedField',
          )
          .path,
      'field': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_36.SpecDeprecatedField>(
            target,
            'SpecDeprecatedField',
          )
          .field,
      'value': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_36.SpecDeprecatedField>(
            target,
            'SpecDeprecatedField',
          )
          .value,
      'reason': (visitor, target) => D4
          .validateTarget<$tom_som_dart_runtime_36.SpecDeprecatedField>(
            target,
            'SpecDeprecatedField',
          )
          .reason,
    },
    methods: {
      'toString': (visitor, target, positional, named, typeArgs) {
        final t = D4
            .validateTarget<$tom_som_dart_runtime_36.SpecDeprecatedField>(
              target,
              'SpecDeprecatedField',
            );
        return t.toString();
      },
    },
    constructorSignatures: {
      '': 'const SpecDeprecatedField({required String path, required String field, required String value, required String reason})',
    },
    methodSignatures: {'toString': 'String toString()'},
    getterSignatures: {
      'path': 'String get path',
      'field': 'String get field',
      'value': 'String get value',
      'reason': 'String get reason',
    },
  );
}
