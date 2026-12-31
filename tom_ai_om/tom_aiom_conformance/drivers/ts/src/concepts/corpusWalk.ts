/**
 * The `todo_corpus_walk` concept: the walk of the todo corpus below a Tom root, through tom_aiom_ts_api's
 * `corpusFiles` (the Dart side walks through the POM's `Pom.corpusFiles`; both must give the same file list).
 *
 * A fixture describes a tree as JSON, `{"files": {"<path>": "<text>"}}`: each root-relative path with its text,
 * `{root}` in a text standing for the tree's root (a linked worktree's `.git` file names it). **read** builds the tree
 * in a temporary folder, walks it and reads as `{"files": [...]}`, the walked files relative to the root, sorted. A
 * fixture that is no JSON is rejected `parse`; one that is no object with a `files` object `typeMismatch`, both at `""`.
 */

import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { corpusFiles, createPomContext } from 'tom_aiom_ts_api';

import { CaseEdit } from '../caseTable';
import { ConceptDocument, ConceptImplementation, ConformanceRejection } from '../runner';

/** The corpus walk through tom_aiom_ts_api. */
export class CorpusWalkConcept implements ConceptImplementation {
    read(text: string): ConceptDocument {
        let json: unknown;
        try {
            json = JSON.parse(text);
        } catch (e) {
            throw new ConformanceRejection('parse', '', (e as Error).message);
        }
        const files = json !== null && typeof json === 'object' && !Array.isArray(json) ? (json as Record<string, unknown>).files : undefined;
        if (
            files === null ||
            typeof files !== 'object' ||
            Array.isArray(files) ||
            Object.values(files as object).some((v) => typeof v !== 'string')
        ) {
            throw new ConformanceRejection('typeMismatch', '', 'a tree is {"files": {"<path>": "<text>"}}');
        }
        const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'aiomc_corpus_walk_'));
        try {
            const root = fs.realpathSync(dir);
            for (const [rel, content] of Object.entries(files as Record<string, string>)) {
                const file = path.join(root, ...rel.split('/'));
                fs.mkdirSync(path.dirname(file), { recursive: true });
                fs.writeFileSync(file, content.split('{root}').join(root));
            }
            const context = createPomContext({ tomRoot: root, host: 'conformance', attentionFolder: path.join(root, '.attention') });
            return new WalkDocument(corpusFiles(context));
        } finally {
            fs.rmSync(dir, { recursive: true, force: true });
        }
    }
}

class WalkDocument implements ConceptDocument {
    constructor(private readonly files: readonly string[]) {}

    toJson(): unknown {
        return { files: [...this.files] };
    }

    applyEdit(edit: CaseEdit): void {
        throw new ConformanceRejection('editUnsupported', edit.path, 'a walk is read only');
    }

    write(): string {
        return `${JSON.stringify(this.toJson(), null, 2)}\n`;
    }
}
