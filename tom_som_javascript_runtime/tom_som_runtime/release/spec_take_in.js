'use strict';

/**
 * A take-in: another line's released release merged into a release in work,
 * as marked changes, up to the end of its Phase 3
 * (`tom_specs_release_cycles.md` §RCY-PAR-TAK): {@link takeIn}. A port of
 * `tom_som_dart_runtime/lib/src/release/spec_take_in.dart`.
 *
 * It is built on the three-way merge (`spec_three_way_merge.ts`) and finds a
 * value's section in the released folder through the same paths canonical by
 * section id the team review merge uses.
 */

const { SpecDocument } = require('../spec_document');
const { SpecDocumentSet, SpecDocumentSetError, syncReport } = require('../spec_document_set');
const { jsonText } = require('../spec_json_schema');
const { SpecFieldKind } = require('../spec_model');
const { specParentPath } = require('../spec_paths');
const { SpecReflection } = require('../spec_reflection');
const { K_SPEC_HEADLINE_FIELD, releaseCleanText } = require('../spec_review_annotations');
const { _CanonicalPaths, _classField, _isText, _under } = require('../spec_review_merge');
const { SpecChangeContext, SpecChangeWriter, specReleaseOfPrm } = require('./spec_change_marks');
const { K_PRM_ROOT_SECTION_ID } = require('./spec_release');
const { compareReleaseVersions } = require('./spec_release_folder');
const { _Side, _underAny, mergeThreeWay } = require('./spec_three_way_merge');

/** Why {@link takeIn} refuses. */
const SpecTakeInRefusalCode = {
  /** The release is the initial development: it has no base, so nothing to take in against. */
  NO_BASE: 'noBase',
  /** The release is past Phase 3: its results are replayed (`tomspecs :spec-replay`), not taken in. */
  PAST_PHASE3: 'pastPhase3',
  /** The release taken in is not released. */
  NOT_RELEASED: 'notReleased',
  /**
   * Results flow forward only: a patch or emergency into the minor in work of
   * its line, the production line into the major in work.
   */
  WRONG_DIRECTION: 'wrongDirection',
  /** The base given is not in the base chains of both releases. */
  BASE_MISMATCH: 'baseMismatch',
  /** A document of the release does not hold a release (`PRM`), or the documents do not form a set. */
  PRM_INVALID: 'prmInvalid',
};

/** A refused take-in: nothing is written. */
class SpecTakeInRefusal extends Error {
  constructor(code, message) {
    super(message);
    this.name = 'SpecTakeInRefusal';
    this.code = code;
    Object.setPrototypeOf(this, SpecTakeInRefusal.prototype);
  }

  /** The canonical JSON form. */
  toJson() {
    return { code: this.code, message: this.message };
  }

  toString() {
    return `${this.code}: ${this.message}`;
  }
}

/**
 * One side of a take-in: its documents (one per root; fragments are the
 * caller's to assemble) and its release document.
 */
class SpecTakeInSide {
  constructor(
    /** The documents, by name: one per root, the `PRM` aside. */
    documents,
    /** The release document (`PRM`). */
    prm,
  ) {
    this.documents = documents;
    this.prm = prm;
  }
}

/** A taken-in change written as release change marks. */
class SpecTakeInMark {
  constructor(p) {
    this.document = p.document;
    this.path = p.path;
    this.field = p.field ?? null;
    this.kind = p.kind;
    this.items = p.items;
  }

  /** The canonical JSON form. */
  toJson() {
    return { document: this.document, path: this.path, field: this.field, kind: this.kind, items: [...this.items] };
  }
}

/** A taken-in change that meets a section of the release's impact set. */
class SpecTakeInOverlap {
  constructor(
    /** The taken-in path. */
    path,
    /** Its document root's section id. */
    root,
    /** `written` or `reliedOn`: how the impact set lists the section. */
    overlap,
    /** The impact set's section. */
    section,
  ) {
    this.path = path;
    this.root = root;
    this.overlap = overlap;
    this.section = section;
  }

  /** The canonical JSON form. */
  toJson() {
    return { path: this.path, root: this.root, overlap: this.overlap, section: this.section };
  }
}

/** What {@link takeIn} answers. */
class SpecTakeInResult {
  constructor(p) {
    this.version = p.version;
    this.alreadyTakenIn = p.alreadyTakenIn;
    this.documents = p.documents ?? new Map();
    this.prm = p.prm ?? null;
    this.changed = p.changed ?? [];
    this.merges = p.merges ?? new Map();
    this.marks = p.marks ?? [];
    this.checks = p.checks ?? null;
    this.impactChecked = p.impactChecked ?? false;
    this.changedPaths = p.changedPaths ?? [];
    this.overlaps = p.overlaps ?? [];
  }

  /** The conflicts the take-in left, over every document. */
  get conflictCount() {
    let n = 0;
    for (const r of this.merges.values()) n += r.conflicts.length;
    return n;
  }

  /** The canonical JSON form. */
  toJson() {
    const merges = new Map();
    for (const [k, v] of this.merges) merges.set(k, v.toJson());
    return {
      version: this.version,
      alreadyTakenIn: this.alreadyTakenIn,
      changed: [...this.changed],
      merges,
      marks: this.marks.map((m) => m.toJson()),
      conflicts: this.conflictCount,
      checks: this.checks,
      overlap: {
        impactChecked: this.impactChecked,
        changedPaths: this.changedPaths.map(([d, p]) => ({ document: d, path: p })),
        overlaps: this.overlaps.map((o) => o.toJson()),
      },
    };
  }
}

/** The release a `PRM` records, or a {@link SpecTakeInRefusal} naming `what`. */
function _releaseOfPrm(model, prm, what) {
  let r;
  try {
    r = specReleaseOfPrm(model, prm);
  } catch (e) {
    if (!(e instanceof SpecDocumentSetError)) throw e;
    r = null;
  }
  if (r === null) {
    throw new SpecTakeInRefusal(SpecTakeInRefusalCode.PRM_INVALID, `${what} holds no release (PRM)`);
  }
  return r.release;
}

/** `[major, minor]` of a release version, or null. */
function _majorMinor(v) {
  const m = /^([0-9]+)\.([0-9]+)\./.exec(v ?? '');
  return m === null ? null : [parseInt(m[1], 10), parseInt(m[2], 10)];
}

/**
 * Whether results may flow from release `from` into release `into`
 * (`tom_specs_release_cycles.md` §RCY-PAR-FWD): forward only — an earlier
 * patch or emergency of the same major into a minor in work, an emergency of
 * the same line into a patch in work, an earlier major's line into a major in
 * work.
 */
function takeInFlowsForward(from, into) {
  const f = _majorMinor(from.version);
  const i = _majorMinor(into.version);
  if (f === null || i === null) return false;
  if (compareReleaseVersions(from.version, into.version) >= 0) return false;
  switch (into.kind) {
    case 'minor':
      return f[0] === i[0] && (from.kind === 'patch' || from.kind === 'emergency');
    case 'patch':
      return f[0] === i[0] && f[1] === i[1] && from.kind === 'emergency';
    case 'major':
      return f[0] < i[0];
    default:
      return false;
  }
}

function _escapeRegExp(s) {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function _get(m, key) {
  if (m instanceof Map) return m.get(key);
  if (typeof m === 'object' && m !== null && !Array.isArray(m)) return m[key];
  return undefined;
}

/**
 * Takes the released release `from` into the release in work `release`,
 * against their common `base` (`tom_specs_release_cycles.md` §RCY-PAR-TAK):
 *
 * 1. every document (per root, the `PRM` aside) is merged three-way
 *    ({@link mergeThreeWay}), compared with the release's own change marks
 *    accepted and keeping them, a value both changed differently keeping the
 *    release's beside an `X-<n>` block;
 * 2. every change taken from `from` is written as release change marks naming
 *    the qualified items of its section's heading change ids in `from`
 *    (`1.0.2:CHI-ITEM-1`; an item `from` took in from a third release keeps
 *    its own qualifier), and those items are added to the heading change ids
 *    of the section it belongs to; a section `from` names no item for takes
 *    the nearest ancestor's, else the change is written plain;
 * 3. the `PRM`'s `takenIn` gets `{version, date, changeItems, how}`: the qualified items the marks name, and the tool;
 * 4. the document-set checks ({@link syncReport}) run over the merged set;
 * 5. every taken-in path is set against `impact` (the release's impact set:
 *    its `written` and `reliedOn` rows) — the overlap report.
 *
 * Refused ({@link SpecTakeInRefusal}, nothing changed): `noBase`,
 * `pastPhase3` (`phase` above 3), `notReleased`, `wrongDirection`,
 * `baseMismatch` (the base is not in both base chains, walked through
 * `others`, the product's other release documents). A version taken in
 * already answers {@link SpecTakeInResult.alreadyTakenIn}. `author` and `at`
 * attribute the marks.
 */
function takeIn(model, options) {
  const { release, from, base, date } = options;
  const others = options.others ?? [];
  const impact = options.impact ?? null;
  const phase = options.phase ?? null;
  const author = options.author ?? null;
  const at = options.at ?? null;
  const schemas = options.schemas ?? null;

  const rel = _releaseOfPrm(model, release.prm, 'the release');
  const frm = _releaseOfPrm(model, from.prm, 'the release taken in');
  const bas = _releaseOfPrm(model, base.prm, 'the base');
  const version = frm.version ?? '';

  if (rel.kind === 'initial') {
    throw new SpecTakeInRefusal(
      SpecTakeInRefusalCode.NO_BASE,
      'the initial development has no base release to take in against',
    );
  }
  if (phase !== null && phase > 3) {
    throw new SpecTakeInRefusal(
      SpecTakeInRefusalCode.PAST_PHASE3,
      `the release is in Phase ${phase}, past Phase 3: replay ${version} with tomspecs :spec-replay instead`,
    );
  }
  if (frm.status !== 'released') {
    throw new SpecTakeInRefusal(
      SpecTakeInRefusalCode.NOT_RELEASED,
      `${version} is ${frm.status ?? 'without a status'}, not released`,
    );
  }
  if (!takeInFlowsForward(frm, rel)) {
    throw new SpecTakeInRefusal(
      SpecTakeInRefusalCode.WRONG_DIRECTION,
      `results flow forward only: ${frm.kind} ${version} does not flow into ` +
        `the ${rel.kind} ${rel.version} (a patch or emergency into the minor ` +
        'of its major, the production line into the major)',
    );
  }
  const byVersion = new Map();
  for (const p of [...others.map((d) => _releaseOfPrm(model, d, 'a release')), bas, frm, rel]) {
    if (p.version !== null) byVersion.set(p.version, p);
  }
  const inChain = (p) => {
    const seen = new Set();
    for (let b = p.base; b !== null && b !== undefined && b.length > 0 && !seen.has(b);) {
      seen.add(b);
      if (b === bas.version) return true;
      b = byVersion.get(b)?.base ?? null;
    }
    return false;
  };

  if (!inChain(rel) || !inChain(frm)) {
    throw new SpecTakeInRefusal(
      SpecTakeInRefusalCode.BASE_MISMATCH,
      `the base ${bas.version} is not in the base chain of ` +
        `${!inChain(rel) ? `the release ${rel.version}` : version}`,
    );
  }
  if (rel.takenIn.some((t) => t.version === version)) {
    return new SpecTakeInResult({ version, alreadyTakenIn: true });
  }

  const refl = new SpecReflection(model);
  const rootOf = (d) => (model.roots.find((r) => d.hasValuesUnder(refl.rootSegment(r))) ?? model.roots[0]).type;
  const byRoot = (m) => {
    const out = new Map();
    for (const [key, value] of m) out.set(rootOf(value), [key, value]);
    return out;
  };
  const rb = byRoot(release.documents);
  const fb = byRoot(from.documents);
  const bb = byRoot(base.documents);

  const qualify = (item) => (item.includes(':') ? item : `${version}:${item}`);
  const out = new Map(release.documents);
  const changed = [];
  const merges = new Map();
  const marks = [];
  const paths = [];
  const roots = Array.from(new Set([...rb.keys(), ...fb.keys()])).sort((x, y) => (x < y ? -1 : x > y ? 1 : 0));
  for (const root of roots) {
    const name = rb.get(root)?.[0] ?? fb.get(root)[0];
    const ours = rb.get(root)?.[1] ?? new SpecDocument();
    const theirs = fb.get(root)?.[1] ?? new SpecDocument();
    const r = mergeThreeWay(bb.get(root)?.[1] ?? new SpecDocument(), ours, theirs, {
      model,
      oursLabel: 'release',
      theirsLabel: 'take_in',
      view: releaseCleanText,
      conflictKeepsOurs: true,
      mergeChangeIds: false,
    });
    const merged = r.merged;
    const theirCanon = new _CanonicalPaths(theirs, refl);
    const theirIds = new _Side(theirs, refl).byId;
    const oursCanon = new _CanonicalPaths(ours, refl);
    const oursIds = new _Side(ours, refl).byId;
    let mergedCanon = new _CanonicalPaths(merged, refl);

    /** The path in the document of `canon` of the node at merged `path`. */
    const pathIn = (path, canon, ids) => {
      const c = mergedCanon.of(path);
      const direct = canon.pathOf(c);
      if (direct !== null) return direct;
      const m = /#([^/#]+)(\/.*)?$/.exec(c);
      if (m === null) return null;
      const atId = ids.get(m[1]);
      if (atId === undefined) return null;
      const item = canon.pathOf(atId);
      return item === null ? null : `${item}${m[2] ?? ''}`;
    };

    /** The qualified items of the section at their `section` path, or its nearest ancestor naming any. */
    const itemsAt = (section) => {
      for (let s = section; s !== null && s.length > 0;) {
        const ids = theirs.changes(s);
        if (ids !== null && ids.length > 0) return ids.map(qualify);
        // An item's parent is its list (`<list>-<n>`), a list's or a
        // section's the section above.
        const parent = /-[0-9]+$/.test(s) ? _listOfItem(s) : specParentPath(s);
        if (parent === s) break;
        s = parent;
      }
      return [];
    };

    const writer = (items) =>
      items.length === 0
        ? null
        : new SpecChangeWriter(merged, new SpecChangeContext(items, { author, at }), { model, schemas });

    // Items added from theirs: their heading change ids qualified.
    for (const a of r.report.added.filter((x) => x.from === 'theirs')) {
      for (const p of Array.from(merged.changesPaths)) {
        if (_under(p, a.path)) {
          merged.setChanges(p, merged.changes(p).map(qualify));
        }
      }
      const items = itemsAt(pathIn(a.path, theirCanon, theirIds));
      writer(items)?.recordChange(a.path);
      marks.push(new SpecTakeInMark({ document: name, path: a.path, kind: 'added', items }));
      paths.push([name, a.path]);
    }
    // Items removed or moved by theirs: recorded on the list or the item.
    for (const x of r.report.removed.filter((y) => y.from === 'theirs')) {
      const list = _listOfItem(x.path);
      const items = itemsAt(pathIn(list, theirCanon, theirIds) ?? list);
      const atPath = pathIn(list, mergedCanon, new _Side(merged, refl).byId) ?? list;
      writer(items)?.recordChange(atPath);
      marks.push(new SpecTakeInMark({ document: name, path: x.path, kind: 'removed', items }));
      paths.push([name, x.path]);
    }
    for (const x of r.report.moved.filter((y) => y.from === 'theirs')) {
      const items = itemsAt(pathIn(x.path, theirCanon, theirIds));
      writer(items)?.recordChange(x.path);
      marks.push(new SpecTakeInMark({ document: name, path: x.path, kind: 'moved', items }));
      paths.push([name, x.path]);
    }
    mergedCanon = new _CanonicalPaths(merged, refl);
    // Values taken from theirs: written as marks against the release's.
    const added = r.report.added.filter((a) => a.from === 'theirs').map((a) => a.path);
    for (const v of r.report.merged.filter((x) => x.from === 'theirs')) {
      if (_underAny(v.path, added)) continue;
      const field = v.field === 'headline' ? K_SPEC_HEADLINE_FIELD : v.field;
      const section = SpecChangeWriter.sectionOf(v.path, field);
      const items = itemsAt(pathIn(section, theirCanon, theirIds));
      marks.push(new SpecTakeInMark({ document: name, path: v.path, field: v.field, kind: v.kind, items }));
      paths.push([name, v.path]);
      const w = writer(items);
      if (w === null) continue;
      if (field === 'codeSpec' || field === 'units' || field === 'changes') {
        w.recordChange(section);
        continue;
      }
      const textual = field === K_SPEC_HEADLINE_FIELD || _isText(refl, v.path, field);
      if (!textual) {
        w.recordChange(section);
        continue;
      }
      const read = (d, p) =>
        p === null
          ? ''
          : ((field === K_SPEC_HEADLINE_FIELD
              ? d.headline(p)
              : field === null
                ? d.content(p)
                : d.formField(p, field)) ?? '');
      const taken = read(merged, v.path);
      const earlier = read(ours, pathIn(v.path, oursCanon, oursIds));
      // Back to the release's value, then their value written over it.
      if (field === K_SPEC_HEADLINE_FIELD) {
        merged.setHeadline(v.path, earlier);
      } else if (field === null) {
        merged.setContent(v.path, earlier);
      } else {
        merged.setFormField(v.path, field, earlier);
      }
      w.setValue(v.path, field, taken);
    }
    merges.set(name, r.report);
    if (jsonText(merged.toJson()) !== jsonText(ours.toJson())) {
      out.set(name, merged);
      changed.push(name);
    }
  }

  // The take-in recorded in the PRM.
  const prm = new SpecDocument();
  prm.loadJson(release.prm.toJson());
  const kindName = frm.kind ?? 'release';
  _addReleaseEntry(model, prm, 'takenIn', `${kindName[0].toUpperCase()}${kindName.substring(1)} ${version} taken in`, {
    version,
    date,
    changeItems: _itemsOf(marks),
    how: 'tomspecs :spec-take-in',
  });

  // The document-set checks over the merged set.
  let checks;
  try {
    const set = new Map(out);
    set.set('prm.tomspecs.yaml', prm);
    checks = syncReport(new SpecDocumentSet(model, set)).toJson();
  } catch (e) {
    if (!(e instanceof SpecDocumentSetError)) throw e;
    throw new SpecTakeInRefusal(
      SpecTakeInRefusalCode.PRM_INVALID,
      `the merged documents do not form a set: ${e.toString()}`,
    );
  }

  // The overlap with the impact set.
  const overlaps = [];
  if (impact !== null) {
    for (const key of ['written', 'reliedOn']) {
      const rows = _get(impact, key);
      for (const row of Array.isArray(rows) ? rows : []) {
        const section = _get(row, 'path');
        if (typeof section !== 'string') continue;
        for (const [, p] of paths) {
          if (_meets(p, section)) overlaps.push(new SpecTakeInOverlap(p, p.split('/')[0], key, section));
        }
      }
    }
  }
  return new SpecTakeInResult({
    version,
    alreadyTakenIn: false,
    documents: out,
    prm,
    changed,
    merges,
    marks,
    checks,
    impactChecked: impact !== null,
    changedPaths: paths,
    overlaps,
  });
}

/**
 * The path of the `PRM`'s release part list `member` (`takenIn`, `replays`,
 * `owedReplays`).
 */
function _releaseList(model, member) {
  const refl = new SpecReflection(model);
  const root = model.roots.find((r) => r.sectionId === K_PRM_ROOT_SECTION_ID);
  if (root === undefined) throw new Error('the model has no PRM root');
  const cls = refl.classNamed(root.type);
  const rel = cls?.fieldNamed('release') ?? null;
  const relClass = refl.classNamed(rel?.type);
  const list = relClass?.fieldNamed(member) ?? null;
  return [
    refl.rootSegment(root),
    rel === null ? 'release' : refl.fieldSegment(rel),
    list === null ? member : refl.fieldSegment(list),
  ].join('/');
}

/** The form segment of an entry of the release part's list `member`. */
function _releaseEntryForm(model, member) {
  const refl = new SpecReflection(model);
  const root = model.roots.find((r) => r.sectionId === K_PRM_ROOT_SECTION_ID);
  if (root === undefined) throw new Error('the model has no PRM root');
  const cls = refl.classNamed(root.type);
  const relClass = refl.classNamed(cls?.fieldNamed('release')?.type);
  const entry = refl.classNamed(relClass?.fieldNamed(member)?.elementType);
  const form = _classField(entry, 'content', SpecFieldKind.FORM);
  return form === null ? 'content' : refl.fieldSegment(form);
}

/**
 * Adds an entry to the release part's list `member` of `prm`: its id the next
 * number of the list's pattern, its `headline`, its form `values` (a `null`
 * value left out). Answers the entry's path.
 */
function _addReleaseEntry(model, prm, member, headline, values) {
  const listPath = _releaseList(model, member);
  const pattern = new SpecReflection(model).resolve(listPath)?.field?.sectionIdPattern ?? null;
  const stem = pattern === null ? listPath.split('/').pop().replace(/-LST$/, '') : pattern.replace(/-?x+$/, '');
  let next = 1;
  const idRe = new RegExp(`^${_escapeRegExp(stem)}-([0-9]+)$`);
  for (const id of prm.listItems(listPath).map((i) => prm.itemSectionId(i))) {
    const m = idRe.exec(id ?? '');
    if (m !== null && parseInt(m[1], 10) >= next) next = parseInt(m[1], 10) + 1;
  }
  const count = prm.listItems(listPath).length + 1;
  if (count > next) next = count;
  const item = prm.addListItem(listPath, `${stem}-${next}`);
  prm.setHeadline(item, headline);
  const form = `${item}/${_releaseEntryForm(model, member)}`;
  for (const [key, value] of Object.entries(values)) {
    if (value !== null && value !== undefined) prm.setFormField(form, key, value);
  }
  return item;
}

/** The qualified items `marks` name, each once in the order they first appear, comma-separated; null when they name none. */
function _itemsOf(marks) {
  const items = new Set();
  for (const m of marks) for (const x of m.items) items.add(x);
  return items.size === 0 ? null : [...items].join(', ');
}

/** The list path of the item at `item` (`<list>-<n>`). */
function _listOfItem(item) {
  return item.replace(/-[0-9]+$/, '');
}

/** Whether `a` and `b` meet: one is the other, or lies under it — a list's items (`<list>-<n>`) under the list. */
function _meets(a, b) {
  const under = (x, y) => x === y || x.startsWith(`${y}/`) || new RegExp(`^${_escapeRegExp(y)}-[0-9]+(/|$)`).test(x);
  return under(a, b) || under(b, a);
}

module.exports = {
  SpecTakeInRefusalCode,
  SpecTakeInRefusal,
  SpecTakeInSide,
  SpecTakeInMark,
  SpecTakeInOverlap,
  SpecTakeInResult,
  takeInFlowsForward,
  takeIn,
  _releaseList,
  _releaseEntryForm,
  _addReleaseEntry,
};
