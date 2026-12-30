/**
 * The TypeScript driver of the Tom AI Object Models' conformance suite: reads the case tables
 * (`cases/<concept>_cases.json`), validates them and runs every case against the TypeScript side.
 */

import { FleetConcept } from './concepts/fleet';
import { ConceptImplementation } from './runner';

export * from './caseTable';
export * from './concepts/fleet';
export * from './runner';

/**
 * The concept implementations of the TypeScript side, by concept: the pilot `fleet` on the generated model; the
 * others come with tom_aiom_ts_api's readers. The cases of a concept missing here are reported skipped.
 */
export function tsConceptImplementations(): ReadonlyMap<string, ConceptImplementation> {
    return new Map<string, ConceptImplementation>([['fleet', new FleetConcept()]]);
}
