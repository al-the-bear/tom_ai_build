'use strict';

/**
 * `sectionExtract` across the documents of a set (SOM §12.9; tom_specs
 * rcyfin2) and `extractBodyDocuments`: an id the section's own document
 * holds no entry of is taken from another document of the set (the
 * Blueprint last), each giving a fragment; `external` lists only the ids no
 * document holds. Over the corpus of `section_extract_cases.json`.
 */

const { test, describe } = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');

const { SpecModel, sectionExtract, extractBodyDocuments } = require('../tom_som_runtime/index.js');
const { ReleaseCaseContext } = require('./release_case_runner');

const _CORPUS = path.join(__dirname, '..', '..', 'tom_som_conformance', 'corpus');
const _SBP = 'release/release.sbp.tomspecs.yaml';
const _PRM = 'release/release.prm.tomspecs.yaml';
const _IIS = 'section_extract/section_extract.iis.tomspecs.yaml';
const _PATH = 'IIS/externalInterfaces/EIE-INTE-LST-1';

function context() {
  const model = SpecModel.fromJson(
    JSON.parse(fs.readFileSync(path.join(_CORPUS, 'section_extract.meta.json'), 'utf8')),
  );
  return new ReleaseCaseContext(_CORPUS, model);
}

/** The first list item of `doc` under the root `prefix`. */
function firstItem(doc, prefix) {
  for (const l of doc.listPaths) {
    if (!l.startsWith(`${prefix}/`)) continue;
    const items = doc.listItems(l);
    if (items.length > 0) return items[0];
  }
  throw new Error(`no list item under ${prefix}`);
}

describe('sectionExtract with a set', () => {
  test('an id of another document becomes a fragment; the rest is external', () => {
    const ctx = context();
    const set = ctx.set([_SBP, _IIS], []);
    const x = sectionExtract(ctx.model, set.get('section_extract.iis.tomspecs.yaml'), _PATH, { set });
    assert.deepStrictEqual(x.referenced, ['IIS/externalInterfaces/EIE-INTE-LST-2']);
    assert.deepStrictEqual(x.external, ['ERR-EXPORT-LIMIT']);
    assert.strictEqual(x.fragments.length, 1);
    const f = x.fragments[0];
    assert.strictEqual(f.name, 'release.sbp.tomspecs.yaml');
    assert.strictEqual(f.rootType, 'D00SolutionBlueprint');
    assert.deepStrictEqual(f.referenced, ['SBP/FPE-ITEM-LST-1']);
    assert.ok(f.document.toMarkdown(ctx.model, f.rootType).includes('Tenant export'));
  });

  test('without the set the id of another document is external', () => {
    const ctx = context();
    const set = ctx.set([_SBP, _IIS], []);
    const x = sectionExtract(ctx.model, set.get('section_extract.iis.tomspecs.yaml'), _PATH);
    assert.deepStrictEqual(x.external, ['FPE-ITEM-1', 'ERR-EXPORT-LIMIT']);
    assert.deepStrictEqual(x.fragments, []);
  });

  test('the Blueprint is looked in last; an id any document holds is not external', () => {
    const ctx = context();
    const set = ctx.set([_SBP, _PRM, _IIS], []);
    const prm = set.get('release.prm.tomspecs.yaml');
    // The release document holds an entry of the Blueprint's feature id and
    // of the error code: both are taken from it, not from the Blueprint.
    const item = firstItem(prm, 'PRM');
    prm.setItemSectionId(item, 'FPE-ITEM-1');
    const x = sectionExtract(ctx.model, set.get('section_extract.iis.tomspecs.yaml'), _PATH, { set });
    assert.deepStrictEqual(x.external, ['ERR-EXPORT-LIMIT']);
    assert.deepStrictEqual(
      x.fragments.map((f) => [f.name, f.referenced]),
      [['release.prm.tomspecs.yaml', [item]]],
    );

    // A second list item holding the error code: nothing is external.
    let second = null;
    for (const l of prm.listPaths) {
      const items = prm.listItems(l);
      if (l.startsWith('PRM/') && items.length > 0 && items[0] !== item && !items.includes(item)) {
        second = items[0];
        break;
      }
    }
    assert.ok(second !== null);
    prm.setItemSectionId(second, 'ERR-EXPORT-LIMIT');
    const y = sectionExtract(ctx.model, set.get('section_extract.iis.tomspecs.yaml'), _PATH, { set });
    assert.deepStrictEqual(y.external, []);
    assert.strictEqual(y.fragments.length, 1);
    assert.deepStrictEqual(new Set(y.fragments[0].referenced), new Set([item, second]));
  });
});

describe('extractBodyDocuments', () => {
  test('a body without a separator is one document', () => {
    assert.deepStrictEqual(extractBodyDocuments('a: 1\n'), ['a: 1\n']);
  });

  test('splits at each line that is --- alone; later blank parts dropped', () => {
    assert.deepStrictEqual(extractBodyDocuments('a: 1\n---\nb: 2\n---\n\n---\n'), ['a: 1\n', 'b: 2\n']);
  });

  test('the first part is kept even when blank; --- inside a line is no separator', () => {
    assert.deepStrictEqual(extractBodyDocuments('---\nb: 2\n'), ['', 'b: 2\n']);
    assert.deepStrictEqual(extractBodyDocuments('a: "--- x"\n ---\n'), ['a: "--- x"\n ---\n']);
  });
});
