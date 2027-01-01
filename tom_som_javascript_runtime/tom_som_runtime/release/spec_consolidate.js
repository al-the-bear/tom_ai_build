'use strict';

/**
 * The consolidation of a major (`tom_specs_release_cycles.md` §RCY-PRM-DLV,
 * §RCY-MAJ): what its released releases delivered, read from their release
 * documents' delivery records (`DLR`), the one place delivery is recorded.
 * A port of `tom_som_dart_runtime/lib/src/release/spec_consolidate.dart`.
 *
 * {@link consolidate} is pure: it takes the releases as read
 * ({@link SpecRelease}, each with its release's Blueprint copy) and answers a
 * {@link SpecConsolidation}. Finding the folders and writing the report are
 * the caller's (`tomspecs :spec-consolidate`).
 */

const { SpecChangeItemRef } = require('./spec_change_items');
const {
  K_FEATURE_REGISTRY,
  K_REQUIREMENT_REGISTRIES,
  K_STAGE_REGISTRY,
  releaseRegistryIds,
} = require('./spec_release_checks');
const { K_FINISHED_DEPENDENCY_CHANGE_STATUSES, compareReleaseVersions } = require('./spec_release_folder');

/** Why a consolidation reports a release or an item. */
const SpecConsolidationFindingCode = {
  /**
   * A delivery record names an item delivered while its release is not
   * `released`.
   */
  DELIVERED_WITHOUT_RELEASE: 'deliveredWithoutRelease',
  /**
   * One feature or change item delivered by two releases of one line, a
   * replay excepted.
   */
  DELIVERED_TWICE: 'deliveredTwice',
  /**
   * A release given whose `PRM` is not `released`: reported, its content
   * left out.
   */
  NOT_RELEASED: 'notReleased',
  /**
   * A release whose base is neither among the releases given nor the
   * major's first release.
   */
  BASE_MISSING: 'baseMissing',
};

/** The finding codes in their declared order (the order findings sort by). */
const _CODE_ORDER = Object.values(SpecConsolidationFindingCode);

/** One finding of a consolidation. */
class SpecConsolidationFinding {
  constructor(code, release, document, message, concerns = null) {
    this.code = code;
    this.release = release;
    this.document = document;
    this.message = message;
    this.concerns = concerns;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      code: this.code,
      release: this.release,
      document: this.document,
      concerns: this.concerns,
      message: this.message,
    };
  }
}

/** What delivered one feature, requirement or stage. */
class SpecConsolidatedEntry {
  constructor(p) {
    this.id = p.id;
    this.deliveredBy = p.deliveredBy ?? null;
    this.deliveredIn = p.deliveredIn ?? [];
    this.switchedOffIn = p.switchedOffIn ?? [];
    this.planned = p.planned ?? true;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      id: this.id,
      deliveredBy: this.deliveredBy,
      deliveredIn: [...this.deliveredIn],
      switchedOffIn: [...this.switchedOffIn],
      planned: this.planned,
    };
  }
}

/**
 * One change item of the major: `<version>:CHI-ITEM-<n>`, at its original
 * release.
 */
class SpecConsolidatedItem {
  constructor(p) {
    this.item = p.item;
    this.release = p.release;
    this.title = p.title ?? null;
    this.status = p.status ?? null;
    this.delivered = p.delivered ?? false;
    this.deliveredIn = p.deliveredIn ?? [];
    this.lines = p.lines ?? [];
    this.replayedBy = p.replayedBy ?? [];
    this.replaces = p.replaces ?? null;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      item: this.item,
      release: this.release,
      title: this.title,
      status: this.status,
      replaces: this.replaces,
      delivered: this.delivered,
      deliveredIn: [...this.deliveredIn],
      lines: [...this.lines],
      replayedBy: [...this.replayedBy],
    };
  }
}

/** What a major planned and did not deliver. */
class SpecNotDelivered {
  constructor(p = {}) {
    this.items = p.items ?? [];
    this.switchedOff = p.switchedOff ?? [];
    this.stages = p.stages ?? [];
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      items: [...this.items],
      switchedOff: [...this.switchedOff],
      stages: [...this.stages],
    };
  }
}

/** What {@link consolidate} answers. */
class SpecConsolidation {
  constructor(p) {
    this.product = p.product;
    this.major = p.major;
    this.releases = p.releases;
    this.leftOut = p.leftOut;
    this.features = p.features;
    this.requirements = p.requirements;
    this.stages = p.stages;
    this.items = p.items;
    this.notDelivered = p.notDelivered;
    this.openDependencyChanges = p.openDependencyChanges;
    this.findings = p.findings;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      product: this.product,
      major: this.major,
      releases: [...this.releases],
      leftOut: [...this.leftOut],
      features: this.features.map((e) => e.toJson()),
      requirements: this.requirements.map((e) => e.toJson()),
      stages: this.stages.map((e) => e.toJson()),
      items: this.items.map((i) => i.toJson()),
      notDelivered: this.notDelivered.toJson(),
      openDependencyChanges: [...this.openDependencyChanges],
      findings: this.findings.map((f) => f.toJson()),
    };
  }
}

/**
 * The change item statuses from `taken` on: the item was planned into the
 * release's work.
 */
const K_TAKEN_ITEM_STATUSES = Object.freeze(['taken', 'specified', 'realized', 'delivered']);

const _MINOR_LINE = /^([0-9]+)\.([0-9]+)\./;
const _MAJOR = /^([0-9]+)\./;
const _TRAILING_NUMBER = /([0-9]+)$/;

/** The line of `version`: `<major>.<minor>`, or `null` for no version. */
function releaseMinorLine(version) {
  const m = _MINOR_LINE.exec(version ?? '');
  return m === null ? null : `${m[1]}.${m[2]}`;
}

function _majorOf(version) {
  const m = _MAJOR.exec(version ?? '');
  return m === null ? null : Number(m[1]);
}

function _itemNumber(key) {
  const m = _TRAILING_NUMBER.exec(key);
  return m === null ? 0 : Number(m[1]);
}

/** Compares by UTF-16 code units (Dart's `String.compareTo`). */
function _cmp(a, b) {
  return a < b ? -1 : a > b ? 1 : 0;
}

function _firstVersion(key) {
  return key.split(':')[0];
}

class _Item {
  constructor(key, release) {
    this.key = key;
    this.release = release;
    this.title = null;
    this.status = null;
    this.replaces = null;
    this.own = null;
    this.delivering = new Set();
    this.viaReplay = new Set();
    this.replayedBy = new Set();
  }
}

/**
 * What the released releases among `releases` — the releases of one major,
 * each read with its release's Blueprint copy — delivered
 * (`tom_specs_release_cycles.md` §RCY-PRM-DLV):
 *
 * - per feature (`FPE`), requirement (`FRE`, `TERQ`, `SECRQ`, `ORRQ`) and
 *   stage (`STAGE`): the release that delivered it first and every one that
 *   did. A feature is delivered by a delivered change item linking it, or
 *   by its delivery status `Delivered`, unless the release switched it off;
 *   a requirement by a delivered item linking it; a stage by the delivery
 *   record's `stagesDelivered`. The ids are those the newest release's
 *   Blueprint declares and those the change items name;
 * - per change item, at its original release: its status, whether it was
 *   delivered, the releases and lines (`<major>.<minor>`) it was delivered
 *   on — a replay (`replaces`) adds its own release, a taken-in item
 *   (`1.4.1:CHI-ITEM-2`) in another release's delivery record counts at
 *   its original release, once;
 * - what was planned and not delivered: items `taken` or later whose
 *   delivery record does not say delivered, features switched off and
 *   delivered by no release, stages planned and delivered by none;
 * - the dependency changes open in the newest released `PRM`;
 * - findings: `deliveredWithoutRelease`, `deliveredTwice` (one feature or
 *   item delivered by two releases of one line, a replay excepted),
 *   `notReleased` (its content left out), `baseMissing`.
 */
function consolidate(releases) {
  const findings = [];
  const released = [];
  const leftOut = [];
  for (const r of releases) {
    if (r.release.status === 'released') {
      released.push(r);
      continue;
    }
    leftOut.push(r.prmName);
    findings.push(
      new SpecConsolidationFinding(
        SpecConsolidationFindingCode.NOT_RELEASED,
        r.label,
        r.prmName,
        `${r.label} is ${r.release.status ?? 'without a status'}, not ` + 'released: its content is left out',
        r.release.version,
      ),
    );
    for (const d of r.deliveryRecord.items) {
      if (d.delivered !== true) continue;
      findings.push(
        new SpecConsolidationFinding(
          SpecConsolidationFindingCode.DELIVERED_WITHOUT_RELEASE,
          r.label,
          r.prmName,
          `the delivery record of ${r.label} names ${d.changeItem ?? d.id} ` +
            'delivered, but the release is not released',
          d.changeItem ?? d.id,
        ),
      );
    }
  }
  released.sort((a, b) => compareReleaseVersions(a.release.version, b.release.version));
  const versions = released.map((r) => r.release.version);
  const allVersions = new Set(releases.map((r) => r.release.version));

  // baseMissing: every release after the major's first needs its base.
  for (const r of released.slice(1)) {
    const base = r.release.base;
    if (base !== null && base !== '' && allVersions.has(base)) continue;
    findings.push(
      new SpecConsolidationFinding(
        SpecConsolidationFindingCode.BASE_MISSING,
        r.label,
        r.prmName,
        `the base ${base === null || base === '' ? '(none)' : base} of ` +
          `${r.label} is not among the releases given, and ${r.label} is not ` +
          "the major's first",
        base,
      ),
    );
  }

  // The change items, at their original release.
  const items = new Map();
  const item = (key) => {
    let it = items.get(key);
    if (it === undefined) {
      it = new _Item(key, _firstVersion(key));
      items.set(key, it);
    }
    return it;
  };
  for (const r of released) {
    const v = r.release.version;
    for (const i of r.changeItems) {
      const it = item(`${v}:${i.id}`);
      it.title = i.title;
      it.status = i.status;
      it.own = i;
      const rep = SpecChangeItemRef.parse(i.replaces ?? '');
      if (rep !== null && rep.version !== null) {
        it.replaces = rep.toString();
        item(rep.toString()).replayedBy.add(it.key);
      }
    }
  }
  // Deliveries: (item key, delivering version, via a replay).
  const deliveries = [];
  for (const r of released) {
    const v = r.release.version;
    for (const d of r.deliveryRecord.items) {
      if (d.delivered !== true) continue;
      const ref = SpecChangeItemRef.parse(d.changeItem ?? '');
      if (ref === null) continue;
      const key = ref.version === null ? `${v}:${ref.id}` : ref.toString();
      const it = item(key);
      if (
        ref.version !== null &&
        it.delivering.has(ref.version) &&
        releaseMinorLine(ref.version) !== releaseMinorLine(v)
      ) {
        // Taken in from another line: counted once, at its original
        // release. On the original's own line it is a second delivery.
        continue;
      }
      it.delivering.add(v);
      deliveries.push([key, v, it.replaces !== null]);
      // A replay delivers the item it replays too.
      if (it.replaces !== null) {
        item(it.replaces).delivering.add(v);
        item(it.replaces).viaReplay.add(v);
      }
    }
  }
  const releasedAt = (version) => released.find((x) => x.release.version === version);
  // deliveredTwice for items: two releases of one line, a replay excepted.
  for (const it of items.values()) {
    const byLine = new Map();
    for (const v of it.delivering) {
      if (it.viaReplay.has(v)) continue;
      const line = releaseMinorLine(v) ?? v;
      let l = byLine.get(line);
      if (l === undefined) {
        l = [];
        byLine.set(line, l);
      }
      l.push(v);
    }
    for (const [line, vs] of byLine) {
      if (vs.length < 2) continue;
      const r = releasedAt(vs[1]);
      findings.push(
        new SpecConsolidationFinding(
          SpecConsolidationFindingCode.DELIVERED_TWICE,
          r.label,
          r.prmName,
          `${it.key} is delivered by ${vs.join(' and ')}, two releases of line ${line}`,
          it.key,
        ),
      );
    }
  }

  // Features, requirements, stages.
  const newest = released.length === 0 ? null : released[released.length - 1];
  const newestBlueprint = newest === null ? null : newest.blueprint;
  const declared =
    newest === null || newestBlueprint === null ? new Map() : releaseRegistryIds(newest.set.model, [newestBlueprint]);
  const declaredOf = (registries) => {
    const out = [];
    for (const g of registries) {
      const ids = declared.get(g);
      if (ids !== undefined) out.push(...ids);
    }
    return out;
  };
  const featureIds = [...declaredOf(K_FEATURE_REGISTRY)];
  const requirementIds = [...declaredOf(K_REQUIREMENT_REGISTRIES)];
  const stageIds = [...declaredOf(K_STAGE_REGISTRY)];
  const named = (into, ids) => {
    for (const id of ids) {
      if (!into.includes(id)) into.push(id);
    }
  };

  for (const r of released) {
    for (const i of r.changeItems) {
      named(featureIds, i.features);
      named(requirementIds, i.requirements);
      named(stageIds, i.stages);
    }
  }

  // Per release: what it delivered, and whether only through replays.
  const featureBy = new Map();
  const requirementBy = new Map();
  const stageBy = new Map();
  const switchedOff = new Map();
  const addOnce = (m, k, v) => {
    let l = m.get(k);
    if (l === undefined) {
      l = [];
      m.set(k, l);
    }
    if (!l.includes(v)) l.push(v);
  };
  for (const r of released) {
    const v = r.release.version;
    const off = new Set(r.deliveryRecord.switchedOff.map((s) => s.feature));
    for (const s of r.deliveryRecord.switchedOff) {
      if (s.feature !== null) {
        let l = switchedOff.get(s.feature);
        if (l === undefined) {
          l = [];
          switchedOff.set(s.feature, l);
        }
        l.push(s);
      }
    }
    const feature = (f, replay) => {
      if (off.has(f)) return;
      let by = featureBy.get(f);
      if (by === undefined) {
        by = new Map();
        featureBy.set(f, by);
      }
      by.set(v, (by.get(v) ?? true) && replay);
    };

    for (const [key, dv, replay] of deliveries) {
      if (dv !== v) continue;
      const own = items.get(key)?.own ?? null;
      if (own === null) continue;
      for (const f of own.features) feature(f, replay);
      for (const q of own.requirements) addOnce(requirementBy, q, v);
    }
    for (const s of r.deliveryRecord.featureStatus) {
      if (s.feature !== null && s.status === 'Delivered') feature(s.feature, false);
    }
    for (const s of r.deliveryRecord.stagesDelivered) addOnce(stageBy, s, v);
  }
  // deliveredTwice for features.
  for (const [f, by] of featureBy) {
    const byLine = new Map();
    for (const v of versions) {
      if (!by.has(v) || by.get(v) === true) continue; // not, or by replay only
      const line = releaseMinorLine(v) ?? v;
      let l = byLine.get(line);
      if (l === undefined) {
        l = [];
        byLine.set(line, l);
      }
      l.push(v);
    }
    for (const [line, vs] of byLine) {
      if (vs.length < 2) continue;
      const r = releasedAt(vs[1]);
      findings.push(
        new SpecConsolidationFinding(
          SpecConsolidationFindingCode.DELIVERED_TWICE,
          r.label,
          r.prmName,
          `feature ${f} is delivered by ${vs.join(' and ')}, two releases of line ${line}`,
          f,
        ),
      );
    }
  }

  const ordered = (vs) => {
    const s = new Set(vs);
    return versions.filter((v) => s.has(v));
  };
  const featureDecl = new Set(declaredOf(K_FEATURE_REGISTRY));
  const features = featureIds.map((f) => {
    const ins = ordered(featureBy.get(f)?.keys() ?? []);
    return new SpecConsolidatedEntry({
      id: f,
      deliveredBy: ins.length === 0 ? null : ins[0],
      deliveredIn: ins,
      switchedOffIn: ordered(
        released.filter((r) => r.deliveryRecord.switchedOff.some((s) => s.feature === f)).map((r) => r.release.version),
      ),
      planned: featureDecl.has(f) || released.some((r) => r.changeItems.some((i) => i.features.includes(f))),
    });
  });
  const requirements = requirementIds.map((q) => {
    const ins = ordered(requirementBy.get(q) ?? []);
    return new SpecConsolidatedEntry({
      id: q,
      deliveredBy: ins.length === 0 ? null : ins[0],
      deliveredIn: ins,
    });
  });
  for (const r of released) named(stageIds, r.deliveryRecord.stagesDelivered);
  const stagePlanned = new Set(declaredOf(K_STAGE_REGISTRY));
  for (const r of released) {
    for (const i of r.changeItems) for (const s of i.stages) stagePlanned.add(s);
  }
  const stages = stageIds.map((s) => {
    const ins = ordered(stageBy.get(s) ?? []);
    return new SpecConsolidatedEntry({
      id: s,
      deliveredBy: ins.length === 0 ? null : ins[0],
      deliveredIn: ins,
      planned: stagePlanned.has(s),
    });
  });

  // The items, in release order then by their order in the change set.
  const itemList = [];
  const keys = Array.from(items.keys()).sort((a, b) => {
    const c = compareReleaseVersions(_firstVersion(a), _firstVersion(b));
    if (c !== 0) return c;
    return _itemNumber(a) - _itemNumber(b);
  });
  for (const k of keys) {
    const it = items.get(k);
    const ins = [
      ...versions.filter((v) => it.delivering.has(v)),
      ...Array.from(it.delivering).filter((v) => !versions.includes(v)),
    ];
    const lines = [];
    for (const v of ins) {
      const l = releaseMinorLine(v);
      if (l !== null && !lines.includes(l)) lines.push(l);
    }
    itemList.push(
      new SpecConsolidatedItem({
        item: k,
        release: it.release,
        title: it.title,
        status: it.status,
        replaces: it.replaces,
        delivered: ins.length > 0,
        deliveredIn: ins,
        lines,
        replayedBy: Array.from(it.replayedBy).sort((a, b) =>
          compareReleaseVersions(_firstVersion(a), _firstVersion(b)),
        ),
      }),
    );
  }

  // What was planned and not delivered.
  const notItems = [];
  for (const r of released) {
    const v = r.release.version;
    for (const i of r.changeItems) {
      if (!K_TAKEN_ITEM_STATUSES.includes(i.status)) continue;
      const key = `${v}:${i.id}`;
      if (items.get(key).delivering.has(v)) continue;
      const entry = r.deliveryRecord.items.find((d) => d.changeItem === i.id || d.changeItem === key);
      notItems.push({
        item: key,
        title: i.title,
        status: i.status,
        recorded: entry !== undefined,
      });
    }
  }
  const notSwitched = [];
  for (const e of features) {
    if (e.deliveredBy !== null) continue;
    for (const s of switchedOff.get(e.id) ?? []) {
      const r = released.find((x) => x.deliveryRecord.switchedOff.includes(s));
      notSwitched.push({
        feature: e.id,
        release: r.release.version,
        dependency: s.dependency,
      });
    }
  }
  const notStages = stages.filter((e) => e.planned && e.deliveredBy === null).map((e) => e.id);

  const open = [];
  if (newest !== null) {
    for (const d of newest.dependencyChanges) {
      if (d.status !== null && K_FINISHED_DEPENDENCY_CHANGE_STATUSES.includes(d.status)) continue;
      open.push({
        release: newest.release.version,
        id: d.id,
        title: d.title,
        status: d.status,
        provider: d.provider,
      });
    }
  }

  findings.sort((a, b) => {
    const c = _CODE_ORDER.indexOf(a.code) - _CODE_ORDER.indexOf(b.code);
    if (c !== 0) return c;
    const d = _cmp(a.release, b.release);
    if (d !== 0) return d;
    return _cmp(a.concerns ?? '', b.concerns ?? '');
  });
  const first = released.length === 0 ? (releases.length === 0 ? null : releases[0]) : released[0];
  return new SpecConsolidation({
    product: first === null ? null : first.release.product,
    major: _majorOf(versions.length === 0 ? null : versions[0]),
    releases: versions,
    leftOut,
    features,
    requirements,
    stages,
    items: itemList,
    notDelivered: new SpecNotDelivered({
      items: notItems,
      switchedOff: notSwitched,
      stages: notStages,
    }),
    openDependencyChanges: open,
    findings,
  });
}

module.exports = {
  SpecConsolidationFindingCode,
  SpecConsolidationFinding,
  SpecConsolidatedEntry,
  SpecConsolidatedItem,
  SpecNotDelivered,
  SpecConsolidation,
  K_TAKEN_ITEM_STATUSES,
  releaseMinorLine,
  consolidate,
};
