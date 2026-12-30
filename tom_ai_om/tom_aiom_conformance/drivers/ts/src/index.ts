/**
 * The TypeScript driver of the Tom AI Object Models' conformance suite: reads the case tables
 * (`cases/<concept>_cases.json`), validates them and runs every case against the TypeScript side.
 */

import { FleetConcept } from './concepts/fleet';
import { journalConcepts } from './concepts/journals';
import { recordConcepts } from './concepts/records';
import { TodoConcept } from './concepts/todo';
import { ConceptImplementation } from './runner';

export * from './caseTable';
export * from './concepts/fleet';
export * from './concepts/journals';
export * from './concepts/records';
export * from './concepts/todo';
export * from './runner';

/**
 * The concept implementations of the TypeScript side, by concept: the pilot `fleet`, the POM records and journals on the generated model, `todo` on
 * tom_aiom_ts_api's reader; the others come with the API's later modules. The cases of a concept missing here, or of
 * an operation its implementation does not run yet, are reported skipped.
 */
export function tsConceptImplementations(): ReadonlyMap<string, ConceptImplementation> {
    return new Map<string, ConceptImplementation>([
        ['fleet', new FleetConcept()],
        ...recordConcepts(),
        ...journalConcepts(),
        ['todo', new TodoConcept()],
    ]);
}
