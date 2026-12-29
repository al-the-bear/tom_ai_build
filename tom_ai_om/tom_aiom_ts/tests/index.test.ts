import test from 'node:test';
import assert from 'node:assert/strict';

import { AIOM_FORMAT_MAJOR } from '../src/index';

test("AIOMTS-1: the package reports the models' major version", () => {
    assert.equal(AIOM_FORMAT_MAJOR, 0);
});
