#!/usr/bin/env node
'use strict';

/**
 * Shared-corpus conformance runner for the JavaScript generic runtime.
 *
 * Loads the language-agnostic conformance corpus produced from the Dart reference
 * (`tom_som_conformance/corpus`) and asserts the JavaScript port reproduces every
 * golden byte-for-byte and matches every behavioural case:
 *
 *   * model meta-data loads (root + class structure);
 *   * the generation stamp decodes and reaches the shared staleness verdict;
 *   * the SOM §4.2/§21 editability classification and its refusal messages;
 *   * `state.json` loads and re-serialises identically;
 *   * YAML encode == `expected.tomspecs.yaml` (byte-for-byte, hierarchical v2
 *     via the SomMetaTree built from the model meta-data);
 *   * YAML decode → memory → encode is byte-stable + preserves the stamp and
 *     lands the same memory as `state.json`;
 *   * reflection resolution cases;
 *   * validation cases;
 *   * assembling one document from fragments (`assembly_cases.json`);
 *   * review annotations — listing and editing comment blocks, question
 *     blocks and inline marks (`annotation_cases.json`, SOM §11.9),
 *     accepting / rejecting inline marks (`inline_mark_cases.json`), and
 *     writing changes as marks (`change_mark_cases.json`), and extracting
 *     the answers for a step folder (`answer_cases.json`, SOM §11.9.7);
 *   * review annotations in the YAML form and in the Markdown rendition
 *     (`review_form_cases.json`, SOM §11.9, §12);
 *   * moving a list item and re-keying the review pass (`list_move_cases.json`);
 *   * the generation-unit register, its mappings, emitters and section unit
 *     overrides (`generation_unit_cases.json`);
 *   * the imperative operations script;
 *   * the generic editor (YRD7) script;
 *   * the SOM §9 query tier — the portable text-pattern subset, the query /
 *     projection tables, the scripted cursor session, and the constrained
 *     node-creation gate (probe table + stateful script);
 *   * the Phase-4 CodeSpecs extract tier — routing verdicts, the per-area extract
 *     goldens (YAML + Markdown, byte-for-byte), the "copied, never composed"
 *     guard and the `ROUTE-TOTAL` error cases;
 *   * the SOM §14 DocSpecs tier (schema load + one violation case per rule),
 *     and findings bound to their document path (`docspecs_path_cases.json`);
 *   * embedded YAML sections (`embedded_cases.json`, SOM §11.3 rule 7):
 *     parsing, checking, schema resolution (the bundled copies included), the
 *     canonical writing, the SOM API on the document and its binding, the
 *     YAML and Markdown forms, the instance tier and the DocSpecs validator
 *     (`tests/embedded_case_runner.js`; its log byte-equal to
 *     `golden/embedded/dart.log`);
 *   * the release document `PRM` and its checks with the Blueprint, and the
 *     heading change ids (`release_check_cases.json`,
 *     `tests/release_case_runner.js`; its log byte-equal to
 *     `golden/release/dart.log`);
 *   * release change marks — the notation read, listed, validated and never
 *     decided in a review (`release_mark_cases.json`), and the write path and
 *     the writers on it (`change_write_cases.json`;
 *     `tests/change_mark_case_runner.js`; their logs byte-equal to
 *     `golden/release_marks/dart.log` and `golden/change_write/dart.log`);
 *   * the release tools on document sets (`tom_specs_release_cycles.md`): the
 *     release folder (`release_folder_cases.json`), the round end and its
 *     change report (`round_end_cases.json`), a section's history
 *     (`section_history_cases.json`), the semantic diff (`diff_cases.json`),
 *     the impact set (`impact_set_cases.json`), the release report
 *     (`release_report_cases.json`), the change set (`change_set_cases.json`),
 *     the three-way merge (`three_way_merge_cases.json`), the take-in
 *     (`take_in_cases.json`), the replay (`replay_cases.json`), the
 *     cross-product check (`sync_check_cases.json`), the dependency double
 *     check (`dep_check_cases.json`), the dependency update
 *     (`dep_update_cases.json`), the candidates sync
 *     (`candidates_sync_cases.json`), the consolidation
 *     (`consolidate_cases.json`), the history reset at a major
 *     (`major_baseline_cases.json`), the clarification merge
 *     (`clarification_cases.json`), release views and traces
 *     (`release_views_cases.json`), the defect tools' document side
 *     (`defect_criteria_cases.json`) and the section extract across the
 *     documents of a set (`section_extract_cases.json`, no log); each tier's
 *     runner is
 *     `tests/<table>_case_runner.js` and its log
 *     `golden/<table>/javascript.log` is byte-equal to `golden/<table>/dart.log`
 *     (the runner's `UPDATE_<TABLE>=1` rewrites it);
 *   * section automation over `links.meta.json` and the real model: the link
 *     readers, `validateLinks`, the document set, deriveFields, prefill,
 *     backfill, and the rendition's qualified anchors, `linked` marker and
 *     generated parts (`link_rendition_cases.json`, SOM §11.2, §11.11,
 *     §11.12) with the schema tier finding nothing in them, and a document
 *     set rendered together (`set_rendition_cases.json`, SOM §11.11).
 *
 * Run with: `node tests/conformance_runner.js`. Exit code 0 == all green.
 */

const fs = require('fs');
const path = require('path');

const { runEmbeddedTier } = require('./embedded_case_runner');
const { runReleaseTier } = require('./release_case_runner');
const { runChangeMarksTier } = require('./change_mark_case_runner');
const { runReleaseFolderTier } = require('./release_folder_case_runner');
const { runRoundEndTier } = require('./round_end_case_runner');
const { runSectionHistoryTier } = require('./section_history_case_runner');
const { runDiffTier } = require('./diff_case_runner');
const { runImpactSetTier } = require('./impact_set_case_runner');
const { runReleaseReportTier } = require('./release_report_case_runner');
const { runChangeSetTier } = require('./change_set_case_runner');
const { runThreeWayMergeTier } = require('./three_way_merge_case_runner');
const { runTakeInTier } = require('./take_in_case_runner');
const { runReplayTier } = require('./replay_case_runner');
const { runSyncCheckTier } = require('./sync_check_case_runner');
const { runDepCheckTier } = require('./dep_check_case_runner');
const { runDepUpdateTier } = require('./dep_update_case_runner');
const { runCandidatesSyncTier } = require('./candidates_sync_case_runner');
const { runConsolidateTier } = require('./consolidate_case_runner');
const { runMajorBaselineTier } = require('./major_baseline_case_runner');
const { runClarificationTier } = require('./clarification_case_runner');
const { runReleaseViewsTier } = require('./release_views_case_runner');
const { runDefectCriteriaTier } = require('./defect_criteria_case_runner');
const { runSectionExtractTier } = require('./section_extract_case_runner');

const _HERE = __dirname;
const _PKG_ROOT = path.dirname(_HERE); // tom_som_javascript_runtime
const _CORPUS = path.normalize(
  path.join(_PKG_ROOT, '..', 'tom_som_conformance', 'corpus'),
);

const {
  CodeSpecsGate,
  DEFAULT_MAX_SNAPSHOT_AGE_MS,
  DocSpecsDocument,
  DocSpecsSchema,
  DocSpecsValidator,
  NotationFindingCode,
  scanNotation,
  DocSpecsViolationRule,
  SomEditability,
  SomList,
  SomPatternError,
  SomTextPattern,
  SomVersionError,
  CodeSpecsAreaCatalog,
  CodeSpecsExtract,
  CodeSpecsExtractError,
  CodeSpecsExtractSet,
  CodeSpecsExtractor,
  CodeSpecsGateEntry,
  CodeSpecsGateGap,
  CodeSpecsGateRecord,
  CodeSpecsGateVerdict,
  CodeSpecsRecordError,
  SpecCreationError,
  SpecDocument,
  SpecDocumentMarkdown,
  SpecEditor,
  SpecModel,
  SpecNodeCreator,
  SpecNodeKind,
  SpecQuery,
  SpecQueryEngine,
  SpecQuestionDraft,
  SpecReviewAnnotationError,
  SpecReviewAnnotations,
  applyInlineMarksText,
  decideAllMarksText,
  markChangeText,
  specCanonicalValues,
  specNormalizeUrlValue,
  specNormalizeValueMarkdown,
  specUrlAutolink,
  buildSomMetaTree,
  checkAddNode,
  checkSomModelVersion,
  somEditabilityFor,
  somWriteStamp,
  staleReviewPaths,
  SpecReflection,
  SpecSectionIdCollision,
  SpecSerializationOrder,
  SpecStateFilter,
  SpecDocumentYaml,
  encodeTwoLetterDate,
  generateListItemSectionId,
  validateDocument,
  validateSpecDocument,
  yamlDecode,
  yamlEncode,
  SpecAnswerRenderOptions,
  extractAnswers,
  renderAnswers,
  SpecReviewMergeError,
  mergeReviews,
  specGenerationUnits,
  specImpactWalk,
  specImpactLevel,
  specImpactDocumentFiles,
  specImpactWalkMarkdown,
  specDefaultUnits,
  K_SPEC_STANDARD_EMITTERS,
  somFormatDouble,
  somFormatInt,
  somFormatNum,
  somParseDouble,
  somParseInt,
  somParseNum,
  somTypedTextReadable,
  somParseBool,
  somParseEnumName,
  somScalarBase,
  somTypedReading,
  SpecPlace,
  SpecPlaceException,
  SpecPlaceFilter,
  SpecPlaceProblem,
  SpecValidationCode,
  specSameAsBindings,
  validateLinks,
  SpecDocumentSet,
  SpecDocumentSetError,
  SpecRenameError,
  syncReport,
  renameId,
  deriveFields,
  prefill,
  SpecPrefillError,
  backfill,
  SpecBackfillError,
  SpecStripOptions,
  SpecStripUsageError,
  SpecReadableHeader,
  SpecReadableSource,
  SpecDocumentStrip,
  stripNotationText,
  stripAnnotationsText,
  SpecStripMerge,
  mergeStrippedValue,
  SpecSetRenditionMember,
  specRenditionAnchors,
  renderSpecDocumentSet,
  deprecatedFieldFindings,
  preambleProseFindings,
} = require(path.join(_PKG_ROOT, 'tom_som_runtime', 'index.js'));
const { YamlFloat, formatYamlFloat } = require(path.join(_PKG_ROOT, 'tom_som_runtime', 'index.js'));
const { parse: yamlParse, YamlSyntaxError } = require(path.join(_PKG_ROOT, 'tom_som_runtime', 'yaml.js'));
const { SpecYamlFormatException } = require(path.join(_PKG_ROOT, 'tom_som_runtime', 'index.js'));

const _MODEL_VERSION = '1.0';

let _passed = 0;
const _failed = [];

function _check(name, condition, detail = '') {
  if (condition) {
    _passed += 1;
  } else {
    _failed.push(`${name}${detail ? ': ' + detail : ''}`);
  }
}

function _read(name) {
  return fs.readFileSync(path.join(_CORPUS, name), 'utf8');
}

function _readJson(name) {
  return JSON.parse(_read(name));
}

function _byteDiff(label, actual, expected) {
  if (actual === expected) {
    return '';
  }
  const aLines = actual.split('\n');
  const eLines = expected.split('\n');
  const max = Math.max(aLines.length, eLines.length);
  for (let idx = 0; idx < max; idx++) {
    const a = idx < aLines.length ? aLines[idx] : '<EOF>';
    const e = idx < eLines.length ? eLines[idx] : '<EOF>';
    if (a !== e) {
      return `${label}: first diff at line ${idx + 1}: got ${JSON.stringify(a)} want ${JSON.stringify(e)}`;
    }
  }
  return `${label}: differ (len got ${actual.length} want ${expected.length})`;
}

function _deepEqual(a, b) {
  if (a === b) {
    return true;
  }
  if (Array.isArray(a) && Array.isArray(b)) {
    if (a.length !== b.length) {
      return false;
    }
    for (let i = 0; i < a.length; i++) {
      if (!_deepEqual(a[i], b[i])) {
        return false;
      }
    }
    return true;
  }
  if (a && b && typeof a === 'object' && typeof b === 'object') {
    const ak = Object.keys(a);
    const bk = Object.keys(b);
    if (ak.length !== bk.length) {
      return false;
    }
    for (const k of ak) {
      if (!Object.prototype.hasOwnProperty.call(b, k)) {
        return false;
      }
      if (!_deepEqual(a[k], b[k])) {
        return false;
      }
    }
    return true;
  }
  return false;
}

function _jsonMismatch(actual, expected) {
  if (_deepEqual(actual, expected)) {
    return '';
  }
  return `got ${JSON.stringify(actual)} want ${JSON.stringify(expected)}`;
}

function _loadModel() {
  return SpecModel.fromJson(_readJson('model.meta.json'));
}

function _documentFromState(state) {
  const doc = new SpecDocument();
  doc.loadJson(state);
  return doc;
}

function testModelMeta(model) {
  const root = model.roots[0];
  _check('model.root.sectionId', root.sectionId === 'DEMO', String(root.sectionId));
  _check('model.root.type', root.type === 'Demo', root.type);
  _check('model.classCount', model.classes.size === 20, String(model.classes.size));
  const demo = model.classNamed('Demo');
  _check('model.Demo.found', demo !== null);
  if (demo !== null) {
    const names = demo.fields.map((f) => f.name);
    _check(
      'model.Demo.fields',
      _deepEqual(names, ['title', 'summary', 'priority', 'count', 'ratio', 'score', 'details', 'items', 'refs', 'cards', 'meta', 'control', 'notes', 'mixed', 'registry', 'deliverables']),
      String(names),
    );
  }
}

/**
 * The generation stamp: the five keys the exporter writes, and the staleness
 * verdict every runtime must reach from the same input.
 *
 * @param {SpecModel} model
 */
function testStamp(model) {
  // The shared model fixture carries the stamp, minus `containerRoot` (it is a
  // single synthetic document with no container class).
  _check(
    'stamp.meta.generatedAt',
    model.generatedAt !== null &&
      Math.trunc(model.generatedAt.getTime() / 1000) === 1784534400,
    String(model.generatedAt),
  );
  _check('stamp.meta.metaSchemaVersion', model.metaSchemaVersion === 1);
  _check('stamp.meta.classCount', model.classCount === model.classes.size);
  _check('stamp.meta.rootCount', model.rootCount === model.roots.length);
  _check('stamp.meta.containerRoot', model.containerRoot === null);

  const table = _readJson('stamp_cases.json');
  _check(
    'stamp.defaultMaxAgeDays',
    table.defaultMaxAgeDays === DEFAULT_MAX_SNAPSHOT_AGE_MS / 86400000,
  );
  for (const kase of table.cases) {
    const name = kase.name;
    const loaded = SpecModel.fromJson(kase.model);
    const want = kase.expect;
    const gotEpoch =
      loaded.generatedAt === null
        ? null
        : Math.trunc(loaded.generatedAt.getTime() / 1000);
    _check(
      `stamp[${name}].generatedAt`,
      gotEpoch === want.generatedAtEpochSeconds,
      `${gotEpoch} != ${want.generatedAtEpochSeconds}`,
    );
    for (const [key, got] of [
      ['metaSchemaVersion', loaded.metaSchemaVersion],
      ['classCount', loaded.classCount],
      ['rootCount', loaded.rootCount],
      ['containerRoot', loaded.containerRoot],
    ]) {
      _check(`stamp[${name}].${key}`, got === want[key], `${got} != ${want[key]}`);
    }
    _check(
      `stamp[${name}].actualClassCount`,
      loaded.classes.size === want.actualClassCount,
    );
    _check(
      `stamp[${name}].actualRootCount`,
      loaded.roots.length === want.actualRootCount,
    );

    const wc = kase.check;
    const check = loaded.checkStamp({
      maxAgeMs: wc.maxAgeDays * 86400000,
      now: new Date(wc.nowEpochSeconds * 1000),
    });
    const ageSeconds = check.ageMs === null ? null : Math.trunc(check.ageMs / 1000);
    _check(
      `stamp[${name}].ageSeconds`,
      ageSeconds === wc.ageSeconds,
      `${ageSeconds} != ${wc.ageSeconds}`,
    );
    for (const [key, got] of [
      ['isAged', check.isAged],
      ['classCountDisagrees', check.classCountDisagrees],
      ['rootCountDisagrees', check.rootCountDisagrees],
      ['countsDisagree', check.countsDisagree],
      ['isStale', check.isStale],
    ]) {
      _check(`stamp[${name}].${key}`, got === wc[key], `${got} != ${wc[key]}`);
    }
    _check(
      `stamp[${name}].warnings`,
      _deepEqual(check.warnings, wc.warnings),
      `${JSON.stringify(check.warnings)} != ${JSON.stringify(wc.warnings)}`,
    );
  }
}

/**
 * The SOM §4.2/§21 version contract: the classification and the refusal.
 *
 * Both halves matter. `somEditabilityFor` is the single definition of the rules
 * and `checkSomModelVersion` throws from it, so a port that classifies
 * differently also throws differently — and a port that classifies right but
 * throws out of the *classifier* has broken the one promise §21 makes about it.
 *
 * The corpus spells each outcome as the Dart constant name; JavaScript's
 * `SomEditability` values happen to use the same camelCase spelling, so the
 * token is compared directly.
 */
function testEditability() {
  for (const kase of _readJson('editability_cases.json').cases) {
    const name = kase.name;
    const got = somEditabilityFor(kase.generated, kase.documentVersion);
    _check(
      `editability[${name}].classification`,
      got === SomEditability[kase.editability],
      `${got} != ${kase.editability}`,
    );

    let raised = null;
    try {
      checkSomModelVersion(kase.generated, kase.documentVersion);
    } catch (e) {
      if (!(e instanceof SomVersionError)) throw e;
      raised = e.message;
    }
    _check(
      `editability[${name}].rejects`,
      (raised !== null) === kase.rejects,
      `raised=${JSON.stringify(raised)}`,
    );
    _check(
      `editability[${name}].message`,
      raised === kase.message,
      `${JSON.stringify(raised)} != ${JSON.stringify(kase.message)}`,
    );
    const stamp = somWriteStamp(kase.generated, kase.documentVersion);
    _check(
      `editability[${name}].writeStamp`,
      stamp === kase.writeStamp,
      `${JSON.stringify(stamp)} != ${JSON.stringify(kase.writeStamp)}`,
    );
    const kept = somWriteStamp(kase.generated, kase.documentVersion, true);
    _check(
      `editability[${name}].keepWriteStamp`,
      kept === kase.keepWriteStamp,
      `${JSON.stringify(kept)} != ${JSON.stringify(kase.keepWriteStamp)}`,
    );
  }
}

function testStateRoundTrip() {
  const state = _readJson('state.json');
  const doc = _documentFromState(state);
  _check('state.toJson', _deepEqual(doc.toJson(), state), _jsonMismatch(doc.toJson(), state));
}

function testYamlEncode(tree) {
  const doc = _documentFromState(_readJson('state.json'));
  const expected = _read('expected.tomspecs.yaml');
  const actual = yamlEncode(doc, tree, _MODEL_VERSION);
  _check('yaml.encode', actual === expected, _byteDiff('yaml.encode', actual, expected));
}

/**
 * `yaml_reader_cases.json` (tom_specs yamlstrict1): the YAML reader reads every
 * line of a text or refuses the text. A `parse` case runs the runtime's YAML
 * reader on `text`, a `decode` case the document decoder with the runtime's
 * tree of the corpus model, rooted at the case's `rootType`. `expect.refused`:
 * only the YAML syntax error or the decoder's format error counts, never a
 * value; `expect.value`: the value read, compared as JSON. The line a refusal
 * names is pinned by `tests/yaml.test.js`.
 */
function testYamlReaderCases(model) {
  const table = _readJson('yaml_reader_cases.json');
  for (const c of table.cases) {
    const name = `yaml reader: ${c.name}`;
    let read;
    if (c.kind === 'parse') {
      read = () => yamlParse(c.text);
    } else if (c.kind === 'decode') {
      const caseTree = buildSomMetaTree(model, c.rootType);
      read = () => yamlDecode(c.text, caseTree).document.toJson();
    } else {
      _check(name, false, `unknown kind ${c.kind}`);
      continue;
    }
    if (c.expect.refused === true) {
      let outcome;
      try {
        outcome = `a value ${JSON.stringify(read())}`;
      } catch (e) {
        outcome = e instanceof YamlSyntaxError || e instanceof SpecYamlFormatException ? '' : `another error ${e && e.name}: ${e && e.message}`;
      }
      _check(name, outcome === '', outcome);
    } else {
      let actual;
      try {
        actual = JSON.parse(JSON.stringify(read()));
      } catch (e) {
        _check(name, false, `threw ${e && e.name}: ${e && e.message}`);
        continue;
      }
      _check(name, _deepEqual(actual, c.expect.value), _jsonMismatch(actual, c.expect.value));
    }
  }
}

function testYamlDecodeRoundTrip(tree) {
  const expected = _read('expected.tomspecs.yaml');
  const contents = yamlDecode(expected, tree);
  _check('yaml.decode.stamp', contents.modelVersion === _MODEL_VERSION, String(contents.modelVersion));
  _check(
    'yaml.decode.memory',
    _deepEqual(contents.document.toJson(), _readJson('state.json')),
    _jsonMismatch(contents.document.toJson(), _readJson('state.json')),
  );
  const actual = yamlEncode(contents.document, tree, contents.modelVersion || _MODEL_VERSION);
  _check('yaml.decode.reencode', actual === expected, _byteDiff('yaml.decode.reencode', actual, expected));
}

// The layout this runtime emits: `tables` (SOM §11.4, §11.5). Its export
// golden is `expected.tables.md`; `expected.tomspecs.md`, the `Field:`-line
// layout, is parsed only.
const EMITTED_LAYOUT = 'tables';
const EXPORT_GOLDEN = `expected.${EMITTED_LAYOUT}.md`;

function testMarkdownExport(model) {
  const doc = _documentFromState(_readJson('state.json'));
  const expected = _read(EXPORT_GOLDEN);
  const actual = new SpecDocumentMarkdown(model, doc).exportRoot(model.roots[0]);
  _check('md.export', actual === expected, _byteDiff('md.export', actual, expected));
}

function testMarkdownRoundTrip(model) {
  const golden = _read(EXPORT_GOLDEN);
  const doc = _documentFromState(_readJson('state.json'));
  const parsed = new SpecDocumentMarkdown(model, doc).parse(golden);
  _check(
    'md.parse.clean',
    parsed.rejections.length === 0,
    parsed.rejections.map((r) => String(r)).join('; '),
  );
  const reDoc = new SpecDocument();
  reDoc.loadJson({
    content: parsed.content,
    forms: parsed.forms,
    lists: parsed.lists,
    headlines: parsed.headlines,
    codeSpecs: parsed.codeSpecs,
    units: parsed.units,
  });
  _check(
    'md.parse.storedId',
    reDoc.itemSectionId('DEMO/REF-LST-1') === 'REF-SPEC',
    String(reDoc.itemSectionId('DEMO/REF-LST-1')),
  );
  _check(
    'md.parse.headline',
    reDoc.headline('DEMO/REF-LST-1') === 'Reference to the Spec',
    String(reDoc.headline('DEMO/REF-LST-1')),
  );
  const actual = new SpecDocumentMarkdown(model, reDoc).exportRoot(model.roots[0]);
  _check('md.parse.reexport', actual === golden, _byteDiff('md.parse.reexport', actual, golden));
}

// Markdown/YAML convergence: parsing either golden (`expected.tables.md`, the
// reading view's tables, and `expected.tomspecs.md`, the `Field:` lines) and
// applying it must reproduce `state.json` (the YAML-route memory) exactly,
// proving both formats converge on one in-memory document (SOM §8).
function testMarkdownMemoryLanding(model) {
  const canonical = _readJson('state.json');
  for (const [label, file] of [
    ['tables', 'expected.tables.md'],
    ['fields', 'expected.tomspecs.md'],
  ]) {
    const imported = SpecDocument.fromMarkdown(_read(file), model);
    _check(
      `md.land.${label}.clean`,
      imported.rejections.length === 0,
      imported.rejections.map((r) => String(r)).join('; '),
    );
    const landed = imported.document;
    _check(
      `md.land.${label}.memory`,
      _deepEqual(landed.toJson(), canonical),
      _jsonMismatch(landed.toJson(), canonical),
    );
  }
}

// One `markdown_apply_cases.json` case, run like Dart's `_runMarkdownApplyCase`:
// `fromMarkdown` loads into a fresh document; `apply` parses against `base` and
// applies as a full overwrite, `refused` when the apply throws.
function _runMarkdownApplyCase(model, c, schema = null) {
  if (c.op === 'fromMarkdown') {
    const imported = SpecDocument.fromMarkdown(c.markdown, model);
    return {
      refused: false,
      rejectionCount: imported.rejections.length,
      document: imported.document.toJson(),
    };
  }
  const document = _documentFromState(c.base);
  const parsed = new SpecDocumentMarkdown(model, document).parse(c.markdown);
  let refused = false;
  try {
    document.applyMarkdownResult(parsed, c.allowRejections === true);
  } catch (_) {
    refused = true;
  }
  const got = {
    refused,
    rejectionCount: parsed.rejections.length,
    document: document.toJson(),
  };
  // 04a_rdv4: the validator reports every kept block as `rejectedBlock`
  // (DocSpecs RN-11), with the document path it stands in.
  if (c.readingView === true) {
    got.rejectedBlocks = validateSpecDocument(
      model,
      document,
      DocSpecsSchema.fromYamlText(schema),
      'Demo',
    )
      .filter((v) => v.rule === DocSpecsViolationRule.REJECTED_BLOCK)
      .map((v) => ({ line: v.line, path: v.path }));
  }
  return got;
}

// SOM §11.7 apply: `fromMarkdown` and `applyMarkdownResult` — full overwrite
// of the covered roots, other roots kept, rejections refused unless allowed.
function testMarkdownApply(model) {
  const table = _readJson('markdown_apply_cases.json');
  for (const c of table.cases) {
    const got = _runMarkdownApplyCase(model, c, table.schema ?? null);
    _check(`mdApply[${c.name}]`, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
  }
}

// One `assembly_cases.json` case, run like Dart's `_runAssemblyCase`: each
// fragment state loads into a fresh document, the fragments assemble in the
// given order, and the result is reported as plain data.
function _runAssemblyCase(c) {
  const fragments = new Map();
  for (const [name, state] of c.fragments) {
    fragments.set(name, _documentFromState(state));
  }
  const result = SpecDocument.assemble(fragments);
  return {
    ok: result.ok,
    document: result.document ? result.document.toJson() : null,
    overlaps: result.overlaps.map((o) => ({
      store: o.store,
      path: o.path,
      field: o.field,
      fragments: o.fragments.slice(),
      message: o.message,
    })),
  };
}

// Assembling one document from fragments: disjoint fragments merge (forms
// field by field), and any place two fragments both write is refused with
// every overlap reported in store order, then path order.
function testAssembly() {
  for (const c of _readJson('assembly_cases.json').cases) {
    const got = _runAssemblyCase(c);
    _check(`assembly[${c.name}]`, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
  }
}

// Extracting the answers for a step folder (SOM §11.9.7), run like Dart's
// `_runAnswerCase`: the extracts compared structurally, the markdown byte for
// byte.
function _runAnswerCase(model, c) {
  const extracts = c.documents.map((d) =>
    extractAnswers(model, _documentFromState(JSON.parse(JSON.stringify(d.state))), {
      label: d.label,
      path: c.path ?? null,
    }),
  );
  return {
    extracts: extracts.map((x) => x.toJson()),
    markdown: renderAnswers(
      extracts,
      new SpecAnswerRenderOptions({
        includeOpen: c.includeOpen ?? false,
        includeMarks: c.includeMarks ?? false,
        includeCommentThreads: c.includeCommentThreads ?? false,
        title: c.title ?? 'Answers',
      }),
    ),
  };
}

function testAnswers(model) {
  for (const c of _readJson('answer_cases.json').cases) {
    const name = `answers[${c.name}]`;
    try {
      const got = _runAnswerCase(model, c);
      const want = c.expect;
      _check(
        `${name}.extracts`,
        _deepEqual(got.extracts, want.extracts),
        _jsonMismatch(got.extracts, want.extracts),
      );
      _check(
        `${name}.markdown`,
        got.markdown === want.markdown,
        _byteDiff(name, got.markdown, want.markdown),
      );
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
}

function _mapToObject(m) {
  const out = {};
  for (const [k, v] of m) out[k] = v;
  return out;
}

// One `annotation_cases.json` case, run like Dart's `_runAnnotationCase`:
// every op runs in order on one document loaded from `state`; an op that
// raises the annotation error answers `{error: true}` and changes nothing.
// `team` renders the results in the extended form `team_annotation_cases.json`
// pins (SOM §11.9.8).
// The change time every annotation write records in the conformance cases
// (SOM §11.9.10) unless a case names its own `now`.
const _CORPUS_NOW = '2026-11-07T14:05+01:00';

function _runAnnotationCase(model, tree, c, team = false) {
  const doc = _documentFromState(JSON.parse(JSON.stringify(c.state)));
  // A fixed clock, so a write's change time (SOM §11.9.10) is the same in
  // every runtime: the case's `now`, else the corpus default.
  const now = c.now ?? _CORPUS_NOW;
  const api = new SpecReviewAnnotations(doc, {
    qualifier: c.qualifier ?? null,
    clock: () => now,
  });
  const results = [];
  for (const op of c.ops) {
    try {
      results.push(_runAnnotationOp(model, tree, doc, api, op, { team }));
    } catch (e) {
      if (!(e instanceof SpecReviewAnnotationError)) throw e;
      results.push({ error: true });
    }
  }
  return { results, state: doc.toJson() };
}

function _runAnnotationOp(model, tree, doc, api, op, json = { team: false }) {
  switch (op.op) {
    case 'list':
      return api.list().map((a) => a.toJson(json));
    case 'counts':
      return api.counts().toJson(json);
    case 'nextId':
      return api.nextCommentId({ floor: op.floor ?? 0 });
    case 'assignIds':
      return api.assignCommentIds({ floor: op.floor ?? 0 });
    case 'insertComment':
      return api.insertComment({
        path: op.path,
        field: op.field ?? null,
        afterParagraph: op.afterParagraph,
        text: op.text,
        author: op.author ?? null,
        id: op.id ?? null,
        at: op.at ?? null,
      });
    case 'insertQuestion':
      api.insertQuestion({
        path: op.path,
        field: op.field ?? null,
        afterParagraph: op.afterParagraph,
        question: SpecQuestionDraft.fromJson(op.question),
        at: op.at ?? null,
      });
      return null;
    case 'insertQuestionAfterComment':
      api.insertQuestionAfterComment(op.commentId, SpecQuestionDraft.fromJson(op.question), {
        at: op.at ?? null,
      });
      return null;
    case 'setAnswer':
      api.setAnswer(op.id, op.answer, { author: op.author ?? null, at: op.at ?? null });
      return null;
    case 'editComment':
      api.editComment(op.id, op.text, { at: op.at ?? null });
      return null;
    case 'resolve':
      api.resolve(op.id);
      return null;
    case 'applyMark':
      api.applyMark({
        path: op.path,
        field: op.field ?? null,
        index: op.index,
        accept: op.accept ?? true,
      });
      return null;
    case 'strip':
      return api.stripped().toJson();
    case 'revision':
      return api.revision();
    case 'paragraphs':
      return api
        .paragraphs({ path: op.path, field: op.field ?? null })
        .map((p) => p.toJson());
    case 'listMarks':
      return api.listMarks({ path: op.path ?? null }).map((m) => m.toJson(json));
    case 'decideMarks':
      return api
        .decideMarks(op.decisions, {
          revision: op.revision === '@current' ? api.revision() : op.revision,
        })
        .toJson(json);
    case 'acceptAll':
      return api.acceptAllMarks({ path: op.path ?? null }).toJson(json);
    case 'rejectAll':
      return api.rejectAllMarks({ path: op.path ?? null }).toJson(json);
    case 'removeAll':
      return api.removeAllAnnotations().toJson(json);
    case 'commentChange':
      return api.commentChange(op.id, op.text, {
        author: op.author ?? null,
        revision: op.revision === '@current' ? api.revision() : (op.revision ?? null),
        at: op.at ?? null,
      });
    case 'editMarkComment':
      api.editMarkComment(op.id, op.text, {
        revision: op.revision === '@current' ? api.revision() : (op.revision ?? null),
        at: op.at ?? null,
      });
      return null;
    case 'setMarked':
      return api
        .setMarked({
          path: op.path,
          field: op.field ?? null,
          text: op.text,
          author: op.author ?? null,
          at: op.at ?? null,
        })
        .toJson();
    case 'markAgainst':
      return api
        .markAgainst({
          path: op.path,
          field: op.field ?? null,
          earlier: op.earlier,
          author: op.author ?? null,
          at: op.at ?? null,
        })
        .toJson();
    case 'roundTrip': {
      const current = JSON.stringify(doc.toJson());
      const fromYaml = yamlDecode(yamlEncode(doc, tree, _MODEL_VERSION), tree).document;
      const md = new SpecDocumentMarkdown(model, doc).exportRoot(model.roots[0]);
      const fromMd = SpecDocument.fromMarkdown(md, model);
      return {
        yaml: JSON.stringify(fromYaml.toJson()) === current,
        markdown:
          fromMd.rejections.length === 0 &&
          JSON.stringify(fromMd.document.toJson()) === current,
      };
    }
    // The instance tier's findings as `{path, code}`: a marked typed value
    // is read as its old value (SOM §11.9.3).
    case 'validate':
      return validateDocument(model, doc).map((e) => ({ path: e.path, code: e.code }));
    // The typed reading of one value, as the typed accessors read it.
    case 'typedRead':
      return _typedRead(model, doc, op);
    default:
      throw new Error(`unknown annotation op ${op.op}`);
  }
}

// The typed reading of the value at `path` / `field`: an enum by its name,
// `int`, `double`, `num` and `bool` as numbers and booleans, null when the
// text reads as nothing — with any inline mark rejected (its old value).
function _typedRead(model, doc, op) {
  const p = op.path;
  const field = op.field ?? null;
  const res = new SpecReflection(model).resolve(p);
  const spec =
    field === null || res === null || res.field === null
      ? null
      : (res.field.formFields.find((f) => f.name === field) ?? null);
  const raw = field === null ? doc.content(p) : doc.formField(p, field);
  const type = somScalarBase(spec !== null ? spec.type : (res?.field?.type ?? null));
  const values =
    spec !== null ? spec.enumValues : (res?.field?.enumValues ?? []);
  if (values.length > 0) return somParseEnumName(raw, values);
  switch (type) {
    case 'int':
      return somParseInt(raw);
    case 'double':
      return somParseDouble(raw);
    case 'num':
      return somParseNum(raw);
    case 'bool':
      return somParseBool(raw);
    default:
      return somTypedReading(raw) ?? null;
  }
}

// Review annotations (SOM §11.9): the results of every op and the final state.
function testAnnotations(model, tree) {
  for (const c of _readJson('annotation_cases.json').cases) {
    const name = `annotation[${c.name}]`;
    try {
      const got = _runAnnotationCase(model, tree, c);
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
}

// Team-review annotations (SOM §11.9.8): the scripted cases run like
// `annotation_cases.json` with the results in their extended form; the
// `validationCases` run like `validation_cases.json` over the corpus model.
function testTeamAnnotations(model, tree) {
  const table = _readJson('team_annotation_cases.json');
  for (const c of table.cases) {
    const name = `teamAnnotation[${c.name}]`;
    try {
      const got = _runAnnotationCase(model, tree, c, true);
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
  for (const c of table.validationCases) {
    const got = validateDocument(model, _documentFromState(c.state)).map((e) => [e.path, e.code]);
    const want = c.errors.map((e) => [e.path, e.code]);
    _check(
      `teamValidate[${c.name}]`,
      _deepEqual(got, want),
      `${JSON.stringify(got)} != ${JSON.stringify(want)}`,
    );
  }
}

// The real model, for the review-merge cases written against it.
function _loadSomModel() {
  const meta = path.join(_PKG_ROOT, '..', 'tom_som_dart_v0', 'meta', 'spec_model.meta.json');
  return SpecModel.fromJson(JSON.parse(fs.readFileSync(meta, 'utf8')));
}

// One `review_merge_cases.json` case: the merged document (its state, or the
// Markdown text) and the report; a refused merge answers `{error: true}`.
function _runReviewMergeCase(models, c) {
  const options = { ...c.options, model: c.model === null ? undefined : models[c.model] };
  try {
    if (c.format === 'markdown') {
      const r = mergeReviews(c.base, c.copies, options);
      return { merged: r.merged, report: r.report.toJson() };
    }
    const copies = c.copies.map((x) => ({
      ...x,
      document: _documentFromState(JSON.parse(JSON.stringify(x.document))),
    }));
    const r = mergeReviews(_documentFromState(JSON.parse(JSON.stringify(c.base))), copies, options);
    return { merged: r.merged.toJson(), report: r.report.toJson() };
  } catch (e) {
    if (!(e instanceof SpecReviewMergeError)) throw e;
    return { error: true };
  }
}

// Merging reviewed copies (SOM §11.9.9), SOM documents and plain Markdown.
function testReviewMerge(model) {
  const models = { demo: model, som: _loadSomModel() };
  for (const c of _readJson('review_merge_cases.json').cases) {
    const name = `reviewMerge[${c.name}]`;
    try {
      const got = _runReviewMergeCase(models, c);
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
}

// Accepting and rejecting inline marks (SOM §11.9.3): the text table pins
// `applyInlineMarksText`, the scripted cases run like `annotation_cases.json`.
function testInlineMarks(model, tree) {
  const table = _readJson('inline_mark_cases.json');
  for (const c of table.textCases) {
    const name = `inlineMarkText[${c.name}]`;
    const acc = applyInlineMarksText(c.text, { accept: true });
    const rej = applyInlineMarksText(c.text, { accept: false });
    _check(
      name,
      acc === c.accept && rej === c.reject,
      `accept ${JSON.stringify(acc)} vs ${JSON.stringify(c.accept)}; ` +
        `reject ${JSON.stringify(rej)} vs ${JSON.stringify(c.reject)}`,
    );
  }
  // Change comments (SOM §11.9.3): accept all / reject all on the text, and
  // the text once every annotation is gone.
  for (const c of table.changeCommentTextCases) {
    const name = `changeCommentText[${c.name}]`;
    const acc = decideAllMarksText(c.text, { accept: true });
    const rej = decideAllMarksText(c.text, { accept: false });
    const rem = applyInlineMarksText(c.text, { accept: true });
    _check(
      name,
      acc === c.accept && rej === c.reject && rem === c.removed,
      `accept ${JSON.stringify(acc)} vs ${JSON.stringify(c.accept)}; ` +
        `reject ${JSON.stringify(rej)} vs ${JSON.stringify(c.reject)}; ` +
        `removed ${JSON.stringify(rem)} vs ${JSON.stringify(c.removed)}`,
    );
  }
  // Typed values and headlines under review (SOM §11.9.3).
  for (const c of table.typedCases) {
    const name = `typedInlineMark[${c.name}]`;
    try {
      const got = _runAnnotationCase(model, tree, c);
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
  for (const c of table.cases) {
    const name = `inlineMark[${c.name}]`;
    try {
      const got = _runAnnotationCase(model, tree, c);
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
}

// A value of white space alone reads as empty (SOM §11.9.3): a mark alone on
// its line is a whole line, so that side of an exact change comes back empty.
function _readBlank(v) {
  return v.trim().length === 0 ? '' : v;
}

// Writing changes as marks (SOM §11.9.3): the text table pins
// `markChangeText`, the scripted cases run like `annotation_cases.json` with
// the `setMarked` / `markAgainst` ops.
// The canonical form of value Markdown (SOM §11.3): each case normalizes to
// its `expect`, and `expect` is a fixed point; a document rendered and read
// back stages its Markdown values in their canonical form, a stored `[ID]`
// written as a link and read back, and an edit of the rendition that changes
// only the form stages the same values.
function testValueMarkdown(model) {
  const table = _readJson('value_markdown_cases.json');
  for (const c of table.renditionCases) {
    const name = `valueMarkdownRendition[${c.name}]`;
    try {
      const doc = new SpecDocument();
      doc.loadJson(JSON.parse(JSON.stringify(c.state)));
      const codec = new SpecDocumentMarkdown(model, doc);
      let rendition = codec.exportRoot(model.roots[0]);
      const sorted = (o) => Object.fromEntries(Object.keys(o).sort().map((k) => [k, o[k]]));
      const staged = (text) => {
        const r = codec.parse(text);
        const forms = {};
        for (const k of Object.keys(r.forms).sort()) forms[k] = sorted(r.forms[k]);
        return { content: sorted(r.content), forms, rejections: r.rejections.length };
      };
      const read = staged(rendition);
      for (const [from, to] of c.edits) {
        rendition = rendition.replace(from, () => to);
      }
      const got = {
        rendition: codec.exportRoot(model.roots[0]),
        staged: read,
        editedStagesTheSame: JSON.stringify(staged(rendition)) === JSON.stringify(read),
      };
      _check(
        name,
        _deepEqual(got, c.expect) && JSON.stringify(got) === JSON.stringify(c.expect),
        `got ${JSON.stringify(got)} vs ${JSON.stringify(c.expect)}`,
      );
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
  // A `url` field's value (SOM §11.3, §11.4): read into its stored form,
  // written as an autolink, the rendered form read back as the stored one,
  // the stored form a fixed point.
  for (const c of table.urlCases) {
    const stored = specNormalizeUrlValue(c.value);
    const rendered = specUrlAutolink(c.stored);
    _check(
      `urlValue[${JSON.stringify(c.value)}]`,
      stored === c.stored &&
        rendered === c.rendered &&
        specNormalizeUrlValue(c.rendered) === c.stored &&
        specNormalizeUrlValue(c.stored) === c.stored,
      `stored ${JSON.stringify(stored)} vs ${JSON.stringify(c.stored)}; rendered ${JSON.stringify(rendered)} vs ${JSON.stringify(c.rendered)}`,
    );
  }
  for (const c of table.cases) {
    const got = specNormalizeValueMarkdown(c.input);
    const again = specNormalizeValueMarkdown(c.expect);
    _check(
      `valueMarkdown[${c.name}]`,
      got === c.expect && again === c.expect && (c.expect === c.input) === c.unchanged,
      `got ${JSON.stringify(got)} vs ${JSON.stringify(c.expect)}; again ${JSON.stringify(again)}`,
    );
  }
}

function testChangeMarks(model, tree) {
  const table = _readJson('change_mark_cases.json');
  for (const c of table.textCases) {
    const name = `changeMarkText[${c.name}]`;
    try {
      const r = markChangeText(c.old, c.new);
      const acc = applyInlineMarksText(r.text, { accept: true });
      const rej = applyInlineMarksText(r.text, { accept: false });
      _check(
        name,
        r.text === c.marked &&
          r.exact === c.exact &&
          acc === c.accept &&
          rej === c.reject &&
          (!r.exact ||
            (_readBlank(c.accept) === _readBlank(c.new) &&
              _readBlank(c.reject) === _readBlank(c.old))),
        `marked ${JSON.stringify(r.text)} vs ${JSON.stringify(c.marked)}; ` +
          `exact ${r.exact} vs ${c.exact}; ` +
          `accept ${JSON.stringify(acc)} vs ${JSON.stringify(c.accept)}; ` +
          `reject ${JSON.stringify(rej)} vs ${JSON.stringify(c.reject)}`,
      );
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
  // A stretch of a line, the line's text around it: marked inline and
  // checked in its line, never with whole-line marks (SOM §11.9.3).
  for (const c of table.stretchCases) {
    const name = `changeStretch[${c.name}]`;
    try {
      const r = markChangeText(c.old, c.new, { before: c.before, after: c.after });
      const line = `${c.before}${r.text}${c.after}`;
      const acc = applyInlineMarksText(line, { accept: true });
      const rej = applyInlineMarksText(line, { accept: false });
      _check(
        name,
        r.text === c.marked &&
          r.exact === c.exact &&
          acc === c.acceptLine &&
          rej === c.rejectLine &&
          (!r.exact ||
            (c.acceptLine ===
              applyInlineMarksText(`${c.before}${c.new}${c.after}`, { accept: true }) &&
              c.rejectLine ===
                applyInlineMarksText(`${c.before}${c.old}${c.after}`, { accept: false }))),
        `marked ${JSON.stringify(r.text)} vs ${JSON.stringify(c.marked)}; ` +
          `exact ${r.exact} vs ${c.exact}; ` +
          `accept ${JSON.stringify(acc)} vs ${JSON.stringify(c.acceptLine)}; ` +
          `reject ${JSON.stringify(rej)} vs ${JSON.stringify(c.rejectLine)}`,
      );
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
  // Typed values and headlines written as marks (SOM §11.9.3).
  for (const c of table.typedCases) {
    const name = `typedChangeMark[${c.name}]`;
    try {
      const got = _runAnnotationCase(model, tree, c);
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
  for (const c of table.cases) {
    const name = `changeMark[${c.name}]`;
    try {
      const got = _runAnnotationCase(model, tree, c);
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
}

// One `list_move_cases.json` case, run like Dart's `_runListMoveCase`: the
// state loads, the move runs, and the result (or the refusal's error word) is
// reported as plain data.
function _runListMoveCase(model, c) {
  const doc = _documentFromState(c.state);
  const move = c.move;
  try {
    const result = doc.moveListItem(
      model,
      move.itemPath,
      move.toIndex,
      move.toList === undefined ? null : move.toList,
    );
    return {
      ok: true,
      path: result.path,
      renamed: _mapToObject(result.renamed),
      pinnedIds: _mapToObject(result.pinnedIds),
      document: doc.toJson(),
    };
  } catch (e) {
    if (e instanceof SpecSectionIdCollision) return { ok: false, error: 'collision' };
    if (e instanceof RangeError) return { ok: false, error: 'range' };
    return { ok: false, error: 'argument' };
  }
}

// Moving a list item (vsctsa44): a path is a position, the section id is the
// identity — renumbering, values travelling with their item, anonymous ids
// pinned, the refusals; and the `review:` pass re-keyed by the move's result.
function testListMove(model) {
  const table = _readJson('list_move_cases.json');
  for (const c of table.cases) {
    const got = _runListMoveCase(model, c);
    _check(`listMove[${c.name}]`, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
  }
  for (const c of table.reviewCases) {
    const got = SpecDocumentYaml.rekeyReview(c.review, c.renamed);
    _check(`listMove.review[${c.name}]`, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
  }
}

// One `yaml_review_cases.json` case, run like Dart's `_runYamlReviewCase`:
// `roundTrip` re-encodes the decoded document with its decoded review pass;
// `stale` removes the named list items, then asks which review entries no
// longer resolve.
// The impact walk of the change mode (`impact_walk_cases.json`): every root
// and section with its chain, class, fill state and routing, the project's
// level, the current document files of a listing, and the Markdown table.
function testImpactWalk() {
  const table = _readJson('impact_walk_cases.json');
  for (const c of table.cases) {
    const model = SpecModel.fromJson(typeof c.model === 'string' ? _readJson(c.model) : c.model);
    const documents = new Map();
    for (const [type, state] of Object.entries(c.documents)) {
      documents.set(type, _documentFromState(typeof state === 'string' ? _readJson(state) : state));
    }
    const walk = specImpactWalk(model, documents);
    const level = specImpactLevel(model, walk, c.listing, c.tests, c.code);
    const got = {
      walk: walk.map((w) => w.toJson()),
      level: level.toJson(),
      documentFiles: specImpactDocumentFiles(c.listing),
      markdown: specImpactWalkMarkdown(walk, level),
    };
    for (const key of ['walk', 'level', 'documentFiles', 'markdown']) {
      _check(`impactWalk[${c.name}].${key}`, _deepEqual(got[key], c.expect[key]), _jsonMismatch(got[key], c.expect[key]));
    }
  }
}

// The generation-unit register (SOM §11.2), `generation_unit_cases.json`: the
// standard emitters, then per case the units the document declares, each
// unit's mapping per area, the default units per area and the stored section
// unit overrides.
function testGenerationUnits(model) {
  const table = _readJson('generation_unit_cases.json');
  _check(
    'generationUnits.standardEmitters',
    _deepEqual([...K_SPEC_STANDARD_EMITTERS], table.standardEmitters),
    _jsonMismatch([...K_SPEC_STANDARD_EMITTERS], table.standardEmitters),
  );
  for (const c of table.cases) {
    const doc = _documentFromState(c.state);
    const units = specGenerationUnits(model, doc);
    const mappingFor = {};
    for (const u of units) {
      mappingFor[u.unitId] = {};
      for (const a of table.areas) mappingFor[u.unitId][a] = u.mappingFor(a);
    }
    const defaultUnits = {};
    for (const a of table.areas) defaultUnits[a] = specDefaultUnits(units, a);
    const sectionUnits = {};
    for (const p of c.sections) {
      const v = doc.units(p);
      sectionUnits[p] = v === undefined ? null : v;
    }
    const got = {
      units: units.map((u) => ({
        unitId: u.unitId,
        kind: u.kind,
        path: u.path,
        mappings: u.mappings.map((m) => ({ area: m.area, mapping: m.mapping })),
        emitters: [...u.emitters],
      })),
      mappingFor,
      defaultUnits,
      sectionUnits,
    };
    _check(`generationUnits[${c.name}]`, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
  }
}

// One `review_form_cases.json` case, run like Dart's `_runReviewFormCase`:
// the ops run once on the document read from the YAML form of `state` and
// once on the document read from its Markdown rendition; `sameAsMarkdown`
// says the two gave the same results and renditions equal byte for byte. A
// team-round case merges copies built in either form.
function _runReviewFormCase(model, tree, c) {
  const root = model.roots[0];
  const stateDoc = () => _documentFromState(JSON.parse(JSON.stringify(c.state)));
  const yamlOf = (d) => yamlEncode(d, tree, _MODEL_VERSION);
  const renditionOf = (d) => new SpecDocumentMarkdown(model, d).exportRoot(root);
  const fromYaml = (d) => yamlDecode(yamlOf(d), tree).document;
  const fromRendition = (d) => {
    const r = SpecDocument.fromMarkdown(renditionOf(d), model);
    if (r.rejections.length > 0) throw new Error('the fixture does not read back from its rendition');
    return r.document;
  };
  const apply = (d, ops) => {
    const api = new SpecReviewAnnotations(d, { qualifier: null, clock: () => _CORPUS_NOW });
    const out = [];
    for (const op of ops) {
      if (op.op === 'setContent') {
        d.setContent(op.path, op.text);
        out.push(null);
        continue;
      }
      if (op.op === 'setFormField') {
        d.setFormField(op.path, op.field, op.text);
        out.push(null);
        continue;
      }
      try {
        const r = _runAnnotationOp(model, tree, d, api, op, { team: false });
        out.push(r === undefined ? null : JSON.parse(JSON.stringify(r)));
      } catch (e) {
        if (!(e instanceof SpecReviewAnnotationError)) throw e;
        out.push({ error: true });
      }
    }
    return out;
  };
  if (c.copies === undefined) {
    const y = fromYaml(stateDoc());
    const m = fromRendition(stateDoc());
    const ry = apply(y, c.ops);
    const rm = apply(m, c.ops);
    const rendition = renditionOf(fromYaml(y));
    return {
      results: ry,
      yaml: yamlOf(y),
      rendition,
      sameAsMarkdown: JSON.stringify(ry) === JSON.stringify(rm) && rendition === renditionOf(m),
    };
  }
  const options = { team: c.team, date: '2026-11-07', author: 'alice', model };
  const merge = (read) => {
    const base = read(stateDoc());
    const copies = c.copies.map((x) => {
      const d = read(stateDoc());
      apply(d, x.ops);
      // A returned copy arrives as a file in its own form.
      return { memberId: x.memberId, displayName: x.displayName, role: x.role, document: read(d) };
    });
    const r = mergeReviews(base, copies, options);
    return { rendition: renditionOf(r.merged), yaml: yamlOf(r.merged), report: r.report.toJson() };
  };
  const y = merge(fromYaml);
  const m = merge(fromRendition);
  return {
    yaml: y.yaml,
    rendition: y.rendition,
    report: y.report,
    sameAsMarkdown:
      y.rendition === m.rendition && JSON.stringify(y.report) === JSON.stringify(m.report),
  };
}

// Review annotations in the YAML form behave as in the Markdown rendition
// (SOM §11.9, §12): `review_form_cases.json`.
function testReviewForm(model, tree) {
  for (const c of _readJson('review_form_cases.json').cases) {
    const name = `reviewForm[${c.name}]`;
    try {
      const got = JSON.parse(JSON.stringify(_runReviewFormCase(model, tree, c)));
      _check(`${name} sameAsMarkdown`, got.sameAsMarkdown === true, 'the YAML and Markdown forms differ');
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
}

// The typed reading of a review value in the corpus's tagged form: a map as
// [key, value] pairs sorted by key, a list in order, an int as its decimal
// text, a float as formatYamlFloat writes it, a string as itself.
function _typedReview(v) {
  if (v === null || v === undefined) return { type: 'null' };
  if (typeof v === 'boolean') return { type: 'bool', value: v };
  if (typeof v === 'bigint') return { type: 'int', value: v.toString() };
  if (v instanceof YamlFloat) return { type: 'float', value: formatYamlFloat(v.value) };
  if (typeof v === 'number') {
    return Number.isInteger(v)
      ? { type: 'int', value: String(v) }
      : { type: 'float', value: formatYamlFloat(v) };
  }
  if (typeof v === 'string') return { type: 'string', value: v };
  if (Array.isArray(v)) return { type: 'list', value: v.map(_typedReview) };
  const keys = Object.keys(v).sort();
  return { type: 'map', value: keys.map((k) => [k, _typedReview(v[k])]) };
}

function _runYamlReviewCase(model, tree, c) {
  const contents = yamlDecode(c.yaml, tree);
  if (c.op === 'typedReview') {
    return _typedReview(contents.review);
  }
  if (c.op === 'roundTrip') {
    return yamlEncode(contents.document, tree, contents.modelVersion, contents.review);
  }
  for (const item of c.removeItems) {
    contents.document.removeListItem(item);
  }
  return staleReviewPaths(model, contents.document, contents.review ?? {});
}

// The `review:` pass: written back sorted and byte-stable, and stale entries
// (unresolvable paths, removed list items) reported.
function testYamlReview(model, tree) {
  for (const c of _readJson('yaml_review_cases.json').cases) {
    const got = _runYamlReviewCase(model, tree, c);
    const ok = c.op === 'roundTrip' ? got === c.expect : _deepEqual(got, c.expect);
    const detail =
      c.op === 'roundTrip'
        ? _byteDiff(`yamlReview[${c.name}]`, String(got), c.expect)
        : _jsonMismatch(got, c.expect);
    _check(`yamlReview[${c.name}]`, ok, detail);
  }
}

// The SOM §11.7 rejection protocol: nothing is silently dropped. Each case
// asserts both halves together — the full `(line, reason, anchor, message)`
// report *and* the document that still landed. A port that drops an unplaceable
// block fails the first; one that reports it and abandons the rest of the parse
// fails the second.
function testMarkdownImportRejections(model) {
  for (const c of _readJson('markdown_import_cases.json').cases) {
    const parsed = new SpecDocumentMarkdown(model, new SpecDocument()).parse(c.markdown);
    const got = parsed.rejections.map((r) => ({
      line: r.line,
      reason: r.reason,
      anchor: r.anchor === undefined ? null : r.anchor,
      message: r.message,
    }));
    _check(
      `md.reject[${c.name}].report`,
      _deepEqual(got, c.rejections),
      _jsonMismatch(got, c.rejections),
    );
    const landed = new SpecDocument();
    landed.loadJson({
      content: parsed.content,
      forms: parsed.forms,
      lists: parsed.lists,
      headlines: parsed.headlines,
    });
    _check(
      `md.reject[${c.name}].landed`,
      _deepEqual(landed.toJson(), c.document),
      _jsonMismatch(landed.toJson(), c.document),
    );
    // A case naming the readable header holds it (SOM §11.1).
    if (c.readableHeader !== undefined) {
      _check(
        `md.reject[${c.name}].readableHeader`,
        parsed.readableHeader === c.readableHeader,
        `got ${JSON.stringify(parsed.readableHeader)}`,
      );
    }
    // A case naming heading-comment values holds them too (read trimmed).
    for (const key of ['codeSpecs', 'units']) {
      if (c[key] !== undefined) {
        const got = parsed[key];
        _check(`md.reject[${c.name}].${key}`, _deepEqual(got, c[key]), _jsonMismatch(got, c[key]));
      }
    }
  }
}

function testReflection(model) {
  const refl = new SpecReflection(model);
  for (const c of _readJson('reflection_cases.json')) {
    const p = c.path;
    const res = refl.resolve(p);
    if (!c.resolves) {
      _check(`reflect[${p}].none`, res === null, 'expected no resolution');
      continue;
    }
    if (res === null) {
      _check(`reflect[${p}].some`, false, 'expected resolution, got null');
      continue;
    }
    _check(`reflect[${p}].kind`, res.kind === c.kind, `${res.kind} != ${c.kind}`);
    const fieldName = res.field !== null ? res.field.name : null;
    _check(`reflect[${p}].field`, fieldName === c.field, `${fieldName} != ${c.field}`);
    const target = res.targetClass !== null ? res.targetClass.name : null;
    _check(`reflect[${p}].target`, target === c.targetClass, `${target} != ${c.targetClass}`);
    _check(`reflect[${p}].leaf`, res.isValueLeaf === c.isValueLeaf, `${res.isValueLeaf} != ${c.isValueLeaf}`);
  }
}

function testValidation(model) {
  for (const c of _readJson('validation_cases.json')) {
    const name = c.name;
    const doc = _documentFromState(c.state);
    // A case naming another corpus model (`model`) is validated with it.
    const m = c.model == null ? model : SpecModel.fromJson(_readJson(c.model));
    const errors = validateDocument(m, doc);
    const got = errors.map((e) => [e.path, e.code]);
    const want = c.errors.map((e) => [e.path, e.code]);
    _check(`validate[${name}]`, _deepEqual(got, want), `${JSON.stringify(got)} != ${JSON.stringify(want)}`);
  }
}

/** Whether `fn` throws at all (the corpus's `*Throws` ops only require that). */
function _throws(fn) {
  try {
    fn();
    return false;
  } catch {
    return true;
  }
}

/**
 * `deprecated_field_cases.json`: deprecated form fields (`Field.deprecated`,
 * tom_specs_model_rules.md §6.2) on the corpus model with two fields marked.
 * One ordered script on one document, like the editor script.
 */
function testDeprecatedFields() {
  const table = _readJson('deprecated_field_cases.json');
  const model = SpecModel.fromJson(_readJson(table.model));
  const doc = new SpecDocument();
  const ed = SpecEditor.forModel(doc, model);
  const steps = table.steps;
  for (let n = 0; n < steps.length; n++) {
    const s = steps[n];
    const at = `deprecated[${n}].${s.op} ${s.path || ''}#${s.field || ''}`;
    if (s.op === 'formFieldDeprecated') {
      const spec = ed.formFields(s.path).find((f) => f.name === s.field);
      const got = spec ? spec.deprecated : undefined;
      _check(at, got === s.expect, String(got));
    } else if (s.op === 'setFormValueThrows') {
      let message = null;
      try {
        ed.setFormValue(s.path, s.field, s.value);
      } catch (e) {
        message = e instanceof Error ? e.message : String(e);
      }
      _check(
        at,
        message !== null && s.messageContains.every((t) => message.includes(t)),
        String(message),
      );
    } else if (s.op === 'setFormValue') {
      ed.setFormValue(s.path, s.field, s.value);
    } else if (s.op === 'setRawFormField') {
      doc.setFormField(s.path, s.field, s.value);
    } else if (s.op === 'rawFormField') {
      const got = doc.formField(s.path, s.field);
      _check(at, (got === undefined ? null : got) === s.expect, String(got));
    } else if (s.op === 'deprecatedFieldFindings') {
      const got = deprecatedFieldFindings(model, doc).map((f) => ({
        path: f.path,
        field: f.field,
        value: f.value,
        reason: f.reason,
      }));
      _check(at, _deepEqual(got, s.expect), JSON.stringify(got));
    } else if (s.op === 'validateDocument') {
      const got = validateDocument(model, doc).map((v) => String(v));
      _check(at, _deepEqual(got, s.expect), JSON.stringify(got));
    } else {
      _check(at, false, `unknown op ${s.op}`);
    }
  }
}

/**
 * `preamble_prose_cases.json`: form preambles holding prose (SOM §11.4 rule 7,
 * §9 *Warnings beside the tiers*) on the corpus model. One ordered script on
 * one document, like `deprecated_field_cases.json`; setFormField and
 * setContent write the document directly.
 */
function testPreambleProse() {
  const table = _readJson('preamble_prose_cases.json');
  const model = SpecModel.fromJson(_readJson(table.model));
  const doc = new SpecDocument();
  const steps = table.steps;
  for (let n = 0; n < steps.length; n++) {
    const s = steps[n];
    const at = `preamble[${n}].${s.op} ${s.path || ''}`;
    if (s.op === 'setFormField') {
      doc.setFormField(s.path, s.field, s.value);
    } else if (s.op === 'setContent') {
      doc.setContent(s.path, s.value);
    } else if (s.op === 'preambleProseFindings') {
      const got = preambleProseFindings(model, doc).map((f) => ({
        path: f.path,
        text: f.text,
      }));
      _check(at, _deepEqual(got, s.expect), JSON.stringify(got));
    } else if (s.op === 'validateDocument') {
      const got = validateDocument(model, doc).map((v) => String(v));
      _check(at, _deepEqual(got, s.expect), JSON.stringify(got));
    } else {
      _check(at, false, `unknown op ${s.op}`);
    }
  }
}

/**
 * YRD7: the generic, meta-validated modification API (SpecEditor) — typed
 * value/form-field round-trips through the shared boundary helpers, enum domain
 * validation, and structural create/clear ops.
 *
 * Executed against the corpus model, so every language's generic editor replays
 * the identical script. The script is stateful and ordered: one document, start
 * to finish.
 *
 * @param {SpecModel} model
 */
function testEditor(model) {
  const doc = new SpecDocument();
  const ed = SpecEditor.forModel(doc, model);
  const cases = _readJson('editor_cases.json');
  for (let n = 0; n < cases.length; n++) {
    const s = cases[n];
    const kind = s.op;
    if (kind === 'setValue') {
      ed.setValue(s.path, s.value);
    } else if (kind === 'value') {
      const got = ed.value(s.path);
      _check(`editor[${n}].value ${s.path}`, got === s.expect, String(got));
    } else if (kind === 'valueThrows') {
      _check(
        `editor[${n}].valueThrows ${s.path}`,
        _throws(() => ed.value(s.path)),
        '',
      );
    } else if (kind === 'setValueThrows') {
      _check(
        `editor[${n}].setValueThrows ${s.path}`,
        _throws(() => ed.setValue(s.path, s.value)),
        '',
      );
    } else if (kind === 'setContent') {
      // raw store write (bypasses the typed boundary)
      doc.setContent(s.path, s.value);
    } else if (kind === 'setRawFormField') {
      // raw form write (bypasses the typed boundary)
      doc.setFormField(s.path, s.field, s.value);
    } else if (kind === 'valueUnreadable') {
      _check(
        `editor[${n}].valueUnreadable ${s.path}`,
        _throws(() => ed.value(s.path)),
        '',
      );
    } else if (kind === 'formValueUnreadable') {
      _check(
        `editor[${n}].formValueUnreadable ${s.path}#${s.field}`,
        _throws(() => ed.formValue(s.path, s.field)),
        '',
      );
    } else if (kind === 'rawContent') {
      const got = doc.content(s.path);
      _check(`editor[${n}].rawContent ${s.path}`, got === s.expect, String(got));
    } else if (kind === 'setFormValue') {
      ed.setFormValue(s.path, s.field, s.value);
    } else if (kind === 'formValue') {
      const got = ed.formValue(s.path, s.field);
      _check(`editor[${n}].formValue ${s.path}#${s.field}`, got === s.expect, String(got));
    } else if (kind === 'formValueThrows') {
      _check(
        `editor[${n}].formValueThrows ${s.path}#${s.field}`,
        _throws(() => ed.formValue(s.path, s.field)),
        '',
      );
    } else if (kind === 'setFormValueThrows') {
      _check(
        `editor[${n}].setFormValueThrows ${s.path}#${s.field}`,
        _throws(() => ed.setFormValue(s.path, s.field, s.value)),
        '',
      );
    } else if (kind === 'rawFormField') {
      const got = doc.formField(s.path, s.field);
      _check(`editor[${n}].rawFormField ${s.path}#${s.field}`, got === s.expect, String(got));
    } else if (kind === 'formFieldNames') {
      const got = ed.formFields(s.path).map((f) => f.name);
      _check(`editor[${n}].formFieldNames ${s.path}`, _deepEqual(got, s.expect), String(got));
    } else if (kind === 'formFieldNamesThrows') {
      _check(
        `editor[${n}].formFieldNamesThrows ${s.path}`,
        _throws(() => ed.formFields(s.path)),
        '',
      );
    } else if (kind === 'setHeadline') {
      ed.setHeadline(s.path, s.value);
    } else if (kind === 'headline') {
      const expect = s.expect === undefined ? null : s.expect;
      const got = ed.headline(s.path);
      _check(`editor[${n}].headline ${s.path}`, got === expect, String(got));
    } else if (kind === 'headlineThrows') {
      _check(
        `editor[${n}].headlineThrows ${s.path}`,
        _throws(() => ed.headline(s.path)),
        '',
      );
    } else if (kind === 'itemSectionId') {
      const got = doc.itemSectionId(s.itemPath);
      _check(`editor[${n}].itemSectionId ${s.itemPath}`, got === s.expect, String(got));
    } else if (kind === 'addListItem') {
      const p = ed.addListItem(s.listPath, { month: s.month, day: s.day });
      _check(`editor[${n}].addListItem ${s.listPath}`, p === s.expectPath, p);
      if (s.expectId !== undefined) {
        const got = doc.itemSectionId(p);
        _check(`editor[${n}].addListItem id ${s.listPath}`, got === s.expectId, String(got));
      }
    } else if (kind === 'addListItemThrows') {
      _check(
        `editor[${n}].addListItemThrows ${s.listPath}`,
        _throws(() => ed.addListItem(s.listPath, { month: s.month, day: s.day })),
        '',
      );
    } else if (kind === 'removeListItem') {
      _check(
        `editor[${n}].removeListItem ${s.itemPath}`,
        ed.removeListItem(s.itemPath) === s.expect,
      );
    } else if (kind === 'clearSection') {
      ed.clearSection(s.path);
    } else if (kind === 'clearSectionThrows') {
      _check(
        `editor[${n}].clearSectionThrows ${s.path}`,
        _throws(() => ed.clearSection(s.path)),
        '',
      );
    } else if (kind === 'hasValuesUnder') {
      _check(
        `editor[${n}].hasValuesUnder ${s.prefix}`,
        doc.hasValuesUnder(s.prefix) === s.expect,
      );
    } else {
      _check(`editor[${n}].unknown`, false, kind);
    }
  }
}

function testOperations() {
  const doc = new SpecDocument();
  const cases = _readJson('operations_cases.json');
  for (let n = 0; n < cases.length; n++) {
    const op = cases[n];
    const kind = op.op;
    if (kind === 'isEmpty') {
      _check(`op[${n}].isEmpty`, doc.isEmpty === op.expect);
    } else if (kind === 'setContent') {
      doc.setContent(op.path, op.value);
    } else if (kind === 'content') {
      _check(`op[${n}].content`, doc.content(op.path) === op.expect, String(doc.content(op.path)));
    } else if (kind === 'setFormField') {
      doc.setFormField(op.path, op.field, op.value);
    } else if (kind === 'formField') {
      _check(`op[${n}].formField`, doc.formField(op.path, op.field) === op.expect);
    } else if (kind === 'addListItem') {
      _check(`op[${n}].addListItem`, doc.addListItem(op.listPath) === op.expect);
    } else if (kind === 'listItems') {
      _check(`op[${n}].listItems`, _deepEqual(doc.listItems(op.listPath), op.expect), String(doc.listItems(op.listPath)));
    } else if (kind === 'listItemCount') {
      _check(`op[${n}].listItemCount`, doc.listItemCount(op.listPath) === op.expect);
    } else if (kind === 'hasValuesUnder') {
      _check(`op[${n}].hasValuesUnder`, doc.hasValuesUnder(op.prefix) === op.expect);
    } else if (kind === 'removeListItem') {
      _check(`op[${n}].removeListItem`, doc.removeListItem(op.itemPath) === op.expect);
    } else if (kind === 'setHeadline') {
      doc.setHeadline(op.path, op.value);
    } else if (kind === 'headline') {
      const expect = op.expect === undefined ? null : op.expect;
      _check(`op[${n}].headline`, doc.headline(op.path) === expect, String(doc.headline(op.path)));
    } else {
      _check(`op[${n}].unknown`, false, kind);
    }
  }
}

/** Whether `fn` throws {@link SpecSectionIdCollision} (criterion-5 guard). */
function _raisesCollision(fn) {
  try {
    fn();
    return false;
  } catch (e) {
    return e instanceof SpecSectionIdCollision;
  }
}

/**
 * AA1 criteria 3–6: date encoding (criterion 4), generated ids with within-day
 * numbering (criteria 3 & 6), same-day reuse on last-item deletion, and
 * unique-id enforcement on override — replayed from the shared corpus so every
 * port reproduces the identical id semantics.
 */
/** `schema_id_cases.json`: the DocSpecs schema id of a `@Document` title (SOM §11.1). */
function testSchemaId() {
  const cases = _readJson('schema_id_cases.json');
  for (const c of cases) {
    const got = SpecDocumentMarkdown.kebabCase(c.title);
    _check(`schemaId[${c.title}]`, got === c.expect, `${got} != ${c.expect}`);
  }
}

function testSectionId() {
  const cases = _readJson('section_id_cases.json');

  // Criterion 4: the two-letter day code.
  for (const c of cases.twoLetterDate) {
    const got = encodeTwoLetterDate(c.month, c.day);
    _check(`sectionId.twoLetterDate[${c.month}/${c.day}]`, got === c.expect, `${got} != ${c.expect}`);
  }

  // Criteria 3 & 6: generated id = prefix + day + (max-for-day + 1).
  for (const c of cases.generate) {
    const got = generateListItemSectionId(c.pattern, c.month, c.day, c.existing);
    _check(`sectionId.generate[${c.pattern}]`, got === c.expect, `${got} != ${c.expect}`);
  }

  // Criteria 5 & 6 at the document level: override keeps ids unique, deleting
  // the last same-day item frees its number for reuse, deleting a middle one
  // never renumbers the rest.
  const doc = new SpecDocument();
  const docOps = cases.documentOps;
  for (let i = 0; i < docOps.length; i++) {
    const s = docOps[i];
    switch (s.op) {
      case 'addGen': {
        const genId = generateListItemSectionId(
          s.pattern,
          s.month,
          s.day,
          doc.listItemSectionIds(s.listPath),
        );
        _check(`sectionId.op[${i}].addGen.id`, genId === s.expectId, `${genId} != ${s.expectId}`);
        const p = doc.addListItem(s.listPath, genId);
        _check(`sectionId.op[${i}].addGen.path`, p === s.expectPath, `${p} != ${s.expectPath}`);
        break;
      }
      case 'sectionIds': {
        const got = doc.listItemSectionIds(s.listPath);
        _check(`sectionId.op[${i}].sectionIds`, _deepEqual(got, s.expect), `${got} != ${s.expect}`);
        break;
      }
      case 'removeListItem': {
        const got = doc.removeListItem(s.itemPath);
        _check(`sectionId.op[${i}].removeListItem`, got === Boolean(s.expect), String(got));
        break;
      }
      case 'override':
        doc.setItemSectionId(s.itemPath, s.id);
        break;
      case 'overrideThrows':
        _check(
          `sectionId.op[${i}].overrideThrows`,
          _raisesCollision(() => doc.setItemSectionId(s.itemPath, s.id)),
          '',
        );
        break;
      case 'addExplicitThrows':
        _check(
          `sectionId.op[${i}].addExplicitThrows`,
          _raisesCollision(() => doc.addListItem(s.listPath, s.id)),
          '',
        );
        break;
      default:
        _check(`sectionId.op[${i}].unknown`, false, s.op);
    }
  }

  // AA1 criterion 5 through the SomList facade: add / addContent with an
  // explicit section id, generated ids for a date, and a pattern-less list
  // ignoring the id.
  const listDoc = new SpecDocument();
  const steps = cases.listAdd.steps;
  for (let i = 0; i < steps.length; i++) {
    const s = steps[i];
    const list = new SomList(
      listDoc,
      s.listPath,
      (_d, p) => p,
      s.pattern === undefined ? null : s.pattern,
    );
    const date = s.month === undefined ? null : new Date(2026, s.month - 1, s.day);
    const sectionId = s.sectionId === undefined ? null : s.sectionId;
    let got;
    try {
      const p =
        s.op === 'add'
          ? list.add(sectionId, date)
          : list.addContent(s.content, sectionId, date);
      const content = listDoc.content(`${p}/content`);
      got = { path: p, content: content ?? null };
    } catch (e) {
      got = { error: e instanceof SpecSectionIdCollision ? 'collision' : String(e) };
    }
    got.sectionIds = listDoc.listItemSectionIds(s.listPath);
    got.items = listDoc.listItems(s.listPath);
    _check(`sectionId.listAdd[${i}].${s.op}`, _deepEqual(got, s.expect), _jsonMismatch(got, s.expect));
  }
}

/** AA1 criterion 7: members serialize in `@SerializationOrder`, not alphabetical. */
function testSerializationOrder() {
  const c = _readJson('serialization_order_cases.json');
  const orderModel = SpecModel.fromJson(c.model);
  const order = new SpecSerializationOrder(orderModel);

  const gotPaths = order.orderPaths(c.contentPaths);
  _check('serialOrder.orderPaths', _deepEqual(gotPaths, c.expectedOrder), `${gotPaths} != ${c.expectedOrder}`);

  const gotFields = order.orderFormFields(c.formPath, c.formFields);
  _check(
    'serialOrder.orderFormFields',
    _deepEqual(gotFields, c.expectedFormOrder),
    `${gotFields} != ${c.expectedFormOrder}`,
  );
}

/**
 * The SOM §14 DocSpecs tier: one shared schema, one case per rule.
 *
 * The corpus carries the rule/sectionId/line triples the Dart reference
 * produces; matching them is what proves this port implements each rule at
 * all, rather than merely declaring its name.
 */
function testDocSpecs() {
  const schema = DocSpecsSchema.fromYamlText(_read('docspecs_schema.yaml'));
  _check('docspecs.schemaWarnings', schema.warnings.length === 0,
    String(schema.warnings));
  _check('docspecs.rootSectionId', schema.rootSectionId === 'D00');
  const validator = new DocSpecsValidator(schema);
  // A case flagged `tomSpecs` reads the notation's TomSpecs-only rules.
  const tomSpecsValidator = new DocSpecsValidator(schema, { tomSpecs: true });
  const covered = new Set();
  // The reading view's cases (`readingView`: table forms, list bodies,
  // styled-div headings) run here as in Dart and TypeScript (tspubnondart64).
  for (const c of _readJson('docspecs_cases.json')) {
    const got = (c.tomSpecs === true ? tomSpecsValidator : validator)
      .validateMarkdown(c.markdown)
      .map((v) => [v.rule, v.sectionId, v.line]);
    const want = c.violations.map((v) => [v.rule, v.sectionId, v.line]);
    _check(`docspecs[${c.name}]`, _deepEqual(got, want),
      `${JSON.stringify(got)} != ${JSON.stringify(want)}`);
    for (const v of c.violations) {
      covered.add(v.rule);
    }
  }
  // The embedded YAML rules (SOM §11.3 rule 7) are exercised by
  // `embedded_cases.json` (its `docspecs` cases, runEmbeddedTier).
  for (const c of _readJson('embedded_cases.json').cases) {
    if (c.kind !== 'docspecs') continue;
    for (const v of c.expect.violations) covered.add(v.rule);
  }
  const uncovered = Object.values(DocSpecsViolationRule)
    .filter((r) => !covered.has(r))
    .sort();
  _check('docspecs.ruleCoverage', uncovered.length === 0,
    `uncovered: ${uncovered}`);
}

/**
 * The reading notation (`notation_cases.json`): each text value scanned with
 * `scanNotation` — its elements (UTF-16 `start`/`end`, `line`/`endLine`,
 * `source`/`content`, nesting) and findings — and the validator cases, the
 * nine notation rules of the embedded DocSpecs validator (DocSpecs
 * specification, Reading Notation RN-1 … RN-13).
 */
// Stripped renditions (SOM §11.10): `strip_cases.json`, read like Dart's
// strip_case_runner.dart.
function _stripOptions(c) {
  return SpecStripOptions.fromNames({
    drop: c.drop ?? [],
    unmark: c.unmark ?? [],
    appendix: c.appendix ?? [],
    appendixReferences: c.appendixReferences === true,
    headingDivs: c.headingDivs === true,
  });
}

function _stripOptionsJson(o) {
  return {
    drop: SpecStripOptions.ordered(o.drop),
    unmark: SpecStripOptions.ordered(o.unmark),
    appendix: SpecStripOptions.ordered(o.appendix),
    appendixReferences: o.appendixReferences,
    headingDivs: o.headingDivs,
  };
}

// `stripped` with every piece put back at its anchor: the original.
function _unstrip(stripped, pieces) {
  let out = '';
  let at = 0;
  for (const p of pieces) {
    out += stripped.substring(at, p.anchor) + p.removed;
    at = p.anchor + p.inserted.length;
  }
  return out + stripped.substring(at);
}

function testStripCases(model) {
  const table = _readJson('strip_cases.json');
  const schema = DocSpecsSchema.fromYamlText(_read('docspecs_schema.yaml'));
  for (const c of table.cases) {
    const name = `strip[${c.name}]`;
    try {
      const r = stripNotationText(c.text, _stripOptions(c));
      const got = r.toJson();
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
      _check(`${name}.pieces`, _unstrip(r.text, r.pieces) === c.text, 'pieces do not restore');
      if (Array.isArray(c.drop) && c.drop.length === 1 && c.drop[0] === 'comments') {
        _check(`${name}.stripAnnotationsText`, r.text === stripAnnotationsText(c.text));
      }
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
  for (const c of table.usageCases) {
    let got;
    try {
      got = _stripOptionsJson(_stripOptions(c));
    } catch (e) {
      got = e instanceof SpecStripUsageError ? { error: e.message } : `threw ${String(e)}`;
    }
    _check(`strip.usage[${c.name}]`, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
  }
  for (const c of table.headerCases) {
    const h = SpecReadableHeader.parse(c.line);
    let got = null;
    if (h !== null) {
      const o = _stripOptionsJson(h.options);
      if (h.source !== null) {
        o.source = {
          file: h.source.file,
          revision: h.source.revision,
          commit: h.source.commit,
          dirty: h.source.dirty,
        };
      }
      o.format = h.format();
      got = o;
      _check(
        `strip.header[${c.name}].inverse`,
        SpecReadableHeader.parse(h.format()).format() === h.format(),
      );
    }
    _check(`strip.header[${c.name}]`, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
  }
  for (const c of table.documentCases) {
    const name = `strip.document[${c.name}]`;
    try {
      const doc = new SpecDocument();
      doc.loadJson(c.state);
      const withModel = c.model !== false;
      const src = c.source;
      const r = SpecDocumentStrip.strip(doc, _stripOptions(c), {
        model: withModel ? model : null,
        schema: withModel ? schema : null,
        rootType: c.rootType ?? null,
        source:
          src === undefined
            ? null
            : new SpecReadableSource(
              src.file,
              src.revision ?? null,
              src.commit ?? null,
              src.dirty === true,
            ),
      });
      const got = {
        document: r.document.toJson(),
        kept: r.kept.map((k) => k.ref.toJson()),
        removedItems: r.removedItems,
        appendix: r.appendix.map((e) => e.toJson()),
        dropped: Object.fromEntries(r.dropped),
        unmarked: Object.fromEntries(r.unmarked),
        appended: Object.fromEntries(r.appended),
        marksDropped: r.marksDropped,
        readableHeader: r.readableHeader,
        readable: r.readable,
        findings: r.findings.map((f) => f.kind),
      };
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
}

// The merge back (SOM §11.10): `strip_merge_cases.json`, read like Dart's
// runStripMerge*Case in strip_case_runner.dart.
function _applyCaseEdits(text, edits) {
  let out = text;
  for (const [find, replace] of edits ?? []) {
    if (find === '') {
      if (out !== '') throw new Error('an empty find needs an empty text');
      out = replace;
      continue;
    }
    const at = out.indexOf(find);
    if (at < 0 || out.indexOf(find, at + 1) >= 0) {
      throw new Error(`the edit "${find}" does not occur exactly once`);
    }
    out = out.substring(0, at) + replace + out.substring(at + find.length);
  }
  return out;
}

function testStripMergeCases(model) {
  const table = _readJson('strip_merge_cases.json');
  const schema = DocSpecsSchema.fromYamlText(_read('docspecs_schema.yaml'));
  for (const c of table.valueCases) {
    const name = `stripMerge.value[${c.name}]`;
    try {
      const s = stripNotationText(c.original, _stripOptions(c));
      const e = _applyCaseEdits(s.text, c.edits);
      const got = mergeStrippedValue(c.original, s.text, e, s.pieces).toJson();
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
  const doc = (json) => {
    const d = new SpecDocument();
    d.loadJson(json);
    return d;
  };
  for (const c of table.documentCases) {
    const name = `stripMerge.document[${c.name}]`;
    try {
      const state = doc(c.state);
      const src = c.source;
      const readable = SpecDocumentStrip.strip(state, _stripOptions(c), {
        model,
        schema,
        source:
          src === undefined
            ? null
            : new SpecReadableSource(
              src.file,
              src.revision ?? null,
              src.commit ?? null,
              src.dirty === true,
            ),
      }).readable;
      const edited = _applyCaseEdits(readable, c.edits);
      const commits = c.commits ?? {};
      let got;
      try {
        const r = SpecStripMerge.merge(c.current === undefined ? state : doc(c.current), edited, {
          model,
          schema,
          options: c.options === undefined ? null : _stripOptions(c.options),
          currentRevision: c.currentRevision ?? null,
          base: c.base === undefined ? null : doc(c.base),
          loadBase: (source) =>
            source.commit !== null && commits[source.commit] !== undefined
              ? doc(commits[source.commit])
              : null,
        });
        got = {
          exitCode: r.exitCode,
          stale: r.stale,
          document: r.document === null ? null : r.document.toJson(),
          report: r.report,
        };
      } catch (e) {
        if (!(e instanceof SpecStripUsageError)) throw e;
        got = { error: e.message };
      }
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
}

function testNotation() {
  const table = _readJson('notation_cases.json');
  const codes = new Set();
  for (const c of table.cases) {
    const scan = scanNotation(c.text, { tomSpecs: c.tomSpecs });
    const elements = JSON.parse(JSON.stringify(scan.elements.map((e) => e.toJson(c.text))));
    const findings = scan.findings.map((f) => f.toJson());
    _check(`notation.scan[${c.name}].elements`, _deepEqual(elements, c.elements),
      `${JSON.stringify(elements)} != ${JSON.stringify(c.elements)}`);
    _check(`notation.scan[${c.name}].findings`, _deepEqual(findings, c.findings),
      `${JSON.stringify(findings)} != ${JSON.stringify(c.findings)}`);
    for (const f of c.findings) codes.add(f.code);
  }
  const uncovered = Object.values(NotationFindingCode).filter((k) => !codes.has(k));
  _check('notation.codeCoverage', uncovered.length === 0, `uncovered: ${uncovered}`);
  const schema = DocSpecsSchema.fromYamlText(_read('docspecs_schema.yaml'));
  for (const c of table.validatorCases) {
    const got = new DocSpecsValidator(schema, { tomSpecs: c.tomSpecs })
      .validateMarkdown(c.markdown)
      .map((v) => ({ rule: v.rule, sectionId: v.sectionId, line: v.line }));
    _check(`notation.validate[${c.name}]`, _deepEqual(got, c.violations),
      `${JSON.stringify(got)} != ${JSON.stringify(c.violations)}`);
  }
}

/**
 * `docspecs_path_cases.json`: the renderer's heading map and
 * `validateSpecDocument` binding each finding to its document path (SOM §14).
 */
function testDocSpecsPath(model) {
  const table = _readJson('docspecs_path_cases.json');
  const schema = DocSpecsSchema.fromYamlText(table.schema);
  for (const c of table.cases) {
    const d = new SpecDocument();
    d.loadJson(c.state);
    const rendition = d.toMarkdownWithMap(model, c.rootType);
    const gotMap = {};
    for (const [line, p] of rendition.headingPaths) {
      gotMap[String(line)] = p;
    }
    _check(`docspecsPath[${c.name}].headingPaths`,
      _deepEqual(gotMap, c.headingPaths),
      `${JSON.stringify(gotMap)} != ${JSON.stringify(c.headingPaths)}`);
    const got = validateSpecDocument(model, d, schema, c.rootType).map((v) => ({
      rule: v.rule,
      line: v.line,
      sectionId: v.sectionId,
      path: v.path,
    }));
    _check(`docspecsPath[${c.name}].violations`, _deepEqual(got, c.violations),
      `${JSON.stringify(got)} != ${JSON.stringify(c.violations)}`);
  }
}

/**
 * Replays one `docspecs_replace_cases.json` case: `{error: true}` when
 * {@link DocSpecsDocument.replaceSectionBody} throws, else the rewritten text.
 */
function _runDocSpecsReplaceCase(c) {
  try {
    const text = DocSpecsDocument.replaceSectionBody(c.markdown, c.sectionId, c.body);
    return { error: false, text };
  } catch (_) {
    return { error: true };
  }
}

/** DocSpecs section-body replacement: error flag and exact rewritten text. */
function testDocSpecsReplace() {
  for (const c of _readJson('docspecs_replace_cases.json').cases) {
    const got = _runDocSpecsReplaceCase(c);
    const want = c.expect;
    const ok = got.error === want.error && (want.error || got.text === want.text);
    _check(`docspecsReplace[${c.name}]`, ok,
      `${JSON.stringify(got)} != ${JSON.stringify(want)}`);
  }
}

// ---------------------------------------------------------------------------
// SOM §9: spec_text_pattern / spec_query / spec_node_creation
// ---------------------------------------------------------------------------

/**
 * The corpus fixture document, built the way the Dart reference's
 * `_buildDocument()` builds it.
 *
 * Rebuilt rather than loaded from `state.json` on purpose: `toJson()` **sorts**
 * every store, so a reloaded document would hold `DEMO/DET` alphabetically and
 * a port that iterated the store would look right for the wrong reason. Form
 * fields are emitted in **model-declaration** order (SOM §9, "Form-field
 * order"), so the populate order below is deliberately neither declaration
 * order nor alphabetical — a port that follows its store picks a different
 * snippet and fails `projection_cases.json`. Ordering aside the two are the
 * same document — which {@link testFixtureDocument} asserts.
 *
 * @returns {SpecDocument}
 */
function _buildFixtureDocument() {
  const d = new SpecDocument();
  d.setContent('DEMO/TTL', 'Hello');
  d.setContent('DEMO/SUM', 'Line one\nLine two\n\nLine four');
  d.setContent('DEMO/PRI', 'high');
  d.setContent('DEMO/CNT', '3');
  // Scrambled on purpose — see the doc comment. Do not "tidy" into order.
  // YRD7: typed form-field values in their canonical plain-text store form.
  d.setFormField('DEMO/DET', 'priority', 'high');
  d.setFormField('DEMO/DET', 'weight', '2.5');
  d.setFormField('DEMO/DET', 'owner', 'Bob');
  d.setFormField('DEMO/DET', 'active', 'true');
  d.setFormField('DEMO/DET', 'estimate', '8');
  // SOM §11.4 rule 8: rendered as an inline code span, so the
  // `](` stays literal instead of becoming a markdown link.
  d.setFormField('DEMO/DET', 'pattern', '^[a-z0-9](-?[a-z0-9]){1,62}$');
  // A multi-line value ending in a markdown list (SOM §11.4 rule 2).
  d.setFormField(
    'DEMO/DET',
    'contact',
    'bob@example.com\n- on call: weekdays\n- backup: alice@example.com',
  );
  // The form preamble (SOM §11.4 rule 7): free text in the form's own content
  // slot, beside its fields. Line 2 is label-shaped AND shadows the declared
  // `owner` field, so the rule-3 escape has to hold on emit.
  d.setContent(
    'DEMO/DET',
    'Captured during the November review.\nOwner: this line is prose, not the field.',
  );
  const i1 = d.addListItem('DEMO/items');
  d.setContent(`${i1}/label`, 'First');
  d.setContent(`${i1}/STS`, 'open');
  const i2 = d.addListItem('DEMO/items');
  d.setContent(`${i2}/label`, 'Second line A\nwith ```triple``` ticks');
  d.setContent(`${i2}/STS`, 'done');
  // A genuine `*-LST` list (id `REF-LST`, pattern `REF-xxx`).
  for (const ref of ['spec §1.2', 'ADR7']) {
    const r = d.addListItem('DEMO/REF-LST');
    d.setContent(r, ref);
  }
  // An item of a pattern list stores its id even when it equals the
  // positional default (`REF-2`, `CARD-2` below): the Markdown heading
  // carries that id and import stores it (SOM §11.6), so the YAML and the
  // Markdown route can only land in the same memory if the fixture does too.
  // Positional items stay covered by the pattern-less `items` and `tags`.
  d.setItemSectionId('DEMO/REF-LST-2', 'REF-2');
  // YRD3 fixtures: stored headlines + a stored (pattern-shaped, non-numeric)
  // item section id.
  d.setHeadline('DEMO/SUM', 'Executive Summary');
  d.setHeadline('DEMO/DET', 'Details & Contacts');
  d.setHeadline('DEMO/items', 'Work Items');
  d.setItemSectionId('DEMO/REF-LST-1', 'REF-SPEC');
  d.setHeadline('DEMO/REF-LST-1', 'Reference to the Spec');
  // Card 1 gets a stored item section id and headline; card 2 stores the
  // default id `CARD-2` and keeps the derived item title. The ordinary `note`
  // field lands in the form store.
  const c1 = d.addListItem('DEMO/CARD-LST');
  d.setItemSectionId(c1, 'CARD-ALPHA');
  d.setHeadline(c1, 'Alpha Card');
  d.setFormField(`${c1}/content`, 'note', 'first card');
  const c2 = d.addListItem('DEMO/CARD-LST', 'CARD-2');
  d.setFormField(`${c2}/content`, 'note', 'second card');
  d.setContent('DEMO/META/OWNR', 'alice');
  // Scalar list exercising the YAML 1.1-special quoting rule (SOM §12.5).
  for (const tag of ['on', 'no', '1:30', 'plain']) {
    const t = d.addListItem('DEMO/META/tags');
    d.setContent(t, tag);
  }
  // A class-level-only section (`Control`, id `CTRL`).
  d.setContent('DEMO/control/CTRL-SUM', 'Controlled summary');
  d.setContent('DEMO/control/owner', 'ctrl-owner');
  // The `section`-kind member (`Notes`, class id `NOTE`, id-less field): a
  // section collapses into its target class exactly as a complex member does,
  // and keys on the target class's id when the field carries none.
  d.setContent('DEMO/notes/NOTE-BDY', 'Section-kind body');
  d.setContent('DEMO/notes/remarks', 'Wrapper-section text');
  // SOM §11.6 slot markers, §11.2 headline line breaks, §11.3 blank lines: a
  // two-line headline, a form preamble that is not the default target, a
  // narrative after a form field, a second content slot, a label-shaped
  // narrative line, two blank lines kept as written, and a second form whose
  // `Lead` label the first form shares.
  d.setHeadline('DEMO/MIX', 'Mixed\nslots');
  d.setContent('DEMO/MIX/content', '*Extrapolated.*');
  d.setFormField('DEMO/MIX/content', 'lead', 'Ada');
  d.setFormField('DEMO/MIX/content', 'risk', 'low');
  d.setContent(
    'DEMO/MIX/narrative',
    'First narrative.\n\nAfter a blank line.\nLead: label-shaped prose',
  );
  d.setContent('DEMO/MIX/tail', 'Tail text.');
  d.setFormField('DEMO/MIX/alt', 'lead', 'Bob');
  // SOM §11.2 `units`: a section carrying codeSpec AND units (`TTL`, both keys
  // in one heading comment, the scalar-promotion mapping in yaml) and a
  // section carrying units alone (`notes`), which the extract hands down to
  // every entry beneath it. Both ids are declared by the register.
  d.setCodeSpec('DEMO/TTL', 'DemoTitle');
  d.setUnits('DEMO/TTL', 'demo_server');
  d.setUnits('DEMO/notes', 'demo_client,demo_server');
  // Pattern-list items store their positional ids, as `REF-2` does above.
  const u1 = d.addListItem('DEMO/DLV-LST', 'DLV-1');
  d.setFormField(`${u1}/content`, 'unitId', 'demo_client');
  d.setFormField(`${u1}/content`, 'kind', 'client');
  d.setFormField(`${u1}/content`, 'component', 'ARCM-COMP-UI');
  // Both units map CE-NV, so an entry routed there with no stored units goes
  // to both by default, in register order (the extract's `units`).
  const n1 = d.addListItem(`${u1}/DLR-LST`, 'DLR-1');
  d.setFormField(`${n1}/content`, 'area', 'CE-NV');
  d.setFormField(`${n1}/content`, 'mapping', 'dart-tom');
  const u2 = d.addListItem('DEMO/DLV-LST', 'DLV-2');
  d.setFormField(`${u2}/content`, 'unitId', 'demo_server');
  d.setFormField(`${u2}/content`, 'kind', 'server');
  d.setFormField(`${u2}/content`, 'deploymentTarget', 'DEPTAR-DEPL-API');
  const r1 = d.addListItem(`${u2}/DLR-LST`, 'DLR-1');
  d.setFormField(`${r1}/content`, 'area', 'CE-DB');
  d.setFormField(`${r1}/content`, 'mapping', 'dart-tom');
  const r2 = d.addListItem(`${u2}/DLR-LST`, 'DLR-2');
  d.setFormField(`${r2}/content`, 'area', 'CE-NV');
  d.setFormField(`${r2}/content`, 'mapping', 'dart-tom');
  // The server ships the OpenAPI document of its contract (irspecs_ir.md §10).
  const e1 = d.addListItem(`${u2}/DLE-LST`, 'DLE-1');
  d.setFormField(`${e1}/content`, 'emitter', 'openapi');
  return d;
}

/** The rebuilt fixture must hold exactly the values `state.json` records. */
function testFixtureDocument() {
  const got = _buildFixtureDocument().toJson();
  const want = _readJson('state.json');
  _check('fixture.matchesState', _deepEqual(got, want), _jsonMismatch(got, want));
}

/**
 * Rebuilds a {@link SpecQuery} from its corpus wire form.
 *
 * Every port needs this same decode, so its shape *is* part of the contract: an
 * absent key means "dimension unset", never a default that happens to match.
 * Kept beside the replay tests rather than in `tom_som_runtime/` because it
 * belongs to the corpus format, not to the runtime API.
 *
 * @param {Object} j
 * @returns {SpecQuery}
 */
function _queryFromJson(j) {
  const opt = (key) => (Object.prototype.hasOwnProperty.call(j, key) ? j[key] : null);
  const kindNames = opt('kinds');
  let kinds = null;
  if (kindNames !== null) {
    const known = new Set(Object.values(SpecNodeKind));
    kinds = new Set();
    for (const k of kindNames) {
      if (!known.has(k)) {
        throw new Error(`unknown node kind "${k}" in query wire form`);
      }
      kinds.add(k);
    }
  }
  const stateName = opt('state');
  let state = null;
  if (stateName !== null) {
    if (!Object.values(SpecStateFilter).includes(stateName)) {
      throw new Error(`unknown state filter "${stateName}" in query wire form`);
    }
    state = stateName;
  }
  return new SpecQuery({
    text: opt('text'),
    regex: opt('regex') === null ? false : j.regex,
    caseInsensitive: opt('caseInsensitive') === null ? false : j.caseInsensitive,
    kinds,
    className: opt('className'),
    sectionIdExact: opt('sectionIdExact'),
    sectionIdPrefix: opt('sectionIdPrefix'),
    pathGlob: opt('pathGlob'),
    mapsTo: opt('mapsTo'),
    detailedIn: opt('detailedIn'),
    state,
  });
}

/**
 * The portable pattern subset (SOM §9): every committed match table plus every
 * committed compile rejection.
 *
 * `RegExp` is deliberately not used by the implementation — the spans are the
 * nine-language contract and the host engines disagree about them.
 */
function testPatterns() {
  const cases = _readJson('pattern_cases.json');
  for (const c of cases) {
    const source = c.pattern;
    if (c.error === true) {
      let rejected = false;
      try {
        SomTextPattern.compile(source);
      } catch (e) {
        rejected = e instanceof SomPatternError;
      }
      _check(`pattern[${source}].rejected`, rejected, 'must be rejected as SomPatternError');
      continue;
    }
    const ci = c.caseInsensitive === undefined ? false : c.caseInsensitive;
    const p = c.regex
      ? SomTextPattern.compile(source, { caseInsensitive: ci })
      : SomTextPattern.literal(source, { caseInsensitive: ci });
    const got = p.allMatches(c.text).map((s) => [s.start, s.end]);
    _check(
      `pattern[${source}] over "${c.text}"`,
      _deepEqual(got, c.spans),
      `${JSON.stringify(got)} != ${JSON.stringify(c.spans)}`,
    );
    // `hasMatch` is the same fact stated as a boolean; a port that special-cased
    // it would otherwise go unchecked.
    _check(`pattern[${source}].hasMatch`, p.hasMatch(c.text) === (c.spans.length > 0));
  }

  // A table of matches alone would let a port accept everything; a table of
  // rejections alone would let one reject everything.
  _check('pattern.table.hasRejections', cases.some((c) => c.error === true));
  _check('pattern.table.hasMatches', cases.some((c) => c.error !== true));
}

/**
 * The `spec_query` surface: each committed query reproduces its match list, in
 * order — and, separately, `count` agrees with that list's length (a port that
 * drains for `toList` but returns the raw candidate count for `count` passes the
 * first assertion and fails the second).
 *
 * @param {SpecModel} model
 * @param {SpecDocument} doc
 */
function testQueries(model, doc) {
  const engine = new SpecQueryEngine({ model, document: doc });
  for (const c of _readJson('query_cases.json')) {
    const got = engine
      .query(_queryFromJson(c.query))
      .toList()
      .map((m) => ({
        path: m.path,
        kind: m.kind,
        classId: m.classId,
        headline: m.headline,
        snippet: m.snippet,
        spans: m.matchSpans.map((s) => [s.start, s.end]),
      }));
    _check(
      `query[${c.name}]`,
      _deepEqual(got, c.matches),
      `${JSON.stringify(got)} != ${JSON.stringify(c.matches)}`,
    );
    const count = engine.query(_queryFromJson(c.query)).count;
    _check(
      `query[${c.name}].count`,
      count === c.matches.length,
      `${count} != ${c.matches.length}`,
    );
  }
}

/**
 * The flat `projectNodes()` walk in document order — the tier-1 index source.
 *
 * @param {SpecModel} model
 * @param {SpecDocument} doc
 */
function testProjection(model, doc) {
  const engine = new SpecQueryEngine({ model, document: doc });
  const got = [];
  for (const p of engine.projectNodes()) {
    got.push({
      path: p.path,
      kind: p.kind,
      classId: p.classId,
      sectionId: p.sectionId,
      mapsTo: p.mapsTo,
      detailedIn: p.detailedIn,
      headline: p.headline,
      searchableStrings: p.searchableStrings,
      hasValue: p.hasValue,
    });
  }
  const want = _readJson('projection_cases.json');
  _check('projection.walk', _deepEqual(got, want), _jsonMismatch(got, want));
}

/**
 * The Phase-4 CodeSpecs extract generator: the routing verdicts, the per-area
 * extracts (including the YAML and Markdown goldens byte for byte), the two
 * standing guards — every value copied rather than composed, and a
 * `@FollowUpKind` subtree contributing nothing — and the `ROUTE-TOTAL` error
 * cases.
 *
 * @param {SpecModel} model
 * @param {SpecDocument} doc
 */
function testCodeSpecsExtract(model, doc) {
  const table = _readJson('codespecs_extract_cases.json');
  const extractor = new CodeSpecsExtractor({
    model,
    document: doc,
    catalog: CodeSpecsAreaCatalog.fromJson(table.catalog),
  });

  const routings = extractor.routings().map((r) => ({
    path: r.path,
    className: r.className,
    verdict: r.verdict,
    values: r.values,
    note: r.note,
    declaredAt: r.declaredAt,
  }));
  _check(
    'codespecs.routings',
    _deepEqual(routings, table.routings),
    _jsonMismatch(routings, table.routings),
  );

  // 1b. The §4.4.6 authoring-step table, read back from the catalogue — and
  // from the same catalogue with `steps` removed, which must load as an older
  // catalogue that carries no steps rather than fail.
  const stepsByArea = (c) => {
    const out = {};
    for (const area of c.areas) {
      out[area.code] = c.stepsFor(area).map((s) => s.number);
    }
    return out;
  };
  const stepCatalog = CodeSpecsAreaCatalog.fromJson(table.catalog);
  const legacyJson = { ...table.catalog };
  delete legacyJson.steps;
  const legacyCatalog = CodeSpecsAreaCatalog.fromJson(legacyJson);
  const gotStepCases = {
    steps: stepCatalog.steps.map((s) => ({
      number: s.number,
      title: s.title,
      slice: s.slice,
      placedBy: s.placedBy,
      areaCodes: s.areaCodes,
    })),
    stepsByArea: stepsByArea(stepCatalog),
    legacy: {
      steps: legacyCatalog.steps.length,
      areas: legacyCatalog.areas.length,
      stepsByArea: stepsByArea(legacyCatalog),
    },
  };
  _check(
    'codespecs.stepCases',
    _deepEqual(gotStepCases, table.stepCases),
    _jsonMismatch(gotStepCases, table.stepCases),
  );

  const extracts = extractor.extractAll().map((x) => ({
    area: x.area.code,
    canonicalId: x.area.canonicalId,
    part: x.area.kindValue,
    documentRoot: x.documentRoot,
    fileStem: x.fileStem,
    projects: x.projects,
    citableParts: x.citableParts,
    entries: x.entries.map((e) => ({
      sectionId: e.sectionId,
      headline: e.headline,
      instanceId: e.instanceId,
      path: e.path,
      className: e.className,
      fieldName: e.fieldName,
      formField: e.formField,
      routedBy: e.routedBy,
      routedAt: e.routedAt,
      routingNote: e.routingNote,
      units: e.units,
      value: e.value,
    })),
    yaml: x.toYaml(),
    markdown: x.toMarkdown(),
  }));
  _check(
    'codespecs.extracts',
    _deepEqual(extracts, table.extracts),
    _jsonMismatch(extracts, table.extracts),
  );
  // The goldens are strings, so name the first differing line rather than
  // dumping two whole artifacts when a port drifts on emission.
  for (let i = 0; i < Math.min(extracts.length, table.extracts.length); i++) {
    const area = table.extracts[i].area;
    _check(
      `codespecs.extract[${area}].yaml`,
      extracts[i].yaml === table.extracts[i].yaml,
      _byteDiff('yaml', extracts[i].yaml, table.extracts[i].yaml),
    );
    _check(
      `codespecs.extract[${area}].markdown`,
      extracts[i].markdown === table.extracts[i].markdown,
      _byteDiff('markdown', extracts[i].markdown, table.extracts[i].markdown),
    );
  }

  // The guard `codespecs_derivation_contract.md` §2.8 C1 rests on, carried in
  // the corpus rather than left to each port's own conscience: the generator may
  // copy and index, it may not compose. Membership, not substring — that is what
  // makes "verbatim" mean verbatim rather than "derived from".
  const state = _readJson('state.json');
  const stored = new Set(Object.values(state.content));
  for (const section of Object.values(state.forms)) {
    for (const v of Object.values(section)) {
      stored.add(v);
    }
  }
  _check('codespecs.stored.nonEmpty', stored.size > 0, String(stored.size));
  for (const x of table.extracts) {
    for (const e of x.entries) {
      _check(
        `codespecs.verbatim[${x.area} ${e.path}]`,
        stored.has(e.value),
        'was not copied from the document',
      );
    }
  }

  // `Control` is populated, and populated distinctively, so its absence cannot
  // be an accident of an empty section.
  const emitted = [];
  for (const x of table.extracts) {
    for (const e of x.entries) {
      emitted.push(e.value);
    }
  }
  for (const forbidden of ['Controlled summary', 'ctrl-owner', 'alice']) {
    // …the last of which is a @NoArtifact section's own leaf.
    _check(
      `codespecs.excluded[${forbidden}]`,
      !emitted.includes(forbidden),
      'reached an extract',
    );
  }

  for (const c of table.errorCases) {
    // The error case carries its own model and state rather than mutating the
    // shared fixture: `model.meta.json` is a VALID model by construction (§10.2
    // `ROUTE-TOTAL` holds over it), and a port in a language without cheap
    // structural editing should not have to break it to run this case. `state`
    // is the ordinary `state.json` shape, so every runtime already has the
    // loader.
    const errExtractor = new CodeSpecsExtractor({
      model: SpecModel.fromJson(c.model),
      document: _documentFromState(c.state),
      catalog: CodeSpecsAreaCatalog.fromJson(table.catalog),
    });
    const want = c.expect;
    let thrown = null;
    try {
      errExtractor.extractAll();
    } catch (err) {
      thrown = err;
    }
    _check(
      `codespecs.error[${c.name}].thrown`,
      thrown instanceof CodeSpecsExtractError,
      String(thrown),
    );
    if (thrown instanceof CodeSpecsExtractError) {
      _check(
        `codespecs.error[${c.name}].path`,
        thrown.path === want.path,
        `${thrown.path} != ${want.path}`,
      );
      _check(
        `codespecs.error[${c.name}].className`,
        thrown.className === want.className,
        `${thrown.className} != ${want.className}`,
      );
      _check(
        `codespecs.error[${c.name}].message`,
        thrown.message.includes(want.messageContains),
        thrown.message,
      );
    }
    // …and the diagnostic reports the same node instead of throwing.
    const verdicts = errExtractor
      .routings()
      .filter((r) => r.path === want.path)
      .map((r) => r.verdict);
    _check(
      `codespecs.error[${c.name}].routingVerdict`,
      _deepEqual(verdicts, [want.routingVerdict]),
      _jsonMismatch(verdicts, [want.routingVerdict]),
    );
  }

  // A malformed catalogue row (a slice, area or step missing a required field,
  // or carrying a string where a number belongs) must fail naming the row,
  // never load as NaN — every runtime pins the same message fragment, so the
  // row label is part of the contract.
  for (const c of table.catalogErrorCases) {
    const want = c.expect.messageContains;
    let thrown = null;
    try {
      CodeSpecsAreaCatalog.fromJson(c.catalog);
    } catch (err) {
      thrown = err;
    }
    _check(
      `codespecs.catalogError[${c.name}].thrown`,
      thrown instanceof Error,
      'did not throw',
    );
    if (thrown instanceof Error) {
      _check(
        `codespecs.catalogError[${c.name}].message`,
        thrown.message.includes(want),
        thrown.message,
      );
    }
  }

  // Root scoping (`codespecs_prompt.md` §5): the walk starts at ONE root. The
  // models here carry two, because over a single-root model "walks the named
  // root" and "walks every root" give the same answer.
  for (const c of table.rootCases) {
    const want = c.expect;
    const build = () =>
      new CodeSpecsExtractor({
        model: SpecModel.fromJson(c.model),
        document: _documentFromState(c.state),
        catalog: CodeSpecsAreaCatalog.fromJson(table.catalog),
        rootType: c.rootType === undefined ? null : c.rootType,
      });
    if (want.fails) {
      let thrown = null;
      try {
        build();
      } catch (err) {
        thrown = err;
      }
      _check(
        `codespecs.root[${c.name}].thrown`,
        thrown instanceof CodeSpecsExtractError,
        String(thrown),
      );
      if (thrown instanceof CodeSpecsExtractError) {
        _check(
          `codespecs.root[${c.name}].path`,
          thrown.path === want.path,
          `${thrown.path} != ${want.path}`,
        );
        _check(
          `codespecs.root[${c.name}].className`,
          thrown.className === want.className,
          `${thrown.className} != ${want.className}`,
        );
        _check(
          `codespecs.root[${c.name}].message`,
          thrown.message.includes(want.messageContains),
          thrown.message,
        );
      }
      continue;
    }
    const x = build();
    _check(
      `codespecs.root[${c.name}].root`,
      x.root.type === want.root,
      x.root.type,
    );
    // `routings` and `extractAll` walk the same resolved root, so the verdict
    // sequence is scoped too — that is what makes the bare `@Document` root of
    // case 2 the corpus's `documentRoot` producer.
    const rootVerdicts = x.routings().map((r) => r.verdict);
    _check(
      `codespecs.root[${c.name}].routingVerdicts`,
      _deepEqual(rootVerdicts, want.routingVerdicts),
      _jsonMismatch(rootVerdicts, want.routingVerdicts),
    );
    const gotExtracts = x.extractAll();
    _check(
      `codespecs.root[${c.name}].documentRoot`,
      gotExtracts[0].documentRoot === want.documentRoot,
      gotExtracts[0].documentRoot,
    );
    const paths = gotExtracts.flatMap((g) => g.entries.map((e) => e.path));
    _check(
      `codespecs.root[${c.name}].paths`,
      _deepEqual(paths, want.paths),
      _jsonMismatch(paths, want.paths),
    );
  }
}

/**
 * The scripted cursor session: laziness (`take`/`next`/`toList` consume,
 * `count` peeks) plus stability — an item removed *after* the cursor was opened
 * is skipped, not returned.
 *
 * @param {SpecModel} model
 */
function testCursorScript(model) {
  const d = _buildFixtureDocument();
  const engine = new SpecQueryEngine({ model, document: d });
  let cursor = null;
  const steps = _readJson('cursor_cases.json');
  for (let n = 0; n < steps.length; n++) {
    const s = steps[n];
    switch (s.op) {
      case 'open':
        cursor = engine.query(_queryFromJson(s.query));
        break;
      case 'count':
        _check(`cursor[${n}].count`, cursor.count === s.expect, `${cursor.count} != ${s.expect}`);
        break;
      case 'take': {
        const got = cursor.take(s.n).map((m) => m.path);
        _check(`cursor[${n}].take`, _deepEqual(got, s.expect), `${got} != ${s.expect}`);
        break;
      }
      case 'next': {
        const m = cursor.next();
        const got = m === null ? null : m.path;
        _check(`cursor[${n}].next`, got === s.expect, `${got} != ${s.expect}`);
        break;
      }
      case 'toList': {
        const got = cursor.toList().map((m) => m.path);
        _check(`cursor[${n}].toList`, _deepEqual(got, s.expect), `${got} != ${s.expect}`);
        break;
      }
      case 'removeListItem':
        d.removeListItem(s.itemPath);
        break;
      default:
        _check(`cursor[${n}].unknown`, false, s.op);
    }
  }
}

/**
 * The stateless `checkAddNode` probes — each against a **freshly built**
 * document, so they are order-independent. The corpus pins the
 * {@link SpecCreationCode} name, never the message: the code is the contract,
 * the message is prose, and pinning prose across nine languages would make
 * rewording a nine-package change.
 *
 * @param {SpecModel} model
 */
function testNodeCreation(model) {
  for (const c of _readJson('node_creation_cases.json')) {
    const d = _buildFixtureDocument();
    const itemId = c.itemId === undefined ? null : c.itemId;
    const err = checkAddNode(model, d, c.parentPath, c.childSegment, { itemId });
    _check(`nodeCreate[${c.name}].accepted`, (err === null) === c.accepted, String(err));
    if (err !== null) {
      _check(`nodeCreate[${c.name}].code`, err.code === c.code, `${err.code} != ${c.code}`);
      _check(`nodeCreate[${c.name}].parentPath`, err.parentPath === c.parentPath);
      _check(`nodeCreate[${c.name}].childSegment`, err.childSegment === c.childSegment);
    }
  }
}

/**
 * The stateful node-creation script: nine sequential steps against one
 * document, so each step sees what the previous produced (sequence numbers and
 * generated ids, which the stateless probes cannot exercise).
 *
 * @param {SpecModel} model
 */
function testNodeCreationScript(model) {
  const d = _buildFixtureDocument();
  const creator = new SpecNodeCreator(model, d);
  const steps = _readJson('node_creation_script.json');
  for (let n = 0; n < steps.length; n++) {
    const s = steps[n];
    const itemId = s.itemId === undefined ? null : s.itemId;
    switch (s.op) {
      case 'add': {
        const p = creator.add(s.parentPath, s.childSegment, {
          itemId,
          month: s.month,
          day: s.day,
        });
        _check(`nodeScript[${n}].add`, p === s.expectPath, `${p} != ${s.expectPath}`);
        const id = d.itemSectionId(p);
        _check(`nodeScript[${n}].addId`, id === s.expectId, `${id} != ${s.expectId}`);
        break;
      }
      case 'addThrows': {
        let code = null;
        try {
          // The reference dates every `addThrows` probe 2026-03-04; the add must
          // be rejected before the date is ever consulted.
          creator.add(s.parentPath, s.childSegment, { itemId, month: 3, day: 4 });
        } catch (e) {
          code = e instanceof SpecCreationError ? e.code : `<${e}>`;
        }
        _check(
          `nodeScript[${n}].addThrows`,
          code === s.expectCode,
          `${code} != ${s.expectCode}`,
        );
        break;
      }
      case 'finalState':
        _check(
          `nodeScript[${n}].finalState`,
          _deepEqual(d.toJson(), s.expect),
          _jsonMismatch(d.toJson(), s.expect),
        );
        break;
      default:
        _check(`nodeScript[${n}].unknown`, false, s.op);
    }
  }
}

/** The summary `_extractSummary` in the Dart reference's conformance test. */
function _extractSummary(x) {
  return {
    area: x.area.code,
    canonicalId: x.area.canonicalId,
    part: x.area.part,
    documentRoot: x.documentRoot,
    projects: x.projects,
    citableParts: x.citableParts,
    entryCount: x.entries.length,
    sectionIds: x.entries.map((e) => e.sectionId),
    values: x.entries.map((e) => e.value),
    classNames: x.entries.map((e) => e.className),
    headlines: x.entries.map((e) => e.headline),
  };
}

/** The summary `_gateSummary` in the Dart reference's conformance test. */
function _gateSummary(g) {
  return {
    verdicts: g.verdicts.map((v) => ({
      area: v.area,
      verdict: v.verdict.word,
      resolution: v.resolution,
      note: v.note,
      // Only when present, so a gap-less entry's summary is unchanged.
      ...(v.gaps.length > 0
        ? {
            gaps: v.gaps.map((g) => ({
              sectionId: g.sectionId,
              required: g.required,
              carrier: g.carrier,
            })),
          }
        : {}),
    })),
  };
}

/** The summary `_scopeSummary` in the Dart reference's conformance test. */
function _scopeSummary(set) {
  return {
    inScope: set.extracts.map((x) => x.area.code),
    sources: [...set.sources],
    hasGate: set.gate !== null,
    excluded: set.excluded.map((e) => ({
      area: e.area,
      verdict: e.verdict.word,
      descoped: e.descoped,
      entryCount: e.entryCount,
      source: e.source,
    })),
  };
}

function _gateEntry(v) {
  return new CodeSpecsGateEntry({
    area: v.area,
    verdict: CodeSpecsGateVerdict.parse(v.verdict),
    resolution: v.resolution != null ? v.resolution : null,
    note: v.note != null ? v.note : null,
    gaps: (v.gaps || []).map(
      (g) =>
        new CodeSpecsGateGap({
          sectionId: g.sectionId,
          required: g.required,
          carrier: g.carrier,
        }),
    ),
  });
}

/**
 * Runs `fn`, expecting a {@link CodeSpecsRecordError} whose message contains
 * `needle` (the corpus pins substrings of the Dart wording).
 */
function _recordErrorWith(name, fn, needle) {
  try {
    fn();
    _check(name, false, 'expected a CodeSpecsRecordError, but returned normally');
  } catch (e) {
    if (!(e instanceof CodeSpecsRecordError)) {
      _check(name, false, `expected a CodeSpecsRecordError, got ${String(e)}`);
      return;
    }
    _check(
      name,
      e.message.includes(needle),
      `'${e.message}' does not contain '${needle}'`,
    );
  }
}

/**
 * Reading back what a Phase-4 run wrote: the extract files (an exact round
 * trip of what the extractor emits) and the Stage-B gate record, alone and as
 * the scope of a set of extracts (`codespecs_record_cases.json`).
 */
function testCodeSpecsRecords() {
  const table = _readJson('codespecs_record_cases.json');
  const catalog = CodeSpecsAreaCatalog.fromJson(
    _readJson('codespecs_extract_cases.json').catalog,
  );

  for (const c of table.extractReads) {
    const name = `codespecs.record.extractRead[${c.source}]`;
    try {
      const x = CodeSpecsExtract.fromYaml(c.yaml, c.source);
      const got = _extractSummary(x);
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
      const yaml = x.toYaml();
      _check(`${name}.roundTrip`, yaml === c.yaml, _byteDiff(name, yaml, c.yaml));
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }

  {
    const c = table.extractMinimal;
    const name = 'codespecs.record.extractMinimal';
    try {
      const got = _extractSummary(CodeSpecsExtract.fromYaml(c.yaml, c.source));
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }

  for (const c of table.extractErrors) {
    _recordErrorWith(
      `codespecs.record.extractError[${c.name}]`,
      () => CodeSpecsExtract.fromYaml(c.yaml, c.source),
      c.messageContains,
    );
  }

  for (const c of table.gateRecords) {
    const name = `codespecs.record.gate[${c.name}]`;
    try {
      const g = CodeSpecsGateRecord.fromYaml(c.yaml);
      const got = _gateSummary(g);
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
      const yaml = g.toYaml();
      _check(`${name}.toYaml`, yaml === c.yaml, _byteDiff(name, yaml, c.yaml));
      g.checkAgainst(catalog);
      _check(`${name}.checkAgainst`, true);
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }

  for (const c of table.gateWrites) {
    const name = `codespecs.record.gateWrite[${c.name}]`;
    try {
      let g = new CodeSpecsGateRecord(c.verdicts.map(_gateEntry));
      const yaml = g.toYaml();
      _check(name, yaml === c.yaml, _byteDiff(name, yaml, c.yaml));
      if (c.then != null) {
        g = g.withVerdict(_gateEntry(c.then));
        const thenYaml = g.toYaml();
        _check(
          `${name}.then`,
          thenYaml === c.thenYaml,
          _byteDiff(`${name}.then`, thenYaml, c.thenYaml),
        );
      }
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }

  for (const c of table.gateErrors) {
    _recordErrorWith(
      `codespecs.record.gateError[${c.name}]`,
      () => {
        const g = CodeSpecsGateRecord.fromYaml(c.yaml);
        if (c.againstCatalog === true) {
          g.checkAgainst(catalog);
        }
      },
      c.messageContains,
    );
  }

  for (const c of table.scopeCases) {
    const name = `codespecs.record.scope[${c.name}]`;
    // A list of [name, text] pairs: the order is part of the contract.
    const files = c.files.map((f) => [f[0], f[1]]);
    if (c.expect.error !== undefined) {
      _recordErrorWith(
        name,
        () => CodeSpecsExtractSet.fromFiles(files),
        c.expect.error,
      );
      continue;
    }
    try {
      const set = CodeSpecsExtractSet.fromFiles(files);
      const got = _scopeSummary(set);
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
      // The same files as a Map read the same, in the same order.
      const viaMap = _scopeSummary(CodeSpecsExtractSet.fromFiles(new Map(files)));
      _check(`${name}.map`, _deepEqual(viaMap, c.expect), _jsonMismatch(viaMap, c.expect));
      // The lookups agree with the in-scope list.
      for (const x of set.extracts) {
        _check(`${name}.byArea[${x.area.code}]`, set.byArea(x.area.code) === x);
      }
      for (const e of set.excluded) {
        _check(`${name}.byArea[${e.area}] excluded`, set.byArea(e.area) === null);
      }
      if (set.extracts.length > 0 && set.extracts[0].entries.length > 0) {
        const first = set.extracts[0].entries[0];
        const bySection = set.entriesForSection(first.sectionId);
        const atPath = set.entriesAtPath(first.path);
        _check(
          `${name}.entriesForSection`,
          bySection.length > 0 &&
            bySection.every((e) => e.sectionId === first.sectionId) &&
            bySection[0] === first,
        );
        _check(
          `${name}.entriesAtPath`,
          atPath.length > 0 &&
            atPath.every((e) => e.path === first.path) &&
            atPath[0] === first,
        );
      }
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
}

/**
 * The Stage-A gate (`codespecs_prompt.md` §4, A1–A5) over every case of
 * `codespecs_gate_cases.json`. A case key that is **present** overrides the
 * table default — `schema: null` means no schema, `gate: null` a catalogue
 * without gate tables — so presence is tested with `in`, not with `!= null`.
 */
function testCodeSpecsGate(meta) {
  const table = _readJson('codespecs_gate_cases.json');
  for (const c of table.cases) {
    const name = `codespecs.gate[${c.name}]`;
    try {
      const catalogJson = { ...table.catalog };
      const gate = 'gate' in c ? c.gate : table.gate;
      if (gate !== null && gate !== undefined) {
        catalogJson.gate = gate;
      }
      const schemaYaml = 'schema' in c ? c.schema : table.schema;
      const model = SpecModel.fromJson(c.model != null ? c.model : meta);
      const report = new CodeSpecsGate({
        model,
        document: _documentFromState(c.state),
        catalog: CodeSpecsAreaCatalog.fromJson(catalogJson),
        schema: schemaYaml == null ? null : DocSpecsSchema.fromYamlText(schemaYaml),
      }).run();
      const got = {
        passed: report.passed,
        results: report.results.map((r) => ({
          check: r.check.label,
          ran: r.ran,
          notRunReason: r.notRunReason,
          findings: r.findings.map((f) => ({
            code: f.code,
            location: f.location,
            message: f.message,
          })),
        })),
      };
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
  }
}

/**
 * typed_value_cases.json (decision tspubnondart20 (a): the TypeScript reading
 * is canonical). A case without a `num` key is not checked for num.
 */
function testTypedValues() {
  const table = _readJson('typed_value_cases.json');
  const read = (p, f, x) => {
    const v = p(x);
    return v === null ? null : f(v);
  };
  for (const c of table.cases) {
    const got = {
      input: c.input,
      int: read(somParseInt, somFormatInt, c.input),
      double: read(somParseDouble, somFormatDouble, c.input),
      readable: {
        int: somTypedTextReadable('int', c.input),
        double: somTypedTextReadable('double', c.input),
        num: somTypedTextReadable('num?', c.input),
      },
    };
    if ('num' in c) {
      got.num = read(somParseNum, somFormatNum, c.input);
    }
    _check(
      `typedValues[${JSON.stringify(c.input)}]`,
      _deepEqual(got, c),
      _jsonMismatch(got, c),
    );
  }
}

// ---------------------------------------------------------------------------
// The section-link readers (`link_reader_cases.json` over `links.meta.json`)
// ---------------------------------------------------------------------------

// What the readers return for `model`, in canonical JSON: every class sync,
// every member link, every form-field qualifier, and the `@SameAs` bindings per
// root. Classes by name, fields and form fields in declaration order (the Dart
// test's `linkReadBack`).
function _linkReadBack(model) {
  const names = [...model.classes.keys()].sort();
  const refl = new SpecReflection(model);
  const classes = [];
  const fields = [];
  const formFields = [];
  for (const n of names) {
    const cls = model.classes.get(n);
    const sync = cls.syncedWith;
    if (sync !== null) {
      classes.push({ class: n, syncedWith: sync.toJson() });
    }
  }
  for (const n of names) {
    for (const f of model.classes.get(n).fields) {
      const sync = f.syncedWith;
      const summary = f.summaryOf;
      const derived = f.derivedFrom;
      const extracts = f.extractsLinks;
      const sameAs = f.sameAs;
      if (
        sync === null &&
        summary === null &&
        derived === null &&
        extracts.length === 0 &&
        sameAs === null
      ) {
        continue;
      }
      const row = { class: n, field: f.name };
      if (sync !== null) row.syncedWith = sync.toJson();
      if (summary !== null) row.summaryOf = summary.toJson();
      if (derived !== null) row.derivedFrom = derived.toJson();
      if (extracts.length > 0) row.extractsLinks = extracts.map((e) => e.toJson());
      if (sameAs !== null) row.sameAs = sameAs.toJson();
      fields.push(row);
    }
  }
  for (const n of names) {
    for (const f of model.classes.get(n).fields) {
      for (const ff of f.formFields) {
        if (ff.derivedFrom === null && ff.inverseOf === null && ff.summaryOf === null) {
          continue;
        }
        const row = { class: n, field: f.name, formField: ff.name };
        if (ff.derivedFrom !== null) row.derivedFrom = ff.derivedFrom.toJson();
        if (ff.inverseOf !== null) row.inverseOf = ff.inverseOf.toJson();
        if (ff.summaryOf !== null) row.summaryOf = ff.summaryOf.toJson();
        formFields.push(row);
      }
    }
  }
  const sameAsBindings = [];
  for (const r of model.roots) {
    for (const b of specSameAsBindings(refl, r.type)) {
      sameAsBindings.push(b.toJson());
    }
  }
  return { classes, fields, formFields, sameAsBindings, classCount: model.classes.size };
}

// One place case: the text parsed, then resolved under `anchor` when given.
function _placeCase(refl, c) {
  const place = SpecPlace.tryParse(c.text);
  if (place === null) {
    return { problem: SpecPlaceProblem.MALFORMED };
  }
  if (c.anchor == null) {
    return { parsed: place.toJson() };
  }
  try {
    return { parsed: place.toJson(), resolved: place.resolve(refl, c.anchor).toJson() };
  } catch (e) {
    if (e instanceof SpecPlaceException) {
      return { parsed: place.toJson(), problem: e.problem };
    }
    throw e;
  }
}

// One filter case: the text parsed, resolved under `anchor` when given, and
// matched against `stored` when given.
function _filterCase(refl, c) {
  const filter = SpecPlaceFilter.tryParse(c.text);
  if (filter === null) {
    return { problem: SpecPlaceProblem.MALFORMED };
  }
  const out = { parsed: filter.toJson() };
  if (Array.isArray(c.stored)) {
    out.matches = filter.matches(c.stored.map((v) => String(v)));
  }
  if (c.anchor != null) {
    try {
      out.resolved = filter.resolve(refl, c.anchor).toJson();
    } catch (e) {
      if (e instanceof SpecPlaceException) {
        out.problem = e.problem;
      } else {
        throw e;
      }
    }
  }
  return out;
}

// Whether the reader-case intent `token` holds in the expectation `e` (the
// Dart test's `_readerIntentHolds`); an unknown token is `null`.
function _readerIntentHolds(token, e) {
  const rows = (key) => e[key];
  const fieldHas = (key) => rows('fields').some((r) => key in r);
  const formHas = (key) => rows('formFields').some((r) => key in r);
  switch (token) {
    case 'syncedWith':
      return rows('classes').length > 0;
    case 'syncRelationWhere':
      return rows('classes').some((r) =>
        (r.syncedWith.relations).some((x) => 'where' in x),
      );
    case 'summaryOf':
      return fieldHas('summaryOf');
    case 'summaryOfDocument':
      return rows('fields').some((r) => r.summaryOf != null && 'document' in r.summaryOf);
    case 'derivedFrom':
      return fieldHas('derivedFrom');
    case 'extractsLinksRepeated':
      return rows('fields').some((r) => (r.extractsLinks || []).length > 1);
    case 'sameAs':
      return fieldHas('sameAs');
    case 'formDerivedFrom':
      return formHas('derivedFrom');
    case 'formInverseOf':
      return formHas('inverseOf');
    case 'formSymmetric':
      return rows('formFields').some(
        (r) => r.inverseOf != null && (r.inverseOf.fields || []).includes('@self'),
      );
    case 'formSummaryOf':
      return formHas('summaryOf');
    case 'sameAsHolder':
      return rows('sameAsBindings').some((r) => 'holder' in r);
    case 'loadsUnchanged':
      return (
        e.classCount > 0 &&
        rows('classes').length === 0 &&
        rows('fields').length === 0 &&
        rows('formFields').length === 0 &&
        rows('sameAsBindings').length === 0
      );
    default:
      return null;
  }
}

// Every string a text case's expectation shows: kinds, problems, and
// `matches` / `noMatch` (the Dart test's `_tokens`).
function _linkTokens(e) {
  const out = new Set();
  const walk = (v, key) => {
    if (Array.isArray(v)) {
      for (const x of v) walk(x, null);
    } else if (v !== null && typeof v === 'object') {
      for (const [k, x] of Object.entries(v)) walk(x, k);
    } else if (key === 'matches' && typeof v === 'boolean') {
      out.add(v ? 'matches' : 'noMatch');
    } else if (typeof v === 'string' && (key === 'kind' || key === 'problem')) {
      out.add(v);
    }
  };
  walk(e, null);
  return out;
}

// `link_reader_cases.json`: the typed readers of the link annotations, the
// `@SameAs` holders, an older meta loading unchanged, the place grammar and
// the filter (Dart `section_link_conformance_test.dart`, LRC3 / LRC4), then the
// reader spot checks (LR1–LR4) and `countOf` reading the filter (CO1–CO2).
function testLinkReaders() {
  const meta = _readJson('links.meta.json');
  const table = _readJson('link_reader_cases.json');
  for (const c of table.cases) {
    const name = `links.reader[${c.name}]`;
    try {
      const m = c.model === 'links.meta.json' ? meta : c.meta;
      const got = _linkReadBack(SpecModel.fromJson(m));
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
    for (const token of c.intent) {
      const holds = _readerIntentHolds(token, c.expect);
      _check(
        `links.reader.intent[${c.name}: ${token}]`,
        holds === true,
        holds === null ? 'unknown intent token' : 'does not hold',
      );
    }
  }
  const model = SpecModel.fromJson(meta);
  const refl = new SpecReflection(model);
  const runText = (kind, cases, run) => {
    for (const c of cases) {
      const name = `links.${kind}[${c.name}]`;
      try {
        const got = run(c);
        _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
      } catch (e) {
        _check(name, false, `threw ${String(e)}`);
      }
      const shown = _linkTokens(c.expect);
      for (const token of c.intent) {
        _check(`links.${kind}.intent[${c.name}: ${token}]`, shown.has(token));
      }
    }
  };
  runText('place', table.textCases.places, (c) => _placeCase(refl, c));
  runText('filter', table.textCases.filters, (c) => _filterCase(refl, c));

  // LR1: the class sync is read with its relations.
  const reqs = model.classes.get('Requirements').syncedWith;
  _check(
    'links.LR1.sync',
    reqs !== null &&
      reqs.document === 'Detail' &&
      _deepEqual(reqs.detailOnly, ['REQX']) &&
      _deepEqual(reqs.heldHere, ['REQ.owner']) &&
      reqs.relations.length === 1 &&
      reqs.relations[0].relation === 'subset',
  );
  const crit = model.classes.get('Criteria').syncedWith;
  _check(
    'links.LR1.where',
    crit !== null &&
      crit.relations.length === 1 &&
      crit.relations[0].where === 'CRITE.kind=functional|quality',
  );
  _check('links.LR1.none', model.classes.get('Blueprint').syncedWith === null);

  // LR2: member links and the repeated @ExtractsLinks.
  const req = model.classes.get('Requirement');
  const links = req.fieldNamed('links').extractsLinks;
  _check('links.LR2.modes', _deepEqual(links.map((x) => x.mode), ['generate', 'warn']));
  _check('links.LR2.set', _deepEqual(links[0].set, { 'LNK.linkType': 'namedInText' }));
  _check('links.LR2.copy', req.fieldNamed('abstract').derivedFrom?.kind === 'copy');
  _check(
    'links.LR2.map',
    _deepEqual(req.fieldNamed('prerequisites').derivedFrom?.map, {
      'PRE.ref': 'LNK-REF.ref',
    }),
  );
  _check('links.LR2.noSummary', req.fieldNamed('links').summaryOf === null);

  // LR3: the form-field qualifiers.
  const ff = (cls, field, name) =>
    model.classes.get(cls).fieldNamed(field).formFields.find((f) => f.name === name);
  _check(
    'links.LR3.where',
    ff('Requirement', 'constraints', 'conflictsWith').derivedFrom?.where ===
      'LNK.linkType=conflict',
  );
  _check('links.LR3.symmetric', ff('Link', 'ref', 'ref').inverseOf?.symmetric === true);
  _check(
    'links.LR3.notSymmetric',
    ff('Requirement', 'trace', 'relatedScreens').inverseOf?.symmetric === false,
  );
  _check(
    'links.LR3.summaryDocument',
    ff('Blueprint', 'focus', 'focusScreens').summaryOf?.document === 'Screens',
  );

  // LR4: the real model declares no copy — the acceptance-criteria summary
  // names its criteria instead (S1 has no binding).
  const realRefl = new SpecReflection(_loadSomModel());
  for (const root of ['D00SolutionBlueprint', 'D10QualityAcceptancePlan']) {
    const bindings = specSameAsBindings(realRefl, root);
    _check(
      `links.LR4[${root}]`,
      bindings.length === 0,
      JSON.stringify(bindings.map((b) => b.toJson())),
    );
  }

  // CO1–CO2: countOf reads the filter, `|` included.
  const base = 'BLU/requirements';
  const doc = (settled, total = '3') => {
    const d = new SpecDocument();
    for (const status of ['approved', 'done', 'draft']) {
      const item = d.addListItem(`${base}/REQ-ITEM-LST`);
      d.setFormField(`${item}/content`, 'status', status);
    }
    d.setFormField(`${base}/REQS-SUM`, 'total', total);
    d.setFormField(`${base}/REQS-SUM`, 'settled', settled);
    return d;
  };
  const counts = (d) =>
    validateDocument(model, d)
      .filter((e) => e.code === SpecValidationCode.COUNT_MISMATCH)
      .map((e) => e.path);
  const co = (name, got, want) =>
    _check(name, _deepEqual(got, want), _jsonMismatch(got, want));
  co('links.CO1', counts(doc('2')), []);
  co('links.CO2.settled', counts(doc('3')), [`${base}/REQS-SUM`]);
  co('links.CO2.total', counts(doc('2', '2')), [`${base}/REQS-SUM`]);
}

// ---------------------------------------------------------------------------
// The document set (`document_set_cases.json` over `links.meta.json`)
// ---------------------------------------------------------------------------

// The documents of a case, `[[name, state], …]`, as stores.
function _setDocuments(json) {
  return json.map((e) => {
    const d = new SpecDocument();
    d.loadJson(e[1]);
    return [e[0], d];
  });
}

// One construction case: the set built (from fragments when `fragments`),
// answered as its pairs and roots, or the refusal.
function _setConstructionCase(model, c) {
  const docs = _setDocuments(c.documents);
  try {
    const set =
      c.fragments === true
        ? SpecDocumentSet.fromFragments(model, docs)
        : new SpecDocumentSet(model, docs);
    return {
      blueprintRoot: set.blueprintRoot,
      names: set.names,
      roots: set.roots,
      missingRoots: set.missingRoots,
      pairs: set.pairs.map((p) => p.toJson()),
    };
  } catch (e) {
    if (e instanceof SpecDocumentSetError) {
      return { refused: e.toJson() };
    }
    throw e;
  }
}

let _somModelCache = null;

// The real model, loaded once (11 MB).
function _somModel() {
  if (_somModelCache === null) {
    _somModelCache = _loadSomModel();
  }
  return _somModelCache;
}

// The model a case runs against: an inline one, the real one, or the fixture.
function _setModelOf(fixture, c) {
  if (c.inline !== null && typeof c.inline === 'object') {
    return SpecModel.fromJson(c.inline);
  }
  return c.model === 'som' ? _somModel() : fixture;
}

// One report case: `syncReport` over the documents, optionally scoped.
function _setReportCase(fixture, c) {
  const model = _setModelOf(fixture, c);
  const set = new SpecDocumentSet(model, _setDocuments(c.documents));
  const pairs = Array.isArray(c.pairs) ? c.pairs : null;
  return syncReport(set, { pairs }).toJson();
}

// One rename case: `renameId`, answered as its changes and the report after
// it, or the documents that refused it.
function _setRenameCase(model, c) {
  const set = new SpecDocumentSet(model, _setDocuments(c.documents));
  try {
    const changes = renameId(set, c.from, c.to);
    const after = syncReport(set);
    return {
      changes: changes.map((x) => x.toJson()),
      cleanAfter: after.clean,
      findingsAfter: after.findings.filter((f) => !f.isInfo).length,
    };
  } catch (e) {
    if (e instanceof SpecRenameError) {
      return { refused: e.documents };
    }
    throw e;
  }
}

// Every token a document-set expectation shows (the Dart test's `_setTokens`).
function _setTokens(e) {
  const out = new Set();
  if (e.refused !== null && typeof e.refused === 'object' && !Array.isArray(e.refused)) {
    out.add(e.refused.refusal);
  }
  if (Array.isArray(e.refused)) out.add('refused');
  if (e.pairs != null && e.refused == null) {
    out.add('built');
    if (e.missingRoots.length > 0) out.add('missingRoots');
  }
  if (e.findings != null) {
    if (e.clean === true) out.add('clean');
    if (e.notStarted.length > 0) out.add('notStarted');
    if (e.notStartedPairs.length > 0) out.add('notStartedPairs');
    for (const f of e.findings) {
      out.add(f.code);
      out.add(f.resolution);
    }
    for (const d of e.documentFindings) {
      for (const x of d[1]) out.add(x.code);
    }
  }
  if (e.changes != null && e.changes.length > 0) out.add('renamed');
  return out;
}

// `document_set_cases.json`: construction, reports and renames reproduced from
// their inputs, compared as JSON (Dart `section_link_conformance_test.dart`,
// group `document set`, DSC2); every case shows its intent (DSC3); the real
// model pairs every synced class (DSC4).
function testDocumentSet() {
  const table = _readJson('document_set_cases.json');
  const fixture = SpecModel.fromJson(_readJson(table.model || 'links.meta.json'));
  const run = (group, f) => {
    for (const c of table[group]) {
      const name = `set.${group}[${c.name}]`;
      try {
        const got = JSON.parse(JSON.stringify(f(c)));
        _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
      } catch (e) {
        _check(name, false, `threw ${e instanceof Error ? (e.stack ?? String(e)) : String(e)}`);
      }
      const shown = _setTokens(c.expect);
      for (const token of c.intent) {
        _check(`set.${group}.intent[${c.name}: ${token}]`, shown.has(token));
      }
    }
  };
  run('construction', (c) =>
    _setConstructionCase(c.meta == null ? fixture : SpecModel.fromJson(c.meta), c),
  );
  run('reports', (c) => _setReportCase(fixture, c));
  run('renames', (c) => _setRenameCase(fixture, c));

  // DSC4: the real model pairs every synced class.
  const real = new SpecDocumentSet(_somModel());
  _check('set.DSC4.blueprintRoot', real.blueprintRoot === 'D00SolutionBlueprint', String(real.blueprintRoot));
  _check('set.DSC4.pairs', real.pairs.length === 133, String(real.pairs.length));
}

// ---------------------------------------------------------------------------
// deriveFields (`derive_cases.json` over `links.meta.json`)
// ---------------------------------------------------------------------------

// One derive case: `deriveFields` run twice on the case's document (the
// second run shows idempotence), each as its result, then the findings of
// both tiers on the document after it, and the given document after both
// runs (unchanged on a dry run). The Dart test's `deriveCase`.
function _deriveCase(model, c) {
  const doc = new SpecDocument();
  doc.loadJson(c.state);
  const run = () =>
    deriveFields(model, doc, {
      marked: c.marked ?? true,
      author: c.author ?? null,
      at: c.at ?? null,
      dryRun: c.dryRun ?? false,
      proposeUnbackedRows: c.proposeUnbackedRows ?? true,
      baseline: c.baseline == null ? null : _docOf(c.baseline),
      scope: Array.isArray(c.scope) ? c.scope : null,
    });
  const first = run();
  const second = run();
  const pairs = (errors) =>
    errors.map((e) => ({ path: e.path, code: e.code }));
  return {
    first: first.toJson(),
    second: second.toJson(),
    findingsAfter: pairs(validateDocument(model, second.document)),
    given: doc.toJson(),
  };
}

// Whether the derive-case intent `token` holds (the Dart test's
// `_deriveIntentHolds`); an unknown token is `null`.
// Every row the run added stores an id no position can mean (not
// `<prefix><number>`); the Dart test's `_addedRowsStoreIds`.
function _addedRowsStoreIds(first) {
  const added = (first.changes)
    .filter((x) => x.kind === 'rowAdded')
    .map((x) => x.path);
  const lists = first.document.lists ?? {};
  return (
    added.length > 0 &&
    added.every((p) => {
      const list = p.substring(0, p.lastIndexOf('-'));
      const ids = lists[list] !== undefined ? lists[list].ids : undefined;
      const id = ids !== undefined && ids !== null ? ids[p] : undefined;
      return typeof id === 'string' && !/-[0-9]+$/.test(id);
    })
  );
}

function _deriveIntentHolds(token, c) {
  const e = c.expect;
  const changes = e.first.changes;
  const unresolved = (code) =>
    (e.first.unresolved).some((u) => u.code === code);
  switch (token) {
    case 'nothing':
      return changes.length === 0;
    case 'step1':
    case 'step2':
    case 'step3':
      return changes.some((x) => x.step === Number(token.substring(4)));
    case 'rowAdded':
    case 'rowRemoved':
      return changes.some((x) => x.kind === token);
    case 'marked':
      return changes.some((x) => (x.new).includes('{'));
    case 'clean':
      return e.findingsAfter.length === 0;
    case 'idempotent':
      return e.second.changes.length === 0 && _deepEqual(e.second.document, e.first.document);
    case 'unchanged':
      return _deepEqual(e.given, c.state);
    case 'unmarkable':
    case 'derivedLookupMiss':
    case 'derivedValueUnbacked':
    case 'missingRequiredField':
      return unresolved(token);
    case 'inverseMissing':
      return (e.findingsAfter).some((f) => f.code === 'inverseMissing');
    case 'storedIds':
      return _addedRowsStoreIds(e.first);
    case 'sameAsMismatch':
      return (e.findingsAfter).some((f) => f.code === 'sameAsMismatch');
    case 'inScope':
      return changes.every((x) =>
        (c.scope).some((s) => x.path === s || x.path.startsWith(`${s}/`)),
      );
    case 'precise':
      return (
        changes.length > 0 &&
        changes.every((x) => !/\d\.\d*(0000|9999)\d/.test(x.new))
      );
    default:
      return null;
  }
}

// `derive_cases.json`: every case reproduced from its inputs (Dart
// `section_link_conformance_test.dart`, DRC2) and showing its intent (DRC3).
function testDeriveFields() {
  const table = _readJson('derive_cases.json');
  const model = SpecModel.fromJson(_readJson(table.model || 'links.meta.json'));
  for (const c of table.cases) {
    const name = `derive[${c.name}]`;
    try {
      const got = JSON.parse(JSON.stringify(_deriveCase(model, c)));
      _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
    } catch (e) {
      _check(name, false, `threw ${e instanceof Error ? (e.stack ?? String(e)) : String(e)}`);
    }
    for (const token of c.intent) {
      const holds = _deriveIntentHolds(token, c);
      _check(
        `derive.intent[${c.name}: ${token}]`,
        holds === true,
        holds === null ? 'unknown intent token' : 'does not hold',
      );
    }
  }
}

// ---------------------------------------------------------------------------
// prefill and backfill (`prefill_cases.json`, `backfill_cases.json`)
// ---------------------------------------------------------------------------

// One prefill case: `prefill` run twice for the case's root (the second run
// writes nothing), or its refusal; then the set's report after it. The Dart
// test's `prefillCase`.
function _prefillCase(model, c) {
  const set = new SpecDocumentSet(model, _setDocuments(c.documents));
  const pairs = Array.isArray(c.pairs) ? c.pairs : null;
  const run = () => {
    try {
      return prefill(set, c.root, { name: c.name_ ?? null, pairs, date: c.date ?? null }).toJson();
    } catch (e) {
      if (e instanceof SpecPrefillError) {
        return { refused: e.code };
      }
      throw e;
    }
  };
  const first = run();
  const second = run();
  const after = syncReport(set);
  return {
    first,
    second,
    reportAfter: {
      countsByCode: Array.from(after.countsByCode().entries()).map(([k, v]) => [k, v]),
      notStartedPairs: after.notStartedPairs,
    },
  };
}

// Whether the prefill-case intent `token` holds (the Dart test's
// `_prefillIntentHolds`); an unknown token is `null`.
function _prefillIntentHolds(token, c) {
  const e = c.expect;
  const first = e.first;
  const second = e.second;
  switch (token) {
    case 'created':
      return first.created === true;
    case 'filled':
      return (first.filledPairs ?? []).length > 0;
    case 'skipped':
      return (first.skippedPairs ?? []).length > 0;
    case 'derived':
      return (first.derived?.changes ?? []).length > 0;
    case 'idempotent':
      return (
        second.filledPairs.length === 0 &&
        second.derived.changes.length === 0 &&
        JSON.stringify(second.document) === JSON.stringify(first.document)
      );
    case 'agrees':
      return (e.reportAfter.countsByCode).every((x) => !String(x[0]).startsWith('shared'));
    case 'noBlueprint':
    case 'unknownRoot':
      return first.refused === token;
    default:
      return null;
  }
}

// One backfill case: `backfill` run twice on the case's set (the second run
// shows idempotence), or its refusal; then the set's report after it, and
// the documents as the set holds them after both runs. The Dart test's
// `backfillCase`.
function _backfillCase(fixture, c) {
  const model = _setModelOf(fixture, c);
  const set = new SpecDocumentSet(model, _setDocuments(c.documents));
  const pairs = Array.isArray(c.pairs) ? c.pairs : null;
  const run = () => {
    try {
      return backfill(set, {
        pairs,
        path: c.path ?? null,
        dryRun: c.dryRun ?? false,
        author: c.author ?? null,
        date: c.date ?? null,
      }).toJson();
    } catch (e) {
      if (e instanceof SpecBackfillError) {
        return { refused: e.toJson() };
      }
      throw e;
    }
  };
  const first = run();
  const second = run();
  const after = syncReport(set);
  return {
    first,
    second,
    reportAfter: {
      countsByCode: Array.from(after.countsByCode().entries()).map(([k, v]) => [k, v]),
      clean: after.clean,
    },
    given: set.names.map((n) => [n, set.get(n).toJson()]),
  };
}

// Whether the backfill-case intent `token` holds (the Dart test's
// `_backfillIntentHolds`); an unknown token is `null`.
function _backfillIntentHolds(token, c) {
  const e = c.expect;
  const first = e.first;
  const second = e.second;
  const changes = first.changes ?? [];
  const left = first.left ?? [];
  switch (token) {
    case 'nothing':
      return first.refused == null && changes.length === 0;
    case 'value':
    case 'elementAdded':
    case 'elementRemoved':
    case 'revision':
    case 'derived':
      return changes.some((x) => x.kind === token);
    case 'heldHere':
    case 'mayBeAdded':
    case 'agent':
      return left.some((x) => x.reason === token);
    case 'setHasMarks':
      return first.refused?.code === 'setHasMarks' && first.refused.places.length > 0;
    case 'idempotent':
      return second.changes.length === 0;
    case 'unchanged':
      return JSON.stringify(e.given) === JSON.stringify(c.documents);
    case 'cleanAfter':
      return e.reportAfter.clean === true;
    case 'positional':
      return _blueprintPositional(e);
    case 'copyInHolderOrder':
      return _copyInHolderOrder(e);
    case 'stagesDerived':
      return _stagesDerived(e);
    case 'summaryKept':
      return _summaryKept(e);
    case 'within':
      return (
        changes.length > 0 &&
        changes.every((x) =>
          (c.within).some((s) => (x.path).startsWith(s)),
        )
      );
    case 'authorKept': {
      const authors = _revisionAuthors(e);
      return authors[authors.length - 1] === authors[0];
    }
    case 'unbackedKept':
      return _blueprintValue(
        e,
        'BLU/requirements/REQ-ITEM-LST-1/REQC',
        'conflictsWith',
      ).includes('REQ-IMPORT');
    default:
      return null;
  }
}

// The fixture Blueprint's acceptance criteria and their @SameAs copy.
const _LINKS_HOLDER = 'BLU/acceptance/criteria/CRIT-ITEM-LST';
const _LINKS_COPY = 'BLU/criteriaSummary/criteria/CRIT-ITEM-LST';

// Tom UAM's Blueprint places the stage and summary intents read.
const _UAM_SUMMARY = 'SBP/qualityAndAcceptanceModel/systemQualityGoals/acceptanceCriteria';
const _UAM_PLAN = 'SBP/deliveryTransitionAndRollout/systemStagePlan';
const _UAM_FEATURES = `${_UAM_PLAN}/featurePrioritization/featurePriorityRegister`;
const _UAM_MATRIX = `${_UAM_PLAN}/featurePrioritization/featureStageMatrix`;

// A criterion in short: its first three words.
const _uamShort = (text) => text.split(' ').slice(0, 3).join(' ');

const _UAM_CRITERIA = [
  ['SELF-SERVICE-TENANT', 'A tenant is set up without the vendor.'],
  ['AUDIT-ANSWER', 'An auditor answers who could do what, when.'],
  ['NO-LOCKOUT', 'No administrator locks the tenant out.'],
];

// The Blueprint after a backfill case (the Dart test's `_blueprintPositional`):
// every list numbered `<list>-1 … <list>-n` with its counter at n, and its YAML
// reading back as itself.
function _blueprintPositional(e) {
  const bp = e.given.find((g) => String(g[0]).includes('.sbp.'))[1];
  for (const [list, spec] of Object.entries(bp.lists)) {
    const items = spec.items;
    if (spec.seq !== items.length) {
      return false;
    }
    for (let i = 0; i < items.length; i++) {
      if (items[i] !== `${list}-${i + 1}`) {
        return false;
      }
    }
  }
  const doc = new SpecDocument();
  doc.loadJson(bp);
  const tree = buildSomMetaTree(_somModel(), 'D00SolutionBlueprint');
  const again = yamlDecode(yamlEncode(doc, tree, '1.0'), tree).document;
  return JSON.stringify(again.toJson()) === JSON.stringify(doc.toJson());
}

// The acceptance criteria's copy holds its holder's ids, in its order (the
// Dart test's `_copyInHolderOrder`).
// A document loaded from its JSON form.
function _docOf(json) {
  const d = new SpecDocument();
  d.loadJson(json);
  return d;
}

// The Blueprint after a backfill case (the Dart test's `_revisionAuthors`
// and `_blueprintValue` read it).
function _blueprintAfter(e) {
  return _docOf((e.given).find((g) => String(g[0]).includes('blueprint'))[1]);
}

// The authors of the Blueprint's revision entries after the case, oldest
// first.
function _revisionAuthors(e) {
  const bp = _blueprintAfter(e);
  return bp.listItems('BLU/RVENT-REVS-LST').map((i) => bp.formField(`${i}/content`, 'author') ?? '');
}

// A form field of the Blueprint after the case.
function _blueprintValue(e, path, field) {
  return _blueprintAfter(e).formField(path, field) ?? '';
}

function _copyInHolderOrder(e) {
  const bp = e.given.find((g) => String(g[0]) === 'blueprint')[1];
  const ids = (list) => {
    const spec = bp.lists[list];
    if (spec === undefined) {
      return [];
    }
    const stored = spec.ids ?? {};
    return spec.items.map((i) => String(stored[i]));
  };
  const holder = ids(_LINKS_HOLDER);
  return holder.length > 0 && JSON.stringify(ids(_LINKS_COPY)) === JSON.stringify(holder);
}

// The real model's Blueprint after the case (the Dart test's
// `_givenUamBlueprint`).
function _givenUamBlueprint(e) {
  return _docOf(e.given.find((g) => String(g[0]).includes('.sbp.'))[1]);
}

// Every feature–stage matrix entry carries the target stage of the feature it
// names (the Dart test's `_stagesDerived`).
function _stagesDerived(e) {
  const bp = _givenUamBlueprint(e);
  const stageOf = new Map();
  for (const f of bp.listItems(`${_UAM_FEATURES}/FPE-ITEM-LST`)) {
    stageOf.set(bp.itemSectionId(f), bp.formField(`${f}/FESTAS`, 'targetStage') ?? '');
  }
  const rows = bp.listItems(`${_UAM_MATRIX}/FSM-ITEM-LST`);
  return (
    rows.length > 0 &&
    rows.every((r) => {
      const stage = bp.formField(`${r}/content`, 'stage') ?? '';
      return stage !== '' && stage === stageOf.get(bp.formField(`${r}/content`, 'featureId'));
    })
  );
}

// The acceptance-criteria summary keeps the texts it was given (the Dart
// test's `_summaryKept`).
function _summaryKept(e) {
  const bp = _givenUamBlueprint(e);
  const got = bp
    .listItems(`${_UAM_SUMMARY}/ACSUM-ITEM-LST`)
    .map((i) => bp.formField(`${i}/content`, 'summary') ?? null);
  const want = [..._UAM_CRITERIA].reverse().map(([, s]) => _uamShort(s));
  return JSON.stringify(got) === JSON.stringify(want);
}

// `prefill_cases.json` and `backfill_cases.json`: every case reproduced from
// its inputs, compared as JSON (Dart `section_link_conformance_test.dart`,
// PFC2 / BFC2) and showing its intent (PFC3 / BFC3).
function testPrefillBackfill() {
  const groups = [
    ['prefill', 'prefill_cases.json', _prefillCase, _prefillIntentHolds],
    ['backfill', 'backfill_cases.json', _backfillCase, _backfillIntentHolds],
  ];
  for (const [label, file, kase, holds] of groups) {
    const table = _readJson(file);
    const model = SpecModel.fromJson(_readJson(table.model || 'links.meta.json'));
    for (const c of table.cases) {
      const name = `${label}[${c.name}]`;
      try {
        const got = JSON.parse(JSON.stringify(kase(model, c)));
        _check(name, _deepEqual(got, c.expect), _jsonMismatch(got, c.expect));
      } catch (e) {
        _check(name, false, `threw ${e instanceof Error ? (e.stack ?? String(e)) : String(e)}`);
      }
      for (const token of c.intent) {
        const h = holds(token, c);
        _check(
          `${label}.intent[${c.name}: ${token}]`,
          h === true,
          h === null ? 'unknown intent token' : 'does not hold',
        );
      }
    }
  }
}

// `link_validation_cases.json`: each case's state loaded, then `validateLinks`
// (`errors`) and the whole instance tier (`documentErrors`, `validateDocument`
// with the link checks as its phases 9 and 10), every finding as
// `{path, code}` (Dart `section_link_conformance_test.dart`, LVC2); every case
// shows its intent (LVC3); every link code has a provoking case (LVC4).
function testLinkValidation() {
  const table = _readJson('link_validation_cases.json');
  const model = SpecModel.fromJson(_readJson(table.model || 'links.meta.json'));
  const pairs = (errors) =>
    errors.map((e) => ({ path: e.path, code: e.code }));
  const provoked = new Set();
  for (const c of table.cases) {
    const name = `links.validate[${c.name}]`;
    for (const e of c.errors) {
      provoked.add(e.code);
    }
    try {
      const doc = new SpecDocument();
      doc.loadJson(c.state);
      const errors = pairs(validateLinks(model, doc));
      _check(`${name}.errors`, _deepEqual(errors, c.errors), _jsonMismatch(errors, c.errors));
      const document = pairs(validateDocument(model, doc));
      _check(
        `${name}.documentErrors`,
        _deepEqual(document, c.documentErrors),
        _jsonMismatch(document, c.documentErrors),
      );
      // The tables agree: validateDocument is the instance tier's phases 1 to
      // 8, then validateLinks' findings (phases 9 and 10), then the review
      // annotations.
      const annotations = pairs(new SpecReviewAnnotations(doc).validate());
      const expected = c.documentErrors;
      const phases = expected.length - c.errors.length - annotations.length;
      const agreed = [...expected.slice(0, Math.max(phases, 0)), ...c.errors, ...annotations];
      _check(
        `${name}.agree`,
        phases >= 0 && _deepEqual(agreed, expected),
        _jsonMismatch(agreed, expected),
      );
    } catch (e) {
      _check(name, false, `threw ${String(e)}`);
    }
    const codes = new Set(
      [...c.errors, ...c.documentErrors].map((e) => e.code),
    );
    for (const token of c.intent) {
      _check(
        `links.validate.intent[${c.name}: ${token}]`,
        token === 'clean' ? codes.size === 0 : codes.has(token),
      );
    }
  }
  for (const code of [
    SpecValidationCode.DERIVED_VALUE_MISMATCH,
    SpecValidationCode.DERIVED_LOOKUP_MISS,
    SpecValidationCode.DERIVED_VALUE_UNBACKED,
    SpecValidationCode.DERIVED_ITEM_MISSING,
    SpecValidationCode.DERIVED_ITEM_UNBACKED,
    SpecValidationCode.DUPLICATE_LINK_ROW,
    SpecValidationCode.INVERSE_MISSING,
    SpecValidationCode.EXTRACTED_LINK_MISSING,
    SpecValidationCode.EXTRACTED_LINK_STALE,
    SpecValidationCode.SUMMARY_NOT_IN_DETAIL,
    SpecValidationCode.DETAIL_NOT_IN_SUMMARY,
    SpecValidationCode.SUMMARY_DUPLICATE,
    SpecValidationCode.SAME_AS_MISMATCH,
    SpecValidationCode.LINK_VALUE_PENDING,
  ]) {
    _check(`links.validate.provoked[${code}]`, provoked.has(code));
  }
}

// ---------------------------------------------------------------------------
// The rendition's navigation and generated parts (`link_rendition_cases.json`,
// SOM §11.2, §11.11, §11.12): each case's document rendered with file stem
// `links`, the rendition (its markers deleted or edited where the case says)
// handed to the parser, and the rendition of what it staged.
// ---------------------------------------------------------------------------

// `doc` rendered as its root's rendition.
function _rendition(model, doc, markers = true, generated = true) {
  const root = model.roots.find((r) => doc.hasValuesUnder(r.sectionId ?? r.type));
  if (root === undefined) throw new Error('no root holds a value');
  return new SpecDocumentMarkdown(model, doc, {
    fileStem: 'links',
    linkedMarkers: markers,
    generatedParts: generated,
  }).exportRoot(root);
}

// `markdown` with its `linked` marker paragraphs removed.
function _withoutMarkers(markdown) {
  const lines = markdown.split('\n');
  const out = [];
  for (let i = 0; i < lines.length; i++) {
    if (/^\[.*\]\{\.linked\}$/.test(lines[i])) {
      if (i + 1 < lines.length && lines[i + 1] === '') i++;
      continue;
    }
    out.push(lines[i]);
  }
  return out.join('\n');
}

// One rendition case, as the Dart test's `renditionCase` computes it.
function _renditionCase(fixture, c) {
  const model = _setModelOf(fixture, c);
  const doc = new SpecDocument();
  doc.loadJson(c.state);
  const markers = c.linkedMarkers ?? true;
  const generated = c.generatedParts ?? true;
  const markdown = _rendition(model, doc, markers, generated);
  let given = markdown;
  if (c.dropMarkers === true) given = _withoutMarkers(given);
  for (const [from, to] of (c.edits ?? [])) {
    if (!given.includes(from)) {
      throw new Error(`${c.name}: the rendition has no "${from}"`);
    }
    given = given.replace(from, () => to);
  }
  const parsed = SpecDocument.fromMarkdown(given, model);
  const out = { markdown };
  if (given !== markdown) out.given = given;
  out.rejections = parsed.result.rejections.map((r) => r.reason);
  // The parser stages each Markdown value in its canonical form (SOM §11.7).
  out.parseMatches =
    JSON.stringify(parsed.document.toJson()) ===
    JSON.stringify(specCanonicalValues(model, doc).toJson());
  out.reemitMatches = _rendition(model, parsed.document, markers, generated) === markdown;
  return out;
}

// Whether the rendition-case intent `token` holds in case `c` (the Dart
// test's `_renditionIntentHolds`); an unknown token is `null`.
function _renditionIntentHolds(token, c) {
  const e = c.expect;
  const md = e.markdown;
  const parsed = e.parseMatches === true;
  const reemit = e.reemitMatches === true;
  const edited = e.given !== undefined && e.given !== null;
  const given = edited ? e.given : '';
  switch (token) {
    case 'alsoInHeldThere':
      return /\[Also in \[[^\]]+\]\([^)]+\), held there/.test(md);
    case 'alsoInHeldHere':
      return /\[Also in \[[^\]]+\]\([^)]+\), held here/.test(md);
    case 'heldException':
      return md.includes(' except REQ.owner');
    case 'summaryOf':
      return md.includes(
        'held there except REQ.owner; Summary of [REQ-EXPORT](#REQ-EXPORT)]{.linked}',
      );
    case 'summarisedIn':
      return md.includes('Summarised in [KEY-1](#KEY-1)');
    case 'derivedTwoFields':
      return /Derived from (\[[^\]]+\]\([^)]+\)(,)?)+: \w+, \w+/.test(md);
    case 'extractedFrom':
      return md.includes('[Extracted from [REQD](#REQ-EXPORT/REQD)]{.linked}');
    case 'copyOf':
      return md.includes('[Copy of [CRIT](#CRIT), edit it there]{.linked}');
    case 'copiedTo':
      return md.includes('Copied to [CRIT](#CSUM/CRIT)');
    case 'copyAnchors':
      return md.includes('<a id="CSUM/CRIT/CRIT-SPEED"></a>');
    case 'qualifiedThree':
      return /^#+ <!--\[LNK-REF\]--> <a id="REQ-EXPORT\/LNK-1\/LNK-REF"><\/a> /m.test(md);
    case 'markerRestored':
      return edited && !given.includes('{.linked}') && parsed && reemit;
    case 'handEditDiscarded':
      return edited && given.includes('Copy of [X]') && parsed && reemit;
    case 'emptyMarker':
      return md.includes('[]{.linked}\n\n[To be chosen') && parsed;
    case 'spanKept':
      return JSON.stringify(c.state).includes('{.linked}') && parsed;
    case 'dangling':
      return md.includes(
        '[Also in [BLU REQ-PRESETS](links.blu.tomspecs.md#REQ-PRESETS), held here',
      );
    case 'generatedTrace':
      return md.includes(
        '::: {.derived label="Generated from each requirement\'s traceability; ' +
          'edit it there"}\n\n| Requirement | Use cases | Screens | Data entities | ' +
          'Tests |',
      );
    case 'generatedCoverage':
      return /\| Requirement \| Covered \| By \|\n\| --- \| --- \| --- \|\n\| \[FRE-REQU-TENANT-LIFECYCLE\]\(#FRE-REQU-TENANT-LIFECYCLE\) \| (yes|no) \|/.test(
        md,
      );
    case 'generatedRelationships':
      return md.includes('| Requirement | Dependency | Related requirement |');
    case 'generatedFirst':
      return /^## <!--\[REQCOV\]--> <a id="REQCOV"><\/a> [^\n]*\n\n(\[[^\n]*\]\{\.linked\}\n\n)?::: \{\.derived /m.test(
        md,
      );
    case 'generatedOverview':
      return md.includes('<!--[RO-TRAC]-->') && md.includes('| Requirement | Use cases | Screens |');
    case 'generatedUseCases':
      return md.includes('| [INEN-INTE-UC-02](#INEN-INTE-UC-02) | | [FRE-REQU-TENANT-FEATURES](');
    case 'generatedEditDiscarded':
      return edited && given.includes('| Requirement | Covered |\n') && parsed && reemit;
    case 'noGenerated':
      return !md.includes('{.derived');
    case 'emptyGenerated':
      return md.includes('::: {.derived}\n:::\n\n::: {.derived}\nTraced by hand.\n:::');
    case 'summaryRowLink':
      return (
        md.includes('| <a id="TOP-BETA"></a>[TOP-BETA](#TOP-BETA) |') &&
        md.includes('| <a id="TOP-BETA"></a>TOP-BETA |')
      );
    case 'noMarkers':
      return !md.includes('{.linked}') && md.includes('<a id="REQ-EXPORT/REQD"></a>');
    case 'roundTrip':
      return !edited && parsed && reemit;
    case 'clean':
      return (e.rejections).length === 0;
    default:
      return null;
  }
}

function testLinkRendition() {
  const table = _readJson('link_rendition_cases.json');
  const model = SpecModel.fromJson(_readJson(table.model || 'links.meta.json'));
  for (const c of table.cases) {
    const name = `links.rendition[${c.name}]`;
    try {
      const got = JSON.parse(JSON.stringify(_renditionCase(model, c)));
      for (const k of ['markdown', 'given', 'rejections', 'parseMatches', 'reemitMatches']) {
        _check(`${name}.${k}`, _deepEqual(got[k], c.expect[k]), _jsonMismatch(got[k], c.expect[k]));
      }
      _check(`${name}.keys`, _deepEqual(Object.keys(got).sort(), Object.keys(c.expect).sort()));
    } catch (e) {
      _check(name, false, `threw ${e instanceof Error ? (e.stack ?? String(e)) : String(e)}`);
    }
    for (const token of c.intent) {
      const h = _renditionIntentHolds(token, c);
      _check(
        `links.rendition.intent[${c.name}: ${token}]`,
        h === true,
        h === null ? 'unknown intent token' : 'does not hold',
      );
    }
  }
}

// ---------------------------------------------------------------------------
// A document set rendered together (`set_rendition_cases.json`, SOM §11.11):
// every member `[file, rootSectionId, state]` rendered by
// `renderSpecDocumentSet`, the renditions by file.
// ---------------------------------------------------------------------------

// One set rendition case, as the Dart test's `setRenditionCase` computes it.
function _setRenditionCase(fixture, c) {
  const model = _setModelOf(fixture, c);
  const members = c.members.map(([file, rootId, state]) => {
    const doc = new SpecDocument();
    doc.loadJson(state);
    const root = model.roots.find((r) => (r.sectionId ?? r.type) === rootId);
    if (root === undefined) throw new Error(`no root ${rootId}`);
    return new SpecSetRenditionMember(file, doc, root);
  });
  return Object.fromEntries(renderSpecDocumentSet(model, members));
}

// Every `(file#anchor)` link target of `md` that names a file.
function _foreignLinks(md) {
  const out = [];
  for (const m of md.matchAll(/\]\(([^)#\s]+)#([^)\s]+)\)/g)) out.push([m[1], m[2]]);
  return out;
}

// Whether the set-rendition intent `token` holds in case `c` (the Dart test's
// `_setRenditionIntentHolds`); an unknown token is `null`.
function _setRenditionIntentHolds(token, c) {
  const r = c.expect.renditions;
  const anchors = new Map();
  for (const [file, md] of Object.entries(r)) anchors.set(file, specRenditionAnchors(md));
  const links = [];
  for (const [file, md] of Object.entries(r)) {
    for (const [target, anchor] of _foreignLinks(md)) links.push([file, target, anchor]);
  }
  const blu = r['acme.blu.tomspecs.md'];
  switch (token) {
    case 'namedFiles':
      return links.length > 0 && links.every((l) => Object.prototype.hasOwnProperty.call(r, l[1]));
    case 'noDeadLinks':
      return links.every((l) => anchors.get(l[1])?.has(l[2]) ?? false);
    case 'crossLinks':
      return links.some((l) => l[0] !== l[1]);
    case 'plainWhereMissing':
      return (
        blu !== undefined && blu.includes('DET REQ-PURGE') && !blu.includes('[DET REQ-PURGE]')
      );
    case 'heldOnlyHere':
      return (
        blu !== undefined && blu.includes('[Held only here, not in DET') && !blu.includes('DET REQ-PURGE')
      );
    case 'noForeignLinks':
      return links.length === 0;
    default:
      return null;
  }
}

function testSetRendition() {
  const table = _readJson('set_rendition_cases.json');
  const model = SpecModel.fromJson(_readJson(table.model || 'links.meta.json'));
  for (const c of table.cases) {
    const name = `links.setRendition[${c.name}]`;
    try {
      const got = _setRenditionCase(model, c);
      const want = c.expect.renditions;
      _check(
        `${name}.files`,
        _deepEqual(Object.keys(got).sort(), Object.keys(want).sort()),
        _jsonMismatch(Object.keys(got), Object.keys(want)),
      );
      for (const file of Object.keys(want)) {
        _check(`${name}[${file}]`, got[file] === want[file], _jsonMismatch(got[file], want[file]));
      }
    } catch (e) {
      _check(name, false, `threw ${e instanceof Error ? (e.stack ?? String(e)) : String(e)}`);
    }
    for (const token of c.intent) {
      const h = _setRenditionIntentHolds(token, c);
      _check(
        `links.setRendition.intent[${c.name}: ${token}]`,
        h === true,
        h === null ? 'unknown intent token' : 'does not hold',
      );
    }
  }
}

// The schema tier finds nothing in the markers and generated parts (the Dart
// test's RNC5, real model): each document's findings with navigation equal
// its findings without.
function testRenditionSchemaTier() {
  const cut = _readJson('uam_requirements_cut.json');
  const rsp = new SpecDocument();
  rsp.loadJson(cut.rsp);
  const sbp = new SpecDocument();
  sbp.loadJson(cut.blueprint);
  const isc = new SpecDocument();
  const item = isc.addListItem('ISC/interactionCatalog/INEN-INTE-LST', 'INEN-INTE-UC-01');
  isc.setFormField(`${item}/INTR`, 'relatedRequirements', 'FRE-REQU-TENANT-LIFECYCLE');
  const som = _somModel();
  for (const [doc, schemaName] of [
    [rsp, 'requirements-specification'],
    [sbp, 'solution-blueprint'],
    [isc, 'interaction-scenarios'],
  ]) {
    const name = `links.rendition.schemaTier[${schemaName}]`;
    try {
      const schema = DocSpecsSchema.fromYamlText(
        fs.readFileSync(
          path.join(
            _PKG_ROOT,
            '..',
            'tom_som_dart_v0',
            'schemas',
            schemaName,
            `${schemaName}.1.0.docspecs-schema.yaml`,
          ),
          'utf8',
        ),
      );
      const root = som.roots.find((r) => doc.hasValuesUnder(r.sectionId ?? r.type));
      const findings = (navigation) => {
        const md = new SpecDocumentMarkdown(som, doc, {
          linkedMarkers: navigation,
          generatedParts: navigation,
        }).exportRoot(root);
        return [
          md,
          new DocSpecsValidator(schema, { tomSpecs: true })
            .validateMarkdown(md)
            .map((v) => `${v.rule} ${v.sectionId}`)
            .sort(),
        ];
      };
      const [md, withNav] = findings(true);
      const [, without] = findings(false);
      _check(`${name}.derived`, md.includes('{.derived'));
      _check(name, _deepEqual(withNav, without), _jsonMismatch(withNav, without));
    } catch (e) {
      _check(name, false, `threw ${e instanceof Error ? (e.stack ?? String(e)) : String(e)}`);
    }
  }
}

function main() {
  if (!fs.existsSync(_CORPUS) || !fs.statSync(_CORPUS).isDirectory()) {
    process.stderr.write(`corpus not found at ${_CORPUS}\n`);
    return 2;
  }
  const model = _loadModel();
  const tree = buildSomMetaTree(model);
  testModelMeta(model);
  testStamp(model);
  testEditability();
  testStateRoundTrip();
  testYamlEncode(tree);
  testYamlDecodeRoundTrip(tree);
  testYamlReaderCases(model);
  testYamlReview(model, tree);
  testMarkdownExport(model);
  testMarkdownRoundTrip(model);
  testMarkdownMemoryLanding(model);
  testMarkdownImportRejections(model);
  testMarkdownApply(model);
  testAssembly();
  testAnnotations(model, tree);
  testTeamAnnotations(model, tree);
  testReviewMerge(model);
  testReviewForm(model, tree);
  testInlineMarks(model, tree);
  testChangeMarks(model, tree);
  testValueMarkdown(model);
  testAnswers(model);
  testListMove(model);
  testGenerationUnits(model);
  testImpactWalk();
  testReflection(model);
  testValidation(model);
  testEditor(model);
  testDeprecatedFields();
  testPreambleProse();
  testOperations();
  testSectionId();
  testSchemaId();
  testSerializationOrder();
  // SOM §9 query tier — over the rebuilt fixture (see `_buildFixtureDocument`).
  const fixture = _buildFixtureDocument();
  testFixtureDocument();
  testPatterns();
  testQueries(model, fixture);
  testProjection(model, fixture);
  testCodeSpecsExtract(model, fixture);
  testCodeSpecsRecords();
  testCodeSpecsGate(_readJson('model.meta.json'));
  testCursorScript(model);
  testNodeCreation(model);
  testNodeCreationScript(model);
  testDocSpecs();
  testNotation();
  testStripCases(model);
  testStripMergeCases(model);
  testDocSpecsPath(model);
  testDocSpecsReplace();
  testTypedValues();
  testLinkReaders();
  testLinkValidation();
  testDeriveFields();
  testDocumentSet();
  testPrefillBackfill();
  testLinkRendition();
  testSetRendition();
  testRenditionSchemaTier();
  // Embedded sections (SOM §11.3 rule 7): embedded_cases.json, and the log
  // golden/embedded/javascript.log, byte-equal to golden/embedded/dart.log.
  runEmbeddedTier(_check);
  // The release document PRM and its checks (tom_specs_model_rules.md §2.7)
  // and the heading change ids (SOM §11.2): release_check_cases.json, and the
  // log golden/release/javascript.log, byte-equal to golden/release/dart.log.
  runReleaseTier(_check);
  // Release change marks (SOM §11.9.3, §11.9.5, §11.9.6; SOM §11.2 changes):
  // release_mark_cases.json and change_write_cases.json, and the logs
  // golden/release_marks/javascript.log and golden/change_write/javascript.log,
  // each byte-equal to its dart.log.
  runChangeMarksTier(_check);
  // The release tools on document sets (tom_specs_release_cycles.md): each
  // table of the corpus, and its log golden/<table>/javascript.log, byte-equal
  // to golden/<table>/dart.log.
  runReleaseFolderTier(_check);
  runRoundEndTier(_check);
  runSectionHistoryTier(_check);
  runDiffTier(_check);
  runImpactSetTier(_check);
  runReleaseReportTier(_check);
  runChangeSetTier(_check);
  runThreeWayMergeTier(_check);
  runTakeInTier(_check);
  runReplayTier(_check);
  runSyncCheckTier(_check);
  runDepCheckTier(_check);
  runDepUpdateTier(_check);
  runCandidatesSyncTier(_check);
  runConsolidateTier(_check);
  runMajorBaselineTier(_check);
  runClarificationTier(_check);
  runReleaseViewsTier(_check);
  runDefectCriteriaTier(_check);
  runSectionExtractTier(_check);

  const total = _passed + _failed.length;
  if (_failed.length > 0) {
    process.stdout.write(`FAIL: ${_failed.length}/${total} checks failed\n`);
    for (const f of _failed) {
      process.stdout.write(`  - ${f}\n`);
    }
    return 1;
  }
  process.stdout.write(`OK: ${total} checks passed\n`);
  return 0;
}

// Exported before main runs: the change-write runner reads the strip-merge
// helpers while main replays its cases.
module.exports = { main, _stripOptions, _applyCaseEdits };

if (require.main === module) {
  process.exit(main());
}
