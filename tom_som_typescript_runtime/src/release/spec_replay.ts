/**
 * A replay: another line's released release run again as a new patch
 * release, once the release that receives it is past Phase 3
 * (`tom_specs_release_cycles.md` §RCY-PAR-REP): {@link replay}, and the debt
 * recorded before it ({@link oweReplay}, {@link owedReplayStates}). A port of
 * `tom_som_dart_runtime/lib/src/release/spec_replay.dart`.
 *
 * It writes the release part's lists through the take-in's helpers.
 */

import { SpecDocument } from '../spec_document';
import { SpecDocumentSetError } from '../spec_document_set';
import { SpecSchemaResolver } from '../spec_json_schema';
import { SpecModel } from '../spec_model';
import { specReleaseOfPrm } from './spec_change_marks';
import { SpecChangeItem, SpecOwedReplay, SpecRelease } from './spec_release';
import { K_LEFT_ITEM_STATUSES, releaseCategoryCondition } from './spec_release_checks';
import { SpecReleaseFolder, SpecReleaseFolderBase, createReleaseFolder } from './spec_release_folder';
import { _addReleaseEntry, takeInFlowsForward } from './spec_take_in';

/** Why {@link replay} or {@link oweReplay} refuses. */
export const SpecReplayRefusalCode = {
  /** A release document holds no release (`PRM`). */
  PRM_INVALID: 'prmInvalid',
  /** The release replayed, or the release the replay is set up on, is not released. */
  NOT_RELEASED: 'notReleased',
  /** The releases are releases of different products. */
  PRODUCT_MISMATCH: 'productMismatch',
  /** The release that receives the replay took the version in already. */
  ALREADY_TAKEN_IN: 'alreadyTakenIn',
  /**
   * Results flow forward only ({@link takeInFlowsForward}): a patch or
   * emergency into the minor of its line, the production line into a major.
   */
  WRONG_DIRECTION: 'wrongDirection',
  /** A selected item is no item of the replayed release, or one it dropped or moved. */
  UNKNOWN_ITEM: 'unknownItem',
  /** The replayed release has no item left to replay. */
  NOTHING_TO_REPLAY: 'nothingToReplay',
  /** A patch release takes no item of the category: the item is planned by hand. */
  KIND_REFUSES_CATEGORY: 'kindRefusesCategory',
  /**
   * The release that owes the replay is no longer in work (`released` or
   * `withdrawn`): nothing is written into a released folder.
   */
  NOT_IN_WORK: 'notInWork',
} as const;

export type SpecReplayRefusalCodeValue = (typeof SpecReplayRefusalCode)[keyof typeof SpecReplayRefusalCode];

/** A refused replay: nothing is written. */
export class SpecReplayRefusal extends Error {
  /** Why. */
  readonly code: SpecReplayRefusalCodeValue;
  /** What it concerns, when one thing: a version, a change item. */
  readonly concerns: string | null;

  constructor(code: SpecReplayRefusalCodeValue, message: string, concerns: string | null = null) {
    super(message);
    this.name = 'SpecReplayRefusal';
    this.code = code;
    this.concerns = concerns;
    Object.setPrototypeOf(this, SpecReplayRefusal.prototype);
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { code: this.code, concerns: this.concerns, message: this.message };
  }

  toString(): string {
    return `${this.code}: ${this.message}`;
  }
}

/** One item set up by a replay. */
export class SpecReplayedItem {
  /** The new item's id in the replay's change set. */
  readonly item: string;
  /** The item it replays, `<version>:CHI-ITEM-<n>`. */
  readonly replaces: string;
  /** Its title and category, copied. */
  readonly title: string | null;
  readonly category: string | null;

  constructor(p: { item: string; replaces: string; title?: string | null; category?: string | null }) {
    this.item = p.item;
    this.replaces = p.replaces;
    this.title = p.title ?? null;
    this.category = p.category ?? null;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { item: this.item, replaces: this.replaces, title: this.title, category: this.category };
  }
}

/**
 * What {@link replay} sets up: the new patch release folder, its `PRM`
 * holding the replayed items and the version in its `replays`.
 */
export class SpecReplayResult {
  /** The new release folder ({@link createReleaseFolder}); its `prm` holds the change set and the `replays` entry. */
  readonly folder: SpecReleaseFolder;
  /** The version replayed. */
  readonly replayed: string;
  /** The items set up, in the replayed release's order. */
  readonly items: readonly SpecReplayedItem[];

  constructor(p: { folder: SpecReleaseFolder; replayed: string; items: readonly SpecReplayedItem[] }) {
    this.folder = p.folder;
    this.replayed = p.replayed;
    this.items = p.items;
  }

  /** The canonical JSON form (without the documents). */
  toJson(): Record<string, unknown> {
    return {
      folder: this.folder.toJson(),
      replayed: this.replayed,
      items: this.items.map((i) => i.toJson()),
    };
  }
}

/** What {@link oweReplay} records. */
export class SpecOweReplayResult {
  /** The release document with the owed replay recorded; unchanged when it was owed already. */
  readonly prm: SpecDocument;
  /** The version owed a replay. */
  readonly version: string;
  /** The entry's id (`OWEREP-OWED-<n>`): the new one, or the one recording the debt already. */
  readonly entry: string;
  /** Whether the debt was recorded already: nothing new written. */
  readonly alreadyOwed: boolean;

  constructor(p: { prm: SpecDocument; version: string; entry: string; alreadyOwed: boolean }) {
    this.prm = p.prm;
    this.version = p.version;
    this.entry = p.entry;
    this.alreadyOwed = p.alreadyOwed;
  }

  /** The canonical JSON form (without the document). */
  toJson(): Record<string, unknown> {
    return { version: this.version, entry: this.entry, alreadyOwed: this.alreadyOwed };
  }
}

/** An owed replay and whether it is settled. */
export class SpecOwedReplayState {
  constructor(
    /** The entry recording the debt. */
    readonly owed: SpecOwedReplay,
    /**
     * The release documents of the product whose `replays` name the version
     * (by their names), in the order given; empty while it is open.
     */
    readonly settledBy: readonly string[],
  ) {}

  /** Whether some release document of the product replays the version. */
  get settled(): boolean {
    return this.settledBy.length > 0;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { owed: this.owed.toJson(), settled: this.settled, settledBy: [...this.settledBy] };
  }
}

/** The options of {@link replay}. */
export interface ReplayOptions {
  /** The released release whose items are replayed. */
  items: SpecDocument;
  /** The released release the replay is set up on. */
  onto: SpecReleaseFolderBase;
  /** The new patch release's version. */
  version: string;
  /** Its line; default that of `onto`. */
  line?: string | null;
  /** The items replayed; default every item not dropped or moved. */
  select?: readonly string[] | null;
  /** The product's other releases ({@link createReleaseFolder}). */
  releases?: readonly SpecRelease[];
  /** The new `PRM`'s file name ({@link createReleaseFolder}). */
  prmName?: string | null;
  /** Where the embedded members' schemas are found. */
  schemas?: SpecSchemaResolver | null;
  /** The date of the new `PRM`'s first revision entry ({@link createReleaseFolder}). */
  date?: string | null;
  /** The author of that entry ({@link createReleaseFolder}). */
  author?: string | null;
}

/** The options of {@link oweReplay}. */
export interface OweReplayOptions {
  /** The release document of the release in work that owes the replay. */
  release: SpecDocument;
  /** The released release owed a replay. */
  items: SpecDocument;
  /** The date the debt is recorded. */
  date?: string | null;
}

/**
 * Sets up a replay of the released release `items` as a new patch release on
 * the released release `onto` (`tom_specs_release_cycles.md` §RCY-PAR-REP):
 * the release folder {@link createReleaseFolder} creates from `onto` (kind
 * `patch`, base the version of `onto`, `line` default that of `onto`;
 * `version`, `releases` and `prmName` as it takes them), whose change set
 * gets one item per item of `items` — the ones named by `select`, else every
 * item it did not drop or move — with title, category and links copied,
 * `replaces: <items version>:<item>`, status `proposed` and no todo (the
 * todos are filed by the caller); its `PRM` gets the version of `items` in
 * its `replays`.
 *
 * Refused ({@link SpecReplayRefusal}, nothing set up): `prmInvalid`,
 * `notReleased` (`items` or `onto`), `productMismatch`, `alreadyTakenIn`
 * (`onto` took the version in), `wrongDirection`, `unknownItem` (a selected
 * item), `nothingToReplay`, `kindRefusesCategory` (a replayed item a patch
 * does not take, named); and the release folder's refusals
 * ({@link SpecReleaseFolderRefusal}).
 */
export function replay(model: SpecModel, options: ReplayOptions): SpecReplayResult {
  const { items, onto, version } = options;
  const line = options.line ?? null;
  const select = options.select ?? null;
  const from = _releaseOf(model, items, 'the replayed release');
  const into = _releaseOf(model, onto.prm, 'the release replayed onto');
  _checkReceives(from, into, 'replayed onto');
  if (into.release.status !== 'released') {
    throw new SpecReplayRefusal(
      SpecReplayRefusalCode.NOT_RELEASED,
      `the release replayed onto ${into.label} is ` +
        `${into.release.status ?? 'without a status'}, not released; a replay ` +
        'is set up on a released release',
      into.release.version,
    );
  }

  const fromVersion = from.release.version as string;
  const replayable = from.changeItems.filter((i) => !K_LEFT_ITEM_STATUSES.includes(i.status as string));
  let chosen: SpecChangeItem[];
  if (select === null) {
    chosen = replayable;
  } else {
    chosen = [];
    for (const id of select) {
      const item = replayable.find((i) => i.id === id);
      if (item === undefined) {
        throw new SpecReplayRefusal(
          SpecReplayRefusalCode.UNKNOWN_ITEM,
          `${id} is no item ${from.label} delivered` +
            `${from.changeItems.some((i) => i.id === id) ? ' (dropped or moved)' : ''}`,
          id,
        );
      }
      if (!chosen.includes(item)) chosen.push(item);
    }
  }
  if (chosen.length === 0) {
    throw new SpecReplayRefusal(
      SpecReplayRefusalCode.NOTHING_TO_REPLAY,
      `${from.label} has no item to replay`,
      fromVersion,
    );
  }
  for (const i of chosen) {
    if (releaseCategoryCondition('patch', i.category ?? '') === null) {
      throw new SpecReplayRefusal(
        SpecReplayRefusalCode.KIND_REFUSES_CATEGORY,
        `a patch release takes no ${i.category ?? 'uncategorised'} item: ` +
          `${fromVersion}:${i.id} is planned by hand`,
        `${fromVersion}:${i.id}`,
      );
    }
  }

  const folder = createReleaseFolder(model, {
    product: into.release.product as string,
    version,
    kind: 'patch',
    line: line ?? into.release.line,
    base: onto,
    releases: options.releases ?? [],
    prmName: options.prmName ?? null,
    schemas: options.schemas ?? null,
    date: options.date ?? null,
    author: options.author ?? null,
  });

  const prm = folder.prm;
  const fresh = _releaseOf(model, prm, 'the new release');
  const setUp: SpecReplayedItem[] = [];
  let n = 0;
  for (const i of fresh.changeItems) {
    const m = /^CHI-ITEM-([1-9][0-9]*)$/.exec(i.id);
    if (m !== null && parseInt(m[1], 10) > n) n = parseInt(m[1], 10);
  }
  for (const i of chosen) {
    const id = `CHI-ITEM-${++n}`;
    const path = prm.addListItem(fresh.changeSetPath, id);
    const form = `${path}/content`;
    if (i.title !== null) prm.setHeadline(path, i.title);
    for (const field of ['category', 'features', 'requirements', 'stages']) {
      const value = items.formField(i.formPath, field);
      if (value !== null && value.length > 0) prm.setFormField(form, field, value);
    }
    const replaces = `${fromVersion}:${i.id}`;
    prm.setFormField(form, 'status', 'proposed');
    prm.setFormField(form, 'replaces', replaces);
    setUp.push(new SpecReplayedItem({ item: id, replaces, title: i.title, category: i.category }));
  }
  _addReleaseEntry(model, prm, 'replays', `${_capitalised(from.release.kind)} ${fromVersion} replayed`, {
    version: fromVersion,
  });
  return new SpecReplayResult({ folder, replayed: fromVersion, items: setUp });
}

/**
 * Records in the release document `release` of a release in work that it
 * owes a replay of the released release `items` (the event of a release
 * tagged on another line, received once `release` had passed Phase 3): an
 * entry `{version, date}` in its `owedReplays`. A version owed already
 * answers {@link SpecOweReplayResult.alreadyOwed} and changes nothing.
 *
 * Refused ({@link SpecReplayRefusal}, nothing written): `prmInvalid`,
 * `notReleased` (`items`), `notInWork` (`release` released or withdrawn),
 * `productMismatch`, `alreadyTakenIn`, `wrongDirection`.
 */
export function oweReplay(model: SpecModel, options: OweReplayOptions): SpecOweReplayResult {
  const { release, items } = options;
  const date = options.date ?? null;
  const from = _releaseOf(model, items, 'the replayed release');
  const into = _releaseOf(model, release, 'the release in work');
  const status = into.release.status;
  if (status === 'released' || status === 'withdrawn') {
    throw new SpecReplayRefusal(
      SpecReplayRefusalCode.NOT_IN_WORK,
      `${into.label} is ${status}; nothing is written into a released folder`,
      into.release.version,
    );
  }
  _checkReceives(from, into, 'owing the replay');
  const version = from.release.version as string;
  for (const o of into.release.owedReplays) {
    if (o.version === version) {
      return new SpecOweReplayResult({ prm: release, version, entry: o.id, alreadyOwed: true });
    }
  }
  const prm = new SpecDocument();
  prm.loadJson(release.toJson());
  prm.embeddedBinding = release.embeddedBinding;
  const path = _addReleaseEntry(
    model,
    prm,
    'owedReplays',
    `Replay of ${_capitalised(from.release.kind).toLowerCase()} ${version} owed`,
    { version, date },
  );
  return new SpecOweReplayResult({
    prm,
    version,
    entry: prm.itemSectionId(path) ?? (path.split('/').pop() as string),
    alreadyOwed: false,
  });
}

/**
 * The owed replays of `release`, each settled once a release document of its
 * product among `product` names the version in its `replays` (documents of
 * other products are ignored).
 */
export function owedReplayStates(release: SpecRelease, product: Iterable<SpecRelease>): SpecOwedReplayState[] {
  const all = Array.from(product);
  return release.release.owedReplays.map(
    (o) =>
      new SpecOwedReplayState(
        o,
        all
          .filter(
            (r) =>
              r.release.product === release.release.product &&
              r.release.replays.some((p) => p.version === o.version),
          )
          .map((r) => r.prmName),
      ),
  );
}

/** The release of `prm`, refused as `prmInvalid` when it holds none or no version. */
function _releaseOf(model: SpecModel, prm: SpecDocument, what: string): SpecRelease {
  let r: SpecRelease | null;
  try {
    r = specReleaseOfPrm(model, prm);
  } catch (e) {
    if (!(e instanceof SpecDocumentSetError)) throw e;
    r = null;
  }
  if (r === null || (r.release.version ?? '').length === 0) {
    throw new SpecReplayRefusal(
      SpecReplayRefusalCode.PRM_INVALID,
      `${what} has no release document (PRM) with a version`,
    );
  }
  return r;
}

/**
 * The checks of a release `from` received by `into` by replay: `from`
 * released, one product, not taken in, flowing forward.
 */
function _checkReceives(from: SpecRelease, into: SpecRelease, what: string): void {
  const version = from.release.version as string;
  if (from.release.status !== 'released') {
    throw new SpecReplayRefusal(
      SpecReplayRefusalCode.NOT_RELEASED,
      `the replayed release ${from.label} is ` +
        `${from.release.status ?? 'without a status'}, not released`,
      version,
    );
  }
  if (from.release.product !== into.release.product) {
    throw new SpecReplayRefusal(
      SpecReplayRefusalCode.PRODUCT_MISMATCH,
      `${from.label} and ${into.label} are releases of different products`,
      from.release.product,
    );
  }
  if (into.release.takenIn.some((t) => t.version === version)) {
    throw new SpecReplayRefusal(
      SpecReplayRefusalCode.ALREADY_TAKEN_IN,
      `${into.label} took ${version} in already`,
      version,
    );
  }
  if (!takeInFlowsForward(from.release, into.release)) {
    throw new SpecReplayRefusal(
      SpecReplayRefusalCode.WRONG_DIRECTION,
      `results flow forward only: ${from.release.kind ?? 'a release'} ` +
        `${version} does not flow into ${into.release.kind ?? 'release'} ` +
        `${into.release.version} (${what})`,
      version,
    );
  }
}

function _capitalised(kind: string | null): string {
  const k = kind === null || kind.length === 0 ? 'release' : kind;
  return `${k[0].toUpperCase()}${k.substring(1)}`;
}
