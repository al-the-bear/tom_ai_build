/**
 * A release folder created from its base release's folder
 * (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-FLD-INI; the release
 * document `PRM`, `tom_specs_model_rules.md` §2.7) — a port of
 * `tom_som_dart_runtime/lib/src/release/spec_release_folder.dart`.
 *
 * {@link createReleaseFolder} is pure: it takes the base folder's documents
 * and its `PRM` as data and answers what the new folder holds — every base
 * document with its heading change ids stripped, and a new `PRM` with its
 * release part filled in and the base's open state carried over. Reading and
 * writing the files is the caller's (`tomspecs :spec-release-create`).
 */

import { SpecDocument } from '../spec_document';
import { SpecDocumentSet, SpecDocumentSetError } from '../spec_document_set';
import { SpecEmbeddedBinding, setEmbedded } from '../spec_embedded';
import { SpecSchemaResolver } from '../spec_json_schema';
import { SomMetaTree } from '../spec_meta';
import { buildSomMetaTree } from '../spec_meta_bridge';
import { SpecModel } from '../spec_model';
import { K_RELEASE_VERSION_PATTERN } from './spec_change_items';
import { K_PRM_ROOT_SECTION_ID, SpecDependencyChange, SpecRelease } from './spec_release';
import {
  K_RELEASE_KINDS,
  SpecReleaseFindingCode,
  releaseLineFindings,
} from './spec_release_checks';

/**
 * Why a release folder is not created; the checks run in this order, the
 * first that fails refuses.
 */
export const SpecReleaseFolderRefusalCode = {
  /** The kind is none of {@link K_RELEASE_KINDS}. */
  KIND_INVALID: 'kindInvalid',
  /** No product is named. */
  PRODUCT_MISSING: 'productMissing',
  /** The version is not semantic ({@link K_RELEASE_VERSION_PATTERN}). */
  VERSION_INVALID: 'versionInvalid',
  /** The initial development has no base (`tom_specs_release_cycles.md` §RCY-FLD-INI). */
  INITIAL_WITH_BASE: 'initialWithBase',
  /** A release other than the initial development needs its base. */
  BASE_MISSING: 'baseMissing',
  /** The base's release document holds no release (`PRM`). */
  BASE_PRM_INVALID: 'basePrmInvalid',
  /** The base is a release of another product. */
  PRODUCT_MISMATCH: 'productMismatch',
  /**
   * The base is not released; a withdrawn release is never a base
   * (`tom_specs_release_cycles.md` §RCY-FLD-REC).
   */
  BASE_NOT_RELEASED: 'baseNotReleased',
  /** The base's version is not semantic. */
  BASE_VERSION_INVALID: 'baseVersionInvalid',
  /** The version is not above the base's. */
  VERSION_NOT_ABOVE: 'versionNotAbove',
  /**
   * The part of the version that rises does not fit the kind: a major raises
   * the major (minor and patch 0), a minor the minor (patch 0), a patch and an
   * emergency the patch.
   */
  VERSION_BUMP: 'versionBump',
  /** Another release of the product has the version (`releaseLineFindings`, `prmVersion`). */
  VERSION_USED: 'versionUsed',
  /**
   * A release that is not an emergency is in work on the line already
   * (`releaseLineFindings`, `prmLineInWork`).
   */
  LINE_IN_WORK: 'lineInWork',
  /** The base's documents do not form a document set (the {@link SpecDocumentSetError} in `set`). */
  BASE_DOCUMENTS: 'baseDocuments',
  /** The base's dependency changes do not read (`embeddedParse`, `embeddedMissing`). */
  BASE_DEPENDENCY_CHANGES: 'baseDependencyChanges',
} as const;

export type SpecReleaseFolderRefusalCodeValue =
  (typeof SpecReleaseFolderRefusalCode)[keyof typeof SpecReleaseFolderRefusalCode];

/** A release folder {@link createReleaseFolder} does not create. */
export class SpecReleaseFolderRefusal extends Error {
  /** Why. */
  readonly code: SpecReleaseFolderRefusalCodeValue;
  /** What it concerns, when one thing: a version, a release document's name, a document's name. */
  readonly concerns: string | null;
  /** The refusal of the base's document set, for `baseDocuments`. */
  readonly set: Record<string, unknown> | null;

  constructor(
    code: SpecReleaseFolderRefusalCodeValue,
    message: string,
    options: { concerns?: string | null; set?: Record<string, unknown> | null } = {},
  ) {
    super(message);
    this.name = 'SpecReleaseFolderRefusal';
    this.code = code;
    this.concerns = options.concerns ?? null;
    this.set = options.set ?? null;
    Object.setPrototypeOf(this, SpecReleaseFolderRefusal.prototype);
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { code: this.code, concerns: this.concerns, set: this.set, message: this.message };
  }

  toString(): string {
    return `SpecReleaseFolderRefusal(${this.code}): ${this.message}`;
  }
}

/** The base release of a new release folder: its documents and its `PRM`. */
export class SpecReleaseFolderBase {
  /**
   * The base's documents (its `documents/`) by file name, in the order read;
   * the files of one root are fragments of one document.
   */
  readonly documents: ReadonlyMap<string, SpecDocument>;
  /** The file name of the base's release document. */
  readonly prmName: string;
  /** The base's release document. */
  readonly prm: SpecDocument;

  constructor(p: { documents: ReadonlyMap<string, SpecDocument>; prmName: string; prm: SpecDocument }) {
    this.documents = p.documents;
    this.prmName = p.prmName;
    this.prm = p.prm;
  }
}

/** What a new release folder holds, as {@link createReleaseFolder} answers it. */
export class SpecReleaseFolder {
  /** The file name of the new release document, `<product>.prm.tomspecs.yaml` unless named. */
  readonly prmName: string;
  /** The new release document. */
  readonly prm: SpecDocument;
  /**
   * The documents, by the base's file names in the base's order: each base
   * document (or fragment) with its heading change ids stripped.
   */
  readonly documents: ReadonlyMap<string, SpecDocument>;
  /**
   * Per document (or fragment), the paths whose heading change ids were
   * stripped, sorted; a document that held none is left out.
   */
  readonly stripped: ReadonlyMap<string, readonly string[]>;
  /**
   * The release part written, in this order: product, version, kind, line,
   * status and base (`null` for the initial development).
   */
  readonly release: Readonly<Record<string, string | null>>;
  /** The base's dependency changes carried over (not completed nor cancelled), by id, in entry order. */
  readonly carriedDependencyChanges: readonly string[];
  /** The base's dependency changes left behind, by id, in entry order. */
  readonly leftDependencyChanges: readonly string[];
  /** The base's synchronization points carried over (`open`, `differences`), by id, in list order. */
  readonly carriedSyncPoints: readonly string[];
  /** The base's synchronization points left behind, by id, in list order. */
  readonly leftSyncPoints: readonly string[];
  /** The base's providers, carried over with their ids, in list order. */
  readonly carriedProviders: readonly string[];

  constructor(p: {
    prmName: string;
    prm: SpecDocument;
    documents: ReadonlyMap<string, SpecDocument>;
    stripped: ReadonlyMap<string, readonly string[]>;
    release: Readonly<Record<string, string | null>>;
    carriedDependencyChanges?: readonly string[];
    leftDependencyChanges?: readonly string[];
    carriedSyncPoints?: readonly string[];
    leftSyncPoints?: readonly string[];
    carriedProviders?: readonly string[];
  }) {
    this.prmName = p.prmName;
    this.prm = p.prm;
    this.documents = p.documents;
    this.stripped = p.stripped;
    this.release = p.release;
    this.carriedDependencyChanges = p.carriedDependencyChanges ?? [];
    this.leftDependencyChanges = p.leftDependencyChanges ?? [];
    this.carriedSyncPoints = p.carriedSyncPoints ?? [];
    this.leftSyncPoints = p.leftSyncPoints ?? [];
    this.carriedProviders = p.carriedProviders ?? [];
  }

  /**
   * The canonical JSON form (without the documents); `stripped` is a `Map`,
   * so its document names keep the base's order.
   */
  toJson(): Record<string, unknown> {
    return {
      prm: this.prmName,
      release: { ...this.release },
      documents: Array.from(this.documents.keys()),
      stripped: new Map(Array.from(this.stripped, ([k, v]) => [k, v.slice()])),
      carried: {
        dependencyChanges: this.carriedDependencyChanges.slice(),
        synchronizationPoints: this.carriedSyncPoints.slice(),
        providers: this.carriedProviders.slice(),
      },
      left: {
        dependencyChanges: this.leftDependencyChanges.slice(),
        synchronizationPoints: this.leftSyncPoints.slice(),
      },
    };
  }
}

/**
 * The dependency change statuses of a finished change: it is not carried over
 * (`tom_specs_release_cycles.md` §RCY-FLD-CRE: "the dependency changes not yet
 * finished").
 */
export const K_FINISHED_DEPENDENCY_CHANGE_STATUSES: readonly string[] = Object.freeze([
  'completed',
  'cancelled',
]);

/**
 * The synchronization point states of a point not yet reached: it is carried
 * over (`tom_specs_release_cycles.md` §RCY-SYN-PTS: anything but passing
 * leaves the point open; `agreed` passed it, `decided` is a person's decision
 * to go on).
 */
export const K_OPEN_SYNC_POINT_STATES: readonly string[] = Object.freeze(['open', 'differences']);

/** The author a new `PRM`'s first revision entry names when the caller names none. */
export const K_RELEASE_FOLDER_AUTHOR = 'tomspecs :spec-release-create';

/** The status a new release folder's `PRM` is written with. */
export const K_NEW_RELEASE_STATUS = 'planned';

/** The options of {@link createReleaseFolder}. */
export interface CreateReleaseFolderOptions {
  /** The product the release is of. */
  product: string;
  /** Its semantic version. */
  version: string;
  /** Its kind, one of {@link K_RELEASE_KINDS}. */
  kind: string;
  /** Its line; default `<major>.x` of the version. */
  line?: string | null;
  /** The base release; none for the initial development. */
  base?: SpecReleaseFolderBase | null;
  /** The product's other releases (releases of other products are ignored). */
  releases?: readonly SpecRelease[];
  /** The new `PRM`'s file name; default `<product>.prm.tomspecs.yaml`. */
  prmName?: string | null;
  /** Where the embedded members' schemas are found (default: the bundled copies). */
  schemas?: SpecSchemaResolver | null;
  /** The date of the `PRM`'s first revision entry; none writes no entry. */
  date?: string | null;
  /** The author of that entry; default {@link K_RELEASE_FOLDER_AUTHOR}. */
  author?: string | null;
}

/**
 * The release folder of a release of `product` at `version` of `kind` created
 * from `base` (`tom_specs_release_cycles.md` §RCY-FLD-CRE):
 *
 * - every base document (or fragment) with every heading change id stripped
 *   (`tom_specs_release_cycles.md` §RCY-MRK-HDG), under its own name;
 * - a new `PRM` (`prmName`, default `<product>.prm.tomspecs.yaml`): its
 *   release part filled in — product, version, kind, `line` (default
 *   `<major>.x` of the version), status `planned`, base (the base's version)
 *   — with an empty change set and no tag; the base's providers, its
 *   dependency changes not yet finished and its synchronization points not
 *   yet reached, copied as they are with their ids;
 * - with a `date`, the `PRM`'s first revision entry (`RVENT-REVS-1`): the
 *   version, the date, `author` (default {@link K_RELEASE_FOLDER_AUTHOR}) and a
 *   summary naming the release and its base — when the model's release
 *   document has a revision history.
 *
 * The initial development (`initial`, no `base`) gets no document and a `PRM`
 * without a base (`tom_specs_release_cycles.md` §RCY-FLD-INI).
 *
 * `releases` (optional) are the product's other releases: the version is
 * refused when one has it, and a release that is not an emergency when one is
 * in work on its line already (`releaseLineFindings`, the new release taken as
 * in work, last). Releases of other products are ignored.
 *
 * Throws a {@link SpecReleaseFolderRefusal}; the checks run in the order of
 * {@link SpecReleaseFolderRefusalCode}, the first that fails refuses.
 */
export function createReleaseFolder(
  model: SpecModel,
  options: CreateReleaseFolderOptions,
): SpecReleaseFolder {
  const { product, version, kind } = options;
  const line = options.line ?? null;
  const base = options.base ?? null;
  const releases = options.releases ?? [];
  const schemas = options.schemas ?? null;
  const C = SpecReleaseFolderRefusalCode;
  const refuse = (
    code: SpecReleaseFolderRefusalCodeValue,
    message: string,
    o: { concerns?: string | null; set?: Record<string, unknown> | null } = {},
  ): never => {
    throw new SpecReleaseFolderRefusal(code, message, o);
  };

  if (!K_RELEASE_KINDS.includes(kind)) {
    refuse(C.KIND_INVALID, `the kind ${kind} is none of ${K_RELEASE_KINDS.join(', ')}`, {
      concerns: kind,
    });
  }
  if (product.length === 0) {
    refuse(C.PRODUCT_MISSING, 'the release names no product');
  }
  if (!K_RELEASE_VERSION_PATTERN.test(version)) {
    refuse(C.VERSION_INVALID, `the version ${version} is not semantic (major.minor.patch)`, {
      concerns: version,
    });
  }
  if (kind === 'initial' && base !== null) {
    refuse(C.INITIAL_WITH_BASE, 'the initial development is created without a base', {
      concerns: base.prmName,
    });
  }
  if (kind !== 'initial' && base === null) {
    refuse(C.BASE_MISSING, `${_a(kind)} ${kind} release is created from its base release`);
  }

  let baseRelease: SpecRelease | null = null;
  if (base !== null) {
    try {
      baseRelease = SpecRelease.read(new SpecDocumentSet(model, [[base.prmName, base.prm]]));
    } catch (e) {
      if (!(e instanceof SpecDocumentSetError)) throw e;
      baseRelease = null;
    }
    if (baseRelease === null) {
      return refuse(C.BASE_PRM_INVALID, `${base.prmName} is no release document (PRM)`, {
        concerns: base.prmName,
      });
    }
    const rel = baseRelease.release;
    if (rel.product !== product) {
      refuse(
        C.PRODUCT_MISMATCH,
        `the base ${baseRelease.label} is a release of ` +
          `${rel.product ?? 'no product'}, not of ${product}`,
        { concerns: base.prmName },
      );
    }
    if (rel.status !== 'released') {
      refuse(
        C.BASE_NOT_RELEASED,
        `the base ${baseRelease.label} is ` +
          `${rel.status ?? 'without a status'}, not released` +
          `${rel.status === 'withdrawn' ? '; a withdrawn release is never a base' : ''}`,
        { concerns: base.prmName },
      );
    }
    const baseVersion = rel.version ?? '';
    if (!K_RELEASE_VERSION_PATTERN.test(baseVersion)) {
      refuse(
        C.BASE_VERSION_INVALID,
        `the base's version ${baseVersion.length === 0 ? '(none)' : baseVersion} is not semantic`,
        { concerns: base.prmName },
      );
    }
    if (compareReleaseVersions(version, baseVersion) <= 0) {
      refuse(C.VERSION_NOT_ABOVE, `the version ${version} is not above the base ${baseVersion}`, {
        concerns: baseVersion,
      });
    }
    const bump = releaseVersionBump(baseVersion, version);
    const wanted = kind === 'major' ? 'major' : kind === 'minor' ? 'minor' : 'patch';
    if (bump !== wanted) {
      refuse(
        C.VERSION_BUMP,
        `from ${baseVersion}, ${version} is ` +
          `${bump === null ? 'no major, minor or patch step' : `a ${bump} step`}; ` +
          `${_a(kind)} ${kind} release is a ${wanted} step` +
          `${kind === 'emergency' ? ' of the production release' : ''}`,
        { concerns: baseVersion },
      );
    }
  }

  const name = options.prmName ?? `${product}.prm.tomspecs.yaml`;
  const release: Record<string, string | null> = {
    product,
    version,
    kind,
    line: line ?? _lineOf(version),
    status: K_NEW_RELEASE_STATUS,
    base: baseRelease === null ? null : baseRelease.release.version,
  };
  const builder = new _PrmBuilder(model, schemas);
  builder.release(release);

  // The line checks: the new release taken as in work, after the others.
  const mine = releases.filter((r) => r.release.product === product);
  if (mine.length > 0) {
    const probeName = '\u0000new';
    const probe = new SpecDocument();
    probe.loadJson(builder.doc.toJson());
    probe.setFormField(builder.releaseForm, 'status', 'inWork');
    const probeRelease = SpecRelease.read(
      new SpecDocumentSet(model, [[probeName, probe]]),
    ) as SpecRelease;
    const findings = releaseLineFindings([...mine, probeRelease]).filter(
      (f) => f.document === probeName,
    );
    for (const f of findings) {
      if (f.code === SpecReleaseFindingCode.PRM_VERSION) {
        refuse(
          C.VERSION_USED,
          `the version ${version} of ${product} is the version of ${f.concerns} already`,
          { concerns: f.concerns },
        );
      }
    }
    for (const f of findings) {
      if (f.code === SpecReleaseFindingCode.PRM_LINE_IN_WORK) {
        refuse(
          C.LINE_IN_WORK,
          `line ${release.line} of ${product} has ${f.concerns} in work ` +
            'already; one release that is not an emergency is in work per line',
          { concerns: f.concerns },
        );
      }
    }
  }

  const documents = new Map<string, SpecDocument>();
  const stripped = new Map<string, string[]>();
  if (base !== null) {
    if (base.documents.size > 0) {
      try {
        SpecDocumentSet.fromFragments(model, base.documents);
      } catch (e) {
        if (!(e instanceof SpecDocumentSetError)) throw e;
        refuse(
          C.BASE_DOCUMENTS,
          `the base's documents do not form a document set: ${e.message}`,
          { set: e.toJson() },
        );
      }
    }
    for (const [n, d] of base.documents) {
      const copy = new SpecDocument();
      copy.loadJson(d.toJson());
      copy.embeddedBinding = d.embeddedBinding;
      const paths = Array.from(copy.changesPaths).sort(_compareCodeUnits);
      for (const p of paths) copy.setChanges(p, []);
      if (paths.length > 0) stripped.set(n, paths);
      documents.set(n, copy);
    }
  }

  const carriedDeps: string[] = [];
  const leftDeps: string[] = [];
  const carriedSync: string[] = [];
  const leftSync: string[] = [];
  const providers: string[] = [];
  if (baseRelease !== null && base !== null) {
    if (baseRelease.dependencyChangesError !== null) {
      refuse(
        C.BASE_DEPENDENCY_CHANGES,
        "the base's dependency changes do not read " +
          `(${baseRelease.dependencyChangesError})`,
        { concerns: baseRelease.dependencyChangesPath },
      );
    }
    for (const p of baseRelease.providers) {
      builder.copyItem(base.prm, p.path, 'providers', p.id);
      providers.push(p.id);
    }
    for (const s of baseRelease.syncPoints) {
      if (s.state !== null && K_OPEN_SYNC_POINT_STATES.includes(s.state)) {
        builder.copyItem(base.prm, s.path, 'synchronizationPoints', s.id);
        carriedSync.push(s.id);
      } else {
        leftSync.push(s.id);
      }
    }
    const entries: ReadonlyMap<string, unknown>[] = [];
    for (const d of baseRelease.dependencyChanges) {
      if (d.status !== null && K_FINISHED_DEPENDENCY_CHANGE_STATUSES.includes(d.status)) {
        leftDeps.push(d.id);
      } else {
        entries.push(_ownedBy(d, version));
        carriedDeps.push(d.id);
      }
    }
    if (entries.length > 0) builder.dependencyChanges(entries);
  }

  const date = options.date ?? null;
  if (date !== null && date.length > 0) {
    const from = release.base ?? null;
    const author = options.author ?? null;
    builder.revision({
      version,
      date,
      author: author === null || author.length === 0 ? K_RELEASE_FOLDER_AUTHOR : author,
      summary:
        `The release document of ${product}@${version} (${kind}) created` +
        `${from === null ? '' : ` from its base ${from}`}.`,
    });
  }

  return new SpecReleaseFolder({
    prmName: name,
    prm: builder.doc,
    documents,
    stripped,
    release,
    carriedDependencyChanges: carriedDeps,
    leftDependencyChanges: leftDeps,
    carriedSyncPoints: carriedSync,
    leftSyncPoints: leftSync,
    carriedProviders: providers,
  });
}

/**
 * `d`'s entry as the release `version` carries it over: an entry this
 * release needs (`spec.neededBy.release` naming `version`) becomes its own,
 * the key dropped; any other unchanged.
 */
function _ownedBy(d: SpecDependencyChange, version: string): ReadonlyMap<string, unknown> {
  if (d.neededByVersion !== version) return d.entry;
  const spec = d.entry.get('spec');
  const neededBy = spec instanceof Map ? spec.get('neededBy') : undefined;
  if (!(spec instanceof Map) || !(neededBy instanceof Map)) return d.entry;
  const kept = new Map([...neededBy].filter(([k]) => k !== 'release'));
  const newSpec = new Map([...spec].map(([k, v]) => [k, k === 'neededBy' ? kept : v]));
  return new Map([...d.entry].map(([k, v]) => [k, k === 'spec' ? newSpec : v]));
}

/**
 * Compares two semantic versions by precedence (Semantic Versioning, item
 * 11): the major, minor and patch numerically, then a version with a
 * pre-release below the same version without; pre-release identifiers
 * numerically when both are numbers, else by code units, a number below a
 * word, fewer identifiers below more. The build part is ignored. Negative
 * when `a` is below `b`, 0 when equal, positive when above. Numbers are
 * compared by their digits (length, then code units), so no number is parsed.
 */
export function compareReleaseVersions(a: string, b: string): number {
  const [ca, pa] = _split(a);
  const [cb, pb] = _split(b);
  for (let i = 0; i < 3; i++) {
    const c = _compareNumbers(ca[i] ?? '', cb[i] ?? '');
    if (c !== 0) return c;
  }
  if (pa === null && pb === null) return 0;
  if (pa === null) return 1;
  if (pb === null) return -1;
  const xa = pa.split('.');
  const xb = pb.split('.');
  for (let i = 0; i < xa.length && i < xb.length; i++) {
    const na = _NUMERIC.test(xa[i]);
    const nb = _NUMERIC.test(xb[i]);
    let c: number;
    if (na && nb) {
      c = _compareNumbers(xa[i], xb[i]);
    } else if (na) {
      c = -1;
    } else if (nb) {
      c = 1;
    } else {
      c = _compareCodeUnits(xa[i], xb[i]);
    }
    if (c !== 0) return c < 0 ? -1 : 1;
  }
  return xa.length < xb.length ? -1 : xa.length > xb.length ? 1 : 0;
}

/**
 * Which part of `base`'s `major.minor.patch` rises to `version`: `major`
 * (minor and patch 0), `minor` (same major, patch 0), `patch` (same major and
 * minor), or `null` when none does in that form.
 */
export function releaseVersionBump(base: string, version: string): string | null {
  const [b] = _split(base);
  const [v] = _split(version);
  const major = _compareNumbers(v[0] ?? '', b[0] ?? '');
  const minor = _compareNumbers(v[1] ?? '', b[1] ?? '');
  const patch = _compareNumbers(v[2] ?? '', b[2] ?? '');
  if (major > 0) return v[1] === '0' && v[2] === '0' ? 'major' : null;
  if (major < 0) return null;
  if (minor > 0) return v[2] === '0' ? 'minor' : null;
  if (minor < 0) return null;
  return patch > 0 ? 'patch' : null;
}

const _NUMERIC = /^[0-9]+$/;

function _split(version: string): [string[], string | null] {
  let v = version;
  const plus = v.indexOf('+');
  if (plus >= 0) v = v.substring(0, plus);
  const dash = v.indexOf('-');
  const pre = dash >= 0 ? v.substring(dash + 1) : null;
  const core = (dash >= 0 ? v.substring(0, dash) : v).split('.');
  return [core, pre];
}

function _compareCodeUnits(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

function _compareNumbers(a: string, b: string): number {
  if (a.length !== b.length) return a.length < b.length ? -1 : 1;
  return _compareCodeUnits(a, b);
}

/** The article before `word`: `an` before a vowel, else `a`. */
function _a(word: string): string {
  return 'aeiou'.includes(word.length === 0 ? 'x' : word[0]) ? 'an' : 'a';
}

function _lineOf(version: string): string {
  const dot = version.indexOf('.');
  return `${version.substring(0, dot)}.x`;
}

type _Store = Record<string, unknown>;

/** Writes a new `PRM` along the model's member names. */
class _PrmBuilder {
  readonly tree: SomMetaTree;
  readonly doc = new SpecDocument();

  constructor(
    readonly model: SpecModel,
    readonly schemas: SpecSchemaResolver | null,
  ) {
    const root = model.roots.find((r) => r.sectionId === K_PRM_ROOT_SECTION_ID);
    if (root === undefined) throw new Error('the model has no release document root (PRM)');
    this.tree = buildSomMetaTree(model, root.type);
    this.doc.embeddedBinding = new SpecEmbeddedBinding(model);
  }

  private get _root(): string {
    return this.tree.root.segment;
  }

  private _member(member: string): string {
    const node = this.tree.root.childByMember(member);
    return node === null ? `${this._root}/${member}` : `${this._root}/${node.segment}`;
  }

  /** The release part's form path. */
  get releaseForm(): string {
    const rel = this.tree.root.childByMember('release');
    const form = rel === null ? null : rel.childByMember('content');
    return `${this._member('release')}/${form === null ? 'content' : form.segment}`;
  }

  release(fields: Readonly<Record<string, string | null>>): void {
    for (const [key, value] of Object.entries(fields)) {
      if (value !== null && value.length > 0) {
        this.doc.setFormField(this.releaseForm, key, value);
      }
    }
  }

  /**
   * Appends a copy of the list item `itemPath` of `from` to the list member
   * `member` of the root, with the section id `id`: every value under the
   * item but its heading change ids.
   */
  copyItem(from: SpecDocument, itemPath: string, member: string, id: string): void {
    const newPath = this.doc.addListItem(this._member(member), id);
    const src = from.toJson() as _Store;
    const dst = this.doc.toJson() as _Store;
    const under = (k: string): boolean =>
      k === itemPath || k.startsWith(`${itemPath}/`) || k.startsWith(`${itemPath}-`);
    const re = (k: string): string => `${newPath}${k.substring(itemPath.length)}`;
    for (const store of ['content', 'forms', 'headlines', 'codeSpecs', 'units']) {
      const values = src[store];
      if (values === null || typeof values !== 'object') continue;
      for (const [key, value] of Object.entries(values as _Store)) {
        if (!under(key)) continue;
        ((dst[store] ??= {}) as _Store)[re(key)] = value;
      }
    }
    const lists = src.lists;
    if (lists !== null && typeof lists === 'object') {
      for (const [key, value] of Object.entries(lists as _Store)) {
        if (!under(key) || value === null || typeof value !== 'object') continue;
        const v = value as _Store;
        const ids = v.ids;
        const entry: _Store = {
          seq: v.seq,
          items: (v.items as unknown[]).map((i) => re(String(i))),
        };
        if (ids !== null && typeof ids === 'object') {
          const out: _Store = {};
          for (const [p, x] of Object.entries(ids as _Store)) out[re(p)] = x;
          entry.ids = out;
        }
        ((dst.lists ??= {}) as _Store)[re(key)] = entry;
      }
    }
    this.doc.loadJson(dst);
  }

  /** The first entry of the revision history, when the model's release document has one. */
  revision(e: { version: string; date: string; author: string; summary: string }): void {
    if (this.tree.root.childByMember('revisionHistory') === null) return;
    const item = this.doc.addListItem(this._member('revisionHistory'), 'RVENT-REVS-1');
    this.doc.setHeadline(item, e.version);
    const form = `${item}/content`;
    this.doc.setFormField(form, 'version', e.version);
    this.doc.setFormField(form, 'date', e.date);
    this.doc.setFormField(form, 'author', e.author);
    this.doc.setFormField(form, 'summary', e.summary);
  }

  dependencyChanges(entries: readonly ReadonlyMap<string, unknown>[]): void {
    const node = this.tree.root.childByMember('dependencyChanges');
    const content = node === null ? null : node.childByMember('content');
    setEmbedded(
      this.doc,
      `${this._member('dependencyChanges')}/${content === null ? 'content' : content.segment}`,
      entries,
      { model: this.model, schemas: this.schemas },
    );
  }
}
