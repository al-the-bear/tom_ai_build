/**
 * The `records` module (AIOMTSAPI-REC-*): the quest record and its products, the documents' headers, roles and
 * aspects — read into the generated classes (a malformed file is a problem with its line), written by document edit
 * with the revision check, the read-back and the listener.
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { createPomContext, PomContext } from '../src/context';
import {
    editAspectGuideline,
    editQuestDocumentHeader,
    editQuestRecord,
    editQuestShortDescription,
    editRole,
    readAspectGuideline,
    readQuestDocumentHeader,
    readQuestProducts,
    readQuestRecord,
    readQuestShortDescription,
    readRole,
    RecordWriteResult,
    removeQuestProduct,
    setQuestProduct,
} from '../src/records';

const QUEST_YAML = [
    '# The quest record',
    'key: DM',
    'type: folder',
    'repositories:',
    '  - tom_ai/ai_build',
    'products:',
    '  - id: app',
    '    name: App # the display name',
    '    folder: tom_ai/ai_build/app',
    '',
].join('\n');

const SHORT = [
    '# Demo (`demo`)',
    '',
    'A demo quest, described',
    'over two lines.',
    '',
    '**Repositories:** `tom_ai_build`',
    '',
].join('\n');

const DOC = ['<!-- docspec: idea-blueprint/1.0 -->', '# <!--[demo_idea]--> The demo idea', '', 'Body text.', ''].join('\n');

function workspace(): { context: PomContext; ai: string } {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiom-records-'));
    const ai = path.join(root, '_ai');
    const put = (rel: string, text: string) => {
        fs.mkdirSync(path.dirname(path.join(ai, rel)), { recursive: true });
        fs.writeFileSync(path.join(ai, rel), text);
    };
    put('quests/demo/quest.yaml', QUEST_YAML);
    put('quests/demo/short_description.demo.md', SHORT);
    put('quests/demo/ideas.demo.md', DOC);
    put('roles/coder/role-config.yaml', 'roleType: coder # kept\nguidelines:\n  dart: packages\n');
    put('aspect_guidelines/commit/aspect.yaml', 'name: Commit\ndefault: per-todo\nchoices:\n  - name: per-todo\n    description: At the end of every todo.\n');
    put('quests/broken/quest.yaml', 'key: BR\ntype: nonsense\n');
    return { context: createPomContext({ tomRoot: root, host: 'testhost', attentionFolder: path.join(root, 'attention') }), ai };
}

const text = (ai: string, rel: string): string => fs.readFileSync(path.join(ai, rel), 'utf8');

test('AIOMTSAPI-REC-1: the quest record reads into QuestRecord; a malformed record is a problem with its line', () => {
    const { context } = workspace();
    const read = readQuestRecord(context, 'demo');
    assert.equal(read.problems.length, 0);
    assert.equal(read.record?.key, 'DM');
    assert.equal(read.record?.products?.[0].name, 'App');
    const broken = readQuestRecord(context, 'broken');
    assert.equal(broken.record, null);
    assert.equal(broken.problems[0].pointer, '/type');
    assert.equal(broken.problems[0].line, 2);
    const missing = readQuestRecord(context, 'nowhere');
    assert.equal(missing.problems[0].code, 'missing');
});

test('AIOMTSAPI-REC-2: an edit changes only its line, is reported to the listener, and refuses a stale revision', () => {
    const { context, ai } = workspace();
    const seen: RecordWriteResult[] = [];
    const read = readQuestRecord(context, 'demo');
    const done = editQuestRecord(context, 'demo', [{ op: 'set', path: ['key'], value: 'DX' }], { expectedRevision: read.revision as string, listener: (r) => seen.push(r) });
    assert.equal(done.ok, true, done.error);
    assert.equal(text(ai, 'quests/demo/quest.yaml'), QUEST_YAML.replace('key: DM', 'key: DX'));
    assert.equal(seen.length, 1);
    assert.equal((seen[0].after as Record<string, unknown>).key, 'DX');
    assert.equal(seen[0].file?.before, QUEST_YAML);
    const stale = editQuestRecord(context, 'demo', [{ op: 'set', path: ['key'], value: 'XX' }], { expectedRevision: read.revision as string });
    assert.equal(stale.code, 'changed');
});

test('AIOMTSAPI-REC-3: an edit the class refuses writes nothing', () => {
    const { context, ai } = workspace();
    const done = editQuestRecord(context, 'demo', [{ op: 'set', path: ['type'], value: 'nonsense' }]);
    assert.equal(done.ok, false);
    assert.equal(done.code, 'invalid');
    assert.equal(done.pointer, '/type');
    assert.equal(text(ai, 'quests/demo/quest.yaml'), QUEST_YAML);
});

test('AIOMTSAPI-REC-4: products: added, updated keeping their comments, removed; the last removes `products`', () => {
    const { context, ai } = workspace();
    assert.equal(setQuestProduct(context, 'demo', { id: 'lib', name: 'Library' }).ok, true);
    assert.equal(text(ai, 'quests/demo/quest.yaml'), QUEST_YAML.replace(/\n$/, '\n  - id: lib\n    name: Library\n'));
    assert.equal(setQuestProduct(context, 'demo', { id: 'lib', name: 'Library' }, { mode: 'add' }).code, 'exists');
    assert.equal(setQuestProduct(context, 'demo', { id: 'app', name: 'App', folder: 'tom_ai/ai_build/apps/app' }).ok, true);
    assert.match(text(ai, 'quests/demo/quest.yaml'), /name: App # the display name\n {4}folder: tom_ai\/ai_build\/apps\/app\n/);
    assert.deepEqual(readQuestProducts(context, 'demo').products.map((p) => p.id), ['app', 'lib']);
    assert.equal(removeQuestProduct(context, 'demo', 'lib').ok, true);
    assert.equal(removeQuestProduct(context, 'demo', 'app').ok, true);
    assert.equal(text(ai, 'quests/demo/quest.yaml'), '# The quest record\nkey: DM\ntype: folder\nrepositories:\n  - tom_ai/ai_build\n');
    assert.equal(removeQuestProduct(context, 'demo', 'app').code, 'missing');
});

test('AIOMTSAPI-REC-5: a document header: the DocSpec line and title rewritten, the body kept', () => {
    const { context, ai } = workspace();
    const read = readQuestDocumentHeader(context, 'demo', 'ideas.demo.md');
    assert.deepEqual(read.record?.toJson(), { docspec_id: 'idea-blueprint', docspec_version: '1.0', title: 'The demo idea', title_id: 'demo_idea' });
    assert.equal(editQuestDocumentHeader(context, 'demo', 'ideas.demo', [
        { op: 'set', path: ['docspec_version'], value: '1.1' },
        { op: 'set', path: ['title'], value: 'The renamed idea' },
    ]).ok, true);
    assert.equal(text(ai, 'quests/demo/ideas.demo.md'), DOC.replace('1.0', '1.1').replace('The demo idea', 'The renamed idea'));
    assert.equal(editQuestDocumentHeader(context, 'demo', 'ideas.demo', [{ op: 'remove', path: ['docspec_id'] }, { op: 'remove', path: ['docspec_version'] }, { op: 'remove', path: ['title_id'] }]).ok, true);
    assert.equal(text(ai, 'quests/demo/ideas.demo.md'), '# The renamed idea\n\nBody text.\n');
    assert.equal(editQuestDocumentHeader(context, 'demo', 'ideas.demo', [{ op: 'set', path: ['docspec_id'], value: 'x' }]).code, 'check');
});

test('AIOMTSAPI-REC-6: a short description: summary, repositories and state written in their places', () => {
    const { context, ai } = workspace();
    assert.deepEqual(readQuestShortDescription(context, 'demo').record?.toJson(), {
        name: 'Demo', quest: 'demo', summary: 'A demo quest, described\nover two lines.', repositories: ['tom_ai_build'],
    });
    assert.equal(editQuestShortDescription(context, 'demo', [
        { op: 'set', path: ['state'], value: 'Phase 1.' },
        { op: 'append', path: ['repositories'], value: 'tom_vscode' },
    ]).ok, true);
    assert.equal(text(ai, 'quests/demo/short_description.demo.md'), SHORT.replace('`tom_ai_build`\n', '`tom_ai_build`, `tom_vscode`\n\n**State:** Phase 1.\n'));
    assert.equal(editQuestShortDescription(context, 'demo', [{ op: 'remove', path: ['repositories'] }, { op: 'set', path: ['summary'], value: 'One line.' }]).ok, true);
    assert.equal(text(ai, 'quests/demo/short_description.demo.md'), '# Demo (`demo`)\n\nOne line.\n\n**State:** Phase 1.\n');
});

test('AIOMTSAPI-REC-7: roles and aspects read and edited in place', () => {
    const { context, ai } = workspace();
    assert.equal(readRole(context, 'coder').record?.roleType, 'coder');
    assert.equal(editRole(context, 'coder', [{ op: 'set', path: ['guidelines', 'documentation'], value: 'rules' }]).ok, true);
    assert.equal(text(ai, 'roles/coder/role-config.yaml'), 'roleType: coder # kept\nguidelines:\n  dart: packages\n  documentation: rules\n');
    assert.equal(readAspectGuideline(context, 'commit').record?.name, 'Commit');
    assert.equal(editAspectGuideline(context, 'commit', [{ op: 'append', path: ['choices'], value: { name: 'none', description: 'Never.' } }]).ok, true);
    assert.equal(text(ai, 'aspect_guidelines/commit/aspect.yaml'), 'name: Commit\ndefault: per-todo\nchoices:\n  - name: per-todo\n    description: At the end of every todo.\n  - name: none\n    description: Never.\n');
});
