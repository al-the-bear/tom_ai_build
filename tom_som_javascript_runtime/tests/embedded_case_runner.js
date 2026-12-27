#!/usr/bin/env node
'use strict';

/**
 * The embedded-sections tier of the conformance corpus (SOM §11.3 rule 7;
 * DocSpecs specification, *Embedded YAML*):
 * `tom_som_conformance/corpus/embedded_cases.json`, replayed as the Dart
 * reference (`tom_som_dart_runtime/test/embedded_case_runner.dart`) and the
 * TypeScript runner (`tom_som_typescript_runtime/tests/embedded_case_runner.ts`)
 * replay it — each case's outcome against its `expect`, key order aside.
 *
 * This runtime ports the DocSpecs side of embedded sections, so it replays
 * the kinds `parse`, `check`, `resolve`, `docspecs` and `docspecsSchema`.
 * Skipped, each with its reason printed:
 *
 * - the SOM embedded API (`write`, `rewrite`, `setEmbedded`, `embedded`,
 *   `entry`, `validate`, `yaml`, `markdown`, `yamlMarkdown`, `review`,
 *   `boundWrite`): not ported to this runtime;
 * - a case that needs the schema copies bundled with the Dart and TypeScript
 *   runtimes (`resolve-bundled-*`, and a case naming a `$id` that resolves
 *   only through them): this runtime bundles none.
 *
 * Because cases are skipped, the outcome log is not compared with
 * `golden/embedded/dart.log`; the DocSpecs side is held byte for byte by the
 * golden log's `docspecs-invalid` section instead.
 *
 * The case file is read with every JSON object a `Map` in its written order
 * (`parseOrderedJson`), as the TypeScript runner reads it.
 *
 * Run alone with `node tests/embedded_case_runner.js`; the conformance runner
 * runs it as one of its tiers ({@link runEmbeddedTier}).
 */

const fs = require('fs');
const path = require('path');

const {
  DocSpecsSchema,
  DocSpecsValidator,
  SpecEmbeddedContent,
  SpecJsonSchemaChecker,
  SpecSchemaResolver,
  YamlFloat,
  checkEmbeddedYaml,
  parseEmbeddedYaml,
} = require('../tom_som_runtime/index.js');
const { jsonText, parseOrderedJson } = require('../tom_som_runtime/spec_json_schema');

const _PKG_ROOT = path.dirname(__dirname);
const _CORPUS = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance', 'corpus'));

const _PARSER_PREFIX = 'the YAML does not parse: ';

/** The kinds this runtime replays. */
const _REPLAYED_KINDS = new Set(['parse', 'check', 'resolve', 'docspecs', 'docspecsSchema']);

/** Why a case of another kind is skipped. */
const _SOM_API_REASON = 'SOM embedded API: 14_rcy2';

/** Why a case that needs the bundled schema copies is skipped. */
const _BUNDLED_REASON = 'bundled schema copies: 14_rcy2';

function _get(m, key) {
  return m instanceof Map ? m.get(key) : undefined;
}

function _str(m, key) {
  return _get(m, key);
}

function _resolver(c, ctx) {
  const own = _get(c, 'overrideDirs');
  const dirs = Array.isArray(own) ? own : ctx.overrideDirs;
  return new SpecSchemaResolver({
    overrideDirs: dirs.map((d) => `${ctx.corpusDir}/${d}`),
    baseDir: ctx.corpusDir,
  });
}

function _content(json) {
  const v = (key, fallback) => {
    const x = _get(json, key);
    return x === undefined ? fallback : x;
  };
  return new SpecEmbeddedContent({
    mediaType: v('mediaType', null),
    schema: v('schema', null),
    shape: v('shape', 'value'),
    itemKey: v('itemKey', null),
  });
}

function _finding(f) {
  return new Map([
    ['code', f.code],
    ['line', f.line],
    ['message', f.message.startsWith(_PARSER_PREFIX) ? null : f.message],
  ]);
}

function _relative(file, dir) {
  const base = path.resolve(dir) + path.sep;
  const abs = path.resolve(file);
  return abs.startsWith(base) ? abs.slice(base.length).split(path.sep).join('/') : abs;
}

/** The outcome of case `c` (of a replayed kind), in the shape of its `expect`. */
function runEmbeddedCase(c, ctx) {
  const resolver = _resolver(c, ctx);
  switch (_str(c, 'kind')) {
    case 'parse': {
      const p = parseEmbeddedYaml(_str(c, 'text'));
      const out = [['ok', p.ok]];
      if (p.ok) out.push(['value', p.value]);
      if (!p.ok) out.push(['errors', p.errors.map(([, l]) => l)]);
      out.push(['commentLine', p.commentLine]);
      if (_get(c, 'lines') === true && p.ok) out.push(['lines', new Map(p.lines)]);
      return new Map(out);
    }
    case 'check': {
      const firstLine = _get(c, 'firstLine');
      return new Map([
        [
          'findings',
          checkEmbeddedYaml(_str(c, 'text'), _content(_get(c, 'content')), {
            resolver,
            sectionId: _str(c, 'sectionId'),
            firstLine: typeof firstLine === 'number' ? firstLine : 1,
          }).map(_finding),
        ],
      ]);
    }
    case 'docspecs': {
      const schema = DocSpecsSchema.fromYamlText(ctx.docSpecsSchema);
      return new Map([
        [
          'violations',
          new DocSpecsValidator(schema, { schemas: resolver })
            .validateMarkdown(_str(c, 'markdown'))
            .filter((v) => v.rule.startsWith('embedded'))
            .map((v) => new Map([
              ['rule', v.rule],
              ['sectionId', v.sectionId],
              ['line', v.line],
              ['message', v.message.startsWith(_PARSER_PREFIX) ? null : v.message],
              ['warning', v.isWarning],
            ])),
        ],
      ]);
    }
    case 'docspecsSchema':
      try {
        DocSpecsSchema.fromYamlText(_str(c, 'schema'));
        return new Map([['error', null]]);
      } catch (e) {
        return new Map([['error', e instanceof Error ? e.message : String(e)]]);
      }
    case 'resolve': {
      const found = resolver.resolve(_str(c, 'schema'));
      if (found === null) return new Map([['found', false]]);
      const out = [
        ['found', true],
        ['source', found.source],
      ];
      if (found.uri.startsWith('file:')) {
        out.push(['file', _relative(found.file, ctx.corpusDir)]);
      } else {
        out.push(['uri', found.uri]);
      }
      if (found.source === 'override') {
        out.push(['file', _relative(found.file, ctx.corpusDir)]);
      }
      return new Map(out);
    }
    default:
      throw new Error(`unknown case kind ${_str(c, 'kind')}`);
  }
}

/** The schema values case `c` names: its `content`'s, its `schema` (a
 *  `resolve` case), or those of the DocSpecs section types its markdown uses. */
function _namedSchemas(c, ctx) {
  switch (_str(c, 'kind')) {
    case 'check': {
      const s = _get(_get(c, 'content'), 'schema');
      return typeof s === 'string' ? [s] : [];
    }
    case 'resolve':
      return [_str(c, 'schema')];
    case 'docspecs': {
      const markdown = _str(c, 'markdown');
      return DocSpecsSchema.fromYamlText(ctx.docSpecsSchema).sectionTypes
        .filter((t) => t.content != null && markdown.includes(`<!--[${t.prefix}]-->`))
        .map((t) => t.content.schema);
    }
    default:
      return [];
  }
}

/** Whether case `c` expects a schema it names not to be found. */
function _expectsNotFound(c) {
  const expect = _get(c, 'expect');
  if (_str(c, 'kind') === 'resolve') return _get(expect, 'found') === false;
  const list = _get(expect, 'findings') ?? _get(expect, 'violations') ?? [];
  return list.some((f) => (_get(f, 'code') ?? _get(f, 'rule')) === 'embeddedSchemaNotFound');
}

/**
 * Why case `c` is not replayed here, or `null` when it is: another kind (the
 * SOM embedded API), or a case that needs the bundled schema copies — a
 * `resolve-bundled-*` case, or one naming a `$id` that (with the `$ref`s of
 * its schema) does not resolve here though the case expects it to.
 */
function skipReason(c, ctx) {
  if (!_REPLAYED_KINDS.has(_str(c, 'kind'))) return _SOM_API_REASON;
  if (_str(c, 'name').startsWith('resolve-bundled-')) return _BUNDLED_REASON;
  if (_expectsNotFound(c)) return null;
  const resolver = _resolver(c, ctx);
  for (const name of _namedSchemas(c, ctx)) {
    if (!SpecSchemaResolver.isSchemaId(name.trim())) continue;
    const root = resolver.resolve(name);
    if (root === null) return _BUNDLED_REASON;
    if (new SpecJsonSchemaChecker(resolver).missingReference(root, name) !== null) {
      return _BUNDLED_REASON;
    }
  }
  return null;
}

function _num(v) {
  if (typeof v === 'number') return v;
  if (typeof v === 'bigint') return Number(v);
  if (v instanceof YamlFloat) return v.value;
  return null;
}

/** JSON equality, key order aside. */
function _sameJson(a, b) {
  const an = _num(a);
  const bn = _num(b);
  if (an !== null || bn !== null) return an === bn;
  if (Array.isArray(a) && Array.isArray(b)) {
    return a.length === b.length && a.every((x, i) => _sameJson(x, b[i]));
  }
  if (a instanceof Map && b instanceof Map) {
    if (a.size !== b.size) return false;
    for (const [k, v] of a) {
      if (!b.has(k) || !_sameJson(v, b.get(k))) return false;
    }
    return true;
  }
  return (a ?? null) === (b ?? null);
}

/**
 * Replays `embedded_cases.json`: each replayed case against its `expect`.
 * `check(name, ok, detail)` records each verdict, `skip(name, reason)` each
 * case left out. Answers the rules the replayed `docspecs` cases expect.
 */
function runEmbeddedTier(check, skip = () => {}) {
  const file = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'embedded_cases.json'), 'utf8'));
  const baseDir = _get(file, 'baseDir');
  const ctx = {
    corpusDir: typeof baseDir === 'string' ? path.join(_CORPUS, baseDir) : _CORPUS,
    overrideDirs: _get(file, 'overrideDirs'),
    docSpecsSchema: _str(file, 'docspecsSchema'),
  };
  const rules = new Set();
  for (const c of _get(file, 'cases')) {
    const name = `embedded.${_str(c, 'name')}`;
    const reason = skipReason(c, ctx);
    if (reason !== null) {
      skip(name, reason);
      continue;
    }
    let outcome;
    try {
      outcome = runEmbeddedCase(c, ctx);
    } catch (e) {
      check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
      continue;
    }
    const expect = _get(c, 'expect');
    check(name, _sameJson(outcome, expect), `got ${jsonText(outcome)} want ${jsonText(expect)}`);
    if (_str(c, 'kind') === 'docspecs') {
      for (const v of _get(expect, 'violations')) rules.add(_get(v, 'rule'));
    }
  }
  return rules;
}

function main() {
  let passed = 0;
  const failed = [];
  runEmbeddedTier(
    (name, ok, detail = '') => {
      if (ok) passed++;
      else failed.push(detail ? `${name}: ${detail}` : name);
    },
    (name, reason) => process.stdout.write(`SKIP ${name}: ${reason}\n`),
  );
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} embedded checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}

module.exports = { runEmbeddedCase, runEmbeddedTier, skipReason };
