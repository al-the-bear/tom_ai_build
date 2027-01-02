/**
 * The checks of a release's `PRM` together with its set
 * (`tom_specs_model_rules.md` §2.7, *the seven checks*;
 * `tom_specs_release_cycles.md` §RCY-PRM-CHK). A port of
 * `tom_som_dart_runtime/lib/src/release/spec_release_checks.dart`.
 *
 * {@link releaseChecks} runs the checks one release can decide alone:
 * references, categories, blocked features, heading change ids, defect
 * details and delivery. {@link releaseLineFindings} runs the one that needs a
 * product's other releases: version, base and the releases in work per line.
 */

import { SpecDocument } from '../spec_document';
import { SpecDocumentSet } from '../spec_document_set';
import { SpecModel } from '../spec_model';
import { SpecReflection } from '../spec_reflection';
import { effectiveListItemSectionId } from '../spec_section_id';
import { K_RELEASE_VERSION_PATTERN, SpecChangeItemRef } from './spec_change_items';
import {
  SpecChangeItem,
  SpecDeliveredItem,
  SpecDependencyChange,
  SpecRelease,
  SpecReleasePart,
} from './spec_release';

/** The code of a release finding: which check found it. */
export const SpecReleaseFindingCode = {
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
} as const;

export type SpecReleaseFindingCodeValue =
  (typeof SpecReleaseFindingCode)[keyof typeof SpecReleaseFindingCode];

/** The finding codes in their declared order (the order findings sort by). */
const _CODE_ORDER: readonly SpecReleaseFindingCodeValue[] = Object.values(SpecReleaseFindingCode);

/** How much a release finding weighs. */
export const SpecReleaseSeverity = {
  /** The `PRM` is invalid. */
  FINDING: 'finding',
  /** Reported for a person; it does not make the `PRM` invalid. */
  INFO: 'info',
} as const;

export type SpecReleaseSeverityValue =
  (typeof SpecReleaseSeverity)[keyof typeof SpecReleaseSeverity];

/** One finding of the release checks. */
export class SpecReleaseFinding {
  /** Which check found it. */
  readonly code: SpecReleaseFindingCodeValue;
  /** A finding or an info entry. */
  readonly severity: SpecReleaseSeverityValue;
  /** The `PRM` document's name in its set. */
  readonly document: string;
  /** The `PRM` path the finding is at. */
  readonly path: string;
  /** The form field at {@link path} it concerns, when one (`features`, `spec.provider`). */
  readonly field: string | null;
  /**
   * What it concerns: the reference as written, the path of a heading or
   * value in a document of the set (its first segment names the root), a
   * dependency change's address, or another release's document.
   */
  readonly concerns: string | null;
  /** Prose for the reader. */
  readonly message: string;

  constructor(p: {
    code: SpecReleaseFindingCodeValue;
    document: string;
    path: string;
    message: string;
    severity?: SpecReleaseSeverityValue;
    field?: string | null;
    concerns?: string | null;
  }) {
    this.code = p.code;
    this.document = p.document;
    this.path = p.path;
    this.message = p.message;
    this.severity = p.severity ?? SpecReleaseSeverity.FINDING;
    this.field = p.field ?? null;
    this.concerns = p.concerns ?? null;
  }

  /** Whether it is an info entry. */
  get isInfo(): boolean {
    return this.severity === SpecReleaseSeverity.INFO;
  }

  /** The canonical JSON form the corpus compares. */
  toJson(): Record<string, unknown> {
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

  toString(): string {
    return (
      `[${this.code}${this.isInfo ? ' info' : ''}] ${this.path}` +
      `${this.field === null ? '' : ` ${this.field}`}` +
      `${this.concerns === null ? '' : ` (${this.concerns})`}: ${this.message}`
    );
  }
}

/** The release kinds, in the model's order (`ReleaseKind`). */
export const K_RELEASE_KINDS: readonly string[] = Object.freeze([
  'initial',
  'emergency',
  'patch',
  'minor',
  'major',
]);

/** The change categories A to F, in the model's order (`ChangeCategory`). */
export const K_CHANGE_CATEGORIES: readonly string[] = Object.freeze([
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
export const K_RELEASE_CATEGORY_TABLE: ReadonlyMap<string, ReadonlyMap<string, string>> = new Map<
  string,
  ReadonlyMap<string, string>
>([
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
export function releaseCategoryCondition(kind: string, category: string): string | null {
  return K_RELEASE_CATEGORY_TABLE.get(kind)?.get(category) ?? null;
}

/** The item statuses from `specified` on: the item has changed sections. */
export const K_CHANGED_ITEM_STATUSES: readonly string[] = Object.freeze([
  'specified',
  'realized',
  'delivered',
]);

/** The item statuses of an item no longer taken by the release. */
export const K_LEFT_ITEM_STATUSES: readonly string[] = Object.freeze(['dropped', 'moved']);

/**
 * The root causes whose defect may change only code: a test not derived (F1)
 * or a wrong test (F2) may add only a test.
 */
export const K_CODE_ONLY_ROOT_CAUSES: readonly string[] = Object.freeze([
  'f1TestNotDerived',
  'f2TestWrong',
]);

/** The feature registry, by the section id of its entries' class. */
export const K_FEATURE_REGISTRY: readonly string[] = Object.freeze(['FPE']);

/** The requirement registries a change item's `requirements` name. */
export const K_REQUIREMENT_REGISTRIES: readonly string[] = Object.freeze([
  'FRE',
  'TERQ',
  'SECRQ',
  'ORRQ',
]);

/** The stage registry. */
export const K_STAGE_REGISTRY: readonly string[] = Object.freeze(['STAGE']);

/** The deferred scope register of the Blueprint. */
export const K_DEFERRED_REGISTRY: readonly string[] = Object.freeze(['DFSCP']);

/** The shared sections register. */
export const K_SHARED_SECTION_REGISTRY: readonly string[] = Object.freeze(['SHSEC']);

/**
 * The ids the list entries of `documents` declare, by the section id of
 * their element class (`FPE`, `FRE`, `STAGE`, …): each entry's stored id,
 * else its positional one, in list order (lists sorted by path).
 */
export function releaseRegistryIds(
  model: SpecModel,
  documents: Iterable<SpecDocument>,
): Map<string, Set<string>> {
  const refl = new SpecReflection(model);
  const ids = new Map<string, Set<string>>();
  for (const d of documents) {
    for (const listPath of Array.from(d.listPaths).sort(_cmp)) {
      const listRes = refl.resolve(listPath);
      const pattern = listRes?.field?.sectionIdPattern ?? null;
      const stem = listRes?.field?.name ?? (listPath.split('/').pop() as string);
      const items = d.listItems(listPath);
      for (let i = 0; i < items.length; i++) {
        const sectionId = refl.resolve(items[i])?.targetClass?.sectionId ?? null;
        if (sectionId === null || sectionId === '') continue;
        let set = ids.get(sectionId);
        if (set === undefined) {
          set = new Set<string>();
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
export function releaseChecks(
  set: SpecDocumentSet,
  options: { atGate?: boolean } = {},
): readonly SpecReleaseFinding[] {
  const release = SpecRelease.read(set);
  if (release === null) return [];
  return releaseFindings(release, options);
}

/** {@link releaseChecks} of a release already read. */
export function releaseFindings(
  release: SpecRelease,
  options: { atGate?: boolean } = {},
): readonly SpecReleaseFinding[] {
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
function _cmp(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

/** `findings` in the order {@link releaseChecks} answers them. */
export function sortReleaseFindings(
  findings: Iterable<SpecReleaseFinding>,
): readonly SpecReleaseFinding[] {
  const cmp = (a: SpecReleaseFinding, b: SpecReleaseFinding): number => {
    const c = _CODE_ORDER.indexOf(a.code) - _CODE_ORDER.indexOf(b.code);
    if (c !== 0) return c;
    const pairs: [string, string][] = [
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
export function releaseLineFindings(
  releases: readonly SpecRelease[],
): readonly SpecReleaseFinding[] {
  const out: SpecReleaseFinding[] = [];
  const seen = new Map<string, SpecRelease>();
  const inWork = new Map<string, SpecRelease>();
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
      let found: SpecRelease | null = null;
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
export function releaseLineOf(release: SpecReleasePart): string {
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
export function dependencyChangeAvailable(
  d: SpecDependencyChange,
  plannedRelease: string | null,
): boolean {
  if (d.generated.length > 0 && d.generated.every((g) => g.status === 'completed')) {
    return true;
  }
  const due = _date(d.plannedAvailability ?? d.due);
  const planned = _date(plannedRelease);
  return due !== null && planned !== null && _cmp(due, planned) <= 0;
}

const _ISO_DATE = /^[0-9]{4}-[0-9]{2}-[0-9]{2}/;

/** The `YYYY-MM-DD` an ISO 8601 date or date-time starts with, or `null`. */
function _date(v: string | null): string | null {
  if (v === null) return null;
  const m = _ISO_DATE.exec(v);
  return m === null ? null : m[0];
}

class _Checks {
  readonly refl: SpecReflection;
  readonly out: SpecReleaseFinding[] = [];
  private _declared: Map<string, Set<string>> | null = null;

  constructor(
    readonly r: SpecRelease,
    readonly atGate: boolean,
  ) {
    this.refl = r.set.refl;
  }

  get doc(): string {
    return this.r.prmName;
  }

  add(
    code: SpecReleaseFindingCodeValue,
    path: string,
    message: string,
    opts: { field?: string | null; concerns?: string | null; info?: boolean } = {},
  ): void {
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
  get taken(): SpecChangeItem[] {
    return this.r.changeItems.filter((i) => !K_LEFT_ITEM_STATUSES.includes(i.status as string));
  }

  get itemIds(): Set<string> {
    return new Set(this.r.changeItems.map((i) => i.id));
  }

  /** The documents of the set other than the `PRM`, by name, in set order. */
  get specDocuments(): [string, SpecDocument][] {
    const out: [string, SpecDocument][] = [];
    for (const n of this.r.set.names) {
      if (n !== this.r.prmName) out.push([n, this.r.set.get(n) as SpecDocument]);
    }
    return out;
  }

  /**
   * Element class section id → the ids its entries declare, over every
   * document of the set other than the `PRM`.
   */
  get declared(): Map<string, Set<string>> {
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

  references(): void {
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
      path: string,
      field: string,
      ids: Iterable<string>,
      registries: readonly string[],
      what: string,
    ): void => {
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
    const item = (path: string, field: string, id: string | null, what: string): void => {
      if (id === null || id === '' || ids.has(id)) return;
      this.add(
        SpecReleaseFindingCode.PRM_REFERENCE,
        path,
        `${what} ${id} is no item of the change set`,
        { field, concerns: id },
      );
    };

    const replayed = new Set<string>();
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
        } else if (!replayed.has(ref.version as string)) {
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
    const provider = (path: string, field: string, id: string | null): void => {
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
        (s.feature ?? '') !== '' ? [s.feature as string] : [],
        K_FEATURE_REGISTRY,
        'feature',
      );
    }
    for (const f of dlr.featureStatus) {
      registry(
        `${f.path}/content`,
        'feature',
        (f.feature ?? '') !== '' ? [f.feature as string] : [],
        K_FEATURE_REGISTRY,
        'feature',
      );
    }
  }

  private _version(path: string, field: string, version: string | null, what: string): void {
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
  private _neededByRelease(at: string, d: SpecDependencyChange, product: string | null): void {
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
   * document the set does not hold cannot be checked (info).
   */
  private _interface(at: string, path: string | null): void {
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
    if (known && (set.get(name as string) as SpecDocument).hasValuesUnder(path)) return;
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

  categories(): void {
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

  blockedFeatures(): void {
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

  changeIds(): void {
    const r = this.r;
    const ids = this.itemIds;
    const takenIn = new Set<string>();
    for (const t of r.release.takenIn) {
      if (t.version !== null) takenIn.add(t.version);
    }
    const named = new Set<string>();
    for (const name of r.set.names) {
      const d = r.set.get(name) as SpecDocument;
      for (const path of Array.from(d.changesPaths).sort(_cmp)) {
        for (const text of d.changes(path) as string[]) {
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
          } else if (!takenIn.has(ref.version as string)) {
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
      if (!K_CHANGED_ITEM_STATUSES.includes(i.status as string)) continue;
      if (named.has(i.id)) continue;
      if (
        i.category === 'fDefect' &&
        K_CODE_ONLY_ROOT_CAUSES.includes(i.defect?.rootCause as string)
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

  defects(): void {
    const r = this.r;
    for (const i of this.taken) {
      if (i.category !== 'fDefect') continue;
      const d = i.defect;
      const at = d?.path ?? `${i.path}/defectDetail`;
      const missing = (field: string, what: string): void =>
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

  delivery(): void {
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
      let entry: SpecDeliveredItem | null = null;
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
