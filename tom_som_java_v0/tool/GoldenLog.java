// Cross-language golden-log generator for Java (SOM §19).
//
// Mirror of tom_som_dart_v0/tool/golden_log.dart — see that file for the
// canonical format. Loads the shared sample and emits a byte-identical reading
// of essentially every section through both the generic string-path API and the
// typed facade, asserting typed == generic before writing.
//
// Compile with the runtime + typed module on the source path, then run:
//   javac -d build -sourcepath src:../tom_som_java_runtime/src tool/GoldenLog.java
//   java -cp build GoldenLog [samplePath] [outputPath]

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

import tom_som_runtime.DocSpecsSchema;
import tom_som_runtime.DocSpecsValidator;
import tom_som_runtime.DocSpecsViolation;
import tom_som_runtime.NotationFindingCode;
import tom_som_runtime.SomFormFieldMeta;
import tom_som_runtime.SomFormMeta;
import tom_som_runtime.SomMetaKind;
import tom_som_runtime.SomMetaNode;
import tom_som_runtime.SomMetaRef;
import tom_som_runtime.SomMetaTree;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecSchemaResolver;
import tom_som_runtime.SomList;
import tom_som_runtime.SomNode;
import tom_som_java_v0.TomSomV0.D00SolutionBlueprint;
// YRD7: the generated enums are nested in TomSomV0, like every other
// generated type this file names.
import tom_som_java_v0.TomSomV0.Iso25010Characteristic;
import tom_som_java_v0.TomSomV0.CurrentOperationalMetric;
import tom_som_java_v0.TomSomV0.FunctionalRequirements;
import tom_som_java_v0.TomSomV0.ActorOverviewOverviewForm;
import tom_som_java_v0.TomSomV0.AccessibilityAccessibilityOverviewContentForm;
import tom_som_java_v0.TomSomV0.Iso25010CoverageEntry;
import tom_som_java_v0.TomSomV0.Iso25010CoverageEntryContentForm;
import tom_som_java_v0.TomSomV0Meta;

public final class GoldenLog {
  static String esc(String s) {
    return s.replace("\\", "\\\\")
        .replace("\n", "\\n")
        .replace("\r", "\\r")
        .replace("\t", "\\t");
  }

  static void die(String msg) {
    System.err.println(msg);
    System.exit(2);
  }

  public static void main(String[] args) throws IOException {
    String sample = args.length > 0 ? args[0]
        : "../tom_som_dart_v0/documents/meridian_order_management.tomspecs.yaml";
    String output = args.length > 1 ? args[1]
        : "../tom_som_conformance/golden/java.log";

    SpecDocument doc = SpecDocument.fromFile(
        sample, TomSomV0Meta.D00SolutionBlueprintMetaTree);
    D00SolutionBlueprint sbp = D00SolutionBlueprint.loadFile(sample);

    List<String> out = new ArrayList<>();
    out.add("# TomSpecs SOM golden log — canonical cross-language reading.");
    out.add("# All nine per-language generators must emit byte-identical output.");
    out.add("FORMAT\t10");
    out.add("MODELVERSION\t" + esc(doc.modelVersion()));

    // Generic: content leaves, sorted by path.
    out.add("SECTION\tgeneric-content");
    List<String> contentPaths = new ArrayList<>(doc.contentPaths());
    Collections.sort(contentPaths);
    for (String p : contentPaths) {
      String v = doc.content(p);
      out.add("C\t" + p + "\t" + esc(v == null ? "" : v));
    }

    // Generic: form sections + fields, sorted by path then field.
    out.add("SECTION\tgeneric-forms");
    List<String> formPaths = new ArrayList<>(doc.formPaths());
    Collections.sort(formPaths);
    for (String p : formPaths) {
      List<String> fields = new ArrayList<>(doc.formFieldNames(p));
      Collections.sort(fields);
      for (String f : fields) {
        String v = doc.formField(p, f);
        out.add("F\t" + p + "\t" + f + "\t" + esc(v == null ? "" : v));
      }
    }

    // Generic: list containers + item paths (document order).
    out.add("SECTION\tgeneric-lists");
    List<String> listPaths = new ArrayList<>(doc.listPaths());
    Collections.sort(listPaths);
    for (String p : listPaths) {
      List<String> items = doc.listItems(p);
      out.add("L\t" + p + "\t" + items.size());
      for (String item : items) {
        out.add("I\t" + item);
        String storedId = doc.itemSectionId(item);
        if (storedId != null) {
          out.add("ID\t" + item + "\t" + esc(storedId));
        }
      }
    }

    // Generic: stored headlines (YRD3), sorted by path.
    out.add("SECTION\tgeneric-headlines");
    List<String> headlinePaths = new ArrayList<>(doc.headlinePaths());
    Collections.sort(headlinePaths);
    for (String p : headlinePaths) {
      String h = doc.headline(p);
      out.add("H\t" + p + "\t" + esc(h == null ? "" : h));
    }

    // Generic: stored codeSpecs (FORMAT 8, codespecs_mapping.md §9.2 mirror of headline), sorted by path.
    out.add("SECTION\tgeneric-codespecs");
    List<String> codeSpecPaths = new ArrayList<>(doc.codeSpecPaths());
    Collections.sort(codeSpecPaths);
    for (String p : codeSpecPaths) {
      String cs = doc.codeSpec(p);
      out.add("CS\t" + p + "\t" + esc(cs == null ? "" : cs));
    }

    // Typed cross-check of the same two mappings through the facade's structural
    // $codeSpec accessor (codespecs_mapping.md §9.2). Emits nothing: the values are already in the CS
    // lines above, so a duplicate line would add no information — what this adds
    // is the assertion that the typed accessor reads the same store the generic
    // API does. A divergence aborts the generator.
    FunctionalRequirements typedFrs =
        sbp.introductionAndScope().requirements().functionalRequirements();
    typedCodeSpec(doc, typedFrs);
    typedCodeSpec(doc, typedFrs.requirements().get(0));

    // Typed: curated traversal that must agree with the generic reads.
    out.add("SECTION\ttyped");

    typedContent(doc, out, sbp.path, sbp.content());
    typedContent(doc, out, sbp.documentControl().path, sbp.documentControl().content());
    typedContent(doc, out, sbp.introductionAndScope().path, sbp.introductionAndScope().content());
    typedContent(doc, out, sbp.glossaryAndAbbreviations().path, sbp.glossaryAndAbbreviations().content());
    typedContent(doc, out, sbp.stakeholdersAndGovernance().path, sbp.stakeholdersAndGovernance().content());
    typedContent(doc, out, sbp.currentLandscape().path, sbp.currentLandscape().content());
    typedContent(doc, out, sbp.assumptionsConstraintsDependencies().path,
        sbp.assumptionsConstraintsDependencies().content());
    typedContent(doc, out, sbp.targetOperatingModelConcept().path,
        sbp.targetOperatingModelConcept().content());
    typedContent(doc, out, sbp.informationAndDataModel().path, sbp.informationAndDataModel().content());
    typedContent(doc, out, sbp.requirements().path, sbp.requirements().content());
    typedContent(doc, out, sbp.solutionArchitectureAndTechnology().path,
        sbp.solutionArchitectureAndTechnology().content());
    typedContent(doc, out, sbp.securityAndAccessModel().path, sbp.securityAndAccessModel().content());
    typedContent(doc, out, sbp.experienceAndInterfaceDesign().path,
        sbp.experienceAndInterfaceDesign().content());
    typedContent(doc, out, sbp.qualityAndAcceptanceModel().path, sbp.qualityAndAcceptanceModel().content());
    typedContent(doc, out, sbp.deliveryTransitionAndRollout().path,
        sbp.deliveryTransitionAndRollout().content());

    typedContent(doc, out, sbp.introductionAndScope().goals().path,
        sbp.introductionAndScope().goals().content());

    SomList<CurrentOperationalMetric> metrics = sbp.currentLandscape().operationalMetrics();
    List<String> metricItemPaths = doc.listItems(metrics.listPath);
    if (metrics.length() != metricItemPaths.size()) {
      die("TYPED LIST LENGTH MISMATCH at " + metrics.listPath);
    }
    out.add("TL\t" + metrics.listPath + "\t" + metrics.length());
    for (int i = 0; i < metrics.length(); i++) {
      CurrentOperationalMetric elem = metrics.get(i);
      String leaf = elem.path + "/content";
      String generic = doc.content(leaf);
      generic = generic == null ? "" : generic;
      if (!elem.content().equals(generic)) {
        die("TYPED LIST ITEM MISMATCH at " + leaf);
      }
      out.add("TI\t" + leaf + "\t" + esc(elem.content()));
    }

    // --- Typed non-String form fields (FORMAT 7, YRD7): native int/bool/enum
    // members read through the typed facade and asserted against the generic
    // form store, canonicalised through the SAME boundary rules the facade
    // setters used to write them (int -> decimal, bool -> "true"/"false", enum
    // -> constant name). The emitted value is the raw stored string, so the
    // lines are byte-identical across languages regardless of native types. ---
    out.add("SECTION\ttyped-form");
    ActorOverviewOverviewForm actorOverview = sbp.targetOperatingModelConcept()
        .processStepsAndActorInteractions()
        .actorOverview().overview();
    typedForm(doc, out, actorOverview.path, "totalActorCount",
        somFormatInt(actorOverview.totalActorCount()));
    typedForm(doc, out, actorOverview.path, "humanActorCount",
        somFormatInt(actorOverview.humanActorCount()));
    typedForm(doc, out, actorOverview.path, "systemActorCount",
        somFormatInt(actorOverview.systemActorCount()));
    typedForm(doc, out, actorOverview.path, "externalActorCount",
        somFormatInt(actorOverview.externalActorCount()));

    AccessibilityAccessibilityOverviewContentForm accessibilityOverview =
        sbp.experienceAndInterfaceDesign().designFollowUp().accessibility()
            .accessibilityOverviewContent();
    typedForm(doc, out, accessibilityOverview.path, "accessibilityStatement",
        somFormatBool(accessibilityOverview.accessibilityStatement()));

    SomList<Iso25010CoverageEntry> coverage =
        sbp.qualityAndAcceptanceModel().iso25010Coverage().characteristics();
    out.add("TL\t" + coverage.listPath + "\t" + coverage.length());
    for (int i = 0; i < coverage.length(); i++) {
      Iso25010CoverageEntryContentForm cform = coverage.get(i).content();
      // YRD7: the accessor now returns the generated enum, so the token is
      // `.token` — the emitted line stays the raw stored string.
      Iso25010Characteristic ch = cform.characteristic();
      typedForm(doc, out, cform.path, "characteristic", ch == null ? "" : ch.token);
    }

    // --- Meta (FORMAT 2): the generated metadata tree read three ways. ---
    SomMetaTree metaTree = TomSomV0Meta.D00SolutionBlueprintMetaTree;

    out.add("SECTION\tmeta");
    metaNode(out, metaTree, "SBP");
    metaNode(out, metaTree, "SBP/documentControl");
    metaNode(out, metaTree, "SBP/documentControl/RVENT-REVS-LST");
    metaNode(out, metaTree, "SBP/introductionAndScope");
    metaNode(out, metaTree, "SBP/introductionAndScope/goals");
    metaNode(out, metaTree, "SBP/introductionAndScope/goals/content");
    metaNode(out, metaTree, "SBP/currentLandscape");
    metaNode(out, metaTree, "SBP/currentLandscape/CUOPME-OPER-LST");
    metaNode(out, metaTree, "SBP/requirements");
    metaNode(out, metaTree, "SBP/requirements/content");

    // --- Meta form fields (FORMAT 7, YRD7): a list-element content form read
    // through the metadata tree — one MF line per field (declaration order) with
    // type/required plus the enumValues column (comma-joined constant names,
    // empty for non-enum fields) and, since FORMAT 9 (csrb3), the refersTo
    // column (comma-joined registry keys, empty for non-reference fields).
    // Emitted for the FRE requirement form (no enums, no references), the ISO
    // 25010 coverage form (an enum-typed field) and the screen-transition form
    // (four reference fields, one of them naming two registries). All values
    // are model-derived. ---
    out.add("SECTION\tmeta-form");
    metaForm(out, metaTree,
        "SBP/introductionAndScope/requirements/functionalRequirements/FRE-REQU-LST");
    metaForm(out, metaTree,
        "SBP/qualityAndAcceptanceModel/iso25010Coverage/I25CE-CHAR-LST");
    metaForm(out, metaTree,
        "SBP/experienceAndInterfaceDesign/experienceCodeSpecs/screenFlow/"
            + "screenRouteMap/SCTREN-TRAN-LST");

    out.add("SECTION\tmeta-nav");
    metaNav(out, metaTree, TomSomV0Meta.D00SolutionBlueprintMeta, "SBP");
    metaNav(out, metaTree, TomSomV0Meta.D00SolutionBlueprintMeta.documentControl(),
        "SBP/documentControl");
    metaNav(out, metaTree, TomSomV0Meta.D00SolutionBlueprintMeta.introductionAndScope(),
        "SBP/introductionAndScope");
    metaNav(out, metaTree,
        TomSomV0Meta.D00SolutionBlueprintMeta.introductionAndScope().goals(),
        "SBP/introductionAndScope/goals");
    metaNav(out, metaTree,
        TomSomV0Meta.D00SolutionBlueprintMeta.introductionAndScope().goals().content(),
        "SBP/introductionAndScope/goals/content");
    metaNav(out, metaTree, TomSomV0Meta.D00SolutionBlueprintMeta.currentLandscape(),
        "SBP/currentLandscape");
    metaNav(out, metaTree, TomSomV0Meta.D00SolutionBlueprintMeta.requirements(),
        "SBP/requirements");
    metaNav(out, metaTree, TomSomV0Meta.D00SolutionBlueprintMeta.requirements().content(),
        "SBP/requirements/content");

    out.add("SECTION\tmeta-id");
    metaId(out, TomSomV0Meta.SBP, TomSomV0Meta.D00SolutionBlueprintMeta);
    metaId(out, TomSomV0Meta.SBP.RVENT_REVS_LST(),
        TomSomV0Meta.D00SolutionBlueprintMeta.documentControl().revisionHistory());
    metaId(out, TomSomV0Meta.SBP.RVENT_REVS_LST().item(0),
        TomSomV0Meta.D00SolutionBlueprintMeta.documentControl().revisionHistory()
            .item(0));

    out.add("SECTION\tdocspecs");
    String schemaText = new String(Files.readAllBytes(Paths.get(
        "schemas/solution-blueprint/solution-blueprint.1.0.docspecs-schema.yaml")),
        StandardCharsets.UTF_8);
    DocSpecsSchema schema = DocSpecsSchema.fromYamlText(schemaText);
    String sampleMd = new String(Files.readAllBytes(Paths.get(
        "../tom_som_dart_v0/documents/meridian_order_management.tomspecs.md")),
        StandardCharsets.UTF_8);
    List<DocSpecsViolation> violations = new DocSpecsValidator(schema).validateMarkdown(sampleMd);
    String rootSid = schema.rootSectionId();
    out.add("DS\troot\t" + esc(rootSid == null ? "" : rootSid));
    out.add("DS\twarnings\t" + schema.warnings.size());
    out.add("DS\tviolations\t" + violations.size());
    for (DocSpecsViolation v : violations) {
      out.add("DV\t" + v.rule + "\t" + esc(v.sectionId == null ? "" : v.sectionId) + "\t" + v.line);
    }

    // --- DocSpecs validation, invalid fixture (FORMAT 10): the deliberately
    // invalid companion sample validated against the hand-authored demo schema.
    // The `docspecs` section above can only ever report two zeroes — the sample
    // is gated to validate cleanly — so its `DV` line had never once executed in
    // any of the nine generators, and a per-language defect in it was invisible.
    // This section puts the per-violation emission, and with it every rule
    // spelling, under the byte-identity comparison.
    //
    // The demo schema is used rather than the generated SBP one: the latter
    // declares no `pattern-check:` and no `text-required:`, so two of the rules
    // are unreachable against it whatever the document says.
    //
    // The fixture reaches each rule of the vocabulary — the embedded-YAML
    // rules through its embedded sections — and the generator asserts that
    // rather than merely reporting it: a rule added to the vocabulary later
    // without a matching fixture section aborts all nine generators instead of
    // going quietly unexercised. ---
    out.add("SECTION\tdocspecs-invalid");
    String demoSchemaText = new String(Files.readAllBytes(Paths.get(
        "../tom_som_conformance/corpus/docspecs_schema.yaml")),
        StandardCharsets.UTF_8);
    DocSpecsSchema demoSchema = DocSpecsSchema.fromYamlText(demoSchemaText);
    String invalidMd = new String(Files.readAllBytes(Paths.get(
        "../tom_som_conformance/samples/invalid_demo_document.tomspecs.md")),
        StandardCharsets.UTF_8);
    // The fixture's embedded sections name their JSON Schemas by paths
    // relative to the demo schema's folder; no bundled copies, so every
    // generator resolves them the same way.
    Path demoSchemaPath = Paths.get("../tom_som_conformance/corpus/docspecs_schema.yaml");
    List<DocSpecsViolation> invalidViolations =
        new DocSpecsValidator(
                demoSchema,
                new SpecSchemaResolver(
                    null,
                    demoSchemaPath.toAbsolutePath().getParent().toString(),
                    Collections.emptyMap()))
            .validateMarkdown(invalidMd);
    // The reading notation's nine rules and the reading view's two findings
    // (`malformedBlock`, `unknownField`; SOM §14) are held by their own corpus
    // cases (`notation_cases.json`, the `readingView` Markdown cases). The
    // shared fixture is a plain-layout document holding no notation, so they
    // are left out of the vocabulary every generator prints and asserts.
    Set<String> notation = new HashSet<>();
    for (NotationFindingCode c : NotationFindingCode.values()) {
      notation.add(c.value);
    }
    List<String> vocabulary = new ArrayList<>();
    for (String r : DocSpecsViolation.ALL_RULES) {
      if (!notation.contains(r) && !r.equals("malformedBlock") && !r.equals("unknownField")) {
        vocabulary.add(r);
      }
    }
    Set<String> reached = new HashSet<>();
    for (DocSpecsViolation v : invalidViolations) {
      reached.add(v.rule);
    }
    if (reached.size() != vocabulary.size()) {
      List<String> unexercised = new ArrayList<>();
      for (String r : vocabulary) {
        if (!reached.contains(r)) {
          unexercised.add(r);
        }
      }
      die("DOCSPECS RULE COVERAGE: the invalid fixture reaches " + reached.size()
          + " of " + vocabulary.size() + " rules; unexercised: "
          + String.join(", ", unexercised));
    }
    String demoRootSid = demoSchema.rootSectionId();
    out.add("DS\troot\t" + esc(demoRootSid == null ? "" : demoRootSid));
    out.add("DS\twarnings\t" + demoSchema.warnings.size());
    out.add("DS\tviolations\t" + invalidViolations.size());
    out.add("DS\tvocabulary\t" + vocabulary.size());
    out.add("DS\trules\t" + reached.size());
    for (DocSpecsViolation v : invalidViolations) {
      out.add("DV\t" + v.rule + "\t" + esc(v.sectionId == null ? "" : v.sectionId) + "\t" + v.line);
    }

    Path outPath = Paths.get(output);
    if (outPath.getParent() != null) {
      Files.createDirectories(outPath.getParent());
    }
    String body = String.join("\n", out) + "\n";
    Files.write(outPath, body.getBytes(StandardCharsets.UTF_8));
    System.out.println("wrote " + out.size() + " lines to " + output);
  }

  /** Maps a native kind constant to the canonical DART enum spelling. */
  static String kindName(String kind) {
    if (SomMetaKind.LIST.equals(kind)) return "list";
    if (SomMetaKind.FORM.equals(kind)) return "form";
    if (SomMetaKind.SECTION.equals(kind)) return "section";
    if (SomMetaKind.CONTENT.equals(kind)) return "content";
    if (SomMetaKind.ENUM_VALUE.equals(kind)) return "enumValue";
    if (SomMetaKind.COMPLEX.equals(kind)) return "complex";
    if (SomMetaKind.SCALAR.equals(kind)) return "scalar";
    die("UNKNOWN KIND " + kind);
    return kind;
  }

  static void metaNode(List<String> out, SomMetaTree metaTree, String path) {
    SomMetaNode n = metaTree.byPath(path);
    if (n == null) {
      System.err.println("META MISSING at " + path);
      System.exit(3);
    }
    out.add("M\t" + path + "\t" + kindName(n.kind) + "\t"
        + esc(n.sectionId == null ? "" : n.sectionId) + "\t"
        + esc(n.contentHelp == null ? "" : n.contentHelp) + "\t"
        + esc(n.comment == null ? "" : n.comment) + "\t"
        + esc(n.docComment == null ? "" : n.docComment) + "\t"
        + esc(n.headline == null ? "" : n.headline));
  }

  /** Canonicalises a nullable native int the same way the facade setter does. */
  static String somFormatInt(Integer v) {
    return v == null ? "" : String.valueOf(v);
  }

  /** Canonicalises a nullable native bool the same way the facade setter does. */
  static String somFormatBool(Boolean v) {
    return v == null ? "" : (v ? "true" : "false");
  }

  /**
   * Reads a typed non-String form field's canonical string through the facade
   * and asserts it against the generic form store before emitting the TF line.
   */
  static void typedForm(SpecDocument doc, List<String> out, String formPath,
      String field, String canonical) {
    String generic = doc.formField(formPath, field);
    generic = generic == null ? "" : generic;
    if (!canonical.equals(generic)) {
      die("TYPED FORM MISMATCH at " + formPath + "." + field + ": "
          + "typed=\"" + canonical + "\" generic=\"" + generic + "\"");
    }
    out.add("TF\t" + formPath + "\t" + field + "\t" + esc(generic));
  }

  /**
   * Emits the MF field lines for a list-element content form resolved through
   * the metadata tree, including the enumValues column (comma-joined constant
   * names, empty for non-enum fields) and the refersTo column (comma-joined
   * registry keys, empty for non-reference fields).
   */
  static void metaForm(List<String> out, SomMetaTree metaTree, String listPath) {
    SomMetaNode listNode = metaTree.byPath(listPath);
    SomMetaNode element = listNode != null ? listNode.elementNode : null;
    SomMetaNode contentNode = null;
    if (element != null) {
      for (SomMetaNode child : element.children) {
        if ("content".equals(child.memberName)) {
          contentNode = child;
        }
      }
    }
    SomFormMeta form = contentNode != null ? contentNode.form : null;
    if (form == null) {
      System.err.println("META FORM MISSING at " + listPath + " element content");
      System.exit(3);
      return;
    }
    // Element subtrees have no static document path; use an ASCII marker
    // segment so the log path stays ASCII (mirrored verbatim per language).
    final String formPath = listPath + "/#element/content";
    for (SomFormFieldMeta f : form.fields) {
      out.add("MF\t" + formPath + "\t" + esc(f.name) + "\t" + esc(f.typeName) + "\t"
          + (f.required ? 1 : 0) + "\t"
          + esc(String.join(",", f.enumValues)) + "\t"
          + esc(String.join(",", f.refersTo)));
    }
  }

  static void metaNav(List<String> out, SomMetaTree metaTree, SomMetaRef ref, String expectedPath) {
    if (!ref.path.equals(expectedPath)) {
      System.err.println("META NAV PATH at " + ref.path + " expected " + expectedPath);
      System.exit(3);
    }
    SomMetaNode byPath = metaTree.byPath(expectedPath);
    if (byPath == null || ref.meta() != byPath) {
      System.err.println("META NAV NODE mismatch at " + expectedPath);
      System.exit(3);
    }
    out.add("N\t" + expectedPath);
  }

  static void metaId(List<String> out, SomMetaRef idRef, SomMetaRef navRef) {
    if (!idRef.path.equals(navRef.path) || idRef.meta() != navRef.meta()) {
      System.err.println("META ID mismatch at " + idRef.path + " vs " + navRef.path);
      System.exit(3);
    }
    out.add("D\t" + idRef.path);
  }

  static void typedContent(SpecDocument doc, List<String> out, String nodePath, String value) {
    String leaf = nodePath + "/content";
    String generic = doc.content(leaf);
    generic = generic == null ? "" : generic;
    if (!value.equals(generic)) {
      die("TYPED MISMATCH at " + leaf);
    }
    out.add("T\t" + leaf + "\t" + esc(value));
  }

  /**
   * Asserts a node's typed {@code $codeSpec} read equals the generic
   * {@code doc.codeSpec(path)} read (codespecs_mapping.md §9.2). Emits nothing — the assertion is the
   * point; the values themselves are already in the {@code CS} lines.
   */
  static void typedCodeSpec(SpecDocument doc, SomNode node) {
    String typed = node.$codeSpec();
    typed = typed == null ? "" : typed;
    String generic = doc.codeSpec(node.path);
    generic = generic == null ? "" : generic;
    if (!typed.equals(generic)) {
      die("CODESPEC MISMATCH at " + node.path
          + ": typed=\"" + typed + "\" generic=\"" + generic + "\"");
    }
  }
}
