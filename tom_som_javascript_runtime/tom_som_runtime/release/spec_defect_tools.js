'use strict';

/**
 * The document side of the defect tools (`tom_specs_release_cycles.md`
 * §RCY-DEF-CLA, §RCY-DEF-RED); the port of the Dart runtime's
 * `spec_defect_tools.dart`: every criterion and example of a document set,
 * with its section id, the item it belongs to and its `origin` — a criterion
 * or example with an origin is a clarification. Joining them with the tests
 * (`tomspecs :spec-derivation-check`, `:spec-suite-check`) is the caller's.
 */

const { specItemIdOf } = require('./spec_major_baseline');

/** The lists whose items are criteria or examples, with the kind each item is. */
const K_CRITERION_LISTS = {
  'FACRIT-CRIT-LST': 'criterion',
  'FAEXM-EXAM-LST': 'example',
  'ACE-CRIT-LST': 'criterion',
  'RQTSC-TEST-LST': 'testCase',
  'RULEXM-EXAM-LST': 'example',
  'INTESC-TEST-LST': 'scenario',
};

/** One criterion or example. */
class SpecCriterion {
  constructor(document, path, sectionId, kind, item, itemId, origin) {
    this.document = document;
    this.path = path;
    this.sectionId = sectionId;
    this.kind = kind;
    this.item = item;
    this.itemId = itemId;
    this.origin = origin;
  }

  /** Whether it is a clarification: it carries an origin. */
  get isClarification() {
    return this.origin !== null;
  }

  /** The canonical JSON form. */
  toJson() {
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

function _cmp(a, b) {
  return a < b ? -1 : a > b ? 1 : 0;
}

function _byOrder(a, b) {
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

function _last(path) {
  const s = path.split('/');
  return s[s.length - 1];
}

/** Every criterion and example of `documents`; the Dart runtime's `specCriteria`. */
function specCriteria(documents) {
  const out = [];
  for (const name of [...documents.keys()].sort(_cmp)) {
    const doc = documents.get(name);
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

module.exports = {
  K_CRITERION_LISTS,
  SpecCriterion,
  specCriteria,
};
