/**
 * The few YAML shapes a todo file holds, written the way the workspace's tools write them — for the keys an edit
 * changes, and nothing else. The logic of `tom_todo_model`'s `yaml_lines.dart` (decision DP-part-ts-api-3), so a
 * TypeScript write gives the same bytes as the Dart one.
 *
 * A string is written plain only when no YAML reader could take it for anything else: the workspace's validator reads
 * YAML 1.1, which turns an unquoted `2026-10-11` into a date and an unquoted `yes` into a boolean.
 */

/** The newline a file uses: CRLF when most of its line breaks are CRLF. */
export function yamlNewlineOf(text: string): string {
    const crlf = text.split('\r\n').length - 1;
    const lf = text.split('\n').length - 1;
    return crlf * 2 > lf ? '\r\n' : '\n';
}

const numberLike = /^[-+]?(\.?[0-9]|0x|0o|\.inf|\.nan)/i;
const reserved = new Set(['true', 'false', 'yes', 'no', 'on', 'off', 'y', 'n', 'null', '~', '']);
const indicatorStart = /^[-?:,[\]{}#&*!|>'"%@`]/;

/** [value] as a one-line YAML scalar: plain when that reads back as the same string in YAML 1.1 and 1.2. */
export function yamlScalar(value: string): string {
    const plain =
        value.length > 0 &&
        value.trim() === value &&
        !reserved.has(value.toLowerCase()) &&
        !numberLike.test(value) &&
        !indicatorStart.test(value) &&
        !value.includes(': ') &&
        !value.includes(' #') &&
        !value.endsWith(':') &&
        ![...value].some((c) => c.charCodeAt(0) < 0x20 || c.charCodeAt(0) === 0x7f);
    return plain ? value : doubleQuoted(value);
}

function doubleQuoted(value: string): string {
    let out = '"';
    for (const ch of value) {
        const code = ch.codePointAt(0) as number;
        switch (code) {
            case 0x22:
                out += '\\"';
                break;
            case 0x5c:
                out += '\\\\';
                break;
            case 0x0a:
                out += '\\n';
                break;
            case 0x0d:
                out += '\\r';
                break;
            case 0x09:
                out += '\\t';
                break;
            default:
                out += code < 0x20 || code === 0x7f ? `\\x${code.toString(16).padStart(2, '0')}` : ch;
        }
    }
    return `${out}"`;
}

/** Whether [value] can be a literal block: it has line breaks, and no line needs an indentation or trailing care. */
function literalBlock(value: string): boolean {
    if (!value.includes('\n') || value.includes('\r')) return false;
    const lines = value.split('\n');
    if (lines[0].startsWith(' ') || lines[0] === '') return false;
    return !lines.some((l) => l.endsWith(' ') || l.includes('\t'));
}

/** Whether [value] is a mapping (a plain object), not a list or a scalar. */
function isMapping(value: unknown): value is Record<string, unknown> {
    return value !== null && typeof value === 'object' && !Array.isArray(value);
}

/**
 * The text of `key: value`, at column [indent], ending in [nl]. A nested collection is indented two further, the
 * shape the workspace's todo files use.
 */
export function yamlEntry(key: string, value: unknown, indent: number, nl: string): string {
    return `${' '.repeat(indent)}${key}:${yamlValue(value, indent, nl)}`;
}

function yamlValue(value: unknown, indent: number, nl: string): string {
    if (value === null || value === undefined) return ` null${nl}`;
    if (typeof value === 'string') {
        if (!literalBlock(value)) return ` ${yamlScalar(value)}${nl}`;
        // Strip (`|-`) without a final line break, clip (`|`) with one, keep (`|+`) with blank lines after it.
        const chomp = value.endsWith('\n\n') ? '+' : value.endsWith('\n') ? '' : '-';
        const body = value.endsWith('\n') ? value.slice(0, -1) : value;
        let out = ` |${chomp}${nl}`;
        for (const line of body.split('\n')) {
            out += line === '' ? nl : `${' '.repeat(indent + 2)}${line}${nl}`;
        }
        return out;
    }
    if (Array.isArray(value)) {
        if (value.length === 0) return ` []${nl}`;
        return nl + value.map((item) => yamlListItem(item, indent + 2, nl)).join('');
    }
    if (isMapping(value)) {
        const entries = Object.entries(value);
        if (entries.length === 0) return ` {}${nl}`;
        return nl + entries.map(([k, v]) => yamlEntry(k, v, indent + 2, nl)).join('');
    }
    if (typeof value === 'boolean' || typeof value === 'number') return ` ${String(value)}${nl}`;
    return ` ${yamlScalar(String(value))}${nl}`;
}

/**
 * One `- item` of a block sequence whose dashes sit at column [indent]. A map item puts its first key on the dash
 * line and the rest under it, as every todo in the workspace is written.
 */
export function yamlListItem(item: unknown, indent: number, nl: string): string {
    const pad = ' '.repeat(indent);
    if (isMapping(item) && Object.keys(item).length > 0) {
        let out = '';
        let first = true;
        for (const [k, v] of Object.entries(item)) {
            const entry = yamlEntry(k, v, indent + 2, nl);
            out += first ? `${pad}- ${entry.slice(indent + 2)}` : entry;
            first = false;
        }
        return out;
    }
    return `${pad}-${yamlValue(item, indent, nl)}`;
}

const schemaComment = /^#\s*yaml-language-server:\s*\$schema=(\S+)/m;

/** The schema [text] names in a `# yaml-language-server: $schema=` comment, or null when it names none. */
export function yamlSchemaRefOf(text: string): string | null {
    return schemaComment.exec(text)?.[1] ?? null;
}

const schemaLine = /^#\s*yaml-language-server:\s*\$schema=(\S+)/;

/**
 * The schema a `# yaml-language-server: $schema=` comment names among the leading comment lines of [text] (before its
 * first YAML line), or null: a schema comment further down is no header a new sibling takes over.
 */
export function yamlLeadingSchemaRefOf(text: string): string | null {
    for (const raw of text.split('\n')) {
        const line = raw.replace(/\r$/, '');
        if (line.trim() === '') continue;
        if (!line.startsWith('#')) return null;
        const m = schemaLine.exec(line);
        if (m !== null) return m[1];
    }
    return null;
}
