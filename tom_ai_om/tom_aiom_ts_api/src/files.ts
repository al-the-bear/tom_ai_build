/** File helpers the writes share. */

import * as fs from 'fs';
import * as path from 'path';

/**
 * Writes [text] to [filePath] atomically: a temporary file beside it renamed over it (a link is written at its real
 * path, so the rename replaces the file, not the link).
 */
export function writeFileAtomic(filePath: string, text: string): void {
    let real = filePath;
    try {
        real = fs.realpathSync(filePath);
    } catch {
        // A new file: written where it is named.
    }
    fs.mkdirSync(path.dirname(real), { recursive: true });
    const temp = path.join(path.dirname(real), `.${path.basename(real)}.${process.pid}.${Date.now()}.tmp`);
    fs.writeFileSync(temp, text);
    try {
        fs.renameSync(temp, real);
    } catch (e) {
        fs.rmSync(temp, { force: true });
        throw e;
    }
}
