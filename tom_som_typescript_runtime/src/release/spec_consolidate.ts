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

import { SpecChangeItemRef } from './spec_change_items';
import { SpecChangeItem, SpecRelease, SpecSwitchedOffFeature } from './spec_release';
import {
  K_FEATURE_REGISTRY,
  K_REQUIREMENT_REGISTRIES,
  K_STAGE_REGISTRY,
  releaseRegistryIds,
} from './spec_release_checks';
import { K_FINISHED_DEPENDENCY_CHANGE_STATUSES, compareReleaseVersions } from './spec_release_folder';

/** Why a consolidation reports a release or an item. */
export const SpecConsolidationFindingCode = {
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
} as const;

/** A {@link SpecConsolidationFindingCode} value. */
export type SpecConsolidationFindingCodeValue =
  (typeof SpecConsolidationFindingCode)[keyof typeof SpecConsolidationFindingCode];

/** The finding codes in their declared order (the order findings sort by). */
const _CODE_ORDER: readonly SpecConsolidationFindingCodeValue[] = Object.values(SpecConsolidationFindingCode);

/** One finding of a consolidation. */
export class SpecConsolidationFinding {
  /** Why. */
  readonly code: SpecConsolidationFindingCodeValue;
  /** The release it concerns (`<product>@<version>`). */
  readonly release: string;
  /** Its release document's name. */
  readonly document: string;
  /** What it concerns: an item, a feature, a version. */
  readonly concerns: string | null;
  /** In words. */
  readonly message: string;

  constructor(
    code: SpecConsolidationFindingCodeValue,
    release: string,
    document: string,
    message: string,
    concerns: string | null = null,
  ) {
    this.code = code;
    this.release = release;
    this.document = document;
    this.message = message;
    this.concerns = concerns;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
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
export class SpecConsolidatedEntry {
  /** Its id (`FPE-ITEM-1`, `FRE-REQU-2`, `STAGE-STAG-1`). */
  readonly id: string;
  /** The version of the release that delivered it first, or `null`. */
  readonly deliveredBy: string | null;
  /** Every release that delivered it, in version order. */
  readonly deliveredIn: readonly string[];
  /** The releases that switched it off (features only), in version order. */
  readonly switchedOffIn: readonly string[];
  /**
   * Whether the major plans it: declared by the newest Blueprint or named
   * by a change item.
   */
  readonly planned: boolean;

  constructor(p: {
    id: string;
    deliveredBy?: string | null;
    deliveredIn?: readonly string[];
    switchedOffIn?: readonly string[];
    planned?: boolean;
  }) {
    this.id = p.id;
    this.deliveredBy = p.deliveredBy ?? null;
    this.deliveredIn = p.deliveredIn ?? [];
    this.switchedOffIn = p.switchedOffIn ?? [];
    this.planned = p.planned ?? true;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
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
export class SpecConsolidatedItem {
  /** `<version>:CHI-ITEM-<n>`. */
  readonly item: string;
  /** The version of the release whose change set holds it. */
  readonly release: string;
  /** Its title as that change set holds it (`null` when its release was not given). */
  readonly title: string | null;
  /** Its status as that change set holds it (`null` when its release was not given). */
  readonly status: string | null;
  /** Whether a delivery record says it was delivered, itself or by a replay. */
  readonly delivered: boolean;
  /**
   * The releases that delivered it: its own, those that took it in, and
   * those whose replay of it was delivered; in version order.
   */
  readonly deliveredIn: readonly string[];
  /** The lines (`<major>.<minor>`) it was delivered on, in version order. */
  readonly lines: readonly string[];
  /** The items replaying it (`<version>:CHI-ITEM-<n>`), in version order. */
  readonly replayedBy: readonly string[];
  /** The item it replays, for a replay. */
  readonly replaces: string | null;

  constructor(p: {
    item: string;
    release: string;
    title?: string | null;
    status?: string | null;
    delivered?: boolean;
    deliveredIn?: readonly string[];
    lines?: readonly string[];
    replayedBy?: readonly string[];
    replaces?: string | null;
  }) {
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
  toJson(): Record<string, unknown> {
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
export class SpecNotDelivered {
  /**
   * Change items `taken` or later in a released `PRM` whose delivery record
   * does not say delivered (`<version>:CHI-ITEM-<n>`), with `recorded`:
   * whether the record has an entry for it.
   */
  readonly items: readonly Record<string, unknown>[];
  /**
   * Features switched off and delivered by no release: `{feature, release,
   * dependency}`.
   */
  readonly switchedOff: readonly Record<string, unknown>[];
  /** Stages planned and delivered by no release. */
  readonly stages: readonly string[];

  constructor(
    p: {
      items?: readonly Record<string, unknown>[];
      switchedOff?: readonly Record<string, unknown>[];
      stages?: readonly string[];
    } = {},
  ) {
    this.items = p.items ?? [];
    this.switchedOff = p.switchedOff ?? [];
    this.stages = p.stages ?? [];
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      items: [...this.items],
      switchedOff: [...this.switchedOff],
      stages: [...this.stages],
    };
  }
}

/** What {@link consolidate} answers. */
export class SpecConsolidation {
  /** The product. */
  readonly product: string | null;
  /**
   * The major, from the released releases' versions; `null` when none was
   * released.
   */
  readonly major: number | null;
  /** The released releases consolidated, in version order. */
  readonly releases: readonly string[];
  /** The ones left out (not released), by their document's name. */
  readonly leftOut: readonly string[];
  /** Per feature: what delivered it. */
  readonly features: readonly SpecConsolidatedEntry[];
  /** Per requirement: what delivered it. */
  readonly requirements: readonly SpecConsolidatedEntry[];
  /** Per stage: what delivered it. */
  readonly stages: readonly SpecConsolidatedEntry[];
  /** Per change item of the releases, at its original release. */
  readonly items: readonly SpecConsolidatedItem[];
  /** What was planned and not delivered. */
  readonly notDelivered: SpecNotDelivered;
  /**
   * The dependency changes open in the newest released `PRM` (not completed
   * nor cancelled): `{release, id, title, status, provider}`.
   */
  readonly openDependencyChanges: readonly Record<string, unknown>[];
  /** The findings, by code, release and what they concern. */
  readonly findings: readonly SpecConsolidationFinding[];

  constructor(p: {
    product: string | null;
    major: number | null;
    releases: readonly string[];
    leftOut: readonly string[];
    features: readonly SpecConsolidatedEntry[];
    requirements: readonly SpecConsolidatedEntry[];
    stages: readonly SpecConsolidatedEntry[];
    items: readonly SpecConsolidatedItem[];
    notDelivered: SpecNotDelivered;
    openDependencyChanges: readonly Record<string, unknown>[];
    findings: readonly SpecConsolidationFinding[];
  }) {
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
  toJson(): Record<string, unknown> {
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
export const K_TAKEN_ITEM_STATUSES: readonly string[] = Object.freeze([
  'taken',
  'specified',
  'realized',
  'delivered',
]);

const _MINOR_LINE = /^([0-9]+)\.([0-9]+)\./;
const _MAJOR = /^([0-9]+)\./;
const _TRAILING_NUMBER = /([0-9]+)$/;

/** The line of `version`: `<major>.<minor>`, or `null` for no version. */
export function releaseMinorLine(version: string | null | undefined): string | null {
  const m = _MINOR_LINE.exec(version ?? '');
  return m === null ? null : `${m[1]}.${m[2]}`;
}

function _majorOf(version: string | null | undefined): number | null {
  const m = _MAJOR.exec(version ?? '');
  return m === null ? null : Number(m[1]);
}

function _itemNumber(key: string): number {
  const m = _TRAILING_NUMBER.exec(key);
  return m === null ? 0 : Number(m[1]);
}

/** Compares by UTF-16 code units (Dart's `String.compareTo`). */
function _cmp(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

function _firstVersion(key: string): string {
  return key.split(':')[0];
}

class _Item {
  title: string | null = null;
  status: string | null = null;
  replaces: string | null = null;
  own: SpecChangeItem | null = null;
  readonly delivering = new Set<string>();
  readonly viaReplay = new Set<string>();
  readonly replayedBy = new Set<string>();

  constructor(
    readonly key: string,
    readonly release: string,
  ) {}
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
export function consolidate(releases: readonly SpecRelease[]): SpecConsolidation {
  const findings: SpecConsolidationFinding[] = [];
  const released: SpecRelease[] = [];
  const leftOut: string[] = [];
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
        `${r.label} is ${r.release.status ?? 'without a status'}, not ` +
          'released: its content is left out',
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
  released.sort((a, b) => compareReleaseVersions(a.release.version as string, b.release.version as string));
  const versions = released.map((r) => r.release.version as string);
  const allVersions = new Set<string | null>(releases.map((r) => r.release.version));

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
  const items = new Map<string, _Item>();
  const item = (key: string): _Item => {
    let it = items.get(key);
    if (it === undefined) {
      it = new _Item(key, _firstVersion(key));
      items.set(key, it);
    }
    return it;
  };
  for (const r of released) {
    const v = r.release.version as string;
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
  const deliveries: [string, string, boolean][] = [];
  for (const r of released) {
    const v = r.release.version as string;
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
  const releasedAt = (version: string): SpecRelease =>
    released.find((x) => x.release.version === version) as SpecRelease;
  // deliveredTwice for items: two releases of one line, a replay excepted.
  for (const it of items.values()) {
    const byLine = new Map<string, string[]>();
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
    newest === null || newestBlueprint === null
      ? new Map<string, Set<string>>()
      : releaseRegistryIds(newest.set.model, [newestBlueprint]);
  const declaredOf = (registries: readonly string[]): string[] => {
    const out: string[] = [];
    for (const g of registries) {
      const ids = declared.get(g);
      if (ids !== undefined) out.push(...ids);
    }
    return out;
  };
  const featureIds = [...declaredOf(K_FEATURE_REGISTRY)];
  const requirementIds = [...declaredOf(K_REQUIREMENT_REGISTRIES)];
  const stageIds = [...declaredOf(K_STAGE_REGISTRY)];
  const named = (into: string[], ids: Iterable<string>): void => {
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
  const featureBy = new Map<string, Map<string, boolean>>();
  const requirementBy = new Map<string, string[]>();
  const stageBy = new Map<string, string[]>();
  const switchedOff = new Map<string, SpecSwitchedOffFeature[]>();
  const addOnce = (m: Map<string, string[]>, k: string, v: string): void => {
    let l = m.get(k);
    if (l === undefined) {
      l = [];
      m.set(k, l);
    }
    if (!l.includes(v)) l.push(v);
  };
  for (const r of released) {
    const v = r.release.version as string;
    const off = new Set<string | null>(r.deliveryRecord.switchedOff.map((s) => s.feature));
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
    const feature = (f: string, replay: boolean): void => {
      if (off.has(f)) return;
      let by = featureBy.get(f);
      if (by === undefined) {
        by = new Map<string, boolean>();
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
    const byLine = new Map<string, string[]>();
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

  const ordered = (vs: Iterable<string>): string[] => {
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
        released
          .filter((r) => r.deliveryRecord.switchedOff.some((s) => s.feature === f))
          .map((r) => r.release.version as string),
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
  const stagePlanned = new Set<string>(declaredOf(K_STAGE_REGISTRY));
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
  const itemList: SpecConsolidatedItem[] = [];
  const keys = Array.from(items.keys()).sort((a, b) => {
    const c = compareReleaseVersions(_firstVersion(a), _firstVersion(b));
    if (c !== 0) return c;
    return _itemNumber(a) - _itemNumber(b);
  });
  for (const k of keys) {
    const it = items.get(k) as _Item;
    const ins = [
      ...versions.filter((v) => it.delivering.has(v)),
      ...Array.from(it.delivering).filter((v) => !versions.includes(v)),
    ];
    const lines: string[] = [];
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
  const notItems: Record<string, unknown>[] = [];
  for (const r of released) {
    const v = r.release.version as string;
    for (const i of r.changeItems) {
      if (!K_TAKEN_ITEM_STATUSES.includes(i.status as string)) continue;
      const key = `${v}:${i.id}`;
      if ((items.get(key) as _Item).delivering.has(v)) continue;
      const entry = r.deliveryRecord.items.find((d) => d.changeItem === i.id || d.changeItem === key);
      notItems.push({
        item: key,
        title: i.title,
        status: i.status,
        recorded: entry !== undefined,
      });
    }
  }
  const notSwitched: Record<string, unknown>[] = [];
  for (const e of features) {
    if (e.deliveredBy !== null) continue;
    for (const s of switchedOff.get(e.id) ?? []) {
      const r = released.find((x) => x.deliveryRecord.switchedOff.includes(s)) as SpecRelease;
      notSwitched.push({
        feature: e.id,
        release: r.release.version,
        dependency: s.dependency,
      });
    }
  }
  const notStages = stages.filter((e) => e.planned && e.deliveredBy === null).map((e) => e.id);

  const open: Record<string, unknown>[] = [];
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
