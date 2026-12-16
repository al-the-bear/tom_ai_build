#!/usr/bin/env node
/**
 * `Field.deprecated` in the meta tree: the bridge copies a form field's
 * `deprecated` reason into `SomFormFieldMeta`. The writers' refusal and the
 * `deprecatedFieldFindings` warnings are the shared corpus's
 * (`deprecated_field_cases.json`, run by every runtime's conformance runner);
 * the meta tree is this runtime's own.
 *
 * Build with `tsc`, then run `node dist/tests/spec_deprecated_field_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import { SpecModel, buildSomMetaTree } from '../src/index';

let _passed = 0;
const _failed: string[] = [];

function _check(name: string, ok: boolean, detail = ''): void {
  if (ok) {
    _passed++;
  } else {
    _failed.push(detail ? `${name}: ${detail}` : name);
  }
}

function _eq(name: string, got: unknown, want: unknown): void {
  const g = JSON.stringify(got);
  const w = JSON.stringify(want);
  _check(name, g === w, `got ${g}, want ${w}`);
}

const _CORPUS = path.normalize(
  path.join(__dirname, '..', '..', '..', 'tom_som_conformance', 'corpus'),
);

/** The corpus model with `DEMO/DET`'s `contact` and `pattern` deprecated. */
function _model(): SpecModel {
  return SpecModel.fromJson(
    JSON.parse(
      fs.readFileSync(path.join(_CORPUS, 'deprecated_fields.meta.json'), 'utf8'),
    ),
  );
}

function main(): number {
  const det = buildSomMetaTree(_model()).byId('DET');
  const field = (name: string) =>
    det && det.form ? det.form.fields.find((f) => f.name === name) : undefined;
  _eq(
    'meta.contact',
    field('contact') ? field('contact')!.deprecated : 'missing',
    'the contact belongs to the team register now',
  );
  _eq(
    'meta.pattern',
    field('pattern') ? field('pattern')!.deprecated : 'missing',
    'patterns are stated in the validation rules now',
  );
  _eq('meta.owner', field('owner') ? field('owner')!.deprecated : 'missing', null);

  if (_failed.length > 0) {
    console.log(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed`);
    for (const f of _failed) console.log(`  - ${f}`);
    return 1;
  }
  console.log(`OK: ${_passed} checks passed`);
  return 0;
}

process.exit(main());
