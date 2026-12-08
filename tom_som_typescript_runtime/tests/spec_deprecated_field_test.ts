#!/usr/bin/env node
/**
 * `Field.deprecated`: a form field closed to new values. The model JSON's
 * `deprecated` key reaches `FormFieldSpec` and the meta tree, `SpecEditor`
 * refuses a non-empty value for the field (clearing stays allowed), and
 * `deprecatedFieldFindings` lists a filled one — a warning, never a finding of
 * `validateDocument`. A port of
 * `tom_som_dart_runtime/test/spec_deprecated_field_test.dart`.
 *
 * Build with `tsc`, then run `node dist/tests/spec_deprecated_field_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecDocument,
  SpecEditor,
  SpecModel,
  buildSomMetaTree,
  deprecatedFieldFindings,
  validateDocument,
} from '../src/index';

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

const _REASON = 'the contact belongs to the team register now';

/** The corpus model with `DEMO/DET`'s `contact` field deprecated. */
function _model(): SpecModel {
  const json = JSON.parse(
    fs.readFileSync(path.join(_CORPUS, 'model.meta.json'), 'utf8'),
  );
  for (const f of json.classes.Demo.fields) {
    if (f.sectionId !== 'DET') continue;
    for (const ff of f.formFields) {
      if (ff.name === 'contact') ff.deprecated = _REASON;
    }
  }
  return SpecModel.fromJson(json);
}

function main(): number {
  const model = _model();
  const editor = (d: SpecDocument) => SpecEditor.forModel(d, model);

  // The key reaches the spec and the meta tree.
  const d = new SpecDocument();
  const specs = editor(d).formFields('DEMO/DET');
  _eq('spec.deprecated', specs.find((f) => f.name === 'contact')!.deprecated, _REASON);
  _eq('spec.live', specs.find((f) => f.name === 'owner')!.deprecated, null);
  const tree = buildSomMetaTree(model);
  const det = tree.byId('DET');
  const metaField = det && det.form ? det.form.fields.find((f) => f.name === 'contact') : null;
  _eq('meta.deprecated', metaField ? metaField.deprecated : 'missing', _REASON);

  // The writer refuses a new value, names the reason, and writes nothing.
  let message = '';
  try {
    editor(d).setFormValue('DEMO/DET', 'contact', 'ann@example.org');
  } catch (e) {
    message = String(e);
  }
  _check('refused', message.includes('deprecated') && message.includes(_REASON), message);
  _eq('refused.nothingWritten', d.formField('DEMO/DET', 'contact'), null);

  // A live field is still written.
  editor(d).setFormValue('DEMO/DET', 'owner', 'Bob');
  _eq('live.written', d.formField('DEMO/DET', 'owner'), 'Bob');

  // A document written before the deprecation: a warning, no finding.
  d.setFormField('DEMO/DET', 'contact', 'ann@example.org');
  _eq('warning', deprecatedFieldFindings(model, d), [
    { path: 'DEMO/DET', field: 'contact', value: 'ann@example.org', reason: _REASON },
  ]);
  _eq('noFinding', validateDocument(model, d).map((e) => e.code), []);

  // Clearing stays allowed and ends the warning.
  editor(d).setFormValue('DEMO/DET', 'contact', null);
  _eq('cleared', d.formField('DEMO/DET', 'contact'), null);
  _eq('cleared.noWarning', deprecatedFieldFindings(model, d), []);

  if (_failed.length > 0) {
    console.log(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed`);
    for (const f of _failed) console.log(`  - ${f}`);
    return 1;
  }
  console.log(`OK: ${_passed} checks passed`);
  return 0;
}

process.exit(main());
