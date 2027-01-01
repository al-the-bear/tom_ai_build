/**
 * The `todo_quest_tree` concept: todos addressed from a quest across quests, through tom_aiom_ts_api's
 * `findQuestTodo`, `resolveQuestTodo` and `updateQuestTodo` (the Dart side through the POM's `Pom.findTodo`,
 * `Pom.resolveTodo` and `Pom.updateQuestTodo`; both must give the same answers and write the same files).
 *
 * A fixture describes a tree as JSON, `{"files": {"<path>": "<text>"}, "lookups": [{"quest", "id"}]}`: each
 * root-relative path with its text, and the todos to look up. **read** builds the tree in a temporary folder and reads
 * as `{"lookups": [{"quest", "id", "found", "record"}]}`: `found` the entry the id addresses (`{quest, id, file, ref}`,
 * `file` its file name, `ref` null for a todo of its own), `record` the record it stands for (`{quest, id, file}`),
 * each null when there is none. **edit** takes `update` with `value` `{quest, id, changes}` (the record the id stands
 * for written, the `blocking` sync run) and writes the tree as `{"files": {...}}` (every file, sorted), two-space JSON.
 * A fixture that is no JSON is rejected `parse`; one that is no object with a `files` object `typeMismatch`, at `""`.
 */

import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { createPomContext, findQuestTodo, PomContext, QuestTodoHit, resolveQuestTodo, updateQuestTodo } from 'tom_aiom_ts_api';

import { CaseEdit } from '../caseTable';
import { ConceptDocument, ConceptImplementation, ConformanceRejection } from '../runner';

type Json = Record<string, unknown>;

const isObject = (v: unknown): v is Json => v !== null && typeof v === 'object' && !Array.isArray(v);

/** Todos addressed across quests through tom_aiom_ts_api. */
export class QuestTreeConcept implements ConceptImplementation {
    read(text: string): ConceptDocument {
        let json: unknown;
        try {
            json = JSON.parse(text);
        } catch (e) {
            throw new ConformanceRejection('parse', '', (e as Error).message);
        }
        const files = isObject(json) ? json.files : undefined;
        if (!isObject(files) || Object.values(files).some((v) => typeof v !== 'string')) {
            throw new ConformanceRejection('typeMismatch', '', 'a tree is {"files": {"<path>": "<text>"}, "lookups": [...]}');
        }
        const lookups = Array.isArray((json as Json).lookups) ? ((json as Json).lookups as Json[]) : [];
        return new QuestTreeDocument(files as Record<string, string>, lookups.map((l) => ({ quest: String(l.quest), id: String(l.id) })));
    }
}

class QuestTreeDocument implements ConceptDocument {
    private readonly root: string;
    private readonly context: PomContext;

    constructor(files: Record<string, string>, private readonly lookups: ReadonlyArray<{ quest: string; id: string }>) {
        this.root = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), 'aiomc_quest_tree_')));
        for (const [rel, content] of Object.entries(files)) {
            const file = path.join(this.root, ...rel.split('/'));
            fs.mkdirSync(path.dirname(file), { recursive: true });
            fs.writeFileSync(file, content);
        }
        this.context = createPomContext({ tomRoot: this.root, host: 'conformance', attentionFolder: path.join(this.root, '.attention') });
        process.on('exit', () => fs.rmSync(this.root, { recursive: true, force: true }));
    }

    toJson(): unknown {
        const place = (h: QuestTodoHit | null, withRef: boolean): Json | null => h === null ? null : {
            quest: h.quest,
            id: h.hit.entry.id,
            file: path.basename(h.hit.file.path),
            ...(withRef ? { ref: h.hit.entry.ref } : {}),
        };
        return {
            lookups: this.lookups.map((l) => ({
                quest: l.quest,
                id: l.id,
                found: place(findQuestTodo(this.context, l.quest, l.id), true),
                record: place(resolveQuestTodo(this.context, l.quest, l.id), false),
            })),
        };
    }

    applyEdit(edit: CaseEdit): void {
        if (edit.op !== 'update' || !isObject(edit.value) || !isObject(edit.value.changes)) {
            throw new ConformanceRejection('editUnsupported', edit.path, 'a tree takes update {quest, id, changes}');
        }
        const v = edit.value;
        const r = updateQuestTodo(this.context, String(v.quest), String(v.id), v.changes as Json);
        if (!r.ok) throw new ConformanceRejection(r.code ?? 'refused', edit.path, r.error ?? 'refused');
    }

    write(): string {
        const files: Record<string, string> = {};
        const walk = (dir: string): void => {
            for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
                const full = path.join(dir, e.name);
                if (e.isDirectory()) walk(full);
                else files[path.relative(this.root, full).split(path.sep).join('/')] = fs.readFileSync(full, 'utf8');
            }
        };
        walk(this.root);
        const sorted = Object.fromEntries(Object.keys(files).sort().map((k) => [k, files[k]]));
        return `${JSON.stringify({ files: sorted }, null, 2)}\n`;
    }
}
