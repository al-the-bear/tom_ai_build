/**
 * The TypeScript driver of the Tom AI Object Models' conformance suite: reads the case tables
 * (`cases/<concept>_cases.json`), validates them and runs every case against the TypeScript side.
 */

import { CorpusWalkConcept } from './concepts/corpusWalk';
import { QuestTreeConcept } from './concepts/questTree';
import { FleetConcept } from './concepts/fleet';
import { journalConcepts } from './concepts/journals';
import { recordConcepts } from './concepts/records';
import { TodoConcept } from './concepts/todo';
import { ConceptImplementation } from './runner';

export * from './caseTable';
export * from './concepts/corpusWalk';
export * from './concepts/questTree';
export * from './concepts/fleet';
export * from './concepts/journals';
export * from './concepts/records';
export * from './concepts/todo';
export * from './runner';

/**
 * The concept implementations of the TypeScript side, by concept: the pilot `fleet`, the POM records and journals on the generated model, `todo` and
 * `todo_corpus_walk` and `todo_quest_tree` on tom_aiom_ts_api; the others come with the API's later modules. The cases of a concept missing here, or of
 * an operation its implementation does not run yet, are reported skipped.
 */
export function tsConceptImplementations(): ReadonlyMap<string, ConceptImplementation> {
    return new Map<string, ConceptImplementation>([
        ['fleet', new FleetConcept()],
        ...recordConcepts(),
        ...journalConcepts(),
        ['todo', new TodoConcept()],
        ['todo_corpus_walk', new CorpusWalkConcept()],
        ['todo_quest_tree', new QuestTreeConcept()],
    ]);
}
