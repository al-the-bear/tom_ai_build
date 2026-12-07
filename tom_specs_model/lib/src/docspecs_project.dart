import 'generated/spec_ops.g.dart';
import 'serialization/spec_yaml.dart';

import 'security_access_specification/security_access_specification.dart';
import 'information_model/information_model.dart';
import 'target_operating_model/target_operating_model.dart';
import 'quality_acceptance_plan/quality_acceptance_plan.dart';
import 'integration_interface_specification/integration_interface_specification.dart';
import 'current_landscape_assessment/current_landscape_assessment.dart';
import 'solution_blueprint/solution_blueprint.dart';
import 'delivery_roadmap/delivery_roadmap.dart';
import 'requirements_specification/requirements_specification.dart';
import 'transition_rollout_plan/transition_rollout_plan.dart';
import 'architecture_technology_specification/architecture_technology_specification.dart';
import 'interaction_scenarios/interaction_scenarios.dart';
import 'experience_design_specification/experience_design_specification.dart';
import 'codespecs_projection/codespecs_projection.dart';
import 'product_release_management/product_release_management.dart';
// `show`n rather than imported wholesale: the runtime barrel also exports a
// `DocSpecsSection` of its own (the markdown DocSpecs parse tree, SOM §14),
// which would collide with the `tom_specs_core` base class this extends.
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show SomMetaTree;
import 'package:tom_specs_core/tom_specs_core.dart';

/// Canonical container root for the whole TomSpecs object model (V2, N9).
///
/// A spec is **one document** with fourteen entry points: the
/// [D00SolutionBlueprint] master, the twelve Phase 3 projection roots, and the
/// [D13CodeSpecsProjection] Phase-4 generation projection. Beside it stands the
/// [D14ProductReleaseManagement] release document, a document of its own (one
/// per release, not a projection). This class gives them a **single true root**
/// — every document root hangs off one object, so the editor can load,
/// serialize, snapshot, and undo a release's documents by operating on a single
/// [DocSpecsProject] instance instead of fifteen disconnected entry points.
///
/// **Not a document node (N9).** The container carries **no `@SectionId`** and
/// **no `@Document`** annotation: it is the tree root the tooling walks, *not*
/// a sibling document. It never renders in the root navigator as
/// content — the navigator lists [solutionBlueprint] first, then the twelve
/// Phase-3 projection roots, then the [D13CodeSpecsProjection], then the
/// [D14ProductReleaseManagement]. Tooling
/// (`ModelJsonExporter`, the `tom_specs_model_rules.md` §10.2 validator, the
/// outliner) treats it as the canonical root and exempts it from `@SectionId`
/// coverage/uniqueness (T1).
///
/// **The D00SolutionBlueprint is the source of truth.** The twelve Phase 3
/// roots and the [D13CodeSpecsProjection] are `@Document(basedOn:
/// [D00SolutionBlueprint])` *projections* that reference the same SBP sections
/// through their `@MapsTo` / `@DetailedIn` links (Phase-3) or `@CodeSpecKind`
/// tags (D13); they do not own copies. Editing through any projection edits the
/// shared underlying Solution Blueprint sections
/// (`tom_specs_editor_specification.md` §14).
///
/// The container owns both save paths: [toYaml] is the global
/// Solution-Blueprint-only save (`tom_specs_editor_specification.md` §15.1),
/// and [toYamlForRoot] is the per-root write that runs the projection connect
/// pass first (N11).
class DocSpecsProject extends DocSpecsSection {
  /// Constructs the container and ensures the generated snapshot/serialization
  /// ops are registered (idempotent), so [toYaml] / [toYamlForRoot] and the
  /// snapshot engine can drive the model classes without `dart:mirrors` (OE-2).
  DocSpecsProject() {
    registerSpecOps();
  }

  /// D00 — the Solution Blueprint master and source of truth for all shared
  /// content. Listed first in the root navigator
  /// (`tom_specs_editor_specification.md` §14).
  @SerializationOrder(0)
  D00SolutionBlueprint solutionBlueprint = D00SolutionBlueprint();

  /// D08 — Security & Access Specification (Phase 3 projection).
  @SerializationOrder(1)
  D08SecurityAccessSpecification securityAccessSpecification =
      D08SecurityAccessSpecification();

  /// D03 — Information Model (Phase 3 projection).
  @SerializationOrder(2)
  D03InformationModel informationModel = D03InformationModel();

  /// D02 — Target Operating Model (Phase 3 projection).
  @SerializationOrder(3)
  D02TargetOperatingModel targetOperatingModel = D02TargetOperatingModel();

  /// D10 — Quality & Acceptance Plan (Phase 3 projection).
  @SerializationOrder(4)
  D10QualityAcceptancePlan qualityAcceptancePlan = D10QualityAcceptancePlan();

  /// D07 — Integration & Interface Specification (Phase 3 projection).
  @SerializationOrder(5)
  D07IntegrationInterfaceSpecification integrationInterfaceSpecification =
      D07IntegrationInterfaceSpecification();

  /// D01 — Current Landscape Assessment (Phase 3 projection).
  @SerializationOrder(6)
  D01CurrentLandscapeAssessment currentLandscapeAssessment =
      D01CurrentLandscapeAssessment();

  /// D11 — Delivery Roadmap (Phase 3 projection).
  @SerializationOrder(7)
  D11DeliveryRoadmap deliveryRoadmap = D11DeliveryRoadmap();

  /// D04 — Requirements Specification (Phase 3 projection).
  @SerializationOrder(8)
  D04RequirementsSpecification requirementsSpecification =
      D04RequirementsSpecification();

  /// D12 — Transition & Rollout Plan (Phase 3 projection).
  @SerializationOrder(9)
  D12TransitionRolloutPlan transitionRolloutPlan = D12TransitionRolloutPlan();

  /// D06 — Architecture & Technology Specification (Phase 3 projection).
  @SerializationOrder(10)
  D06ArchitectureTechnologySpecification architectureTechnologySpecification =
      D06ArchitectureTechnologySpecification();

  /// D05 — Interaction Scenarios (Phase 3 projection).
  @SerializationOrder(11)
  D05InteractionScenarios interactionScenarios = D05InteractionScenarios();

  /// D09 — Experience Design Specification (Phase 3 projection).
  @SerializationOrder(12)
  D09ExperienceDesignSpecification experienceDesignSpecification =
      D09ExperienceDesignSpecification();

  /// D13 — CodeSpecs Generation Projection (Phase 4 generation input).
  ///
  /// A `@Document(basedOn: [D00SolutionBlueprint])` projection like the twelve
  /// Phase-3 roots, but `@CodeSpecKind`-driven: it reaches only the isolated
  /// CodeSpecs subtrees the Phase-4 generator consumes, grouped by
  /// shared/client/server locus. Marked `@CodeSpecsProjection()`.
  @SerializationOrder(13)
  D13CodeSpecsProjection codeSpecsProjection = D13CodeSpecsProjection();

  /// D14 — Product and Release Management, the release document.
  ///
  /// A `@Document` of its own, not based on the Solution Blueprint: one per
  /// release, beside the release's copy of the specification. It owns its
  /// content, so it has no connect binding and is written as itself.
  @SerializationOrder(14)
  D14ProductReleaseManagement productReleaseManagement =
      D14ProductReleaseManagement();

  /// The global `document:` save (`tom_specs_editor_specification.md` §15.1):
  /// serializes the [solutionBlueprint] master alone. Because the twelve
  /// projection roots are views over the same SBP sections, the Solution
  /// Blueprint tree contains every section exactly once, so the output never
  /// duplicates a subtree.
  ///
  /// [tree] is the metadata tree of [D00SolutionBlueprint]; the output is the
  /// hierarchical-v2 `*.tomspecs.yaml` every SOM runtime reads (SOM §12).
  String toYaml({required SomMetaTree tree, String? modelVersion}) =>
      SpecYaml.toYaml(
        solutionBlueprint,
        tree: tree,
        modelVersion: modelVersion,
      );

  /// Per-root save. For [solutionBlueprint] this is the global [toYaml]; for a
  /// projection root it runs the connect pass first — re-pointing the
  /// projection's references onto the live Solution Blueprint sections
  /// (`tom_specs_editor_specification.md` §15.2) — then serializes it.
  ///
  /// [tree] must be the metadata tree of [root] itself, since it is [root]'s
  /// own file that is being written.
  ///
  /// All thirteen projection roots carry a generated `connect` binding, so a
  /// per-root write always reflects current Solution Blueprint content (N11).
  /// The one child a binding deliberately leaves alone is the document
  /// [DocumentHeader]: each of the fourteen entry points is a document in its
  /// own right, with its own id, version and author.
  String toYamlForRoot(
    Object root, {
    required SomMetaTree tree,
    String? modelVersion,
  }) {
    if (identical(root, solutionBlueprint)) {
      return toYaml(tree: tree, modelVersion: modelVersion);
    }
    if (identical(root, productReleaseManagement)) {
      // A document of its own: nothing to connect.
      return SpecYaml.toYaml(root, tree: tree, modelVersion: modelVersion);
    }
    return SpecYaml.toYamlForProjection(
      root,
      solutionBlueprint,
      tree: tree,
      modelVersion: modelVersion,
    );
  }
}
