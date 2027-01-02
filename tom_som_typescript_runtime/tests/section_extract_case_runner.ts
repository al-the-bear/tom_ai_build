#!/usr/bin/env node
/**
 * The section-extract tier of the conformance corpus (SOM §12.9;
 * `tom_specs_model_rules.md` §9.7.1; tom_specs rcyfin2): `sectionExtract`
 * across the documents of a set. The case file
 * `tom_som_conformance/corpus/section_extract_cases.json` (model
 * `section_extract.meta.json`; documents
 * `section_extract/section_extract.iis.tomspecs.yaml` and the release tier's
 * Blueprint `release/release.sbp.tomspecs.yaml`) is built by the Dart
 * reference (`tom_som_dart_runtime/test/section_extract_case_runner.dart`)
 * and replayed here as it replays it.
 *
 * A case: `name`; `documents` (the set, corpus files), `document` (the file
 * holding the section), `path`, `set` (whether the other documents are
 * passed); `expect` `{referenced, external, fragments: [{name, rootType,
 * referenced}], markdown: {document, fragments: {name: markdown}}}`.
 *
 * Build with `tsc`, then run `node dist/tests/section_extract_case_runner.js`;
 * the conformance runner runs it as one of its tiers
 * ({@link runSectionExtractTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import { SpecDocument, SpecModel, sectionExtract } from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ReleaseCaseContext } from './release_case_runner';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');

type Json = unknown;
type Case = Map<string, Json>;

function _get(m: Json, key: string): Json {
  return m instanceof Map ? m.get(key) : undefined;
}

function _str(m: Json, key: string): string {
  return _get(m, key) as string;
}

function _strs(v: Json): string[] {
  return Array.isArray(v) ? v.map((x) => String(x)) : [];
}

/** The outcome of case `c`, as its `expect`. */
export function runSectionExtractCase(c: Case, ctx: ReleaseCaseContext): Record<string, unknown> {
  const set = ctx.set(_strs(_get(c, 'documents')), []);
  const name = _str(c, 'document').split('/').pop() as string;
  const doc = set.get(name) as SpecDocument;
  const x = sectionExtract(ctx.model, doc, _str(c, 'path'), {
    set: _get(c, 'set') === true ? set : null,
  });
  const fragmentMarkdown = new Map<string, string>();
  for (const f of x.fragments) {
    fragmentMarkdown.set(f.name, f.document.toMarkdown(ctx.model, f.rootType ?? undefined));
  }
  return {
    referenced: x.referenced,
    external: x.external,
    fragments: x.fragments.map((f) => ({ name: f.name, rootType: f.rootType, referenced: f.referenced })),
    markdown: {
      document: x.document.toMarkdown(ctx.model, set.rootOf(name) ?? undefined),
      fragments: fragmentMarkdown,
    },
  };
}

/** Replays `section_extract_cases.json`; `check` records each verdict. */
export function runSectionExtractTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'section_extract_cases.json'), 'utf8'));
  const model = SpecModel.fromJson(JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8')));
  const ctx = new ReleaseCaseContext(_CORPUS, model);
  const cases = _get(data, 'cases') as Case[];
  let withFragment = false;
  for (const c of cases) {
    const name = `section_extract.${_str(c, 'name')}`;
    let got: string;
    try {
      got = jsonText(runSectionExtractCase(c, ctx));
    } catch (e) {
      check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
      continue;
    }
    const want = jsonText(_get(c, 'expect'));
    check(name, got === want, `got ${got} want ${want}`);
    const fragments = _get(_get(c, 'expect'), 'fragments');
    if (Array.isArray(fragments) && fragments.length > 0) withFragment = true;
  }
  check('section_extract.a case takes an entry from another document', withFragment);
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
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
