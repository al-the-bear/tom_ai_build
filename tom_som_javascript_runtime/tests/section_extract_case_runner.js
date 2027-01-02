#!/usr/bin/env node
'use strict';

/**
 * The section-extract tier of the conformance corpus (SOM §12.9;
 * `tom_specs_model_rules.md` §9.7.1): `sectionExtract` across the documents
 * of a set. The case file `tom_som_conformance/corpus/section_extract_cases.json`
 * (its model `section_extract.meta.json`, its documents
 * `section_extract/section_extract.iis.tomspecs.yaml` and the release tier's
 * Blueprint `release/release.sbp.tomspecs.yaml`) is built by the Dart
 * reference (`tom_som_dart_runtime/test/section_extract_case_runner.dart`)
 * and replayed here as it replays it: the documents loaded as a set, the
 * extract of `path` of `document` taken with the set when `set` is true,
 * and `{referenced, external, fragments, markdown}` compared with `expect`.
 *
 * Run alone with `node tests/section_extract_case_runner.js`;
 * the conformance runner runs it as one of its tiers.
 */

const fs = require('fs');
const path = require('path');

const { SpecModel, sectionExtract } = require('../tom_som_runtime/index.js');
const { jsonText, parseOrderedJson } = require('../tom_som_runtime/spec_json_schema');
const { ReleaseCaseContext } = require('./release_case_runner');

const _PKG_ROOT = path.dirname(__dirname);
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');

function _get(m, key) {
  return m instanceof Map ? m.get(key) : undefined;
}

/** The outcome of case `c`, as its `expect`. */
function runSectionExtractCase(c, ctx) {
  const files = _get(c, 'documents').map(String);
  const set = ctx.set(files, []);
  const name = String(_get(c, 'document')).split('/').pop();
  const doc = set.get(name);
  const x = sectionExtract(ctx.model, doc, String(_get(c, 'path')), {
    set: _get(c, 'set') === true ? set : null,
  });
  const fragments = new Map();
  for (const f of x.fragments) fragments.set(f.name, f.document.toMarkdown(ctx.model, f.rootType));
  return new Map([
    ['referenced', x.referenced],
    ['external', x.external],
    [
      'fragments',
      x.fragments.map(
        (f) =>
          new Map([
            ['name', f.name],
            ['rootType', f.rootType],
            ['referenced', f.referenced],
          ]),
      ),
    ],
    [
      'markdown',
      new Map([
        ['document', x.document.toMarkdown(ctx.model, set.rootOf(name))],
        ['fragments', fragments],
      ]),
    ],
  ]);
}

/** Replays `section_extract_cases.json`; `check` records each verdict. */
function runSectionExtractTier(check) {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'section_extract_cases.json'), 'utf8'));
  const model = SpecModel.fromJson(
    JSON.parse(fs.readFileSync(path.join(_CORPUS, _get(data, 'model')), 'utf8')),
  );
  const ctx = new ReleaseCaseContext(_CORPUS, model);
  let withFragment = false;
  for (const c of _get(data, 'cases')) {
    const name = `section_extract.${_get(c, 'name')}`;
    let got;
    try {
      got = jsonText(runSectionExtractCase(c, ctx));
    } catch (e) {
      check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
      continue;
    }
    const want = jsonText(_get(c, 'expect'));
    check(name, got === want, `got ${got} want ${want}`);
    if ((_get(_get(c, 'expect'), 'fragments') ?? []).length > 0) withFragment = true;
  }
  check('section_extract.a case takes an entry from another document', withFragment);
}

function main() {
  let passed = 0;
  const failed = [];
  runSectionExtractTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} section extract checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}

module.exports = {
  runSectionExtractCase,
  runSectionExtractTier,
};
