#!/usr/bin/env node
/**
 * The positions a place resolves among (`spec_place.ts`, `_positions`) are
 * walked once per model and scope: `validateLinks` resolves a place per link,
 * and a second validation of the same document, which makes a reflection of
 * its own, walks nothing again. The errors are the same both times.
 *
 * Build with `tsc`, then run `node dist/tests/place_positions_memo_test.js`.
 */

import * as fs from 'fs';
import * as path from 'path';

import { SpecDocument, SpecModel, validateLinks } from '../src/index';
import { _specPlacePositionWalks } from '../src/spec_place';

let _passed = 0;
const _failed: string[] = [];

function _check(name: string, ok: boolean, detail = ''): void {
  if (ok) {
    _passed++;
  } else {
    _failed.push(detail ? `${name}: ${detail}` : name);
  }
}

const _CORPUS = path.normalize(
  path.join(__dirname, '..', '..', '..', 'tom_som_conformance', 'corpus'),
);

function _modelOf(): SpecModel {
  return SpecModel.fromJson(
    JSON.parse(fs.readFileSync(path.join(_CORPUS, 'links.meta.json'), 'utf8')),
  );
}

const _cases = (
  JSON.parse(fs.readFileSync(path.join(_CORPUS, 'link_validation_cases.json'), 'utf8')) as {
    cases: Array<{ name: string; state: unknown }>;
  }
).cases;

function _load(state: unknown): SpecDocument {
  const d = new SpecDocument();
  d.loadJson(state);
  return d;
}

const _errors = (model: SpecModel, doc: SpecDocument): string =>
  JSON.stringify(validateLinks(model, doc).map((e) => [e.path, e.code, e.message]));

function main(): number {
  const model = _modelOf();
  const doc = _load(_cases[0].state);

  const before = _specPlacePositionWalks();
  const first = _errors(model, doc);
  const walks = _specPlacePositionWalks() - before;
  _check('the first validation walks the scopes its links resolve under', walks > 0, `walks ${walks}`);

  const again = _specPlacePositionWalks();
  const second = _errors(model, doc);
  _check(
    'a second validation of the same document walks no scope again',
    _specPlacePositionWalks() === again,
    `walks ${_specPlacePositionWalks() - again}`,
  );
  _check('both validations answer the same errors', first === second);

  // Every case of the corpus: one walk per scope, however many links resolve
  // under it, and the answers equal those of a model with nothing cached.
  const shared = _modelOf();
  let total = 0;
  const scopesBefore = _specPlacePositionWalks();
  for (const c of _cases) {
    const fresh = _errors(_modelOf(), _load(c.state));
    const cached = _errors(shared, _load(c.state));
    _check(`${c.name}: the cached positions answer as fresh ones`, fresh === cached);
    total++;
  }
  const sharedWalks = _specPlacePositionWalks() - scopesBefore;
  _check('the corpus was validated', total === _cases.length && total > 0);
  _check('positions are walked at all', sharedWalks > 0);

  // The same corpus on the shared model a second time walks nothing.
  const thirdBefore = _specPlacePositionWalks();
  for (const c of _cases) {
    _errors(shared, _load(c.state));
  }
  _check(
    'a model validated again walks no scope',
    _specPlacePositionWalks() === thirdBefore,
    `walks ${_specPlacePositionWalks() - thirdBefore}`,
  );

  // A model loaded again is a new key: its scopes are walked once more.
  const reloaded = _modelOf();
  const reloadBefore = _specPlacePositionWalks();
  _errors(reloaded, doc);
  _check('a model loaded again walks its scopes', _specPlacePositionWalks() - reloadBefore === walks);

  if (_failed.length > 0) {
    for (const f of _failed) {
      console.log(`FAIL ${f}`);
    }
    console.log(`${_passed} passed, ${_failed.length} failed`);
    return 1;
  }
  console.log(`${_passed} passed`);
  return 0;
}

process.exit(main());
