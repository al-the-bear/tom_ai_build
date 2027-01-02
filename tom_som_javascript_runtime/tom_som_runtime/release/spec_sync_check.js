'use strict';

/**
 * The cross-product check over shared sections (`tom_specs_model_rules.md`
 * §9.7.1, `tom_specs_release_cycles.md` §RCY-SYN-CHK): two products that
 * share an interface each hold it in their own specification, declared one
 * interface by an entry of each side's shared sections register (`SHSEC`).
 * A port of `tom_som_dart_runtime/lib/src/release/spec_sync_check.dart`.
 *
 * {@link syncCheck} is pure: it takes both sides' document sets and the
 * agreed versions as data and answers one verdict per shared section.
 * Reading the release folders and the agreed extracts, and writing the
 * agreed versions, are the caller's (`tomspecs :spec-sync-check`,
 * `:spec-sync-agree`).
 */

const { SpecDocument } = require('../spec_document');
const { specPathSegments, splitListItemSegment } = require('../spec_paths');
const { SpecReflection } = require('../spec_reflection');
const { effectiveListItemSectionId } = require('../spec_section_id');
const { SpecCompareView, specCompareViewText } = require('./spec_version_compare');

/** The verdict on one shared section. */
const SpecSyncVerdict = {
  /**
   * Both copies agree with the agreed version (under `subset`: our copy is
   * contained in the partner's).
   */
  EQUAL: 'equal',
  /** Only our copy differs from the agreed version: the partner follows. */
  CHANGED_HERE: 'changedHere',
  /** Only the partner's copy differs from the agreed version: we follow. */
  CHANGED_THERE: 'changedThere',
  /**
   * Both copies differ from the agreed version, and differently; without an
   * agreed version, the two copies differ (settled once).
   */
  CONFLICT: 'conflict',
  /**
   * The section is declared on one side only, the two declarations do not
   * pair (two consumers, two providers), or a declared path does not
   * resolve.
   */
  ONE_SIDED: 'oneSided',
  /**
   * The comparable values agree, but a place exists in one side's model
   * version only: reported, never a difference.
   */
  NOT_COMPARABLE: 'notComparable',
  /**
   * The partner's document set was not given or not readable: the section
   * is shown, never skipped, and its point cannot pass.
   */
  PARTNER_UNAVAILABLE: 'partnerUnavailable',
};

/**
 * The verdicts that are no difference: {@link SpecSyncResult.clean} holds
 * when every section has one of them.
 */
const K_SYNC_CLEAN_VERDICTS = [SpecSyncVerdict.EQUAL, SpecSyncVerdict.NOT_COMPARABLE];

/** The section id of the Solution Blueprint's root, which holds the register. */
const K_BLUEPRINT_SECTION_ID = 'SBP';

/** The section id of the shared sections register's list. */
const K_SHARED_SECTIONS_LIST_ID = 'SHSEC-SHAR-LST';

/** One entry of a shared sections register (`SHSEC`). */
class SpecSharedSection {
  constructor(p) {
    this.path = p.path;
    this.id = p.id;
    this.name = p.name ?? null;
    this.localSection = p.localSection ?? null;
    this.partnerProduct = p.partnerProduct ?? null;
    this.partnerSection = p.partnerSection ?? null;
    this.role = p.role ?? null;
    this.relation = p.relation ?? 'equal';
    this.agreedVersion = p.agreedVersion ?? null;
  }

  /** The path of the entry's form. */
  get formPath() {
    return `${this.path}/content`;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      path: this.path,
      id: this.id,
      name: this.name,
      localSection: this.localSection,
      partnerProduct: this.partnerProduct,
      partnerSection: this.partnerSection,
      relation: this.relation,
      role: this.role,
      agreedVersion: this.agreedVersion,
    };
  }
}

/**
 * The shared sections register of `set`: every entry of every
 * `SHSEC-SHAR-LST` list of its documents (the Blueprint first), each id
 * once, in list order.
 */
function sharedSectionsOf(set) {
  const out = [];
  const seen = new Set();
  const blueprint = set.nameOf(K_BLUEPRINT_SECTION_ID);
  const names = [...(blueprint === null ? [] : [blueprint]), ...set.names.filter((n) => n !== blueprint)];
  for (const name of names) {
    const doc = set.get(name);
    const lists = Array.from(doc.listPaths)
      .filter((l) => _last(specPathSegments(l)) === K_SHARED_SECTIONS_LIST_ID)
      .sort();
    for (const list of lists) {
      const items = doc.listItems(list);
      for (let i = 0; i < items.length; i++) {
        const item = items[i];
        const id = effectiveListItemSectionId(doc.itemSectionId(item), 'SHSEC-SHAR-xxx', i + 1, 'sharedSections');
        if (seen.has(id)) continue;
        seen.add(id);
        const f = (field) => {
          const v = doc.formField(`${item}/content`, field)?.trim() ?? null;
          return v === null || v.length === 0 ? null : v;
        };
        out.push(
          new SpecSharedSection({
            path: item,
            id,
            name: doc.headline(item),
            localSection: f('localSection'),
            partnerProduct: f('partnerProduct'),
            partnerSection: f('partnerSection'),
            role: f('role'),
            relation: f('relation') ?? 'equal',
            agreedVersion: f('agreedVersion'),
          }),
        );
      }
    }
  }
  return out;
}

/**
 * One side of a check: a product and its document set, read with its own
 * model (its model version stamp).
 */
class SpecSyncSide {
  constructor(
    /** The product's id, as the other side's register names it. */
    product,
    /** The product's documents. */
    set,
    options = {},
  ) {
    this.product = product;
    this.set = set;
    this.modelVersion = options.modelVersion ?? null;
  }

  /** The side's model. */
  get model() {
    return this.set.model;
  }
}

/**
 * The agreed version of one shared section: a fragment holding the section
 * at `path`, read with `model` (default: our side's).
 */
class SpecSyncAgreed {
  constructor(
    /** The fragment's document. */
    document,
    /** The section's path in it. */
    path,
    options = {},
  ) {
    this.document = document;
    this.path = path;
    this.model = options.model ?? null;
  }
}

/**
 * One difference of a shared section: a value at `path` (relative to the
 * section, list items by stored section id), `old` and `newValue` (null:
 * absent on that side).
 */
class SpecSyncDiffEntry {
  constructor(
    /** The value's place, relative to the section. */
    path,
    /** The values compared; null where absent. */
    old,
    newValue,
  ) {
    this.path = path;
    this.old = old;
    this.newValue = newValue;
  }

  /** The canonical JSON form. */
  toJson() {
    return { path: this.path, old: this.old, new: this.newValue };
  }
}

/** The verdict on one shared section. */
class SpecSyncSectionResult {
  constructor(p) {
    this.section = p.section;
    this.side = p.side;
    this.verdict = p.verdict;
    this.ourPath = p.ourPath ?? null;
    this.partnerPath = p.partnerPath ?? null;
    this.relation = p.relation ?? 'equal';
    this.role = p.role ?? null;
    this.reason = p.reason ?? null;
    this.entries = p.entries ?? [];
    this.notComparable = p.notComparable ?? [];
    this.ourChangeItems = p.ourChangeItems ?? [];
    this.partnerChangeItems = p.partnerChangeItems ?? [];
    this.agreed = p.agreed ?? false;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      section: this.section,
      side: this.side,
      ourPath: this.ourPath,
      partnerPath: this.partnerPath,
      relation: this.relation,
      role: this.role,
      verdict: this.verdict,
      reason: this.reason,
      agreed: this.agreed,
      entries: this.entries.map((e) => e.toJson()),
      notComparable: [...this.notComparable],
      ourChangeItems: [...this.ourChangeItems],
      partnerChangeItems: [...this.partnerChangeItems],
    };
  }
}

/** What {@link syncCheck} answers. */
class SpecSyncResult {
  constructor(p) {
    this.product = p.product;
    this.partnerProduct = p.partnerProduct;
    this.partnerAvailable = p.partnerAvailable;
    this.sections = p.sections;
  }

  /** Whether every section is `equal` or `notComparable`. */
  get clean() {
    return this.sections.every((s) => K_SYNC_CLEAN_VERDICTS.includes(s.verdict));
  }

  /** The number of sections per verdict, every verdict named. */
  get counts() {
    const out = {};
    for (const v of Object.values(SpecSyncVerdict)) {
      out[v] = this.sections.filter((s) => s.verdict === v).length;
    }
    return out;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      product: this.product,
      partnerProduct: this.partnerProduct,
      partnerAvailable: this.partnerAvailable,
      clean: this.clean,
      counts: this.counts,
      sections: this.sections.map((s) => s.toJson()),
    };
  }
}

/**
 * Checks the shared sections `ours` declares with `partnerProduct` against
 * the partner's copies (`partner`; null: not given or not readable) and the
 * agreed versions (`agreed`, by our register entry's id)
 * (`tom_specs_release_cycles.md` §RCY-SYN-CHK):
 *
 * - each of our entries naming `partnerProduct` is paired with the
 *   partner's entry naming our product with the two paths crossed; a
 *   pairing needs one provider and one consumer (declarations are
 *   pairwise, each consumer with the provider);
 * - the two copies are compared value by value under each section, list
 *   items by stored section id, derived places left out, texts as the
 *   release has them (release change marks accepted, review marks
 *   rejected); under `subset` our copy must be contained in the partner's;
 * - with an agreed version, each copy is compared with it: `equal`,
 *   `changedHere`, `changedThere` or `conflict` (both changed the same way
 *   is `equal`); without one, the two copies directly: `equal` or
 *   `conflict`;
 * - a value whose place one side's model version does not have is listed
 *   in `notComparable`, never a difference; a section whose comparable
 *   values agree but has such places is `notComparable`;
 * - `oneSided`: declared on one side only, not paired, or a path that holds
 *   nothing; `partnerUnavailable`: `partner` is null.
 *
 * `only` (a synchronization point's sections) keeps only those of our
 * entries, and leaves out the partner's unpaired ones.
 */
function syncCheck(ours, partner, options) {
  const partnerProduct = options.partnerProduct;
  const agreed = options.agreed ?? new Map();
  const only = options.only ?? null;
  const mine = sharedSectionsOf(ours.set).filter(
    (e) => e.partnerProduct === partnerProduct && (only === null || only.includes(e.id)),
  );
  const sections = [];
  if (partner === null) {
    for (const e of mine) {
      sections.push(
        new SpecSyncSectionResult({
          section: e.id,
          side: 'ours',
          ourPath: e.localSection,
          partnerPath: e.partnerSection,
          relation: e.relation,
          role: e.role,
          verdict: SpecSyncVerdict.PARTNER_UNAVAILABLE,
          reason: `the documents of ${partnerProduct} were not given or are not readable`,
          agreed: agreed.has(e.id),
        }),
      );
    }
    return new SpecSyncResult({
      product: ours.product,
      partnerProduct,
      partnerAvailable: false,
      sections,
    });
  }

  const theirs = sharedSectionsOf(partner.set).filter((e) => e.partnerProduct === ours.product);
  const paired = new Set();
  for (const e of mine) {
    const match =
      theirs.find(
        (t) =>
          !paired.has(t.id) &&
          _samePlace(partner.set, t.localSection, e.partnerSection) &&
          _samePlace(ours.set, t.partnerSection, e.localSection),
      ) ?? null;
    if (match !== null) paired.add(match.id);
    sections.push(_check(ours, partner, e, match, agreed.get(e.id) ?? null));
  }
  if (only === null) {
    for (const t of theirs) {
      if (paired.has(t.id)) continue;
      sections.push(
        new SpecSyncSectionResult({
          section: t.id,
          side: 'partner',
          ourPath: t.partnerSection,
          partnerPath: t.localSection,
          relation: t.relation,
          role: _otherRole(t.role),
          verdict: SpecSyncVerdict.ONE_SIDED,
          reason:
            `${partnerProduct} declares ${t.id}; ${ours.product} ` +
            `declares no share of ${t.partnerSection ?? '(no path)'} ` +
            'with it',
        }),
      );
    }
  }
  return new SpecSyncResult({
    product: ours.product,
    partnerProduct,
    partnerAvailable: true,
    sections,
  });
}

function _otherRole(role) {
  switch (role) {
    case 'provider':
      return 'consumer';
    case 'consumer':
      return 'provider';
    default:
      return null;
  }
}

function _check(ours, partner, e, match, agreed) {
  const result = (verdict, r = {}) =>
    new SpecSyncSectionResult({
      section: e.id,
      side: 'ours',
      ourPath: e.localSection,
      partnerPath: e.partnerSection,
      relation: e.relation,
      role: e.role,
      verdict,
      reason: r.reason ?? null,
      entries: r.entries ?? [],
      notComparable: r.notComparable ?? [],
      ourChangeItems: r.ourItems ?? [],
      partnerChangeItems: r.partnerItems ?? [],
      agreed: agreed !== null,
    });

  if (match === null) {
    return result(SpecSyncVerdict.ONE_SIDED, {
      reason: `${partner.product} declares no share of ` + `${e.partnerSection ?? '(no path)'} with ${ours.product}`,
    });
  }
  const roles = new Set([e.role, match.role]);
  if (roles.size !== 2 || !roles.has('provider') || !roles.has('consumer')) {
    return result(SpecSyncVerdict.ONE_SIDED, {
      reason:
        'the two declarations do not pair a provider with a consumer ' +
        `(${e.role ?? '-'}, ${match.role ?? '-'}): each consumer is ` +
        'checked against the provider only',
    });
  }
  const ourAt = resolveSharedSection(ours.set, e.localSection);
  const theirAt = resolveSharedSection(partner.set, e.partnerSection);
  if (ourAt === null) {
    return result(SpecSyncVerdict.ONE_SIDED, {
      reason: `${e.localSection ?? '(no path)'} holds nothing in ${ours.product}`,
    });
  }
  if (theirAt === null) {
    return result(SpecSyncVerdict.ONE_SIDED, {
      reason: `${e.partnerSection ?? '(no path)'} holds nothing in ${partner.product}`,
    });
  }
  const ourDoc = ours.set.get(ourAt.document);
  const theirDoc = partner.set.get(theirAt.document);
  const localSection = ourAt.path;
  const partnerSection = theirAt.path;
  const o = sharedSectionValues(ours.model, ourDoc, localSection);
  const t = sharedSectionValues(partner.model, theirDoc, partnerSection);
  const ourItems = _changeItems(ourDoc, localSection);
  const partnerItems = _changeItems(theirDoc, partnerSection);
  const subset = e.relation === 'subset';

  // The places one side's model does not have: never a difference.
  const notComparable = new Set();
  const comparableOnly = (side, other, otherSection) => {
    for (const key of Array.from(side.keys())) {
      if (!_placeExists(other, otherSection, key)) {
        notComparable.add(key);
        side.delete(key);
      }
    }
  };

  comparableOnly(o, partner.model, partnerSection);
  comparableOnly(t, ours.model, localSection);
  let a = null;
  if (agreed !== null) {
    a = sharedSectionValues(agreed.model ?? ours.model, agreed.document, agreed.path);
    for (const key of Array.from(a.keys())) {
      if (!_placeExists(ours.model, localSection, key) || !_placeExists(partner.model, partnerSection, key)) {
        notComparable.add(key);
        a.delete(key);
      }
    }
  }
  const nc = Array.from(notComparable).sort();

  let entries;
  let verdict;
  const settled = (between) =>
    between.length === 0
      ? nc.length === 0
        ? SpecSyncVerdict.EQUAL
        : SpecSyncVerdict.NOT_COMPARABLE
      : SpecSyncVerdict.CONFLICT;
  if (a === null) {
    entries = _diff(o, t, subset);
    verdict = settled(entries);
  } else {
    const here = _diff(a, o);
    const there = _diff(a, t, subset);
    if (here.length === 0 && there.length === 0) {
      entries = [];
      verdict = nc.length === 0 ? SpecSyncVerdict.EQUAL : SpecSyncVerdict.NOT_COMPARABLE;
    } else if (there.length === 0) {
      entries = here;
      verdict = SpecSyncVerdict.CHANGED_HERE;
    } else if (here.length === 0) {
      entries = there;
      verdict = SpecSyncVerdict.CHANGED_THERE;
    } else {
      entries = _diff(o, t, subset);
      verdict = settled(entries);
    }
  }
  return result(verdict, {
    reason: verdict === SpecSyncVerdict.NOT_COMPARABLE ? `places one model version has only: ${nc.join(', ')}` : null,
    entries,
    notComparable: nc,
    ourItems,
    partnerItems,
  });
}

/**
 * The differences of `to` from `from`, sorted by place: every place either
 * holds differently. Under `subset` only the places `from` holds count
 * (`from` contained in `to`).
 */
function _diff(from, to, subset = false) {
  const keys = Array.from(new Set([...from.keys(), ...(subset ? [] : to.keys())])).sort();
  const out = [];
  for (const k of keys) {
    const x = from.get(k) ?? null;
    const y = to.get(k) ?? null;
    if (x !== y) out.push(new SpecSyncDiffEntry(k, x, y));
  }
  return out;
}

/**
 * Whether `a` and `b` name one place of `set`: written the same, or
 * resolving to the same section.
 */
function _samePlace(set, a, b) {
  if (a === null || b === null) return false;
  if (a === b) return true;
  const x = resolveSharedSection(set, a);
  const y = resolveSharedSection(set, b);
  return x !== null && y !== null && x.document === y.document && x.path === y.path;
}

/**
 * A section of a document set: the document's name and the section's
 * storage path.
 */
class SpecResolvedSection {
  constructor(
    /** The name of the document holding it. */
    document,
    /** Its path as the document stores it (list items by position). */
    path,
  ) {
    this.document = document;
    this.path = path;
  }
}

/**
 * The section `path` names in `set`, or null when no document holds values
 * under it. A segment may name a list item by its position
 * (`EXTINT-ITEM-LST-1`) or by its section id (`EXTINT-ITEM-1`, stored or
 * positional), so a register entry may name a section either way; a renamed
 * id no longer resolves under its old name.
 */
function resolveSharedSection(set, path) {
  if (path === null || path === undefined || path.length === 0) return null;
  const refl = new SpecReflection(set.model);
  for (const n of set.names) {
    const doc = set.get(n);
    const segs = specPathSegments(path);
    let cur = segs[0];
    if (!doc.hasValuesUnder(cur)) continue;
    let ok = true;
    for (const seg of segs.slice(1)) {
      const cand = `${cur}/${seg}`;
      if (refl.resolve(cand) !== null && doc.hasValuesUnder(cand)) {
        cur = cand;
        continue;
      }
      let found = null;
      for (const l of doc.listPaths) {
        if (!l.startsWith(`${cur}/`) || l.substring(cur.length + 1).includes('/')) {
          continue;
        }
        const items = doc.listItems(l);
        const pattern = refl.resolve(l)?.field?.sectionIdPattern ?? null;
        for (let i = 0; i < items.length && found === null; i++) {
          const id = effectiveListItemSectionId(
            doc.itemSectionId(items[i]),
            pattern,
            i + 1,
            _last(specPathSegments(l)),
          );
          if (id === seg) found = items[i];
        }
        if (found !== null) break;
      }
      if (found === null) {
        ok = false;
        break;
      }
      cur = found;
    }
    if (ok && doc.hasValuesUnder(cur)) return new SpecResolvedSection(n, cur);
  }
  return null;
}

/** The heading change ids at and below `path`, sorted, each once. */
function _changeItems(doc, path) {
  const out = new Set();
  for (const p of doc.changesPaths) {
    if (p === path || p.startsWith(`${path}/`) || _itemOf(p, path)) {
      for (const c of doc.changes(p) ?? []) out.add(c);
    }
  }
  return Array.from(out)
    .filter((s) => s.length > 0)
    .sort();
}

function _escapeRegExp(s) {
  return s.replace(/[.*+?^${}()|[\]\\/-]/g, '\\$&');
}

function _itemOf(p, path) {
  return new RegExp(`^${_escapeRegExp(path)}-[0-9]+(/|$)`).test(p);
}

function _last(xs) {
  return xs[xs.length - 1];
}

/**
 * Whether the relative place `key` of a section at `section` exists in
 * `model`: its path resolves, list items read at any position.
 */
function _placeExists(model, section, key) {
  const refl = new SpecReflection(model);
  const res = refl.resolve(_placePath(section, key));
  if (res === null) return false;
  const hash = key.indexOf('#');
  if (hash < 0) return true;
  const name = key.substring(hash + 1);
  return res.field?.formFields.some((f) => f.name === name) ?? false;
}

/**
 * The document path of `key` under `section`, a list item `X[id]` read as
 * `X-1`, a form field `#f` and a headline `@headline` dropped; under a share
 * of a whole list, its items beside the list's segment.
 */
function _placePath(section, key) {
  let k = key;
  const hash = k.indexOf('#');
  if (hash >= 0) k = k.substring(0, hash);
  if (k.endsWith('@headline')) k = k.substring(0, k.length - 9);
  if (k.endsWith('/')) k = k.substring(0, k.length - 1);
  const raw = k.split('/').filter((s) => s.length > 0);
  const segs = raw.map((s) => s.replace(/\[[^\]]*\]$/, '-1'));
  const own = specPathSegments(section);
  // A share of a whole list: its items stand beside the list's segment.
  if (raw.length > 0 && raw[0].startsWith(`${_last(own)}[`)) {
    return [...own.slice(0, own.length - 1), ...segs].join('/');
  }
  return [section, ...segs].join('/');
}

/**
 * Every value of the section at `path` of `doc`, keyed relative to it: a
 * content leaf by its relative path, a form field `<form path>#<field>`, a
 * headline `<path>@headline` (the section's own `@headline`); a list item's
 * segment written `<list>[<stored section id>]`, so items are matched by id
 * whatever their position. Derived places (`derivedFrom`, `inverseOf`,
 * `summaryOf`) are never shared and left out; empty values are absent;
 * texts are read as the release has them (release change marks accepted,
 * review marks rejected, annotation blocks removed).
 */
function sharedSectionValues(model, doc, path) {
  const refl = new SpecReflection(model);
  const out = new Map();
  const under = (p) => p === path || p.startsWith(`${path}/`) || _itemOf(p, path);
  const text = (v) => specCompareViewText(v, SpecCompareView.RELEASE).trim();

  const keyCache = new Map();
  const key = (p) => {
    let k = keyCache.get(p);
    if (k === undefined) {
      k = _relativeKey(doc, model, path, p);
      keyCache.set(p, k);
    }
    return k;
  };

  for (const p of doc.contentPaths) {
    if (!under(p)) continue;
    const f = refl.resolve(p)?.field ?? null;
    if (f !== null && (f.derivedFrom !== null || f.summaryOf !== null)) continue;
    const v = text(doc.content(p) ?? '');
    if (v.length > 0) out.set(key(p), v);
  }
  for (const p of doc.formPaths) {
    if (!under(p)) continue;
    const f = refl.resolve(p)?.field ?? null;
    if (f !== null && (f.derivedFrom !== null || f.summaryOf !== null)) continue;
    for (const name of doc.formFieldNames(p)) {
      const spec = f?.formFields.find((x) => x.name === name) ?? null;
      if (spec !== null && (spec.derivedFrom !== null || spec.inverseOf !== null || spec.summaryOf !== null)) {
        continue;
      }
      const v = text(doc.formField(p, name) ?? '');
      if (v.length > 0) out.set(`${key(p)}#${name}`, v);
    }
  }
  for (const p of doc.headlinePaths) {
    if (!under(p)) continue;
    const v = (doc.headline(p) ?? '').trim();
    if (v.length === 0) continue;
    const k = key(p);
    out.set(k.length === 0 ? '@headline' : `${k}@headline`, v);
  }
  return out;
}

/**
 * The key of `p` relative to `section`: its segments after the section's,
 * each list item segment `<base>-<n>` as `<base>[<stored id>]`; a list item
 * that is the section itself (a section path ending in an item) keeps its
 * own path as the anchor.
 */
function _relativeKey(doc, model, section, p) {
  const full = specPathSegments(p);
  const own = specPathSegments(section);
  let anchor = own.length;
  // A share of a whole list: its items stand beside the list's segment.
  if (full.length >= anchor && full[anchor - 1] !== _last(own)) anchor--;
  const out = [];
  let prefix = full.slice(0, anchor).join('/');
  for (let i = anchor; i < full.length; i++) {
    const seg = full[i];
    const split = splitListItemSegment(seg);
    const listPath = split === null ? null : `${prefix}/${split.base}`;
    const itemPath = `${prefix}/${seg}`;
    if (split !== null && doc.listItems(listPath).includes(itemPath)) {
      const items = doc.listItems(listPath);
      const pattern = new SpecReflection(model).resolve(listPath)?.field?.sectionIdPattern ?? null;
      const id = effectiveListItemSectionId(
        doc.itemSectionId(itemPath),
        pattern,
        items.indexOf(itemPath) + 1,
        split.base,
      );
      out.push(`${split.base}[${id}]`);
    } else {
      out.push(seg);
    }
    prefix = itemPath;
  }
  return out.join('/');
}

/**
 * An extract: `document` holding the section at `path` and the `referenced`
 * entries of its own document, `fragments` the entries of the other
 * documents of the set, `external` the ids named but found in no document.
 */
class SpecSectionExtract {
  constructor(
    /** The extract's document. */
    document,
    /** The section's path. */
    path,
    /** The paths of the referenced entries of the section's own document. */
    referenced,
    /** The ids referenced that no document holds an entry of. */
    external,
    /**
     * `fragments`: a fragment per other document of the set holding
     * referenced entries, in the set's order.
     */
    { fragments = [] } = {},
  ) {
    this.document = document;
    this.path = path;
    this.referenced = referenced;
    this.external = external;
    this.fragments = fragments;
  }
}

/**
 * A fragment of an extract (SOM §12.9): the document `name` of the set (its
 * root `rootType`) with only the `referenced` entries kept, in their own
 * model places.
 */
class SpecExtractFragment {
  constructor(
    /** The document's name in the set. */
    name,
    /** The root type the document populates. */
    rootType,
    /** The document with only the referenced entries kept. */
    document,
    /** The paths of the referenced entries. */
    referenced,
  ) {
    this.name = name;
    this.rootType = rootType;
    this.document = document;
    this.referenced = referenced;
  }
}

/**
 * The documents of an extract's text (SOM §12.9), in order: the text split
 * at each line that is `---` alone (a YAML document separator), each part as
 * written; a text without one is one document. The first is the fragment of
 * the section's own document, each later one a fragment of another document
 * of the set holding its referenced entries.
 */
function extractBodyDocuments(text) {
  const parts = text.split(/^---$\n?/m);
  return [parts[0], ...parts.slice(1).filter((p) => p.trim().length > 0)];
}

/**
 * The extract of the section at `path` of `doc` (`tom_specs_model_rules.md`
 * §9.7.1; SOM §12.9): a document holding the section's subtree and, one
 * level deep, the list entries its reference fields name.
 *
 * An id `doc` holds no entry of is looked up in the other documents of
 * `set` (the release's documents; `doc` itself, when the set holds it, is
 * passed over): the first document that holds it gives the entry, the
 * Blueprint looked in last, since a Phase 3 document holds the full entry of
 * an id the Blueprint summarises. Each document that gives an entry becomes
 * a fragment of its own ({@link SpecSectionExtract.fragments}, in the set's
 * order): the document with only those entries kept, in their own model
 * places. The ids no document holds are answered in
 * {@link SpecSectionExtract.external}.
 */
function sectionExtract(model, doc, path, { set = null } = {}) {
  const refl = new SpecReflection(model);

  // The ids the section's reference fields name.
  const ids = [];
  for (const p of doc.formPaths) {
    if (!(p === path || p.startsWith(`${path}/`) || _itemOf(p, path))) continue;
    const f = refl.resolve(p)?.field ?? null;
    const specs = f?.formFields ?? [];
    for (const spec of specs) {
      if (spec.refersTo.length === 0) continue;
      const v = doc.formField(p, spec.name) ?? '';
      for (const id of v.split(',')) {
        const t = id.trim();
        if (t.length > 0 && !ids.includes(t)) ids.push(t);
      }
    }
  }
  const referenced = [];
  const missing = [];
  for (const id of ids) {
    const at = _itemWithId(doc, model, id);
    if (at === null) {
      missing.push(id);
    } else if (!(at === path || at.startsWith(`${path}/`) || _itemOf(at, path))) {
      referenced.push(at);
    }
  }

  // The ids the section's own document does not hold, from the other
  // documents of the set.
  const hasSet = set !== null && set !== undefined;
  const blueprint = !hasSet || set.blueprintRoot === null ? null : set.nameOf(set.blueprintRoot);
  const others = [];
  if (hasSet) {
    for (const n of set.names) {
      if (n !== blueprint && set.get(n) !== doc) others.push(n);
    }
    if (blueprint !== null && set.get(blueprint) !== doc) others.push(blueprint);
  }
  const found = new Map();
  const external = [];
  for (const id of missing) {
    let holder = null;
    for (const n of others) {
      const at = _itemWithId(set.get(n), model, id);
      if (at === null) continue;
      if (!found.has(n)) found.set(n, []);
      found.get(n).push(at);
      holder = n;
      break;
    }
    if (holder === null) external.push(id);
  }
  const fragments = [];
  if (hasSet) {
    for (const n of set.names) {
      const paths = found.get(n);
      if (paths === undefined) continue;
      fragments.push(new SpecExtractFragment(n, set.rootOf(n), _keepOnly(set.get(n), new Set(paths)), paths));
    }
  }
  return new SpecSectionExtract(
    _keepOnly(doc, new Set([path, ...referenced])),
    path,
    referenced,
    external,
    { fragments },
  );
}

/**
 * A copy of `doc` holding only the subtrees at `roots` and the list
 * structure that holds them.
 */
function _keepOnly(doc, roots) {
  const out = new SpecDocument();
  out.modelVersion = doc.modelVersion;
  out.loadJson(doc.toJson());
  const keep = (p, roots) => {
    for (const r of roots) {
      if (
        p === r ||
        p.startsWith(`${r}/`) ||
        _itemOf(p, r) ||
        r.startsWith(`${p}/`) ||
        new RegExp(`^${_escapeRegExp(p)}-[0-9]+(/|$)`).test(r)
      ) {
        return true;
      }
    }
    return false;
  };

  // Keep the subtrees and the list structure that holds them; drop
  // everything else.
  for (const p of Array.from(out.contentPaths)) {
    if (!keep(p, roots)) out.setContent(p, '');
  }
  for (const p of Array.from(out.formPaths)) {
    if (keep(p, roots)) continue;
    for (const n of Array.from(out.formFieldNames(p))) {
      out.setFormField(p, n, '');
    }
  }
  for (const p of Array.from(out.headlinePaths)) {
    if (!keep(p, roots)) out.setHeadline(p, '');
  }
  for (const p of Array.from(out.codeSpecPaths)) {
    if (!keep(p, roots)) out.setCodeSpec(p, '');
  }
  for (const p of Array.from(out.unitsPaths)) {
    if (!keep(p, roots)) out.setUnits(p, '');
  }
  for (const p of Array.from(out.changesPaths)) {
    if (!keep(p, roots)) out.setChanges(p, []);
  }
  // Only the trailing items a list does not keep go: an item before a kept
  // one stays, empty, so the kept item keeps the position its path names
  // (an item of a scalar list holds no nested value to keep it otherwise).
  for (const l of Array.from(out.listPaths)) {
    for (const item of [...out.listItems(l)].reverse()) {
      if (keep(item, roots) || out.hasValuesUnder(item)) break;
      out.removeListItem(item);
    }
  }
  return out;
}

/**
 * `fragment`, an extract of the section at `path`, with each list item along
 * `path` at the position `path` names: an extract taken before
 * `sectionExtract` kept the items before a kept one (an item of a scalar
 * list, notably) holds it at an earlier position. Each such item is found by
 * the stored section id `reference` holds at that position and moved there,
 * empty items standing in for the ones left out. A list item the fragment
 * already holds at its position, or one `reference` gives no stored id to,
 * is left as it is. Changes `fragment` and returns it.
 */
function alignExtract(model, fragment, reference, path) {
  let prefix = '';
  for (const seg of specPathSegments(path)) {
    const target = prefix === '' ? seg : `${prefix}/${seg}`;
    const split = splitListItemSegment(seg);
    if (split !== null && prefix !== '') {
      const listPath = `${prefix}/${split.base}`;
      const id = reference.itemSectionId(target);
      const items = fragment.listItems(listPath);
      if (id !== null && !(items.includes(target) && fragment.itemSectionId(target) === id)) {
        const at = items.filter((i) => fragment.itemSectionId(i) === id);
        if (at.length === 1 && items.indexOf(at[0]) < split.seq - 1) {
          while (fragment.listItems(listPath).length < split.seq) {
            fragment.addListItem(listPath);
          }
          fragment.moveListItem(model, at[0], split.seq - 1);
        }
      }
    }
    prefix = target;
  }
  return fragment;
}

/** The path of the list item of `doc` whose effective section id is `id`. */
function _itemWithId(doc, model, id) {
  const refl = new SpecReflection(model);
  for (const l of doc.listPaths) {
    const items = doc.listItems(l);
    let pattern = null;
    for (let i = 0; i < items.length; i++) {
      const stored = doc.itemSectionId(items[i]);
      if (stored === id) return items[i];
      if (stored !== null) continue;
      if (pattern === null) pattern = refl.resolve(l)?.field?.sectionIdPattern ?? '';
      const eff = effectiveListItemSectionId(
        null,
        pattern.length === 0 ? null : pattern,
        i + 1,
        _last(specPathSegments(l)),
      );
      if (eff === id) return items[i];
    }
  }
  return null;
}

module.exports = {
  SpecSyncVerdict,
  K_SYNC_CLEAN_VERDICTS,
  K_BLUEPRINT_SECTION_ID,
  K_SHARED_SECTIONS_LIST_ID,
  SpecSharedSection,
  sharedSectionsOf,
  SpecSyncSide,
  SpecSyncAgreed,
  SpecSyncDiffEntry,
  SpecSyncSectionResult,
  SpecSyncResult,
  syncCheck,
  SpecResolvedSection,
  resolveSharedSection,
  sharedSectionValues,
  SpecSectionExtract,
  SpecExtractFragment,
  sectionExtract,
  extractBodyDocuments,
  alignExtract,
};
