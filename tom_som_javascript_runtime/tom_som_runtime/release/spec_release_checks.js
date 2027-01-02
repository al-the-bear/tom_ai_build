'use strict';

/**
 * The checks of a release's `PRM` together with its set
 * (`tom_specs_model_rules.md` §2.7, *the seven checks*;
 * `tom_specs_release_cycles.md` §RCY-PRM-CHK). A port of
 * `tom_som_dart_runtime/lib/src/release/spec_release_checks.dart` (by way of
 * the TypeScript runtime's `release/spec_release_checks.ts`).
 *
 * {@link releaseChecks} runs the checks one release can decide alone:
 * references, categories, blocked features, heading change ids, defect
 * details and delivery. {@link releaseLineFindings} runs the one that needs a
 * product's other releases: version, base and the releases in work per line.
 */

const { SpecReflection } = require('../spec_reflection');
const { effectiveListItemSectionId } = require('../spec_section_id');
const { K_RELEASE_VERSION_PATTERN, SpecChangeItemRef } = require('./spec_change_items');
const { SpecRelease } = require('./spec_release');

/** The code of a release finding: which check found it. */
const SpecReleaseFindingCode = Object.freeze({
  /**
   * A reference of the `PRM` does not resolve: a feature, requirement or
   * stage of the Blueprint, a provider, an interface section, a shared
   * section, a change item, a replayed item, the base release's version.
   */
  PRM_REFERENCE: 'prmReference',
  /**
   * A change item's category is not one the release's kind accepts
   * ({@link K_RELEASE_CATEGORY_TABLE}); as info, a category the kind accepts
   * only on a person's judgement (urgent, fix-sized).
   */
  PRM_CATEGORY: 'prmCategory',
  /**
   * A category C item names a feature a dependency change of the `PRM` needs
   * while that change is still unavailable for the release.
   */
  PRM_BLOCKED_FEATURE: 'prmBlockedFeature',
  /**
   * A heading change id names no item of the change set, or a qualified item
   * of a release that is not taken in.
   */
  PRM_UNNAMED_CHANGE: 'prmUnnamedChange',
  /**
   * An item `specified` or later appears in no heading's change ids (and does
   * not only change code).
   */
  PRM_UNCHANGED_ITEM: 'prmUnchangedItem',
  /**
   * A category F item lacks part of its defect detail: root cause,
   * clarification, regression test, red-green evidence, escape note. Info
   * before a gate, a finding at one.
   */
  PRM_DEFECT_DETAIL: 'prmDefectDetail',
  /**
   * A clarification's `origin` names this release, but no category F item of
   * its change set.
   */
  PRM_CLARIFICATION_ORIGIN: 'prmClarificationOrigin',
  /**
   * An item is `delivered` without a delivery record entry holding all five
   * conditions, or a `released` release lacks its delivery record or its
   * change report.
   */
  PRM_DELIVERY: 'prmDelivery',
  /** Two releases of one product have one version ({@link releaseLineFindings}). */
  PRM_VERSION: 'prmVersion',
  /**
   * A release's base is no release of the product, or not a released one
   * ({@link releaseLineFindings}).
   */
  PRM_BASE: 'prmBase',
  /**
   * A second release that is not an emergency is in work on one line
   * ({@link releaseLineFindings}).
   */
  PRM_LINE_IN_WORK: 'prmLineInWork',
});

/** The finding codes in their declared order (the order findings sort by). */
const _CODE_ORDER = Object.values(SpecReleaseFindingCode);

/** How much a release finding weighs. */
const SpecReleaseSeverity = Object.freeze({
  /** The `PRM` is invalid. */
  FINDING: 'finding',
  /** Reported for a person; it does not make the `PRM` invalid. */
  INFO: 'info',
});

/** One finding of the release checks. */
class SpecReleaseFinding {
  constructor(p) {
    this.code = p.code;
    this.document = p.document;
    this.path = p.path;
    this.message = p.message;
    this.severity = p.severity ?? SpecReleaseSeverity.FINDING;
    this.field = p.field ?? null;
    this.concerns = p.concerns ?? null;
  }

  /** Whether it is an info entry. */
  get isInfo() {
    return this.severity === SpecReleaseSeverity.INFO;
  }

  /** The canonical JSON form the corpus compares. */
  toJson() {
    return {
      code: this.code,
      severity: this.severity,
      document: this.document,
      path: this.path,
      field: this.field,
      concerns: this.concerns,
      message: this.message,
    };
  }

  toString() {
    return (
      `[${this.code}${this.isInfo ? ' info' : ''}] ${this.path}` +
      `${this.field === null ? '' : ` ${this.field}`}` +
      `${this.concerns === null ? '' : ` (${this.concerns})`}: ${this.message}`
    );
  }
}

/** The release kinds, in the model's order (`ReleaseKind`). */
const K_RELEASE_KINDS = Object.freeze([
  'initial',
  'emergency',
  'patch',
  'minor',
  'major',
]);

/** The change categories A to F, in the model's order (`ChangeCategory`). */
const K_CHANGE_CATEGORIES = Object.freeze([
  'aRequest',
  'bInternal',
  'cFeature',
  'dFix',
  'eCoreIdea',
  'fDefect',
]);

/**
 * Which categories each release kind takes (`tom_specs_release_cycles.md`
 * §RCY-MOD-KND): kind → category → the condition it is taken on, in the
 * model's order. A category a kind does not list is not accepted. The
 * conditions:
 *
 * - `yes`: taken;
 * - `urgent`: an emergency takes it only when urgent, and `fixSized`: a patch
 *   takes an A item only when it is fix-sized — both need judgement,
 *   "confirmed by a person in the planning review", so the check reports them
 *   as info;
 * - `notBlocked`: a minor takes a C feature only when it is no longer
 *   blocked, which `prmBlockedFeature` checks (for every kind).
 *
 * The initial development has no change set: it accepts no category.
 */
const K_RELEASE_CATEGORY_TABLE = new Map([
  ['initial', new Map()],
  [
    'emergency',
    new Map([
      ['dFix', 'urgent'],
      ['fDefect', 'urgent'],
    ]),
  ],
  [
    'patch',
    new Map([
      ['aRequest', 'fixSized'],
      ['dFix', 'yes'],
      ['fDefect', 'yes'],
    ]),
  ],
  [
    'minor',
    new Map([
      ['aRequest', 'yes'],
      ['bInternal', 'yes'],
      ['cFeature', 'notBlocked'],
      ['dFix', 'yes'],
      ['fDefect', 'yes'],
    ]),
  ],
  [
    'major',
    new Map([
      ['aRequest', 'yes'],
      ['bInternal', 'yes'],
      ['cFeature', 'yes'],
      ['dFix', 'yes'],
      ['eCoreIdea', 'yes'],
      ['fDefect', 'yes'],
    ]),
  ],
]);

/**
 * The condition on which a release of `kind` takes an item of `category`
 * ({@link K_RELEASE_CATEGORY_TABLE}), or `null` when it does not take it.
 */
function releaseCategoryCondition(kind, category) {
  return K_RELEASE_CATEGORY_TABLE.get(kind)?.get(category) ?? null;
}

/** The item statuses from `specified` on: the item has changed sections. */
const K_CHANGED_ITEM_STATUSES = Object.freeze([
  'specified',
  'realized',
  'delivered',
]);

/** The item statuses of an item no longer taken by the release. */
const K_LEFT_ITEM_STATUSES = Object.freeze(['dropped', 'moved']);

/**
 * The root causes whose defect may change only code: a test not derived (F1)
 * or a wrong test (F2) may add only a test.
 */
const K_CODE_ONLY_ROOT_CAUSES = Object.freeze([
  'f1TestNotDerived',
  'f2TestWrong',
]);

/** The feature registry, by the section id of its entries' class. */
const K_FEATURE_REGISTRY = Object.freeze(['FPE']);

/** The requirement registries a change item's `requirements` name. */
const K_REQUIREMENT_REGISTRIES = Object.freeze([
  'FRE',
  'TERQ',
  'SECRQ',
  'ORRQ',
]);

/** The stage registry. */
const K_STAGE_REGISTRY = Object.freeze(['STAGE']);

/** The deferred scope register of the Blueprint. */
const K_DEFERRED_REGISTRY = Object.freeze(['DFSCP']);

/** The shared sections register. */
const K_SHARED_SECTION_REGISTRY = Object.freeze(['SHSEC']);

/**
 * The ids the list entries of `documents` declare, by the section id of
 * their element class (`FPE`, `FRE`, `STAGE`, …): each entry's stored id,
 * else its positional one, in list order (lists sorted by path).
 */
function releaseRegistryIds(model, documents) {
  const refl = new SpecReflection(model);
  const ids = new Map();
  for (const d of documents) {
    for (const listPath of Array.from(d.listPaths).sort(_cmp)) {
      const listRes = refl.resolve(listPath);
      const pattern = listRes?.field?.sectionIdPattern ?? null;
      const stem = listRes?.field?.name ?? (listPath.split('/').pop());
      const items = d.listItems(listPath);
      for (let i = 0; i < items.length; i++) {
        const sectionId = refl.resolve(items[i])?.targetClass?.sectionId ?? null;
        if (sectionId === null || sectionId === '') continue;
        let set = ids.get(sectionId);
        if (set === undefined) {
          set = new Set();
          ids.set(sectionId, set);
        }
        set.add(effectiveListItemSectionId(d.itemSectionId(items[i]), pattern, i + 1, stem));
      }
    }
  }
  return ids;
}

/**
 * The checks of the release of `set` (`tom_specs_model_rules.md` §2.7,
 * checks 1 to 5 and 7; check 6 is {@link releaseLineFindings}). A set without
 * a `PRM` answers no finding. `atGate`: the defect details are complete at a
 * gate, so a missing part is a finding; before it, an info entry.
 *
 * The findings are sorted by code (in {@link SpecReleaseFindingCode} order),
 * then path, field, concerns and message, each compared by UTF-16 code units.
 */
function releaseChecks(set, options = {}) {
  const release = SpecRelease.read(set);
  if (release === null) return [];
  return releaseFindings(release, options);
}

/** {@link releaseChecks} of a release already read. */
function releaseFindings(release, options = {}) {
  const c = new _Checks(release, options.atGate === true);
  c.references();
  c.categories();
  c.blockedFeatures();
  c.changeIds();
  c.defects();
  c.delivery();
  return sortReleaseFindings(c.out);
}

/** UTF-16 code-unit order, as Dart's `String.compareTo`. */
function _cmp(a, b) {
  return a < b ? -1 : a > b ? 1 : 0;
}

/** `findings` in the order {@link releaseChecks} answers them. */
function sortReleaseFindings(findings) {
  const cmp = (a, b) => {
    const c = _CODE_ORDER.indexOf(a.code) - _CODE_ORDER.indexOf(b.code);
    if (c !== 0) return c;
    const pairs = [
      [a.path, b.path],
      [a.field ?? '', b.field ?? ''],
      [a.concerns ?? '', b.concerns ?? ''],
      [a.message, b.message],
    ];
    for (const [x, y] of pairs) {
      const d = _cmp(x, y);
      if (d !== 0) return d;
    }
    return 0;
  };
  return Object.freeze(Array.from(findings).sort(cmp));
}

/**
 * Check 6 of `tom_specs_model_rules.md` §2.7 over a product's releases: every
 * version is unique in its product (`prmVersion`, at each later release
 * naming the earlier one's document), every base is a release of the product
 * that is released (`prmBase`), and at most one release that is not an
 * emergency is in work per line (`prmLineInWork`, at each release after the
 * first, the line read from `line`, else `<major>.x` of the version). The
 * releases are taken in the order given; so are the findings.
 */
function releaseLineFindings(releases) {
  const out = [];
  const seen = new Map();
  const inWork = new Map();
  for (const r of releases) {
    const rel = r.release;
    const product = rel.product ?? '';
    const version = rel.version;
    if (version !== null && version !== '') {
      const key = `${product}@${version}`;
      const earlier = seen.get(key);
      if (earlier !== undefined) {
        out.push(
          new SpecReleaseFinding({
            code: SpecReleaseFindingCode.PRM_VERSION,
            document: r.prmName,
            path: rel.path,
            field: 'version',
            concerns: earlier.prmName,
            message: `version ${version} of ${product} is the version of ${earlier.prmName} too`,
          }),
        );
      } else {
        seen.set(key, r);
      }
    }
    const base = rel.base;
    if (base !== null && base !== '' && rel.kind !== 'initial') {
      let found = null;
      for (const o of releases) {
        if (o.release.product === rel.product && o.release.version === base) {
          found = o;
          break;
        }
      }
      if (found === null) {
        out.push(
          new SpecReleaseFinding({
            code: SpecReleaseFindingCode.PRM_BASE,
            document: r.prmName,
            path: rel.path,
            field: 'base',
            concerns: base,
            message: `the base ${base} is no release of ${product}`,
          }),
        );
      } else if (found.release.status !== 'released') {
        out.push(
          new SpecReleaseFinding({
            code: SpecReleaseFindingCode.PRM_BASE,
            document: r.prmName,
            path: rel.path,
            field: 'base',
            concerns: found.prmName,
            message:
              `the base ${base} is ${found.release.status ?? 'without a status'}, ` +
              'not released',
          }),
        );
      }
    }
    if (rel.status === 'inWork' && rel.kind !== 'emergency') {
      const line = releaseLineOf(rel);
      const key = `${product}@${line}`;
      const first = inWork.get(key);
      if (first !== undefined) {
        out.push(
          new SpecReleaseFinding({
            code: SpecReleaseFindingCode.PRM_LINE_IN_WORK,
            document: r.prmName,
            path: rel.path,
            field: 'status',
            concerns: first.prmName,
            message:
              `line ${line} of ${product} has ${first.prmName} in work ` +
              'already; one release that is not an emergency is in work per line',
          }),
        );
      } else {
        inWork.set(key, r);
      }
    }
  }
  return Object.freeze(out);
}

/**
 * The line of a release: its `line`, else `<major>.x` of its version, else
 * the empty string.
 */
function releaseLineOf(release) {
  const line = release.line;
  if (line !== null && line !== '') return line;
  const version = release.version ?? '';
  const dot = version.indexOf('.');
  return dot > 0 ? `${version.substring(0, dot)}.x` : '';
}

/**
 * Whether the dependency change `d` is available for a release planned for
 * `plannedRelease`: every todo it filed (`spec.generated`, at least one) is
 * `completed`, or its planned availability (`spec.plannedAvailability`, which
 * the dependency update writes; else the entry's own `due`) is not later than
 * the planned release date (both ISO 8601 dates). Otherwise it is still
 * unavailable.
 */
function dependencyChangeAvailable(d, plannedRelease) {
  if (d.generated.length > 0 && d.generated.every((g) => g.status === 'completed')) {
    return true;
  }
  const due = _date(d.plannedAvailability ?? d.due);
  const planned = _date(plannedRelease);
  return due !== null && planned !== null && _cmp(due, planned) <= 0;
}

const _ISO_DATE = /^[0-9]{4}-[0-9]{2}-[0-9]{2}/;

/** The `YYYY-MM-DD` an ISO 8601 date or date-time starts with, or `null`. */
function _date(v) {
  if (v === null) return null;
  const m = _ISO_DATE.exec(v);
  return m === null ? null : m[0];
}

class _Checks {
  constructor(r, atGate) {
    this.r = r;
    this.atGate = atGate;
    this.out = [];
    this._declared = null;
    this.refl = r.set.refl;
  }

  get doc() {
    return this.r.prmName;
  }

  add(code, path, message, opts = {}) {
    this.out.push(
      new SpecReleaseFinding({
        code,
        document: this.doc,
        path,
        field: opts.field ?? null,
        concerns: opts.concerns ?? null,
        message,
        severity: opts.info === true ? SpecReleaseSeverity.INFO : SpecReleaseSeverity.FINDING,
      }),
    );
  }

  /** The items still taken by the release. */
  get taken() {
    return this.r.changeItems.filter((i) => !K_LEFT_ITEM_STATUSES.includes(i.status));
  }

  get itemIds() {
    return new Set(this.r.changeItems.map((i) => i.id));
  }

  /** The documents of the set other than the `PRM`, by name, in set order. */
  get specDocuments() {
    const out = [];
    for (const n of this.r.set.names) {
      if (n !== this.r.prmName) out.push([n, this.r.set.get(n)]);
    }
    return out;
  }

  /**
   * Element class section id → the ids its entries declare, over every
   * document of the set other than the `PRM`.
   */
  get declared() {
    if (this._declared !== null) return this._declared;
    this._declared = releaseRegistryIds(
      this.r.set.model,
      this.specDocuments.map(([, d]) => d),
    );
    return this._declared;
  }

  // -------------------------------------------------------------------------
  // 1. References
  // -------------------------------------------------------------------------

  references() {
    const r = this.r;
    const rel = r.release;
    if (rel.kind === 'initial') {
      if ((rel.base ?? '') !== '') {
        this.add(
          SpecReleaseFindingCode.PRM_REFERENCE,
          rel.path,
          `the initial development has no base release, but names ${rel.base}`,
          { field: 'base', concerns: rel.base },
        );
      }
    } else if ((rel.base ?? '') === '') {
      this.add(
        SpecReleaseFindingCode.PRM_REFERENCE,
        rel.path,
        'a release that is not the initial development names its base release',
        { field: 'base' },
      );
    } else {
      this._version(rel.path, 'base', rel.base, 'the base release');
    }
    for (const t of rel.takenIn) {
      this._version(`${t.path}/content`, 'version', t.version, 'a release taken in');
    }
    for (const p of rel.replays) {
      this._version(`${p.path}/content`, 'version', p.version, 'a replayed release');
    }

    const blueprintChecked = r.blueprintName !== null;
    if (!blueprintChecked) {
      this.add(
        SpecReleaseFindingCode.PRM_REFERENCE,
        r.changeSetPath.split('/')[0],
        'the set holds no Solution Blueprint: the references into it ' +
          '(features, requirements, stages, shared sections) are not checked',
        { info: true },
      );
    }
    const registry = (
      path,
      field,
      ids,
      registries,
      what,
    ) => {
      if (!blueprintChecked) return;
      for (const id of ids) {
        if (registries.some((g) => this.declared.get(g)?.has(id) ?? false)) continue;
        this.add(
          SpecReleaseFindingCode.PRM_REFERENCE,
          path,
          `${what} ${id} is declared by no entry of ${registries.join(', ')} in the set`,
          { field, concerns: id },
        );
      }
    };

    const ids = this.itemIds;
    const item = (path, field, id, what) => {
      if (id === null || id === '' || ids.has(id)) return;
      this.add(
        SpecReleaseFindingCode.PRM_REFERENCE,
        path,
        `${what} ${id} is no item of the change set`,
        { field, concerns: id },
      );
    };

    const replayed = new Set();
    for (const p of rel.replays) {
      if (p.version !== null) replayed.add(p.version);
    }
    for (const i of r.changeItems) {
      registry(i.formPath, 'features', i.features, K_FEATURE_REGISTRY, 'feature');
      registry(i.formPath, 'requirements', i.requirements, K_REQUIREMENT_REGISTRIES, 'requirement');
      registry(i.formPath, 'stages', i.stages, K_STAGE_REGISTRY, 'stage');
      const replaces = i.replaces;
      if (replaces !== null && replaces !== '') {
        const ref = SpecChangeItemRef.parse(replaces);
        if (ref === null || !ref.qualified) {
          this.add(
            SpecReleaseFindingCode.PRM_REFERENCE,
            i.formPath,
            `replaces "${replaces}" is no item of a replayed release, <version>:CHI-ITEM-<n>`,
            { field: 'replaces', concerns: replaces },
          );
        } else if (!replayed.has(ref.version)) {
          this.add(
            SpecReleaseFindingCode.PRM_REFERENCE,
            i.formPath,
            `replaces ${replaces}, but ${ref.version} is no release this release replays`,
            { field: 'replaces', concerns: replaces },
          );
        }
      }
      for (const g of i.defect?.sameGapElsewhere ?? []) {
        item(`${g.path}/content`, 'closedBy', g.closedBy, 'the closing item');
      }
    }

    const providerIds = new Set(r.providers.map((p) => p.id));
    const provider = (path, field, id) => {
      if (id === null || id === '' || providerIds.has(id)) return;
      this.add(
        SpecReleaseFindingCode.PRM_REFERENCE,
        path,
        `provider ${id} is no provider of the release`,
        { field, concerns: id },
      );
    };

    for (const s of r.syncPoints) {
      provider(`${s.path}/content`, 'partnerProduct', s.partnerProduct);
      if (s.sharedSectionsPath !== null) {
        registry(
          s.sharedSectionsPath,
          'refs',
          s.sharedSections,
          K_SHARED_SECTION_REGISTRY,
          'shared section',
        );
      }
    }

    for (const d of r.dependencyChanges) {
      const at = d.address;
      provider(at, 'spec.provider', d.provider);
      this._interface(at, d.interface);
      const later = d.neededByOtherRelease(rel.version ?? null);
      if (d.neededByRelease !== null) this._neededByRelease(at, d, rel.product ?? null);
      // A later release's change items are that release's, not this one's.
      if (!later) {
        for (const id of d.neededByChangeItems) {
          item(at, 'spec.neededBy.changeItems', id, 'the change item');
        }
      }
      registry(at, 'spec.neededBy.features', d.neededByFeatures, K_FEATURE_REGISTRY, 'feature');
      registry(at, 'spec.neededBy.stages', d.neededByStages, K_STAGE_REGISTRY, 'stage');
      registry(at, 'spec.neededBy.deferred', d.neededByDeferred, K_DEFERRED_REGISTRY, 'deferred item');
      // As Dart interpolates it: a missing product or version reads `null`.
      const own = `${rel.product}@${rel.version}#`;
      for (const q of d.changeItems) {
        if (!q.startsWith(own)) continue;
        item(at, 'spec.changeItems', q.substring(own.length), 'the change item');
      }
    }

    const dlr = r.deliveryRecord;
    registry(dlr.formPath, 'stagesDelivered', dlr.stagesDelivered, K_STAGE_REGISTRY, 'stage');
    for (const e of dlr.items) {
      item(`${e.path}/content`, 'changeItem', e.changeItem, 'the change item');
    }
    for (const s of dlr.switchedOff) {
      registry(
        `${s.path}/content`,
        'feature',
        (s.feature ?? '') !== '' ? [s.feature] : [],
        K_FEATURE_REGISTRY,
        'feature',
      );
    }
    for (const f of dlr.featureStatus) {
      registry(
        `${f.path}/content`,
        'feature',
        (f.feature ?? '') !== '' ? [f.feature] : [],
        K_FEATURE_REGISTRY,
        'feature',
      );
    }
  }

  _version(path, field, version, what) {
    if (version === null || version === '') return;
    if (K_RELEASE_VERSION_PATTERN.test(version)) return;
    this.add(
      SpecReleaseFindingCode.PRM_REFERENCE,
      path,
      `${what} "${version}" is no release version (major.minor.patch)`,
      { field, concerns: version },
    );
  }

  /**
   * A dependency change's `spec.neededBy.release`: a release version, of
   * this product when it names one.
   */
  _neededByRelease(at, d, product) {
    const field = 'spec.neededBy.release';
    const named = d.neededByProduct;
    if (named !== null && product !== null && named !== product) {
      this.add(
        SpecReleaseFindingCode.PRM_REFERENCE,
        at,
        `the release ${d.neededByRelease} that needs the dependency change ` +
          `is one of ${named}, not of ${product}`,
        { field, concerns: d.neededByRelease },
      );
    }
    this._version(at, field, d.neededByVersion, 'the release that needs it');
  }

  /**
   * A dependency change's interface: a document path whose first segment is a
   * root of the model, holding a value in that root's document. A root whose
   * document the set does not hold cannot be checked info.
   */
  _interface(at, path) {
    if (path === null || path === '') return;
    const set = this.r.set;
    const root = path.split('/')[0];
    const known = set.model.roots.some((x) => x.sectionId === root);
    const name = known ? set.nameOf(root) : null;
    if (known && name === null) {
      this.add(
        SpecReleaseFindingCode.PRM_REFERENCE,
        at,
        `the interface ${path} is in a ${root} document the set does not hold; it is not checked`,
        { field: 'spec.interface', concerns: path, info: true },
      );
      return;
    }
    if (known && (set.get(name)).hasValuesUnder(path)) return;
    this.add(
      SpecReleaseFindingCode.PRM_REFERENCE,
      at,
      known
        ? `the interface ${path} holds nothing in ${name}`
        : `the interface ${path} names no document root of the model`,
      { field: 'spec.interface', concerns: path },
    );
  }

  // -------------------------------------------------------------------------
  // 2. Categories
  // -------------------------------------------------------------------------

  categories() {
    const kind = this.r.release.kind;
    if (kind === null || !K_RELEASE_CATEGORY_TABLE.has(kind)) {
      this.add(
        SpecReleaseFindingCode.PRM_CATEGORY,
        this.r.release.path,
        kind === null
          ? 'the release has no kind, so no category can be checked'
          : `the kind "${kind}" is no release kind (${K_RELEASE_KINDS.join(', ')})`,
        { field: 'kind', concerns: kind },
      );
      return;
    }
    for (const i of this.taken) {
      const category = i.category;
      if (category === null || !K_CHANGE_CATEGORIES.includes(category)) {
        this.add(
          SpecReleaseFindingCode.PRM_CATEGORY,
          i.formPath,
          category === null
            ? `${i.id} has no category`
            : `${i.id} has the category "${category}", which is none of ` +
                K_CHANGE_CATEGORIES.join(', '),
          { field: 'category', concerns: category },
        );
        continue;
      }
      const condition = releaseCategoryCondition(kind, category);
      switch (condition) {
        case null:
          this.add(
            SpecReleaseFindingCode.PRM_CATEGORY,
            i.formPath,
            kind === 'initial'
              ? `the initial development has no change set; ${i.id} (${category}) is not taken`
              : `${kind === 'emergency' ? 'an' : 'a'} ${kind} release takes ` +
                  `no ${category} item (${i.id})`,
            { field: 'category', concerns: category },
          );
          break;
        case 'urgent':
          this.add(
            SpecReleaseFindingCode.PRM_CATEGORY,
            i.formPath,
            `an emergency takes ${i.id} (${category}) only when it is urgent: ` +
              'confirmed by a person in the planning review',
            { field: 'category', concerns: category, info: true },
          );
          break;
        case 'fixSized':
          this.add(
            SpecReleaseFindingCode.PRM_CATEGORY,
            i.formPath,
            `a patch takes ${i.id} (${category}) only when it is fix-sized: ` +
              'confirmed by a person in the planning review',
            { field: 'category', concerns: category, info: true },
          );
          break;
      }
    }
  }

  // -------------------------------------------------------------------------
  // 3. Blocked features
  // -------------------------------------------------------------------------

  blockedFeatures() {
    const planned = this.r.release.plannedRelease;
    for (const i of this.taken) {
      if (i.category !== 'cFeature') continue;
      for (const f of i.features) {
        for (const d of this.r.dependencyChanges) {
          if (!d.neededByFeatures.includes(f)) continue;
          if (dependencyChangeAvailable(d, planned)) continue;
          this.add(
            SpecReleaseFindingCode.PRM_BLOCKED_FEATURE,
            i.formPath,
            `feature ${f} of ${i.id} needs ${d.id}, which is still unavailable for this release`,
            { field: 'features', concerns: d.address },
          );
        }
      }
    }
  }

  // -------------------------------------------------------------------------
  // 4. Heading change ids
  // -------------------------------------------------------------------------

  changeIds() {
    const r = this.r;
    const ids = this.itemIds;
    const takenIn = new Set();
    for (const t of r.release.takenIn) {
      if (t.version !== null) takenIn.add(t.version);
    }
    const named = new Set();
    for (const name of r.set.names) {
      const d = r.set.get(name);
      for (const path of Array.from(d.changesPaths).sort(_cmp)) {
        for (const text of d.changes(path)) {
          const ref = SpecChangeItemRef.parse(text);
          if (ref === null) continue; // changesMalformed, the instance tier's
          if (!ref.qualified) {
            named.add(ref.id);
            if (ids.has(ref.id)) continue;
            this.add(
              SpecReleaseFindingCode.PRM_UNNAMED_CHANGE,
              r.changeSetPath,
              `the heading change id ${ref.id} names no item of the change set`,
              { concerns: path },
            );
          } else if (!takenIn.has(ref.version)) {
            this.add(
              SpecReleaseFindingCode.PRM_UNNAMED_CHANGE,
              r.release.path,
              `the heading change id ${ref} names release ${ref.version}, which is not taken in`,
              { field: 'takenIn', concerns: path },
            );
          }
        }
      }
    }
    for (const i of r.changeItems) {
      if (!K_CHANGED_ITEM_STATUSES.includes(i.status)) continue;
      if (named.has(i.id)) continue;
      if (
        i.category === 'fDefect' &&
        K_CODE_ONLY_ROOT_CAUSES.includes(i.defect?.rootCause)
      ) {
        continue;
      }
      this.add(
        SpecReleaseFindingCode.PRM_UNCHANGED_ITEM,
        i.path,
        `${i.id} is ${i.status} but no heading names it among its change ids`,
      );
    }
  }

  // -------------------------------------------------------------------------
  // 5. Defect details
  // -------------------------------------------------------------------------

  defects() {
    const r = this.r;
    for (const i of this.taken) {
      if (i.category !== 'fDefect') continue;
      const d = i.defect;
      const at = d?.path ?? `${i.path}/defectDetail`;
      const missing = (field, what) =>
        this.add(
          SpecReleaseFindingCode.PRM_DEFECT_DETAIL,
          at,
          `${i.id} has no ${what}${this.atGate ? '' : ' yet (a gate requires it)'}`,
          { field, info: !this.atGate },
        );
      if ((d?.rootCause ?? '') === '') missing('rootCause', 'root cause');
      if (d === null || d.clarifications.length === 0) {
        missing('clarifications', 'clarification');
      }
      if (d === null || d.regressionTests.length === 0) {
        missing('regressionTests', 'regression test');
      }
      const runs = d?.evidence ?? [];
      if (!runs.some((e) => e.side === 'base' && e.result === 'fail')) {
        missing('evidence', 'red run on the base (a base run that fails)');
      }
      if (!runs.some((e) => e.side === 'release' && e.result === 'pass')) {
        missing('evidence', 'green run on the release (a release run that passes)');
      }
      if ((d?.escapeNote ?? '') === '') missing('escapeNote', 'escape note');
    }

    const version = r.release.version;
    if (version === null || version === '') return;
    for (const [, d] of this.specDocuments) {
      for (const path of Array.from(d.formPaths).sort(_cmp)) {
        const origin = d.formField(path, 'origin')?.trim() ?? null;
        if (origin === null || origin === '') continue;
        const ref = SpecChangeItemRef.parse(origin);
        if (ref === null || ref.version !== version) continue;
        const item = r.item(ref.id);
        if (item !== null && item.category === 'fDefect') continue;
        this.add(
          SpecReleaseFindingCode.PRM_CLARIFICATION_ORIGIN,
          r.changeSetPath,
          item === null
            ? `the clarification origin ${origin} names no item of the change set`
            : `the clarification origin ${origin} names ${ref.id}, which is no category F item`,
          { field: 'origin', concerns: path },
        );
      }
    }
  }

  // -------------------------------------------------------------------------
  // 7. Delivery
  // -------------------------------------------------------------------------

  delivery() {
    const r = this.r;
    const dlr = r.deliveryRecord;
    for (const e of dlr.items) {
      if (e.delivered !== true) continue;
      for (const [field, v] of e.conditions) {
        if (v === true) continue;
        this.add(
          SpecReleaseFindingCode.PRM_DELIVERY,
          `${e.path}/content`,
          `${e.changeItem ?? e.id} is recorded delivered, but ${field} ` +
            (v === false ? 'is false' : 'is not recorded'),
          { field, concerns: e.changeItem },
        );
      }
    }
    for (const i of r.changeItems) {
      if (i.status !== 'delivered') continue;
      let entry = null;
      for (const e of dlr.items) {
        if (e.changeItem === i.id) {
          entry = e;
          break;
        }
      }
      if (entry === null) {
        this.add(
          SpecReleaseFindingCode.PRM_DELIVERY,
          i.formPath,
          `${i.id} is delivered, but the delivery record holds no entry for it`,
          { field: 'status' },
        );
      } else if (entry.delivered !== true) {
        this.add(
          SpecReleaseFindingCode.PRM_DELIVERY,
          i.formPath,
          `${i.id} is delivered, but its delivery record entry says it is not`,
          { field: 'status', concerns: entry.path },
        );
      }
    }
    if (r.release.status === 'released') {
      if (!dlr.present) {
        this.add(
          SpecReleaseFindingCode.PRM_DELIVERY,
          dlr.path,
          'the release is released, but has no delivery record',
        );
      }
      if ((dlr.changeReport ?? '') === '') {
        this.add(
          SpecReleaseFindingCode.PRM_DELIVERY,
          dlr.formPath,
          'the release is released, but its delivery record names no release change report',
          { field: 'changeReport' },
        );
      }
    }
  }
}

module.exports = {
  SpecReleaseFindingCode,
  SpecReleaseSeverity,
  SpecReleaseFinding,
  K_RELEASE_KINDS,
  K_CHANGE_CATEGORIES,
  K_RELEASE_CATEGORY_TABLE,
  releaseCategoryCondition,
  K_CHANGED_ITEM_STATUSES,
  K_LEFT_ITEM_STATUSES,
  K_CODE_ONLY_ROOT_CAUSES,
  K_FEATURE_REGISTRY,
  K_REQUIREMENT_REGISTRIES,
  K_STAGE_REGISTRY,
  K_DEFERRED_REGISTRY,
  K_SHARED_SECTION_REGISTRY,
  releaseRegistryIds,
  releaseChecks,
  releaseFindings,
  sortReleaseFindings,
  releaseLineFindings,
  releaseLineOf,
  dependencyChangeAvailable,
};
