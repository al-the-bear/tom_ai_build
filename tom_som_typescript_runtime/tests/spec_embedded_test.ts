#!/usr/bin/env node
/**
 * Embedded sections (SOM §11.3 rule 7): the bundled schemas against their
 * published files, the content definition read from the model, the editor's
 * routing through setEmbedded, the instance tier's warning, a bound
 * document's writers and the writers that carry values over — a port of
 * `tom_som_dart_runtime/test/spec_embedded_test.dart`, plus the key order a
 * JavaScript object would lose. The full behaviour is pinned by
 * `tom_som_conformance/corpus/embedded_cases.json` (embedded_case_runner.ts).
 *
 * Build with `tsc`, then run `node dist/tests/spec_embedded_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SomNode,
  SpecDocument,
  SpecEditor,
  SpecEmbeddedBinding,
  SpecEmbeddedContent,
  SpecEmbeddedException,
  SpecField,
  SpecFieldKind,
  SpecMarkDecision,
  SpecModel,
  SpecReviewAnnotations,
  SpecSchemaResolver,
  SpecValidationCode,
  assembleSpecDocuments,
  buildSomMetaTree,
  embeddedCanonicalText,
  parseEmbeddedYaml,
  specBundledJsonSchemas,
  specEmbeddedContentAt,
  toEmbeddedJson,
  validateDocument,
  writeEmbeddedYaml,
} from '../src/index';

let _passed = 0;
const _failed: string[] = [];
const _skipped: string[] = [];

function _check(name: string, ok: boolean, detail = ''): void {
  if (ok) _passed++;
  else _failed.push(detail ? `${name}: ${detail}` : name);
}

function _eq(name: string, got: unknown, want: unknown): void {
  const g = JSON.stringify(got);
  const w = JSON.stringify(want);
  _check(name, g === w, `got ${g}, want ${w}`);
}

/** Runs `fn`, which must throw a SpecEmbeddedException (with `code`, when
 *  given); answers the exception. */
function _throwsEmbedded(name: string, fn: () => unknown, code?: string): void {
  try {
    fn();
    _check(name, false, 'did not throw');
  } catch (e) {
    _check(
      name,
      e instanceof SpecEmbeddedException && (code === undefined || e.code === code),
      String(e),
    );
  }
}

const _PKG = path.dirname(path.dirname(__dirname));
const _CORPUS = path.normalize(path.join(_PKG, '..', 'tom_som_conformance', 'corpus'));

const depchId =
  'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.0/dependency-change.schema.json';

const model = SpecModel.fromJson(
  JSON.parse(fs.readFileSync(path.join(_CORPUS, 'embedded.meta.json'), 'utf8')),
);

// --- the bundled schemas ------------------------------------------------------

function testBundledSchemas(): void {
  _check('bundled.depch', SpecSchemaResolver.bundledIds.includes(depchId));
  _eq('bundled.count', SpecSchemaResolver.bundledIds.length, 10);
  // The published schemas: the tom_binaries clone beside tom_ai in the agent
  // container. Absent from a checkout without it.
  const published = path.normalize(path.join(_PKG, '..', '..', '..', 'tom_binaries', 'schemas'));
  if (!fs.existsSync(published)) {
    _skipped.push(
      'bundled.byteEqual: the tom_binaries checkout (../../../tom_binaries/schemas) is not ' +
        'reachable — the published files are compared only beside it',
    );
    return;
  }
  for (const [id, text] of Object.entries(specBundledJsonSchemas)) {
    const relative = SpecSchemaResolver.overrideRelativePath(id) as string;
    const file = path.join(published, relative);
    const exists = fs.existsSync(file);
    _check(`bundled.byteEqual[${relative}].exists`, exists, `${file} is missing`);
    if (!exists) continue;
    _check(
      `bundled.byteEqual[${relative}]`,
      Buffer.from(text, 'utf8').equals(fs.readFileSync(file)),
      `${relative} differs from its bundled copy: run ` +
        'tom_som_conformance/tool/bundle_embedded_schemas.dart',
    );
  }
}

// --- the content definition ---------------------------------------------------

function testContentDefinition(): void {
  const def = specEmbeddedContentAt(model, 'EMB/deps/content') as SpecEmbeddedContent;
  _eq('content.schema', def.schema, depchId);
  _eq('content.shape', def.shape, 'list');
  _eq('content.itemKey', def.itemKey, 'id');
  _eq('content.notEmbedded', specEmbeddedContentAt(model, 'EMB/NTS'), null);
  const node = buildSomMetaTree(model).byPath('EMB/deps/content')?.contentType;
  _eq('content.ofMeta', SpecEmbeddedContent.ofMeta(node)?.schema, depchId);

  // An older meta without the embedded fields still loads.
  const older = SpecModel.fromJson({
    metaSchemaVersion: 1,
    modelVersion: 1,
    roots: [{ type: 'R', title: 'R', sectionId: 'R' }],
    classes: {
      R: {
        name: 'R',
        sectionId: 'R',
        fields: [
          {
            name: 'body',
            kind: 'content',
            sectionId: 'BDY',
            contentType: 'Embedded',
            annotations: [
              { name: 'ContentType', arguments: { type: 'Embedded', description: 'x' } },
            ],
          },
        ],
      },
    },
  });
  const olderDef = specEmbeddedContentAt(older, 'R/BDY') as SpecEmbeddedContent;
  _eq('older.schema', olderDef.schema, null);
  _eq('older.shape', olderDef.shape, 'value');
  const meta = buildSomMetaTree(older).byPath('R/BDY')?.contentType;
  _check('older.meta.isEmbedded', meta?.isEmbedded === true);
  _eq('older.meta.schema', meta?.schema, null);
  const doc = new SpecDocument();
  doc.setContent('R/BDY', 'a: 1');
  const found = validateDocument(older, doc);
  _eq('older.validate', found.map((e) => e.code), [SpecValidationCode.EMBEDDED_SCHEMA_NOT_FOUND]);
}

// --- writers -----------------------------------------------------------------

const _messy =
  '- {id: DEP-1, title: t, description: d, status: not-started, ' +
  'item_types: [dependency-change], spec: {provider: PRV-PROV-1, ' +
  'form: fork, interface: X, neededBy: {byContract: phase2}}}';

function testEditor(): void {
  const resolver = new SpecSchemaResolver({ bundled: specBundledJsonSchemas });
  const doc = new SpecDocument();
  const editor = SpecEditor.forModel(doc, model, { schemas: resolver });
  editor.setValue('EMB/deps/content', _messy);
  _check(
    'editor.canonical',
    (doc.content('EMB/deps/content') ?? '').startsWith('- id: DEP-1\n  title: t\n'),
    String(doc.content('EMB/deps/content')),
  );
  _throwsEmbedded(
    'editor.schemaRefused',
    () => editor.setValue('EMB/deps/content', [{ id: 'DEP-1' }]),
    SpecValidationCode.EMBEDDED_SCHEMA,
  );
  _throwsEmbedded('editor.parseRefused', () => editor.setValue('EMB/deps/content', '- [unclosed'));
  editor.setValue('EMB/deps/content', null);
  _eq('editor.cleared', doc.content('EMB/deps/content'), null);
}

function testCommentWarning(): void {
  const doc = new SpecDocument();
  doc.setContent('EMB/count/content', '3 # three');
  const found = validateDocument(model, doc, {
    schemas: new SpecSchemaResolver({ overrideDirs: [], baseDir: _CORPUS }),
  }).filter((e) => e.code === SpecValidationCode.EMBEDDED_COMMENTS);
  _eq('comments.count', found.length, 1);
  _check('comments.isWarning', found[0]?.isWarning === true);
  _eq('comments.line', found[0]?.line, 1);
}

// --- a bound document --------------------------------------------------------

const deps = 'EMB/deps/content';
const settings = 'EMB/settings/content';

function _binding(): SpecEmbeddedBinding {
  return new SpecEmbeddedBinding(model, {
    schemas: new SpecSchemaResolver({
      overrideDirs: [path.join(_CORPUS, 'embedded_schemas')],
    }),
  });
}

function _bound(): SpecDocument {
  const doc = new SpecDocument();
  doc.embeddedBinding = _binding();
  return doc;
}

/** A generated typed facade's content setter, as tom_som_typescript_v0 writes
 *  it. */
class _DepsFacade extends SomNode {
  set content(value: string) {
    this.doc.setContent(`${this.path}/content`, value);
  }
}

function testBound(): void {
  const doc = _bound();
  doc.setContent(deps, _messy);
  _check('bound.canonical', (doc.content(deps) ?? '').startsWith('- id: DEP-1\n  title: t\n'));
  const before = doc.content(deps);
  _throwsEmbedded('bound.schema', () => doc.setContent(deps, '- id: DEP-1'), SpecValidationCode.EMBEDDED_SCHEMA);
  _throwsEmbedded('bound.parse', () => doc.setContent(deps, '- [unclosed'), SpecValidationCode.EMBEDDED_PARSE);
  _eq('bound.unchanged', doc.content(deps), before);
  doc.setContent(deps, '');
  _eq('bound.cleared', doc.content(deps), null);
  // A text value elsewhere is stored as given.
  doc.setContent('EMB/NTS', 'free: text [');
  _eq('bound.text', doc.content('EMB/NTS'), 'free: text [');

  // A typed facade setter goes through it.
  const facadeDoc = _bound();
  const node = new _DepsFacade(facadeDoc, 'EMB/deps');
  node.content = _messy;
  _check('bound.facade', (facadeDoc.content(deps) ?? '').startsWith('- id: DEP-1\n'));
  _throwsEmbedded('bound.facade.refused', () => {
    node.content = '- id: DEP-1';
  });

  // SpecDocument.fromYaml binds a tree with an embedded member.
  const fromYaml = SpecDocument.fromYaml(
    'version: 2\ndocument:\n  EMB EmbeddedDemo:\n    CNT count:\n      content: 3\n',
    buildSomMetaTree(model),
  );
  _check('bound.fromYaml', fromYaml.embeddedBinding !== null);
  _throwsEmbedded('bound.fromYaml.refused', () => fromYaml.setContent(deps, '- [x'));
  fromYaml.setContent(deps, _messy);
  _check('bound.fromYaml.canonical', (fromYaml.content(deps) ?? '').startsWith('- id: DEP-1\n'));

  // A review mark outside a text value is refused.
  const marks = _bound();
  _throwsEmbedded('bound.markOutside', () => marks.setContent(settings, 'mode: safe\n{++retries: 3++}'));
  marks.setContent(settings, 'mode: safe\nnote: an {++expiry++} hook');
  _eq('bound.markInside', marks.content(settings), 'mode: safe\nnote: an {++expiry++} hook');
}

/**
 * The decided text of `settings` fails its schema when the change is accepted
 * (`slow` is no mode) and passes when it is rejected; as stored (a mark
 * opening a value) it is no YAML text at all.
 */
function _marked(): SpecDocument {
  const doc = new SpecDocument();
  doc.setContent(settings, 'mode: {~~safe~>slow~~}\nretries: 3');
  doc.setContent('EMB/NTS', 'An {++added++} word.');
  doc.embeddedBinding = _binding();
  return doc;
}

function testReviewDecisions(): void {
  {
    const doc = _marked();
    const report = new SpecReviewAnnotations(doc).acceptAllMarks();
    _eq('accept.kept', doc.content(settings), 'mode: {~~safe~>slow~~}\nretries: 3');
    _eq('accept.text', doc.content('EMB/NTS'), 'An added word.');
    _eq('accept.refused.path', report.refused.map((r) => r.path), [settings]);
    _eq('accept.refused.code', report.refused.map((r) => r.code), ['embeddedSchema']);
    _eq('accept.applied', report.applied.map((a) => a.path), ['EMB/NTS']);
    _check('accept.json', Array.isArray(report.toJson().refused));
  }
  {
    const doc = _marked();
    const report = new SpecReviewAnnotations(doc).rejectAllMarks();
    _eq('reject.refused', report.refused.map((r) => r.message), []);
    _check('reject.json', !('refused' in report.toJson()));
    _eq('reject.canonical', doc.content(settings), 'mode: safe\nretries: 3');
  }
  {
    const doc = _marked();
    const review = new SpecReviewAnnotations(doc);
    const id = review.listMarks().find((m) => m.path === settings)?.id as string;
    const report = review.decideMarks(
      new Map([[id, SpecMarkDecision.ACCEPT]]),
      { revision: review.revision() },
    );
    _eq('decide.refused', report.refused.map((r) => r.code), ['embeddedSchema']);
    _eq('decide.kept', doc.content(settings), 'mode: {~~safe~>slow~~}\nretries: 3');
    _throwsEmbedded('decide.applyMark', () => review.applyMark({ path: settings, index: 0 }));
    _eq('decide.applyMark.kept', doc.content(settings), 'mode: {~~safe~>slow~~}\nretries: 3');
  }
  {
    const doc = _marked();
    const report = new SpecReviewAnnotations(doc).removeAllAnnotations();
    _eq('remove.refused', report.refused.map((r) => r.path), [settings]);
    _eq('remove.kept', doc.content(settings), 'mode: {~~safe~>slow~~}\nretries: 3');
    _eq('remove.text', doc.content('EMB/NTS'), 'An added word.');
  }
}

// --- the writers that carry values over --------------------------------------

const _LINK_ANNOTATIONS = new Set([
  'SyncedWith',
  'DetailedIn',
  'SameAs',
  'DerivedFrom',
  'SummaryOf',
  'ExtractsLinks',
  'InverseOf',
]);

function _embeddedFieldCount(m: SpecModel): number {
  let n = 0;
  for (const c of m.classes.values()) {
    for (const f of c.fields) if (SpecEmbeddedContent.ofField(f) !== null) n++;
  }
  return n;
}

/** The classes and fields carrying a link annotation from which an embedded
 *  member is reachable, and the list fields whose element is embedded. */
function _linkedReachingEmbedded(m: SpecModel): string[] {
  const memo = new Map<string, boolean>();
  const reaches = (className: string | null): boolean => {
    if (className === null) return false;
    if (memo.has(className)) return memo.get(className) as boolean;
    memo.set(className, false);
    const cls = m.classes.get(className);
    let found = false;
    for (const f of cls?.fields ?? ([] as SpecField[])) {
      if (
        SpecEmbeddedContent.ofField(f) !== null ||
        reaches(f.type) ||
        (f.elementIsComplex && reaches(f.elementType))
      ) {
        found = true;
      }
    }
    memo.set(className, found);
    return found;
  };
  const linked = (annotations: { name: string }[]): boolean =>
    annotations.some((a) => _LINK_ANNOTATIONS.has(a.name));
  const out: string[] = [];
  for (const c of m.classes.values()) {
    if (linked(c.annotations) && reaches(c.name)) out.push(c.name);
    for (const f of c.fields) {
      if (
        (linked(f.annotations) &&
          (SpecEmbeddedContent.ofField(f) !== null || reaches(f.type) || reaches(f.elementType))) ||
        (f.kind === SpecFieldKind.LIST &&
          f.annotation('ContentType')?.argument('type') === 'Embedded')
      ) {
        out.push(`${c.name}.${f.name}`);
      }
    }
  }
  return out;
}

function testCarryOver(): void {
  _eq('canonicalText.reads', embeddedCanonicalText(model, settings, '{b: 1, a: 2}'), 'b: 1\na: 2');
  _eq('canonicalText.parseError', embeddedCanonicalText(model, settings, 'a: [1'), null);
  _eq('canonicalText.notEmbedded', embeddedCanonicalText(model, 'EMB/NTS', '{a: 1}'), null);

  const a = new SpecDocument();
  a.setContent(deps, '- {id: X}');
  const b = new SpecDocument();
  b.setContent('EMB/NTS', 'notes');
  const assembled = assembleSpecDocuments([
    ['a', a],
    ['b', b],
  ]).document as SpecDocument;
  _eq('assembly.verbatim', assembled.content(deps), '- {id: X}');

  // backfill and prefill copy the values of the @SyncedWith / @DetailedIn
  // pairs, deriveFields the places of the link annotations: none of them
  // reaches an embedded member of the model.
  const realMeta = path.normalize(
    path.join(_PKG, '..', 'tom_som_dart_v0', 'meta', 'spec_model.meta.json'),
  );
  if (!fs.existsSync(realMeta)) {
    _skipped.push('carryOver.links: the tom_som_dart_v0 meta is not reachable');
    return;
  }
  const real = SpecModel.fromJson(JSON.parse(fs.readFileSync(realMeta, 'utf8')));
  _check('carryOver.embeddedFields', _embeddedFieldCount(real) > 0);
  _eq('carryOver.links', _linkedReachingEmbedded(real), []);
}

// --- the data model ----------------------------------------------------------

function testKeyOrder(): void {
  // A JavaScript object moves integer-like keys to the front; the data model
  // keeps a mapping as a Map, so the order written is the order read.
  const parsed = parseEmbeddedYaml('b: 1\n"2": two\na: 3');
  _check('order.parsedMap', parsed.value instanceof Map);
  _eq('order.parsed', Array.from((parsed.value as Map<string, unknown>).keys()), ['b', '2', 'a']);
  _eq('order.written', writeEmbeddedYaml(parsed.value), 'b: 1\n"2": two\na: 3');
  // A plain object is taken in its own key order.
  const json = toEmbeddedJson({ b: 1, a: [true, null] }) as Map<string, unknown>;
  _eq('order.plain', Array.from(json.keys()), ['b', 'a']);
  _eq('order.plainWritten', writeEmbeddedYaml({ b: 1, a: [true, null] }), 'b: 1\na:\n  - true\n  - null');
  let threw = false;
  try {
    toEmbeddedJson({ a: new Date(0) });
  } catch (e) {
    threw = e instanceof TypeError;
  }
  _check('order.notJson', threw);
}

function main(): number {
  testBundledSchemas();
  testContentDefinition();
  testEditor();
  testCommentWarning();
  testBound();
  testReviewDecisions();
  testCarryOver();
  testKeyOrder();
  for (const s of _skipped) process.stdout.write(`skipped: ${s}\n`);
  if (_failed.length > 0) {
    process.stdout.write(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed\n`);
    for (const f of _failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${_passed} checks passed\n`);
  return 0;
}

process.exit(main());
