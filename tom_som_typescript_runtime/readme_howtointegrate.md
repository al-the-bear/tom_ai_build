# Integrating tom_som_typescript_runtime

`tom_som_typescript_runtime` is the generic, value-free TomSpecs object-model
runtime for TypeScript (Node.js). It has **zero external runtime dependencies**
(`typescript` and `@types/node` are dev-only) and is versioned to the TomSpecs
**model version** — the same version the typed facade `tom_som_typescript_v0`
reports. Pin both to that version so your document reads and writes match the
model the facade was generated from.

Most projects depend on the typed facade `tom_som_typescript_v0` (which pulls in
this runtime) rather than on the runtime directly. Depend on the runtime alone
only when you drive the generic API by section path.

Both packages ship compiled `dist/` — `*.js` (CommonJS) plus `*.d.ts`
declarations — so consumers get JavaScript to run and TypeScript types to check
against without compiling the SOM sources themselves.

## Quick start

```bash
npm install tom_som_typescript_runtime
```

```typescript
import { SpecDocument } from 'tom_som_typescript_runtime';

const doc = new SpecDocument();
doc.setContent('SBP/content', 'A unifying order platform.');
console.log(doc.content('SBP/content'));
```

## Dependency routes

### From npm

Add the runtime as a dependency:

```bash
npm install tom_som_typescript_runtime
```

or pin it in your `package.json`:

```json
"dependencies": {
  "tom_som_typescript_runtime": "^1.0.0"
}
```

### Git dependency

npm cannot install a sub-directory of a git repository directly, and the
runtime lives in a sub-directory of the mono-repo — so clone first, then
install by path:

```bash
git clone https://github.com/al-the-bear/tom_ai_build.git
npm install ./tom_ai_build/tom_som_typescript_runtime
```

A path install of an in-tree package runs `prepare`/`prepack` (`npm run
build`), so the compiled `dist/` is produced from source on install.

### Path / link (monorepo / vendored)

When the SOM projects sit alongside your code, link the runtime directly:

```bash
npm install ../tom_som_typescript_runtime
```

This is exactly how `tom_som_typescript_v0` consumes the runtime — via a
`file:../tom_som_typescript_runtime` dependency that resolves through
`node_modules`, keeping the generated facade source path-free and golden-stable.

## Embedded sections

A member annotated `@ContentType('Embedded', …)` (the release document's
dependency changes, `DEPCH`) holds a YAML value checked against a JSON Schema
(SOM §11.3 rule 7). Read it with `doc.embedded(path)`, write it with
`doc.setEmbedded(path, value, { model })` — canonical YAML, refused with a
`SpecEmbeddedException` when the schema does not accept it — and address one
entry with `doc.embeddedEntry(path, 'DEP-3', { model })`. A value is JSON with
every mapping a `Map` (plain objects are accepted). The schemas come from the
copies bundled with the runtime unless you pass a resolver, which every entry
point takes as `schemas` (`validateDocument`, `SpecEditor`,
`DocSpecsValidator`, `validateSpecDocument`, `yamlEncode` / `yamlDecode`,
`setEmbedded`):

```typescript
import { SpecEmbeddedBinding, SpecSchemaResolver, validateDocument } from 'tom_som_typescript_runtime';

const schemas = new SpecSchemaResolver({
  overrideDirs: ['/path/to/tom_binaries/schemas'], // <id>/<version>/<id>.schema.json, before the bundled copies
  baseDir: '/path/to/schema/folder',               // relative `schema:` paths
});
const findings = validateDocument(model, doc, { schemas });
doc.embeddedBinding = new SpecEmbeddedBinding(model, { schemas }); // every setContent of an embedded member checked
```

## Releases

A release is recorded in its release document `PRM` beside the release's
working copy of the Solution Blueprint. Put both in one `SpecDocumentSet`, read
the release with `SpecRelease.read(set)` (`null` without a `PRM`) and check it
with `releaseChecks(set, { atGate })`; `releaseLineFindings(releases)` checks a
product's releases together (versions, bases, one release in work per line).
The sections a change item changed carry its id as heading change ids:
`doc.setChanges(path, ['CHI-ITEM-3'])`, read with `doc.changes(path)`, checked
by `validateDocument` (`changesMalformed`):

```typescript
import { SpecDocumentSet, SpecRelease, releaseChecks } from 'tom_som_typescript_runtime';

const set = SpecDocumentSet.fromFragments(model, [
  ['tom_uam.sbp.tomspecs.yaml', blueprint],
  ['tom_uam.prm.tomspecs.yaml', prm],
]);
const release = SpecRelease.read(set);          // release?.changeItems, release?.dependencyChanges, ...
for (const f of releaseChecks(set, { atGate: true })) {
  console.log(String(f));                        // [prmDefectDetail] PRM/CHI-ITEM-LST-2/defectDetail escapeNote: ...
}
```

### Writing in a release

Once the release is in work, write its documents through a `SpecChangeWriter`:
`SpecChangeWriter.forRelease(doc, specReleaseOfPrm(model, prm), new
SpecChangeContext(['CHI-ITEM-3'], { author }), { model })` answers null when the
release writes plain (no release in work, the initial development, no change
set) and refuses a `released` or `withdrawn` one (`SpecChangeRefusal`,
`releasedFolder`, unless `allowReleased`). Every value it writes becomes a
release change mark naming the items (`{~~ 30 ~> 15 ~~}{@author …}{#CHI-ITEM-3}`)
and the section it belongs to collects them in its heading change ids. Hand the
writer to `SpecEditor` (`{ changes }`) or `SpecReviewAnnotations`
(`{ changeWriter }`), and pass the `SpecChangeContext` as `{ changes }` to
`deriveFields`, `backfill`, `prefill`, `renameId` and `SpecStripMerge.merge`.

### Creating a release folder

`createReleaseFolder(model, { product, version, kind, base, releases })` is
pure: it takes the base release's documents and its `PRM` as data
(`SpecReleaseFolderBase`) and answers what the new folder holds
(`SpecReleaseFolder`: the documents with their heading change ids stripped, the
new `PRM` with its release part and the base's open state), or throws a
`SpecReleaseFolderRefusal`. Reading the base folder and writing the new one is
the caller's; the clitool's `tomspecs :spec-release-create` is the Dart caller.

```typescript
import { SpecReleaseFolderBase, createReleaseFolder } from 'tom_som_typescript_runtime';

const folder = createReleaseFolder(model, {
  product: 'tom_uam',
  version: '1.2.0',
  kind: 'minor',
  base: new SpecReleaseFolderBase({ documents, prmName: 'tom_uam.prm.tomspecs.yaml', prm }),
});
// folder.documents (Map name -> SpecDocument), folder.prmName, folder.prm
```

### Ending a review round

`roundEnd(model, { prm, from, to, round, step, fromCommit, toCommit })` and
`compareSpecVersions(from, to, { model })` are pure functions: they take the
release document and the release's documents as they were at the round start
and as they are now (maps of file name to `SpecDocument`) and answer the
round's changes with their change items and attribution, the change report
(`report`, a DocSpecs `change-report/1.0` document) and the documents with
their release change marks removed (`cleaned`; none with `reportOnly`), or
throw a `SpecRoundEndRefusal`. Reading the documents at the round start (from
git), validating the report and writing the files are the caller's; the
clitool's `tomspecs :spec-round-end` is the Dart caller.

```typescript
import { roundEnd } from 'tom_som_typescript_runtime';

const end = roundEnd(model, {
  prm,
  from: new Map([['tom_uam.sbp.tomspecs.yaml', atRoundStart]]),
  to: new Map([['tom_uam.sbp.tomspecs.yaml', now]]),
  round: 'round-2',
  step: '03_review',
  fromCommit,
  toCommit,
});
// end.report (Markdown), end.changes, end.unattributedCount, end.cleaned
```

## Pinning the version

`tom_som_typescript_runtime` and `tom_som_typescript_v0` both carry the TomSpecs
model version. When you upgrade the model, regenerate the facade and move both to
the new matching version so the runtime, the facade, and your stored documents
stay in step. The runtime is hand-authored (never regenerated); only its version
is realigned to the model version by `tomspecs :som-generate`.

## Building from source

The runtime compiles with `tsc` (the pinned dev dependency). Build it, run the
conformance corpus, and dry-run the package from the project directory:

```bash
npm install          # brings the pinned tsc + @types/node
npm run build        # tsc → dist/ (compiled *.js + *.d.ts)
npm run conformance  # node dist/tests/conformance_runner.js → "OK: N checks passed"
npm pack --dry-run   # runs prepack (build) and lists the tarball payload
```

`npm pack` triggers `prepack` (`npm run build`) so the shipped `dist/` is always
freshly compiled. `npm pack --dry-run` lists exactly what a published tarball
would contain (the compiled `dist/src/` plus the docs and license).
