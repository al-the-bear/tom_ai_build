/**
 * The TypeScript driver of the Tom AI Object Models' conformance suite: reads the case tables
 * (`cases/<concept>_cases.json`), validates them and runs every case against the TypeScript side.
 */

import { ConceptImplementation } from './runner';

export * from './caseTable';
export * from './runner';

/**
 * The concept implementations of the TypeScript side, by concept. Empty until the first concept has a reader in
 * tom_aiom_ts_api; the cases of a concept missing here are reported skipped.
 */
export function tsConceptImplementations(): ReadonlyMap<string, ConceptImplementation> {
    return new Map();
}
