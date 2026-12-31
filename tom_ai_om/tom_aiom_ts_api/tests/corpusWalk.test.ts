import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { createPomContext } from '../src/context';
import { corpusFiles, findCorpusFiles, isLinkedWorktree, readCorpus } from '../src/todos';

/** A temporary Tom root (resolved) and a writer of root-relative files. */
function tree(): { root: string; write: (rel: string, text: string) => void } {
    const root = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), 'aiomtsapi-cw-')));
    const write = (rel: string, text: string): void => {
        const file = path.join(root, ...rel.split('/'));
        fs.mkdirSync(path.dirname(file), { recursive: true });
        fs.writeFileSync(file, text);
    };
    return { root, write };
}

const live = 'todos:\n  - id: base-item\n    title: Base\n    status: not-started\n    description: The base item.\n';

/** The tree of tom_aibuild_base's AIBBAS-TRF-43 / AIBBAS-PCW-1. */
function trf43Tree(): string {
    const { root, write } = tree();
    write('_ai/quests/demo/todos.demo.todo.yaml', live);
    write('_ai/quests/demo/history/h/sessions/default@default/session-todos.todo.yaml', 'todos: []\n');
    write('code/repo@branch/.git', `gitdir: ${root}/code/repo/.git/worktrees/repo@branch\n`);
    write('code/repo@branch/pkg/fixtures/todo/deleted.todo.yaml', live);
    write('code/repo@branch/notes.todo.yaml', live);
    write('code/repo/pkg/test/c.todo.yaml', live);
    write('code/repo/pkg/fixtures/b.todo.yaml', live);
    write('code/other@thing/kept.todo.yaml', 'todos: []\n');
    write('code/repo/node_modules/x/y.todo.yaml', live);
    write('ztmp/scratch.todo.yaml', live);
    return root;
}

const trf43Files = [
    '_ai/quests/demo/history/h/sessions/default@default/session-todos.todo.yaml',
    '_ai/quests/demo/todos.demo.todo.yaml',
    'code/other@thing/kept.todo.yaml',
];

test('AIOMTSAPI-CW-1: the walk leaves out fixtures, test folders, linked worktrees and the skipped folders; a session folder and an @ folder that is no worktree stay', () => {
    const root = trf43Tree();
    try {
        assert.deepEqual(findCorpusFiles(root), trf43Files);
    } finally {
        fs.rmSync(root, { recursive: true, force: true });
    }
});

test('AIOMTSAPI-CW-2: a worktree needs the @ and a .git file into .git/worktrees/', () => {
    const { root, write } = tree();
    try {
        write('a@b/.git', 'gitdir: /x/main/.git/worktrees/a@b\n');
        write('c@d/.git', 'gitdir: /x/main/.git/modules/c\n');
        write('plain/.git', 'gitdir: /x/main/.git/worktrees/plain\n');
        fs.mkdirSync(path.join(root, 'e@f', '.git'), { recursive: true });
        write('g@h/.git', 'gitdir: C:\\x\\main\\.git\\worktrees\\g@h\n');
        assert.equal(isLinkedWorktree(path.join(root, 'a@b')), true);
        assert.equal(isLinkedWorktree(path.join(root, 'c@d')), false);
        assert.equal(isLinkedWorktree(path.join(root, 'plain')), false);
        assert.equal(isLinkedWorktree(path.join(root, 'e@f')), false, 'a .git folder is a clone, not a worktree');
        assert.equal(isLinkedWorktree(path.join(root, 'g@h')), true, 'Windows separators');
    } finally {
        fs.rmSync(root, { recursive: true, force: true });
    }
});

test('AIOMTSAPI-CW-3: a linked folder is not entered, a linked file is taken once by its real path', () => {
    const { root, write } = tree();
    try {
        write('_ai/quests/q/todos.q.todo.yaml', live);
        fs.symlinkSync(path.join(root, '_ai'), path.join(root, 'mount_ai'));
        fs.symlinkSync(path.join(root, '_ai', 'quests', 'q', 'todos.q.todo.yaml'), path.join(root, 'alias.todo.yaml'));
        // Which of the two names is kept follows the listing order; the file is taken once.
        const files = findCorpusFiles(root);
        assert.equal(files.length, 1);
        assert.ok(['_ai/quests/q/todos.q.todo.yaml', 'alias.todo.yaml'].includes(files[0]), files[0]);
    } finally {
        fs.rmSync(root, { recursive: true, force: true });
    }
});

test('AIOMTSAPI-CW-4: corpusFiles walks the context\'s Tom root; readCorpus reads every file', () => {
    const root = trf43Tree();
    try {
        const context = createPomContext({ tomRoot: root, host: 'h', attentionFolder: path.join(root, 'att') });
        assert.deepEqual(corpusFiles(context), trf43Files);
        const corpus = readCorpus(context);
        assert.equal(corpus.files.length, 3);
        assert.deepEqual(corpus.problems, []);
        assert.notEqual(corpus.find('demo', 'base-item'), null);
    } finally {
        fs.rmSync(root, { recursive: true, force: true });
    }
});
