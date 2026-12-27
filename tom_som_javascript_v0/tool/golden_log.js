// Cross-language golden-log generator for JavaScript (SOM §19).
//
// Mirror of `tom_som_dart_v0/tool/golden_log.dart` — see that file for the
// canonical format. Loads the shared sample and emits a byte-identical reading
// of essentially every section through both the generic string-path API and the
// typed facade, asserting typed == generic before writing.
//
// Usage: node tool/golden_log.js [samplePath] [outputPath]

'use strict';

const fs = require('fs');
const path = require('path');

const _PROJECT = path.dirname(__dirname); // tom_som_javascript_v0
const _runtimePath = path.resolve(
  _PROJECT,
  require(path.join(_PROJECT, 'package.json')).tomSom.runtimePath,
);
const {
  SpecDocument, DocSpecsSchema, DocSpecsValidator, DocSpecsViolationRule,
  NotationFindingCode, SpecSchemaResolver,
} = require(_runtimePath);
const m = require(path.join(_PROJECT, 'tom_som_javascript_v0.js'));

const DEFAULT_SAMPLE = path.resolve(
  _PROJECT, '..', 'tom_som_dart_v0', 'documents',
  'meridian_order_management.tomspecs.yaml');
const DEFAULT_SAMPLE_MD = path.resolve(
  _PROJECT, '..', 'tom_som_dart_v0', 'documents',
  'meridian_order_management.tomspecs.md');
const DEFAULT_SCHEMA = path.resolve(
  _PROJECT, 'schemas', 'solution-blueprint',
  'solution-blueprint.1.0.docspecs-schema.yaml');
// The deliberately-invalid companion fixture and the hand-authored demo schema
// it is written against (the same schema the runtime conformance corpus uses).
// The generated SBP schema cannot stand in for it: it declares no
// `pattern-check:`, no `text-required:` and no embedded section type, so rules
// of the vocabulary are unreachable against it whatever the document says.
const DEFAULT_INVALID_SAMPLE_MD = path.resolve(
  _PROJECT, '..', 'tom_som_conformance', 'samples',
  'invalid_demo_document.tomspecs.md');
const DEFAULT_DEMO_SCHEMA = path.resolve(
  _PROJECT, '..', 'tom_som_conformance', 'corpus', 'docspecs_schema.yaml');
const DEFAULT_OUTPUT = path.resolve(
  _PROJECT, '..', 'tom_som_conformance', 'golden', 'javascript.log');

// Maps a native meta-node `kind` to the canonical DART enum spelling, so the
// emitted `M` lines are byte-identical across languages. In the JS port the
// kind is already the lowercase DART spelling, but the explicit map keeps the
// contract correct for all seven kinds regardless of native naming.
const _KIND_MAP = {
  list: 'list',
  form: 'form',
  section: 'section',
  content: 'content',
  enumValue: 'enumValue',
  complex: 'complex',
  scalar: 'scalar',
};

function kindName(kind) {
  const mapped = _KIND_MAP[kind];
  if (mapped === undefined) {
    process.stderr.write('UNKNOWN META KIND ' + kind + '\n');
    process.exit(3);
  }
  return mapped;
}

function esc(s) {
  return String(s)
    .replace(/\\/g, '\\\\')
    .replace(/\n/g, '\\n')
    .replace(/\r/g, '\\r')
    .replace(/\t/g, '\\t');
}

function main() {
  const sample = process.argv[2] || DEFAULT_SAMPLE;
  const output = process.argv[3] || DEFAULT_OUTPUT;

  const doc = SpecDocument.fromFile(sample, m.d00SolutionBlueprintMetaTree);
  const sbp = m.D00SolutionBlueprint.loadFile(sample);

  const out = [];
  out.push('# TomSpecs SOM golden log — canonical cross-language reading.');
  out.push('# All nine per-language generators must emit byte-identical output.');
  out.push('FORMAT\t10');
  out.push('MODELVERSION\t' + esc(doc.modelVersion || ''));

  // Generic: content leaves, sorted by path.
  out.push('SECTION\tgeneric-content');
  for (const p of Array.from(doc.contentPaths).sort()) {
    out.push('C\t' + p + '\t' + esc(doc.content(p) || ''));
  }

  // Generic: form sections + fields, sorted by path then field.
  out.push('SECTION\tgeneric-forms');
  for (const p of Array.from(doc.formPaths).sort()) {
    for (const f of Array.from(doc.formFieldNames(p)).sort()) {
      out.push('F\t' + p + '\t' + f + '\t' + esc(doc.formField(p, f) || ''));
    }
  }

  // Generic: list containers + item paths (document order).
  // FORMAT 3: each item with a *stored* section id additionally emits an
  // `ID` line (item path + stored id); items without one emit no `ID` line.
  out.push('SECTION\tgeneric-lists');
  for (const p of Array.from(doc.listPaths).sort()) {
    const items = doc.listItems(p);
    out.push('L\t' + p + '\t' + items.length);
    for (const item of items) {
      out.push('I\t' + item);
      const itemId = doc.itemSectionId(item);
      if (itemId !== null) {
        out.push('ID\t' + item + '\t' + esc(itemId));
      }
    }
  }

  // Generic: every stored headline, sorted by path (FORMAT 3, YRD3).
  out.push('SECTION\tgeneric-headlines');
  for (const p of Array.from(doc.headlinePaths).sort()) {
    out.push('H\t' + p + '\t' + esc(doc.headline(p) || ''));
  }

  // Generic: every stored codeSpec, sorted by path (FORMAT 8, codespecs_mapping.md §9.2 mirror of headline).
  out.push('SECTION\tgeneric-codespecs');
  for (const p of Array.from(doc.codeSpecPaths).sort()) {
    out.push('CS\t' + p + '\t' + esc(doc.codeSpec(p) || ''));
  }

  // Typed cross-check of the same two mappings through the facade's structural
  // `$codeSpec` accessor (codespecs_mapping.md §9.2). Emits nothing: the values are already in the
  // `CS` lines above, so a duplicate line would add no information — what this
  // adds is the assertion that the typed accessor reads the same store the
  // generic API does. A divergence aborts the generator.
  function typedCodeSpec(node) {
    const typed = node.$codeSpec || '';
    const generic = doc.codeSpec(node.path) || '';
    if (typed !== generic) {
      process.stderr.write('CODESPEC MISMATCH at ' + node.path
        + ': typed="' + typed + '" generic="' + generic + '"\n');
      process.exit(2);
    }
  }

  const typedFrs = sbp.introductionAndScope.requirements.functionalRequirements;
  typedCodeSpec(typedFrs);
  typedCodeSpec(typedFrs.requirements.at(0));

  // Typed: curated traversal that must agree with the generic reads.
  out.push('SECTION\ttyped');

  function typedContent(nodePath, value) {
    const leaf = nodePath + '/content';
    const generic = doc.content(leaf) || '';
    if (value !== generic) {
      process.stderr.write('TYPED MISMATCH at ' + leaf + '\n');
      process.exit(2);
    }
    out.push('T\t' + leaf + '\t' + esc(value));
  }

  typedContent(sbp.path, sbp.content);
  typedContent(sbp.documentControl.path, sbp.documentControl.content);
  typedContent(sbp.introductionAndScope.path, sbp.introductionAndScope.content);
  typedContent(sbp.glossaryAndAbbreviations.path, sbp.glossaryAndAbbreviations.content);
  typedContent(sbp.stakeholdersAndGovernance.path, sbp.stakeholdersAndGovernance.content);
  typedContent(sbp.currentLandscape.path, sbp.currentLandscape.content);
  typedContent(sbp.assumptionsConstraintsDependencies.path,
    sbp.assumptionsConstraintsDependencies.content);
  typedContent(sbp.targetOperatingModelConcept.path,
    sbp.targetOperatingModelConcept.content);
  typedContent(sbp.informationAndDataModel.path, sbp.informationAndDataModel.content);
  typedContent(sbp.requirements.path, sbp.requirements.content);
  typedContent(sbp.solutionArchitectureAndTechnology.path,
    sbp.solutionArchitectureAndTechnology.content);
  typedContent(sbp.securityAndAccessModel.path, sbp.securityAndAccessModel.content);
  typedContent(sbp.experienceAndInterfaceDesign.path,
    sbp.experienceAndInterfaceDesign.content);
  typedContent(sbp.qualityAndAcceptanceModel.path, sbp.qualityAndAcceptanceModel.content);
  typedContent(sbp.deliveryTransitionAndRollout.path,
    sbp.deliveryTransitionAndRollout.content);

  typedContent(sbp.introductionAndScope.goals.path,
    sbp.introductionAndScope.goals.content);

  const metrics = sbp.currentLandscape.operationalMetrics;
  const metricItemPaths = doc.listItems(metrics.listPath);
  if (metrics.length !== metricItemPaths.length) {
    process.stderr.write('TYPED LIST LENGTH MISMATCH at ' + metrics.listPath + '\n');
    process.exit(2);
  }
  out.push('TL\t' + metrics.listPath + '\t' + metrics.length);
  for (let i = 0; i < metrics.length; i++) {
    const elem = metrics.at(i);
    const leaf = elem.path + '/content';
    const generic = doc.content(leaf) || '';
    if (elem.content !== generic) {
      process.stderr.write('TYPED LIST ITEM MISMATCH at ' + leaf + '\n');
      process.exit(2);
    }
    out.push('TI\t' + leaf + '\t' + esc(elem.content));
  }

  // --- Typed non-String form fields (FORMAT 7, YRD7): native int/bool/enum
  // members read through the typed facade and asserted against the generic
  // form store, canonicalised through the SAME boundary rules the facade
  // setters used to write them (int -> String, bool -> "true"/"false", enum ->
  // constant name). The emitted value is the raw stored string, so the lines
  // are byte-identical across languages regardless of native value types. ---
  out.push('SECTION\ttyped-form');
  const somFormatInt = (v) => (v == null ? '' : String(v));
  const somFormatBool = (v) => (v == null ? '' : (v ? 'true' : 'false'));
  function typedForm(formPath, field, canonical) {
    const generic = doc.formField(formPath, field) || '';
    if ((canonical || '') !== generic) {
      process.stderr.write('TYPED FORM MISMATCH at ' + formPath + '.' + field +
        ': typed="' + (canonical || '') + '" generic="' + generic + '"\n');
      process.exit(2);
    }
    out.push('TF\t' + formPath + '\t' + field + '\t' + esc(generic));
  }

  const actorOverview = sbp.targetOperatingModelConcept
    .processStepsAndActorInteractions.actorOverview.overview;
  typedForm(actorOverview.path, 'totalActorCount',
    somFormatInt(actorOverview.totalActorCount));
  typedForm(actorOverview.path, 'humanActorCount',
    somFormatInt(actorOverview.humanActorCount));
  typedForm(actorOverview.path, 'systemActorCount',
    somFormatInt(actorOverview.systemActorCount));
  typedForm(actorOverview.path, 'externalActorCount',
    somFormatInt(actorOverview.externalActorCount));

  const accessibilityOverview =
    sbp.experienceAndInterfaceDesign.designFollowUp.accessibility
      .accessibilityOverviewContent;
  typedForm(accessibilityOverview.path, 'accessibilityStatement',
    somFormatBool(accessibilityOverview.accessibilityStatement));

  const coverage =
    sbp.qualityAndAcceptanceModel.iso25010Coverage.characteristics;
  out.push('TL\t' + coverage.listPath + '\t' + coverage.length);
  for (let i = 0; i < coverage.length; i++) {
    const cform = coverage.at(i).content;
    typedForm(cform.path, 'characteristic', cform.characteristic || '');
  }

  // --- Meta (FORMAT 2): the generated metadata tree read three ways. ---
  const metaTree = m.d00SolutionBlueprintMetaTree;

  out.push('SECTION\tmeta');
  function metaNode(nodePath) {
    const n = metaTree.byPath(nodePath);
    if (n == null) {
      process.stderr.write('META MISSING at ' + nodePath + '\n');
      process.exit(3);
    }
    out.push(
      'M\t' + nodePath + '\t' + kindName(n.kind) + '\t' +
        esc(n.sectionId || '') + '\t' + esc(n.contentHelp || '') + '\t' +
        esc(n.comment || '') + '\t' + esc(n.docComment || '') + '\t' +
        esc(n.headline || ''),
    );
  }

  metaNode('SBP');
  metaNode('SBP/documentControl');
  metaNode('SBP/documentControl/RVENT-REVS-LST');
  metaNode('SBP/introductionAndScope');
  metaNode('SBP/introductionAndScope/goals');
  metaNode('SBP/introductionAndScope/goals/content');
  metaNode('SBP/currentLandscape');
  metaNode('SBP/currentLandscape/CUOPME-OPER-LST');
  metaNode('SBP/requirements');
  metaNode('SBP/requirements/content');

  // --- Meta form fields (FORMAT 7, YRD7): a list-element content form read
  // through the metadata tree — one MF line per field (declaration order) with
  // type/required plus the enumValues column (comma-joined constant names,
  // empty for non-enum fields) and, since FORMAT 9 (csrb3), the refersTo
  // column (comma-joined registry keys, empty for non-reference fields).
  // Emitted for the FRE requirement form (no enums, no references), the ISO
  // 25010 coverage form (an enum-typed field) and the screen-transition form
  // (four reference fields, one of them naming two registries). All values are
  // model-derived. ---
  out.push('SECTION\tmeta-form');
  function metaForm(listPath) {
    const listNode = metaTree.byPath(listPath);
    const element = listNode != null ? listNode.elementNode : null;
    let contentNode = null;
    for (const child of element != null ? element.children : []) {
      if (child.memberName === 'content') {
        contentNode = child;
      }
    }
    const form = contentNode != null ? contentNode.form : null;
    if (form == null) {
      process.stderr.write('META FORM MISSING at ' + listPath +
        ' element content\n');
      process.exit(3);
    }
    // Element subtrees have no static document path; use an ASCII marker
    // segment so the log path stays ASCII (mirrored verbatim per language).
    const formPath = listPath + '/#element/content';
    for (const f of form.fields) {
      out.push('MF\t' + formPath + '\t' + esc(f.name) + '\t' +
        esc(f.typeName) + '\t' + (f.required ? 1 : 0) + '\t' +
        esc((f.enumValues || []).join(',')) + '\t' +
        esc((f.refersTo || []).join(',')));
    }
  }

  metaForm(
    'SBP/introductionAndScope/requirements/functionalRequirements/FRE-REQU-LST');
  metaForm('SBP/qualityAndAcceptanceModel/iso25010Coverage/I25CE-CHAR-LST');
  metaForm('SBP/experienceAndInterfaceDesign/experienceCodeSpecs/screenFlow/' +
    'screenRouteMap/SCTREN-TRAN-LST');

  out.push('SECTION\tmeta-nav');
  function metaNav(ref, expectedPath) {
    if (ref.path !== expectedPath) {
      process.stderr.write(
        'META NAV PATH at ' + ref.path + ' expected ' + expectedPath + '\n',
      );
      process.exit(3);
    }
    const byPath = metaTree.byPath(expectedPath);
    if (byPath == null || ref.meta !== byPath) {
      process.stderr.write('META NAV NODE mismatch at ' + expectedPath + '\n');
      process.exit(3);
    }
    out.push('N\t' + expectedPath);
  }

  metaNav(m.d00SolutionBlueprint, 'SBP');
  metaNav(m.d00SolutionBlueprint.documentControl, 'SBP/documentControl');
  metaNav(m.d00SolutionBlueprint.introductionAndScope, 'SBP/introductionAndScope');
  metaNav(m.d00SolutionBlueprint.introductionAndScope.goals,
    'SBP/introductionAndScope/goals');
  metaNav(m.d00SolutionBlueprint.introductionAndScope.goals.content,
    'SBP/introductionAndScope/goals/content');
  metaNav(m.d00SolutionBlueprint.currentLandscape, 'SBP/currentLandscape');
  metaNav(m.d00SolutionBlueprint.requirements, 'SBP/requirements');
  metaNav(m.d00SolutionBlueprint.requirements.content, 'SBP/requirements/content');

  out.push('SECTION\tmeta-id');
  function metaId(idRef, navRef) {
    if (idRef.path !== navRef.path || idRef.meta !== navRef.meta) {
      process.stderr.write(
        'META ID mismatch at ' + idRef.path + ' vs ' + navRef.path + '\n',
      );
      process.exit(3);
    }
    out.push('D\t' + idRef.path);
  }

  metaId(m.SBP, m.d00SolutionBlueprint);
  metaId(m.SBP.RVENT_REVS_LST,
    m.d00SolutionBlueprint.documentControl.revisionHistory);
  metaId(m.SBP.RVENT_REVS_LST.item(0),
    m.d00SolutionBlueprint.documentControl.revisionHistory.item(0));

  out.push('SECTION\tdocspecs');
  const schema = DocSpecsSchema.fromYamlText(
    fs.readFileSync(DEFAULT_SCHEMA, 'utf8'),
  );
  const sampleMd = fs.readFileSync(DEFAULT_SAMPLE_MD, 'utf8');
  const violations = new DocSpecsValidator(schema).validateMarkdown(sampleMd);
  out.push('DS\troot\t' + esc(schema.rootSectionId || ''));
  out.push('DS\twarnings\t' + schema.warnings.length);
  out.push('DS\tviolations\t' + violations.length);
  for (const v of violations) {
    // `rule` is already the canonical Dart-parity spelling here — the JS
    // runtime models the vocabulary as frozen string constants, not as an
    // enum object, so `.name` would be `undefined`.
    out.push('DV\t' + v.rule + '\t' + esc(v.sectionId || '') + '\t' + v.line);
  }

  // --- DocSpecs validation, invalid fixture (FORMAT 10): the deliberately
  // invalid companion sample validated against the hand-authored demo schema.
  // The `docspecs` section above can only ever report two zeroes — the sample
  // is gated to validate cleanly — so its `DV` line had never once executed in
  // any of the nine generators, and a per-language defect in it was invisible.
  // This port is where that defect actually lived. This section puts the
  // per-violation emission, and with it every rule spelling, under the
  // byte-identity comparison.
  //
  // The fixture reaches each rule of the vocabulary exactly once (the
  // embedded-YAML rules through its embedded sections), and the
  // generator asserts that rather than merely reporting it: a rule added to the
  // vocabulary later without a matching fixture section aborts all nine
  // generators instead of going quietly unexercised. ---
  out.push('SECTION\tdocspecs-invalid');
  const demoSchema = DocSpecsSchema.fromYamlText(
    fs.readFileSync(DEFAULT_DEMO_SCHEMA, 'utf8'),
  );
  const invalidMd = fs.readFileSync(DEFAULT_INVALID_SAMPLE_MD, 'utf8');
  // The fixture's embedded sections name their JSON Schemas by paths
  // relative to the demo schema's folder; no bundled copies, so every
  // generator resolves them the same way.
  const invalidViolations = new DocSpecsValidator(demoSchema, {
    schemas: new SpecSchemaResolver({
      baseDir: path.dirname(DEFAULT_DEMO_SCHEMA),
      bundled: {},
    }),
  }).validateMarkdown(invalidMd);
  // The reading notation's nine rules and the reading view's two findings
  // (`malformedBlock`, `unknownField`; SOM §14) are held by their own corpus
  // cases (`notation_cases.json`, the `readingView` Markdown cases). The
  // shared fixture is a plain-layout document holding no notation, so they
  // are left out of the vocabulary every generator prints and asserts.
  const notation = new Set(Object.values(NotationFindingCode));
  const readingView = new Set(['malformedBlock', 'unknownField']);
  const vocabulary = Object.values(DocSpecsViolationRule).filter(
    (r) => !notation.has(r) && !readingView.has(r));
  const reached = new Set(invalidViolations.map((v) => v.rule));
  if (reached.size !== vocabulary.length) {
    process.stderr.write(
      'DOCSPECS RULE COVERAGE: the invalid fixture reaches ' + reached.size
      + ' of ' + vocabulary.length + ' rules; unexercised: '
      + vocabulary.filter((r) => !reached.has(r)).join(', ') + '\n');
    process.exit(4);
  }
  out.push('DS\troot\t' + esc(demoSchema.rootSectionId || ''));
  out.push('DS\twarnings\t' + demoSchema.warnings.length);
  out.push('DS\tviolations\t' + invalidViolations.length);
  out.push('DS\tvocabulary\t' + vocabulary.length);
  out.push('DS\trules\t' + reached.size);
  for (const v of invalidViolations) {
    out.push('DV\t' + v.rule + '\t' + esc(v.sectionId || '') + '\t' + v.line);
  }

  fs.mkdirSync(path.dirname(output), { recursive: true });
  fs.writeFileSync(output, out.join('\n') + '\n');
  process.stdout.write('wrote ' + out.length + ' lines to ' + output + '\n');
}

main();
