/**
 * The walk of the todo corpus below a Tom root: which folders it enters, which files it takes, each once. The same
 * rules as the Dart POM's `corpus_walk.dart` (tom_aibuild_base, the one definition there) and the Python guard
 * (`_ai/schemas/todo_validation.py`); the conformance case `todo_corpus_walk` holds the Dart and TypeScript walks to
 * the same file list.
 *
 * - The walk follows no link (a linked folder is listed but never entered; a link to a file is taken) and dedupes by
 *   real path, so a file is read once.
 * - It leaves out the build and tool folders ([CORPUS_SKIPPED_FOLDERS]), test fixture folders
 *   ([CORPUS_FIXTURE_FOLDERS]: a `*.todo.yaml` below one is a test's input, wherever it is) and linked worktrees beside
 *   a main clone ([isLinkedWorktree]: a branch's copy, not the live corpus). A session folder
 *   (`sessions/default@default`) has the `@` but no `.git` file, and stays.
 */

import * as fs from 'fs';
import * as path from 'path';

import { PomContext } from './context';
import { readTodoFile, TODO_FILE_SUFFIX, TodoCorpus } from './todoRead';

/** Folder names no corpus walk enters (`SKIP_DIRS` of the guard). */
export const CORPUS_SKIPPED_FOLDERS: ReadonlySet<string> = new Set([
    '.git',
    'node_modules',
    'build',
    '.dart_tool',
    '.venv',
    'ztmp',
]);

/** Folders of test fixtures, never live todo files. */
export const CORPUS_FIXTURE_FOLDERS: ReadonlySet<string> = new Set(['fixtures', 'test']);

/**
 * Whether [dir] is a linked worktree beside a main clone (`<main clone>@<branch>`): a name holding `@` and a `.git`
 * file pointing into the main clone's `.git/worktrees/`.
 */
export function isLinkedWorktree(dir: string): boolean {
    if (!path.basename(dir).includes('@')) return false;
    const git = path.join(dir, '.git');
    try {
        if (!fs.statSync(git).isFile()) return false;
        const text = fs.readFileSync(git, 'utf8');
        return text.startsWith('gitdir:') && text.replace(/\\/g, '/').includes('/worktrees/');
    } catch {
        return false;
    }
}

/** Whether the corpus walk leaves the folder [dir] out. */
export function skippedCorpusFolder(dir: string): boolean {
    const name = path.basename(dir);
    return CORPUS_SKIPPED_FOLDERS.has(name) || CORPUS_FIXTURE_FOLDERS.has(name) || isLinkedWorktree(dir);
}

/** Whether a listed entry is a file as the walk takes one: a file, or a link that resolves to a file. */
function isCorpusFileEntry(entryPath: string, entry: fs.Dirent): boolean {
    if (entry.isFile()) return true;
    if (!entry.isSymbolicLink()) return false;
    try {
        return fs.statSync(entryPath).isFile();
    } catch {
        return false;
    }
}

/** UTF-16 code-unit order, as Dart's `List<String>.sort` orders. */
function byCodeUnits(a: string, b: string): number {
    return a < b ? -1 : a > b ? 1 : 0;
}

/**
 * Every physical `*.todo.yaml` under [root], relative to it with `/`, sorted, each exactly once (the walk follows no
 * link and dedupes by real path), the folders [skippedCorpusFolder] names left out.
 */
export function findCorpusFiles(root: string): string[] {
    const seen = new Map<string, string>();
    const walk = (dir: string): void => {
        let entries: fs.Dirent[];
        try {
            entries = fs.readdirSync(dir, { withFileTypes: true });
        } catch {
            return;
        }
        for (const e of entries) {
            const entryPath = path.join(dir, e.name);
            if (e.isDirectory()) {
                if (!skippedCorpusFolder(entryPath)) walk(entryPath);
            } else if (e.name.endsWith(TODO_FILE_SUFFIX) && isCorpusFileEntry(entryPath, e)) {
                let real = entryPath;
                try {
                    real = fs.realpathSync(entryPath);
                } catch {
                    // Kept under its own path.
                }
                if (!seen.has(real)) seen.set(real, path.relative(root, entryPath).split(path.sep).join('/'));
            }
        }
    };
    walk(root);
    return [...seen.values()].sort(byCodeUnits);
}

/** Every `*.todo.yaml` below the context's Tom root, as [findCorpusFiles] walks it: the corpus the guard judges. */
export function corpusFiles(context: PomContext): string[] {
    return findCorpusFiles(context.tomRoot);
}

/** Every file of [corpusFiles], read (a file that cannot be read comes with its problem, never a throw). */
export function readCorpus(context: PomContext): TodoCorpus {
    return new TodoCorpus(
        corpusFiles(context).map((rel) => readTodoFile(context, path.join(context.tomRoot, ...rel.split('/')))),
    );
}
