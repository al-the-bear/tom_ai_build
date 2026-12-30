import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { AIOM_FORMAT_MAJOR } from 'tom_aiom_ts';
import { checkFormat, createPomContext, SUPPORTED_FORMAT_MAJOR } from '../src/context';

function tempRoot(): string {
    // The OS temp folder is the test runner's; nothing of the workspace is written.
    return fs.mkdtempSync(path.join(os.tmpdir(), 'aiomtsapi-ctx-'));
}

test('AIOMTSAPI-CTX-1: the context takes every path from its host, absolute, _ai defaulting under the Tom root', () => {
    const root = tempRoot();
    fs.mkdirSync(path.join(root, '_ai'));
    const ctx = createPomContext({ tomRoot: root, host: 'h1', attentionFolder: path.join(root, 'att') });
    assert.equal(ctx.tomRoot, path.resolve(root));
    assert.equal(ctx.aiFolder, fs.realpathSync(path.join(root, '_ai')));
    assert.equal(ctx.host, 'h1');
    assert.equal(ctx.attentionFolder, path.join(path.resolve(root), 'att'));
});

test('AIOMTSAPI-CTX-2: an _ai mount reached through a link is resolved once to its real folder', () => {
    const root = tempRoot();
    const real = path.join(root, 'real_ai');
    fs.mkdirSync(real);
    fs.symlinkSync(real, path.join(root, 'mount'));
    const ctx = createPomContext({ tomRoot: root, aiFolder: path.join(root, 'mount'), host: 'h', attentionFolder: root });
    assert.equal(ctx.aiFolder, fs.realpathSync(real));
});

test('AIOMTSAPI-CTX-3: the format check compares the major found with the one supported, and never throws', () => {
    assert.equal(SUPPORTED_FORMAT_MAJOR, AIOM_FORMAT_MAJOR);
    const root = tempRoot();
    fs.mkdirSync(path.join(root, '_ai'));
    const ctx = createPomContext({ tomRoot: root, host: 'h', attentionFolder: root });
    const file = path.join(ctx.aiFolder, 'format-version.yaml');

    const missing = checkFormat(ctx);
    assert.equal(missing.canWork, false);
    assert.equal(missing.found, null);
    assert.match(missing.reason ?? '', /cannot be read/);

    fs.writeFileSync(file, `# written by the migration\nversion: ${AIOM_FORMAT_MAJOR}\ndate: 2026-12-22\n`);
    assert.deepEqual(checkFormat(ctx), { found: AIOM_FORMAT_MAJOR, supported: AIOM_FORMAT_MAJOR, canWork: true });

    fs.writeFileSync(file, `version: ${AIOM_FORMAT_MAJOR + 1}\n`);
    const newer = checkFormat(ctx);
    assert.equal(newer.canWork, false);
    assert.match(newer.reason ?? '', /a newer API is needed/);

    fs.writeFileSync(file, `version: ${AIOM_FORMAT_MAJOR - 1}\n`);
    assert.match(checkFormat(ctx).reason ?? '', /the migrator brings the workspace up to date/);

    fs.writeFileSync(file, 'version: "sixteen"\n');
    assert.match(checkFormat(ctx).reason ?? '', /no whole-number version/);

    fs.writeFileSync(file, 'version: [unclosed\n');
    assert.match(checkFormat(ctx).reason ?? '', /is no YAML/);
});
