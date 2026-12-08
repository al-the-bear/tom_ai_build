'use strict';

/**
 * `Field.deprecated`: a form field closed to new values. The model JSON's
 * `deprecated` key reaches `FormFieldSpec` and the meta tree, `SpecEditor`
 * refuses a non-empty value for the field (clearing stays allowed), and
 * `deprecatedFieldFindings` lists a filled one — a warning, never a finding of
 * `validateDocument`. Port of the Dart runtime's
 * `test/spec_deprecated_field_test.dart`.
 */

const { test } = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');

const {
  SpecDocument,
  SpecEditor,
  SpecModel,
  buildSomMetaTree,
  deprecatedFieldFindings,
  validateDocument,
} = require('../tom_som_runtime');

const REASON = 'the contact belongs to the team register now';

/** The corpus model with `DEMO/DET`'s `contact` field deprecated. */
function model() {
  const json = JSON.parse(
    fs.readFileSync(
      path.join(__dirname, '..', '..', 'tom_som_conformance', 'corpus', 'model.meta.json'),
      'utf8',
    ),
  );
  for (const f of json.classes.Demo.fields) {
    if (f.sectionId !== 'DET') continue;
    for (const ff of f.formFields) {
      if (ff.name === 'contact') ff.deprecated = REASON;
    }
  }
  return SpecModel.fromJson(json);
}

const m = model();
const editor = (d) => SpecEditor.forModel(d, m);

test('the key reaches the field spec and the meta tree', () => {
  const specs = editor(new SpecDocument()).formFields('DEMO/DET');
  assert.strictEqual(specs.find((f) => f.name === 'contact').deprecated, REASON);
  assert.strictEqual(specs.find((f) => f.name === 'owner').deprecated, null);
  const det = buildSomMetaTree(m).byId('DET');
  assert.strictEqual(det.form.fields.find((f) => f.name === 'contact').deprecated, REASON);
});

test('the writer refuses a new value and writes nothing', () => {
  const d = new SpecDocument();
  assert.throws(
    () => editor(d).setFormValue('DEMO/DET', 'contact', 'ann@example.org'),
    (e) => e.message.includes('deprecated') && e.message.includes(REASON),
  );
  assert.strictEqual(d.formField('DEMO/DET', 'contact'), null);
  editor(d).setFormValue('DEMO/DET', 'owner', 'Bob');
  assert.strictEqual(d.formField('DEMO/DET', 'owner'), 'Bob');
});

test('a filled field is a warning, never a finding, until cleared', () => {
  const d = new SpecDocument();
  d.setFormField('DEMO/DET', 'owner', 'Bob');
  d.setFormField('DEMO/DET', 'contact', 'ann@example.org');
  assert.deepStrictEqual(deprecatedFieldFindings(m, d), [
    { path: 'DEMO/DET', field: 'contact', value: 'ann@example.org', reason: REASON },
  ]);
  assert.deepStrictEqual(validateDocument(m, d), []);
  editor(d).setFormValue('DEMO/DET', 'contact', null);
  assert.strictEqual(d.formField('DEMO/DET', 'contact'), null);
  assert.deepStrictEqual(deprecatedFieldFindings(m, d), []);
});
