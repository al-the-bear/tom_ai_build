/**
 * The generated package as committed: the format major version, and the definition hash every output carries.
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as path from 'path';

import {
    AIOM_DEFINITION_HASH,
    AIOM_FORMAT_MAJOR,
    aiomLocate,
    bkomFormatMajor,
    BuildkitTestkit,
    BuildkitTestkitTestersItem,
    fomFormatMajor,
    pomFormatMajor,
    wsomFormatMajor,
} from '../src/index';

const PACKAGE = path.resolve(__dirname, '..', '..');

test('AIOMTS-1: every model reports format major 16', () => {
  assert.deepEqual([AIOM_FORMAT_MAJOR, bkomFormatMajor, wsomFormatMajor, fomFormatMajor, pomFormatMajor], [16, 16, 16, 16, 16]);
});

test('AIOMTS-2: the outputs carry the same definition hash as the schemas manifest', () => {
  assert.match(AIOM_DEFINITION_HASH, /^[0-9a-f]{64}$/);
  const manifest = JSON.parse(fs.readFileSync(path.join(PACKAGE, '..', 'schemas', 'aiom_generated.json'), 'utf8')) as { definitionHash: string };
  assert.equal(manifest.definitionHash, AIOM_DEFINITION_HASH);
  for (const m of ['aiom_support', 'index', 'bkom', 'wsom', 'fom', 'pom']) {
    assert.ok(fs.readFileSync(path.join(PACKAGE, 'src', `${m}.ts`), 'utf8').includes(`// Definition hash: ${AIOM_DEFINITION_HASH}\n`), m);
  }
});

test('AIOMTS-3: a storage path is located from its placeholders', () => {
  const storage = { path: 'quests/{quest}/todos.{quest}.todo.yaml', base: 'ai', format: 'yaml', tracked: true } as const;
  assert.equal(aiomLocate(storage, { quest: 'q' }), 'quests/q/todos.q.todo.yaml');
  assert.throws(() => aiomLocate(storage, {}), /no value for \{quest\}/);
});

test('AIOMTS-4: the testkit sections refuse their key combinations (@Refuses)', () => {
    const codes = (json: Record<string, unknown>): string[] => BuildkitTestkit.fromJson(json).validate().map((i) => i.code);
    assert.deepEqual(codes({ runner: 'dart' }), []);
    assert.ok(codes({ report: 'junit' }).includes('refused'), 'runner settings without a runner, command or each');
    assert.ok(codes({ each: [{ name: 'a', command: 'x' }], command: 'dart test' }).includes('refused'), 'a single-runner key beside each');
    const tester = (json: Record<string, unknown>): string[] => BuildkitTestkitTestersItem.fromJson(json).validate().map((i) => i.code);
    assert.deepEqual(tester({ name: 't', tool: 'dart' }), []);
    assert.ok(tester({ name: 't', tool: 'dart', env: { A: '1' } }).includes('refused'), 'env without each');
    assert.ok(tester({ name: 't', each: [{ name: 'a', command: 'x' }], args: ['-v'] }).includes('refused'), 'args beside each');
});
