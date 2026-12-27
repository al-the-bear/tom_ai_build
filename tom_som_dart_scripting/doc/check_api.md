# The check API

A scripted check is a D4rt script over the SOM. It runs on the check API — the
`specSet` global a runner registers with `registerChecksApi` — and reports
findings by document path. This document describes the API, what a runner
does around a script, and how to write a check.

## What a runner does

1. Decode the document set (name → `SpecDocument`) and build a `ChecksApi`
   over it with the model the documents are read with.
2. Build the indexes (`buildIndexes()`): the items per class and the values
   per document, sorted by path. Without it the first script that needs an
   index builds it, and pays for it.
3. Create one `D4rt` interpreter and call `registerChecksApi(interpreter,
   api)` once.
4. For each configured check, set `currentCheck`, `currentSeverity` and
   `currentDocuments` (the documents it reads; empty: every one), then
   `interpreter.execute(source: script, positionalArgs: [params])`.
5. Read `api.findings`.

One interpreter for the whole set: it stays warm between scripts, and the
indexes are shared.

## The calls

All values are read with inline review marks accepted and trimmed.

| Call | Answers |
| --- | --- |
| `documentNames()` | The documents' names |
| `items(classId)` | The list items of the class whose section id is `classId` (`SVOPE`, `DAENT`, …) across the documents the check reads, in document order: maps `{doc, path, id, headline}` — `id` the effective section id |
| `field(doc, path, form, field)` | The form field `field` of form `form` below `path` (`'content'` for the item's own form); `form` `''` reads the item's prose. `''` when unset |
| `text(doc, path)` | Every value at or below `path`, joined by newlines |
| `names(classId, form, field)` | The values of a form field across the class's items, as a set; `field` `'id'` the items' section ids, `'headline'` their headlines |
| `find(text, pattern, [group])` | The matches of the pattern (multi-line) in the text: group `group` of each, in order |
| `report(doc, path, message)` | A finding of the running check at the path |

## Writing a check

- Import `package:tom_specs/checks_api.dart`; declare `void main(Map params)`.
- Keep project specifics in parameters: key prefixes, code shapes, verbs.
- Read registries once with `names`, then loop over `items`; let `find` match
  patterns instead of looping over characters in the script.
- Report a message that names what is wrong and where it should be.
