/**
 * The TypeScript API of the Tom AI Object Models: the readers and writers of the workspace's files, on the generated
 * model tom_aiom_ts. Hand-written; no reader exists yet.
 */

import { AIOM_FORMAT_MAJOR } from 'tom_aiom_ts';

/** The major version of the object models this API works with: the generated model's. */
export const SUPPORTED_FORMAT_MAJOR: number = AIOM_FORMAT_MAJOR;

/** Whether this API can work with a workspace whose files are of the major version `found`. */
export function canWorkWith(found: number): boolean {
    return found === SUPPORTED_FORMAT_MAJOR;
}
