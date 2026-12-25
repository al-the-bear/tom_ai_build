/**
 * The impact set of a release's change set (RC-T4,
 * `tom_specs_release_cycles.md` §RCY-PTH-P0): the impact walk's rows with the
 * change analyst's verdicts, turned into the sections a release **writes**
 * and **relies on**, the CodeSpecs areas and IR documents they route to, the
 * tests mapped to them and the code citing them — per change item and in
 * total. A port of `tom_som_dart_runtime/lib/src/release/spec_impact_set.dart`.
 *
 * The verdicts are given **per subtree** (TD-21): a verdict on a path applies
 * to everything below it unless a deeper path overrides it, for the change
 * items it names (all of the file's when it names none). They live in the
 * release folder's `impact/verdicts.yaml` ({@link SpecImpactVerdicts.read});
 * `impact/evaluation.md` is generated from them
 * ({@link impactEvaluationMarkdown}).
 *
 * {@link impactSet} is pure: the walk ({@link SpecImpactRootWalk.fromJson}
 * reads its `--json` output), the verdicts, the area catalogue and — where
 * the release has reached them — the extracts, the back-link index and the
 * test mapping are given to it. Reading and writing files is the caller's
 * (`tomspecs :spec-impact-set`).
 */

import type {
  CodeSpecsArea,
  CodeSpecsAreaCatalog,
  CodeSpecsExtract,
  CodeSpecsExtractEntry,
} from '../spec_codespecs_extract';
import { parseEmbeddedYaml } from '../spec_embedded';
import { SpecImpactRootWalk, SpecImpactRow, SpecImpactRowKind } from '../spec_impact_walk';
import { specMarkdownTableRow } from '../spec_markdown_table';

/** The format of the impact set file. */
export const K_IMPACT_SET_FORMAT = 'impact-set';

/** The impact set file's format version. */
export const K_IMPACT_SET_FORMAT_VERSION = 1;

/** A verdict of the change analyst. */
export const SpecImpactVerdictKind = {
  /** The change items write the section. */
  AFFECTED: 'affected',
  /** The change items read the section without writing it. */
  NEEDED: 'needed',
  /** The change items do not touch the section. */
  UNAFFECTED: 'unaffected',
} as const;

/** A {@link SpecImpactVerdictKind} value. */
export type SpecImpactVerdictKindValue =
  (typeof SpecImpactVerdictKind)[keyof typeof SpecImpactVerdictKind];

/** Why verdicts or a test mapping are not read. */
export const SpecImpactSetRefusalCode = {
  /** The verdicts file does not read as the verdicts shape. */
  VERDICTS_INVALID: 'verdictsInvalid',
  /** The test mapping does not read as its shape. */
  TESTS_MAP_INVALID: 'testsMapInvalid',
} as const;

/** A {@link SpecImpactSetRefusalCode} value. */
export type SpecImpactSetRefusalCodeValue =
  (typeof SpecImpactSetRefusalCode)[keyof typeof SpecImpactSetRefusalCode];

/** Input {@link SpecImpactVerdicts.read} or {@link readImpactTestsMap} does not take. */
export class SpecImpactSetRefusal extends Error {
  /** Why. */
  readonly code: SpecImpactSetRefusalCodeValue;

  constructor(code: SpecImpactSetRefusalCodeValue, message: string) {
    super(message);
    this.name = 'SpecImpactSetRefusal';
    this.code = code;
    Object.setPrototypeOf(this, SpecImpactSetRefusal.prototype);
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { code: this.code, message: this.message };
  }

  toString(): string {
    return `SpecImpactSetRefusal(${this.code}): ${this.message}`;
  }
}

/** One verdict: a path and everything below it, for some change items. */
export class SpecImpactVerdict {
  /** The document path the verdict is given on. */
  readonly path: string;
  /**
   * The verdict as written (`affected`, `needed`, `unaffected`); anything
   * else is the finding `invalidVerdict`.
   */
  readonly verdict: string;
  /** The change items it is given for; null: every change item of the file. */
  readonly changeItems: string[] | null;
  /** Why, in words (carried into `evaluation.md`). */
  readonly reason: string | null;

  constructor(
    path: string,
    verdict: string,
    options: { changeItems?: string[] | null; reason?: string | null } = {},
  ) {
    this.path = path;
    this.verdict = verdict;
    this.changeItems = options.changeItems ?? null;
    this.reason = options.reason ?? null;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    const out: Record<string, unknown> = { path: this.path, verdict: this.verdict };
    if (this.changeItems !== null) out.changeItems = this.changeItems;
    if (this.reason !== null) out.reason = this.reason;
    return out;
  }
}

function _get(m: unknown, key: string): unknown {
  if (m instanceof Map) {
    const v = m.get(key);
    return v === undefined ? null : v;
  }
  if (m !== null && typeof m === 'object' && !Array.isArray(m)) {
    const v = (m as Record<string, unknown>)[key];
    return v === undefined ? null : v;
  }
  return null;
}

function _isMap(v: unknown): boolean {
  return (
    v instanceof Map ||
    (v !== null && typeof v === 'object' && !Array.isArray(v) && Object.getPrototypeOf(v) === Object.prototype)
  );
}

/** The value of the YAML `text`, or the refusal's `why` when it does not parse. */
function _parse(text: string, invalid: (why: string) => never): unknown {
  const parsed = parseEmbeddedYaml(text);
  if (parsed.errors.length > 0) {
    // The parser's message is its own and differs between runtimes; the line
    // is the contract.
    const line = parsed.errors[0][1];
    invalid(`the YAML does not parse${line === null ? '' : ` at line ${line}`}`);
  }
  return parsed.value;
}

/**
 * The change analyst's verdicts (`impact/verdicts.yaml`):
 *
 * ```yaml
 * changeItems: [CHI-ITEM-1, CHI-ITEM-3]   # the change set judged
 * verdicts:
 *   - path: SBP                           # applies to the whole subtree
 *     verdict: unaffected
 *   - path: SBP/requirements/FRE-REQU-LST-2
 *     verdict: affected
 *     changeItems: [CHI-ITEM-3]           # default: every item above
 *     reason: The export gains an audit.
 * ```
 */
export class SpecImpactVerdicts {
  /** The change items judged, in order. */
  readonly changeItems: string[];
  /** The verdicts, in the file's order. */
  readonly verdicts: SpecImpactVerdict[];

  constructor(changeItems: string[], verdicts: SpecImpactVerdict[]) {
    this.changeItems = changeItems;
    this.verdicts = verdicts;
  }

  /**
   * The verdicts of the YAML `text`. Throws a {@link SpecImpactSetRefusal}
   * (`verdictsInvalid`).
   */
  static read(text: string): SpecImpactVerdicts {
    const invalid = (why: string): never => {
      throw new SpecImpactSetRefusal(
        SpecImpactSetRefusalCode.VERDICTS_INVALID,
        `the verdicts do not read: ${why}`,
      );
    };
    const value = _parse(text, invalid);
    if (!_isMap(value)) invalid('the file is no map');
    const strings = (v: unknown, where: string): string[] => {
      if (v === null) return [];
      if (!Array.isArray(v) || v.some((e) => typeof e !== 'string')) {
        invalid(`${where} is no list of strings`);
      }
      return [...(v as string[])];
    };

    const items = strings(_get(value, 'changeItems'), 'changeItems');
    const list = _get(value, 'verdicts');
    if (!Array.isArray(list)) invalid('verdicts is no list');
    const verdicts: SpecImpactVerdict[] = [];
    const entries = list as unknown[];
    for (let i = 0; i < entries.length; i++) {
      const e = entries[i];
      if (!_isMap(e) || typeof _get(e, 'path') !== 'string' || typeof _get(e, 'verdict') !== 'string') {
        invalid(`verdict ${i + 1} has no path or no verdict`);
      }
      const reason = _get(e, 'reason');
      if (reason !== null && typeof reason !== 'string') {
        invalid(`verdict ${i + 1}: reason is no text`);
      }
      verdicts.push(
        new SpecImpactVerdict(_get(e, 'path') as string, _get(e, 'verdict') as string, {
          changeItems:
            _get(e, 'changeItems') === null
              ? null
              : strings(_get(e, 'changeItems'), `verdict ${i + 1}: changeItems`),
          reason: reason as string | null,
        }),
      );
    }
    return new SpecImpactVerdicts(items, verdicts);
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      changeItems: this.changeItems,
      verdicts: this.verdicts.map((v) => v.toJson()),
    };
  }
}

/** One test of the Phase 5 test mapping and the sections it tests. */
export class SpecImpactTestMapping {
  /** The test (its name or file). */
  readonly test: string;
  /** The sections it tests: document paths or section ids. */
  readonly sections: string[];

  constructor(test: string, sections: string[]) {
    this.test = test;
    this.sections = sections;
  }
}

/**
 * The test mapping of the YAML (or JSON) `text`:
 *
 * ```yaml
 * tests:
 *   - test: test/tenant_export_test.dart
 *     sections: [FRE-REQU-1, SBP/requirements/FRE-REQU-LST-1]
 * ```
 *
 * Throws a {@link SpecImpactSetRefusal} (`testsMapInvalid`).
 */
export function readImpactTestsMap(text: string): SpecImpactTestMapping[] {
  const invalid = (why: string): never => {
    throw new SpecImpactSetRefusal(
      SpecImpactSetRefusalCode.TESTS_MAP_INVALID,
      `the test mapping does not read: ${why}`,
    );
  };
  const value = _parse(text, invalid);
  if (!_isMap(value) || !Array.isArray(_get(value, 'tests'))) invalid('it has no tests list');
  const out: SpecImpactTestMapping[] = [];
  for (const e of _get(value, 'tests') as unknown[]) {
    const sections = _get(e, 'sections');
    if (
      !_isMap(e) ||
      typeof _get(e, 'test') !== 'string' ||
      !Array.isArray(sections) ||
      sections.some((s) => typeof s !== 'string')
    ) {
      invalid('a test has no name or no list of sections');
    }
    out.push(new SpecImpactTestMapping(_get(e, 'test') as string, [...(sections as string[])]));
  }
  return out;
}

/** What is wrong with the verdicts against the walk. */
export const SpecImpactFindingCode = {
  /**
   * A section of the walk without a verdict for a change item (the topmost
   * such section is named, not each one below it).
   */
  MISSING_VERDICT: 'missingVerdict',
  /** A verdict on a path the walk does not hold. */
  UNKNOWN_PATH: 'unknownPath',
  /** A verdict that is none of `affected`, `needed`, `unaffected`. */
  INVALID_VERDICT: 'invalidVerdict',
  /** A verdict naming a change item the file does not judge. */
  UNKNOWN_CHANGE_ITEM: 'unknownChangeItem',
  /** Two verdicts on one path for one change item. */
  DUPLICATE_VERDICT: 'duplicateVerdict',
  /** No change item is judged. */
  NO_CHANGE_ITEMS: 'noChangeItems',
} as const;

/** A {@link SpecImpactFindingCode} value. */
export type SpecImpactFindingCodeValue =
  (typeof SpecImpactFindingCode)[keyof typeof SpecImpactFindingCode];

/** One finding of {@link impactSet}: the set is not written while there is one. */
export class SpecImpactFinding {
  /** What. */
  readonly code: SpecImpactFindingCodeValue;
  /** The path it concerns, null for the file as a whole. */
  readonly path: string | null;
  /** The change items it concerns. */
  readonly changeItems: string[];
  /** What is wrong, in words. */
  readonly message: string;

  constructor(
    code: SpecImpactFindingCodeValue,
    path: string | null,
    changeItems: string[],
    message: string,
  ) {
    this.code = code;
    this.path = path;
    this.changeItems = changeItems;
    this.message = message;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      code: this.code,
      path: this.path,
      changeItems: this.changeItems,
      message: this.message,
    };
  }
}

/** What {@link impactSet} answers. */
export class SpecImpactSet {
  /** The findings; the set is written only without any. */
  readonly findings: SpecImpactFinding[];
  /**
   * The impact set (the file's value); null with findings. Its
   * `byChangeItem` is a `Map` (keyed by change item, in order); every other
   * object is a plain object.
   */
  readonly data: Record<string, unknown> | null;

  constructor(findings: SpecImpactFinding[], data: Record<string, unknown> | null) {
    this.findings = findings;
    this.data = data;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      findings: this.findings.map((f) => f.toJson()),
      set: this.data,
    };
  }
}

/**
 * Whether the path `section` holds `path`: the path itself, a path below it,
 * or (a list) one of its items and below.
 */
function _covers(section: string, path: string): boolean {
  if (path === section || path.startsWith(`${section}/`)) return true;
  if (!path.startsWith(`${section}-`)) return false;
  let k = section.length + 1;
  const start = k;
  while (k < path.length && path.charCodeAt(k) >= 0x30 && path.charCodeAt(k) <= 0x39) {
    k++;
  }
  return k > start && (k === path.length || path.charCodeAt(k) === 0x2f);
}

/**
 * The IR document of `area`: `<CE-CODE>_<canonical id in snake case>.ir.yaml`
 * (`CE-DB_data_access.ir.yaml`).
 */
export function codeSpecsIrDocument(area: CodeSpecsArea): string {
  const snake = area.canonicalId.replace(/([a-z0-9])([A-Z])/g, '$1_$2').toLowerCase();
  return `${area.code}_${snake}.ir.yaml`;
}

class _Row {
  readonly verdicts = new Map<string, SpecImpactVerdictKindValue>();

  constructor(
    readonly row: SpecImpactRow,
    readonly root: string,
  ) {}

  get ownId(): string {
    const parts = this.row.chain.split(' > ');
    return parts[parts.length - 1];
  }

  get identified(): boolean {
    return this.row.kind === SpecImpactRowKind.ITEM || this.row.kind === SpecImpactRowKind.ROOT;
  }

  itemsWith(kind: SpecImpactVerdictKindValue, order: string[]): string[] {
    return order.filter((i) => this.verdicts.get(i) === kind);
  }
}

/** The inputs of {@link impactSet}. */
export interface ImpactSetOptions {
  /** The impact walk ({@link SpecImpactRootWalk.fromJson} reads it back). */
  walk: SpecImpactRootWalk[];
  /** The change analyst's verdicts. */
  verdicts: SpecImpactVerdicts;
  /** The CodeSpecs area catalogue. */
  catalog: CodeSpecsAreaCatalog;
  /** The CodeSpecs extracts, once the release has them. */
  extracts?: CodeSpecsExtract[] | null;
  /** The back-link index (`codespecs-backlinks`), a `Map` or a plain object. */
  backlinks?: Map<string, unknown> | Record<string, unknown> | null;
  /** The Phase 5 test mapping ({@link readImpactTestsMap}). */
  tests?: SpecImpactTestMapping[] | null;
  /** The product, written into the set. */
  product?: string | null;
  /** The version, written into the set. */
  version?: string | null;
}

type _Valid = [SpecImpactVerdict, SpecImpactVerdictKindValue, string[]];

/**
 * The impact set of `walk` under `verdicts`:
 *
 * 1. the verdicts are checked against the walk (`unknownPath`,
 *    `invalidVerdict`, `unknownChangeItem`, `duplicateVerdict`,
 *    `noChangeItems`), and every row gets, per change item, the verdict of
 *    the deepest verdict path above it (a verdict on a list covers its
 *    items); a row without one is `missingVerdict` (the topmost such row);
 *    with any finding nothing else is answered;
 * 2. **written**: the rows some change item gives `affected`; **relied on**:
 *    the rows some gives `needed` and none `affected`; each row with its
 *    change items (`unaffected` rows are left out);
 * 3. **areas**: the CodeSpecs areas of `catalog` the rows route to — a row
 *    routed `feedsCode` by its parts, and, with `extracts`, each extract entry
 *    by the deepest row above its value — with their IR documents;
 * 4. **tests**: the mapped tests (`tests`) whose sections name a row (its
 *    path, a path above it, or the section id of an item or root row);
 * 5. **code**: the declarations of the back-link index (`backlinks`,
 *    `codespecs-backlinks`) citing a row: a token naming an extract entry of
 *    the row (with `extracts`) or the section id of an item or root row;
 * 6. per change item the same, as paths, area codes, tests and code places;
 * 7. the size measure (`measure`): the subtrees written — one per `affected`
 *    verdict —, the sections and documents written, and the new documents
 *    (written, but absent from the project).
 *
 * Without extracts the areas come from the routing alone; without a test
 * mapping or a back-link index tests and code are empty; each absence is
 * noted in `notes`.
 */
export function impactSet(options: ImpactSetOptions): SpecImpactSet {
  const { walk, verdicts, catalog } = options;
  const extracts = options.extracts ?? null;
  const backlinks = options.backlinks ?? null;
  const tests = options.tests ?? null;
  const findings: SpecImpactFinding[] = [];
  const rows: _Row[] = [];
  for (const w of walk) for (const r of w.rows) rows.push(new _Row(r, w.sectionId));
  const paths = new Set(rows.map((r) => r.row.path));

  // 1. The verdicts.
  const items = [...verdicts.changeItems];
  if (items.length === 0) {
    for (const v of verdicts.verdicts) {
      for (const i of v.changeItems ?? []) {
        if (!items.includes(i)) items.push(i);
      }
    }
  }
  if (items.length === 0) {
    findings.push(
      new SpecImpactFinding(
        SpecImpactFindingCode.NO_CHANGE_ITEMS,
        null,
        [],
        'the verdicts judge no change item',
      ),
    );
  }
  const kinds = Object.values(SpecImpactVerdictKind) as string[];
  const valid: _Valid[] = [];
  const seen = new Map<string, Set<string>>();
  for (const v of verdicts.verdicts) {
    const kind = kinds.includes(v.verdict) ? (v.verdict as SpecImpactVerdictKindValue) : null;
    const its = v.changeItems ?? items;
    let ok = true;
    if (!paths.has(v.path)) {
      findings.push(
        new SpecImpactFinding(
          SpecImpactFindingCode.UNKNOWN_PATH,
          v.path,
          its,
          `the walk holds no section ${v.path}`,
        ),
      );
      ok = false;
    }
    if (kind === null) {
      findings.push(
        new SpecImpactFinding(
          SpecImpactFindingCode.INVALID_VERDICT,
          v.path,
          its,
          `"${v.verdict}" is none of affected, needed, unaffected`,
        ),
      );
      ok = false;
    }
    const unknown = its.filter((i) => !items.includes(i));
    if (unknown.length > 0) {
      findings.push(
        new SpecImpactFinding(
          SpecImpactFindingCode.UNKNOWN_CHANGE_ITEM,
          v.path,
          unknown,
          `the verdict on ${v.path} names ${unknown.join(', ')}, which the ` +
            'file does not judge',
        ),
      );
      ok = false;
    }
    let before = seen.get(v.path);
    if (before === undefined) {
      before = new Set<string>();
      seen.set(v.path, before);
    }
    const twice = its.filter((i) => before.has(i));
    for (const i of its) before.add(i);
    if (twice.length > 0) {
      findings.push(
        new SpecImpactFinding(
          SpecImpactFindingCode.DUPLICATE_VERDICT,
          v.path,
          twice,
          `${v.path} has two verdicts for ${twice.join(', ')}`,
        ),
      );
      ok = false;
    }
    if (ok) valid.push([v, kind as SpecImpactVerdictKindValue, its]);
  }

  const missing: string[] = [];
  for (const r of rows) {
    const lacking: string[] = [];
    for (const i of items) {
      let best: _Valid | null = null;
      for (const e of valid) {
        if (!e[2].includes(i) || !_covers(e[0].path, r.row.path)) continue;
        if (best === null || e[0].path.length > best[0].path.length) best = e;
      }
      if (best === null) {
        lacking.push(i);
      } else {
        r.verdicts.set(i, best[1]);
      }
    }
    if (lacking.length === 0 || missing.some((m) => _covers(m, r.row.path))) continue;
    missing.push(r.row.path);
    findings.push(
      new SpecImpactFinding(
        SpecImpactFindingCode.MISSING_VERDICT,
        r.row.path,
        lacking,
        `${r.row.path} and the sections below it have no verdict for ` + `${lacking.join(', ')}`,
      ),
    );
  }
  if (findings.length > 0) return new SpecImpactSet(findings, null);

  // 2. Written and relied on.
  const A = SpecImpactVerdictKind.AFFECTED;
  const N = SpecImpactVerdictKind.NEEDED;
  const written = rows.filter((r) => r.itemsWith(A, items).length > 0);
  const relied = rows.filter(
    (r) => r.itemsWith(A, items).length === 0 && r.itemsWith(N, items).length > 0,
  );
  const scoped = new Map<string, _Row>();
  for (const r of [...written, ...relied]) scoped.set(r.row.path, r);
  const rowItems = (r: _Row): string[] => {
    const w = r.itemsWith(A, items);
    return w.length > 0 ? w : r.itemsWith(N, items);
  };
  const rowJson = (r: _Row): Record<string, unknown> => ({
    path: r.row.path,
    root: r.root,
    chain: r.row.chain,
    kind: r.row.kind,
    routing: r.row.routing,
    routingValues: r.row.routingValues,
    changeItems: rowItems(r),
  });

  // The deepest row at or above `path` (the section a value sits in): the
  // path, then each shorter one, looked up.
  const byPath = new Map<string, _Row>();
  for (const r of rows) byPath.set(r.row.path, r);
  const sectionOf = (path: string): _Row | null => {
    let p = path;
    for (;;) {
      const r = byPath.get(p);
      if (r !== undefined) return r;
      const slash = p.lastIndexOf('/');
      if (slash <= 0) return null;
      p = p.substring(0, slash);
    }
  };

  // 3. Areas.
  const areaRows = new Map<string, _Row[]>();
  const areaHit = (code: string, r: _Row): void => {
    let list = areaRows.get(code);
    if (list === undefined) {
      list = [];
      areaRows.set(code, list);
    }
    if (!list.includes(r)) list.push(r);
  };
  for (const r of scoped.values()) {
    if (r.row.routing !== 'feedsCode') continue;
    for (const part of r.row.routingValues) {
      for (const a of catalog.areas) {
        if (a.part === part) areaHit(a.code, r);
      }
    }
  }
  const entryRows = new Map<CodeSpecsExtractEntry, _Row>();
  for (const x of extracts ?? []) {
    for (const e of x.entries) {
      const r = sectionOf(e.path);
      if (r === null) continue;
      entryRows.set(e, r);
      if (scoped.has(r.row.path)) areaHit(x.area.code, r);
    }
  }

  const pathsOf = (hit: _Row[], among: _Row[]): string[] =>
    among.filter((r) => hit.includes(r)).map((r) => r.row.path);
  const itemsOf = (hit: _Row[]): string[] =>
    items.filter((i) => hit.some((r) => rowItems(r).includes(i)));

  const areas: Record<string, unknown>[] = [];
  for (const a of catalog.areas) {
    const hit = areaRows.get(a.code);
    if (hit === undefined) continue;
    areas.push({
      area: a.code,
      part: a.part,
      ir: `irspecs/${codeSpecsIrDocument(a)}`,
      written: pathsOf(hit, written),
      reliedOn: pathsOf(hit, relied),
      changeItems: itemsOf(hit),
    });
  }

  // 4. Tests.
  const testList: Record<string, unknown>[] = [];
  const testRows = new Map<string, _Row[]>();
  for (const t of tests ?? []) {
    const hit = Array.from(scoped.values()).filter((r) =>
      t.sections.some((s) => _covers(s, r.row.path) || (r.identified && r.ownId === s)),
    );
    if (hit.length === 0) continue;
    testRows.set(t.test, hit);
    testList.push({
      test: t.test,
      written: pathsOf(hit, written),
      reliedOn: pathsOf(hit, relied),
      changeItems: itemsOf(hit),
    });
  }

  // 5. Code.
  const codeList: Record<string, unknown>[] = [];
  const codeRows = new Map<string, _Row[]>();
  const declarations = _get(backlinks, 'declarations');
  for (const d of Array.isArray(declarations) ? declarations : []) {
    const rawTokens = _get(d, 'tokens');
    const tokens = (Array.isArray(rawTokens) ? rawTokens : []).map((t) => `${t}`);
    const hit: _Row[] = [];
    for (const [e, r] of entryRows) {
      if (!scoped.has(r.row.path) || hit.includes(r)) continue;
      if (tokens.includes(e.sectionId) || (e.instanceId !== null && tokens.includes(e.instanceId))) {
        hit.push(r);
      }
    }
    for (const r of scoped.values()) {
      if (r.identified && tokens.includes(r.ownId) && !hit.includes(r)) hit.push(r);
    }
    if (hit.length === 0) continue;
    const place = `${_get(d, 'file')}:${_get(d, 'line')}`;
    codeRows.set(place, hit);
    codeList.push({
      locus: _get(d, 'locus'),
      package: _get(d, 'package'),
      name: _get(d, 'name'),
      file: _get(d, 'file'),
      line: _get(d, 'line'),
      written: pathsOf(hit, written),
      reliedOn: pathsOf(hit, relied),
      changeItems: itemsOf(hit),
    });
  }

  // 6. Per change item.
  const byItem = new Map<string, unknown>();
  for (const i of items) {
    const has = (r: _Row, k: SpecImpactVerdictKindValue): boolean => r.verdicts.get(i) === k;
    const touches = (hit: _Row[]): boolean => hit.some((r) => has(r, A) || has(r, N));
    byItem.set(i, {
      written: rows.filter((r) => has(r, A)).map((r) => r.row.path),
      reliedOn: rows.filter((r) => has(r, N)).map((r) => r.row.path),
      areas: catalog.areas
        .filter((a) => {
          const hit = areaRows.get(a.code);
          return hit !== undefined && touches(hit);
        })
        .map((a) => a.code),
      tests: Array.from(testRows.entries())
        .filter(([, value]) => touches(value))
        .map(([key]) => key),
      code: Array.from(codeRows.entries())
        .filter(([, value]) => touches(value))
        .map(([key]) => key),
    });
  }

  // 7. The size measure: the subtrees written (each `affected` verdict is
  // one: the analyst sets a verdict on the item a change writes — a
  // requirement, an entity, an operation —, not on each of its fields), the
  // sections and documents written, and the documents written that the
  // project does not have yet.
  const subtrees: string[] = [];
  for (const [v, kind] of valid) {
    if (kind === A && !subtrees.includes(v.path)) subtrees.push(v.path);
  }
  const absent = new Set(walk.filter((w) => !w.present).map((w) => w.sectionId));
  const documents: string[] = [];
  for (const r of written) {
    if (!documents.includes(r.root)) documents.push(r.root);
  }

  const notes: string[] = [];
  if (extracts === null) {
    notes.push("no CodeSpecs extracts: the areas come from the walk's routing only");
  }
  if (tests === null) notes.push('no test mapping: the tests are left empty');
  if (backlinks === null) notes.push('no back-link index: the code is left empty');

  return new SpecImpactSet([], {
    format: K_IMPACT_SET_FORMAT,
    formatVersion: K_IMPACT_SET_FORMAT_VERSION,
    product: options.product ?? null,
    version: options.version ?? null,
    changeItems: items,
    written: written.map(rowJson),
    reliedOn: relied.map(rowJson),
    areas,
    tests: testList,
    code: codeList,
    byChangeItem: byItem,
    measure: {
      subtrees: subtrees.length,
      subtreePaths: subtrees,
      sections: written.length,
      documents,
      newDocuments: documents.filter((d) => absent.has(d)),
    },
    notes,
  });
}

/**
 * `impact/evaluation.md`, generated from the verdicts and the set `set`
 * computed from them: the verdicts with their reasons, then per change item
 * what it writes and relies on and the size measure, and the findings when
 * there are any.
 */
export function impactEvaluationMarkdown(
  verdicts: SpecImpactVerdicts,
  set: SpecImpactSet,
  options: { product?: string | null; version?: string | null } = {},
): string {
  const product = options.product ?? null;
  const version = options.version ?? null;
  const cell = (s: string): string => s.replace(/\|/g, '\\|').replace(/\n/g, ' ');
  const b: string[] = [];
  const w = (line = ''): void => {
    b.push(line, '\n');
  };
  w('# Impact Evaluation');
  w();
  w('Generated from `impact/verdicts.yaml`; edit the verdicts, not this part. The evaluation of record follows it.');
  w();
  if (product !== null || version !== null) {
    w(`Release: ${product ?? ''} ${version ?? ''}`.trimEnd());
  }
  const data = set.data;
  const items = data === null ? verdicts.changeItems : (_get(data, 'changeItems') as string[]);
  w(`Change items: ${items.length === 0 ? '-' : items.join(', ')}`);
  w();
  w('## Verdicts');
  w();
  w('| Path | Verdict | Change items | Reason |');
  w('| --- | --- | --- | --- |');
  for (const v of verdicts.verdicts) {
    w(
      specMarkdownTableRow([
        `\`${cell(v.path)}\``,
        cell(v.verdict),
        (v.changeItems ?? items).join(', '),
        cell(v.reason ?? ''),
      ]),
    );
  }
  if (data === null) {
    w();
    w('## Findings');
    w();
    w('The impact set is not written until these are resolved.');
    w();
    for (const f of set.findings) w(`- \`${f.code}\`: ${f.message}`);
    return b.join('');
  }
  const byItem = _get(data, 'byChangeItem');
  w();
  w('## Per Change Item');
  for (const i of items) {
    const e = _get(byItem, i);
    const n = (k: string): number => (_get(e, k) as unknown[]).length;
    const list = (k: string): string => {
      const l = _get(e, k) as string[];
      return l.length === 0 ? '-' : l.join(', ');
    };
    w();
    w(`### ${i}`);
    w();
    w(`- Written: ${n('written')} section(s)`);
    w(`- Relied on: ${n('reliedOn')} section(s)`);
    w(`- CodeSpecs areas: ${list('areas')}`);
    w(`- Tests: ${list('tests')}`);
    w(`- Code: ${list('code')}`);
  }
  const measure = _get(data, 'measure');
  const names = (k: string): string => {
    const l = _get(measure, k) as string[];
    return l.length === 0 ? 'none' : l.join(', ');
  };
  w();
  w('## Size Measure');
  w();
  w(`- Subtrees written: ${_get(measure, 'subtrees')} (the \`affected\` verdicts)`);
  w(`- Sections written: ${_get(measure, 'sections')}`);
  w(`- Documents written: ${names('documents')}`);
  w(`- New documents: ${names('newDocuments')}`);
  const notes = _get(data, 'notes') as string[];
  if (notes.length > 0) {
    w();
    w('## Notes');
    w();
    for (const note of notes) w(`- ${note}`);
  }
  return b.join('');
}
