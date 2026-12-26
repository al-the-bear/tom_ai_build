#!/usr/bin/env node
/**
 * The write path of a release in work (SOM §11.9.3, *Release change marks*;
 * `src/release/spec_change_marks.ts`): every writer that goes through it
 * writes release change marks naming the context's items, with the heading
 * change ids on the section a value belongs to and no parent. A port of
 * `tom_som_dart_runtime/test/spec_change_marks_test.dart` for the writers this
 * runtime has (it has no answer import, so that group is left out).
 *
 * The writers the corpus does not replay (`backfill`, `prefill`,
 * `deriveFields` over the link fixture, the strip merge) are checked here
 * against their plain runs: the release's text of every value they write is
 * the plain run's value, every value they change holds a release change mark
 * (or lies under an item they added), and every section they change carries
 * the items. The corpus tier (`change_mark_case_runner.ts`) pins the rest
 * byte for byte.
 *
 * Build with `tsc`, then run `node dist/tests/spec_change_marks_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  K_SPEC_PROSE_MEDIA_TYPE,
  SpecBackfillError,
  SpecBackfillResult,
  SpecChangeContext,
  SpecDocument,
  SpecDocumentSet,
  SpecDocumentStrip,
  SpecJsonSchemaChecker,
  SpecModel,
  SpecPrefillError,
  SpecPrefillResult,
  SpecReviewAnnotations,
  SpecSchemaResolver,
  SpecSchemaView,
  SpecStripMerge,
  SpecStripOptions,
  applyInlineMarksText,
  backfill,
  changeMarkText,
  decideAllMarksText,
  deriveFields,
  hasReleaseChangeMarks,
  prefill,
  releaseCleanText,
  specChangeSectionOf,
} from '../src/index';
import { SpecLinkValidator } from '../src/spec_links_validator';
import { specRenamedPath } from '../src/spec_list_order';
import { ChangeMarksContext, changeMarksStores } from './change_mark_case_runner';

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

const _ITEMS = ['CHI-ITEM-9'];
const _AT = '2026-12-07T08:00+01:00';
const _CONTEXT = new SpecChangeContext(_ITEMS, { author: 'agent_spec_author', at: _AT });

const _CORPUS = path.normalize(
  path.join(__dirname, '..', '..', '..', 'tom_som_conformance', 'corpus'),
);
const _SBP_FILE = 'change_marks/change_marks.sbp.tomspecs.yaml';

function _copy(d: SpecDocument): SpecDocument {
  const out = new SpecDocument();
  out.loadJson(d.toJson());
  return out;
}

/** Every value of `d` by `content|path`, `forms|path|field`, `headlines|path`. */
function _values(d: SpecDocument): Map<string, string> {
  const out = new Map<string, string>();
  for (const [k, v] of changeMarksStores(d)) {
    if (k.startsWith('content|') || k.startsWith('forms|') || k.startsWith('headlines|')) {
      out.set(k, v);
    }
  }
  return out;
}

/** The section a value key belongs to. */
function _sectionOfKey(key: string): string {
  const parts = key.split('|');
  return parts[0] === 'headlines' ? parts[1] : specChangeSectionOf(parts[1]);
}

/**
 * Checks `marked` (the release run) against `plain` (the plain run of the
 * same operation) and `before` (the document both started from): the
 * release's text of each value is the plain one's; a changed value holds a
 * release change mark and its section the items, unless it lies under an item
 * the run added; an unchanged value is as it was. A form field in
 * `plainPlaces` (`path#field`: a place following the revision history, a
 * lookup with `newest`) is written plain, as the plain run wrote it. Answers
 * how many values the run marked.
 */
function _checkAgainstPlain(
  before: SpecDocument,
  plain: SpecDocument,
  marked: SpecDocument,
  reason: string,
  renamed: ReadonlyMap<string, string> = new Map(),
  plainPlaces: ReadonlySet<string> = new Set(),
): number {
  const inverse = new Map<string, string>();
  for (const [k, v] of renamed) inverse.set(v, k);
  const forward = new Map<string, string>(renamed);
  const beforeItems = new Set<string>();
  for (const l of before.listPaths) for (const i of before.listItems(l)) beforeItems.add(i);
  const kept = new Set<string>();
  const added = new Set<string>();
  const lists = Array.from(plain.listPaths).sort(
    (a, b) => a.split('/').length - b.split('/').length,
  );
  for (const l of lists) {
    const olds = before.listItems(specRenamedPath(inverse, l));
    const claimed = new Set<string>();
    const match = new Map<string, string>();
    for (const i of plain.listItems(l)) {
      const id = plain.itemSectionId(i);
      const o = olds.filter((x) => id !== null && before.itemSectionId(x) === id);
      if (o.length > 0 && !claimed.has(o[0])) {
        claimed.add(o[0]);
        match.set(i, o[0]);
      }
    }
    for (const i of plain.listItems(l)) {
      if (match.has(i)) continue;
      const o = specRenamedPath(inverse, i);
      if (olds.includes(o) && !claimed.has(o)) {
        claimed.add(o);
        match.set(i, o);
      }
    }
    for (const i of plain.listItems(l)) {
      const o = match.get(i);
      if (o === undefined) {
        added.add(i);
        continue;
      }
      kept.add(o);
      inverse.set(i, o);
      forward.set(o, i);
    }
  }
  const removed = (p: string): boolean =>
    Array.from(beforeItems).some((i) => !kept.has(i) && (p === i || p.startsWith(`${i}/`)));
  const renameKey = (key: string): string => {
    const parts = key.split('|');
    parts[1] = specRenamedPath(forward, parts[1]);
    return parts.join('|');
  };
  const b = new Map<string, string>();
  for (const [k, v] of _values(before)) {
    if (!removed(k.split('|')[1])) b.set(renameKey(k), v);
  }
  const p = _values(plain);
  const m = _values(marked);
  const underAdded = (key: string): boolean => {
    const at = key.split('|')[1];
    return Array.from(added).some((a) => at === a || at.startsWith(`${a}/`));
  };
  let count = 0;
  for (const k of new Set([...b.keys(), ...p.keys(), ...m.keys()])) {
    _eq(`${reason}: ${k} reads as the plain run wrote it`, releaseCleanText(m.get(k) ?? ''), p.get(k) ?? '');
    if ((b.get(k) ?? '') === (p.get(k) ?? '')) {
      _eq(`${reason}: ${k} is unchanged`, m.get(k) ?? null, b.get(k) ?? null);
      continue;
    }
    if (underAdded(k)) continue;
    const parts = k.split('|');
    if (parts[0] === 'forms' && plainPlaces.has(`${parts[1]}#${parts[2]}`)) {
      _eq(`${reason}: ${k} is written plain`, m.get(k) ?? null, p.get(k) ?? null);
      continue;
    }
    // A difference inside fenced code is never marked (SOM §11.9.3): the new
    // text is written plain there, and the heading records the change.
    _check(
      `${reason}: ${k} is marked`,
      hasReleaseChangeMarks(m.get(k) ?? '') || (p.get(k) ?? '').includes('```'),
    );
    const ids = marked.changes(_sectionOfKey(k)) ?? [];
    _check(
      `${reason}: the section of ${k} carries the items`,
      _ITEMS.every((i) => ids.includes(i)),
      JSON.stringify(ids),
    );
    count++;
  }
  // No parent section gets the items for a value of its child.
  const markedLists = Array.from(marked.listPaths);
  const beforeLists = Array.from(before.listPaths);
  for (const s of marked.changesPaths) {
    const own = Array.from(m.keys()).some((k) => _sectionOfKey(k) === s);
    const isList = markedLists.includes(s) || beforeLists.includes(s);
    const isItem = [...markedLists, ...beforeLists].some((l) => marked.listItems(l).includes(s));
    _check(
      `${reason}: ${s} carries change ids for a value of its own`,
      own || isList || isItem || !before.hasValuesUnder(s),
    );
  }
  return count;
}

// eslint-disable-next-line @typescript-eslint/no-explicit-any
function _cases(file: string): any[] {
  return JSON.parse(fs.readFileSync(path.join(_CORPUS, file), 'utf8')).cases;
}

function _documentsFrom(json: unknown[]): Array<[string, SpecDocument]> {
  return json.map((e) => {
    const [name, data] = e as [string, unknown];
    const d = new SpecDocument();
    d.loadJson(data);
    return [name, d];
  });
}

const _linkModel = SpecModel.fromJson(
  JSON.parse(fs.readFileSync(path.join(_CORPUS, 'links.meta.json'), 'utf8')),
);

// --- the document-set writers in a release ---------------------------------

function _backfill(): void {
  let marked = 0;
  for (const c of _cases('backfill_cases.json')) {
    if (c.model != null || c.inline != null) continue;
    const run = (set: SpecDocumentSet, ch: SpecChangeContext | null = null): SpecBackfillResult =>
      backfill(set, {
        pairs: c.pairs ?? null,
        path: c.path ?? null,
        author: c.author ?? null,
        date: c.date ?? null,
        changes: ch,
      });
    const plainSet = new SpecDocumentSet(_linkModel, _documentsFrom(c.documents));
    const markedSet = new SpecDocumentSet(_linkModel, _documentsFrom(c.documents));
    let plain: SpecBackfillResult;
    try {
      plain = run(plainSet);
    } catch (e) {
      if (!(e instanceof SpecBackfillError)) throw e;
      let refused = false;
      try {
        run(markedSet, _CONTEXT);
      } catch (e2) {
        refused = e2 instanceof SpecBackfillError;
      }
      _check(`backfill ${c.name}: refused in a release too`, refused);
      continue;
    }
    const bpName = plainSet.nameOf(plainSet.blueprintRoot as string) as string;
    const before = new Map(_documentsFrom(c.documents)).get(bpName) as SpecDocument;
    const r = run(markedSet, _CONTEXT);
    _eq(`backfill ${c.name}: as many changes`, r.changes.length, plain.changes.length);
    marked += _checkAgainstPlain(before, plain.blueprint, r.blueprint, c.name, plain.renamed);
  }
  _check('backfill marked values', marked > 0, String(marked));
}

function _backfillTwice(): void {
  const c = _cases('backfill_cases.json').find(
    (x) =>
      x.name ===
      'a differing enum value: the Phase 3 value written, plainly, with a revision entry naming the pair',
  );
  const set = new SpecDocumentSet(_linkModel, _documentsFrom(c.documents));
  const first = backfill(set, { date: c.date ?? null, changes: _CONTEXT });
  _check('backfill in a release: changes', first.changes.length > 0);
  const bpName = set.nameOf(set.blueprintRoot as string) as string;
  _check(
    'backfill in a release: only release change marks',
    new SpecReviewAnnotations(set.get(bpName) as SpecDocument).list().every((a) => a.releaseChange),
  );
  const again = _copy(set.get(bpName) as SpecDocument);
  const second = backfill(set, { date: c.date ?? null, changes: _CONTEXT });
  _eq('backfill in a release: a second run writes nothing', second.changes.length, 0);
  _eq(
    'backfill in a release: the Blueprint as it was',
    (set.get(bpName) as SpecDocument).toJson(),
    again.toJson(),
  );
}

function _prefill(): void {
  let created = 0;
  let filled = 0;
  for (const c of _cases('prefill_cases.json')) {
    const run = (set: SpecDocumentSet, ch: SpecChangeContext | null = null): SpecPrefillResult =>
      prefill(set, c.root, {
        name: c.name_ ?? null,
        pairs: c.pairs ?? null,
        date: c.date ?? null,
        changes: ch,
      });
    const plainSet = new SpecDocumentSet(_linkModel, _documentsFrom(c.documents));
    const markedSet = new SpecDocumentSet(_linkModel, _documentsFrom(c.documents));
    let plain: SpecPrefillResult;
    try {
      plain = run(plainSet);
    } catch (e) {
      if (!(e instanceof SpecPrefillError)) throw e;
      continue;
    }
    const r = run(markedSet, _CONTEXT);
    _eq(`prefill ${c.name}: the pairs filled`, r.filledPairs, plain.filledPairs);
    if (r.created) {
      created++;
      _eq(
        `prefill ${c.name}: a created document is plain`,
        Array.from(_values(r.document)).sort(),
        Array.from(_values(plain.document)).sort(),
      );
      const root = (_values(r.document).keys().next().value as string)
        .split('|')[1]
        .split('/')[0];
      _eq(`prefill ${c.name}: its root carries the items`, r.document.changes(root), _ITEMS);
    } else {
      const before = new Map(_documentsFrom(c.documents)).get(r.name) as SpecDocument;
      filled += _checkAgainstPlain(
        before,
        plain.document,
        r.document,
        c.name,
        plain.derived.renamed,
      );
    }
  }
  _check('prefill wrote', created + filled > 0);
}

function _derive(): void {
  let marked = 0;
  for (const c of _cases('derive_cases.json')) {
    const before = new SpecDocument();
    before.loadJson(c.state);
    if (new SpecReviewAnnotations(before).list().length > 0) continue;
    const a = new SpecDocument();
    a.loadJson(c.state);
    const plain = deriveFields(_linkModel, a, { marked: false, at: c.at ?? null });
    const b = new SpecDocument();
    b.loadJson(c.state);
    const r = deriveFields(_linkModel, b, { at: c.at ?? null, changes: _CONTEXT });
    _check(
      `deriveFields ${c.name}: release change marks only`,
      new SpecReviewAnnotations(r.document).list().every((x) => x.releaseChange),
    );
    // A place following the revision history is written plain in a release.
    const history = new SpecLinkValidator(_linkModel, plain.document, {
      readProposed: true,
    }).run().historyPlaces;
    marked += _checkAgainstPlain(
      before,
      plain.document,
      r.document,
      c.name,
      plain.renamed,
      history,
    );
  }
  _check('deriveFields marked values', marked > 0, String(marked));
}

// --- the readable rendition merged back in a release -----------------------

function _strip(): void {
  const ctx = new ChangeMarksContext(
    _CORPUS,
    SpecModel.fromJson(
      JSON.parse(fs.readFileSync(path.join(_CORPUS, 'change_marks.meta.json'), 'utf8')),
    ),
  );
  const original = ctx.load(_SBP_FILE);
  const options = SpecStripOptions.fromNames({ drop: ['comments'] });
  const strip = SpecDocumentStrip.strip(original, options, { model: ctx.model });
  const readable = strip.readable as string;
  const edited = readable.replace(
    'Sessions expire after 30 minutes',
    'Sessions expire after 15 minutes',
  );
  _check('merge: the reading copy edited', edited !== readable);
  const r = SpecStripMerge.merge(original, edited, { model: ctx.model, changes: _CONTEXT });
  _check('merge: ok', r.ok, r.report.join('\n'));
  const doc = r.document as SpecDocument;
  _eq(
    'merge: the edit written as a release change mark',
    doc.content('SBP/SCOPE'),
    'The release covers the export.\n\nSessions expire after ' +
      `{~~ 30 ~> 15 ~~}{@agent_spec_author ${_AT}}{#CHI-ITEM-9} minutes of ` +
      'inactivity.',
  );
  _eq('merge: the section carries the items', doc.changes('SBP/SCOPE'), _ITEMS);
  _eq('merge: no parent gets them', doc.changes('SBP'), null);

  const marked = ctx.load(_SBP_FILE, [
    new Map<string, unknown>([
      ['op', 'content'],
      ['path', 'SBP/SCOPE'],
      ['value', `After {~~ 30 ~> 15 ~~}{@agent_spec_author ${_AT}}{#CHI-ITEM-3} minutes.`],
    ]),
  ]);
  const stripped = (o: SpecStripOptions): string | null =>
    SpecDocumentStrip.strip(marked, o, { model: ctx.model }).document.content('SBP/SCOPE');
  // Dropping the comments accepts it, as any review mark.
  _eq(
    'strip: dropping comments accepts a release change mark',
    stripped(SpecStripOptions.fromNames({ drop: ['comments'] })),
    'After 15 minutes.',
  );
  // Keeping them keeps it whole, its tokens with it.
  _eq(
    'strip: keeping comments keeps it whole',
    stripped(SpecStripOptions.fromNames({ drop: ['editorial'] })),
    marked.content('SBP/SCOPE'),
  );
}

// --- the text level ---------------------------------------------------------

function _textLevel(): void {
  // An edit beside a mark on its line keeps that mark byte for byte, with its
  // own items (SOM §11.9.3, *What a write leaves alone*).
  const line =
    'The release covers the export{++ and the import ++}{#CHI-ITEM-1}. ' +
    'Sessions expire after 30 minutes.';
  const beside = changeMarkText(
    line,
    'The release covers the export and the import. Sessions expire after 20 minutes.',
    { changeItems: ['CHI-ITEM-3'] },
  );
  _eq(
    'an edit beside a mark on its line keeps the mark as written',
    beside.text,
    'The release covers the export{++ and the import ++}{#CHI-ITEM-1}. ' +
      'Sessions expire after {~~ 30 ~> 20 ~~}{#CHI-ITEM-3} minutes.',
  );
  _check('beside: exact', beside.exact);
  _eq(
    'beside: the round original kept',
    applyInlineMarksText(beside.text, { accept: false }),
    applyInlineMarksText(line, { accept: false }),
  );
  // An edit of the mark's own text marks it again, naming both items.
  const own = changeMarkText(
    line,
    'The release covers the export and the upload. Sessions expire after 30 minutes.',
    { changeItems: ['CHI-ITEM-3'] },
  );
  _check('own text: exact', own.exact);
  _check('own text: marked again', !own.text.includes('{++ and the import ++}{#CHI-ITEM-1}'));
  _check('own text: both items', own.text.includes('CHI-ITEM-1') && own.text.includes('CHI-ITEM-3'));
  _eq(
    'own text: the release text',
    releaseCleanText(own.text),
    'The release covers the export and the upload. Sessions expire after 30 minutes.',
  );
  const v = 'After {~~ 30 ~> 15 ~~}{#CHI-ITEM-3} minutes{++ x ++}.';
  _check('accept all leaves it', decideAllMarksText(v, { accept: true }).includes('{#CHI-ITEM-3}'));
  _check('reject all leaves it', decideAllMarksText(v, { accept: false }).includes('{#CHI-ITEM-3}'));
  const d = new SpecDocument();
  d.setContent('A/content', v);
  new SpecReviewAnnotations(d).removeAllAnnotations();
  _eq('remove all keeps its change', d.content('A/content'), 'After 15 minutes x.');

  const e = new SpecDocument();
  e.setContent('A/content', 'After {~~ 30 ~> 15 ~~}{#CHI-ITEM-3} minutes of inactivity.');
  new SpecReviewAnnotations(e).setMarked({
    path: 'A/content',
    text: 'After 15 minutes of user inactivity.',
    author: 'bob',
    at: _AT,
  });
  _eq(
    'a proposal keeps the release change marks',
    e.content('A/content'),
    `After {~~ 30 ~> 15 ~~}{#CHI-ITEM-3} minutes of {++ user ++}{@bob ${_AT}} inactivity.`,
  );

  _check(
    'contentMediaType is an annotation keyword',
    SpecJsonSchemaChecker.annotationKeywords.has('contentMediaType'),
  );
  const id =
    'https://example.org/tom-som-conformance/changetodo/1.0/changetodo.schema.json';
  const resolver = new SpecSchemaResolver({
    bundled: {
      [id]: fs.readFileSync(
        path.join(_CORPUS, 'change_schemas', 'changetodo', '1.0', 'changetodo.schema.json'),
        'utf8',
      ),
    },
  });
  const view = SpecSchemaView.of(resolver, resolver.lookupId(id)!, id);
  const items = view.items as SpecSchemaView;
  _eq('description is prose', items.child('description')?.isProse, true);
  _eq('title is not prose', items.child('title')?.isProse, false);
  _eq(
    'rationale declares text/markdown',
    items.child('details')?.child('rationale')?.contentMediaType,
    K_SPEC_PROSE_MEDIA_TYPE,
  );
}

function main(): number {
  for (const [name, fn] of [
    ['backfill', _backfill],
    ['backfill twice', _backfillTwice],
    ['prefill', _prefill],
    ['deriveFields', _derive],
    ['strip merge', _strip],
    ['text level', _textLevel],
  ] as Array<[string, () => void]>) {
    try {
      fn();
    } catch (e) {
      _check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
    }
  }
  if (_failed.length > 0) {
    process.stdout.write(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed\n`);
    for (const f of _failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${_passed} change-mark checks passed\n`);
  return 0;
}

process.exit(main());
