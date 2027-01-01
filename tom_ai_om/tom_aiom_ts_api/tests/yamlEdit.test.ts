/**
 * The document edit of a YAML file (AIOMTSAPI-YE-*): the text stays as it was wherever the change does not reach —
 * comments, key order, blank lines, quoting, block scalars and the line breaks of long flow scalars.
 */

import test from 'node:test';
import assert from 'node:assert/strict';

import { editYamlText, mergeYamlText, pathOfPointer, pointerOf, YamlEditError } from '../src/yamlEdit';

const RECORD = [
    '# yaml-language-server: $schema=../../../.tom/json-schema/ai/quest.schema.json',
    'id: demo # the quest id',
    'type: workspace',
    'products:',
    '  - id: app',
    '    name: App',
    '    description: "The application, a long description written over',
    '      two lines by hand."',
    '    projects:',
    '      - app_core',
    '',
    '  - id: lib',
    '    name: Library',
    'flags: [a, b]',
    'notes: |',
    '  Kept as a block.',
    '',
].join('\n');

test('AIOMTSAPI-YE-1: a scalar is replaced where it stands; a comment after it stays', () => {
    assert.equal(
        editYamlText(RECORD, [{ op: 'set', path: ['id'], value: 'other' }]),
        RECORD.replace('id: demo # the quest id', 'id: other # the quest id'),
    );
});

test('AIOMTSAPI-YE-2: a key inserted into a list item goes after its last key; the rest is byte for byte', () => {
    assert.equal(
        editYamlText(RECORD, [{ op: 'set', path: ['products', 1, 'folder'], value: 'lib/folder' }]),
        RECORD.replace('    name: Library\n', '    name: Library\n    folder: lib/folder\n'),
    );
});

test('AIOMTSAPI-YE-3: an item appended to a block list; the blank line between items stays', () => {
    assert.equal(
        editYamlText(RECORD, [{ op: 'append', path: ['products', 0, 'projects'], value: 'app_ui' }]),
        RECORD.replace('      - app_core\n', '      - app_core\n      - app_ui\n'),
    );
});

test('AIOMTSAPI-YE-4: a key removed with its lines; a whole list item removed from its dash', () => {
    assert.equal(
        editYamlText(RECORD, [{ op: 'remove', path: ['type'] }]),
        RECORD.replace('type: workspace\n', ''),
    );
    assert.equal(
        editYamlText(RECORD, [{ op: 'remove', path: ['products', 1] }]),
        RECORD.replace('  - id: lib\n    name: Library\n', ''),
    );
});

test('AIOMTSAPI-YE-5: a flow list keeps its form; a new key at the end goes after a block scalar', () => {
    assert.equal(
        editYamlText(RECORD, [{ op: 'append', path: ['flags'], value: 'c' }]),
        RECORD.replace('flags: [a, b]', 'flags: [a, b, c]'),
    );
    assert.equal(
        editYamlText(RECORD, [{ op: 'set', path: ['key'], value: 'DM' }]),
        `${RECORD}key: DM\n`,
    );
});

test('AIOMTSAPI-YE-6: a whole value merged: only what differs is rewritten, list items matched by id', () => {
    const value = {
        id: 'demo',
        type: 'workspace',
        products: [
            { id: 'app', name: 'App', description: 'The application, a long description written over two lines by hand.', projects: ['app_core'] },
            { id: 'mid', name: 'Middle' },
            { id: 'lib', name: 'Library 2' },
        ],
        flags: ['a', 'b'],
        notes: 'Kept as a block.\n',
    };
    assert.equal(
        mergeYamlText(RECORD, value),
        RECORD.replace('  - id: lib\n    name: Library\n', '  - id: mid\n    name: Middle\n  - id: lib\n    name: Library 2\n'),
    );
});

test('AIOMTSAPI-YE-7: maps are created on the way to a new value; a YAML 1.1 word is quoted', () => {
    assert.equal(
        editYamlText('id: q\n', [{ op: 'set', path: ['issue_intake', 'add'], value: ['a/b'] }]),
        'id: q\nissue_intake:\n  add:\n    - a/b\n',
    );
    assert.equal(editYamlText('id: q\n', [{ op: 'set', path: ['state'], value: 'yes' }]), 'id: q\nstate: "yes"\n');
});

test('AIOMTSAPI-YE-8: the last key of a map removed leaves an empty map; a scalar replaced by a map', () => {
    assert.equal(editYamlText('a:\n  b: 1\nc: 2\n', [{ op: 'remove', path: ['a', 'b'] }]), 'a: {}\nc: 2\n');
    assert.equal(editYamlText('a: 1 # note\nc: 2\n', [{ op: 'set', path: ['a'], value: { x: 1 } }]), 'a:\n  x: 1\nc: 2\n');
});

test('AIOMTSAPI-YE-9: the file\'s indentation and unindented lists are kept in new text', () => {
    assert.equal(
        editYamlText('root:\n    a: 1\n', [{ op: 'set', path: ['root', 'b'], value: ['p', 'q'] }]),
        'root:\n    a: 1\n    b:\n        - p\n        - q\n',
    );
    assert.equal(
        editYamlText('list:\n- x\nroot:\n  a: 1\n', [{ op: 'set', path: ['root', 'b'], value: ['p'] }]),
        'list:\n- x\nroot:\n  a: 1\n  b:\n  - p\n',
    );
});

test('AIOMTSAPI-YE-10: an edit naming nothing is refused with its path; pointers round-trip', () => {
    assert.throws(
        () => editYamlText(RECORD, [{ op: 'remove', path: ['products', 5] }]),
        (e: unknown) => e instanceof YamlEditError && e.code === 'path' && e.pointer === '/products/5',
    );
    assert.throws(() => editYamlText('a: [\n', [{ op: 'set', path: ['a'], value: 1 }]), (e: unknown) => e instanceof YamlEditError && e.code === 'parse');
    assert.deepEqual(pathOfPointer('/products/0/a~1b'), ['products', 0, 'a/b']);
    assert.equal(pointerOf(['products', 0, 'a/b']), '/products/0/a~1b');
});

const PRODUCTS = [
    'type: folder',
    '# The products below.',
    'products:',
    '  - id: q5_a',
    '    name: Q5 A',
    '  # the second',
    '  - id: q5_b',
    '    name: Q5 B',
    'key: Q5',
    '',
].join('\n');

test('AIOMTSAPI-YE-11: a removed list item takes its attached comment; one separated by a blank line stays', () => {
    assert.equal(
        editYamlText(PRODUCTS, [{ op: 'remove', path: ['products', 1] }]),
        'type: folder\n# The products below.\nproducts:\n  - id: q5_a\n    name: Q5 A\nkey: Q5\n',
    );
    const separated = PRODUCTS.replace('  # the second\n', '  # the second\n\n');
    assert.equal(
        editYamlText(separated, [{ op: 'remove', path: ['products', 1] }]),
        'type: folder\n# The products below.\nproducts:\n  - id: q5_a\n    name: Q5 A\n  # the second\n\nkey: Q5\n',
    );
    // A trailing comment of the item before is on that item's line: it stays.
    assert.equal(
        editYamlText('list:\n  - a # about a\n  - b\n', [{ op: 'remove', path: ['list', 1] }]),
        'list:\n  - a # about a\n',
    );
});

test('AIOMTSAPI-YE-12: a removed key takes its attached comment; the file\'s leading comment block stays', () => {
    const once = editYamlText(PRODUCTS, [{ op: 'remove', path: ['products', 1] }]);
    assert.equal(editYamlText(once, [{ op: 'remove', path: ['products'] }]), 'type: folder\nkey: Q5\n');
    assert.equal(
        editYamlText('type: folder\n# The products below.\n\nproducts: []\nkey: Q5\n', [{ op: 'remove', path: ['products'] }]),
        'type: folder\n# The products below.\n\nkey: Q5\n',
    );
    assert.equal(
        editYamlText('# yaml-language-server: $schema=x.json\n# The record.\ntype: folder\nkey: Q5\n', [{ op: 'remove', path: ['type'] }]),
        '# yaml-language-server: $schema=x.json\n# The record.\nkey: Q5\n',
    );
});

test('AIOMTSAPI-YE-13: a set whose list drops items (matched by id) takes the dropped items\' attached comments', () => {
    const value = { type: 'folder', products: [{ id: 'q5_a', name: 'Q5 A' }], key: 'Q5' };
    assert.equal(mergeYamlText(PRODUCTS, value), 'type: folder\n# The products below.\nproducts:\n  - id: q5_a\n    name: Q5 A\nkey: Q5\n');
    const separated = PRODUCTS.replace('  # the second\n', '  # the second\n\n');
    assert.equal(
        mergeYamlText(separated, value),
        'type: folder\n# The products below.\nproducts:\n  - id: q5_a\n    name: Q5 A\n  # the second\n\nkey: Q5\n',
    );
});

test('AIOMTSAPI-YE-14: a removed key keeps the comments at its block\'s head that a blank line separates from its content', () => {
    // main's qrecfmt2 (QUESTPRO-8): the last product removed with its list, a comment above it separated by a blank
    // line stays where the list was, at the key's column.
    assert.equal(
        editYamlText('type: folder\nproducts:\n  # stays\n\n  - id: q5_a\n    name: Q5 A\nkey: Q5\n', [{ op: 'remove', path: ['products'] }]),
        'type: folder\n# stays\n\nkey: Q5\n',
    );
    // Up to the last blank line; the lines directly above the content go with the block.
    assert.equal(
        editYamlText('type: folder\nproducts:\n  # a\n\n  # b\n\n  # c\n  - id: q5_a\nkey: Q5\n', [{ op: 'remove', path: ['products'] }]),
        'type: folder\n# a\n\n# b\n\nkey: Q5\n',
    );
    assert.equal(
        editYamlText('type: folder\nproducts:\n  # attached\n  - id: q5_a\nkey: Q5\n', [{ op: 'remove', path: ['products'] }]),
        'type: folder\nkey: Q5\n',
        'an attached comment goes with the block',
    );
    assert.equal(
        editYamlText('root:\n  inner:\n    # kept\n\n    a: 1\n  other: 2\n', [{ op: 'remove', path: ['root', 'inner'] }]),
        'root:\n  # kept\n\n  other: 2\n',
        'at the removed key\'s own column',
    );
});
