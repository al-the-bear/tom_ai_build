/**
 * The `todo` concept (`*.todo.yaml`, the POM) on the TypeScript side: read with tom_aiom_ts_api's `parseTodoFile`,
 * written with its text splice (`TodoText`, `planTodoRelocation`). The edits mean what the Dart driver's mean (see
 * the suite's README): `set`, `remove` and `append` on a todo's key or a file key; `addNote`, `addBlockedBy`,
 * `moveProcess`; `archive` and `delete`, which write the file `value.write` names (`source`, `sibling`, `journal`).
 */

import { parseTodoFile, planTodoRelocation, TodoText, todoFileJson, todoItemMap } from 'tom_aiom_ts_api';

import { CaseEdit } from '../caseTable';
import { ConceptDocument, ConceptImplementation, ConformanceRejection } from '../runner';

/** The todo file's reader and writer, on tom_aiom_ts_api. */
export class TodoConcept implements ConceptImplementation {
    read(text: string): ConceptDocument {
        const file = parseTodoFile(text, 'fixture.todo.yaml');
        const error = file.problems.find((p) => p.severity === 'error');
        if (error !== undefined) { throw new ConformanceRejection(error.code, error.pointer, error.message); }
        return new TodoDocument(text, () => todoFileJson(file));
    }
}

class TodoDocument implements ConceptDocument {
    private file: TodoText;
    /** The text `write` gives once a relocation chose another file. */
    private written: string | null = null;

    constructor(text: string, private readonly json: () => unknown) {
        this.file = TodoText.parse(text);
    }

    toJson(): unknown {
        return this.json();
    }

    write(): string {
        return this.written ?? this.file.text;
    }

    applyEdit(edit: CaseEdit): void {
        if (this.written !== null) { throw new ConformanceRejection('editUnsupported', edit.path, 'the todo was relocated'); }
        const segments = edit.path === '' ? [] : edit.path.slice(1).split('/');
        if (segments.length === 1) {
            this.fileKey(edit, segments[0]);
            return;
        }
        if (segments.length < 2 || segments[0] !== 'todos') {
            throw new ConformanceRejection('pathInvalid', edit.path, 'a todo edit names /todos/<i>');
        }
        const index = Number(segments[1]);
        if (!Number.isInteger(index) || index < 0 || index >= this.file.entries.length) {
            throw new ConformanceRejection('pathInvalid', edit.path, `no todo at ${segments[1]}`);
        }
        if (edit.op === 'archive' || edit.op === 'delete') {
            this.relocate(edit, index);
            return;
        }
        const map = todoItemMap(this.file.entries[index].raw);
        editItem(edit, map, segments.slice(2));
        this.file = TodoText.parse(this.file.withItem(index, map));
    }

    private fileKey(edit: CaseEdit, key: string): void {
        if (edit.op !== 'set' && edit.op !== 'remove') {
            throw new ConformanceRejection('editUnsupported', edit.path, `${edit.op} on a file key`);
        }
        this.file = TodoText.parse(this.file.withFileKey(key, edit.op === 'set' ? edit.value : null));
    }

    private relocate(edit: CaseEdit, index: number): void {
        const value = (edit.value ?? {}) as Record<string, unknown>;
        const date = String(value.date);
        const plan = planTodoRelocation({
            source: this.file,
            fileName: String(value.fileName),
            index,
            kind: edit.op === 'archive' ? 'archive' : 'delete',
            date: date.slice(0, 10),
            // A date or a time without an offset is read as UTC, as the Dart driver reads it.
            now: new Date(/[zZ]|[+-]\d\d:\d\d$/.test(date) ? date : `${date.length === 10 ? `${date}T00:00:00` : date}Z`),
        });
        const write = value.write ?? 'source';
        this.written = write === 'sibling' ? plan.targetText : write === 'journal' ? plan.journalText ?? '' : plan.sourceText;
    }
}

function editItem(edit: CaseEdit, map: Record<string, unknown>, rest: string[]): void {
    const key = rest.length === 1 ? rest[0] : null;
    const value = (edit.value ?? {}) as Record<string, unknown>;
    if (edit.op === 'set' && key !== null) {
        map[key] = edit.value;
    } else if (edit.op === 'remove' && key !== null) {
        delete map[key];
    } else if (edit.op === 'append' && key !== null) {
        map[key] = [...((map[key] as unknown[] | undefined) ?? []), edit.value];
    } else if (edit.op === 'addNote' && rest.length === 0) {
        const note = `${String(value.date)}: ${String(value.text)}`;
        const notes = typeof map.notes === 'string' ? map.notes : '';
        map.notes = notes === '' ? note : `${notes.trimEnd()}\n\n${note}`;
    } else if (edit.op === 'addBlockedBy' && rest.length === 0) {
        const list = [...((map.blocked_by as unknown[] | undefined) ?? [])];
        if (!list.includes(edit.value)) list.push(edit.value);
        map.blocked_by = list;
    } else if (edit.op === 'moveProcess' && rest.length === 0) {
        map.processes = ((map.processes as unknown[] | undefined) ?? []).map((entry) =>
            entry !== null && typeof entry === 'object' && (entry as Record<string, unknown>).process === value.process
                ? { ...(entry as Record<string, unknown>), position: value.position }
                : entry,
        );
    } else {
        throw new ConformanceRejection('editUnsupported', edit.path, `${edit.op} at ${edit.path}`);
    }
}
