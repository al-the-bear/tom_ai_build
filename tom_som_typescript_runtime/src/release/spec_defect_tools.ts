/**
 * The document side of the defect tools (`tom_specs_release_cycles.md`
 * §RCY-DEF-CLA, §RCY-DEF-RED); the port of the Dart runtime's
 * `spec_defect_tools.dart`: every criterion and example of a document set,
 * with its section id, the item it belongs to and its `origin` — a criterion
 * or example with an origin is a clarification. Joining them with the tests
 * (`tomspecs :spec-derivation-check`, `:spec-suite-check`) is the caller's.
 */

import { SpecDocument } from '../spec_document';
import { specItemIdOf } from './spec_major_baseline';

/** The lists whose items are criteria or examples, with the kind each item is. */
export const K_CRITERION_LISTS: Readonly<Record<string, string>> = {
  'FACRIT-CRIT-LST': 'criterion',
  'FAEXM-EXAM-LST': 'example',
  'ACE-CRIT-LST': 'criterion',
  'RQTSC-TEST-LST': 'testCase',
  'RULEXM-EXAM-LST': 'example',
  'INTESC-TEST-LST': 'scenario',
};

/** One criterion or example. */
export class SpecCriterion {
  constructor(
    readonly document: string,
    readonly path: string,
    readonly sectionId: string,
    readonly kind: string,
    readonly item: string,
    readonly itemId: string,
    readonly origin: string | null,
  ) {}

  /** Whether it is a clarification: it carries an origin. */
  get isClarification(): boolean {
    return this.origin !== null;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      document: this.document,
      path: this.path,
      sectionId: this.sectionId,
      kind: this.kind,
      item: this.item,
      itemId: this.itemId,
      origin: this.origin,
    };
  }
}

function _cmp(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

function _byOrder(a: string, b: string): number {
  const x = a.split('/');
  const y = b.split('/');
  for (let i = 0; i < x.length && i < y.length; i++) {
    if (x[i] === y[i]) continue;
    const mx = /^(.*)-(\d+)$/.exec(x[i]);
    const my = /^(.*)-(\d+)$/.exec(y[i]);
    if (mx !== null && my !== null && mx[1] === my[1]) {
      return Math.sign(parseInt(mx[2], 10) - parseInt(my[2], 10));
    }
    return _cmp(x[i], y[i]);
  }
  return Math.sign(x.length - y.length);
}

function _last(path: string): string {
  const s = path.split('/');
  return s[s.length - 1];
}

/** Every criterion and example of `documents`; the Dart runtime's `specCriteria`. */
export function specCriteria(documents: Map<string, SpecDocument>): SpecCriterion[] {
  const out: SpecCriterion[] = [];
  for (const name of [...documents.keys()].sort(_cmp)) {
    const doc = documents.get(name)!;
    const lists = [...doc.listPaths].filter((l) => _last(l) in K_CRITERION_LISTS).sort(_byOrder);
    for (const list of lists) {
      const kind = K_CRITERION_LISTS[_last(list)];
      const segments = list.split('/');
      let item = segments[0];
      for (let i = segments.length - 2; i > 0; i--) {
        if (/-\d+$/.test(segments[i])) {
          item = segments.slice(0, i + 1).join('/');
          break;
        }
      }
      for (const entry of doc.listItems(list)) {
        const origin = (doc.formField(`${entry}/content`, 'origin') ?? '').trim();
        out.push(
          new SpecCriterion(
            name,
            entry,
            specItemIdOf(doc, entry),
            kind,
            item,
            item.includes('/') ? specItemIdOf(doc, item) : item,
            origin.length === 0 ? null : origin,
          ),
        );
      }
    }
  }
  return out;
}
