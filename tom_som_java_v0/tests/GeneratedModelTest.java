// HAND-AUTHORED behavioural test for the **actually-committed** generated Java
// typed model — preserved across `generate_som` runs (the generator only
// rewrites src/TomSomV0.java, meta/, schemas/ and tom_som_build.json).
//
// Unlike the runtime's ConformanceRunner — which exercises the small emitter
// golden fixture — this suite uses the real, full `tom_som_java_v0.TomSomV0`
// (3000+ nested classes) against the generic `tom_som_runtime` and proves the
// typed facade is a faithful editing surface over the shared document (SOM §6):
//
//   * the real module compiles + loads against the runtime;
//   * the D00SolutionBlueprint root is anchored at the `PD` segment;
//   * a content leaf round-trips typed -> generic and generic -> typed;
//   * a nested complex section derives its path under the root;
//   * the typed SomList collection parity (add / length / get) lands in the
//     same generic store;
//   * the generated model-version accessor returns `1.0`;
//   * the instantiation-time version check (SOM §4.2) accepts an editable stamp and
//     rejects a newer-minor / cross-major stamp;
//   * the live-document conformance case (YRD8 / dsa12): the shared Meridian
//     sample round-trips (content + lists), its markdown twin validates clean
//     under the SBP schema, the document validates clean on the instance tier
//     (SpecValidator.validateDocument, SOM §9), and byPath / nav / id node
//     operations resolve to the same meta identity — the guarantees the Java
//     golden generator emits plus one it has no section for, pinned as a
//     committed guard because `golden/` is git-ignored.
//
// Zero external deps: a plain `main()` that exits 0 on success (no JUnit), run
// by `testkit :test`.

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalDate;

import tom_som_runtime.DocSpecsSchema;
import tom_som_runtime.DocSpecsValidator;
import tom_som_runtime.DocSpecsViolation;
import tom_som_runtime.Json;
import tom_som_runtime.SomMetaKind;
import tom_som_runtime.SomMetaNode;
import tom_som_runtime.SomMetaRef;
import tom_som_runtime.SomMetaTree;
import tom_som_runtime.SomScalar;
import tom_som_runtime.SomVersionError;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentYaml;
import tom_som_runtime.SpecMarkdownImport;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecSectionIdCollision;
import tom_som_runtime.SpecValidationError;
import tom_som_runtime.SpecValidator;
import tom_som_java_v0.TomSomV0;
import tom_som_java_v0.TomSomV0Meta;

public final class GeneratedModelTest {
  private GeneratedModelTest() {}

  private static int passed = 0;
  private static final java.util.List<String> failures = new java.util.ArrayList<>();

  private static void check(String name, boolean condition, String detail) {
    if (condition) {
      passed++;
    } else {
      failures.add(detail.isEmpty() ? name : name + ": " + detail);
    }
  }

  private static void check(String name, boolean condition) {
    check(name, condition, "");
  }

  private static void testRootAndParity() {
    SpecDocument doc = new SpecDocument();
    TomSomV0.D00SolutionBlueprint pd = new TomSomV0.D00SolutionBlueprint(doc);

    check("root.segment", pd.path.equals("SBP"), pd.path);

    // Typed write -> generic read.
    pd.content("A clear vision");
    check("content.typed->generic", "A clear vision".equals(doc.content("SBP/content")),
        String.valueOf(doc.content("SBP/content")));

    // Generic write -> typed read.
    doc.setContent("SBP/content", "Revised vision");
    check("content.generic->typed", "Revised vision".equals(pd.content()), pd.content());

    // Unset leaf reads as empty string.
    check("content.unset-empty",
        new TomSomV0.D00SolutionBlueprint(new SpecDocument()).content().isEmpty());

    // Nested complex section path derivation (camelCase accessor preserved).
    TomSomV0.CurrentLandscape csa = pd.currentLandscape();
    check("nested.path", csa.path.equals("SBP/currentLandscape"), csa.path);

    // A generic value under the nested typed node is addressable via the
    // expected literal path (proves typed path == generic path).
    String headerPath = pd.documentControl().path;
    doc.setContent(headerPath + "/probe", "x");
    check("nested.typed-path==generic", "x".equals(doc.content("SBP/documentControl/probe")));

    // Typed SomList collection parity: append items, read them back, and prove
    // they land in the same generic store under the list segment.
    TomSomV0.CurrentLandscape csa2 = pd.currentLandscape();
    csa2.operationalMetrics().add().content("Average order turnaround: 4.2 days.");
    csa2.operationalMetrics().add().content("Manual reconciliation: ~12h / week.");
    check("list.length", csa2.operationalMetrics().length() == 2,
        String.valueOf(csa2.operationalMetrics().length()));
    check("list.typed-read",
        csa2.operationalMetrics().get(0).content().equals(
            "Average order turnaround: 4.2 days."));
    check("list.generic-count",
        doc.listItemCount("SBP/currentLandscape/CUOPME-OPER-LST") == 2);
  }
  // The facade's own model version, and the two stamps SOM §4.2 classifies
  // against it. Derived rather than written out: these were literals ("1.1"
  // current, "1.2" newer), so every model MINOR bump broke the version checks
  // in all nine languages at once. Deriving them keeps the assertions about
  // the RULE.
  static final String CURRENT = TomSomV0.D00SolutionBlueprint.MODEL_VERSION;
  static final int MAJOR = Integer.parseInt(CURRENT.split("\\.")[0]);
  static final int MINOR =
      Integer.parseInt(CURRENT.substring(CURRENT.lastIndexOf('.') + 1));
  static final String NEWER = MAJOR + "." + (MINOR + 1);
  static final String NEXT_MAJOR = (MAJOR + 1) + ".0";


  private static void testModelVersion() {
    check("version.classattr", TomSomV0.D00SolutionBlueprint.MODEL_VERSION.equals(CURRENT),
        TomSomV0.D00SolutionBlueprint.MODEL_VERSION);
    TomSomV0.D00SolutionBlueprint pd = new TomSomV0.D00SolutionBlueprint(new SpecDocument());
    check("version.accessor", pd.objectModelVersion().equals(CURRENT),
        pd.objectModelVersion());
  }

  private static void testVersionCheck() {
    // New / equal-stamp document → accepted.
    try {
      new TomSomV0.D00SolutionBlueprint(new SpecDocument());
      new TomSomV0.D00SolutionBlueprint(new SpecDocument(), CURRENT);
      check("version.editable", true);
    } catch (SomVersionError e) {
      check("version.editable", false, e.getMessage());
    }

    // Newer minor → rejected.
    try {
      new TomSomV0.D00SolutionBlueprint(new SpecDocument(), NEWER);
      check("version.newer-rejected", false, "expected SomVersionError");
    } catch (SomVersionError e) {
      check("version.newer-rejected", true);
    }

    // Different major → rejected.
    try {
      new TomSomV0.D00SolutionBlueprint(new SpecDocument(), NEXT_MAJOR);
      check("version.cross-major-rejected", false, "expected SomVersionError");
    } catch (SomVersionError e) {
      check("version.cross-major-rejected", true);
    }
  }

  // A fresh operationalMetrics list (a `@SectionIdPattern` list, CUOPME-OPER-xxx)
  // anchored under the SBP root.
  private static TomSomV0.CurrentLandscape freshLandscape() {
    return new TomSomV0.D00SolutionBlueprint(new SpecDocument()).currentLandscape();
  }

  private static final LocalDate MAR5 = LocalDate.of(2026, 3, 5); // month 3 → C, day 5 → E

  // Criteria 3–6: pattern-generated section ids, override + uniqueness, and the
  // delete-renumbering rules, all through the real generated pattern list.
  private static void testSectionIds() {
    // Criterion 3 + 4: generated id = prefix + two-letter-date + within-day number.
    {
      TomSomV0.CurrentLandscape csa = freshLandscape();
      String id1 = csa.operationalMetrics().add(null, MAR5).$sectionId();
      String id2 = csa.operationalMetrics().add(null, MAR5).$sectionId();
      check("sid.gen.first", "CUOPME-OPER-CE1".equals(id1), id1);
      check("sid.gen.second", "CUOPME-OPER-CE2".equals(id2), id2);
    }

    // Criterion 5: override to an arbitrary-but-unique suffix succeeds; a
    // duplicate raises SpecSectionIdCollision.
    {
      TomSomV0.CurrentLandscape csa = freshLandscape();
      csa.operationalMetrics().add(null, MAR5); // CUOPME-OPER-CE1
      TomSomV0.CurrentOperationalMetric second = csa.operationalMetrics().add(null, MAR5);
      second.$sectionId("CUOPME-OPER-ZZ9");
      check("sid.override.unique",
          csa.operationalMetrics().sectionIds().contains("CUOPME-OPER-ZZ9"),
          String.valueOf(csa.operationalMetrics().sectionIds()));
      try {
        csa.operationalMetrics().get(0).$sectionId("CUOPME-OPER-ZZ9");
        check("sid.override.collision", false, "expected SpecSectionIdCollision");
      } catch (SpecSectionIdCollision e) {
        check("sid.override.collision", true);
      }
      // Add-time override collision also raises.
      try {
        csa.operationalMetrics().add("CUOPME-OPER-ZZ9");
        check("sid.add.collision", false, "expected SpecSectionIdCollision");
      } catch (SpecSectionIdCollision e) {
        check("sid.add.collision", true);
      }
    }

    // Criterion 6a: deleting a *middle* item does NOT renumber — a later same-day
    // add takes max+1, so numbering may stay non-consecutive.
    {
      TomSomV0.CurrentLandscape csa = freshLandscape();
      csa.operationalMetrics().add(null, MAR5); // CE1
      csa.operationalMetrics().add(null, MAR5); // CE2
      csa.operationalMetrics().add(null, MAR5); // CE3
      csa.operationalMetrics().removeAt(1); // remove CE2
      check("sid.delete-middle.no-renumber",
          csa.operationalMetrics().sectionIds().equals(
              java.util.Arrays.asList("CUOPME-OPER-CE1", "CUOPME-OPER-CE3")),
          String.valueOf(csa.operationalMetrics().sectionIds()));
      String next = csa.operationalMetrics().add(null, MAR5).$sectionId();
      check("sid.delete-middle.next", "CUOPME-OPER-CE4".equals(next), next);
    }

    // Criterion 6b: deleting the *last* item frees its number; a same-day add
    // reuses it.
    {
      TomSomV0.CurrentLandscape csa = freshLandscape();
      csa.operationalMetrics().add(null, MAR5); // CE1
      csa.operationalMetrics().add(null, MAR5); // CE2
      csa.operationalMetrics().add(null, MAR5); // CE3
      csa.operationalMetrics().removeAt(2); // remove last (CE3)
      String reused = csa.operationalMetrics().add(null, MAR5).$sectionId();
      check("sid.delete-last.reuse", "CUOPME-OPER-CE3".equals(reused), reused);
    }
  }

  // The language-agnostic shared sample; read relative to the project dir so the
  // ../tom_som_conformance path resolves (matches GoldenLog + testkit :test cwd).
  private static final String SAMPLE_PATH =
      "../tom_som_dart_v0/documents/meridian_order_management.tomspecs.yaml";

  private static String readSample() {
    try {
      return Files.readString(Path.of(SAMPLE_PATH));
    } catch (IOException e) {
      throw new java.io.UncheckedIOException(e);
    }
  }

  // SOM §21: aligned absence semantics — typed isEmpty / generic
  // hasValuesUnder / hasContent all agree on subtree emptiness.
  private static void testAbsenceSemantics() {
    // A section isEmpty until any value is written under it.
    {
      SpecDocument doc = new SpecDocument();
      TomSomV0.D00SolutionBlueprint sbp = new TomSomV0.D00SolutionBlueprint(doc);
      check("absence.fresh-empty", sbp.requirements().isEmpty());
      sbp.requirements().content("Some requirements");
      check("absence.filled-not-empty", !sbp.requirements().isEmpty());
      sbp.requirements().content("");
      check("absence.cleared-empty", sbp.requirements().isEmpty());
    }

    // Typed isEmpty and generic hasValuesUnder agree, before and after a write.
    {
      SpecDocument doc = new SpecDocument();
      TomSomV0.D00SolutionBlueprint sbp = new TomSomV0.D00SolutionBlueprint(doc);
      String path = sbp.requirements().path;
      check("absence.hvu-agrees-before",
          sbp.requirements().isEmpty() == !doc.hasValuesUnder(path));
      doc.setContent(path + "/content", "x");
      check("absence.hvu-agrees-after",
          sbp.requirements().isEmpty() == !doc.hasValuesUnder(path));
      check("absence.hvu-after-not-empty", !sbp.requirements().isEmpty());
    }

    // hasContent gives the generic leaf path the typed .content answer.
    {
      SpecDocument doc = new SpecDocument();
      TomSomV0.D00SolutionBlueprint sbp = new TomSomV0.D00SolutionBlueprint(doc);
      String leaf = sbp.requirements().path + "/content";
      check("absence.hascontent-empty-init",
          sbp.requirements().content().isEmpty() && !doc.hasContent(leaf));
      sbp.requirements().content("Filled");
      check("absence.hascontent-after", doc.hasContent(leaf));
    }
  }

  // A "SBP/content: Hello" fixture in the hierarchical v2 wire format, built
  // via SpecDocumentYaml.encode against the root's metadata tree. A null
  // modelVersion emits an unstamped file.
  private static String buildV2Yaml(String modelVersion) {
    SpecDocument d = new SpecDocument();
    d.setContent("SBP/content", "Hello");
    return SpecDocumentYaml.encode(
        d, TomSomV0Meta.D00SolutionBlueprintMetaTree, modelVersion);
  }

  // SOM §21 one-call loading — loadYaml / loadFile / SpecDocument.fromYaml
  // collapse the former decode → loadJson → thread-version incantation and
  // retain the parsed model version (null when unstamped).
  private static void testOneCallLoading() {
    // loadYaml collapses decode → loadJson → thread-version to one call.
    {
      String yaml = readSample();

      // The former multi-step incantation, built by hand: parse into a
      // document (hierarchical v2 decoding needs the root's metadata tree),
      // then construct the typed root with the retained model version.
      SpecDocument manualDoc = SpecDocument.fromYaml(
          yaml, TomSomV0Meta.D00SolutionBlueprintMetaTree);
      TomSomV0.D00SolutionBlueprint manual =
          new TomSomV0.D00SolutionBlueprint(manualDoc, manualDoc.modelVersion());

      // The one-call convenience.
      TomSomV0.D00SolutionBlueprint oneCall =
          TomSomV0.D00SolutionBlueprint.loadYaml(yaml);

      check("load.yaml.version",
          java.util.Objects.equals(oneCall.doc.modelVersion(), manualDoc.modelVersion()),
          String.valueOf(oneCall.doc.modelVersion()));
      check("load.yaml.content",
          java.util.Objects.equals(oneCall.content(), manual.content()));
      check("load.yaml.nested",
          java.util.Objects.equals(
              oneCall.introductionAndScope().goals().content(),
              manual.introductionAndScope().goals().content()));
      check("load.yaml.list-length",
          oneCall.currentLandscape().operationalMetrics().length()
              == manual.currentLandscape().operationalMetrics().length());
    }

    // loadFile reads the file then delegates to loadYaml.
    {
      TomSomV0.D00SolutionBlueprint fromFile =
          TomSomV0.D00SolutionBlueprint.loadFile(SAMPLE_PATH);
      TomSomV0.D00SolutionBlueprint fromYaml =
          TomSomV0.D00SolutionBlueprint.loadYaml(readSample());
      check("load.file.version",
          java.util.Objects.equals(
              fromFile.doc.modelVersion(), fromYaml.doc.modelVersion()),
          String.valueOf(fromFile.doc.modelVersion()));
      check("load.file.content",
          java.util.Objects.equals(fromFile.content(), fromYaml.content()));
    }

    // SpecDocument.fromYaml (the generic one-call loader) retains the parsed
    // model version. The wire format is hierarchical v2, so the fixture yaml
    // is built via SpecDocumentYaml.encode against the root's metadata tree
    // (mirrors the Go suite's buildV2Yaml helper).
    {
      String yaml = buildV2Yaml("1.0");
      SpecDocument doc =
          SpecDocument.fromYaml(yaml, TomSomV0Meta.D00SolutionBlueprintMetaTree);
      check("load.fromyaml.version", "1.0".equals(doc.modelVersion()),
          String.valueOf(doc.modelVersion()));
      check("load.fromyaml.content", "Hello".equals(doc.content("SBP/content")),
          String.valueOf(doc.content("SBP/content")));
    }

    // A document with no modelVersion stamp loads with a null stamp (Java uses
    // the null convention, not an empty-string sentinel) and the facade accepts
    // it (a new document is editable).
    {
      String yaml = buildV2Yaml(null);
      SpecDocument doc =
          SpecDocument.fromYaml(yaml, TomSomV0Meta.D00SolutionBlueprintMetaTree);
      check("load.unstamped.null", doc.modelVersion() == null,
          String.valueOf(doc.modelVersion()));
      try {
        TomSomV0.D00SolutionBlueprint.loadYaml(yaml);
        check("load.unstamped.editable", true);
      } catch (SomVersionError e) {
        check("load.unstamped.editable", false, e.getMessage());
      }
    }
  }

  // SOM §21: the structural `canHaveContent()` per-type predicate — "does this
  // TYPE declare the standard `content` leaf?" — answered without probing
  // `.content()` and without ever looking at the document. Distinct from the
  // state predicates (`hasContent(path)` / `isEmpty()`).
  //
  // Since `tom_specs_model_rules.md` §10.2 requires `content: String?` on every
  // section class, the line the predicate draws in the generated facade runs
  // between a **section** (always true) and a **non-section node** — a scalar
  // list item, which carries its value at its own item path and declares no
  // nested `content` leaf.
  private static void testCanHaveContent() {
    SpecDocument doc = new SpecDocument();
    TomSomV0.D00SolutionBlueprint sbp = new TomSomV0.D00SolutionBlueprint(doc);

    // A content-bearing section (Goals declares the standard `content` leaf).
    check("canhavecontent.goals-true",
        sbp.introductionAndScope().goals().canHaveContent());

    // A scalar list element is a SomScalar: its value *is* its item path, so it
    // declares no `content` leaf and inherits the SomNode `false` default. This
    // is the whole of the predicate's surviving false side.
    SomScalar item = sbp.introductionAndScope().systemsToReplace()
        .migrationConsiderations().escalationProcedures().add();
    check("canhavecontent.scalar-item-false", !item.canHaveContent());

    // Every section class reports true, including a pure container:
    // SystemsToReplace holds two child sections and no fields of its own, yet it
    // still declares `content` (its `@ContentHelp` asks the author to introduce
    // the replacement portfolio). Pins §10.2's universal-content rule at the
    // generated facade — red the day a section class without `content` returns.
    check("canhavecontent.systemstoreplace-true",
        sbp.introductionAndScope().systemsToReplace().canHaveContent());

    // The document root itself declares a `content` leaf → true.
    check("canhavecontent.root-true", sbp.canHaveContent());

    // A section whose `content` is `@Unused()` still reports true.
    // DocumentControl is one of the ten in the model. `@Unused()` is an
    // *authoring* statement ("no prose is expected here",
    // `tom_specs_model_rules.md` §5.6), not a claim that the slot is absent, so
    // the *capability* answer stays true and the slot stays writable. Pins
    // SOM §21: canHaveContent() never consults the annotation, and no second
    // predicate exists for the authoring question — a consumer reads the
    // content node's `unused` flag in the metadata.
    TomSomV0.DocumentControl control = sbp.documentControl();
    check("canhavecontent.unused-content-true", control.canHaveContent());
    control.content("Prose is possible even where it is not expected.");
    check("canhavecontent.unused-content-writable",
        "Prose is possible even where it is not expected."
            .equals(control.content()));
    check("canhavecontent.unused-content-true-after-write",
        control.canHaveContent());

    // Structural — independent of whether content is written. The content-bearing
    // section stays true after a write; a filled scalar item stays false.
    TomSomV0.Goals goals = sbp.introductionAndScope().goals();
    check("canhavecontent.structural-before", goals.canHaveContent());
    goals.content("Grow revenue");
    check("canhavecontent.structural-after", goals.canHaveContent());
    item.setValue("Escalate to the migration board");
    check("canhavecontent.filled-scalar-false", !item.canHaveContent());
  }

  private static String readText(String path) {
    try {
      return Files.readString(Path.of(path));
    } catch (IOException e) {
      throw new java.io.UncheckedIOException(e);
    }
  }

  // Live-document conformance case durability (YRD8 / dsa12). The golden/ tree is
  // git-ignored, so this committed guard pins the three live-document guarantees
  // the Java golden generator emits over the shared Meridian sample, plus a
  // fourth the golden has no section for — instance-tier cleanliness — so a
  // regression fails `testkit :test`, not only a full nine-toolchain golden run.
  // Mirrors the Dart (dsa7), Python (dsa8), JavaScript (dsa9), TypeScript (dsa10)
  // and Go (dsa11) durability guards.
  private static void testLiveDocumentCase() {
    final String sampleMd = "../tom_som_dart_v0/documents/meridian_order_management.tomspecs.md";
    final String schemaPath =
        "schemas/solution-blueprint/solution-blueprint.1.0.docspecs-schema.yaml";
    final String modelMetaPath = "meta/spec_model.meta.json";
    SomMetaTree tree = TomSomV0Meta.D00SolutionBlueprintMetaTree;

    // 1) Round-trip: decode -> encode -> decode is stable over content + lists.
    SpecDocument original = SpecDocument.fromFile(SAMPLE_PATH, tree);
    String reEncoded = SpecDocumentYaml.encode(original, tree, original.modelVersion());
    SpecDocument roundTripped = SpecDocument.fromYaml(reEncoded, tree);
    check("live.roundtrip.version",
        java.util.Objects.equals(roundTripped.modelVersion(), original.modelVersion()),
        String.valueOf(roundTripped.modelVersion()));
    java.util.List<String> origContent = new java.util.ArrayList<>(original.contentPaths());
    java.util.List<String> rtContent = new java.util.ArrayList<>(roundTripped.contentPaths());
    java.util.Collections.sort(origContent);
    java.util.Collections.sort(rtContent);
    check("live.roundtrip.content-paths", origContent.equals(rtContent));
    boolean contentOk = true;
    for (String p : origContent) {
      if (!java.util.Objects.equals(roundTripped.content(p), original.content(p))) {
        contentOk = false;
        break;
      }
    }
    check("live.roundtrip.content-values", contentOk);
    java.util.List<String> origLists = new java.util.ArrayList<>(original.listPaths());
    java.util.List<String> rtLists = new java.util.ArrayList<>(roundTripped.listPaths());
    java.util.Collections.sort(origLists);
    java.util.Collections.sort(rtLists);
    check("live.roundtrip.list-paths", origLists.equals(rtLists));
    boolean listOk = true;
    for (String p : origLists) {
      if (!roundTripped.listItems(p).equals(original.listItems(p))) {
        listOk = false;
        break;
      }
    }
    check("live.roundtrip.list-items", listOk);

    // 2) Validation: the markdown twin is clean under the SBP schema.
    DocSpecsSchema schema = DocSpecsSchema.fromYamlText(readText(schemaPath));
    java.util.List<DocSpecsViolation> violations =
        new DocSpecsValidator(schema).validateMarkdown(readText(sampleMd));
    check("live.validate.root", "SBP".equals(schema.rootSectionId()),
        String.valueOf(schema.rootSectionId()));
    check("live.validate.no-warnings", schema.warnings.isEmpty(),
        String.valueOf(schema.warnings.size()));
    check("live.validate.no-violations", violations.isEmpty(),
        String.valueOf(violations.size()));

    // 2b) Validation, instance tier: the sample's *values* are admissible.
    // Disjoint from the schema tier above — that asks whether every required
    // field is filled, this asks whether the values are well-formed: field
    // kinds, form keys, list minima and `refersTo` resolution (SOM §9). A
    // sample naming a message key, a role or a route nothing declares passes
    // the first and fails this one. Pinned here as well as in the sample's
    // builder because the sample is *committed*: a hand-edit or a merge can
    // reach it without anyone re-running the builder.
    SpecModel model = SpecModel.fromJson(Json.parseObject(readText(modelMetaPath)));
    java.util.List<SpecValidationError> instanceViolations =
        SpecValidator.validateDocument(model, original);
    StringBuilder instanceDetail = new StringBuilder();
    for (SpecValidationError e : instanceViolations) {
      if (instanceDetail.length() > 0) {
        instanceDetail.append("; ");
      }
      instanceDetail.append(e.toString());
    }
    check("live.validate.instance-tier", instanceViolations.isEmpty(),
        instanceDetail.toString());

    // 3) Node operations: byPath / nav / id resolve to the same meta identity.
    SomMetaNode listByPath = tree.byPath("SBP/currentLandscape/CUOPME-OPER-LST");
    check("live.node.by-path", listByPath != null);
    check("live.node.kind-list",
        listByPath != null && SomMetaKind.LIST.equals(listByPath.kind));
    SomMetaRef navRef =
        TomSomV0Meta.D00SolutionBlueprintMeta.currentLandscape().operationalMetrics();
    check("live.node.nav-path",
        "SBP/currentLandscape/CUOPME-OPER-LST".equals(navRef.path), navRef.path);
    check("live.node.nav-identity", navRef.meta() == listByPath);
    SomMetaRef idRef = TomSomV0Meta.SBP.RVENT_REVS_LST().item(0);
    SomMetaRef navItem = TomSomV0Meta.D00SolutionBlueprintMeta.documentControl()
        .revisionHistory().item(0);
    check("live.node.id-path", idRef.path.equals(navItem.path), idRef.path);
    check("live.node.id-identity", idRef.meta() == navItem.meta());
  }

  // Markdown import: the .md is the yaml's rendition, so importing it must
  // reproduce the yaml byte for byte — including every list item's section id,
  // which a heading carries even when it equals the @SectionIdPattern default
  // (`UCE-USER-1`). Ids are identity and paths only position, so after a move
  // the item must keep its id rather than take its new position's. Mirrors the
  // Dart v0 test 'markdown import: the .md lands on exactly the .tomspecs.yaml'.
  private static void testMarkdownImportLandsOnYaml() {
    final String sampleMd = "../tom_som_dart_v0/documents/meridian_order_management.tomspecs.md";
    final String modelMetaPath = "meta/spec_model.meta.json";
    SomMetaTree tree = TomSomV0Meta.D00SolutionBlueprintMetaTree;
    SpecModel model = SpecModel.fromJson(Json.parseObject(readText(modelMetaPath)));
    String yamlText = readText(SAMPLE_PATH);
    SpecDocument original = SpecDocument.fromYaml(yamlText, tree);
    SpecMarkdownImport imported = SpecDocument.fromMarkdown(readText(sampleMd), model);
    check("md-import.no-rejections", imported.rejections().isEmpty(),
        String.valueOf(imported.rejections().size()));
    SpecDocument document = imported.document;
    check("md-import.byte-equal-yaml",
        SpecDocumentYaml.encode(document, tree, original.modelVersion()).equals(yamlText));

    // The first list whose items all carry a stored id equal to their
    // positional default — the case the import used to drop.
    String list = null;
    for (String p : document.listPaths()) {
      java.util.List<String> items = document.listItems(p);
      if (items.size() <= 1) {
        continue;
      }
      boolean all = true;
      for (String i : items) {
        String id = document.itemSectionId(i);
        if (id == null || !id.endsWith("-" + i.substring(i.lastIndexOf('-') + 1))) {
          all = false;
          break;
        }
      }
      if (all) {
        list = p;
        break;
      }
    }
    check("md-import.positional-id-list", list != null);
    if (list == null) {
      return;
    }
    java.util.List<String> items = document.listItems(list);
    String firstId = document.itemSectionId(items.get(0));
    check("md-import.first-id", firstId != null);
    document.moveListItem(model, items.get(0), items.size() - 1);
    java.util.List<String> after = document.listItems(list);
    String lastId = document.itemSectionId(after.get(after.size() - 1));
    check("md-import.move-keeps-id", java.util.Objects.equals(lastId, firstId),
        String.valueOf(lastId));
    String newFirstId = document.itemSectionId(after.get(0));
    check("md-import.first-loses-id", !java.util.Objects.equals(newFirstId, firstId),
        String.valueOf(newFirstId));
  }

  public static void main(String[] args) {
    testRootAndParity();
    testModelVersion();
    testVersionCheck();
    testSectionIds();
    testAbsenceSemantics();
    testOneCallLoading();
    testCanHaveContent();
    testLiveDocumentCase();
    testMarkdownImportLandsOnYaml();

    int total = passed + failures.size();
    if (!failures.isEmpty()) {
      System.out.println("FAIL: " + failures.size() + "/" + total + " checks failed");
      for (String f : failures) {
        System.out.println("  - " + f);
      }
      System.exit(1);
    }
    System.out.println("OK: " + total + " checks passed");
  }
}
