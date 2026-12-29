import test from 'node:test';
import assert from 'node:assert/strict';

import { AIOM_FORMAT_MAJOR } from 'tom_aiom_ts';
import { SUPPORTED_FORMAT_MAJOR, canWorkWith } from '../src/index';

test('AIOMTSAPI-1: the API supports the major version of the generated model it is built on', () => {
    assert.equal(SUPPORTED_FORMAT_MAJOR, AIOM_FORMAT_MAJOR);
});

test('AIOMTSAPI-2: it works only with a workspace of the same major version', () => {
    assert.equal(canWorkWith(AIOM_FORMAT_MAJOR), true);
    assert.equal(canWorkWith(AIOM_FORMAT_MAJOR + 1), false);
});
