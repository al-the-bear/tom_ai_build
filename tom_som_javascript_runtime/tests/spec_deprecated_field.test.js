'use strict';

/**
 * `Field.deprecated` in the meta tree: the bridge copies a form field's
 * `deprecated` reason into `SomFormFieldMeta`. The writers' refusal and the
 * `deprecatedFieldFindings` warnings are the shared corpus's
 * (`deprecated_field_cases.json`, run by every runtime's conformance runner);
 * the meta tree is this runtime's own.
 */

const { test } = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');

const { SpecModel, buildSomMetaTree } = require('../tom_som_runtime');

/** The corpus model with `DEMO/DET`'s `contact` and `pattern` deprecated. */
function model() {
  return SpecModel.fromJson(
    JSON.parse(
      fs.readFileSync(
        path.join(
          __dirname,
          '..',
          '..',
          'tom_som_conformance',
          'corpus',
          'deprecated_fields.meta.json',
        ),
        'utf8',
      ),
    ),
  );
}

test('the bridge copies the deprecated reason into the meta tree', () => {
  const det = buildSomMetaTree(model()).byId('DET');
  const field = (name) => det.form.fields.find((f) => f.name === name);
  assert.strictEqual(
    field('contact').deprecated,
    'the contact belongs to the team register now',
  );
  assert.strictEqual(
    field('pattern').deprecated,
    'patterns are stated in the validation rules now',
  );
  assert.strictEqual(field('owner').deprecated, null);
});
