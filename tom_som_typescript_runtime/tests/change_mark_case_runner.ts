#!/usr/bin/env node
/**
 * The release-change-marks tier of the conformance corpus (SOM §11.9.3
 * *Release change marks*, SOM §11.9.5, SOM §11.9.6 *Release change marks*,
 * SOM §11.2 `changes`): the two case files the Dart reference
 * (`tom_som_dart_runtime/test/change_mark_case_runner.dart`) builds, replayed
 * as it replays them:
 *
 * - `tom_som_conformance/corpus/release_mark_cases.json` — the notation read:
 *   the change-item token parsed, listed, validated, never decided in a
 *   review; log `golden/release_marks/typescript.log`;
 * - `tom_som_conformance/corpus/change_write_cases.json` — the write path
 *   (`SpecChangeWriter`, `changeMarkText`, `specChangeMode`) and the writers
 *   on it; log `golden/change_write/typescript.log`.
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included), and each log against the committed `typescript.log` and byte
 * for byte against `dart.log`. `UPDATE_CHANGE_MARKS=1` rewrites both
 * `typescript.log` files from the outcomes.
 *
 * Both files use the model `change_marks.meta.json`, the documents
 * `change_marks/change_marks.sbp.tomspecs.yaml` and
 * `release/release.prm.tomspecs.yaml`, and the schema folder
 * `change_schemas/`. A case's `edits` (`content`, `formField`, `headline`,
 * `changes`, `embedded`, `removeItem`) are applied plainly, in order, first.
 * The case files are read with every JSON object a `Map` in its written
 * order, so an embedded value keeps its key order.
 *
 * Build with `tsc`, then run `node dist/tests/change_mark_case_runner.js`; the
 * conformance runner runs it as one of its tiers ({@link runChangeMarksTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SomMetaTree,
  SpecChangeContext,
  SpecChangeRefusal,
  SpecChangeWriter,
  SpecDocument,
  SpecDocumentSet,
  SpecEditor,
  SpecEmbeddedBinding,
  SpecEmbeddedException,
  SpecMarkReport,
  SpecModel,
  SpecReviewAnnotationError,
  SpecReviewAnnotationKind,
  SpecReviewAnnotations,
  SpecSchemaResolver,
  SpecDocumentStrip,
  SpecStripMerge,
  SpecStripOptions,
  acceptReleaseChangesText,
  applyInlineMarksText,
  buildSomMetaTree,
  changeMarkText,
  decideAllMarksText,
  hasReleaseChangeMarks,
  rejectReleaseChangesText,
  releaseCleanText,
  removeAnnotationBlocksText,
  renameId,
  specChangeMode,
  specReleaseOfPrm,
  stripAnnotationsText,
  validateDocument,
  yamlEncode,
} from '../src/index';
import type { SpecMarkDecisionValue, SomValue } from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden');

/** The corpus file of the Blueprint the cases write into. */
const _SBP_FILE = 'change_marks/change_marks.sbp.tomspecs.yaml';
/** The corpus file of the release document. */
const _PRM_FILE = 'release/release.prm.tomspecs.yaml';
/** The schema folder of the task register. */
const _SCHEMAS_DIR = 'change_schemas';
/** The log format version of both logs. */
const _LOG_FORMAT = 1;

const _VALIDATION_CODES = new Set([
  'annotationMalformed',
  'changeTokenWithoutMark',
  'changeTokenMalformed',
  'changeItemInvalid',
  'changesMalformed',
  'embeddedSchema',
  'embeddedParse',
]);

type Json = unknown;
type Case = Map<string, Json>;
type Outcome = Map<string, Json>;

function _get(m: Json, key: string): Json {
  return m instanceof Map ? m.get(key) : undefined;
}

function _str(m: Json, key: string): string {
  return _get(m, key) as string;
}

function _optStr(m: Json, key: string): string | null {
  const v = _get(m, key);
  return typeof v === 'string' ? v : null;
}

function _list(v: Json): Json[] {
  return Array.isArray(v) ? v : [];
}

function _escapeRegExp(s: string): string {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function _o(entries: Array<[string, Json]>): Outcome {
  return new Map(entries);
}

/** What every case is replayed with. */
export class ChangeMarksContext {
  /** The schemas: the corpus's `change_schemas/` first. */
  readonly schemas: SpecSchemaResolver;
  private readonly _trees = new Map<string, SomMetaTree>();

  constructor(
    /** The corpus folder. */
    readonly corpusDir: string,
    /** The model of `change_marks.meta.json`. */
    readonly model: SpecModel,
  ) {
    this.schemas = new SpecSchemaResolver({
      overrideDirs: [path.join(corpusDir, _SCHEMAS_DIR)],
    });
  }

  /** The tree of `rootType`. */
  tree(rootType: string): SomMetaTree {
    let t = this._trees.get(rootType);
    if (t === undefined) {
      t = buildSomMetaTree(this.model, rootType);
      this._trees.set(rootType, t);
    }
    return t;
  }

  /** The root type of a document's YAML `text`. */
  rootOf(text: string): string {
    const root = this.model.roots.find((r) =>
      new RegExp(
        `^\\s*${_escapeRegExp(r.sectionId ?? '')} ${_escapeRegExp(r.type)}:`,
        'm',
      ).test(text),
    );
    if (root === undefined) throw new Error('no root of the model');
    return root.type;
  }

  /** The document of the corpus file `file` with `edits` applied. */
  load(file: string, edits: Json = null): SpecDocument {
    const text = fs.readFileSync(path.join(this.corpusDir, file), 'utf8');
    const doc = SpecDocument.fromYaml(text, this.tree(this.rootOf(text)));
    doc.embeddedBinding = null;
    for (const e of _list(edits)) {
      const p = _str(e, 'path');
      switch (_str(e, 'op')) {
        case 'content':
          doc.setContent(p, _str(e, 'value'));
          break;
        case 'formField':
          doc.setFormField(p, _str(e, 'field'), _str(e, 'value'));
          break;
        case 'headline':
          doc.setHeadline(p, _str(e, 'value'));
          break;
        case 'changes':
          doc.setChanges(p, _list(_get(e, 'value')).map((x) => String(x)));
          break;
        case 'embedded':
          doc.setEmbedded(p, _get(e, 'value'), { model: this.model, schemas: this.schemas });
          break;
        case 'removeItem':
          doc.removeListItem(p);
          break;
        default:
          throw new Error(`unknown edit ${_str(e, 'op')}`);
      }
    }
    return doc;
  }
}

/** The store entries of `doc`, flattened (`content|<path>`, `forms|<path>|<field>`, …). */
export function changeMarksStores(doc: SpecDocument): Map<string, string> {
  const out = new Map<string, string>();
  for (const p of doc.contentPaths) out.set(`content|${p}`, doc.content(p) as string);
  for (const p of doc.formPaths) {
    for (const f of doc.formFieldNames(p)) out.set(`forms|${p}|${f}`, doc.formField(p, f) as string);
  }
  for (const p of doc.headlinePaths) out.set(`headlines|${p}`, doc.headline(p) as string);
  for (const p of doc.listPaths) {
    out.set(
      `lists|${p}`,
      doc
        .listItems(p)
        .map((i) => {
          const id = doc.itemSectionId(i);
          return id === null ? i : `${i}=${id}`;
        })
        .join(','),
    );
  }
  for (const p of doc.codeSpecPaths) out.set(`codeSpecs|${p}`, doc.codeSpec(p) as string);
  for (const p of doc.unitsPaths) out.set(`units|${p}`, doc.units(p) as string);
  for (const p of doc.changesPaths) out.set(`changes|${p}`, (doc.changes(p) as string[]).join(','));
  return out;
}

/** The entries `after` changed against `before`, `[key, before, after]`, in key order. */
export function changeMarksDiff(before: Map<string, string>, after: SpecDocument): Json[] {
  const now = changeMarksStores(after);
  const keys = Array.from(new Set([...before.keys(), ...now.keys()])).sort((a, b) =>
    a < b ? -1 : a > b ? 1 : 0,
  );
  const out: Json[] = [];
  for (const k of keys) {
    const b = before.get(k) ?? null;
    const a = now.get(k) ?? null;
    if (b !== a) out.push([k, b, a]);
  }
  return out;
}

function _refusal(e: unknown): Outcome {
  if (e instanceof SpecChangeRefusal) return _o([['refused', e.toJson()]]);
  if (e instanceof SpecReviewAnnotationError) return _o([['error', e.message]]);
  if (e instanceof SpecEmbeddedException) return _o([['error', `${e.code}: ${e.message}`]]);
  if (e instanceof Error && !(e instanceof TypeError)) return _o([['error', e.message]]);
  throw e;
}

/** The outcome of case `c` of `release_mark_cases.json`, as its `expect`. */
export function runReleaseMarkCase(c: Case, ctx: ChangeMarksContext): Outcome {
  const doc = (): SpecDocument => ctx.load(_str(c, 'document'), _get(c, 'edits'));
  switch (_str(c, 'kind')) {
    case 'text': {
      const v = _str(c, 'value');
      let text: string;
      switch (_str(c, 'op')) {
        case 'acceptAll':
          text = decideAllMarksText(v, { accept: true });
          break;
        case 'rejectAll':
          text = decideAllMarksText(v, { accept: false });
          break;
        case 'applyAccept':
          text = applyInlineMarksText(v, { accept: true });
          break;
        case 'applyReject':
          text = applyInlineMarksText(v, { accept: false });
          break;
        case 'applyAcceptSkip':
          text = applyInlineMarksText(v, { accept: true, skipReleaseChanges: true });
          break;
        case 'strip':
          text = stripAnnotationsText(v);
          break;
        case 'acceptRelease':
          text = acceptReleaseChangesText(v);
          break;
        case 'rejectRelease':
          text = rejectReleaseChangesText(v);
          break;
        case 'releaseClean':
          text = releaseCleanText(v);
          break;
        case 'removeBlocks':
          text = removeAnnotationBlocksText(v);
          break;
        default:
          throw new Error(`unknown op ${_str(c, 'op')}`);
      }
      return _o([
        ['text', text],
        ['hasReleaseChanges', hasReleaseChangeMarks(v)],
      ]);
    }
    case 'list': {
      const api = new SpecReviewAnnotations(doc(), { qualifier: 'SBP' });
      return _o([
        ['marks', api.listMarks().map((m) => m.toJson({ team: true }))],
        [
          'annotations',
          api
            .list()
            .filter((a) => a.kind === SpecReviewAnnotationKind.MARK)
            .map((a) => a.toJson({ team: true })),
        ],
        ['counts', api.counts().toJson()],
      ]);
    }
    case 'roundTrip': {
      const d = doc();
      const tree = ctx.tree('D00SolutionBlueprint');
      const yaml = yamlEncode(d, tree);
      const markdown = d.toMarkdown(ctx.model, 'D00SolutionBlueprint');
      const back = SpecDocument.fromMarkdown(markdown, ctx.model).document;
      const again = yamlEncode(back, tree);
      return _o([
        ['yaml', yaml],
        ['markdown', markdown],
        ['again', again === yaml],
      ]);
    }
    case 'validate': {
      const d = doc();
      d.embeddedBinding = new SpecEmbeddedBinding(ctx.model);
      return _o([
        [
          'errors',
          validateDocument(ctx.model, d, { schemas: ctx.schemas })
            .filter((e) => _VALIDATION_CODES.has(e.code))
            .map(
              (e) =>
                new Map<string, Json>([
                  ['path', e.path],
                  ['code', e.code],
                  ['message', e.message],
                ]),
            ),
        ],
      ]);
    }
    case 'decide': {
      const d = doc();
      const before = changeMarksStores(d);
      const context = _get(c, 'context');
      const api = new SpecReviewAnnotations(d, {
        changeWriter:
          context === undefined || context === null
            ? null
            : new SpecChangeWriter(d, _context(context), {
                model: ctx.model,
                schemas: ctx.schemas,
              }),
      });
      let outcome: Outcome;
      try {
        let report: SpecMarkReport;
        switch (_str(c, 'op')) {
          case 'acceptAll':
            report = api.acceptAllMarks({ path: _optStr(c, 'path') });
            break;
          case 'rejectAll':
            report = api.rejectAllMarks({ path: _optStr(c, 'path') });
            break;
          case 'removeAll':
            report = api.removeAllAnnotations();
            break;
          case 'decideMarks': {
            const decisions = new Map<string, SpecMarkDecisionValue>();
            for (const [k, v] of _get(c, 'decisions') as Map<string, Json>) {
              decisions.set(k, v as SpecMarkDecisionValue);
            }
            report = api.decideMarks(decisions, { revision: api.revision() });
            break;
          }
          case 'applyMark':
            api.applyMark({
              path: _str(c, 'path'),
              field: _optStr(c, 'field'),
              index: _get(c, 'index') as number,
              accept: _get(c, 'accept') as boolean,
            });
            report = new SpecMarkReport();
            break;
          default:
            throw new Error(`unknown op ${_str(c, 'op')}`);
        }
        outcome = _o([['report', report.toJson({ team: true })]]);
      } catch (e) {
        outcome = _refusal(e);
      }
      outcome.set('diff', changeMarksDiff(before, d));
      return outcome;
    }
    case 'propose': {
      const d = doc();
      const api = new SpecReviewAnnotations(d);
      let outcome: Outcome;
      try {
        outcome = _o([
          [
            'result',
            api
              .setMarked({
                path: _str(c, 'path'),
                field: _optStr(c, 'field'),
                text: _str(c, 'text'),
                author: _optStr(c, 'author'),
                at: _optStr(c, 'at'),
              })
              .toJson(),
          ],
        ]);
      } catch (e) {
        outcome = _refusal(e);
      }
      outcome.set(
        'marks',
        api.listMarks().map((m) => m.toJson({ team: true })),
      );
      return outcome;
    }
  }
  throw new Error(`unknown case kind ${_str(c, 'kind')}`);
}

function _context(c: Json): SpecChangeContext {
  return new SpecChangeContext(
    _list(_get(c, 'changeItems')).map((x) => String(x)),
    { author: _optStr(c, 'author'), at: _optStr(c, 'at') },
  );
}

/** Applies the writer `op` with `w` (null: the document plainly) to `d`. */
function _writerOp(
  op: Json,
  d: SpecDocument,
  w: SpecChangeWriter | null,
  ctx: ChangeMarksContext,
): Outcome {
  const p = _optStr(op, 'path') as string;
  try {
    switch (_str(op, 'op')) {
      case 'setContent':
        if (w === null) {
          d.setContent(p, _str(op, 'text'));
          return _o([['plain', d.content(p) ?? '']]);
        }
        return _o([['result', w.setContent(p, _str(op, 'text')).toJson()]]);
      case 'setFormField':
        if (w === null) {
          d.setFormField(p, _str(op, 'field'), _str(op, 'text'));
          return _o([['plain', d.formField(p, _str(op, 'field')) ?? '']]);
        }
        return _o([['result', w.setFormField(p, _str(op, 'field'), _str(op, 'text')).toJson()]]);
      case 'setHeadline':
        if (w === null) {
          d.setHeadline(p, _str(op, 'text'));
          return _o([['plain', d.headline(p) ?? '']]);
        }
        return _o([['result', w.setHeadline(p, _str(op, 'text')).toJson()]]);
      case 'markAgainst':
        return _o([
          [
            'result',
            (w as SpecChangeWriter)
              .markAgainst(p, _optStr(op, 'field'), _str(op, 'earlier'))
              .toJson(),
          ],
        ]);
      case 'addListItem': {
        const id = _optStr(op, 'sectionId');
        return _o([
          ['path', w === null ? d.addListItem(p, id) : w.addListItem(p, { sectionId: id })],
        ]);
      }
      case 'removeListItem':
        return _o([['ok', w === null ? d.removeListItem(p) : w.removeListItem(p)]]);
      case 'moveListItem': {
        const toIndex = _get(op, 'toIndex') as number;
        const toList = _optStr(op, 'toList');
        const move =
          w === null
            ? d.moveListItem(ctx.model, p, toIndex, toList)
            : w.moveListItem(ctx.model, p, toIndex, { toList });
        return _o([['path', move.path]]);
      }
      case 'setItemSectionId':
        if (w === null) {
          d.setItemSectionId(p, _str(op, 'sectionId'));
        } else {
          w.setItemSectionId(p, _str(op, 'sectionId'));
        }
        return _o([['ok', true]]);
      case 'clearSection':
        if (w === null) {
          d.removeValuesUnder(p);
        } else {
          w.clearSection(p);
        }
        return _o([['ok', true]]);
      case 'setEmbedded':
        if (w === null) {
          d.setEmbedded(p, _get(op, 'value'), { model: ctx.model, schemas: ctx.schemas });
        } else {
          w.setEmbedded(p, _get(op, 'value'));
        }
        return _o([['text', d.content(p) ?? '']]);
    }
  } catch (e) {
    return _refusal(e);
  }
  throw new Error(`unknown op ${_str(op, 'op')}`);
}

/**
 * The strip options of case `c` (a Map or an object: its `drop`, `unmark`, `appendix`,
 * `appendixReferences`, `headingDivs`), read like Dart's `stripCaseOptions`.
 */
export function stripCaseOptions(c: any): SpecStripOptions {
  // A case read with parseOrderedJson is a Map, one read with JSON.parse an object.
  const g = (k: string): any => (c instanceof Map ? c.get(k) : c[k]);
  return SpecStripOptions.fromNames({
    drop: g('drop') ?? [],
    unmark: g('unmark') ?? [],
    appendix: g('appendix') ?? [],
    appendixReferences: g('appendixReferences') === true,
    headingDivs: g('headingDivs') === true,
  });
}

/**
 * `text` with each `[find, replace]` pair of `edits` applied once (the find
 * occurs exactly once; an empty find replaces an empty text), like Dart's
 * `applyCaseEdits`.
 */
export function applyCaseEdits(text: string, edits: any[] | undefined): string {
  let out = text;
  for (const [find, replace] of edits ?? []) {
    if (find === '') {
      if (out !== '') throw new Error('an empty find needs an empty text');
      out = replace;
      continue;
    }
    const at = out.indexOf(find);
    if (at < 0 || out.indexOf(find, at + 1) >= 0) {
      throw new Error(`the edit "${find}" does not occur exactly once`);
    }
    out = out.substring(0, at) + replace + out.substring(at + find.length);
  }
  return out;
}

/** The outcome of case `c` of `change_write_cases.json`, as its `expect`. */
export function runChangeWriteCase(c: Case, ctx: ChangeMarksContext): Outcome {
  switch (_str(c, 'kind')) {
    case 'text': {
      const r = changeMarkText(_str(c, 'current'), _str(c, 'text'), {
        changeItems: _list(_get(c, 'changeItems')).map((x) => String(x)),
        author: _optStr(c, 'author'),
        changedAt: _optStr(c, 'at'),
      });
      return new Map(Object.entries(r.toJson()));
    }
    case 'mode': {
      const prm = ctx.load(_PRM_FILE, _get(c, 'prmEdits'));
      try {
        return _o([
          [
            'mode',
            specChangeMode(specReleaseOfPrm(ctx.model, prm), {
              allowReleased: _get(c, 'allowReleased') === true,
            }),
          ],
        ]);
      } catch (e) {
        if (!(e instanceof SpecChangeRefusal)) throw e;
        return _o([['refused', e.toJson()]]);
      }
    }
    case 'writer': {
      const d = ctx.load(_str(c, 'document'), _get(c, 'edits'));
      const before = changeMarksStores(d);
      let w: SpecChangeWriter | null;
      let state: string;
      try {
        const prm = _get(c, 'prm');
        const ctxJson = _get(c, 'context');
        if (prm === undefined || prm === null) {
          w = new SpecChangeWriter(d, _context(ctxJson), {
            model: ctx.model,
            schemas: ctx.schemas,
          });
        } else {
          w = SpecChangeWriter.forRelease(
            d,
            specReleaseOfPrm(ctx.model, ctx.load(_PRM_FILE, _get(prm, 'edits'))),
            ctxJson === undefined || ctxJson === null ? null : _context(ctxJson),
            {
              allowReleased: _get(prm, 'allowReleased') === true,
              model: ctx.model,
              schemas: ctx.schemas,
            },
          );
        }
        state = w === null ? 'plain' : 'marked';
      } catch (e) {
        if (!(e instanceof SpecChangeRefusal)) throw e;
        return _o([
          ['writer', 'refused'],
          ['refused', e.toJson()],
          ['outcomes', []],
          ['diff', []],
        ]);
      }
      const outcomes = _list(_get(c, 'ops')).map((op) => _writerOp(op, d, w, ctx));
      return _o([
        ['writer', state],
        ['outcomes', outcomes],
        ['diff', changeMarksDiff(before, d)],
      ]);
    }
    case 'editor': {
      const d = ctx.load(_str(c, 'document'), _get(c, 'edits'));
      const before = changeMarksStores(d);
      const editor = SpecEditor.forModel(d, ctx.model, {
        schemas: ctx.schemas,
        changes: new SpecChangeWriter(d, _context(_get(c, 'context')), {
          model: ctx.model,
          schemas: ctx.schemas,
        }),
      });
      const outcomes: Outcome[] = [];
      for (const op of _list(_get(c, 'ops'))) {
        const p = _str(op, 'path');
        try {
          switch (_str(op, 'op')) {
            case 'setValue':
              editor.setValue(p, _get(op, 'value') as SomValue);
              outcomes.push(_o([['ok', true]]));
              break;
            case 'setFormValue':
              editor.setFormValue(p, _str(op, 'field'), _get(op, 'value') as SomValue);
              outcomes.push(_o([['ok', true]]));
              break;
            case 'setHeadline':
              editor.setHeadline(p, _optStr(op, 'value'));
              outcomes.push(_o([['ok', true]]));
              break;
            case 'addListItem':
              outcomes.push(_o([['path', editor.addListItem(p, _optStr(op, 'sectionId'))]]));
              break;
            case 'removeListItem':
              outcomes.push(_o([['ok', editor.removeListItem(p)]]));
              break;
            case 'moveListItem':
              outcomes.push(
                _o([
                  [
                    'path',
                    editor.moveListItem(p, _get(op, 'toIndex') as number, {
                      toList: _optStr(op, 'toList'),
                    }).path,
                  ],
                ]),
              );
              break;
            case 'clearSection':
              editor.clearSection(p);
              outcomes.push(_o([['ok', true]]));
              break;
            default:
              throw new Error(`unknown op ${_str(op, 'op')}`);
          }
        } catch (e) {
          if (!(e instanceof SpecChangeRefusal)) throw e;
          outcomes.push(_o([['refused', e.toJson()]]));
        }
      }
      return _o([
        ['outcomes', outcomes],
        ['diff', changeMarksDiff(before, d)],
      ]);
    }
    case 'annotations': {
      const d = ctx.load(_str(c, 'document'), _get(c, 'edits'));
      const before = changeMarksStores(d);
      const api = new SpecReviewAnnotations(d, {
        changeWriter: new SpecChangeWriter(d, _context(_get(c, 'context')), {
          model: ctx.model,
          schemas: ctx.schemas,
        }),
      });
      const outcomes: Outcome[] = [];
      for (const op of _list(_get(c, 'ops'))) {
        try {
          const r =
            _str(op, 'op') === 'setMarked'
              ? api.setMarked({
                  path: _str(op, 'path'),
                  field: _optStr(op, 'field'),
                  text: _str(op, 'text'),
                })
              : api.markAgainst({
                  path: _str(op, 'path'),
                  field: _optStr(op, 'field'),
                  earlier: _str(op, 'earlier'),
                });
          outcomes.push(_o([['result', r.toJson()]]));
        } catch (e) {
          if (!(e instanceof SpecChangeRefusal)) throw e;
          outcomes.push(_o([['refused', e.toJson()]]));
        }
      }
      return _o([
        ['outcomes', outcomes],
        ['diff', changeMarksDiff(before, d)],
      ]);
    }
    case 'adopt': {
      const d = ctx.load(_str(c, 'document'), _get(c, 'edits'));
      const before = changeMarksStores(d);
      const view = SpecChangeWriter.releaseView(d, { model: ctx.model });
      const after = new SpecDocument();
      after.loadJson(view.toJson());
      for (const op of _list(_get(c, 'viewOps'))) _writerOp(op, after, null, ctx);
      const renamed = new Map<string, string>();
      const r = _get(c, 'renamed');
      if (r instanceof Map) for (const [k, v] of r) renamed.set(String(k), String(v));
      const outcome: Outcome = new Map();
      try {
        new SpecChangeWriter(d, _context(_get(c, 'context')), {
          model: ctx.model,
          schemas: ctx.schemas,
        }).adopt(after, { view, renamed });
      } catch (e) {
        if (!(e instanceof SpecChangeRefusal)) throw e;
        outcome.set('refused', e.toJson());
      }
      outcome.set('diff', changeMarksDiff(before, d));
      return outcome;
    }
    case 'renameId': {
      const edits = _get(c, 'edits');
      const docs = new Map<string, SpecDocument>();
      for (const f of [_SBP_FILE, _PRM_FILE]) {
        const name = f.split('/').pop() as string;
        docs.set(name, ctx.load(f, _get(edits, name)));
      }
      const before = new Map<string, Map<string, string>>();
      for (const [k, v] of docs) before.set(k, changeMarksStores(v));
      const set = new SpecDocumentSet(ctx.model, docs);
      const changes = renameId(set, _str(c, 'from'), _str(c, 'to'), {
        changes: _context(_get(c, 'context')),
      });
      const diffs = new Map<string, Json>();
      for (const [k, v] of docs) diffs.set(k, changeMarksDiff(before.get(k) as Map<string, string>, v));
      return _o([
        ['changes', changes.map((x) => x.toJson())],
        ['diffs', diffs],
      ]);
    }
    case 'stripMerge': {
      // A readable rendition of the document (the switches of the case),
      // edited with `readableEdits` and merged back: with `context` as a
      // release in work (the merged values release change marks), without
      // one plainly (the initial development).
      const d = ctx.load(_str(c, 'document'), _get(c, 'edits'));
      const before = changeMarksStores(d);
      const readable = SpecDocumentStrip.strip(d, stripCaseOptions(c), { model: ctx.model }).readable as string;
      const ctxJson = _get(c, 'context');
      const r = SpecStripMerge.merge(d, applyCaseEdits(readable, _get(c, 'readableEdits') as any[] | undefined), {
        model: ctx.model,
        changes: ctxJson === null || ctxJson === undefined ? null : _context(ctxJson),
      });
      return _o([
        ['exitCode', r.exitCode],
        ['report', r.report],
        ['diff', changeMarksDiff(before, r.document ?? d)],
      ]);
    }
  }
  throw new Error(`unknown case kind ${_str(c, 'kind')}`);
}

// ---------------------------------------------------------------------------
// The logs
// ---------------------------------------------------------------------------

/** `s` with `\`, line feed, carriage return and tab escaped. */
function _esc(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

/**
 * One value of an expect as a log field: text escaped, `-` for null, `true` /
 * `false`, an integer in decimal, anything else compact JSON.
 */
function _field(v: Json): string {
  if (v === null || v === undefined) return '-';
  if (typeof v === 'string') return _esc(v);
  if (typeof v === 'boolean') return String(v);
  if (typeof v === 'number' && Number.isInteger(v)) return String(v);
  return jsonText(v);
}

/**
 * The log of `cases` (of the file `file`), as `changeMarksLog` of the Dart
 * runner writes it: a header, then per case a `CASE` line and one line per key
 * of its outcome, in order; a `diff` one `DIFF` line per entry and a `DIFFS`
 * count, `outcomes` one `OUTCOME` line per entry, `diffs` one `DIFF` line per
 * entry naming its document.
 */
export function changeMarksLog(file: string, cases: Case[], outcomes: Outcome[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w(`# TomSpecs SOM release change marks — corpus/${file}.`);
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const c = cases[i];
    w(`CASE\t${i}\t${_str(c, 'kind')}\t${_esc(_str(c, 'name'))}`);
    // The outcome as the corpus holds it: every object a `Map`, in order.
    const e = parseOrderedJson(jsonText(outcomes[i])) as Map<string, Json>;
    for (const [key, value] of e) {
      if (key === 'diff') {
        const list = value as Json[][];
        for (const d of list) w(`DIFF\t${_field(d[0])}\t${_field(d[1])}\t${_field(d[2])}`);
        w(`DIFFS\t${list.length}`);
      } else if (key === 'outcomes') {
        for (const o of value as Json[]) w(`OUTCOME\t${jsonText(o)}`);
      } else if (key === 'diffs') {
        for (const [doc, list] of value as Map<string, Json>) {
          for (const d of list as Json[][]) {
            w(`DIFF\t${doc}\t${_field(d[0])}\t${_field(d[1])}\t${_field(d[2])}`);
          }
        }
      } else {
        w(`${key}\t${_field(value)}`);
      }
    }
  }
  return b.join('');
}

// ---------------------------------------------------------------------------
// The tier
// ---------------------------------------------------------------------------

function _firstDiff(actual: string, expected: string): string {
  const a = actual.split('\n');
  const e = expected.split('\n');
  for (let i = 0; i < Math.max(a.length, e.length); i++) {
    if (a[i] !== e[i]) {
      return `first diff at line ${i + 1}: got ${JSON.stringify(a[i] ?? '<EOF>')} want ${JSON.stringify(e[i] ?? '<EOF>')}`;
    }
  }
  return '';
}

function _runFile(
  check: (name: string, ok: boolean, detail?: string) => void,
  file: string,
  golden: string,
  prefix: string,
  run: (c: Case, ctx: ChangeMarksContext) => Outcome,
): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, file), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8'));
  const ctx = new ChangeMarksContext(_CORPUS, SpecModel.fromJson(meta));
  const cases = _get(data, 'cases') as Case[];
  const outcomes: Outcome[] = [];
  for (const c of cases) {
    const name = `${prefix}.${_str(c, 'name')}`;
    let outcome: Outcome;
    try {
      outcome = run(c, ctx);
    } catch (e) {
      check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
      outcome = new Map();
    }
    outcomes.push(outcome);
    if (outcome.size > 0) {
      const got = jsonText(outcome);
      const want = jsonText(_get(c, 'expect'));
      check(name, got === want, `got ${got} want ${want}`);
    }
  }
  const dir = path.join(_GOLDEN, golden);
  const log = changeMarksLog(file, cases, outcomes);
  const ownPath = path.join(dir, 'typescript.log');
  if (process.env.UPDATE_CHANGE_MARKS === '1') {
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    `${prefix}.log == golden/${golden}/typescript.log`,
    own === log,
    own === null
      ? 'typescript.log is missing (UPDATE_CHANGE_MARKS=1 writes it)'
      : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(dir, 'dart.log'), 'utf8');
  check(`${prefix}.log == golden/${golden}/dart.log`, log === dart, _firstDiff(log, dart));
}

/**
 * Replays `release_mark_cases.json` and `change_write_cases.json`: each case
 * against its `expect`, each log against its `typescript.log` (rewritten with
 * `UPDATE_CHANGE_MARKS=1`) and against its `dart.log`. `check` records each
 * verdict.
 */
export function runChangeMarksTier(
  check: (name: string, ok: boolean, detail?: string) => void,
): void {
  _runFile(check, 'release_mark_cases.json', 'release_marks', 'releaseMarks', runReleaseMarkCase);
  _runFile(check, 'change_write_cases.json', 'change_write', 'changeWrite', runChangeWriteCase);
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runChangeMarksTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} change-mark checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
