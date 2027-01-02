'use strict';

/**
 * Release views and traces; the port of the Dart runtime's
 * `spec_release_views.dart`: what a release's documents say for that
 * release ({@link releaseViewFeatures}, {@link releaseView}), its notes
 * ({@link releaseNotes}), and the trace from a change item to its sections
 * (the heading change ids, `tom_specs_release_cycles.md` §RCY-MRK-HDG),
 * CodeSpecs areas, code and tests ({@link specTrace}).
 *
 * All are pure: reading the folders, routing the sections and writing the
 * files are the caller's (`tomspecs :spec-release-view`,
 * `:spec-release-notes`, `:spec-trace`).
 */

const { SpecDocument } = require('../spec_document');
const { SpecChangeItemRef } = require('./spec_change_items');
const { SpecDiffChangeKind } = require('./spec_diff');
const { specItemIdOf, testMappingsOfBacklinks } = require('./spec_major_baseline');

/** Whether `path` is `at` or below it; below a list are its items (`<list>-<n>`). */
function _atOrBelow(path, at) {
  if (path === at || path.startsWith(`${at}/`)) return true;
  if (!path.startsWith(`${at}-`)) return false;
  return /^[0-9]+(\/|$)/.test(path.substring(at.length + 1));
}

/** The change item statuses whose features a release does not deliver. */
const K_RELEASE_VIEW_EXCLUDED_STATUSES = ['dropped', 'moved'];

function _split(v) {
  return (v ?? '')
    .split(',')
    .map((s) => s.trim())
    .filter((s) => s.length > 0);
}

function _cmp(a, b) {
  return a < b ? -1 : a > b ? 1 : 0;
}

function _byOrder(a, b) {
  const x = a.split('/');
  const y = b.split('/');
  for (let i = 0; i < x.length && i < y.length; i++) {
    if (x[i] === y[i]) continue;
    const mx = /^(.*)-(\d+)$/.exec(x[i]);
    const my = /^(.*)-(\d+)$/.exec(y[i]);
    if (mx !== null && my !== null && mx[1] === my[1]) {
      return Math.sign(parseInt(mx[2], 10) - parseInt(my[2], 10));
    }
    return _cmp(x[i], y[i]);
  }
  return Math.sign(x.length - y.length);
}

function _items(doc) {
  const out = [];
  for (const list of [...doc.listPaths].sort(_byOrder)) {
    for (const item of doc.listItems(list)) out.push([item, specItemIdOf(doc, item)]);
  }
  out.sort((a, b) => _byOrder(a[0], b[0]));
  return out;
}

// ---------------------------------------------------------------------------
// The release view
// ---------------------------------------------------------------------------

/** What the view does with an item of a feature the release does not deliver. */
const SpecReleaseViewLater = {
  MARKED: 'marked',
  OMITTED: 'omitted',
};

/** How an item stands in the release view. */
const SpecReleaseViewState = {
  RELEASE: 'release',
  LATER: 'later',
  DEFERRED: 'deferred',
};

/** One item the view judged. */
class SpecReleaseViewItem {
  constructor(document, path, id, features, state) {
    this.document = document;
    this.path = path;
    this.id = id;
    this.features = features;
    this.state = state;
  }

  /** The canonical JSON form. */
  toJson() {
    return { document: this.document, path: this.path, id: this.id, features: this.features, state: this.state };
  }
}

/** What {@link releaseView} answers. */
class SpecReleaseView {
  constructor(features, deferred, later, path, items, documents) {
    this.features = features;
    this.deferred = deferred;
    this.later = later;
    this.path = path;
    this.items = items;
    this.documents = documents;
  }

  /** The canonical JSON form (the documents' values are not part of it). */
  toJson() {
    return {
      features: this.features,
      deferred: this.deferred,
      later: this.later,
      path: this.path,
      items: this.items.map((i) => i.toJson()),
    };
  }
}

/** The features `release` delivers; the Dart runtime's `releaseViewFeatures`. */
function releaseViewFeatures(release) {
  const out = new Set();
  const stages = new Set();
  for (const i of release.changeItems) {
    if (i.status !== null && K_RELEASE_VIEW_EXCLUDED_STATUSES.includes(i.status)) continue;
    for (const f of i.features) out.add(f);
    for (const s of i.stages) stages.add(s);
  }
  const blueprint = release.blueprint;
  if (release.release.kind === 'initial' && blueprint !== null) {
    for (const [item, id] of _items(blueprint)) {
      if (!stages.has(id)) continue;
      for (const form of blueprint.formPaths) {
        if (!_atOrBelow(form, item)) continue;
        for (const f of _split(blueprint.formField(form, 'includedFeatures'))) out.add(f);
      }
    }
  }
  return [...out].sort(_cmp);
}

function _featuresOf(doc, item, id) {
  const segments = item.split('/');
  if (segments[segments.length - 1].startsWith('FPE-')) return [id];
  return _split(doc.formField(`${item}/content`, 'featureId'));
}

function _isFeatureItem(item) {
  const segments = item.split('/');
  return segments[segments.length - 1].startsWith('FPE-');
}

function _deferredFeatures(documents) {
  const out = new Set();
  for (const doc of documents.values()) {
    for (const [item, id] of _items(doc)) {
      if (!_isFeatureItem(item)) continue;
      for (const form of doc.formPaths) {
        if (_atOrBelow(form, item) && (doc.formField(form, 'prioritizationStatus') ?? '').trim() === 'Deferred') {
          out.add(id);
        }
      }
    }
  }
  return out;
}

function _restrict(doc, path) {
  const json = doc.toJson();
  const keep = (k) => _atOrBelow(k, path);
  const out = {};
  for (const [key, value] of Object.entries(json)) {
    if (key === 'lists') {
      const lists = {};
      for (const [k, raw] of Object.entries(value ?? {})) {
        const spec = raw;
        if (keep(k)) {
          lists[k] = spec;
        } else if (path.startsWith(`${k}-`)) {
          const items = spec['items'].filter((i) => _atOrBelow(path, i));
          if (items.length === 0) continue;
          const entry = { ...spec, items };
          const ids = spec['ids'];
          if (ids !== undefined) {
            const kept = {};
            for (const [p, id] of Object.entries(ids)) if (items.includes(p)) kept[p] = id;
            entry['ids'] = kept;
          }
          lists[k] = entry;
        }
      }
      out[key] = lists;
    } else if (value !== null && typeof value === 'object' && !Array.isArray(value)) {
      const kept = {};
      for (const [k, v] of Object.entries(value)) if (keep(k)) kept[k] = v;
      out[key] = kept;
    } else {
      out[key] = value;
    }
  }
  const d = new SpecDocument();
  d.loadJson(out);
  return d;
}

/** The view of `documents` for a release delivering `features`; the Dart runtime's `releaseView`. */
function releaseView(documents, options) {
  const delivered = new Set(options.features);
  const later = options.later ?? SpecReleaseViewLater.MARKED;
  const path = options.path ?? null;
  const deferred = _deferredFeatures(documents);
  const items = [];
  const out = new Map();
  for (const name of [...documents.keys()].sort(_cmp)) {
    let doc = new SpecDocument();
    doc.loadJson(documents.get(name).toJson());
    if (path !== null) {
      if (!doc.hasValuesUnder(path)) continue;
      doc = _restrict(doc, path);
    }
    const judged = [];
    for (const [item, id] of _items(doc)) {
      const fs = _featuresOf(doc, item, id);
      if (fs.length === 0) continue;
      const state = fs.some((f) => delivered.has(f))
        ? SpecReleaseViewState.RELEASE
        : fs.every((f) => deferred.has(f))
          ? SpecReleaseViewState.DEFERRED
          : SpecReleaseViewState.LATER;
      items.push(new SpecReleaseViewItem(name, item, id, fs, state));
      judged.push([item, state]);
    }
    for (const [item, state] of [...judged].reverse()) {
      if (state === SpecReleaseViewState.RELEASE) continue;
      if (later === SpecReleaseViewLater.OMITTED) {
        if (doc.listItems(item.replace(/-\d+$/, '')).includes(item)) doc.removeListItem(item);
      } else {
        const h = doc.headline(item);
        doc.setHeadline(item, `${h === null || h.length === 0 ? specItemIdOf(doc, item) : h} (${state})`);
      }
    }
    out.set(name, doc);
  }
  return new SpecReleaseView([...delivered].sort(_cmp), [...deferred].sort(_cmp), later, path, items, out);
}

// ---------------------------------------------------------------------------
// The release notes
// ---------------------------------------------------------------------------

/** One change item of the notes. */
class SpecReleaseNoteItem {
  constructor(id, title, category, status, delivered) {
    this.id = id;
    this.title = title;
    this.category = category;
    this.status = status;
    this.delivered = delivered;
  }

  /** The canonical JSON form. */
  toJson() {
    return { id: this.id, title: this.title, category: this.category, status: this.status, delivered: this.delivered };
  }
}

/** One document of the diff summary. */
class SpecReleaseNoteDocument {
  constructor(document, root, counts, sections) {
    this.document = document;
    this.root = root;
    this.counts = counts;
    this.sections = sections;
  }

  /** The canonical JSON form. */
  toJson() {
    return { document: this.document, root: this.root, counts: this.counts, sections: this.sections };
  }
}

/** What {@link releaseNotes} answers. */
class SpecReleaseNotes {
  constructor(product, version, kind, status, base, items, released, diff) {
    this.product = product;
    this.version = version;
    this.kind = kind;
    this.status = status;
    this.base = base;
    this.items = items;
    this.released = released;
    this.diff = diff;
  }

  /** The items delivered. */
  get delivered() {
    return this.items.filter((i) => i.delivered === true);
  }

  /** The items not delivered (released only). */
  get notDelivered() {
    return this.items.filter((i) => this.released && i.delivered !== true);
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      product: this.product,
      version: this.version,
      kind: this.kind,
      status: this.status,
      base: this.base,
      released: this.released,
      items: this.items.map((i) => i.toJson()),
      delivered: this.delivered.map((i) => i.id),
      notDelivered: this.notDelivered.map((i) => i.id),
      diff: this.diff === null ? null : this.diff.map((d) => d.toJson()),
    };
  }
}

/** The notes of `release`; the Dart runtime's `releaseNotes`. */
function releaseNotes(release, options = {}) {
  const part = release.release;
  const released = part.status === 'released';
  const record = new Map();
  for (const d of release.deliveryRecord.items) {
    if (d.changeItem !== null) record.set(d.changeItem, d.delivered);
  }
  const diff = options.diff ?? null;
  return new SpecReleaseNotes(
    part.product,
    part.version,
    part.kind,
    part.status,
    part.base,
    release.changeItems.map(
      (i) =>
        new SpecReleaseNoteItem(i.id, i.title, i.category, i.status, released ? (record.get(i.id) ?? false) : null),
    ),
    released,
    diff === null || part.kind === 'initial'
      ? null
      : diff.documents.map((d) => {
          const counts = {};
          for (const k of Object.values(SpecDiffChangeKind)) counts[k] = d.changes.filter((c) => c.kind === k).length;
          const sections = [];
          for (const c of d.changes) if (!sections.includes(c.section)) sections.push(c.section);
          return new SpecReleaseNoteDocument(d.document, d.root, counts, sections);
        }),
  );
}

// ---------------------------------------------------------------------------
// The trace
// ---------------------------------------------------------------------------

/** A state of the trace strip. */
const SpecTraceState = {
  YES: 'yes',
  NO: 'no',
  NOT_APPLICABLE: 'notApplicable',
  NOT_AVAILABLE: 'notAvailable',
};

/** One section's routing to a CodeSpecs area. */
class SpecTraceRoute {
  constructor(path, area, irDocument) {
    this.path = path;
    this.area = area;
    this.irDocument = irDocument;
  }

  /** The canonical JSON form. */
  toJson() {
    return { path: this.path, area: this.area, irDocument: this.irDocument };
  }
}

/** One extract entry as the trace reads it. */
class SpecTraceExtractEntry {
  constructor(area, path, sectionId) {
    this.area = area;
    this.path = path;
    this.sectionId = sectionId;
  }
}

/** One test of the release's last recorded run and its result. */
class SpecTraceRun {
  constructor(test, result) {
    this.test = test;
    this.result = result;
  }
}

/** One section the trace reached. */
class SpecTraceSection {
  constructor(document, path, sectionId, headline, changeItems) {
    this.document = document;
    this.path = path;
    this.sectionId = sectionId;
    this.headline = headline;
    this.changeItems = changeItems;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      document: this.document,
      path: this.path,
      sectionId: this.sectionId,
      headline: this.headline,
      changeItems: this.changeItems,
      history: { section: this.path, document: this.document },
    };
  }
}

/** The columns of the trace strip, in order. */
const K_TRACE_STRIP_COLUMNS = ['specified', 'codeSpecs', 'test', 'implemented', 'verified'];

/** What {@link specTrace} answers. */
class SpecTrace {
  constructor(item, section, sections, items, areas, extractAreas, code, tests, strip) {
    this.item = item;
    this.section = section;
    this.sections = sections;
    this.items = items;
    this.areas = areas;
    this.extractAreas = extractAreas;
    this.code = code;
    this.tests = tests;
    this.strip = strip;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      item: this.item,
      section: this.section,
      sections: this.sections.map((s) => s.toJson()),
      items: this.items,
      areas: this.areas === null ? 'notAvailable' : this.areas.map((a) => a.toJson()),
      extractAreas: this.extractAreas ?? 'notAvailable',
      code: this.code ?? 'notAvailable',
      tests: this.tests ?? 'notAvailable',
      strip: { ...this.strip },
    };
  }
}

function _section(doc, name, path, ids) {
  const segments = path.split('/');
  return new SpecTraceSection(
    name,
    path,
    /-\d+$/.test(path) ? specItemIdOf(doc, path) : segments[segments.length - 1],
    doc.headline(path),
    ids,
  );
}

/** The trace of `item` or `section` over `documents`; the Dart runtime's `specTrace`. */
function specTrace(documents, options) {
  const item = options.item ?? null;
  const section = options.section ?? null;
  if ((item === null) === (section === null)) throw new Error('give either item or section');
  const phase = options.phase ?? null;
  const sections = [];
  const items = new Set();
  for (const name of [...documents.keys()].sort(_cmp)) {
    const doc = documents.get(name);
    const paths = [...doc.changesPaths].sort(_byOrder);
    if (item !== null) {
      for (const p of paths) {
        const ids = doc.changes(p) ?? [];
        if (!ids.includes(item)) continue;
        sections.push(_section(doc, name, p, ids));
        items.add(item);
      }
    } else if (doc.hasValuesUnder(section) || paths.some((p) => _atOrBelow(p, section))) {
      sections.push(_section(doc, name, section, doc.changes(section) ?? []));
      for (const p of paths) {
        if (_atOrBelow(p, section)) for (const x of doc.changes(p) ?? []) items.add(x);
      }
    }
  }
  const at = sections.map((s) => s.path);
  const reached = (p) => at.some((a) => _atOrBelow(p, a));

  const ids = new Set(sections.map((s) => s.sectionId));
  for (const s of sections) {
    for (const [p, id] of _items(documents.get(s.document))) if (_atOrBelow(p, s.path)) ids.add(id);
  }
  const entries = options.extracts == null ? null : options.extracts.filter((e) => reached(e.path));
  if (entries !== null) for (const e of entries) ids.add(e.sectionId);

  let areas = null;
  if (options.routes != null) {
    const seen = new Set();
    areas = options.routes
      .filter((r) => reached(r.path))
      .filter((r) => {
        const k = `${r.area} ${r.irDocument}`;
        if (seen.has(k)) return false;
        seen.add(k);
        return true;
      })
      .sort((a, b) => _cmp(a.area, b.area));
  }
  const extractAreas = entries === null ? null : [...new Set(entries.map((e) => e.area))].sort(_cmp);
  const code =
    options.backlinks == null
      ? null
      : testMappingsOfBacklinks(options.backlinks)
          .filter((m) => m.sections.some((s) => ids.has(s)))
          .map((m) => m.test);
  const mapped =
    options.tests == null
      ? null
      : options.tests.filter((t) => t.sections.some((s) => ids.has(s) || reached(s))).map((t) => t.test);

  const yesNo = (b) => (b ? SpecTraceState.YES : SpecTraceState.NO);
  const gated = (from, input, holds) => {
    if (phase !== null && phase < from) return SpecTraceState.NOT_APPLICABLE;
    if (input === null) return SpecTraceState.NOT_AVAILABLE;
    return yesNo(holds());
  };

  const own = item === null ? null : SpecChangeItemRef.parse(item);
  const changeItem =
    own === null || own.qualified ? null : ((options.changeItems ?? []).find((i) => i.id === own.id) ?? null);
  const defect = changeItem?.category === 'fDefect';
  const evidence = changeItem?.defect?.evidence ?? [];
  const redGreen =
    defect &&
    evidence.some((e) => e.side === 'base' && e.result === 'fail') &&
    evidence.some((e) => e.side === 'release' && e.result === 'pass');
  const verified = () => {
    if (phase !== null && phase < 6) return SpecTraceState.NOT_APPLICABLE;
    if (redGreen) return SpecTraceState.YES;
    if (options.runs == null || mapped === null) return defect ? SpecTraceState.NO : SpecTraceState.NOT_AVAILABLE;
    if (mapped.length === 0) return SpecTraceState.NO;
    const result = new Map();
    for (const r of options.runs) result.set(r.test, r.result);
    return yesNo(mapped.every((t) => result.get(t) === 'pass'));
  };

  return new SpecTrace(item, section, sections, [...items].sort(_cmp), areas, extractAreas, code, mapped, {
    specified: yesNo(sections.length > 0),
    codeSpecs: gated(4, entries, () => entries.length > 0),
    test: gated(5, mapped, () => mapped.length > 0),
    implemented: gated(6, code, () => code.length > 0),
    verified: verified(),
  });
}

module.exports = {
  K_RELEASE_VIEW_EXCLUDED_STATUSES,
  SpecReleaseViewLater,
  SpecReleaseViewState,
  SpecReleaseViewItem,
  SpecReleaseView,
  releaseViewFeatures,
  releaseView,
  SpecReleaseNoteItem,
  SpecReleaseNoteDocument,
  SpecReleaseNotes,
  releaseNotes,
  SpecTraceState,
  SpecTraceRoute,
  SpecTraceExtractEntry,
  SpecTraceRun,
  SpecTraceSection,
  K_TRACE_STRIP_COLUMNS,
  SpecTrace,
  specTrace,
};
