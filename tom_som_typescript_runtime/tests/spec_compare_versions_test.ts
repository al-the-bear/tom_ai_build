#!/usr/bin/env node
/**
 * `specCompareVersions`, the order `DerivedFrom.lookup(newest:)` reads rows
 * in: parts split at `.`, `-` and `+`; two numeric parts compare as numbers,
 * any other pair as text; a prefix is the lower; an empty value is lower than
 * any other.
 *
 * Build with `tsc`, then run `node dist/tests/spec_compare_versions_test.js`.
 * Exit code 0 == all green.
 */

import { specCompareVersions } from '../src/index';

let _passed = 0;
const _failed: string[] = [];

function _sign(n: number): number {
  return n < 0 ? -1 : n > 0 ? 1 : 0;
}

function _cmp(a: string, b: string, want: number): void {
  const got = _sign(specCompareVersions(a, b));
  const back = _sign(specCompareVersions(b, a));
  if (got === want && back === -want) {
    _passed++;
  } else {
    _failed.push(`"${a}" vs "${b}": got ${got} (reversed ${back}), want ${want}`);
  }
}

function main(): number {
  // Numeric parts compare as numbers.
  _cmp('1.10.0', '1.9.2', 1);
  _cmp('2', '10', -1);
  _cmp('1.2.3', '1.2.3', 0);
  _cmp('01.2', '1.2', 0);
  // A prefix is the lower.
  _cmp('1.2', '1.2.1', -1);
  // `-` and `+` split as `.` does.
  _cmp('1.2-3', '1.2.3', 0);
  _cmp('1.2+4', '1.2+10', -1);
  // A pair that is not both numeric compares as text (code-unit order).
  _cmp('1.0-beta', '1.0-alpha', 1);
  _cmp('1.0.rc', '1.0.10', 1);
  _cmp('1.0.B', '1.0.a', -1);
  // Surrounding blanks are ignored; an empty value is the lowest.
  _cmp(' 1.1 ', '1.1', 0);
  _cmp('', '0', -1);
  _cmp('   ', '0.0.1', -1);
  _cmp('', '', 0);
  if (_failed.length > 0) {
    process.stdout.write(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed\n`);
    for (const f of _failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${_passed} specCompareVersions checks passed\n`);
  return 0;
}

process.exit(main());
