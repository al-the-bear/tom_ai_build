/**
 * The `fleet` concept (`.tom/fleet.yaml`, the FOM) on the TypeScript side: read with the generated `FleetFile` of
 * tom_aiom_ts. A writer comes with tom_aiom_ts_api's readers and writers; until then the round-trip and edit cases of
 * the concept are not run.
 */

import { AiomFormatError, FleetFile } from 'tom_aiom_ts';
import { parse } from 'yaml';

import { CaseEdit } from '../caseTable';
import { ConceptDocument, ConceptImplementation, ConformanceRejection } from '../runner';

/** The fleet file's reader. */
export class FleetConcept implements ConceptImplementation {
    read(text: string): ConceptDocument {
        let json: unknown;
        try {
            json = parse(text);
        } catch (e) {
            throw new ConformanceRejection('parse', '', (e as Error).message);
        }
        let fleet: FleetFile;
        try {
            fleet = FleetFile.fromJson(json);
        } catch (e) {
            if (e instanceof AiomFormatError) { throw new ConformanceRejection(e.code, e.path, e.detail); }
            throw e;
        }
        const issues = fleet.validate();
        if (issues.length > 0) { throw new ConformanceRejection(issues[0].code, issues[0].path, issues[0].message); }
        return {
            toJson: () => fleet.toJson(),
            applyEdit: (_edit: CaseEdit) => { throw new Error('the fleet file has no writer yet'); },
            write: () => { throw new Error('the fleet file has no writer yet'); },
        };
    }
}
