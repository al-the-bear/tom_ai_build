/**
 * A release's change report (BP-9, `tom_specs_release_cycles.md`
 * §RCY-MRK-REP): the round reports of the release in order, the
 * base-to-release report, the check that every change from the base is
 * covered by some round report, and the index naming the files — a port of
 * `tom_som_dart_runtime/lib/src/release/spec_release_report.dart`.
 *
 * {@link releaseReport} is pure: the round reports (as texts, in the order
 * the caller found them), the base's and the release's documents and what
 * part two — the generated artefacts, which need git — covers are given to
 * it. Finding and ordering the reports, reading the base, writing the folder
 * and part two itself are the caller's (`tomspecs :spec-release-report`).
 */

import { SpecDocument } from '../spec_document';
import { SpecSchemaResolver } from '../spec_json_schema';
import { SpecModel } from '../spec_model';
import { SpecDiff, specDiff } from './spec_diff';
import {
  K_CHANGE_REPORT_PLANNING_DOC_SPEC,
  SpecRoundChange,
  SpecRoundEnd,
  baseToReleaseReport,
} from './spec_round_end';
import {
  SpecChangeReport,
  SpecSectionHistoryRefusal,
  SpecSectionHistoryRefusalCode,
} from './spec_section_history';

/**
 * The DocSpecs schema of a release report's index: `change-report/1.1`,
 * which adds the release's index (`Kind: release`) to `change-report/1.0`.
 */
export const K_RELEASE_REPORT_INDEX_DOC_SPEC = 'change-report/1.1';

/**
 * Whether `path` lies in the release document's own facts (`PRM/release`), which the release tools write
 * (`:spec-release-create`, the release's status at R4) and no round covers.
 */
function _isReleaseFact(path: string): boolean {
  return path === 'PRM/release' || path.startsWith('PRM/release/');
}

/** One change from the base that no round report covers (`escapedChange`). */
export class SpecEscapedChange {
  constructor(
    /** The change, as the base-to-release report lists it. */
    readonly change: SpecRoundChange,
  ) {}

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    const c = this.change.change;
    return {
      code: 'escapedChange',
      document: this.change.document,
      path: c.path,
      field: c.field,
      kind: c.kind,
      what: c.what,
      message:
        `the ${c.kind} ${c.what} at ${c.path}` +
        `${c.field === null ? '' : ` (${c.field})`} ` +
        `in ${this.change.document} is in no round report`,
    };
  }
}

/**
 * One part of the generated artefacts (part two) as the caller rendered it:
 * `extracts`, `ir`, `code`, `tests`.
 */
export class SpecReleaseArtefactPart {
  constructor(
    /** Which part. */
    readonly part: string,
    /** Whether its folder was given; a part not given is listed as such. */
    readonly given: boolean,
    /** One line on what it holds (files, changes), or why it was not given. */
    readonly summary: string,
  ) {}

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { part: this.part, given: this.given, summary: this.summary };
  }
}

/** What {@link releaseReport} answers. */
export class SpecReleaseReport {
  /**
   * The round reports, in order, as `[file name, text]`: the file
   * `rounds/<nn>_<round>.change-report.md`, the text as the round wrote it.
   */
  readonly rounds: ReadonlyArray<readonly [string, string]>;
  /** The base-to-release report. */
  readonly baseToRelease: SpecRoundEnd;
  /** The semantic diff from the base to the release (its counts go into the index). */
  readonly diff: SpecDiff;
  /**
   * The changes from the base that no round report covers; empty for an
   * initial development, whose documents were written before any round.
   */
  readonly escaped: readonly SpecEscapedChange[];
  /** Whether the completeness check ran (not in an initial development). */
  readonly checked: boolean;
  /** Part two's coverage, as given. */
  readonly artefacts: readonly SpecReleaseArtefactPart[];
  /** The index (`index.md`, DocSpecs `change-report/1.1`, `Kind: release`). */
  readonly index: string;
  /** The documents the report does not cover, as given (a rendition without its YAML of record), in order. */
  readonly notCovered: readonly string[];

  constructor(init: {
    rounds: Array<[string, string]>;
    baseToRelease: SpecRoundEnd;
    diff: SpecDiff;
    escaped: SpecEscapedChange[];
    checked: boolean;
    artefacts: readonly SpecReleaseArtefactPart[];
    index: string;
    notCovered?: readonly string[];
  }) {
    this.rounds = init.rounds;
    this.baseToRelease = init.baseToRelease;
    this.diff = init.diff;
    this.escaped = init.escaped;
    this.checked = init.checked;
    this.artefacts = init.artefacts;
    this.index = init.index;
    this.notCovered = init.notCovered ?? [];
  }

  /** The canonical JSON form (without the texts). */
  toJson(): Record<string, unknown> {
    const b2r = this.baseToRelease;
    return {
      release: { ...b2r.release },
      rounds: this.rounds.map(([f]) => f),
      baseToRelease: {
        changes: b2r.changes.length,
        sections: b2r.sections.length,
        unattributed: b2r.unattributedCount,
        ...(b2r.planningWrites.length > 0 ? { planningWrites: b2r.planningWrites.length } : {}),
      },
      diff: this.diff.counts,
      completeness: {
        checked: this.checked,
        escaped: this.escaped.map((e) => e.toJson()),
      },
      artefacts: this.artefacts.map((a) => a.toJson()),
      ...(this.notCovered.length > 0 ? { notCovered: [...this.notCovered] } : {}),
    };
  }
}

/** What {@link releaseReport} takes besides the model. */
export interface ReleaseReportOptions {
  /** The round reports as `[name, text]`, in the order the caller found them. */
  rounds: ReadonlyArray<readonly [string, string]>;
  /** The base release's documents by file name; null for an initial development. */
  base: ReadonlyMap<string, SpecDocument> | null;
  /** The release's documents by file name. */
  release: ReadonlyMap<string, SpecDocument>;
  /** The release's product. */
  product: string;
  /** The release's version. */
  version: string;
  /** The release's kind, or null. */
  kind?: string | null;
  /** The base release's version, or null. */
  baseVersion?: string | null;
  /** Part two's coverage. Default none. */
  artefacts?: readonly SpecReleaseArtefactPart[];
  /** Where the schemas are found (default: the bundled copies). */
  schemas?: SpecSchemaResolver | null;
  /**
   * The documents the caller found and could not read (a rendition without
   * its YAML of record): the index's summary names them. Default none.
   */
  notCovered?: readonly string[];
}

/**
 * The change report of a release:
 *
 * 1. the round reports `rounds` (`[name, text]`, in the order the caller
 *    found them — by their end commits), each read as a change report
 *    ({@link SpecChangeReport.read}, `reportInvalid`; a report of another
 *    kind `notRound`), named `rounds/<nn>_<round>.change-report.md` from `01`;
 * 2. the base-to-release report ({@link baseToReleaseReport}) from `base` to
 *    `release`; `base` null is an initial development, compared against
 *    nothing;
 * 3. the completeness check: every change of the base-to-release report is
 *    covered by a change of some round report of the same document, path
 *    (the round's path or the path it came from) and field; one that is not
 *    is an {@link SpecEscapedChange}. An initial development is not checked:
 *    its documents were written before its first round;
 * 4. the index: the release, its base, the files in order, the completeness
 *    result and part two's coverage (`artefacts`).
 *
 * `product`, `version`, `kind` and `baseVersion` name the release (its
 * `PRM`). Throws a {@link SpecSectionHistoryRefusal} for a round report and a
 * {@link SpecRoundEndRefusal} for documents that do not form a set.
 */
export function releaseReport(model: SpecModel, options: ReleaseReportOptions): SpecReleaseReport {
  const { product, version } = options;
  const kind = options.kind ?? null;
  const baseVersion = options.baseVersion ?? null;
  const artefacts = options.artefacts ?? [];
  const notCovered = [...(options.notCovered ?? [])];
  const schemas = options.schemas ?? null;

  // 1. The round reports.
  const read: SpecChangeReport[] = [];
  const files: Array<[string, string]> = [];
  for (const [name, text] of options.rounds) {
    const r = SpecChangeReport.read(text, name, { schemas });
    if (r.kind !== 'round') {
      throw new SpecSectionHistoryRefusal(
        SpecSectionHistoryRefusalCode.NOT_ROUND,
        `${name} is a ${r.kind} report, not a round report`,
        { concerns: name },
      );
    }
    read.push(r);
    const n = String(read.length).padStart(2, '0');
    files.push([`rounds/${n}_${r.round}.change-report.md`, text]);
  }

  // 2. Base to release.
  const initial = options.base === null;
  const empty = new Map<string, SpecDocument>();
  const written = baseToReleaseReport(model, {
    base: options.base ?? empty,
    release: options.release,
    product,
    version,
    kind,
    baseVersion,
    schemas,
  });
  // The files the report writes carry one stamp: the index's version, 1.2
  // when the base-to-release report lists planning writes (every earlier
  // version's document is valid under the later one).
  const stamp =
    written.planningWrites.length === 0 ? K_RELEASE_REPORT_INDEX_DOC_SPEC : K_CHANGE_REPORT_PLANNING_DOC_SPEC;
  const b2r = _stamped(written, stamp);
  const diff = specDiff(model, {
    from: options.base ?? empty,
    to: options.release,
    fromLabel: baseVersion ?? '(empty)',
    toLabel: version,
    schemas,
  });

  // 3. Completeness.
  const escaped: SpecEscapedChange[] = [];
  if (!initial) {
    // A change is matched by its path (or the path it came from), and by its
    // section's section-id chain: an item a later round moved within its
    // list keeps its id, so its change in an earlier round still covers it.
    const covered = new Set<string>();
    for (const r of read) {
      for (const c of r.changes) {
        for (const p of new Set([c.get('path'), c.get('fromPath')])) {
          if (typeof p === 'string') {
            covered.add(`${_s(c.get('document'))}\u0000${p}\u0000${_s(c.get('field'))}`);
          }
        }
        const byId = _idKey(c.get('document'), c.get('chain'), c.get('section'), c.get('path'), c.get('field'));
        if (byId !== null) covered.add(byId);
      }
    }
    for (const c of b2r.changes) {
      // The release document's own facts (version, base, kind, status) are
      // written by the release tools, never in a round.
      if (_isReleaseFact(c.change.path)) continue;
      const paths = [c.change.path];
      if (c.change.fromPath !== null) paths.push(c.change.fromPath);
      const byId = _idKey(c.document, c.chain, c.change.section, c.change.path, c.change.field);
      const hit =
        paths.some((p) => covered.has(`${c.document}\u0000${p}\u0000${_s(c.change.field)}`)) ||
        (byId !== null && covered.has(byId));
      if (!hit) escaped.push(new SpecEscapedChange(c));
    }
  }

  // 4. The index.
  const b: string[] = [];
  const w = (line = ''): void => {
    b.push(line, '\n');
  };
  w(`<!-- docspec: ${stamp} -->`);
  w(`# <!--[CHANGE-REPORT]--> Change Report release: ${product} ${version}`);
  w();
  w('## <!--[REPORT]--> Report');
  w();
  w('Kind: release');
  w(`Product: ${product}`);
  w(`Version: ${version}`);
  w(`Base: ${baseVersion ?? (initial ? '-' : '?')}`);
  w(`Documents: ${b2r.documents.length === 0 ? '-' : b2r.documents.join(', ')}`);
  w(
    `Summary: ${files.length} round report(s), ${b2r.changes.length} ` +
      `change(s) from the base in ${b2r.sections.length} section(s), ` +
      `${initial ? 'not checked (initial development)' : `${escaped.length} escaped`}` +
      `${notCovered.length === 0 ? '' : `; not covered, no YAML of record: ${notCovered.join(', ')}`}`,
  );
  w();
  w('## <!--[FILES]--> Files');
  w();
  w('The files of the report, in order.');
  w();
  for (let k = 0; k < read.length; k++) {
    const r = read[k];
    w(
      `- [${files[k][0]}](${files[k][0]}): ${r.round}` +
        `${r.step === null ? '' : `, step ${r.step}`}, ${r.fromCommit} → ` +
        `${r.toCommit}, ${r.changes.length} change(s)` +
        _planning(r.planningWrites.length),
    );
  }
  const counts = diff.counts;
  w(
    '- [base-to-release.change-report.md](base-to-release.change-report.md):' +
      ` ${baseVersion ?? 'nothing'} → ${version}, ${b2r.changes.length} ` +
      `change(s) (${counts.added} added, ${counts.removed} removed, ` +
      `${counts.moved} moved, ${counts.changed} changed)` +
      _planning(b2r.planningWrites.length),
  );
  w('- [generated-artefacts.md](generated-artefacts.md): the generated artefacts');
  w();
  w('## <!--[COMPLETENESS]--> Completeness');
  w();
  if (initial) {
    w(
      'Not checked: an initial development has no base, and its documents ' +
        'were written before its first round.',
    );
  } else if (escaped.length === 0) {
    w(
      'Every change from the base is covered by a round report ' +
        `(${b2r.changes.length} change(s)).`,
    );
  } else {
    w(
      `${escaped.length} of ${b2r.changes.length} change(s) from the base ` +
        'are in no round report (escapedChange):',
    );
    w();
    for (const e of escaped) w(`- ${e.toJson().message as string}`);
  }
  w();
  w('## <!--[ARTEFACTS]--> Generated Artefacts');
  w();
  if (artefacts.length === 0) {
    w('No part of the generated artefacts was given.');
  } else {
    w('What `generated-artefacts.md` covers:');
    w();
    for (const a of artefacts) {
      w(`- ${a.part}: ${a.given ? a.summary : `not given — ${a.summary}`}`);
    }
  }

  return new SpecReleaseReport({
    rounds: files,
    baseToRelease: b2r,
    diff,
    escaped,
    checked: !initial,
    artefacts,
    index: b.join(''),
    notCovered,
  });
}

/** A value as Dart's string interpolation writes it (`null` for null). */
function _s(v: unknown): string {
  return v === null || v === undefined ? 'null' : String(v);
}

/** The planning writes of a report in the index's file list: nothing when it lists none. */
function _planning(n: number): string {
  return n === 0 ? '' : `, ${n} planning write(s)`;
}

/**
 * The section-id key of a change: its document, its section's section-id
 * chain, its path below the section and its field; null when the change names
 * no chain or its path is not below its section.
 */
function _idKey(document: unknown, chain: unknown, section: unknown, path: unknown, field: unknown): string | null {
  if (typeof chain !== 'string' || chain.length === 0) return null;
  if (typeof section !== 'string' || typeof path !== 'string') return null;
  if (path !== section && !path.startsWith(`${section}/`)) return null;
  return `${_s(document)}\u0001${chain}\u0001${path.substring(section.length)}\u0001${_s(field)}`;
}

/** `r` with its report declaring `docSpec` (`change-report/<version>`). */
function _stamped(r: SpecRoundEnd, docSpec: string): SpecRoundEnd {
  return new SpecRoundEnd({
    release: { ...r.release },
    round: r.round,
    step: r.step,
    fromCommit: r.fromCommit,
    toCommit: r.toCommit,
    documents: [...r.documents],
    changes: [...r.changes],
    sections: [...r.sections],
    planningWrites: [...r.planningWrites],
    data: { ...r.data },
    report: r.report.replace(/^<!-- docspec: change-report\/[0-9.]+ -->/, `<!-- docspec: ${docSpec} -->`),
    cleaned: new Map(r.cleaned),
    removed: new Map([...r.removed].map(([k, v]) => [k, [...v]])),
  });
}
