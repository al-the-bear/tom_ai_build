/**
 * The end of a review round of a release (`tom_specs_release_cycles.md`
 * §RCY-MRK-RND; the change report format, `tom_specs_change_report.md`): the
 * round change report, then every release change mark removed — a port of
 * `tom_som_dart_runtime/lib/src/release/spec_round_end.dart`.
 *
 * {@link roundEnd} is pure: it takes the release document `PRM`, the
 * release's documents as they were at the round start and as they are now
 * (each a map of file name to document; the files of one root are
 * fragments), and answers the round's changes with their change items and
 * attribution, the changed sections as they stood and stand, the report (a
 * DocSpecs Markdown document `change-report/1.0` with its embedded YAML
 * section) and the documents with their release change marks removed.
 * Reading the documents at the round start (`git show`), validating the
 * report and writing the files are the caller's (`tomspecs :spec-round-end`).
 */

import { SpecDocument } from '../spec_document';
import { SpecDocumentMarkdown, SpecMarkdownRendition } from '../spec_document_markdown';
import { SpecDocumentSet, SpecDocumentSetError } from '../spec_document_set';
import {
  SpecEmbeddedContent,
  embeddedSchemaView,
  embeddedYamlFence,
  parseEmbeddedYaml,
  specEmbeddedContentAt,
  specEmbeddedSectionId,
  writeEmbeddedYaml,
} from '../spec_embedded';
import { SpecSchemaResolver, SpecSchemaView, jsonText } from '../spec_json_schema';
import { SpecModel } from '../spec_model';
import { SpecReflection } from '../spec_reflection';
import {
  K_SPEC_HEADLINE_FIELD,
  hasReleaseChangeMarks,
  reviewMarks,
} from '../spec_review_annotations';
import { SpecChangeWriter, specChangeSectionOf, specReleaseOfPrm } from './spec_change_marks';
import { specPlanningWrites } from './spec_dep_update';
import { SpecRelease } from './spec_release';
import {
  SpecEmbeddedChange,
  SpecVersionChange,
  SpecVersionChangeKind,
  SpecVersionComparison,
  SpecVersionValueKind,
  compareSpecVersions,
  diffEmbeddedValues,
  specListItemSectionId,
  specListOfItem,
  specRoundOriginalText,
} from './spec_version_compare';

/** The DocSpecs schema of a change report (`<!-- docspec: … -->`). */
export const K_CHANGE_REPORT_DOC_SPEC = 'change-report/1.0';

/**
 * The DocSpecs schema of a change report that lists the dependency update's
 * planning writes (its section `PLANNING`): `change-report/1.2`, which adds
 * that section to 1.1. A report without planning writes declares
 * {@link K_CHANGE_REPORT_DOC_SPEC} as before.
 */
export const K_CHANGE_REPORT_PLANNING_DOC_SPEC = 'change-report/1.2';

/**
 * The `$id` of the JSON Schema of a change report's embedded section
 * (`schemas/change-report/1.1/change-report.schema.json` in `tom_binaries`;
 * its owner is `tom_specs_clitool`): 1.1 adds the planning writes to 1.0, and
 * every value written by 1.0 is valid under it.
 */
export const K_CHANGE_REPORT_SCHEMA_ID =
  'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/' +
  'change-report/1.1/change-report.schema.json';

/** The media type of a change report's embedded section. */
export const K_CHANGE_REPORT_MEDIA_TYPE = 'application/vnd.tom.tomspecs.change-report+yaml';

/** Why a round is not ended. */
export const SpecRoundEndRefusalCode = {
  /** The release document holds no release (`PRM`). */
  PRM_INVALID: 'prmInvalid',
  /**
   * The release is not in work: only a release in work has rounds whose
   * changes are marked.
   */
  NOT_IN_WORK: 'notInWork',
  /**
   * The documents at the round start do not form a document set (the
   * {@link SpecDocumentSetError} in `set`).
   */
  FROM_DOCUMENTS: 'fromDocuments',
  /** The documents as they are now do not form a document set. */
  TO_DOCUMENTS: 'toDocuments',
} as const;

/** A {@link SpecRoundEndRefusalCode} value. */
export type SpecRoundEndRefusalCodeValue =
  (typeof SpecRoundEndRefusalCode)[keyof typeof SpecRoundEndRefusalCode];

/** A round {@link roundEnd} does not end; nothing is answered. */
export class SpecRoundEndRefusal extends Error {
  /** Why. */
  readonly code: SpecRoundEndRefusalCodeValue;
  /** What it concerns, when one thing (a release's label). */
  readonly concerns: string | null;
  /** The refusal of a document set, for `fromDocuments` and `toDocuments`. */
  readonly set: Record<string, unknown> | null;

  constructor(
    code: SpecRoundEndRefusalCodeValue,
    message: string,
    options: { concerns?: string | null; set?: Record<string, unknown> | null } = {},
  ) {
    super(message);
    this.name = 'SpecRoundEndRefusal';
    this.code = code;
    this.concerns = options.concerns ?? null;
    this.set = options.set ?? null;
    Object.setPrototypeOf(this, SpecRoundEndRefusal.prototype);
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { code: this.code, concerns: this.concerns, set: this.set, message: this.message };
  }

  toString(): string {
    return `SpecRoundEndRefusal(${this.code}): ${this.message}`;
  }
}

/**
 * The release a round of `prm` ends in: read and in work. Throws a
 * {@link SpecRoundEndRefusal} (`prmInvalid`, `notInWork`, in that order).
 *
 * The initial development ends its rounds too: it has no change set and
 * marks no change, so its round report records its changes without
 * attributing them (`tom_specs_release_cycles.md` §RCY-MRK-BND: its release
 * report holds its round reports).
 */
export function specRoundEndRelease(model: SpecModel, prm: SpecDocument): SpecRelease {
  let release: SpecRelease | null;
  try {
    release = specReleaseOfPrm(model, prm);
  } catch (e) {
    if (!(e instanceof SpecDocumentSetError)) throw e;
    release = null;
  }
  if (release === null) {
    throw new SpecRoundEndRefusal(
      SpecRoundEndRefusalCode.PRM_INVALID,
      'the release document holds no release (PRM)',
    );
  }
  const rel = release.release;
  if (rel.status !== 'inWork') {
    throw new SpecRoundEndRefusal(
      SpecRoundEndRefusalCode.NOT_IN_WORK,
      `${release.label} is ${rel.status ?? 'without a status'}, not in work: ` +
        'only a release in work ends review rounds',
      { concerns: release.label },
    );
  }
  return release;
}

/** One change of the round: a {@link SpecVersionChange} of a document with its attribution. */
export class SpecRoundChange {
  /** The document (its set name: its first fragment's file name). */
  readonly document: string;
  /** The change. */
  readonly change: SpecVersionChange;
  /** The section-id chain of the change's section (`SBP > REQS > FRE-REQU-1`). */
  readonly chain: string;
  /**
   * The change items it serves: the tokens of the release change marks in
   * the value as it stands, else (for a change no mark can carry: an item, an
   * order, `codeSpec`, `units`, the keys of an embedded value that are no
   * prose) the heading change ids of the section that records it.
   */
  readonly changeItems: readonly string[];
  /**
   * Whether it was made without a mark (DP-part-prm-2): a value whose text
   * with every mark rejected differs from the round start's, or a change
   * recorded only by heading change ids where the heading holds none. Never
   * in the initial development, which marks no change.
   */
  readonly unattributed: boolean;
  /**
   * The section-id address of the embedded member, for its entries (`DEPCH`,
   * giving `DEPCH#DEP-2`); null for any other value.
   */
  readonly embeddedSection: string | null;
  /**
   * The dependency update's planning writes among the embedded changes, by
   * index: kept out of the attribution and listed in
   * {@link SpecRoundEnd.planningWrites} too.
   */
  readonly planning: ReadonlySet<number>;

  constructor(init: {
    document: string;
    change: SpecVersionChange;
    chain: string;
    changeItems: readonly string[];
    unattributed: boolean;
    embeddedSection?: string | null;
    planning?: ReadonlySet<number>;
  }) {
    this.document = init.document;
    this.change = init.change;
    this.chain = init.chain;
    this.changeItems = init.changeItems;
    this.unattributed = init.unattributed;
    this.embeddedSection = init.embeddedSection ?? null;
    this.planning = init.planning ?? new Set();
  }

  /**
   * The entry of the report's embedded section (`change-report.schema.json`,
   * `$defs/change`): every key, null where it has no value.
   */
  toReportEntry(): Record<string, unknown> {
    const c = this.change;
    const out: Record<string, unknown> = {
      document: this.document,
      path: c.path,
      fromPath: c.fromPath,
      section: c.section,
      chain: this.chain,
      kind: c.kind,
      what: c.what,
      field: c.field,
      sectionId: c.sectionId,
      changeItems: [...this.changeItems],
      unattributed: this.unattributed,
      old: c.oldValue,
      new: c.newValue,
    };
    if (c.embedded !== null) {
      const section = this.embeddedSection;
      out.embedded = c.embedded.map((e, i) => {
        const entry: Record<string, unknown> = {
          kind: e.kind,
          key: e.key,
          address:
            e.key === null || section === null
              ? null
              : SpecEmbeddedContent.entryAddress(section, e.key),
          pointer: e.pointer,
          old: e.oldValue,
          new: e.newValue,
        };
        if (this.planning.has(i)) entry.planning = true;
        return entry;
      });
    }
    return out;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return this.toReportEntry();
  }
}

/** A section the round changed, as it stood and as it stands. */
export class SpecRoundSection {
  /** Its number in the report (`CS-<n>`), from 1. */
  readonly number: number;
  /** The document. */
  readonly document: string;
  /** The section's path (in the later version; the earlier one for a removed item). */
  readonly path: string;
  /** Its section-id chain. */
  readonly chain: string;
  /**
   * The section's own part of the document's Markdown rendition at the round
   * start: its heading (with its key-value region, the heading change ids
   * included) and its own body, every marker as written; null when the
   * section did not exist then.
   */
  readonly start: string | null;
  /** The same, as the section stands now; null when it was removed. */
  readonly now: string | null;
  /** The changes of the section, by their index in {@link SpecRoundEnd.changes}. */
  readonly changes: number[];

  constructor(init: {
    number: number;
    document: string;
    path: string;
    chain: string;
    start: string | null;
    now: string | null;
    changes: number[];
  }) {
    this.number = init.number;
    this.document = init.document;
    this.path = init.path;
    this.chain = init.chain;
    this.start = init.start;
    this.now = init.now;
    this.changes = init.changes;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      number: this.number,
      document: this.document,
      path: this.path,
      chain: this.chain,
      start: this.start,
      now: this.now,
      changes: [...this.changes],
    };
  }
}

/** A value whose release change marks {@link roundEnd} removed. */
export class SpecRemovedMarks {
  constructor(
    /** The value's path. */
    readonly path: string,
    /** A form field's name, `@headline` for a headline, null for content. */
    readonly field: string | null,
  ) {}

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { path: this.path, field: this.field };
  }
}

/**
 * One planning write of the dependency update (`tom_specs_release_cycles.md`
 * §RCY-DEP-UPD): one planning place of a dependency change entry, listed
 * apart from the specification's changes and never unattributed.
 */
export class SpecPlanningWrite {
  constructor(
    /** The document. */
    readonly document: string,
    /** The path of the embedded member. */
    readonly path: string,
    /** The member's section id (`DEPCH`), or null. */
    readonly section: string | null,
    /** The embedded change: its entry key, pointer, kind and values. */
    readonly change: SpecEmbeddedChange,
  ) {}

  /** The entry's address (`DEPCH#DEP-2`), or null without a section. */
  get address(): string | null {
    return this.section === null || this.change.key === null
      ? null
      : SpecEmbeddedContent.entryAddress(this.section, this.change.key);
  }

  /** The entry of the report's `planningWrites` (`$defs/planningWrite`). */
  toJson(): Record<string, unknown> {
    return {
      document: this.document,
      path: this.path,
      section: this.section,
      key: this.change.key,
      address: this.address,
      pointer: this.change.pointer,
      kind: this.change.kind,
      old: this.change.oldValue,
      new: this.change.newValue,
    };
  }
}

/** What {@link roundEnd} answers. */
export class SpecRoundEnd {
  /** The release part the report names: `product`, `version`, `kind`. */
  readonly release: Readonly<Record<string, string | null>>;
  /** The round's name (`round-2`). */
  readonly round: string;
  /** The review's step, or null. */
  readonly step: string | null;
  /** The commit the round started at. */
  readonly fromCommit: string;
  /** The commit the round ends at. */
  readonly toCommit: string;
  /**
   * The documents compared, by name, in the set's order (then those only the
   * round start had).
   */
  readonly documents: readonly string[];
  /** Every change, document by document, each document's in {@link SpecVersionComparison} order. */
  readonly changes: readonly SpecRoundChange[];
  /** The changed sections, in the order of their first change. */
  readonly sections: readonly SpecRoundSection[];
  /** The dependency update's planning writes, listed apart from {@link changes}. */
  readonly planningWrites: readonly SpecPlanningWrite[];
  /** The report's embedded value (`change-report.schema.json`). */
  readonly data: Readonly<Record<string, unknown>>;
  /** The report: a DocSpecs Markdown document `change-report/1.0`, ending with a line break. */
  readonly report: string;
  /**
   * The files whose release change marks were removed, by file name, with
   * their documents (only files that held a mark); empty with `reportOnly`.
   */
  readonly cleaned: ReadonlyMap<string, SpecDocument>;
  /** Per file of {@link cleaned}, the values whose marks were removed, in path order. */
  readonly removed: ReadonlyMap<string, readonly SpecRemovedMarks[]>;

  constructor(init: {
    release: Record<string, string | null>;
    round: string;
    step: string | null;
    fromCommit: string;
    toCommit: string;
    documents: string[];
    changes: SpecRoundChange[];
    sections: SpecRoundSection[];
    planningWrites?: SpecPlanningWrite[];
    data: Record<string, unknown>;
    report: string;
    cleaned: Map<string, SpecDocument>;
    removed: Map<string, SpecRemovedMarks[]>;
  }) {
    this.release = init.release;
    this.round = init.round;
    this.step = init.step;
    this.fromCommit = init.fromCommit;
    this.toCommit = init.toCommit;
    this.documents = init.documents;
    this.changes = init.changes;
    this.sections = init.sections;
    this.planningWrites = init.planningWrites ?? [];
    this.data = init.data;
    this.report = init.report;
    this.cleaned = init.cleaned;
    this.removed = init.removed;
  }

  /** How many changes were made without a mark. */
  get unattributedCount(): number {
    return this.changes.filter((c) => c.unattributed).length;
  }

  /** The canonical JSON form (without the report's text and the documents). */
  toJson(): Record<string, unknown> {
    const removed: Record<string, unknown> = {};
    for (const [k, v] of this.removed) removed[k] = v.map((r) => r.toJson());
    const out: Record<string, unknown> = {
      release: { ...this.release },
      round: this.round,
      step: this.step,
      fromCommit: this.fromCommit,
      toCommit: this.toCommit,
      documents: [...this.documents],
      changes: this.changes.map((c) => c.toJson()),
      sections: this.sections.map((s) => s.toJson()),
    };
    if (this.planningWrites.length > 0) {
      out.planningWrites = this.planningWrites.map((w) => w.toJson());
    }
    out.unattributed = this.unattributedCount;
    out.removed = removed;
    return out;
  }
}

/** What {@link roundEnd} takes besides the model. */
export interface RoundEndOptions {
  /** The release document `PRM`. */
  prm: SpecDocument;
  /** The documents at the round start, by file name (fragments of one root assembled). */
  from: ReadonlyMap<string, SpecDocument>;
  /** The documents now, by file name. */
  to: ReadonlyMap<string, SpecDocument>;
  /** The round's name (`round-2`). */
  round: string;
  /** The review's step, or null. */
  step?: string | null;
  /** The commit the round started at. */
  fromCommit: string;
  /** The commit the round ends at. */
  toCommit: string;
  /** Answer the report only; no marks removed. Default false. */
  reportOnly?: boolean;
  /** Where the embedded members' schemas are found (default: the bundled copies). */
  schemas?: SpecSchemaResolver | null;
}

/** What {@link baseToReleaseReport} takes besides the model. */
export interface BaseToReleaseOptions {
  /** The base release's documents, by file name (empty for an initial development). */
  base: ReadonlyMap<string, SpecDocument>;
  /** The release's documents, by file name. */
  release: ReadonlyMap<string, SpecDocument>;
  /** The release's product. */
  product: string;
  /** The release's version. */
  version: string;
  /** The release's kind (`initial`, `minor`, …), or null. */
  kind?: string | null;
  /** The base release's version, or null. */
  baseVersion?: string | null;
  /** Where the embedded members' schemas are found (default: the bundled copies). */
  schemas?: SpecSchemaResolver | null;
}

function _cmp(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

/**
 * Ends the round `round` of the release `prm` (`tom_specs_release_cycles.md`
 * §RCY-MRK-RND):
 *
 * 1. the release is checked ({@link specRoundEndRelease}); `from` and `to`
 *    are assembled per root (refused `fromDocuments` / `toDocuments`) and
 *    each document compared with its earlier version, matched by root
 *    ({@link compareSpecVersions}, the release view);
 * 2. each change gets its change items and its attribution
 *    ({@link SpecRoundChange.unattributed}): a value whose text with every
 *    mark rejected differs from its text at the round start was changed
 *    without a mark (DP-part-prm-2), and so was an item added, removed or
 *    moved, an order, a `codeSpec` or `units`, or a key of an embedded value
 *    that is no prose, whose section's heading holds no change id — in the
 *    initial development, which marks no change, no change is unattributed;
 * 3. the report ({@link SpecRoundEnd.report}): the release, the round, the
 *    step, the two commits, `kind: round`; per changed section its section-id
 *    chain and its part of the document's rendition at the round start and
 *    now; the embedded section listing every change as data;
 * 4. unless `reportOnly`, every release change mark of `to`'s files accepted
 *    — its change kept, its token gone — review marks and heading change ids
 *    left as they are ({@link SpecChangeWriter.releaseView}); removing marks
 *    is never marked.
 *
 * `schemas` finds the embedded members' schemas (default: the bundled
 * copies). Throws a {@link SpecRoundEndRefusal}.
 */
export function roundEnd(model: SpecModel, options: RoundEndOptions): SpecRoundEnd {
  const { round, fromCommit, toCommit } = options;
  const step = options.step ?? null;
  const release = specRoundEndRelease(model, options.prm);
  const assemble = (
    docs: ReadonlyMap<string, SpecDocument>,
    code: SpecRoundEndRefusalCodeValue,
    when: string,
  ): SpecDocumentSet => {
    try {
      return SpecDocumentSet.fromFragments(model, docs);
    } catch (e) {
      if (!(e instanceof SpecDocumentSetError)) throw e;
      throw new SpecRoundEndRefusal(
        code,
        `the documents ${when} do not form a document set: ${e.message}`,
        { set: e.toJson() },
      );
    }
  };

  const fromSet = assemble(options.from, SpecRoundEndRefusalCode.FROM_DOCUMENTS, 'at the round start');
  const toSet = assemble(options.to, SpecRoundEndRefusalCode.TO_DOCUMENTS, 'now');
  const resolver = options.schemas ?? new SpecSchemaResolver();
  // The initial development marks no change (`tom_specs_release_cycles.md`
  // §RCY-MRK-BND): its changes are recorded, none unattributed.
  const compared = _compareSets(model, resolver, fromSet, toSet, {
    attributing: release.release.kind !== 'initial',
  });
  const { changes, sections } = compared;
  const planning = compared.planningWrites;

  // The marks removed, file by file.
  const cleaned = new Map<string, SpecDocument>();
  const removed = new Map<string, SpecRemovedMarks[]>();
  if (!(options.reportOnly ?? false)) {
    for (const [file, doc] of options.to) {
      const values = _markedValues(doc);
      if (values.length === 0) continue;
      const view = SpecChangeWriter.releaseView(doc, { model, schemas: resolver });
      view.embeddedBinding = doc.embeddedBinding;
      cleaned.set(file, view);
      removed.set(file, values);
    }
  }

  const rel = release.release;
  const releasePart: Record<string, string | null> = {
    product: rel.product,
    version: rel.version,
    kind: rel.kind,
  };
  const documents = compared.documents;
  const data: Record<string, unknown> = {
    kind: 'round',
    product: rel.product ?? '',
    version: rel.version ?? '',
    round,
    step,
    fromCommit,
    toCommit,
    documents: [...documents],
    summary: _summary(changes, sections.length, planning.length),
    changes: changes.map((c) => c.toReportEntry()),
  };
  if (planning.length > 0) data.planningWrites = planning.map((w) => w.toJson());
  const report = _report(releasePart, {
    round,
    step,
    fromCommit,
    toCommit,
    documents,
    changes,
    sections,
    planningWrites: planning,
    data,
  });
  return new SpecRoundEnd({
    release: releasePart,
    round,
    step,
    fromCommit,
    toCommit,
    documents,
    changes,
    sections,
    planningWrites: planning,
    data,
    report,
    cleaned,
    removed,
  });
}

/**
 * The base-to-release report of a release (`tom_specs_release_cycles.md`
 * §RCY-MRK-REP; `kind: base-to-release` of `change-report/1.0`): the
 * release's documents `release` compared with its base release's `base`
 * (each a map of file name to document; fragments assembled; an initial
 * development compares against an empty `base`) value by value, as a round
 * report compares its round — every changed section as it stood in the base
 * and as it stands in the release, with its heading change ids; each change
 * with the change items its section's heading change ids name, unattributed
 * when it names none (never in the initial development). `product`,
 * `version` and `kind` name the release, `baseVersion` its base. Throws a
 * {@link SpecRoundEndRefusal} (`fromDocuments` for the base, `toDocuments`
 * for the release).
 */
export function baseToReleaseReport(model: SpecModel, options: BaseToReleaseOptions): SpecRoundEnd {
  const { product, version } = options;
  const kind = options.kind ?? null;
  const baseVersion = options.baseVersion ?? null;
  const assemble = (
    docs: ReadonlyMap<string, SpecDocument>,
    code: SpecRoundEndRefusalCodeValue,
    which: string,
  ): SpecDocumentSet => {
    try {
      return SpecDocumentSet.fromFragments(model, docs);
    } catch (e) {
      if (!(e instanceof SpecDocumentSetError)) throw e;
      throw new SpecRoundEndRefusal(
        code,
        `the documents of the ${which} do not form a document set: ${e.message}`,
        { set: e.toJson() },
      );
    }
  };

  const compared = _compareSets(
    model,
    options.schemas ?? new SpecSchemaResolver(),
    assemble(options.base, SpecRoundEndRefusalCode.FROM_DOCUMENTS, 'base'),
    assemble(options.release, SpecRoundEndRefusalCode.TO_DOCUMENTS, 'release'),
    { attributing: kind !== 'initial', byHeadingIds: true },
  );
  const releasePart: Record<string, string | null> = { product, version, kind };
  const data: Record<string, unknown> = {
    kind: 'base-to-release',
    product,
    version,
  };
  if (baseVersion !== null) data.base = baseVersion;
  data.documents = [...compared.documents];
  data.summary = _summary(compared.changes, compared.sections.length, compared.planningWrites.length);
  data.changes = compared.changes.map((c) => c.toReportEntry());
  if (compared.planningWrites.length > 0) {
    data.planningWrites = compared.planningWrites.map((w) => w.toJson());
  }
  return new SpecRoundEnd({
    release: releasePart,
    round: 'base-to-release',
    step: null,
    fromCommit: '',
    toCommit: '',
    documents: compared.documents,
    changes: compared.changes,
    sections: compared.sections,
    planningWrites: compared.planningWrites,
    data,
    report: _report(releasePart, {
      kind: 'base-to-release',
      base: baseVersion,
      documents: compared.documents,
      changes: compared.changes,
      sections: compared.sections,
      planningWrites: compared.planningWrites,
      data,
    }),
    cleaned: new Map(),
    removed: new Map(),
  });
}

/** A report's summary: its counts, the planning writes' only when it lists some. */
function _summary(
  changes: readonly SpecRoundChange[],
  sections: number,
  planningWrites: number,
): Record<string, unknown> {
  const out: Record<string, unknown> = {
    changes: changes.length,
    sections,
    unattributed: changes.filter((c) => c.unattributed).length,
  };
  if (planningWrites > 0) out.planningWrites = planningWrites;
  return out;
}

/**
 * The changes and changed sections of `toSet` against `fromSet`, documents
 * matched by root (the later set's order, then the roots only the earlier
 * set has), each change with its change items and attribution, and the
 * dependency update's planning writes: a value whose embedded changes are all
 * planning writes is no change and changes no section; one holding others
 * too stays a change, its planning writes marked and kept out of its
 * attribution.
 */
function _compareSets(
  model: SpecModel,
  resolver: SpecSchemaResolver,
  fromSet: SpecDocumentSet,
  toSet: SpecDocumentSet,
  options: { attributing: boolean; byHeadingIds?: boolean },
): {
  documents: string[];
  changes: SpecRoundChange[];
  sections: SpecRoundSection[];
  planningWrites: SpecPlanningWrite[];
} {
  const attributing = options.attributing;
  const byHeadingIds = options.byHeadingIds ?? false;
  const refl = new SpecReflection(model);
  const pairs: Array<[string, string, SpecDocument, SpecDocument]> = [];
  for (const name of toSet.names) {
    const root = toSet.rootOf(name) as string;
    const old = fromSet.nameOf(root);
    pairs.push([
      name,
      root,
      old === null ? new SpecDocument() : (fromSet.get(old) as SpecDocument),
      toSet.get(name) as SpecDocument,
    ]);
  }
  for (const name of fromSet.names) {
    const root = fromSet.rootOf(name) as string;
    if (toSet.nameOf(root) !== null) continue;
    pairs.push([name, root, fromSet.get(name) as SpecDocument, new SpecDocument()]);
  }

  const changes: SpecRoundChange[] = [];
  const sections: SpecRoundSection[] = [];
  const planningWrites: SpecPlanningWrite[] = [];
  for (const [name, rootType, before, after] of pairs) {
    const comparison = compareSpecVersions(before, after, { model, schemas: resolver });
    if (comparison.isEmpty) continue;
    const root = model.rootByType(rootType);
    const fromView = before.isEmpty
      ? null
      : new SpecDocumentMarkdown(model, before).exportRootWithMap(root);
    const toView = after.isEmpty
      ? null
      : new SpecDocumentMarkdown(model, after).exportRootWithMap(root);
    const fromChunks = new _Chunks(fromView, refl.rootSegment(root));
    const toChunks = new _Chunks(toView, refl.rootSegment(root));

    const bySection = new Map<string, number>();
    for (const c of comparison.changes) {
      const removed = c.kind === SpecVersionChangeKind.REMOVED;
      const embedded = c.embedded;
      const planning =
        embedded === null
          ? new Set<number>()
          : specPlanningWrites(specEmbeddedContentAt(model, c.path), embedded);
      if (embedded !== null && planning.size > 0) {
        const section = specEmbeddedSectionId(model, removed ? before : after, c.path);
        for (const i of [...planning].sort((a, b) => a - b)) {
          planningWrites.push(new SpecPlanningWrite(name, c.path, section, embedded[i]));
        }
        // Nothing but planning writes: no change of the specification.
        if (planning.size === embedded.length) continue;
      }
      const [items, unattributed] =
        byHeadingIds && _isValue(c)
          ? _attributeByHeading(c, removed ? before : after)
          : _attribute(model, resolver, c, after, comparison.renamed);
      const chunks = removed ? fromChunks : toChunks;
      const chain = chunks.chain(c.section, c.sectionId);
      const index = changes.length;
      changes.push(
        new SpecRoundChange({
          document: name,
          change: c,
          chain,
          changeItems: items,
          unattributed: attributing && unattributed,
          embeddedSection:
            c.embedded === null
              ? null
              : specEmbeddedSectionId(model, removed ? before : after, c.path),
          planning,
        }),
      );
      const key = c.section;
      const at = bySection.get(key);
      if (at !== undefined) {
        sections[at].changes.push(index);
        continue;
      }
      bySection.set(key, sections.length);
      const fromSection = _fromSectionOf(c);
      const isItem = c.what === SpecVersionValueKind.ITEM;
      const nowPath = removed ? _newPath(comparison, key) : key;
      const existedBefore =
        !(isItem && c.kind === SpecVersionChangeKind.ADDED) &&
        fromSection !== null &&
        before.hasValuesUnder(fromSection);
      const existsNow = !(isItem && removed) && after.hasValuesUnder(nowPath);
      sections.push(
        new SpecRoundSection({
          number: sections.length + 1,
          document: name,
          path: key,
          chain,
          start: existedBefore ? fromChunks.chunk(fromSection as string) : null,
          now: existsNow ? toChunks.chunk(nowPath) : null,
          changes: [index],
        }),
      );
    }
  }
  return { documents: pairs.map((p) => p[0]), changes, sections, planningWrites };
}

/** `path` carried through `renamed` (earlier → later) by its longest renamed prefix. */
function _renamed(renamed: ReadonlyMap<string, string>, path: string): string {
  let best: string | null = null;
  for (const old of renamed.keys()) {
    if ((path === old || path.startsWith(`${old}/`)) && (best === null || old.length > best.length)) {
      best = old;
    }
  }
  return best === null ? path : `${renamed.get(best)}${path.substring(best.length)}`;
}

/** The later path of the earlier path `path` ({@link SpecVersionComparison.renamed}). */
function _newPath(comparison: SpecVersionComparison, path: string): string {
  return _renamed(comparison.renamed, path);
}

/** The section of `c` in the earlier version; null when it has none there. */
function _fromSectionOf(c: SpecVersionChange): string | null {
  const from = c.fromPath;
  if (from === null) return null;
  return c.what === SpecVersionValueKind.CONTENT || c.what === SpecVersionValueKind.FORM_FIELD
    ? specChangeSectionOf(from)
    : from;
}

/** The values of `doc` holding a release change mark, in path order. */
function _markedValues(doc: SpecDocument): SpecRemovedMarks[] {
  const out: SpecRemovedMarks[] = [];
  for (const p of Array.from(doc.contentPaths).sort(_cmp)) {
    if (hasReleaseChangeMarks(doc.content(p) as string)) out.push(new SpecRemovedMarks(p, null));
  }
  for (const p of Array.from(doc.formPaths).sort(_cmp)) {
    for (const f of Array.from(doc.formFieldNames(p)).sort(_cmp)) {
      if (hasReleaseChangeMarks(doc.formField(p, f) as string)) {
        out.push(new SpecRemovedMarks(p, f));
      }
    }
  }
  for (const p of Array.from(doc.headlinePaths).sort(_cmp)) {
    if (hasReleaseChangeMarks(doc.headline(p) as string)) {
      out.push(new SpecRemovedMarks(p, K_SPEC_HEADLINE_FIELD));
    }
  }
  out.sort((a, b) => {
    const c = _cmp(a.path, b.path);
    return c !== 0 ? c : _cmp(a.field ?? '', b.field ?? '');
  });
  return out;
}

/** The change items of `text`'s release change marks, in order, each once. */
function _tokens(text: string | null): string[] {
  if (text === null || !text.includes('{#')) return [];
  const out: string[] = [];
  for (const m of reviewMarks(text)) {
    if (!m.releaseChange) continue;
    for (const i of m.changeItems) {
      if (!out.includes(i)) out.push(i);
    }
  }
  return out;
}

/** Whether `c` is a value change (content, a form field, a headline). */
function _isValue(c: SpecVersionChange): boolean {
  return (
    c.what === SpecVersionValueKind.CONTENT ||
    c.what === SpecVersionValueKind.FORM_FIELD ||
    c.what === SpecVersionValueKind.HEADLINE
  );
}

/**
 * A value change of a base-to-release report: its change items are the
 * release change marks still in it and the heading change ids of its
 * section in `holder` (the release, the base for a removal) — the record
 * every round end leaves when it removes the marks; unattributed when it has
 * none.
 */
function _attributeByHeading(c: SpecVersionChange, holder: SpecDocument): [string[], boolean] {
  const items = _tokens(c.newValue);
  for (const i of holder.changes(c.section) ?? []) {
    if (!items.includes(i)) items.push(i);
  }
  return [items, items.length === 0];
}

/** The change items and the attribution of `c` ({@link SpecRoundChange}). */
function _attribute(
  model: SpecModel,
  resolver: SpecSchemaResolver,
  c: SpecVersionChange,
  after: SpecDocument,
  renamed: ReadonlyMap<string, string>,
): [string[], boolean] {
  const ids = (path: string): string[] => [...(after.changes(path) ?? [])];
  const merged = (a: string[], b: string[]): string[] => [
    ...a,
    ...b.filter((x) => !a.includes(x)),
  ];
  switch (c.what) {
    case SpecVersionValueKind.CONTENT:
    case SpecVersionValueKind.FORM_FIELD:
    case SpecVersionValueKind.HEADLINE: {
      const tokens = _tokens(c.newValue);
      const def = c.what === SpecVersionValueKind.CONTENT ? specEmbeddedContentAt(model, c.path) : null;
      const origNew = specRoundOriginalText(c.newValue ?? '');
      const origOld = specRoundOriginalText(c.oldValue ?? '');
      if (def !== null && origNew.length > 0 && origOld.length > 0) {
        const pn = parseEmbeddedYaml(origNew);
        const po = parseEmbeddedYaml(origOld);
        if (pn.ok && po.ok) {
          const all = diffEmbeddedValues(po.value, pn.value, { itemKey: def.itemKey });
          // The dependency update's planning writes are no change of the
          // specification: never unattributed.
          const planning = specPlanningWrites(def, all);
          const rest = all.filter((_, i) => !planning.has(i));
          const heading = ids(c.section);
          const items = merged(tokens, heading);
          if (rest.length === 0) return [items, false];
          const view = embeddedSchemaView(def, resolver);
          let unmarkedProse = false;
          let recordedOnly = false;
          for (const r of rest) {
            if (
              r.kind === SpecVersionChangeKind.CHANGED &&
              typeof r.oldValue === 'string' &&
              typeof r.newValue === 'string' &&
              _isProseAt(view, r.pointer, def.itemKey !== null)
            ) {
              unmarkedProse = true;
            } else {
              recordedOnly = true;
            }
          }
          return [items, unmarkedProse || (recordedOnly && heading.length === 0)];
        }
      }
      return [tokens, origNew !== origOld];
    }
    case SpecVersionValueKind.CODE_SPEC:
    case SpecVersionValueKind.UNITS:
    case SpecVersionValueKind.ITEM_ID: {
      const items = ids(c.section);
      return [items, items.length === 0];
    }
    case SpecVersionValueKind.ITEM: {
      if (c.kind === SpecVersionChangeKind.ADDED) {
        const items = ids(c.path);
        return [items, items.length === 0];
      }
      const list = specListOfItem(c.path);
      const items = list === null ? [] : ids(_renamed(renamed, list));
      return [items, items.length === 0];
    }
    case SpecVersionValueKind.ORDER: {
      let items = ids(c.path);
      for (const i of after.listItems(c.path)) items = merged(items, ids(i));
      return [items, items.length === 0];
    }
  }
  throw new Error(`unknown value kind ${String(c.what)}`);
}

/**
 * Whether the place `pointer` of an embedded value (inside one entry when
 * `keyed`) is prose by its schema ({@link SpecSchemaView.isProse}).
 */
function _isProseAt(view: SpecSchemaView | null, pointer: string, keyed: boolean): boolean {
  let v: SpecSchemaView | null = keyed ? (view?.items ?? null) : view;
  if (pointer.length === 0) return false;
  for (const raw of pointer.substring(1).split('/')) {
    const key = raw.replace(/~1/g, '/').replace(/~0/g, '~');
    v = v === null ? null : v.child(key);
    if (v === null) return false;
  }
  return v?.isProse ?? false;
}

const _HEADING_ID = /<!--\[([^\]]+)\]/;
const _HASHES = /^(#+) /;
const _DIV = /^<div class="heading([0-9]+)"/;

/**
 * The section-id chain of the section `section` of `document` (a document of
 * `model`) as a round report names a changed section
 * ({@link SpecRoundChange.chain}): the ids of the headings of the document's
 * rendition above it and its own, an item without a heading of its own adding
 * its section id. Null when no root of `model` has `section`'s first segment.
 */
export function specSectionChain(
  model: SpecModel,
  document: SpecDocument,
  section: string,
): string | null {
  const refl = new SpecReflection(model);
  const root = refl.rootForSegment(section.split('/')[0]);
  if (root === null) return null;
  const view = document.isEmpty
    ? null
    : new SpecDocumentMarkdown(model, document).exportRootWithMap(root);
  return new _Chunks(view, refl.rootSegment(root)).chain(
    section,
    specListItemSectionId(model, document, section),
  );
}

/** A document's rendition cut into its sections' parts. */
class _Chunks {
  readonly lines: string[];
  private _headingLines: number[] | null = null;

  constructor(
    readonly rendition: SpecMarkdownRendition | null,
    readonly rootSegment: string,
  ) {
    this.lines = rendition === null ? [] : rendition.markdown.split('\n');
  }

  get headingLines(): number[] {
    if (this._headingLines === null) {
      this._headingLines =
        this.rendition === null
          ? []
          : Array.from(this.rendition.headingPaths.keys()).sort((a, b) => a - b);
    }
    return this._headingLines;
  }

  /**
   * The heading line of the heading whose path is the longest prefix of
   * `path` (the first on equal length); 0 when none.
   */
  lineOf(path: string): number {
    const r = this.rendition;
    if (r === null) return 0;
    let best = 0;
    let bestLen = -1;
    for (const l of this.headingLines) {
      const hp = r.headingPaths.get(l) as string;
      if (_Chunks._covers(hp, path) && hp.length > bestLen) {
        best = l;
        bestLen = hp.length;
      }
    }
    return best;
  }

  /**
   * Whether the heading of `heading` holds `path`: the path itself, a path
   * below it, or (a list's heading) one of its items and below.
   */
  private static _covers(heading: string, path: string): boolean {
    if (path === heading || path.startsWith(`${heading}/`)) return true;
    if (!path.startsWith(`${heading}-`)) return false;
    let k = heading.length + 1;
    const start = k;
    while (k < path.length && path.charCodeAt(k) >= 0x30 && path.charCodeAt(k) <= 0x39) k++;
    return k > start && (k === path.length || path.charCodeAt(k) === 0x2f);
  }

  private _level(line: string): number {
    const h = _HASHES.exec(line);
    if (h !== null) return h[1].length;
    const d = _DIV.exec(line);
    return d === null ? 0 : parseInt(d[1], 10);
  }

  /**
   * The section-id chain of `path`: the ids of the headings above its heading
   * and its own; an item without a heading of its own (a row of a table) adds
   * its `sectionId`.
   */
  chain(path: string, sectionId: string | null): string {
    const line = this.lineOf(path);
    if (line === 0) return sectionId ?? this.rootSegment;
    const r = this.rendition as SpecMarkdownRendition;
    const ids: string[] = [];
    let level = this._level(this.lines[line - 1]);
    ids.push(_HEADING_ID.exec(this.lines[line - 1])?.[1] ?? '');
    for (let l = line - 1; l >= 1 && level > 1; l--) {
      if (!r.headingPaths.has(l)) continue;
      const lv = this._level(this.lines[l - 1]);
      if (lv > 0 && lv < level) {
        ids.unshift(_HEADING_ID.exec(this.lines[l - 1])?.[1] ?? '');
        level = lv;
      }
    }
    const own = r.headingPaths.get(line) as string;
    if (own !== path && sectionId !== null) ids.push(sectionId);
    return ids.join(' > ');
  }

  /**
   * The section's own part: its heading line and the lines up to the next
   * heading, trailing blank lines dropped.
   */
  chunk(path: string): string | null {
    const line = this.lineOf(path);
    if (line === 0) return null;
    const next = this.headingLines.find((l) => l > line) ?? 0;
    const end = next === 0 ? this.lines.length : next - 1;
    const part = this.lines.slice(line - 1, end);
    while (part.length > 0 && part[part.length - 1].trim().length === 0) part.pop();
    return part.join('\n');
  }
}

// ---------------------------------------------------------------------------
// The report
// ---------------------------------------------------------------------------

/**
 * A fenced block of `language` around `text`: backticks one longer than the
 * longest run starting any line of `text`, at least three.
 */
function _fenced(language: string, text: string): string {
  let longest = 0;
  for (const line of text.split('\n')) {
    const m = /^`+/.exec(line.trimStart());
    if (m !== null && m[0].length > longest) longest = m[0].length;
  }
  const fence = '`'.repeat(longest + 1 < 3 ? 3 : longest + 1);
  return `${fence}${language}\n${text}\n${fence}`;
}

/** How a change reads in a section's `Changes:` field. */
function _describe(rc: SpecRoundChange): string {
  const c = rc.change;
  let what: string;
  switch (c.what) {
    case SpecVersionValueKind.CONTENT:
      what = 'content';
      break;
    case SpecVersionValueKind.FORM_FIELD:
      what = `form field ${c.field}`;
      break;
    case SpecVersionValueKind.HEADLINE:
      what = 'headline';
      break;
    case SpecVersionValueKind.CODE_SPEC:
      what = 'codeSpec';
      break;
    case SpecVersionValueKind.UNITS:
      what = 'units';
      break;
    case SpecVersionValueKind.ITEM:
      what = `item ${c.sectionId ?? c.path}`;
      break;
    case SpecVersionValueKind.ITEM_ID:
      what = 'section id';
      break;
    default:
      what = 'order';
  }
  const items = rc.changeItems.length === 0 ? '' : ` (${rc.changeItems.join(', ')})`;
  return `${c.kind} ${what}${items}${rc.unattributed ? ', unattributed' : ''}`;
}

function _report(
  release: Record<string, string | null>,
  p: {
    kind?: string;
    base?: string | null;
    round?: string | null;
    step?: string | null;
    fromCommit?: string | null;
    toCommit?: string | null;
    documents: string[];
    changes: SpecRoundChange[];
    sections: SpecRoundSection[];
    planningWrites?: SpecPlanningWrite[];
    data: Record<string, unknown>;
  },
): string {
  const { changes, sections } = p;
  const planningWrites = p.planningWrites ?? [];
  const planning = planningWrites.length > 0;
  const kind = p.kind ?? 'round';
  const round = p.round ?? null;
  const step = p.step ?? null;
  const isRound = kind === 'round';
  const unattributed = changes.filter((c) => c.unattributed).length;
  const b: string[] = [];
  const w = (line = ''): void => {
    b.push(line, '\n');
  };
  w(`<!-- docspec: ${planning ? K_CHANGE_REPORT_PLANNING_DOC_SPEC : K_CHANGE_REPORT_DOC_SPEC} -->`);
  w(
    `# <!--[CHANGE-REPORT]--> Change Report ${isRound ? round : kind}: ` +
      `${release.product ?? ''} ${release.version ?? ''}`,
  );
  w();
  w('## <!--[REPORT]--> Report');
  w();
  w(`Kind: ${kind}`);
  w(`Product: ${release.product ?? ''}`);
  w(`Version: ${release.version ?? ''}`);
  if (!isRound) w(`Base: ${p.base ?? '-'}`);
  if (round !== null) w(`Round: ${round}`);
  if (step !== null) w(`Step: ${step}`);
  if ((p.fromCommit ?? null) !== null) w(`FromCommit: ${p.fromCommit}`);
  if ((p.toCommit ?? null) !== null) w(`ToCommit: ${p.toCommit}`);
  w(`Documents: ${p.documents.length === 0 ? '-' : p.documents.join(', ')}`);
  w(
    `Summary: ${changes.length} change(s) in ${sections.length} section(s), ${unattributed} unattributed` +
      (planning ? `, ${planningWrites.length} planning write(s)` : ''),
  );
  w();
  w('## <!--[SECTIONS]--> Changed Sections');
  w();
  w(
    sections.length === 0
      ? isRound
        ? 'The round changed no section.'
        : 'The release changed no section of its base.'
      : isRound
        ? 'Every section the round changed, as it stood at the round start ' +
          'and as it stands now, with all its markers.'
        : 'Every section the release changed, as it stood in the base and ' +
          'as it stands in the release, with its heading change ids.',
  );
  for (const s of sections) {
    const own = s.changes.map((i) => changes[i]);
    const items: string[] = [];
    for (const c of own) {
      for (const i of c.changeItems) {
        if (!items.includes(i)) items.push(i);
      }
    }
    w();
    w(`### <!--[CS-${s.number}]--> ${s.document}: ${s.chain}`);
    w();
    w(`Document: ${s.document}`);
    w(`Path: ${s.path}`);
    w(`ChangeItems: ${items.length === 0 ? '-' : items.join(', ')}`);
    w(`Unattributed: ${own.filter((c) => c.unattributed).length}`);
    w(`Changes: ${own.map(_describe).join('; ')}`);
    if (s.start !== null) {
      w();
      w(`#### <!--[START-${s.number}]--> ${isRound ? 'At the Round Start' : 'In the Base'}`);
      w();
      w(_fenced('markdown', s.start));
    }
    if (s.now !== null) {
      w();
      w(`#### <!--[NOW-${s.number}]--> ${isRound ? 'Now' : 'In the Release'}`);
      w();
      w(_fenced('markdown', s.now));
    }
  }
  if (planning) {
    w();
    w('## <!--[PLANNING]--> Planning Writes');
    w();
    w(
      "The dependency update's planning writes, apart from the " +
        "specification's changes: never change marks, never unattributed.",
    );
    w();
    for (const pw of planningWrites) {
      const c = pw.change;
      w(
        `- ${pw.document}: ${pw.address ?? c.key} \`${c.pointer}\` ` +
          `${c.kind}: ${jsonText(c.oldValue)} → ${jsonText(c.newValue)}`,
      );
    }
  }
  w();
  w('## <!--[CHANGES]--> Changes');
  w();
  w(embeddedYamlFence(writeEmbeddedYaml(p.data)));
  return b.join('');
}
