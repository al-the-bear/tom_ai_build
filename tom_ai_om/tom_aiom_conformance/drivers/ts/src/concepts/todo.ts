/**
 * The `todo` concept (`*.todo.yaml`, the POM) on the TypeScript side: read with tom_aiom_ts_api's `parseTodoFile`.
 * Reading, the round trip of an unchanged file and the rejects run; the edit cases come with the API's writer
 * (04a_agkit2) and are reported skipped until then.
 */

import { parseTodoFile, todoFileJson } from 'tom_aiom_ts_api';

import { CaseEdit } from '../caseTable';
import { ConceptDocument, ConceptImplementation, ConformanceRejection } from '../runner';

/** The todo file's reader, on tom_aiom_ts_api. */
export class TodoConcept implements ConceptImplementation {
    read(text: string): ConceptDocument {
        const file = parseTodoFile(text, 'fixture.todo.yaml');
        const error = file.problems.find((p) => p.severity === 'error');
        if (error !== undefined) { throw new ConformanceRejection(error.code, error.pointer, error.message); }
        return {
            toJson: () => todoFileJson(file),
            applyEdit: (_edit: CaseEdit) => { throw new Error('the todo writer comes with 04a_agkit2'); },
            // Nothing edited: the file as read, byte for byte.
            write: () => file.text,
        };
    }

    supports(op: string): boolean {
        return op !== 'edit';
    }
}
