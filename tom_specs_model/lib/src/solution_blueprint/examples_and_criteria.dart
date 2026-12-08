/// The examples-and-criteria facet: the place where an item's behaviour is
/// stated precisely enough to derive a test.
///
/// Every item kind tests are derived from (`@TestBasis`) carries this facet or
/// one of the existing places that count as it (`@TestFacet`): a functional
/// requirement's acceptance criteria and test cases, a business rule's
/// examples, an external interface's test scenarios
/// (`tom_specs_model_rules.md` §5.10, §10.2 invariant `TEST-FACET`).
library;

import 'package:tom_specs_core/tom_specs_core.dart';

import '../common/enums.dart';

/// What an example shows about the item it belongs to.
enum ExampleKind {
  /// The intended behaviour for a valid input.
  positive,

  /// The behaviour for an input the item refuses.
  negative,

  /// A rare but valid situation.
  edgeCase,

  /// A value at a limit, on either side.
  boundary,

  /// The behaviour when something fails.
  error,
}

/// The hint every `origin` field carries: where a clarification came from.
const _originHint =
    'Only on a clarification: the release and the defect change item that '
    'added it, `<version>:CHI-ITEM-<n>` (`1.4.1:CHI-ITEM-2`). Kept across '
    'releases and the history reset.';

/// EXACR The examples and criteria of an item.
///
/// Two lists: the **criteria** (given, when, then) and the **examples**
/// (scenario, input, expected outcome, kind). Together they state the item's
/// behaviour so a test can be derived from it without asking.
@StandardReferences(
  [
    'ISO/IEC/IEEE 29148 §9 — acceptance criteria',
    'ISO/IEC/IEEE 29119 — software testing',
    'Specification by Example — key examples',
  ],
  'The acceptance criteria and worked examples of one item, precise enough to '
  'derive its tests.',
)
@SectionId('EXACR')
@TestFacet()
@ContentHelp(
  'State the behaviour as criteria (given, when, then) and examples (input, '
  'expected outcome). Write one criterion per testable condition and one '
  'example per case worth a test: the normal case, the refusals, the edge '
  'cases, the limits and the failures.',
)
@NoArtifact(
  NoArtifactReason.container,
  note:
      'grouping node over the criteria and examples of one item; the entries '
      'below carry the routing',
)
class ExamplesAndCriteria extends DocSpecsSection {
  @ContentType(
    'description',
    'What the criteria and examples cover, and what they leave to other items.',
  )
  @override
  @SerializationOrder(0)
  String? content;

  /// The criteria, one per testable condition.
  @StandardReferences([
    'ISO/IEC/IEEE 29148 §9 — acceptance criteria',
  ], 'The list of acceptance criteria of one item.')
  @SectionId('FACRIT-CRIT-LST')
  @SectionIdPattern('FACRIT-CRIT-xxx')
  @ContentHelp('Add one criterion per testable condition.')
  @SerializationOrder(1)
  List<FacetCriterionEntry> criteria = [];

  /// The examples, one per case worth a test.
  @StandardReferences([
    'Specification by Example — key examples',
  ], 'The list of worked examples of one item.')
  @SectionId('FAEXM-EXAM-LST')
  @SectionIdPattern('FAEXM-EXAM-xxx')
  @ContentHelp(
    'Add one example per case worth a test: positive, negative, edge case, '
    'boundary, error.',
  )
  @SerializationOrder(2)
  List<FacetExampleEntry> examples = [];
}

/// FACRIT An acceptance criterion of the facet (form).
///
/// Shaped like a requirement's acceptance criterion (`AcceptanceCriterionEntry`):
/// given, when, then, with its verification method, test type, priority and
/// status.
@StandardReferences(
  [
    'ISO/IEC/IEEE 29148 §9 — acceptance criteria',
    'Agile — acceptance criteria',
  ],
  'A single acceptance criterion in Given-When-Then form, with its verification '
  'method, test type, priority, and status.',
)
@SectionId('FACRIT')
@TestFacet()
@CodeSpecKind(
  [CodeSpecPart.validation],
  note:
      'CE-VA — given/when/then acceptance criteria realised as verification '
      'rules',
)
class FacetCriterionEntry extends DocSpecsSection {
  @Form([
    Field(
      'given',
      String,
      'Given (precondition/context)',
      hint: 'Precondition or context that holds before the action',
    ),
    Field(
      'when',
      String,
      'When (action/trigger)',
      hint: 'Action or trigger that occurs',
    ),
    Field(
      'then',
      String,
      'Then (expected outcome)',
      required: true,
      hint: 'Expected outcome after the action',
    ),
    Field(
      'and',
      String,
      'And (additional outcomes)',
      hint: 'Any additional expected outcomes',
    ),
    Field(
      'verificationMethod',
      String,
      'Verification Method (Manual, Automated, Inspection, Demo)',
      hint: 'Manual, Automated, Inspection, or Demo',
    ),
    Field(
      'testType',
      String,
      'Test Type (Unit, Integration, System, Acceptance, UAT)',
      hint: 'Unit, Integration, System, Acceptance, or UAT',
    ),
    Field(
      'priority',
      ImportanceBand,
      'Priority',
      hint: 'Qualitative priority band.',
    ),
    Field(
      'status',
      String,
      'Status (Draft, Ready, Passed, Failed, Blocked)',
      hint: 'Draft, Ready, Passed, Failed, or Blocked',
    ),
    Field(
      'concerns',
      String,
      'Concerns',
      hint:
          'On a screen: the section id of the screen state (`SCRST`) or '
          'action (`SCRAC`) the criterion is about; empty elsewhere.',
    ),
    Field('origin', String, 'Origin', hint: _originHint),
  ])
  @override
  @SerializationOrder(0)
  String? content;
}

/// FAEXM A worked example of the facet (form).
///
/// Shaped like a business rule's example (`RuleExampleEntry`), generalised to
/// every item kind: the scenario, the input, the expected outcome and what the
/// example shows.
@StandardReferences(
  [
    'Specification by Example — key examples',
    'ISO/IEC/IEEE 29119-4 — test design techniques (equivalence partitions, '
        'boundary values)',
  ],
  'A worked example: a scenario, its input and the expected outcome, and '
  'whether it shows the normal case, a refusal, an edge case, a boundary or an '
  'error.',
)
@SectionId('FAEXM')
@TestFacet()
@CodeSpecKind([
  CodeSpecPart.validation,
], note: 'Example → validation test case (Phase 5 derivation).')
class FacetExampleEntry extends DocSpecsSection {
  @Form([
    Field(
      'scenario',
      String,
      'Scenario',
      hint: 'Description of the example scenario',
    ),
    Field('input', String, 'Input', hint: 'Example input values'),
    Field(
      'expectedOutcome',
      String,
      'Expected Outcome',
      required: true,
      hint: 'Expected result',
    ),
    Field(
      'kind',
      ExampleKind,
      'Kind',
      hint: 'positive, negative, edgeCase, boundary or error',
    ),
    Field('origin', String, 'Origin', hint: _originHint),
  ])
  @override
  @SerializationOrder(0)
  String? content;
}

/// ERRAIS An operation that raises an error code, and when (form).
@StandardReferences(
  ['ISO/IEC 11179 — metadata registries / data element definitions'],
  'An operation that raises an error code, and the condition under which it '
  'does.',
)
@SectionId('ERRAIS')
@CodeSpecKind(
  [CodeSpecPart.errorResult],
  note:
      'CE-ER — which operation raises the code under which condition; the '
      'error arm of that operation\'s Result',
)
class ErrorRaisedByEntry extends DocSpecsSection {
  @Form([
    Field(
      'operation',
      String,
      'Operation',
      required: true,
      hint: 'Section id of the server operation (`SVOPE`) that raises the code',
      refersTo: ['SVOPE.@sectionId'],
    ),
    Field(
      'condition',
      String,
      'Condition',
      required: true,
      hint: 'When the operation raises the code',
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;
}
