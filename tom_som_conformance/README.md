# tom_som_conformance — the nine-language SOM parity harness

> **Cross-references.**
> [`tom_specs_model/doc/som_multiplatform_spec_model.md`](../tom_specs_model/doc/som_multiplatform_spec_model.md)
> is the authority for the Spec Object Model these assets hold to account — the
> validation, editing and scripting tiers the corpus enforces (SOM §9, SOM §14,
> SOM §15), the discoverable metadata surfaces (SOM §8), the golden-harness
> contract (SOM §19) and packaging (SOM §17).
> [`tom_specs_model/doc/som_toolchains.md`](../tom_specs_model/doc/som_toolchains.md)
> owns the per-language toolchains a full run needs, and
> [`tom_ai/ai_build/tom_core_codespecs/doc/codespecs_mapping.md`](../tom_core_codespecs/doc/codespecs_mapping.md) §1.1.1
> the Phase-4 extract contract the newest corpus tier pins. This README is the
> catalogue of *what these assets are and how to run them*; those documents own
> *what the nine implementations must do* and *why*.

Cross-language conformance assets for the nine SOM runtimes and the generated
`tom_som_<lang>_v0` facades — one shared sample set, one shared corpus, and one
golden harness.

## Where this fits

The TomSpecs Spec Object Model is a single Dart-authored model of what a
specification document may contain, generated out into **nine languages** —
Dart, Python, Java, JavaScript, TypeScript, Go, Rust, C and C++ — as a pair of
packages each: a hand-authored generic `tom_som_<lang>_runtime` and a
generator-emitted typed `tom_som_<lang>_v0` facade. Eighteen packages written by
nine different sets of hands, all claiming to implement the same contract, is a
claim nobody can hold in their head. This repository is where that claim is
*tested* rather than asserted. Everything in it is deliberately
**language-agnostic** — no Dart types, no Python idioms, just documents, JSON
case tables and shell drivers — because an asset that favoured one language
would quietly grade that language's port more gently than the other eight. It is
not a package: nothing depends on it, nothing imports it, and it ships nowhere.
It is the evidence that the eighteen packages that *do* ship agree.

## Overview

The harness answers one question — *do the nine language APIs behave
identically?* — with two independent mechanisms, because neither alone is
sufficient.

The **golden harness** proves agreement by *byte comparison*. Each
`tom_som_<lang>_v0` package ships a golden generator that loads the same shared
Meridian sample and writes a canonical, line-oriented reading of it through
every access path the facade offers. The nine logs are then compared as raw
bytes. This is a very strong proof over a bounded slice: within what the Meridian
sample carries, a single differing character anywhere in nine independent
implementations fails the run.

The **corpus** proves agreement by *demand*. A committed case table stating an
expected result is what forces a runtime to implement the behaviour at all — a
case expecting a code a runtime does not emit fails that runtime's own
conformance runner. The trap this exists to close is the one the golden harness
cannot see: a construct that no table asks about is not weakly covered, it is
**invisible**, and nine runners then agree byte-for-byte about a question none of
them was ever asked. That failure is not hypothetical — it has cost several
rounds, and each recovery added a tier. So the corpus itself is guarded: an
enum-coverage test diffs every contract enumeration against its table, which
makes adding a constant the act that demands its case.

Around those two sit the sample gates (every reachable model structure must be
instantiated by some sample, and every sample must still decode), the aggregate
suite driver (all eighteen hand-authored test suites, run together, so none can
sit red unnoticed), and the parity gate (`testkit :parity`), which settles the
one question the other gates cannot: whether a table is actually *read* by all
nine runners.

## Features

### Gates

| Gate | Entry point | Goes red when |
| --- | --- | --- |
| Instantiation coverage | rule `som.sample-coverage` ([`tool/check_sample_coverage.dart`](tool/check_sample_coverage.dart)) | a model structure exists that no sample instantiates |
| Sample decode | rule `som.sample-decode` ([`tom_som_dart_v0/tool/verify_samples.dart`](../tom_som_dart_v0/tool/verify_samples.dart)) | a committed sample no longer decodes through the typed loader |
| Golden byte-identity | the `golden:` section of [`tom_som_dart_v0/buildkit.yaml`](../tom_som_dart_v0/buildkit.yaml) (`testkit :test --family golden` there) | any of the nine logs differs from the Dart reference by one byte |
| Corpus load-bearing | `testkit :parity` in `tom_som_dart_runtime` (the parity table of its `conformance:` section) | a deliberately broken expectation leaves any runner green |
| Corpus copies | rule `som.corpus-copies` ([`tool/check_corpus_copies.dart`](tool/check_corpus_copies.dart)) | a fixture copied into a published package has drifted from the corpus it came from |
| Enum coverage | [`tom_som_dart_runtime/test/enum_coverage_test.dart`](../tom_som_dart_runtime/test/enum_coverage_test.dart) | a contract enum carries a constant no corpus table exercises |
| Aggregate suites | `testkit :test` over the eighteen packages, and `buildkit :check` over `tom_ai/ai_build` | any test of the eighteen suites, any sample/corpus rule fails |
| Packaging sweep | the nine `buildFromSource` commands (SOM §17) | a facade regenerates with churn, or a language fails to build or pack |

Every gate is *ratcheted* rather than advisory: each has a committed expectation
file or a byte-exact reference, so closing a gap is what makes the gap
un-reopenable.

## Quick start

```bash
# From tom_ai/ai_build: everything hand-authored in the eighteen SOM packages,
# the formatter checks included. A runner whose program is missing is skipped
# with the reason stated; non-zero exit on any failure.
testkit -p 'tom_som_*_runtime' -p 'tom_som_*_v0' :test --family none

# The sample/corpus gates (rules som.*; their verdicts are cached).
buildkit :check --path tom_ai/ai_build --rule som

# The nine-way byte-identity proof (in tom_som_dart_v0; needs the nine toolchains).
testkit :test --family golden
# → golden/<lang>.log for all nine, each recorded as `golden > <lang>`, passed
#   when it is byte-identical to golden/dart.log
```

## Usage

### Cross-language golden harness (SOM §19)

Each `tom_som_<lang>_v0` project ships a golden generator that loads the shared
Meridian sample and emits a canonical, deterministic reading of *essentially
every section* through the generic string-path API, the typed facade, **and** the
generated metadata tree — then validates the sample's markdown against the
facade's generated DocSpecs schema:

| Language | Generator |
| --- | --- |
| Dart (reference) | [`tom_som_dart_v0/tool/golden_log.dart`](../tom_som_dart_v0/tool/golden_log.dart) |
| Python | [`tom_som_python_v0/tool/golden_log.py`](../tom_som_python_v0/tool/golden_log.py) |
| JavaScript | [`tom_som_javascript_v0/tool/golden_log.js`](../tom_som_javascript_v0/tool/golden_log.js) |
| TypeScript | [`tom_som_typescript_v0/tool/golden_log.ts`](../tom_som_typescript_v0/tool/golden_log.ts) |
| Go | [`tom_som_go_v0/tool/golden_log.go`](../tom_som_go_v0/tool/golden_log.go) |
| Java | [`tom_som_java_v0/tool/GoldenLog.java`](../tom_som_java_v0/tool/GoldenLog.java) |
| Rust | [`tom_som_rust_v0/examples/golden_log.rs`](../tom_som_rust_v0/examples/golden_log.rs) |
| C | [`tom_som_c_v0/tool/golden_log.c`](../tom_som_c_v0/tool/golden_log.c) |
| C++ | [`tom_som_cpp_v0/tool/golden_log.cpp`](../tom_som_cpp_v0/tool/golden_log.cpp) |

The log format is defined once in the Dart generator (the reference) and
mirrored verbatim by the other eight. It is intentionally line-oriented,
LF-terminated, ASCII-path, and value-escaped so it compares byte-for-byte
across languages regardless of their native string/collection types. The format
is versioned by a `FORMAT <n>` marker and has grown additively — `FORMAT 3`
added stored headlines (YRD3), `FORMAT 5` typed role fields (YRD6), `FORMAT 6`
typed non-String form fields, `FORMAT 7` the meta-form `enumValues` column
(YRD7), `FORMAT 8` the stored `codeSpec` member, `FORMAT 9` the meta-form
`refersTo` column (csrb3), and `FORMAT 10` the `docspecs-invalid` section.
**All nine generators are at FORMAT 10** and the
harness is byte-identity green. Each log carries these sections, all
model-derived so the lines are byte-identical across languages even though the
accessor *names* differ:

| Section | Content |
| --- | --- |
| `generic-content` / `generic-forms` / `generic-lists` | Every content leaf, form field, and list container read through the generic string-path API (`SpecDocument`). |
| `typed` | A curated facade traversal (`.path` / `.content`), each read asserted equal to the generic read. |
| `typed-form` | Typed non-String form members (int / bool / enum, FORMAT 6) read through the facade and asserted against the generic form store after boundary canonicalisation (int → decimal, bool → `true`/`false`, enum → constant name). |
| `meta` | The generated metadata tree resolved by path (`metaTree.byPath`), emitting each node's `kind` / `sectionId` / `contentHelp` / `comment` / `docComment`. |
| `meta-nav` | Dot-notation navigation accessors (`d00SolutionBlueprint.introductionAndScope.goals`), asserted to resolve to the same node instance `byPath` finds. |
| `meta-id` | Hoisted-id accessors (`SBP`, `SBP.RVENT_REVS_LST.item(0)`), asserted to agree with the dot-notation position. |
| `docspecs` | The sample's markdown validated against the facade's generated DocSpecs schema — root id, warning count, violation count. |
| `docspecs-invalid` | [`samples/invalid_demo_document.tomspecs.md`](samples/invalid_demo_document.tomspecs.md) validated against [`corpus/docspecs_schema.yaml`](corpus/docspecs_schema.yaml) (FORMAT 10) — the same three counters plus the rule-vocabulary size and the number of distinct rules reached, then **one `DV` line per violation**. This is the only section that puts the per-violation emission under byte comparison; see "The invalid companion fixture" in [`samples/README.md`](samples/README.md). |

Each generator is itself a test: it asserts the typed reads equal the generic
reads, the metadata-tree nav/id accessors resolve to the same nodes `byPath`
finds, and the schema validates — so a facade/runtime divergence aborts with a
non-zero exit instead of emitting a silently-wrong log.

**Live-document durability guard (YRD8).** The shared Meridian sample *is* the
live-document conformance case: the Dart reference golden reads it end to end —
`generic-*` (round-trip bytes), `docspecs` (validation), and `meta-*` (node
operations). Because `golden/` is git-ignored (regenerated on demand), a
committed Dart test group — `shared sample: live-document case durability
(YRD8 / dsa7)` in
[`tom_som_dart_v0/test/generated_v0_test.dart`](../tom_som_dart_v0/test/generated_v0_test.dart) —
pins those three guarantees (decode→encode→decode stability, clean schema
validation, byPath/nav/id node identity) so a regression fails `dart test`
without needing a full nine-toolchain golden run. **Every runtime carries the
same guard** (dsa8–dsa15): a `testLiveDocumentCase` (or language idiom, e.g. Go
`TestLiveDocumentCase`, Rust `live_document_case`, C/C++/Python
`test_live_document_case`) in each `tom_som_<lang>_v0` test suite pins the same
guarantees, so a per-language regression fails that language's own test
suite — not only the aggregate golden comparison.

Each guard carries a **fourth** assertion, and it is the one guarantee in the
group that has no golden section behind it: the sample also validates cleanly on
the **instance tier** (`validateDocument`, SOM §9). A golden section could not
carry it — over a valid sample it would only ever report zero, which is the same
reason the `docspecs` golden needed the separate `invalid_demo_document.tomspecs.md`
companion. The two validation tiers are disjoint questions — the `docspecs`
golden section asks whether every *required section* is present,
`validateDocument` asks whether the *values* are well-formed (field kinds, form
keys, list minima, `refersTo` resolution) — and neither implies the other, which
is why the sample was schema-clean for a long time while carrying twelve
instance-tier violations. The sample's builder
([`tom_som_dart_v0/tool/build_shared_sample.dart`](../tom_som_dart_v0/tool/build_shared_sample.dart))
gates on both tiers, and the committed tests repeat the second gate because the
sample is *committed*: a hand-edit or a merge can reach it without anyone
re-running the builder.

#### Running

```bash
# In tom_som_dart_v0: write all nine logs and assert byte-identity (needs the
# nine toolchains):
testkit :test --family golden
```

The `golden:` section of [`tom_som_dart_v0/buildkit.yaml`](../tom_som_dart_v0/buildkit.yaml)
names the nine writers (each with its build steps and the program it `needs:`)
and `dart` as the reference. testkit compares raw bytes (not decoded text), so a
stray CR, BOM, or trailing-newline difference is caught; each language is a test
of its own (`golden > <lang>`), its writer's output kept in
`testlog/families/`. A green run proves all nine language APIs yield exactly the same
reading of the same specification — within the bound stated next.

##### The parity claim's bound

**The proof is about agreement, never about coverage of the ports.** Everything
in this section bounds how far the nine planes are shown to *agree*; none of it
can see a capability only one plane has, because there is nothing shared for the
others to disagree with. That complementary question — does every capability the
contract names reach all nine runtimes? — is asked by
[`tomspecs :som-parity`](../tom_specs_clitool/bin/tomspecs.dart),
which reads the corpus for the contract vocabulary and each runtime's own
sources for what it carries, with accepted asymmetries committed in
`tool/som_parity_exceptions.yaml`.

Its first run reported one token, `discriminatorField`, and running that to
ground is worth recording because the answer was **not** a missing capability.
All nine planes implement the `@OneOf`/`@Case` closed choice and each resolves
the annotation's `discriminator` argument where it validates; Dart additionally
caches the *resolved* field on a review class for the two Flutter apps to
display, which a read/validate plane has no caller for. The token had entered
the vocabulary as document content — a sample document has a form field *named*
`discriminatorField` — and matched Dart's same-named member by coincidence. That
is the shape of false positive this check can produce, and the manifest entry
records it.

The nine-way byte-identity proof extends exactly as far as what the golden
generators load — **the Meridian sample** — plus the shared corpus, and no
further. Within that slice the proof is exact: every value the Meridian sample
carries is read identically nine ways, byte for byte. Outside it, a construct
is proven to a **weaker, tiered** degree, because the sample set is wider than
the harness's diet:

- **Instantiated somewhere in the sample set, Dart-decoded.** The samples
  under [`samples/`](samples/) together instantiate the *full* SBP-reachable
  model — the `sample_coverage` gate
  ([`tool/check_sample_coverage.dart`](tool/check_sample_coverage.dart), the
  rule `som.sample-coverage` of `buildkit :check`) walks the model
  meta
  ([`tom_som_dart_v0/meta/spec_model.meta.json`](../tom_som_dart_v0/meta/spec_model.meta.json))
  from the `D00SolutionBlueprint` root and holds both metrics (instantiated list
  structures, instantiated section ids, where *instantiated* means the id
  appears as a mapping key in some `samples/*.tomspecs.yaml`, never in prose)
  against the committed remaining set in
  [`tool/sample_coverage_manifest.yaml`](tool/sample_coverage_manifest.yaml),
  which is **empty**: full instantiation coverage, ratcheted — a structure
  added to the model without a sample instantiating it goes red. Every sample
  also decodes through the typed Dart loader (the `sample_decode` gate,
  [`tom_som_dart_v0/tool/verify_samples.dart`](../tom_som_dart_v0/tool/verify_samples.dart))
  **and validates at the instance tier** (the `sample_validate` gate,
  [`tom_som_dart_v0/tool/validate_samples.dart`](../tom_som_dart_v0/tool/validate_samples.dart)):
  decoding is not validity, and a sample can decode cleanly while naming a
  route, message key, error code or step that nothing declares. A sample
  excused from the instance tier is named in that tool's `coverageOnly` map
  with its reason — none is, today. Every sample also satisfies its root's
  **DocSpecs schema** with no finding (the `sample_schema` gate, which runs
  [`tomspecs :spec-validate`](../tom_specs_clitool/bin/tomspecs.dart)
  — all three tiers — on each, and on the committed markdown rendition of the
  Meridian document, so importing a rendition stays the inverse of rendering it).
  The exercise sample reaches every model shape,
  so a section kind no document can write validly fails here, not in a
  project. That is a *single-language* guarantee: the structure round-trips in Dart, and
  exists in all nine ports — the generators compile against it — but is not
  proven to behave identically in the other eight.
- **Loaded by the golden harness, byte-compared nine ways.** Only what the
  Meridian sample (and the corpus tables) exercise gets this. Joining the
  harness is a per-sample opt-in: widening the parity bound means pointing the
  nine golden generators at a further sample and regenerating, not growing
  `samples/` — the coverage gate counts a new sample the moment it lands, the
  harness never does on its own.

Coverage and parity are therefore different quantities and only the second is
the parity bound. Full instantiation coverage (the empty manifest) closes the
worst gap the old bound statement named — no reachable structure is
uninstantiated and undecoded — but a structure instantiated only outside the
Meridian sample can still be wrong in one non-Dart language while the golden
logs stay green, because the logs never mention it. SOM §19 states the
coverage rule from the model's side.

**This subsection is the canonical statement of the bound.** Release-facing
wording that claims nine-way parity must cite it rather than restating the
numbers — one sentence, one place, not nine copies that drift apart.

##### The nine generators move together

The nine generators are always at the **same** `FORMAT` revision — there is no
tolerated lag. Raising the format is therefore one indivisible change: add the
capability to all nine `tom_som_<lang>_runtime` packages, teach the nine
meta-emitters to emit it, lift the nine golden generators, and re-run
the golden family until the comparison is green again. Because all nine
logs are byte-identical, any mismatch is a genuine regression rather than a
known lag.

The Dart generator is the reference: write the new column there first, verify
its output, then mirror it verbatim into the other eight. A column that is empty
for every field proves nothing, so a format bump also adds (or re-targets) a
sample call that exercises the new column with real values — `FORMAT 9`
introduced its third `metaForm` call on `SCTREN-TRAN-LST` for exactly that
reason: four reference fields, one of them naming two registries.

##### The nine validators move together too — and the corpus is what enforces it

Same rule, different mechanism. Every instance-tier validation check is
nine-language (SOM §9), and what *forces* a runtime to implement one is a case
in [`corpus/validation_cases.json`](corpus/validation_cases.json): a case
expecting a code a runtime does not emit fails that runtime's own conformance
runner.

The converse is the trap, and it is not obvious. A code with **no** case is not
weakly covered — it is **invisible**, and nine runners then agree byte-for-byte
about a question none of them was ever asked. That is not hypothetical: two
codes stayed Dart-only for two rounds while this harness reported nine-way
parity, because the corpus carried no `refersTo` declaration and no `@OneOf`
group to exercise them with.

So the corpus must exercise **every** `SpecValidationCode`. The Dart conformance
test derives the covered set from the committed `validation_cases.json` and
diffs it against `SpecValidationCode.values`, which makes adding an enum
constant the very act that demands its corpus case. Adding a check is therefore
one indivisible change, exactly like a format bump: implement it in all nine
runtimes in the same phase with the same message text, and add the case that
proves it.

##### …and so does the DocSpecs tier (SOM §14)

The SOM §14 DocSpecs tier is a **second, separate** rule vocabulary — the
`DocSpecsViolationRule` constants (the plain layout's rules, the seven
embedded-YAML rules among them), not the instance tier's
`SpecValidationCode` — and it is nine-language for the same reason. Its corpus
is a pair:

| File | Role |
| --- | --- |
| [`corpus/docspecs_schema.yaml`](corpus/docspecs_schema.yaml) | The shared schema **input** — one schema whose features exist to provoke every rule of the vocabulary (a `max-text-length`, a `min-count: 2` container, a required form field with a pattern check, embedded YAML section types, …). |
| [`corpus/docspecs_cases.json`](corpus/docspecs_cases.json) | One case per rule: the invalid markdown plus the `rule` / `sectionId` / `line` triples the reference produces. |
| [`samples/invalid_demo_document.tomspecs.md`](samples/invalid_demo_document.tomspecs.md) | The golden tier's counterpart to the cases file — one document violating every rule of the vocabulary at once — the seven embedded-YAML rules through its embedded sections — against the *same* schema. Read only by the nine golden generators, not by the runtime runners. |

Three things about the table are deliberate:

- **The expectations are computed, not transcribed.** SOM §14 names the Dart
  triples as the golden reference, so `UPDATE_CORPUS=1` runs the reference
  validator to produce them. A hand-typed line number would be a second,
  drift-prone source of truth.
- **`message` is not carried.** It is prose; pinning it across nine languages
  would make a reword a nine-package change for no contractual gain.
- **Each runtime's coverage gate reads its own vocabulary**, never a hand-kept
  list — Dart and Python from their enum, JavaScript and TypeScript from the
  frozen rule object, and the constant-based ports from an enumerable
  declaration in the runtime itself (`DocSpecsAllRules`, `ALL_RULES`,
  `DOCSPECS_ALL_RULES`, `kDocSpecsAllRules`). Adding a rule is then the very act
  that demands its case.

The golden's `docspecs` section reads a **valid** sample, so it could not cover
this: before the table existed, all eleven rules were unexercised and the nine
logs agreed byte-for-byte about a question none of them had been asked. Wiring
the table immediately found three ports (JavaScript, TypeScript, Go) reporting
the schema *type name* instead of the containing section's id on the three
cardinality rules.

The `docspecs-invalid` golden section (FORMAT 10) is the **third** row above and
does **not** make the cases table redundant — the two tiers exercise different
code. The cases table drives each *runtime's* conformance runner; the golden
section drives each *v0 generator's* hand-ported `DV` emit line, which is a
separate file reading the violation through a separate accessor. That gap was
not hypothetical: the JavaScript generator read `v.rule.name` against a runtime
that models the vocabulary as frozen string constants, and emitted `DV
undefined` — a defect the passing cases table could not see, because the valid
sample meant the line had never once executed.

##### …and so does the schema id a rendition declares (SOM §11.1)

A rendition's first line declares its DocSpecs schema, `<!-- docspec:
<schema id>/<version> -->`, and the id is derived from the document's title in
every runtime (`kebabCase`). The shipped schema folders are named by the
generator from the same title. When the two rules differed, a title holding
`&` gave `architecture--technology-specification` in the renditions and
`architecture-technology-specification` in the schemas, and five renditions of
a real specification declared a schema nothing held.

| File | What it pins |
| --- | --- |
| [`corpus/schema_id_cases.json`](corpus/schema_id_cases.json) | The schema id of a title: the model's root titles (five hold `&`), the demo title, and the edges — an underscore, a hyphen kept, punctuation at the ends, digits, a non-ASCII letter. |

The other half of the agreement is held in `tom_specs_clitool`'s schema
generator test: every root title of the generated meta must give the id of a
schema the generator writes.

##### The reading notation

The DocSpecs tier also carries the reading notation's nine findings (the DocSpecs
specification's *Reading Notation* section, RN-10: `unclosedDiv` …
`rejectedBlock`), reported by the notation scanner of every runtime. They have
a table of their own, [`corpus/notation_cases.json`](corpus/notation_cases.json),
which all nine runners run:

- `cases`: one text value each, scanned with `scanNotation(text, tomSpecs)`,
  with the expected elements (type, kind, classes, id, attributes, citation
  shape, offsets, lines, the `source` and `content` slices, nested `children`)
  and findings (code, severity, line);
- `validatorCases`: documents of `docspecs_schema.yaml` validated plain and as
  TomSpecs renditions, with the expected `rule` / `sectionId` / `line` triples.

The table is hand-maintained (`UPDATE_CORPUS=1` does not write it). All nine
validators report the reading notation's rules, but `docspecs_cases.json`
holds no case for most of them yet, so the Dart enum guard waives those rules
on it and guards
`NotationFindingCode` on this table instead; the TypeScript coverage gate counts
both tables.

##### The reading view's table forms

The validator cases of the reading view's table forms and list bodies (form
tables, `refs` and `records` divs, section tables, styled-div headings, and the
`malformedBlock` / `unknownField` findings; SOM §14) are the cases of
`docspecs_cases.json` that carry `"readingView": true`. They extend
`docspecs_schema.yaml` with the optional list containers `REFS-LST`,
`LINK-LST` and `CRIT-LST` and the section `ATTR`, which no other case uses.
`UPDATE_CORPUS=1` writes them from
`tom_som_dart_runtime/test/reading_view_docspecs_cases.dart`. All nine
runners run them, like the rest of the table. The `som.sample-schema.*`
rules of `buildkit :check` validate every sample in the table layout, the one
`tomspecs :spec-validate` renders.

##### …and so does the editor tier (SOM §9)

`SpecEditor` and the `spec_typed_values` helpers are nine-language for the third
time over, and [`corpus/editor_cases.json`](corpus/editor_cases.json) is what
forces it. Unlike the two tables above it is **not** a set of independent cases:
it is a single stateful, ordered script. Each step mutates one shared document
built from [`corpus/model.meta.json`](corpus/model.meta.json), and later steps
read what earlier steps wrote — so a runner must execute it start to finish
against one document, and a case may not be reordered or run in isolation.

The script's twenty-three ops divide into three groups: assertions
(`value`, `rawContent`, `formValue`, `rawFormField`, `formFieldNames`,
`headline`, `itemSectionId`, `hasValuesUnder`), mutations (`setValue`,
`setContent`, `setFormValue`, `setHeadline`, `addListItem`, `removeListItem`,
`clearSection`), and the `…Throws` variants that pin **which** inputs a runtime
must reject rather than silently coerce. The distinction between the two write
modes is the contract's core: reads are forgiving, writes are strict — but
"forgiving" is about *values*, not about *paths*, which is why the `…Throws`
group covers both sides (`valueThrows` / `formValueThrows` /
`formFieldNamesThrows` / `headlineThrows` as well as the four write variants).

Every one of the five conversion families in `spec_typed_values` — `int`,
`double`, `num`, `bool` and enum names — is exercised through **both** dispatches,
the content leaf (`value` / `setValue`) and the form field (`formValue` /
`setFormValue`), because a port wires those two separately and a single-sided
table lets it wire one and forget the other.

Four properties of the script exist to catch a specific class of port bug, and
all four were written deliberately rather than discovered:

- **The integral double.** `setFormValue weight 2` must leave the raw text
  `"2.0"`, never `"2"`. Languages with a single numeric type (JavaScript,
  TypeScript, Go's `interface{}` decode) will store `"2"` unless the port
  handles it, and every downstream serialization then diverges from Dart by one
  character in a place no golden reads.
- **The `num` family is the integral double's opposite, on purpose.** The same
  `num` field writes `7` for an integral value and `7.5` for a fractional one —
  so a port that implements one "format any number" routine fails exactly one of
  the two blocks, whichever way it chose. The pair is what makes the choice
  visible; either block alone can be satisfied by the wrong rule.
- **Verbatim string passthrough.** Writing the *string* `"12"` into an `int`
  field stores `"12"` and reads back `12`; writing `"not-a-bool"` into a `bool`
  field stores it verbatim and reads back nothing. A port that eagerly
  canonicalises on write passes every other case and fails these.
- **A dangling path throws on read, too.** A port that answered `null` for a
  path that does not exist would satisfy every non-throwing case in the file,
  because a null read is indistinguishable from an unset leaf. Only asking for
  the error separates "no value here" from "no such place".

The `num` family arrived last, and paid for itself on the first run: it caught
the Java port's `somParseNum` returning `Integer : Double` from a **conditional
expression**, where Java's binary numeric promotion unboxes both arms to
`double`. That threw on an unparsable string and silently widened an integral
`7` to `7.0` — a defect that had shipped through every prior nine-way green run,
because no case had ever declared a `num`.

The trap has a second form here, worth stating because the enum-coverage guard
cannot catch it: a table that exists but is **loaded by one runner** is no better
than a table that does not exist. The editor surface shipped Dart-only for two
rounds while a doc-comment, the golden harness and the aggregate suite driver all
reported nine-way parity, because `editor_cases.json` resolved at exactly one
site in the repo. A corpus binds only the runners that read it — so wiring a new
table into all nine runners is part of adding it, not a follow-up.

##### …and so do deprecated form fields

A form field declared `deprecated` (`tom_specs_model_rules.md` §6.2) is closed
to new values. [`corpus/deprecated_field_cases.json`](corpus/deprecated_field_cases.json)
holds the cases for it, on its own model
[`corpus/deprecated_fields.meta.json`](corpus/deprecated_fields.meta.json): the
corpus model with `DEMO/DET`'s `contact` and `pattern` fields deprecated. Like
the editor script it is one ordered script on one document:

- the form field spec carries the reason, and a live field has none;
- the editor refuses a non-empty value with a message naming the field, the
  path and the reason, and writes nothing;
- a document written before the deprecation (a raw write) gets warnings from
  `deprecatedFieldFindings`, in path order and then field order, and no
  finding from `validateDocument`;
- clearing, with null or an empty value, stays allowed and ends the warning.

All nine runners run it.

##### …and so does the scripting tier (SOM §15)

The query facility and the constrained-creation gate are nine-language for the
fourth time over, and they came with **six** tables at once — because the same
trap that hid the editor surface had hidden these: both were Dart-only while the
spec listed them unqualified in the mirrored surface, and neither absence had
ever failed a run, because neither had a table.

| File | What it pins |
| --- | --- |
| [`pattern_cases.json`](corpus/pattern_cases.json) | The portable matcher (`SomTextPattern`) on its own: spans per pattern/text pair, plus the patterns that must be **rejected at compile**. |
| [`query_cases.json`](corpus/query_cases.json) | Every query dimension and their AND-composition — matched paths in order, with each hit's snippet and spans. |
| [`projection_cases.json`](corpus/projection_cases.json) | What one node projects to: kind, class, section id, headline, and the searchable strings **in order**. |
| [`cursor_cases.json`](corpus/cursor_cases.json) | Cursor laziness and stability — the `next`/`take`/`count` interleaving, and re-validation against an edit made mid-iteration. |
| [`node_creation_cases.json`](corpus/node_creation_cases.json) | Independent `checkAddNode` verdicts: the accepted additions and the four `SpecCreationCode` rejections. |
| [`node_creation_script.json`](corpus/node_creation_script.json) | An ordered, stateful `SpecNodeCreator.add` script, so cardinality and id-sequencing are exercised against a document that is actually growing. |

Four properties of these tables are deliberate:

- **The pattern table is separate from the query table.** A span disagreement
  that surfaces only through `query_cases.json` arrives wrapped in projection and
  filtering; `pattern_cases.json` puts the matcher on trial by itself, so the
  failure names the matcher.
- **Rejection is an expectation, not an omission.** A pattern outside the subset
  must raise, and the table says so. A port that reads `\w` as a literal `w`
  otherwise passes every positive case and quietly matches nothing.
- **Non-ASCII text is what discriminates the offsets.** UTF-16 code units, UTF-8
  bytes, code points and graphemes all agree across ASCII, so an ASCII-only table
  says nothing about how a port indexes text. The three cases that put a match
  *after* non-ASCII text — and the one that matches `.` against a lone surrogate
  pair — are what caught the Python port indexing by code point.
- **Every annotation filter has a positive case.** `mapsTo`/`detailedIn` were
  first written as "matches nothing" cases only, which a runtime that never
  implemented the filter satisfies exactly as well as one that did. The fixture's
  `Card` class now carries both annotations so the filters can be pinned by what
  they *select*.

`node_creation_cases.json` deliberately drops the rejection `message` and keeps
only the `code`, for the same reason SOM §14 drops it: it is prose, and pinning it
would make a reword a nine-package change.

##### …and so does the version check (SOM §4.2 / §21)

[`corpus/editability_cases.json`](corpus/editability_cases.json) pins the verdict
on whether an object model may edit a document **at all**. It is the fifth tier to
arrive after the same trap: `SomEditability` was declared in all nine runtimes and
asked about by no corpus file at all —
[`stamp_cases.json`](corpus/stamp_cases.json) is adjacent but pins *decoding*
(`generatedAt`, `metaSchemaVersion`, the counts), never the version *comparison*.

Each case gives `generated` + `documentVersion` and expects an `editability`
token, a `rejects` flag and the refusal `message`. Three properties are
deliberate:

- **Both halves of one rule are asserted.** `somEditabilityFor` is the single
  definition and the throwing check switches on it, so `rejects` is merely "the
  classification is not `editable`". Asserting both is what fails a port that
  classifies correctly and *refuses* wrongly — which is exactly what the table
  found in Rust on its first run.
- **The `message` is pinned here, unlike SOM §14 and `node_creation_cases.json`.**
  Those drop it because the code already identifies the fault. Here it does not:
  `invalidVersion` is **one outcome with two causes** — an unparseable document
  stamp or an unparseable object-model constant — and the message is the only
  place they separate. Dropping it would leave a port free to blame the document
  for its own broken constant.
- **The expectations are hand-written from the rules, not read back from the
  runtime.** A table generated by calling the implementation agrees with the
  reference by construction and can never catch the reference being wrong. So
  the table carries the boundary pairs a rule statement implies rather than a
  transcript: equal versions, minor below and above, major above **and below**
  (cross-major is an identity, not an ordering), the absent stamp in both its
  spellings (`null` and `""` — CS4-D2), the malformed shapes (`"1"`, `"1.x"`,
  `"1.2.3"`), the two lexicographic traps (`2.10` vs `2.9` both ways round), and
  an unparseable *generated* version.

Wiring the table settled a genuine six-to-three divergence on that last input:
Dart, Python, JavaScript, TypeScript, Java and C++ **threw** out of the
classifier, while Go, Rust and C returned `invalidVersion`. The three are right
and the six were changed to match — a classifier whose entire purpose is not to
throw cannot throw, and the throwing form is not expressible in all nine ports
anyway (C has no exceptions, Go returns errors, Rust returns a plain enum), so
only the total form can be a nine-language contract. SOM §4.2/§21 now states the
totality outright.

##### …and so does the Markdown import-rejection protocol (SOM §11.7)

[`corpus/markdown_import_cases.json`](corpus/markdown_import_cases.json) pins what
a Markdown import does with a block it **cannot** place. It arrived after the same
trap as the tier above: `SpecMarkdownRejectReason` was declared in all nine
runtimes and asked about by nothing, because the export goldens
([`expected.tables.md`](corpus/expected.tables.md), the table layout every
runtime emits, and [`expected.tomspecs.md`](corpus/expected.tomspecs.md), the
older `Field:` lines every runtime still parses) are
byte-goldens of a *successful* export and the three markdown tiers all assert
`isClean()`. The failure that hid behind that is the worst one SOM §11.7 exists to
prevent — a port that silently **drops** an unplaceable block is
indistinguishable from one that never met it.

Each case is a Markdown source plus two expectations that have to hold
*together*:

- **`rejections`** — every block the importer could not place, in report order,
  pinned on the full `(line, reason, anchor, message)`.
- **`document`** — what *did* land, as the `toJson()` document map, compared the
  way each port already compares the memory-landing tier: stage → `loadJson` →
  `toJson` → canonical JSON.

Three properties are deliberate:

- **Neither half alone says what SOM §11.7 requires.** A port that drops a block
  fails `rejections`; a port that reports it and then abandons the rest of the
  parse fails `document`. Only the pair states "reported, **not** dropped, and
  the rest still landed", which is why every case carries both.
- **The `message` is pinned**, for the same reason as the version tier: a reason
  is one classification with several causes. `unknownSection` has three (no match
  at this position, an unresolvable parent, no such document root); a table
  pinning only the reason would let a port collapse them. `orphanContent` now has
  exactly one — text before the document root. Text before a form's first field
  label used to be its second, and the case that pinned it is still in the table,
  now asserting the opposite: that prose is the form's preamble (SOM §11.4 rule
  7), it lands in the form's content, and nothing is rejected. A case kept
  because its verdict flipped is worth more than one deleted.
- **Cases are parsed against a fresh document.** Headline staging compares
  against the *schema* default, never against the target document, so a parse is
  document-independent and each case is reproducible in isolation.

The ten cases cover each reason at least once, `unknownSection` in each of its
three causes, a rejected block coexisting with imported ones in every case but
the one where the root itself is unknown, and one document exercising all five
reasons at once — which also pins the **report order**, not the same as ascending
source order (a `missingValue` is raised once the parser has moved past the empty
section's heading). All nine ports agreed on their first run; unlike the version
tier, this one found no divergence.

**The table layout (SOM §11.4, §11.5).** The cases marked `"readingView": true`
— in this file and in `markdown_apply_cases.json` — pin the reading view's
layout grammar: form tables (`| TomSpecField | Value |`), section tables,
`refs` and `records` list bodies, heading anchors, the field-given-twice rule
and the two reasons it adds, `unknownField` and `malformedBlock`. All nine
runtimes run them. `_markdownImportCases` in the Dart conformance test appends them from
`test/reading_view_markdown_import_cases.dart`, so `UPDATE_CORPUS=1` keeps them.

##### …and so does the Phase-4 CodeSpecs extract tier

[`corpus/codespecs_extract_cases.json`](corpus/codespecs_extract_cases.json) pins
`spec_codespecs_extract`, the machine half of TomSpecs Phase 4
([codespecs_mapping.md](../tom_core_codespecs/doc/codespecs_mapping.md) §1.1.1): it
routes a filled document by `@CodeSpecKind` into one bounded, cited **extract**
per CodeSpecs area, which an authoring agent then writes Dart against. The
surface is a *runtime* surface in all nine languages rather than a Dart tool,
because Phase 4 is not a Dart-only phase — a project whose specification lives
outside a Dart toolchain must still be able to produce its extracts.

The table has five parts, and each pins something the others cannot:

- **`catalog`** — the area catalogue of
  [codespecs_mapping.md](../tom_core_codespecs/doc/codespecs_mapping.md) §4.1/§4.4.3/§4.4.6,
  supplied as an *input* rather than baked into nine runtimes. The real one is
  generated by
  [`tomspecs :codespecs-areas`](../tom_specs_clitool/bin/tomspecs.dart);
  the corpus carries a six-area cut of it, sized to exercise the shapes (a
  locus-split area with two slices, an area whose extract comes out empty) rather
  than to be complete.
- **`stepCases`** — the catalogue's `steps` (the `codespecs_mapping.md` §4.4.6 authoring-step table:
  `number`, `title`, `slice`, `placedBy`, `areaCodes`) as the runtime reads it
  back, `stepsFor` per area, and a `legacy` catalogue with the `steps` key
  removed — which must still load, with no steps, because catalogues written
  before the table was transcribed are still on disk.
- **`routings`** — the per-class verdict diagnostic. All three verdicts of
  [codespecs_mapping.md](../tom_core_codespecs/doc/codespecs_mapping.md) §8.3 have to
  be reachable, plus the two the walk itself produces: `documentRoot` (a
  `@Document` root is structurally exempt from `ROUTE-TOTAL`) and `unrouted`.
- **`extracts`** — the emitted artifact, byte for byte, in **both** renderings:
  the `.extract.yaml` of record and the `.extract.md` view. Two goldens, because
  they are two emitters and a port can transcribe one and paraphrase the other.
- **`errorCases`** — the `ROUTE-TOTAL` failure, carrying its **own** inline model
  and state. The shared `model.meta.json` is a valid model by construction, so a
  port in a language without cheap structural editing would otherwise have to
  break the fixture to reach this case.
- **`rootCases`** — which `@Document` root the extractor walks
  (`codespecs_prompt.md` §5), over a model of its own with two document roots
  and a generation-projection root. An explicit root scopes the walk, the
  default is the one root the document populates, and a section id names a
  root as well as its type does. The failures are a named root the document
  never populates, more than one populated root, an unknown root and a root
  marked `@CodeSpecsProjection`, which is refused whatever it holds.

The tier's load-bearing assertion is the **verbatim guard**: every scalar in
every extract must occur character-for-character among the document's stored
values. That is
[codespecs_derivation_contract.md](../tom_core_codespecs/doc/codespecs_derivation_contract.md) §2.8 **C1** —
"no summarising, no rephrasing, no sentence assembled from field values" —
made checkable rather than trusted, and it is the one property that keeps the
generator on its side of the line between the two Phase-4 roles. A port that
helpfully trims, joins or title-cases a value fails it, and a port that quietly
drops a `@FollowUpKind` subtree *into* an extract fails the exclusion assertion
beside it.

The committed output of a real run over the Meridian sample lives under
[`generated-doc/codespecs_extracts/`](generated-doc/codespecs_extracts/) — 27
areas as `.extract.yaml` / `.extract.md` pairs plus the gate's verdict file — and
the CodeSpecs trio authored from those extracts is
[`samples/meridian_codespecs/`](samples/meridian_codespecs/).

##### …and reading back what that tier wrote

[`corpus/codespecs_record_cases.json`](corpus/codespecs_record_cases.json) pins
the other half of Phase 4's files: reading an `<CE-CODE>.extract.yaml` back
(`CodeSpecsExtract.fromYaml`), and reading and writing the Stage-B gate record
`gate.verdicts.yaml` (`CodeSpecsGateRecord`, `codespecs_prompt.md` §6.3).
It is generated from the extract table's own YAML, so the round trip is held
against exactly what the extractor emits:

- **`extractReads`** — every extract of the extract table, read back: a summary
  of what the reader saw, and `toYaml()` of the read equal to the file byte for
  byte. **`extractMinimal`** is a hand-written file carrying only the two
  required keys, which must still read; **`extractErrors`** a later
  `formatVersion`, a disagreeing `entryCount` and a file that is not an extract.
- **`gateRecords`**, **`gateWrites`**, **`gateErrors`** — parse, write
  byte-stably, replace a verdict in place, and refuse what `codespecs_prompt.md` §6.3 does not allow:
  an unknown verdict or key, a resolution other than `descoped` or on a
  non-insufficient area, a duplicate area, an area that is not a `CE-*` code,
  and — against the catalogue — an area the catalogue does not have. An
  insufficient entry's `gaps:` lines are read and written too, and refused on
  any other verdict, with an unknown key, with an empty field, or with a
  carrier that is not `<section-id>.<field>`.
- **`scopeCases`** — `CodeSpecsExtractSet.fromFiles`: a set of files, scoped by
  its gate record exactly as the validator scopes its checks. The files are a
  list of `[name, text]` pairs rather than an object, because source order is
  part of the contract and a JSON object's key order does not survive every
  decoder. Error messages are compared as text, so all nine runtimes say the
  same thing about the same broken record.

##### …and so does assembling a document from fragments (SOM §12.9)

[`corpus/assembly_cases.json`](corpus/assembly_cases.json) pins
`SpecDocument.assemble`:

- the shared state cut in two and assembled back into itself (`whole` is the
  source, and the first case's expected document equals it);
- two fragments filling different fields of one form;
- the refusing rule, one case per store kind: a content path, a form field
  written by three fragments (the overlap names all three, in order), and two
  lists.

The expected value is the assembled document's stores, or none, plus every
overlap's store, path, field, fragments and message.

##### …and so does moving a list item (SOM §9)

[`corpus/list_move_cases.json`](corpus/list_move_cases.json) pins
`SpecDocument.moveListItem` and `SpecDocumentYaml.rekeyReview` over the shared
fixture:

- within a list: renumbering, values travelling, an anonymous item's id
  pinned, and a move to its own place changing nothing;
- across lists of one class, into `Registry.archived`, which exists for this;
- the four refusals, as the error words `argument` / `range` / `collision`;
- the review pass re-keyed after a swap.

##### …and the generation-unit register (SOM §11.2)

[`corpus/generation_unit_cases.json`](corpus/generation_unit_cases.json)
pins the register reader over the shared model's register `DEMO/DLV-LST`:

- `specGenerationUnits`: the units in register order, each with its kind, its
  path, its mappings (area and mapper, trimmed) and its emitters (trimmed); a
  unit without a `unitId`, a second unit of an id already seen, a mapping
  without an area and an emitter without an id are left out;
- `mappingFor` per unit and area — the first mapping of the area, or null;
- `specDefaultUnits` per area — the units whose mappings hold it;
- a section's `units` override as stored, null when unset;
- the standard emitters in order, `markdown` last.

A document without a register declares no units, and a stored override stays
as it is. Every runtime runs every case.

##### …and the impact walk of the change mode

[`corpus/impact_walk_cases.json`](corpus/impact_walk_cases.json) pins
`specImpactWalk`, `specImpactLevel`, `specImpactDocumentFiles` and
`specImpactWalkMarkdown`, over the shared model with `state.json` and over an
inline model of its own:

- every root in model order, a root without a document walked over an empty
  one and `present: false`;
- one row per class node, per list (with its item count) and, for an empty
  list of a class element, a template row `<list>/*` with that class's
  subtree; a class already on the branch not entered again;
- each row's section-id chain (a list item by its stored id, else its
  positional segment), fill state and value count, and CodeSpecs routing — a
  list of scalars by its field-level `@CodeSpecKind`, every row below a
  `feedsProcess` section by that section's routing;
- the level from a listing: the documents present, the Project Idea, extracts
  and gate record, IR, gate files, the test and code folders given, and the
  phases reached and left out; the current documents of a listing — those
  directly in its `documents/` folder, else (the older layout) those directly
  in its `phase*` folders, the step folders excluded; the Markdown table.

Every runtime runs every case.

##### …and the Stage-A gate over them

[`corpus/codespecs_gate_cases.json`](corpus/codespecs_gate_cases.json) pins
`CodeSpecsGate`, the five Stage-A checks of `codespecs_prompt.md` §4 run as
one. Each case is a document (the shared state, or an edited copy), optionally
its own model, and the catalogue with or without its gate tables; the expected
value is the whole report — per check whether it ran, why not, and every
finding's code, location and message. The fixture's gate tables are over the
fixture's own classes and exercise each A4 rule shape once: a plain source, an
*Applies when* row, a *Resolves to* row resolving across two extracts, and a row
whose area's extract is empty and is therefore not held. The cases are a
passing document; A1 without a schema; A3 over an unrouted model, which leaves
A4 nothing to run on; three A4 failures (a cleared source, a condition that now
holds, a value that resolves to nothing); A5 with a carrier the model lacks;
and a catalogue written before the gate tables, which runs neither A4 nor A5.
A check that does not run is reported as such, and the gate does not pass.

##### …and so does the document set (`tom_specs_model_rules.md` §9.7)

Seven tables pin the links, the operations over a document set and the
navigation the rendition writes for them: `link_reader_cases.json`,
`link_validation_cases.json`, `document_set_cases.json`, `derive_cases.json`,
`backfill_cases.json`, `prefill_cases.json` and `link_rendition_cases.json`,
each described below. All but the real-model cases run over the fixture model
`corpus/links.meta.json`.

The link vocabulary has a model of its own,
[`corpus/links.meta.json`](corpus/links.meta.json): the shared
`model.meta.json` has no `@DetailedIn` and one populated root, and a second
document pair added to it would move every table built on it. It holds each
link construct once — a Blueprint (`BLU`), two documents based on it (`DET`,
`SCR`), a CodeSpecs projection (`PRJ`), class syncs with relations, summaries
in one document and across two, the three derivation shapes and a derived
list, both kinds of inverse, a repeated `@ExtractsLinks`, a `@SameAs` copy and
a `countOf` with `|`.

[`corpus/link_reader_cases.json`](corpus/link_reader_cases.json) pins the
typed readers of the links over it — every class sync, member link and
form-field qualifier read back, the holder of each `@SameAs` copy, and an
older meta without the links loading unchanged — plus `textCases` for the
place grammar (`places`: parsed, then resolved under an anchor to the document
path the value is stored at, or the problem) and the filter grammar
(`filters`: parsed, resolved, matched against stored values), malformed texts
included.

[`corpus/link_validation_cases.json`](corpus/link_validation_cases.json) pins
`validateLinks` over one Blueprint of that model: a base document in which
every link holds, and one case per finding, each the base with one edit — a
derived copy, row collection, lookup, derived list and repeated value out of
step, a lookup with no row and with two, a duplicated link row, a symmetric
and a one-way link not named back, an id named in a generate-mode and a
warn-mode text without its row, a stale generated row, a summary naming no
detail element (a row and a field), naming one twice, or leaving one out under
`equal`, a `@SameAs` copy differing from its holder and lacking one of its
elements, and a value holding a pending change. Each case is `{name, intent,
state, errors, documentErrors}`: `errors` are `validateLinks`' findings;
`documentErrors` are `validateDocument`'s for the same document — the instance
tier, which runs the link checks as its phases 9 and 10 (SOM §9) and is where a
`countOf` with `|` drifting is reported. The two agree: `documentErrors` ends
with `errors`, then the document's review-annotation findings, which all nine
runners assert besides comparing both tables. [`validation_cases.json`](corpus/validation_cases.json)
needs no link expectations: its model (`model.meta.json`) carries no link
annotation, so phases 9 and 10 report nothing over it. Findings are
`{path, code}`; messages are not compared.

[`corpus/document_set_cases.json`](corpus/document_set_cases.json) pins
`SpecDocumentSet`, `syncReport` and `renameId` over a set of three documents
of the same model (`blueprint`, `detail`, `screens`) that agree everywhere:

- `construction`: the set built — its pairs, its roots and the roots with no
  document yet — from documents or from fragments, and every refusal, the
  last over an inline model whose synced class is reached twice;
- `reports`: the base set with one edit each, one case per finding of the
  set and per comparison rule (trimmed text, `2` and `2.0` in a double, list
  order ignored), a missing document as `notStarted`, the `pairs` filter and
  the order of findings; each expectation is the report's `toJson()`, its
  per-document findings included;
- `renames`: an id renamed in every document, and a rename onto an id that
  exists, refused.

[`corpus/derive_cases.json`](corpus/derive_cases.json) pins `deriveFields`
over the same Blueprint: each of its three steps alone and reading the one
before (a restored conflict row feeding its `conflictsWith`, an end written
back reaching the `@SameAs` copy), a row added for an id named in a text, a
stale generated row and an empty link row removed, every derived value and
list, the counts, products and ranks, a lookup left unresolved, a dry run, and
the same under review (marked) — the stale row proposed for deletion, a change
inside fenced code left `unmarkable`. Each case `{name, intent, marked,
author, at, dryRun, state}` runs `deriveFields` twice: `expect.first` and
`expect.second` are the two results (changes, unresolved, the document), the
second proving idempotence; `findingsAfter` the findings of `validateDocument`
(the link checks its phases 9 and 10) on the document after it, and `given` the document handed in, after both runs.

[`corpus/backfill_cases.json`](corpus/backfill_cases.json) pins `backfill`
over the set of `document_set_cases.json`: each resolution it writes (a value
differing, missing or emptied, typed and a headline included; an element
added after its neighbour; an element and a reference id removed), each
finding it leaves with its reason (`heldHere`, `mayBeAdded`, `agent`), the
refusal of a set holding a mark or a comment block, a dry run, and `pairs` /
`path` scoping. Each case runs `backfill` twice (`expect.first`,
`expect.second`, the second proving idempotence), then records the set's
report after it and the documents as the set holds them.

[`corpus/link_rendition_cases.json`](corpus/link_rendition_cases.json) pins
the navigation of the SOM Markdown rendition (SOM §11.2, §11.11): the
qualified anchors and the `linked` marker. Each case is one document of the
fixture set, read back once first so that it holds what a parse holds; the
runtime renders it (`fileStem: links`), hands the rendition — its markers
deleted, or edited by hand, where the case says so — to the parser, and
renders what the parser staged. `expect` is the rendition, the text given
when it differs, the rejections, whether the parse staged exactly the
document (`parseMatches`) and whether its rendition is the same text
(`reemitMatches`). The cases are a sync held there with a `heldHere`
exception, the same pair held here, a sync held here without one, a summary
element linking its detail element and the detail element linking back, two
derived fields, extracted link rows, a `@SameAs` copy and its holder, a
heading three levels below its outermost item, a rendition without markers,
markers deleted and edited by hand, the empty marker, a `linked` span kept in
the value of an unmarkable section, and an element in one document only,
whose link names a place the other document does not hold yet. Cases naming
`"model": "som"` pin the generated parts (SOM §11.12) over the real model:
the requirement views' tables in the Requirements Specification and the
Blueprint of the Tom UAM cut and the use-case table of a small Interaction
Scenarios document, a table edited by hand, a rendition without generated
parts, and the empty `derived` block. A case naming `inline` carries its own
model: a records row of a summary list whose `@SummaryOf` has no `match`,
whose `Id` cell links the detail element it names (SOM §11.5).

[`corpus/prefill_cases.json`](corpus/prefill_cases.json) pins `prefill`:
a new Detail and a new Screens document from the Blueprint (stored ids kept,
derived places derived, front matter left empty), a pair skipped because its
anchor holds a value, the `pairs` filter (the unwritten pair then reported as
not started), and the two refusals. Each case runs `prefill` twice and
records the set's report after it.

A case naming `"model": "som"` runs over the real model
(`tom_som_dart_v0/meta/`) instead of the fixture, so the operations are held
to the model's own pairs as well as to the fixture's.
[`corpus/uam_requirements_cut.json`](corpus/uam_requirements_cut.json) is
their input: a cut of Tom UAM's specification, the functional requirements
`FRE-REQU-TENANT-LIFECYCLE` and `FRE-REQU-TENANT-FEATURES` of its Blueprint
and their counterparts in its Requirements Specification, everything else of
both documents left out and their review annotations removed. It was checked
by hand against both source documents. `document_set_cases.json` reports the
cut as it is (it agrees; the pairs it does not hold are not started) and the
cut edited into the shapes Tom UAM's specification showed — a status drifted
between the two, a requirement only in the Requirements Specification,
`relatedScreens` broken on both sides under `subset`, a value only the
Blueprint holds, and a drift in whitespace only, which raises no finding.
`backfill_cases.json` brings the edited cut level. A further pair of cases
holds a scalar list of a pair, Tom UAM's global navigation (`IA-GLOB-LST` of
`SCRDZ`), compared and backfilled element by element. The cut is a stored document
like the samples: the tables load it through the runtime on every run, so a
model change it no longer fits fails them, and it is then edited like any
other document of the model.

The findings of the operations — the report's findings and each document's,
backfill's `left`, prefill's `findings` and the `unresolved` of prefill and
`deriveFields` — carry their `message`, and it is compared as text, as the
decoder's errors are: a port writes the same sentence, word for word.
`link_validation_cases.json` keeps `{path, code}`.

The files are written by the Dart runtime's
`test/section_link_conformance_test.dart` under `UPDATE_CORPUS=1`; every case
carries a hand-written `intent` the test checks, and the expectations were read
by hand when the table landed. All nine runners read every one of them
(the TypeScript runner in
`tom_som_typescript_runtime/tests/conformance_runner.ts`, the C++ runner in
`tom_som_cpp_runtime/tests/conformance_links.hpp`,
`conformance_document_set.hpp` and `conformance_rendition.hpp`). Two shared
files carry the rendition too: `expected.tables.md` (with the
`markdown_apply_cases.json` built from it) writes the qualified anchor below a
list item, and the usage cases of `strip_cases.json` name the kinds `linked`
and `derived`. The same holds for
the `typedCases` of
[`corpus/inline_mark_cases.json`](corpus/inline_mark_cases.json) and
[`corpus/change_mark_cases.json`](corpus/change_mark_cases.json): typed values
and headlines under review (SOM §11.9.3) — written as marks, read as their old
value by the typed reads and the instance tier until decided, a headline
listed under `@headline`. They sit under a key of their own beside `cases`,
and all nine runners read both.

Each of the seven tables is proven load-bearing with the parity gate
(`testkit :parity`), over `dart_runtime`
(2026-11-24, the rendition table 2026-11-25), over `typescript_runtime`
(2026-11-25), over `javascript_runtime` (2026-11-26), over
`python_runtime` (2026-11-26), over `go_runtime` (2026-11-26), over
`java_runtime` (2026-11-26), over `rust_runtime` (2026-11-26), over
`c_runtime` (2026-11-26) and over `cpp_runtime` (2026-11-30), with the same
mutations; the TypeScript, JavaScript, Python, Go, Java, Rust, C and C++ runs
add one on the `typedCases`.
Every run `GATE PASSED`: the suite went red on the mutated expectation and the
corpus was restored.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Table | `--from` (matched once) | `--to` |
| --- | --- | --- |
| `link_reader_cases.json` | `"holder": "BLU/acceptance/criteria"` | `"holder": "BLU/criteriaSummary/criteria"` |
| `link_validation_cases.json` | `"code": "duplicateLinkRow"` | `"code": "linkRowMissing"` |
| `document_set_cases.json` | `"value": "proposed"` (the real-model status drift) | `"value": "approved"` |
| `derive_cases.json` | `"code": "countMismatch"` | `"code": "derivedValueMismatch"` |
| `backfill_cases.json` | `"kind": "elementAdded",(?=\s*"path": "SBP/introductionAndScope/requirements/functionalRequirements/FRE-REQU-LST-2")` (the real-model case) | `"kind": "value",` |
| `prefill_cases.json` | `(?<="filledPairs": \[\n {12})"REQS"(?=,\s*"CRIT"\s*\])` | `"ACC"` |
| `link_rendition_cases.json` | `\[\]\{\.linked\}` (the empty marker) | `[Summary of [X](#X)]{.linked}` |
| `inline_mark_cases.json` (`typedCases`, TypeScript, JavaScript, Python, Go, Java, Rust, C and C++) | `(?<="results": \[\n {10})"high"(?=,\n\s*\[\],)` (the enum read as its old value) | `"low"` |

<!-- markdownlint-restore -->

`--to` is replaced literally (no `$1`), so a mutation that has to keep
surrounding whitespace names it with lookarounds, as the backfill and prefill
runs do.

##### …and the embedded sections (SOM §11.3 rule 7)

[`corpus/embedded_cases.json`](corpus/embedded_cases.json) pins embedded
sections: a member annotated `@ContentType('Embedded', …)` holding a YAML
value checked against a JSON Schema (the release document's `DEPCH`). Every
runtime replays every case, the DocSpecs side — the kinds `parse`, `check`,
`resolve`, `docspecs` and `docspecsSchema` — and the document API's kinds
alike, each writing `golden/embedded/<language>.log` byte-identical to
`dart.log`.
The parity table of `tom_som_dart_runtime`'s `conformance:` section lists the
file in one place, so a gate over it requires all nine runners.

The shared invalid DocSpecs fixture of the golden harness
([`samples/invalid_demo_document.tomspecs.md`](samples/invalid_demo_document.tomspecs.md))
holds embedded sections too, one per embedded rule, against the demo schema's
`emb-item`, `emb-lost` and `emb-free` types and the schemas of
[`corpus/embedded_schemas/golden/`](corpus/embedded_schemas/golden/), so every
writer's `docspecs-invalid` section reaches the seven embedded rules.

The table is self-contained. Its model is
[`corpus/embedded.meta.json`](corpus/embedded.meta.json) (a root `EMB` with one
embedded member per shape and lookup); its schemas are
[`corpus/embedded_schemas/`](corpus/embedded_schemas/) — the override folder
of every case, in the published layout `<id>/<version>/<id>.schema.json`, plus
`count.schema.json` named by a relative path — and
[`corpus/embedded_override/`](corpus/embedded_override/), the override of one
case; the dependency changes and the todo schemas come from the copies bundled
in each runtime. Each case has a `name`, a `kind`, its inputs and the
`expect` the reference replays it to:

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Kind | Inputs | `expect` |
| --- | --- | --- |
| `parse` | `text`, `lines` | `ok`, `value` or `errors` (the lines), `commentLine`, `lines` (JSON Pointer → line) |
| `write` | `value`, `content`? | `text`: the canonical YAML |
| `rewrite` | `text`, `content`? | `text`, `unchanged` |
| `check` | `text`, `content`, `sectionId`, `firstLine`?, `overrideDirs`? | `findings` |
| `setEmbedded` | `path`, `stored`, `value` | `text`, or `refused` with `findings` and `stored` (unchanged) |
| `embedded` | `path`, `stored` | `value`, or `error` |
| `entry` | `path`, `stored`, `key` | `entry` |
| `validate` | `content` (path → stored text) | `errors` of `validateDocument` (`path`, `code`, `line`, `message`, `warning`) |
| `yaml` | `yaml` | `content` (path → stored text), `encoded` |
| `markdown` | `markdown` | `content`, `exported` |
| `yamlMarkdown` | `yaml` | `markdown`, `yaml`, `unchanged` (YAML → Markdown → YAML) |
| `docspecs` | `markdown` (against `docspecsSchema`) | `violations` of the embedded rules (`rule`, `sectionId`, `line`, `message`, `warning`) |
| `docspecsSchema` | `schema` | `error`: the schema-file error |
| `resolve` | `schema`, `overrideDirs`? | `found`, `source`, `uri` / `file` |
| `boundWrite` | `content` (stored before the binding), `writes` (`path`, `text`) | `results`: `text`, or `refused` (the code) and `message` |
| `review` | `content` (stored before the binding), `op` (`acceptAll`, `rejectAll`, `removeAll`) | `applied` (paths), `refused` (`path`, `code`, `message`), `content` |

<!-- markdownlint-restore -->

`boundWrite` and `review` run on a document bound to the model
(`embeddedBinding`): every write of an embedded member — a typed facade
setter, a review decision, any writer — is written canonically or refused
with the embedded finding, nothing written; a review decision is refused for
the embedded value alone and reported in the report's `refused`.

A finding is `{code, line, message}`; `message` is `null` for an
`embeddedParse` the YAML parser words, whose text differs between runtimes
(the line does not). The finding names are DocSpecs's: `embeddedMissing`,
`embeddedParse`, `embeddedSchema`, `embeddedDuplicateKey`,
`embeddedSchemaNotFound`, the runtimes' own `embeddedSchemaUnsupported` (a
schema keyword the hand-written checker does not support), and the warning
`embeddedComments`. They are both `SpecValidationCode`s (the instance tier,
phase 11) and `DocSpecsViolationRule`s (the schema tier), and the enum-coverage
guard reads this table for both.

Besides comparing each outcome with its `expect`, both runners write one log of
every case — [`golden/embedded/dart.log`](golden/embedded/dart.log) and
`golden/embedded/typescript.log`, committed — which must be byte-identical: a
header, `FORMAT 1`, then per case a `CASE <index> <kind> <name>` line and its
outcome lines (`OK`, `VALUE`, `ERROR`, `COMMENT`, `LINE`, `TEXT`, `UNCHANGED`,
`F`, `REFUSED`, `STORED`, `ENTRY`, `E`, `C`, `ENCODED`, `EXPORTED`, `MARKDOWN`,
`YAML`, `V`, `FOUND`, `W`, `APPLIED`), fields separated by a tab, text escaped
(`\\`, `\n`, `\r`, `\t`), a missing value `-`, a JSON value compact with its
keys in order. The values hold no floats, so no number formatting can differ.
`UPDATE_EMBEDDED=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the table, its model, its schemas and the Dart
log.

The bundled schemas come from one source:
[`tool/bundle_embedded_schemas.dart`](tool/bundle_embedded_schemas.dart)
reads the published files of `tom_binaries/schemas` (`change-report` 1.0 and
1.1, `dependency-change` and `todo` 1.0 to 1.4) and writes the copies of the
Dart, TypeScript, JavaScript, Python, Java, C++, C, Go and Rust runtimes
(`spec_bundled_schemas.g.dart`, `.ts`, `.js`, `.py`, `SpecBundledSchemas.java`,
`spec_bundled_schemas.cpp`, `spec_bundled_schemas.c`,
`spec_bundled_schemas.go`, `spec_bundled_schemas.rs`);
a Dart test holds each bundled text byte-equal to its published file. The
`todo` and `dependency-change` 1.4 are 1.3 with the todo id pattern written
without a regex lookahead, which the engines of Go, Rust and C lack; the cases
`check-todo14-*`, `check-depch-invalid` and `resolve-bundled-*-1.4` check
them.

##### …and the release checks (`tom_specs_model_rules.md` §2.7)

[`corpus/release_check_cases.json`](corpus/release_check_cases.json) pins the
release document `PRM` (`D14ProductReleaseManagement`) read into one model
with its release's Solution Blueprint (`SpecRelease.read`) and checked with it
(`releaseChecks`, `releaseLineFindings`), and the heading change ids of a
release (SOM §11.2 `changes`, SOM §12.3 rule 6, SOM §11.9.5
`changesMalformed`). All nine runtimes replay it, each writing
`golden/release/<language>.log` byte-identical to `dart.log`; the parity table
of `tom_som_dart_runtime`'s `conformance:` section lists it beside
`embedded_cases.json`.

Its model is [`corpus/release.meta.json`](corpus/release.meta.json): the
`PRM` with the model's member names, classes and section ids, and a Solution
Blueprint `SBP` cut down to the registries the `PRM` refers into (features
`FPE`, requirements `FRE` `TERQ` `SECRQ` `ORRQ`, stages `STAGE`, shared
sections `SHSEC`, an interface list) and a criterion carrying an `origin`. Its
documents are [`corpus/release/`](corpus/release/)
`release.sbp.tomspecs.yaml` and `release.prm.tomspecs.yaml`: a minor release
in work that passes every check, at a gate too. A case names its documents
(each is named in the set by its file name) and the `edits` made to them
first, in order: `formField`, `content`, `embedded` (`setEmbedded` with the
bundled schemas), `changes` (`setChanges`), `clear` (`removeValuesUnder`),
`removeItem` (`removeListItem`). The file also carries the category table
(`categoryTable`, `kReleaseCategoryTable`: release kind → change category →
`yes`, `urgent`, `fixSized` or `notBlocked`; a category a kind does not list
is not accepted), which a test holds equal to the runtime's constant.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Kind | Inputs | `expect` |
| --- | --- | --- |
| `categoryTable` | — | `kinds`, `categories`, `cells` (`[kind, category, condition or null]`) |
| `read` | `documents`, `edits` | `release`: `SpecRelease.toJson`, or `null` for a set without a `PRM` |
| `checks` | `documents`, `edits`, `atGate` | `findings` of `releaseChecks` |
| `line` | `releases` (`name`, `documents`, `edits`) | `findings` of `releaseLineFindings` |
| `set` | `documents` (`name`, `file`), `assemble` | `refused` (`refusal`, `documents`), or `null` |
| `changes` | `document`, `edits` | `changes` (path → items), `yaml`, `markdown`, `again` (YAML → Markdown → YAML byte-equal) |
| `parseChanges` | `markdown` | `changes`, `yaml` |
| `validate` | `document`, `edits` | `errors` (`path`, `code`, `message`): the `changesMalformed` ones |

<!-- markdownlint-restore -->

A finding is `{code, severity, document, path, field, concerns, message}`:
`severity` is `finding` or `info`, `path` the `PRM` path it is at, `concerns`
what it concerns (the reference as written, a heading's path, a dependency
change's address `<path>#DEP-<n>`, another release's document). The codes are
`prmReference`, `prmCategory`, `prmBlockedFeature`, `prmUnnamedChange`,
`prmUnchangedItem`, `prmDefectDetail`, `prmClarificationOrigin`,
`prmDelivery` (`releaseChecks`, sorted by code, path, field, concerns and
message) and `prmVersion`, `prmBase`, `prmLineInWork` (`releaseLineFindings`,
in the order of the releases). Every code has a case producing it as a
finding, and the `pass-*` cases produce none; the enum-coverage guard reads
the table for `SpecReleaseFindingCode`, `SpecReleaseSeverity` and
`changesMalformed`.

Both runners write one log of every case —
[`golden/release/dart.log`](golden/release/dart.log) and
`golden/release/typescript.log`, committed — which must be byte-identical: a
header, `FORMAT 1`, then per case a `CASE <index> <kind> <name>` line and its
outcome lines (`CELL`, `RELEASE`, `F` with `COUNT`, `REFUSED`, `CHANGES`,
`YAML`, `MARKDOWN`, `AGAIN`, `E`), fields separated by a tab, text escaped
(`\\`, `\n`, `\r`, `\t`), a missing value `-`, a JSON value compact with its
keys in order. No value is a float. `UPDATE_RELEASE=1 dart test
test/conformance_test.dart` (in `tom_som_dart_runtime`) rewrites the table,
its model, its documents, their copies in `test/fixtures/release/` (held
equal by [`tool/check_corpus_copies.dart`](tool/check_corpus_copies.dart))
and the Dart log.

##### …and the release change marks and their write path (SOM §11.9.3)

Run by all nine runtimes.

Two tables pin the release change marks of SOM §11.9.3 (*Release change
marks*: an insert, delete or substitute mark followed by a change-item token
`{#CHI-ITEM-3,1.4.1:CHI-ITEM-2}`, after its attribution token) and the write
path every writer of a release in work goes through:

- [`corpus/release_mark_cases.json`](corpus/release_mark_cases.json) — the
  notation read: the token parsed and kept through YAML → Markdown → YAML,
  listed with the kind `change` and its `changeItems`, validated
  (`changeTokenWithoutMark`, `changeTokenMalformed`, `changeItemInvalid`,
  `changesMalformed`; SOM §11.9.5), never decided in a review (accept all and
  reject all leave it and report it as skipped, `changeMark`; an explicit
  decision is refused; remove all keeps its change), a reviewer's proposal
  beside one decided on its own, and the conformance cases SOM §11.9.6 lists
  under *Release change marks*;
- [`corpus/change_write_cases.json`](corpus/change_write_cases.json) — the
  write path: `changeMarkText` (the clean text marked against the round
  original, the items of the release change marks it overlaps merged in, a
  proposal kept as a mark of its own or the write refused), `specChangeMode`
  (an in-work, non-initial release with a change set marks; the initial
  development, a planned release and a release without a change set write
  plain; a released or withdrawn one is refused unless `allowReleased`),
  `SpecChangeWriter` (values, typed values, headlines, list items added,
  removed, moved and renamed, a section cleared, an embedded member's prose
  fields), `SpecEditor` and `SpecReviewAnnotations` on it, `adopt` (a whole
  document from a plain operation, renumbered lists included), `renameId`
  and the strip merge (`SpecStripMerge.merge` with `changes`: an edited readable
  rendition merged back as release change marks, plainly without a context,
  refused with an invalid change item).

They are not cases of `change_mark_cases.json`; all nine runtimes replay
both as well, each writing `golden/release_marks/<language>.log` and
`golden/change_write/<language>.log` byte-identical to `dart.log`, and the
parity table of `tom_som_dart_runtime`'s `conformance:` section lists both.
Their model is [`corpus/change_marks.meta.json`](corpus/change_marks.meta.json)
(the release fixture's model with a priority enum and an effort int on the
functional requirement and an embedded task register `SBP/tasks`), their
documents [`corpus/change_marks/change_marks.sbp.tomspecs.yaml`](corpus/change_marks/change_marks.sbp.tomspecs.yaml)
and `corpus/release/release.prm.tomspecs.yaml` (an in-work minor release),
and their schema folder [`corpus/change_schemas/`](corpus/change_schemas/):
the task register's schema, whose `description` and `details.rationale`
declare `contentMediaType: text/markdown` (prose, TD-20) — a schema of its
own, so the cases do not depend on the bundled ones. A case's `edits` set
the document up plainly first (`content`, `formField`, `headline`,
`changes`, `embedded`, `removeItem`).

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| File | Kind | Inputs | `expect` |
| --- | --- | --- | --- |
| `release_mark_cases.json` | `text` | `value`, `op` (`acceptAll`, `rejectAll`, `applyAccept`, `applyReject`, `applyAcceptSkip`, `strip`, `acceptRelease`, `rejectRelease`, `releaseClean`, `removeBlocks`) | `text`, `hasReleaseChanges` |
| | `list` | `document`, `edits` | `marks` (`listMarks`, team form), `annotations` (the marks of `list`), `counts` |
| | `roundTrip` | `document`, `edits` | `yaml`, `markdown`, `again` |
| | `validate` | `document`, `edits` | `errors` (the annotation, token, `changes` and embedded codes) |
| | `decide` | `document`, `edits`, `op` (`acceptAll`, `rejectAll`, `removeAll`, `decideMarks` + `decisions`, `applyMark` + `path`, `field`, `index`, `accept`) | `report` or `error`, `diff` |
| | `propose` | `document`, `edits`, `path`, `field`, `text`, `author`, `at` | `result` or `error`, `marks` |
| `change_write_cases.json` | `text` | `current`, `text`, `changeItems`, `author`, `at` | `text`, `exact`, `changed`, `refusedMark` |
| | `mode` | `prmEdits`, `allowReleased` | `mode`, or `refused` |
| | `writer` | `document`, `edits`, `prm` (`edits`, `allowReleased`) or none, `context` (`changeItems`, `author`, `at`), `ops` | `writer` (`marked`, `plain`, `refused`), `outcomes`, `diff` |
| | `editor` | `document`, `edits`, `context`, `ops` (`SpecEditor`) | `outcomes`, `diff` |
| | `annotations` | `document`, `edits`, `context`, `ops` (`setMarked`, `markAgainst`) | `outcomes`, `diff` |
| | `adopt` | `document`, `edits`, `context`, `viewOps`, `renamed` | `refused` (when), `diff` |
| | `renameId` | `edits` (by document), `context`, `from`, `to` | `changes`, `diffs` |
| | `stripMerge` | `document`, `edits`, the strip switches (`drop`, `unmark`, `appendix`, as in `strip_merge_cases.json`), `readableEdits` (`[find, replace]` on the readable rendition), `context` or none | `exitCode`, `report`, `diff` |

<!-- markdownlint-restore -->

A `diff` lists every store entry of the document the case changed as
`[key, before, after]`, in key order: `content|<path>`,
`forms|<path>|<field>`, `headlines|<path>`, `lists|<path>` (the item paths,
each `=<id>` when it stores one), `codeSpecs|<path>`, `units|<path>`,
`changes|<path>` (the items comma-joined); a missing entry is `null`. A
writer op answers `result` (the marked text, `exact`, `changed`,
`refusedMark`), `plain` (the value written plain), `path`, `ok`, `text` (an
embedded member's YAML), or `refused` (`code`, `path`, `field`, `message`);
the codes are `releasedFolder`, `noActiveChangeItems`, `changeItemInvalid`
and `reviewMarkInTheWay`. The enum-coverage guard reads the tables for
`SpecChangeRefusalCode`, `SpecChangeMode` and the three token codes of
`SpecValidationCode`.

Both runners write one log per table —
[`golden/release_marks/dart.log`](golden/release_marks/dart.log) and
[`golden/change_write/dart.log`](golden/change_write/dart.log), and the
TypeScript runner's `typescript.log` beside each, committed — which must be
byte-identical: a header, `FORMAT 1`, then per case a
`CASE <index> <kind> <name>` line and one line per key of its `expect` in
order (the key, a tab, the value); a `diff` one `DIFF <key> <before> <after>`
line per entry and a `DIFFS <count>` line, a `diffs` one
`DIFF <document> <key> <before> <after>` line per entry, `outcomes` one
`OUTCOME <json>` line per op. Text is escaped (`\\`, `\n`, `\r`, `\t`), a
missing value is `-`, `true` / `false` and integers are written as they are,
any other value is compact JSON with its keys in order. No value is a
float. `UPDATE_CHANGE_MARKS=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites both tables, the model, the document, the
schema and the Dart logs.

##### …and the release folders

[`corpus/release_folder_cases.json`](corpus/release_folder_cases.json) pins
`createReleaseFolder`: a release folder created from its base release's
folder — the base's documents (fragments included) with every heading change
id stripped, a new `PRM` with its release part (status `planned`, the base's
version as base), an empty change set and the open state of the base PRM
(its providers, its dependency changes not `completed` nor `cancelled`, its
synchronization points `open` or `differences`, copied with their ids), and
the refusals. All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

It uses the release checks' model and documents (`corpus/release.meta.json`,
`corpus/release/`). A document of a case is `{name, file, edits}`: the corpus
file read from YAML, named `name`, with its `edits` applied in order:
`formField`, `embedded` (`setEmbedded` with the bundled schemas), `raw`
(`setContent` with the embedded binding off: a value that does not read),
`changes` (`setChanges`), `clear` (`removeValuesUnder`), `addItem`
(`addListItem` with a `sectionId`). A release of `releases` is read from its
one document, named in its set by `name`.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Kind | Inputs | `expect` |
| --- | --- | --- |
| `versions` | `pairs` (`[base, version]`) | `rows`: `[base, version, order, bump]` — `order` `below`, `equal` or `above` (`compareReleaseVersions(version, base)`), `bump` `major`, `minor`, `patch` or `null` (`releaseVersionBump`) |
| `create` | `request` (`product`, `version`, `kind`, `line`, `prmName`), `base` (`prm`, `documents`) or `null`, `releases` | `refused` (`code`, `concerns`, `set`, `message`) or `null`; `folder` (`SpecReleaseFolder.toJson`: `prm`, `release`, `documents`, `stripped`, `carried`, `left`) or `null`; `documents` (name → YAML); `prm` (YAML) |

<!-- markdownlint-restore -->

The YAML is `SpecDocumentYaml.encode` with the root's tree and no model
version stamp. The refusal codes are `kindInvalid`, `productMissing`,
`versionInvalid`, `initialWithBase`, `baseMissing`, `basePrmInvalid`,
`productMismatch`, `baseNotReleased`, `baseVersionInvalid`,
`versionNotAbove`, `versionBump`, `versionUsed`, `lineInWork`,
`baseDocuments` and `baseDependencyChanges`, checked in that order; each has
a case.

Both runners write one log —
[`golden/release_folder/dart.log`](golden/release_folder/dart.log) and
`golden/release_folder/typescript.log`, committed — which must be
byte-identical: a header, `FORMAT 1`, then per case a
`CASE <index> <kind> <name>` line and its outcome lines: `VERSION <base>
<version> <order> <bump>` with `COUNT`; `REFUSED <code> <concerns>
<message>` (and `SET <json>` for a refused document set), or `REFUSED -`
followed by `RELEASE <field> <value>`, `CARRIED <kind> <ids>`,
`LEFT <kind> <ids>`, `STRIPPED <document> <paths>`, `DOCUMENT <name> <yaml>`
with `COUNT`, and `PRM <name> <yaml>`. Fields are separated by a tab, text
escaped (`\\`, `\n`, `\r`, `\t`), a missing value or an empty list `-`, a
list joined with `,`. No value is a number but a case index or a count.
`UPDATE_RELEASE_FOLDER=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the table and the Dart log.

##### …and the round end

[`corpus/round_end_cases.json`](corpus/round_end_cases.json) pins the end of
a review round of a release (`tom_specs_release_cycles.md` §RCY-MRK-RND; the
report's format is `tom_specs_model/doc/tom_specs_change_report.md`):
`compareSpecVersions` — two versions of a document compared value by value
(content values, form fields by name, headlines, `codeSpec`, `units`), list
items matched by their section id (added, removed, renamed, reordered),
embedded values by their entries' item key — the two views a value is read
through (`specCompareViewText`, `specRoundOriginalText`),
`diffEmbeddedValues`, and `roundEnd`: each change with its change items and
whether it was made without a mark, the changed sections as they stood at
the round start and stand now (their part of the rendition), the change
report (`change-report/1.0`, or `1.2` when it lists the dependency update's
planning writes), the documents with every release change mark removed, and
the refusals. All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

It uses the release change marks' model, document and schemas
(`corpus/change_marks.meta.json`, `corpus/change_marks/`,
`corpus/change_schemas/`) and the release checks' release document
(`corpus/release/release.prm.tomspecs.yaml`). A document of a case is
`{name, file, edits}`: the corpus file read from YAML (unbound), named
`name`, with its `edits` applied in order — plain (`content`, `formField`,
`headline`, `codeSpec`, `units`, `changes`, `embedded`, `addItem`,
`removeItem`, `moveItem`, `itemId`, `clear`) or through a
`SpecChangeWriter` (`markContent`, `markFormField`, `markHeadline`,
`markAddItem`, `markRemoveItem`, `markMoveItem`, `markItemId`,
`markEmbedded`; change items `items`, default `CHI-ITEM-3`, author `alice`,
time `2027-03-01T10:00+01:00`).

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Kind | Inputs | `expect` |
| --- | --- | --- |
| `views` | `texts` | `rows`: `[text, release view, round original]` |
| `embeddedDiff` | `from`, `to` (JSON values), `itemKey` | `changes` (`kind`, `key`, `pointer`, `old`, `new`) |
| `compare` | `from`, `to` (documents), `view` (`release` / `raw`), `model` | `comparison` (`SpecVersionComparison.toJson`: `changes`, `renamed`) |
| `roundEnd` | `prm` (document), `from`, `to` (documents), `round`, `step`, `fromCommit`, `toCommit`, `reportOnly` | `refused` (`code`, `concerns`, `set`, `message`) or `null`; `result` (`SpecRoundEnd.toJson`) or `null`; `report` (the Markdown); `documents` (file name → YAML of each document whose marks were removed) |

<!-- markdownlint-restore -->

The YAML is `SpecDocumentYaml.encode` with the root's tree and no model
version stamp. The refusal codes are `prmInvalid`, `notInWork`,
`fromDocuments` and `toDocuments`, checked in that order; each has a case,
and so has every change kind and every kind of value. The initial
development's round is ended too, no change unattributed. The dependency
update's planning writes have four: a round with only planning writes
(nothing unattributed, the report's section `PLANNING`), one with a planning
write beside an unmarked change (only that change unattributed), an entry
whose interface changed with its planning places (no planning write), and
planning writes beside another entry's change in one value (marked
`planning`, kept out of the attribution).

Both runners write one log —
[`golden/round_end/dart.log`](golden/round_end/dart.log) and
`golden/round_end/typescript.log`, committed — which must be
byte-identical: a header, `FORMAT 1`, then per case a
`CASE <index> <kind> <name>` line and its outcome lines: `VIEW <text>
<release> <original>`; `EMBEDDED <kind> <key> <address> <pointer> <old>
<new>` (old and new compact JSON; `planning` after it for a planning
write); `CHANGE <kind> <what> <path> <fromPath>
<field> <section> <sectionId> <old> <new>` and `RENAMED <from> <to>`;
`REFUSED <code> <concerns> <message>` (and `SET <json>`), or `REFUSED -`
followed by `RELEASE <field> <value>`, `ROUND <round> <step> <fromCommit>
<toCommit>`, `DOCUMENTS <names>`, `ROUNDCHANGE <document> <kind> <what>
<path> <fromPath> <field> <section> <chain> <sectionId> <items>
<unattributed> <old> <new>` (its `EMBEDDED` lines after it), `SECTION
<number> <document> <path> <chain> <changes>`, `START <number> <text>`,
`NOW <number> <text>`, `PLANNING <document> <path> <address> <pointer>
<kind> <old> <new>` per planning write, `REMOVED <file> <path> <field>`,
`DOCUMENT <name>
<yaml>` and `REPORT <text>`; each case ends with `COUNT`. Fields are
separated by a tab, text escaped (`\\`, `\n`, `\r`, `\t`), a missing value or
an empty list `-`, a list joined with `,`. No value is a float.
`UPDATE_ROUND_END=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the table and the Dart log.

##### …and the section history

[`corpus/section_history_cases.json`](corpus/section_history_cases.json)
pins a section's history from a release's round change reports
(`tom_specs_release_cycles.md` §RCY-MRK-HIS): the text readers
`releaseChangeMarksOf` (a text's release change marks with their change
items) and `conflictBlocksOf`, `SpecChangeReport.read` (the embedded section
checked against `change-report/1.0`, the changed sections as they stood and
stand) and `sectionHistory` — the section followed by its path and its
section-id chain (a move keeps it, a rename recorded as an `itemId` change is
followed), the history document (the section at the release's base with every
change of the release marked, each mark naming the change items of the round
marks it overlaps, the conflict blocks and a removal, then round by round),
and the refusals `reportInvalid`, `notRound` and `mixedReleases`, each with a
case. All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

The file holds the round reports once, as `reports` (`{name, text}`): three
rounds of the change-marks document, each ended with `roundEnd` with the
release checks' release document — round 1 changes `FRE-REQU-1`,
`EXTINT-ITEM-1`, `STAGE-STAG-1` and the root's content, round 2 moves
`FRE-REQU-2` before `FRE-REQU-1` and renames `EXTINT-ITEM-1`, round 3 changes
`FRE-REQU-1` again, removes `STAGE-STAG-1` and leaves a take-in's conflict
block — and four variants (a `base-to-release` report, one of another
version, one without its `CHANGES` block, one failing its schema). Cases name
reports by their index.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Kind | Inputs | `expect` |
| --- | --- | --- |
| `marks` | `texts` | `rows`: `[text, marks (kind, removed, added, changeItems), conflict blocks]` |
| `read` | `report` (index) | `refused` (`code`, `concerns`, `message`) or `null`; `report` (`name`, `data`, `sections`) or `null` |
| `history` | `reports` (indexes, in round order), `section`, `chain`, `document` | `refused` or `null`; `result` (`SpecSectionHistory.toJson`) or `null`; `markdown` (the history document) or `null` |

<!-- markdownlint-restore -->

Both runners write one log —
[`golden/section_history/dart.log`](golden/section_history/dart.log) and
`golden/section_history/typescript.log`, committed — which must be
byte-identical: a header, `FORMAT 1`, then per case a
`CASE <index> <kind> <name>` line and its outcome lines: `ROW <text> <marks>
<blocks>` (compact JSON); `REFUSED <json>`, then `DATA <json>` and
`SECTIONS <json>` for a report read, or `RESULT <json>` and `MARKDOWN <text>`
(`-` without a document) for a history. Fields are separated by a tab, text
escaped (`\\`, `\n`, `\r`, `\t`).
`UPDATE_SECTION_HISTORY=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the table and the Dart log.

##### …and the semantic diff

[`corpus/diff_cases.json`](corpus/diff_cases.json) pins the semantic diff of
two specification versions (RC-T1, `tom_specs_release_cycles.md`
§RCY-MRK-REP): `specDiff` — two document sets compared document by document
and section by section, every change `added`, `removed`, `moved` or
`changed` with its old and new value, the word diff of a changed text and its
section's heading change ids; list items matched by section id (moved within
a list, moved and changed, moved into another list by a stored id); embedded
values by entry; the marks modes `accept`, `reject` and `keep`; `--path`; an
empty side; fragments — and `specDiffMarkdown`, the report. Every change
kind, marks mode and refusal code (`fromDocuments`, `toDocuments`) has a
case. All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

Its documents are the release change marks' (`corpus/change_marks.meta.json`,
`corpus/change_marks/`, `corpus/change_schemas/`), built as the round end's
are (`{name, file, edits}`; a `file` of null starts from an empty document).

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `from`, `to` (documents), `marks`, `path` | `refused` (`code`, `set`, `message`) or `null`; `result` (`SpecDiff.toJson`: `from`, `to`, `documents`, `counts`) or `null`; `markdown` (the report) or `null` |

<!-- markdownlint-restore -->

Both runners write one log —
[`golden/diff/dart.log`](golden/diff/dart.log) and
`golden/diff/typescript.log`, committed — which must be byte-identical: a
header, `FORMAT 1`, then per case a `CASE <index> <name>` line and either
`REFUSED <code> <message>` or its `DOCUMENT <document> <root>` lines, each
followed by its `CHANGE <json>` lines, then `COUNTS <json>` and
`MARKDOWN <text>`. Fields are separated by a tab, text escaped (`\\`, `\n`,
`\r`, `\t`). `UPDATE_DIFF=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the table and the Dart log.

##### …and the impact set

[`corpus/impact_set_cases.json`](corpus/impact_set_cases.json) pins the
impact set of a release (RC-T4, `tom_specs_release_cycles.md` §RCY-PTH-P0):
`SpecImpactVerdicts.read` (the change analyst's `impact/verdicts.yaml`,
verdicts `affected`, `needed`, `unaffected` per subtree, a deeper path
overriding, for the change items named), `readImpactTestsMap`, `impactSet` —
the sections written and relied on with their change items, the CodeSpecs
areas and IR documents (routing and extracts), the tests and the code (a
back-link index), per change item and in total, the notes for an input not
given — and `impactEvaluationMarkdown`. Every finding (`missingVerdict`,
`unknownPath`, `invalidVerdict`, `unknownChangeItem`, `duplicateVerdict`,
`noChangeItems`) and refusal (`verdictsInvalid`, `testsMapInvalid`) has a
case. All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

Every case runs over the walk of the shared Demo document (`model.meta.json`,
`state.json` as `Demo`, the absent `Sidecar` walked too), the area catalogue
of [`corpus/codespecs_extract_cases.json`](corpus/codespecs_extract_cases.json)
and, when it says `extracts: true`, that file's extracts of the same
document.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `verdicts` (YAML text), `extracts` (bool), `backlinks` (a `codespecs-backlinks` index or `null`), `tests` (YAML text or `null`), `product`, `version` | `refused` (`code`, `message`) or `null`; `result` (`SpecImpactSet.toJson`: `findings`, `set`) or `null`; `evaluation` (the Markdown) or `null` |

<!-- markdownlint-restore -->

Both runners write one log —
[`golden/impact_set/dart.log`](golden/impact_set/dart.log) and
`golden/impact_set/typescript.log`, committed — which must be
byte-identical: a header, `FORMAT 1`, then per case a `CASE <index> <name>`
line and either `REFUSED <code> <message>` or its `FINDING <json>` lines,
`SET <yaml>` (`-` without a set) and `EVALUATION <text>`. Fields are
separated by a tab, text escaped (`\\`, `\n`, `\r`, `\t`).

`UPDATE_IMPACT_SET=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the table and the Dart log.

##### …and the release report

[`corpus/release_report_cases.json`](corpus/release_report_cases.json) pins
the change report of a release (BP-9, `tom_specs_release_cycles.md`
§RCY-MRK-REP): `releaseReport` — the round reports in the order given, named
`rounds/<nn>_<round>.change-report.md`, the base-to-release report
(`baseToReleaseReport`, `change-report/1.0`, `kind: base-to-release`), the
completeness check (every change from the base covered by a change of a
round report of the same document, path and field, else `escapedChange`; an
initial development not checked) and the index (`change-report/1.1`,
`Kind: release`). Every refusal (`notRound`, `reportInvalid`,
`fromDocuments`, `toDocuments`) has a case, and so has a release whose
release document differs from its base's only by the dependency update's
planning writes: listed apart in the base-to-release report
(`change-report/1.2`), counted in the index, never escaped. All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

The round reports are those of
[`corpus/section_history_cases.json`](corpus/section_history_cases.json)
(`reports`, by index): three rounds of the change-marks document. The base
is that document (`change_marks/change_marks.sbp.tomspecs.yaml`), the release
the document as the third round left it,
[`corpus/release_report/release.sbp.tomspecs.yaml`](corpus/release_report/release.sbp.tomspecs.yaml),
written by the Dart builder. Documents are built as the round-end tier
builds them (`{name, file, edits}`).

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `rounds` (report indexes), `base` (documents, or `null` for an initial development), `release` (documents), `kind`, `baseVersion` | `refused` (`code`, `message`) or `null`; `result` (`SpecReleaseReport.toJson`) or `null`; `files` (the round files' names) or `null`; `baseToRelease` (its report) or `null`; `index` or `null` |

<!-- markdownlint-restore -->

Both runners write one log —
[`golden/release_report/dart.log`](golden/release_report/dart.log) and
`golden/release_report/typescript.log`, committed — which must be
byte-identical: a header, `FORMAT 1`, then per case a `CASE <index> <name>`
line and either `REFUSED <code> <message>` or `RESULT <json>`,
`FILES <names>`, `BASE-TO-RELEASE <text>` and `INDEX <text>`. Fields are
separated by a tab, text escaped (`\\`, `\n`, `\r`, `\t`).

`UPDATE_RELEASE_REPORT=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the table, the release document and the
Dart log.

##### …and the change set

[`corpus/change_set_cases.json`](corpus/change_set_cases.json) pins the
change set of a release written (`tom_specs_release_cycles.md` §RCY-MOD):
`applyChangeSetOps` — `add` (the next number after the highest id, links
sorted into features, requirements and stages), `take`, `remove` (a proposed
or taken item; its id may be given again), `drop` and `move` (from
`specified` on, the reason kept), all or nothing, every operation answered
with its item, status and `confirm` flags (`fixSized`, `urgent`) or its
refusal. Every refusal code (`invalidOp`, `releaseClosed`,
`initialDevelopment`, `kindRefusesCategory`, `featureBlocked`, `todoInSet`,
`wrongStatus`, `unknownItem`, `unknownLink`) has a case. All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

Every case runs over the release tier's documents
([`corpus/release/`](corpus/release/), the model `release.meta.json`): a
minor release in work whose items stand in every status, and its Blueprint.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `edits` (the release tier's edits on the `PRM`), `blueprint` (bool), `ops` (`SpecChangeSetOp.toJson` each) | `refused` (`code`, `message`: the whole call) or `null`; `result` (`SpecChangeSetResult.toJson`) or `null`; `changeSet` (the new `PRM`'s items, without `path` and `defect`) or `null` |

<!-- markdownlint-restore -->

Both runners write one log —
[`golden/change_set/dart.log`](golden/change_set/dart.log) and
`golden/change_set/typescript.log`, committed — which must be byte-identical:
a header, `FORMAT 1`, then per case a `CASE <index> <name>` line and either
`REFUSED <code> <message>` or `RESULT <applied> <featureCheck>`, one
`OP <json>` line per operation and `CHANGESET <json>` (`-` when nothing was
applied). Fields are separated by a tab, text escaped (`\\`, `\n`, `\r`,
`\t`).

`UPDATE_CHANGE_SET=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the table and the Dart log.

##### …and the three-way merge

[`corpus/three_way_merge_cases.json`](corpus/three_way_merge_cases.json)
pins the three-way merge of two versions of a specification against their
common base (`tom_specs_release_cycles.md` §RCY-PAR-TAK): `mergeThreeWay` —
list items added, removed and moved (within a list and to another parent, by
section id), values merged per section (paragraphs, form fields by name,
typed values, headlines), embedded values as data by item key, heading change
ids as sets, marks kept, every difference both sides made written as an
`X-<n>` block — and `splitIntoFragments`. It runs over the change-marks
tier's model and document (`change_marks.meta.json`,
`change_marks/change_marks.sbp.tomspecs.yaml`), the documents built as the
round-end tier builds them (`{file, edits}`). The team review merge's table,
`review_merge_cases.json`, is untouched: the three-way merge works on its
engine beside it. All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `kind` (`merge`, or `split`: `ours` given as fragments `{name, file, edits}`), `base`, `ours`, `theirs` (`{file, edits}`), `path` | `result` (`SpecThreeWayReport.toJson` with `clean`); `yaml` (the merged document's YAML) or, with `split`, `fragments` ({name: YAML}) |

<!-- markdownlint-restore -->

Both runners write one log —
[`golden/three_way_merge/dart.log`](golden/three_way_merge/dart.log) and
`golden/three_way_merge/typescript.log`, committed — which must be
byte-identical: a header, `FORMAT 1`, then per case a `CASE <index> <name>`
line, `RESULT <json>` and either `YAML <text>` or one `FRAGMENT <name> <text>`
line per fragment. Fields are separated by a tab, text escaped (`\\`, `\n`,
`\r`, `\t`).

`UPDATE_THREE_WAY_MERGE=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the table and the Dart log.

##### …and the take-in

[`corpus/take_in_cases.json`](corpus/take_in_cases.json) pins the take-in
(`tom_specs_release_cycles.md` §RCY-PAR-TAK): `takeIn` merges a released
patch (1.0.2) into a minor in work (1.1.0) against their base (1.0.0) —
every taken-in change marked with the qualified items of its section in the
released folder (one already qualified by a third release kept), the items in
the heading change ids, the release's own mark kept, a value both changed
differently left as a block beside the release's value, `takenIn` recorded,
the document-set checks run and the taken-in paths set against an impact
set. Every refusal (`noBase`, `pastPhase3`, `notReleased`, `wrongDirection`,
`baseMismatch`, `prmInvalid`) has a case, and so does `alreadyTakenIn`. It
runs over the change-marks tier's model and document and the release tier's
release document, built as the round-end tier builds them (mark edits
included). All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `release`, `from`, `base` (each `{sbp, prm}` as `{file, edits}`), `others` (release documents), `impact` (or null), `phase` (or null) | `refused` (`code`, `message`) or `null`; `result` (`SpecTakeInResult.toJson`) or `null`; `documents` ({name: YAML} of the changed documents) and `prm` (YAML) or `null` |

<!-- markdownlint-restore -->

Both runners write one log —
[`golden/take_in/dart.log`](golden/take_in/dart.log) and
`golden/take_in/typescript.log`, committed — which must be byte-identical: a
header, `FORMAT 1`, then per case a `CASE <index> <name>` line and either
`REFUSED <code> <message>` or `RESULT <json>`, one `DOCUMENT <name> <yaml>`
line per changed document and `PRM <yaml>`. Fields are separated by a tab,
text escaped (`\\`, `\n`, `\r`, `\t`).

`UPDATE_TAKE_IN=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the table and the Dart log.

##### …and the replay

[`corpus/replay_cases.json`](corpus/replay_cases.json) pins the replay
(`tom_specs_release_cycles.md` §RCY-PAR-REP): `replay` sets up a released
emergency (1.0.3) as the patch 1.1.1 on the released minor 1.1.0 — the release
folder created from the minor, one proposed change item per item the emergency
did not drop or move (or per selected item), title, category and links copied,
`replaces: 1.0.3:CHI-ITEM-<n>`, and the version in its `replays`; `oweReplay`
records in the minor in work that it owes that replay (`owedReplays`), once;
`owedReplayStates` settles each owed replay by the `replays` of the product's
release documents, another product's ignored. Every refusal of `replay` and
`oweReplay` (`prmInvalid`, `notReleased`, `productMismatch`,
`alreadyTakenIn`, `wrongDirection`, `unknownItem`, `nothingToReplay`,
`kindRefusesCategory`, `notInWork`) has a case, and so do two of the release
folder's (`versionUsed`, `versionBump`). It runs over the release tier's model
and documents. All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Kind | Inputs | `expect` |
| --- | --- | --- |
| `replay` | `items` (a release document as `{name, file, edits}`), `onto` (`{prm, documents}`), `request` (`version`, `line`, `select`), `releases` | `refused` (`source` `replay` or `folder`, `code`, `concerns`, `message`) or `null`; `result` (`SpecReplayResult.toJson`) or `null`; `prm` (YAML) or `null` |
| `owe` | `release`, `items` (release documents), `date` | `refused` or `null`; `result` (`SpecOweReplayResult.toJson`) or `null`; `prm` (YAML) or `null` |
| `states` | `release`, `product` (release documents) | `states` (`SpecOwedReplayState.toJson` each) |

<!-- markdownlint-restore -->

Both runners write one log —
[`golden/replay/dart.log`](golden/replay/dart.log) and
`golden/replay/typescript.log`, committed — which must be byte-identical: a
header, `FORMAT 1`, then per case a `CASE <index> <kind> <name>` line and
either `REFUSED <source> <code> <concerns> <message>`, or `RESULT <json>` and
`PRM <yaml>`, or per owed replay `STATE <version> <settled> <settled by>`.
Fields are separated by a tab, text escaped (`\\`, `\n`, `\r`, `\t`).

`UPDATE_REPLAY=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the table and the Dart log.

##### …and the cross-product check

[`corpus/sync_check_cases.json`](corpus/sync_check_cases.json) pins the
cross-product check over shared sections (`tom_specs_release_cycles.md`
§RCY-SYN-CHK, `tom_specs_model_rules.md` §9.7.1): `syncCheck` pairs each
shared section our register declares with the partner's declaration (the two
paths crossed, a path naming a list item by position or by section id, one
provider and one consumer), compares the two copies value by value (list
items by stored section id) and with the agreed version, and answers one
verdict per section. Every verdict has a case: `equal` (without an agreed
version, with one, both changed the same way, `subset`), `changedHere`,
`changedThere`, `conflict` (without an agreed version and with one),
`oneSided` (not declared back, a path holding nothing, two consumers, an id
renamed on one side), `notComparable` (a value only the partner's model
version has, alone and beside a real difference), `partnerUnavailable`; and
three products checked pairwise, a share of a whole list, and the sections
of one synchronization point. The second model version is
[`corpus/sync_partner.meta.json`](corpus/sync_partner.meta.json), the release
tier's model with a field `protocol` on the external interface's form. All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `ours`, `partner` (each `{product, model, documents}`, the partner `null` when not given; `model` `release` or `partner`; documents `{name, file, edits}`), `partnerProduct`, `agreed` (`{<entry id>: {document, path}}`), `only` (or null) | the result (`SpecSyncResult.toJson`): per section its verdict, reason, differences (`path`, `old`, `new`), the places not comparable and the heading change ids of both copies |

<!-- markdownlint-restore -->

Both runners write one log —
[`golden/sync_check/dart.log`](golden/sync_check/dart.log) and
`golden/sync_check/typescript.log`, committed — which must be byte-identical:
a header, `FORMAT 1`, then per case a `CASE <index> <name>` line, per section
`SECTION <section> <side> <verdict> <reason>`, an `ENTRY <place> <old> <new>`
line per difference, `NOTCOMPARABLE <places>` and `ITEMS <ours> <partner>`
where there are any, and `CLEAN true|false`. Fields are separated by a tab,
text escaped (`\\`, `\n`, `\r`, `\t`).

`UPDATE_SYNC_CHECK=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the table, the second model and the Dart
log.

##### …and the consolidation of a major

[`corpus/consolidate_cases.json`](corpus/consolidate_cases.json) pins the
consolidation (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ):
`consolidate` reads the released releases' delivery records and answers per
feature, requirement and stage the release that delivered it, per change item
its status, the releases and lines it was delivered on and the items replaying
it, what was planned and not delivered, and the open dependency changes of the
newest release. Its cases: a major of three released releases and one in work,
a replay on two lines, a replay on its own line, a take-in counted once at its
original release, a feature switched off and delivered later, nothing
released, and every finding (`deliveredWithoutRelease`, `deliveredTwice` for
an item and for a feature, `notReleased`, `baseMissing`). Each release is the
release tier's release document rewritten by its edits, read with the tier's
Blueprint as its copy. All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `releases`: each `{name, edits}` (the corpus `PRM` edited: release part, change set, delivery record) | the result (`SpecConsolidation.toJson`): `product`, `major`, `releases`, `leftOut`, `features`, `requirements`, `stages`, `items`, `notDelivered`, `openDependencyChanges`, `findings` |

<!-- markdownlint-restore -->

Both runners write one log —
[`golden/consolidate/dart.log`](golden/consolidate/dart.log) and
`golden/consolidate/typescript.log`, committed — which must be
byte-identical: a header, `FORMAT 1`, then per case a `CASE` line, `MAJOR`,
`RELEASES` and `LEFTOUT`, a `FEATURE` / `REQUIREMENT` / `STAGE` line per entry,
an `ITEM` line per change item, `NOTITEM`, `NOTFEATURE` and `NOTSTAGE` lines,
an `OPEN` line per open dependency change and a `FINDING` line per finding.
Fields are separated by a tab, text escaped (`\\`, `\n`, `\r`, `\t`).

`UPDATE_CONSOLIDATE=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the table and the Dart log.

##### …and the dependency double check

[`corpus/dep_check_cases.json`](corpus/dep_check_cases.json) pins the
dependency double check (`tom_specs_release_cycles.md`, the dependency
changes; `tomspecs :spec-dep-check`): `checkDependencies` compares a release
document's dependency changes and change set with a snapshot of the todo
files, and with the integration specification for the body drift and the
missing dependency changes. Its model
[`corpus/dep_check.meta.json`](corpus/dep_check.meta.json) is the release
tier's with an integration specification `IIS` cut down to its external
interfaces, each with its identification form (external system, provider,
offered as is); its documents are the release tier's Blueprint and `PRM` and
[`corpus/dep_check/dep_check.iis.tomspecs.yaml`](corpus/dep_check/dep_check.iis.tomspecs.yaml).
Every finding code has a case that finds it and one that passes: an entry not
filed (and excused by `--since`), an orphan todo, a status, a flow status, a
flow not run and a source naming another release (accepted when another
release of the product has the entry for the same interface, refused for
another interface), the body drift on each side (ours, theirs, unknown without
the section at the extract's commit), a member no entry lists, readiness
without a gate and at gates `G3.1`, `G3.2` and `G6.2`, an unneeded entry, a
missing dependency change, a deleted record, and the change items' codes.
All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `documents`, `edits` (as the release tier applies them); `todos` (the snapshot: `ref`, `status`, `source`, `change_item`, `body`, `body_type`, `deleted`, `processes`, `members`); `options`: `unreadable`, `excused`, `gate`, `prmFile`, `otherReleases` [{documents, edits}], `integrationAt` {commit: {documents, edits}} | `findings` (`SpecDepCheckFinding.toJson`: `code`, `entry`, `item`, `todo`, `side`, `detail`, each present when it applies) |

<!-- markdownlint-restore -->

Every runner writes one log —
[`golden/dep_check/dart.log`](golden/dep_check/dart.log) and
`golden/dep_check/<language>.log` beside it, committed — all byte-identical:
a header, `FORMAT 1`, then per case a `CASE` line, an `F` line per finding
(code, entry, item, todo, side, detail; `-` for an absent part) and the
`COUNT`. Fields are separated by a tab, text escaped (`\\`, `\n`, `\t`).

`UPDATE_DEP_CHECK=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the model, the integration specification, the
table and the Dart log.

##### …and the dependency update

[`corpus/dep_update_cases.json`](corpus/dep_update_cases.json) pins the
dependency update (`tom_specs_release_cycles.md` §RCY-DEP-BAC, §RCY-DEP-UPD;
`tomspecs :spec-dep-update`): `planDependencyUpdate` plans what is to be filed
for a release document's dependency changes, back-syncs the filed todos into
the entries, runs the double check on the `PRM` as written, writes the
planning state (`spec.generated`, `spec.state`, `spec.plannedAvailability`,
`spec.providerRelease`, `spec.providerReleaseStatus`) with `setEmbedded` and
lists the proposals; `applyDependencyUpdate` reads the extension's record of
what it created into `spec.generated` first. Its model
[`corpus/dep_update.meta.json`](corpus/dep_update.meta.json) is the dependency
check's with a stage carrying the features it includes; its documents are the
release tier's Blueprint, the dependency check's integration specification and
[`corpus/dep_update/dep_update.prm.tomspecs.yaml`](corpus/dep_update/dep_update.prm.tomspecs.yaml),
the release tier's `PRM` with a provider of every kind and two
synchronization points with the internal partner. The cases: a clean
baseline; the filing for every provider kind (a candidate with its `due`, a
group of change todos with its phases, a member into a filed group, a fork
with and without a date, a negotiation, a watch with its optional request);
every row of the back-sync (status and flow status, `due`, the provider
release planned, in work, released and not read, a candidate not yet taken,
refused, a cancelled todo, a change in work and available, an agreed
negotiation, a withdrawn entry with its message, an entry moved from another
`PRM`); the takeable features and ready stages; every proposal kind; the
applied record and its refusal; and the refusals of a block that is no list
and one that does not read (stored as written through `rawDepch`, as the
Markdown reader keeps it). All nine runtimes replay it, each writing its
golden log byte-identical to `dart.log`; the parity table of
`tom_som_dart_runtime`'s `conformance:` section names all nine.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `documents`, `edits`; `todos` (the snapshot, `due` included); `options`: `ownerQuest`, `prmSource`, `interfaceBodies` (`DEP-<n>` → extract), `providerReleases` (`<product>@<version>` → status), `phaseDates` (`phase<n>` → date), `integrationAt` {commit: {documents, edits}}, `gate`, `applied` (the extension's record), `rawDepch` (the dependency changes stored as this text) | `refused` {code}, or `plan` (`SpecDepUpdatePlan.toJson`, format `dependency-update-plan/1.0`) and `depch` (the dependency changes' text after the write) |

<!-- markdownlint-restore -->

Every runner writes one log —
[`golden/dep_update/dart.log`](golden/dep_update/dart.log) and
`golden/dep_update/<language>.log` beside it, committed — all byte-identical:
a header, `FORMAT 1`, then per case a `CASE` line and either `REFUSED` with
the code or one line per plan entry (`C` create, `U` update, `P` place, `PR`
proposal, `M` message, `W` write; JSON, a body by its length), an `F` line per
finding, the `D`erived part and the dependency changes' text (`T`). Fields are
separated by a tab, text escaped (`\\`, `\n`, `\t`).

`UPDATE_DEP_UPDATE=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the model, the `PRM`, the table and the Dart
log.

##### …and the candidates sync

[`corpus/candidates_sync_cases.json`](corpus/candidates_sync_cases.json) pins
the specification's open scope in the candidates group
(`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs
:spec-candidates-sync`): `planCandidatesSync` plans what keeps a product's
candidates group level with the Solution Blueprint — the groups to make sure
of (the candidates group, one group per open stage, the deferred group), the
candidates to create (category C, the candidate process at `accepted`,
`blocked` with `blocked_by` while a generated todo of a dependency change
that names the feature, its stage or the deferred item in `neededBy` is
open), the fields to update, the candidates to move to another stage's group
and the todos to cancel with a note. Its model
[`corpus/candidates_sync.meta.json`](corpus/candidates_sync.meta.json) is the
release tier's with a feature carrying its description and stage assignment,
a stage naming its features, and a deferred list; its
documents are
[`corpus/candidates_sync/candidates_sync.sbp.tomspecs.yaml`](corpus/candidates_sync/candidates_sync.sbp.tomspecs.yaml)
(three stages, six features, two deferred features),
[`corpus/candidates_sync/candidates_sync_100.prm.tomspecs.yaml`](corpus/candidates_sync/candidates_sync_100.prm.tomspecs.yaml)
(released, delivering the first stage and one feature) and
[`corpus/candidates_sync/candidates_sync_110.prm.tomspecs.yaml`](corpus/candidates_sync/candidates_sync_110.prm.tomspecs.yaml)
(in work, so it delivers nothing; its dependency changes name the audit feed
and a deferred feature). The cases: the first sync; the same
specification again (nothing planned), also with the group members named
by their id alone as a todo file names them; a changed, a moved, a removed and a
delivered feature; a taken candidate and a taken stage group, left alone; a
candidate unblocked and blocked again; a stage an entry names, blocking its
features; a withdrawn release, whose entries block nothing; and the Blueprint of the next release
folder. The snapshot of every case after the first is the first plan applied,
and the Dart runner checks that every plan, applied, leaves nothing to plan.
All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `documents`, `edits` (the Blueprint); `releases` [{documents, edits}] (each a `PRM`); `todos` (the snapshot, with `title`, `description`, `product`, `group_kind`, `blocked_by`); `options`: `quest`, `product`, `blueprintSource` | `plan` (`SpecCandidatesSyncPlan.toJson`, format `candidates-sync-plan/1.0`) |

<!-- markdownlint-restore -->

Every runner writes one log —
[`golden/candidates_sync/dart.log`](golden/candidates_sync/dart.log) and
`golden/candidates_sync/<language>.log` beside it, committed — all
byte-identical: a header, `FORMAT 1`, then per case a `CASE` line, an `R` line
(the released releases read and the candidates group) and one JSON line per
plan entry (`G` group to make sure of, `C` create, `U` update, `MV` move, `X`
cancel, `F` finding). Fields are separated by a tab.

`UPDATE_CANDIDATES_SYNC=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the model, the documents, the table and the
Dart log.

##### …and the review notation in the YAML form

[`corpus/review_form_cases.json`](corpus/review_form_cases.json) proves that
review annotations in a document's YAML form behave exactly as in its Markdown
rendition (SOM §11.9, §12), which a host that reviews `*.tomspecs.yaml`
directly relies on (the webwork quest's D39,
`wave1b.spec_review.webwork.md` §14). Each case starts from one
fixture of the demo model (`model.meta.json`): a summary with a question, a
comment, marks with and without attribution tokens, and a form field with a
mark. It runs its operations twice — on the document read from the fixture's
YAML form and on the document read from its Markdown rendition — and the
renditions of the two results must be **equal byte for byte**, the operations'
results equal too. The cases: a question answered; a comment added; an inline
mark accepted and one rejected; a mark in a form field accepted; a commented
highlight decided with its attribution token; a tracked change written with
`setMarked` in a value and in a form field. A **team round** case builds each
copy (two team members and a guest) by applying the member's edits to the base
in either form, reads the copy back in that form as a returned file, merges the
copies with the runtime's review merge (SOM §11.9.9), and compares the merged
documents' renditions and the merge reports. The demo model has no review team,
so the guest question is reported and not written into the document, the same
in both forms.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `state` (the fixture); `ops` (the annotation ops of `annotation_cases.json`, plus `setContent` and `setFormField` for a reviewer's plain edits); a team round: `team` and `copies` [{memberId, displayName, role, ops}] | `results` (the ops' results), or `report` (the merge report); `yaml` (the YAML form of the result); `rendition` (its Markdown rendition); `sameAsMarkdown` (the Markdown side gave the same) |

<!-- markdownlint-restore -->

The Dart reference writes the file (`UPDATE_CORPUS=1 dart test
test/conformance_test.dart` in `tom_som_dart_runtime`); all nine runtimes
replay it, each case to its `expect` with `sameAsMarkdown` true, and the
parity table of `tom_som_dart_runtime`'s `conformance:` section names all
nine.

##### …and the canonical form of a value's Markdown

[`corpus/value_markdown_cases.json`](corpus/value_markdown_cases.json) pins
`specNormalizeValueMarkdown` (SOM §11.3, *Markdown inside a value*): each rule
of the canonical form with its non-cases — tables, `_x_` emphasis,
same-document references, bold lines as lead-ins, placeholders, bare URLs,
blank lines, list nesting — and what it never touches (fenced code,
blockquotes, review marks, the reading notation). A case is
`{name, input, expect, unchanged}`: a runner normalizes `input` to `expect`,
normalizes `expect` again and gets it back (the fixed point), and checks that
`unchanged` says whether `expect` is the input as written.

Its `renditionCases` read a document back from its rendition (SOM §11.7): a
case is `{name, state, edits, expect}`, and a runner renders `state`, parses
the rendition and stages its values — each Markdown value in its canonical
form, a stored `[ID]` written as a link to its heading and read back as
`[ID]`, a `code` field as written — then replaces each `edits` pair
(`[from, to]`, once) in the rendition and checks that the edited rendition
stages the same values (`editedStagesTheSame`): a reformatting is no edit.
`expect` holds the `rendition`, the `staged` values and that flag.

The Dart reference writes the file (`UPDATE_CORPUS=1 dart test
test/conformance_test.dart` in `tom_som_dart_runtime`); all nine runtimes
replay it, both its `cases` and its `renditionCases`.

##### …and the history reset at a major

[`corpus/major_baseline_cases.json`](corpus/major_baseline_cases.json) pins
the history reset (`tom_specs_release_cycles.md` §RCY-MAJ): `majorBaseline`
writes the baseline entry `RVENT-REVS-BASELINE-<major>` into each document's
revision history and drops the previous major's entries, each only when its
`changeId` is reachable at the previous major's tag. The git check is stubbed:
a case lists the revisions it confirms (`reachable`). The tier has its own
small model and documents, built by the Dart reference:
[`corpus/major_baseline.meta.json`](corpus/major_baseline.meta.json) (a
Blueprint with its document control and business rules carrying
clarifications, a release document with its header and revision history) and
`corpus/major_baseline/`. Its cases: both documents written, the author given,
an entry not reachable and one naming no revision (`unreachableRevision`), a
document with the baseline entry already (`unchanged`), a document without
revision entries, one holding no root (`noRevisionHistory`), and every other
refusal (`releaseReleased`, `notMajor`, `previousNotReleased`,
`previousNoTag`). All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `release`, `previous` (version, kind, status, tag), `reachable`, `deliveryRecord`, `date`, `author`, `edits` to the two documents | the result (`SpecMajorBaseline.toJson`: `major`, `release`, `previous`, `tag`, `deliveryRecord`, `entry`, `documents`) and `written` (each written document's revision list), or `refused` |

<!-- markdownlint-restore -->

Both runners write one log —
[`golden/major_baseline/dart.log`](golden/major_baseline/dart.log) and
`golden/major_baseline/typescript.log`, committed — which must be
byte-identical: a header, `FORMAT 1`, then per case a `CASE` line and either a
`REFUSED` line with an `UNREACHABLE` line per entry listed, or a `BASELINE`
and an `ENTRY` line, and per document a `DOCUMENT` line with a `DROPPED` line
per entry dropped and a `KEPT` line per entry the written document holds.
Fields are separated by a tab, text escaped (`\\`, `\n`, `\r`, `\t`).

`UPDATE_MAJOR_BASELINE=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the model, the documents, the table and the
Dart log.

##### …and the clarification merge at a major

[`corpus/clarification_cases.json`](corpus/clarification_cases.json) pins the
clarification merge that follows the history reset
(`tom_specs_release_cycles.md` §RCY-DEF-MRG). `clarificationWorklist` lists,
per item that holds clarifications (a criterion or example with an `origin`),
its main text, each clarification with the tests mapped to it, and the
clarifications that overlap (same item, same `when`); `testMappingsOfBacklinks`
reads a back-link index (`codespecs-backlinks`) as the test mapping;
`checkClarifications` checks the documents after the merge against the
worklist as the author edited it: each clarification `folded`, `combined`,
`kept` (with a reason) or `notFolded`, with the findings
`clarificationNotFolded` and `clarificationTestUnmapped`. The tier reuses the
history reset's model and documents (`corpus/major_baseline.meta.json`,
`corpus/major_baseline/`). Its cases: the worklist with tests and a change
item, without either, from a back-link index, with a second item and a test
mapped by a path below the clarification, and of a document without
clarifications; the check with nothing merged, with the merge done (folded,
combined, kept), with a test left unmapped, an origin lost and a clarification
kept without a reason, with both overlapping clarifications gone, and with
back-link indexes before and after the merge. All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `kind` (`worklist` or `check`), `tests` or `backlinks`; a worklist: `changeItem`, `edits` to the documents; a check: `worklistTests` or `worklistBacklinks`, `decisions` written into the worklist, `edits` (the merge) | `tests` (the mapping a back-link index gave) and `worklist` (`SpecClarificationWorklist.toJson`) or `check` (`SpecClarificationCheck.toJson`: `clarifications` with their outcomes, `findings`) |

<!-- markdownlint-restore -->

Both runners write one log —
[`golden/clarification/dart.log`](golden/clarification/dart.log) and
`golden/clarification/typescript.log`, committed — which must be
byte-identical: a header, `FORMAT 1`, then per case a `CASE` line, a `TEST`
line per mapping a back-link index gave, and for a worklist a `WORKLIST` line,
per item an `ITEM` line with a `CLARIFICATION` line per clarification and an
`OVERLAP` line per group, for a check an `OUTCOME` line per clarification and
a `FINDING` line per finding. Fields are separated by a tab, text escaped
(`\\`, `\n`, `\r`, `\t`).

`UPDATE_CLARIFICATION=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the table and the Dart log.

##### …and release views and traces

[`corpus/release_views_cases.json`](corpus/release_views_cases.json) pins the
view filter and the trace: `releaseView` judges every item that belongs to
features (an entry of the feature register, or an item naming one in
`featureId`) as `release`, `later` or `deferred` (all its features
`prioritizationStatus: Deferred`), marks them in their headline or omits
them, restricted to a path or a list; `specTrace` follows a change item (own
or qualified) or a section through the heading change ids to the routed
areas, the extract entries, the back-link declarations and the mapped tests,
with the trace strip. The inputs are data (routes, extract entries, a
back-link index, a test map, the last run, the phase, change items with
their evidence). The tier has its own small model and document, built by the
Dart reference: [`corpus/release_views.meta.json`](corpus/release_views.meta.json)
and `corpus/release_views/`. All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `kind: view`: `features`, `later`, `path` | the view (`SpecReleaseView.toJson`) and per document the items kept with their headlines |
| `kind: trace`: `item` or `section`, `routes`, `extracts`, `backlinks`, `tests`, `runs` (each null when not given), `phase`, `changeItems` | the trace (`SpecTrace.toJson`) |

<!-- markdownlint-restore -->

Both runners write one log —
[`golden/release_views/dart.log`](golden/release_views/dart.log) and
`golden/release_views/typescript.log`, committed — which must be
byte-identical: a header, `FORMAT 1`, then per case a `CASE` line and, for a
view, `FEATURES`, `DEFERRED`, an `ITEM` line per item judged and a `KEPT`
line per item kept; for a trace, a `SECTION` line per section, `ITEMS`,
`AREAS`, `EXTRACTS`, `CODE`, `TESTS` and `STRIP`. Fields are separated by a
tab, text escaped (`\\`, `\n`, `\r`, `\t`).

`UPDATE_RELEASE_VIEWS=1 dart test test/conformance_test.dart` (in
`tom_som_dart_runtime`) rewrites the model, the document, the table and the
Dart log.

##### …and the defect tools' document side

[`corpus/defect_criteria_cases.json`](corpus/defect_criteria_cases.json) pins
`specCriteria`, the document side of the defect tools
(`tom_specs_release_cycles.md` §RCY-DEF-CLA): every criterion and example of a
document set — the examples-and-criteria facet (`FACRIT`, `FAEXM`) and the
places that count as it (acceptance criteria `ACE`, requirement test cases
`RQTSC`, rule examples `RULEXM`, interface test scenarios `INTESC`) — with its
section id, kind, the item it belongs to and its `origin`; one with an origin
is a clarification. Its cases: every place with two clarifications, an origin
removed and another added, a list emptied. The tier has its own small model
and document, built by the Dart reference:
[`corpus/defect_criteria.meta.json`](corpus/defect_criteria.meta.json) and
`corpus/defect_criteria/`. All nine runtimes replay it, each writing its golden log byte-identical
to `dart.log`; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `edits`: `formField` (`path`, `field`, `value`) or `clear` (`path`) applied to the document first | `criteria` (each `SpecCriterion.toJson`) |

<!-- markdownlint-restore -->

Both runners write one log —
[`golden/defect_criteria/dart.log`](golden/defect_criteria/dart.log) and
`golden/defect_criteria/typescript.log`, committed — which must be
byte-identical: a header, `FORMAT 1`, then per case a `CASE` line, a
`CRITERION` line per entry (document, section id, kind, item id, origin or
`-`) and a `CLARIFICATIONS` line. Fields are separated by a tab, text escaped
(`\\`, `\n`, `\r`, `\t`).

[`corpus/section_extract_cases.json`](corpus/section_extract_cases.json) pins
the interface extract across the documents of a set (SOM §12.9,
`tom_specs_model_rules.md` §9.7.1; tom_specs rcyfin2): `sectionExtract` keeps
the section and, one level deep, the entries its reference fields name; an id
its own document does not hold is taken from another document of the set (the
Blueprint looked in last), which becomes a fragment of its own, and `external`
lists only the ids no document holds. Its model
[`corpus/section_extract.meta.json`](corpus/section_extract.meta.json) is the
dependency check's with an interface form that refers to the Blueprint's
features, to the interfaces of its own document and to error codes no document
holds; its documents are
[`corpus/section_extract/section_extract.iis.tomspecs.yaml`](corpus/section_extract/section_extract.iis.tomspecs.yaml)
and the release tier's Blueprint. The cases: the extract across the two
documents, the same without the set, an interface that names nothing. Each
`expect` holds the extract rendered with the SOM renderer, the section's own
document and each fragment of its root. The dependency check's tier has a case
with such a multi-document body (`depBodyDrift-none-with-a-fragment-of-another-document`):
only its first document is compared. All nine runtimes replay both; the
parity table of `tom_som_dart_runtime`'s `conformance:` section names all nine.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `documents` (the set), `document` (the section's), `path`, `set` (pass the set) | `referenced`, `external`, `fragments` [{`name`, `rootType`, `referenced`}], `markdown` {`document`, `fragments` {name: rendition}} |

<!-- markdownlint-restore -->

[`corpus/yaml_reader_cases.json`](corpus/yaml_reader_cases.json) pins that
every runtime's YAML reader reads every line of a text or refuses the text
(tom_specs yamlstrict1): a line of a mapping without a key, and text left after
the top-level node (a dedent back past it), are refused as invalid YAML, never
skipped. Skipping them read a shorter document than the file held, and a save
then dropped the rest. A `parse` case runs the runtime's YAML reader; a `decode`
case runs the document decoder on `expected.tomspecs.yaml` with one unindented
line inserted after a block scalar. The cases: the three refused texts (a
keyless line, a text after the top-level node, a block scalar ended by an
unindented line), a well-formed text and an empty one read to their values,
and the document refused. The case pins only the refusal: the line a refusal
names is pinned by each runtime's own test, because the readers differ there —
the hand-written readers and PyYAML name the line they cannot read,
`package:yaml` (Dart) the line where its scanner notices the problem. All nine
runtimes replay it; the parity table of `tom_som_dart_runtime`'s `conformance:`
section names all nine.

<!-- markdownlint-capture -->
<!-- markdownlint-disable MD013 -->

| Inputs | `expect` |
| --- | --- |
| `kind` (`parse` or `decode`), `text`; `rootType` (decode) | `refused: true` (the runtime's YAML syntax error or the decoder's format error, never a value), or `value` (compared as JSON, every scalar a string) |

<!-- markdownlint-restore -->

##### Proving a table is load-bearing: `testkit :parity`

Nine green suites do not show that nine runners read a table, and check counts
cannot settle it either — each runner's base count differs (Dart/Python/JS/Rust
509, C++ 511, TS 516, C 534 at the time of writing), so two matching numbers are
a coincidence, not evidence. The only decisive test is to **break the corpus and
require every suite to notice**:

```sh
# in tom_som_dart_runtime
testkit :parity --file editor_cases.json \
  --from '"expect": "2\.0"' --to '"expect": "2"'
```

It mutates one expectation, runs the conformance runners the parity table names
for the file (every runner for a file the table does not name; `--runner`
names them instead), and passes only when **all** of them go red; a runner that
stays green is not reading the table, and one skipped for a missing program
proves nothing, so both fail the gate. The corpus is restored whatever happens,
and the mutation must match exactly once — a pattern that hits twice, or not at
all, is not a controlled experiment, so the gate refuses to run rather than
report a result it cannot justify.

Pick a mutation the reference genuinely produces and a plausible port genuinely
gets wrong. The integral double above is the model case: it is the default wrong
answer for every single-numeric-type language. Run this when a new corpus table
is added, and again after wiring it into the last runner.

**Mutate an expectation, never an input.** A table's inputs and its expected
results sit in the same file, and it is easy to reach for the nearest unique
string. But corrupting an input just asks the nine runners a *different* question
— they compute the new answer, agree on it, and stay green, which is the correct
outcome and proves nothing about whether they read the table. The gate reporting
"stayed green" for every runner on such a mutation is the gate working, not the
corpus failing.

##### TypeScript step — build the runtime `dist/` first (CS4-D6)

The TypeScript golden generator (and the `tom_som_typescript_v0` facade in
general) imports `SpecDocument` from `tom_som_typescript_runtime` by bare
package name, which resolves to the runtime's git-ignored
`dist/src/index.d.ts`. On a clean checkout that file does not exist yet, so the
runtime must be built before the facade. The TypeScript writer of the
`golden:` section builds it first (its `build:` steps), and the facade's `npm run build` has a
`prebuild` script that builds the runtime first — so both paths work without a
manual pre-step. See
[`tom_som_typescript_v0/README.md`](../tom_som_typescript_v0/README.md).

### Corpus completeness — the enum-coverage guard

**Read this before adding a check, a rule, or a code to any runtime.**

A corpus table is what makes the eight ports *prove* they implement something: a
committed case expecting a result a runtime does not produce fails that
runtime's own conformance runner. The corollary is the trap — a constant with
**no** case is not weakly covered, it is **invisible**. The suites stay green and
the goldens stay byte-identical because all nine agree about a question none of
them was asked.

This has cost two rounds. `danglingReference` and `oneOfCaseMismatch` shipped
Dart-only; later, all eleven `DocSpecsViolationRule` rules were unexercised while
the SOM §14 golden read three lines off a *valid* sample — and once a table existed,
two of the five ports that had the rules turned out to be wrong.

So the rule is:

> **Every enumeration that is part of the nine-language contract must be diffed
> against a corpus table, and adding a constant must be the act that demands its
> case.**

The mechanism is
[`tom_som_dart_runtime/test/enum_coverage_test.dart`](../tom_som_dart_runtime/test/enum_coverage_test.dart),
in the reference runtime's default `dart test` run. It has two halves:

- **Realisation** — every registered enum's constants must appear in its corpus
  table (ECG2), and every token a table exercises must name a real constant
  (ECG5, which catches an extractor reading the wrong key — otherwise that
  misreads as missing coverage and points at the enum instead of the extractor).
- **Totality** — *every* enum declared in `tom_som_dart_runtime/lib/` must be
  either registered or explicitly exempt (ECG1), found by parsing the source
  rather than by reflection, so an enum nobody remembered to register fails the
  run. This is the half that makes registration mechanical instead of a
  convention.

#### Adding a guarded enumeration

One entry in the `_guarded` list:

```dart
CorpusGuardedEnum(
  enumName: 'DocSpecsViolationRule',
  declared: _wire(DocSpecsViolationRule.values),
  corpusFile: 'docspecs_cases.json',
  exercised: (c) => { /* pull the tokens out of the decoded table */ },
  why: 'a SOM §14 DocSpecs rule that eight runtimes need not implement',
),
```

`exercised` is a function, not a `listKey`/`memberKey` pair, because the tables
genuinely differ in shape — a list of cases each holding a list of errors, a list
of cases each holding one scalar kind, a map of classes each holding a list of
fields. It is always **per-enum-per-file** and never a global token scan:
`malformedHeading` is a constant of both `DocSpecsViolationRule` and
`SpecMarkdownRejectReason`, in different tiers, so a bare-token scan would credit
one enum with the other's coverage.

`_wire` maps constant names to the tokens the corpus writes. Pass an alias only
where they differ — `SpecFieldKind.enumValue` serializes as `enum`.

#### Waivers and exemptions

Two escape hatches, both narrow and both self-expiring:

| | Scope | Requirement |
| --- | --- | --- |
| **Waiver** | One constant of a registered enum | Names the todo that closes the gap. ECG3 fails the moment the corpus starts exercising it, so it cannot outlive its cause. |
| **Exemption** | A whole enum, absent from the registry | Names an `ExemptionReason`. If that reason `isTemporary` (`noCorpusYet`, `dartOnly`) the note must name the todo that ends it — ECG6 enforces this. |

The two permanent reasons are `mirrors` (the enum is a second spelling of a
registered one; ECG4 pins them constant-for-constant, which is stronger than a
corpus diff) and `presentation` (app display semantics, deliberately outside the
nine-language contract).

A waiver is a **tracked exception, not a suppression**. Prefer registering an
enum with one waived constant over exempting the whole enum: the rest of its
constants stay guarded, so a *new* constant still fails the run.

### Packaging (SOM §17)

Every SOM target ships as a pair of installable packages — the hand-authored
generic `tom_som_<lang>_runtime` and the generator-emitted typed
`tom_som_<lang>_v0` facade — each versioned to the **TomSpecs model version**
(currently `1.0.0`; the model's `1.0` label maps to a semver patch). Both halves
of every pair carry a README short how-to block and a separate
`readme_howtointegrate.md`, plus a `LICENSE` and `CHANGELOG.md`. The facade's
packaging files are regenerated in place by `tomspecs :som-generate` (via the generic
packaging hook,
[`tom_specs_clitool/lib/src/packaging.dart`](../tom_specs_clitool/lib/src/packaging.dart)),
so they never drift from the model version.

Each language uses its ecosystem's idiomatic build/pack command; the packaging
descriptor for every language records the canonical command in its
`buildFromSource` block:

| Language | Documented build/pack command | Artifact |
| --- | --- | --- |
| Dart | `dart pub get && dart pub publish --dry-run` | validated package |
| Python | `python3 -m build` | sdist + wheel |
| Java | `mvn install` (runtime) → `mvn package` (facade) | JAR |
| JavaScript | `npm pack --dry-run` | npm tgz |
| TypeScript | `npm install && npm pack --dry-run` | npm tgz (compiled `dist/`) |
| Go | `go build ./... && go vet ./...` | module (no separate pack) |
| Rust | `cargo package --no-verify` (runtime) → `cargo build` (facade) | `.crate` |
| C | `make && make dist` | static + shared lib, pkg-config `.pc`, source tarball |
| C++ | `make && make dist` | static + shared lib, pkg-config `.pc`, source tarball |

#### Packaging sign-off sweep (SOM §17)

The cross-cutting packaging sign-off re-runs `tomspecs :som-generate` (confirming
every facade regenerates to the current model version with zero committed
churn), builds/packs all nine languages with the commands above, and re-asserts
the done-criteria: `dart analyze` clean, the `tom_specs_clitool` suite green, the
nine language APIs green, and cross-language golden byte-identity unaffected (the
golden family run above). A green sweep proves the 18 packages are
internally consistent, versioned to the model, and independently buildable.

### The eighteen test suites and the sample gates

The golden harness proves the nine APIs *read* the sample identically (see
"The parity claim's bound" above for how far the sample reaches). It says
nothing about the eighteen hand-authored test suites that sit in the nine
runtime and nine `v0` packages — and for a long time nothing ran them together,
so a suite could stay red without anyone noticing.

Every SOM package carries a `testkit:` section in its `buildkit.yaml`, so
`testkit :test` runs everything hand-authored in it, whatever the ecosystem
underneath; the Rust, Go and C/C++ packages add a `format` tester, one test that
fails naming what the language's formatter would change. From `tom_ai/ai_build`
one command runs all eighteen:

```bash
testkit -p 'tom_som_*_runtime' -p 'tom_som_*_v0' :test --family none
```

The sample and corpus gates are rules of `buildkit :check`, declared in the
`tom_ai/ai_build` scope of `buildkit_master.yaml` (repository rules: they read
this folder and the samples beside it), each a program of `tom_som_dart_v0` or
the `tomspecs` binary, compiled once and its verdict cached by its inputs —
`som.sample-coverage`
([`tool/check_sample_coverage.dart`](tool/check_sample_coverage.dart)),
`som.sample-decode`
([`tom_som_dart_v0/tool/verify_samples.dart`](../tom_som_dart_v0/tool/verify_samples.dart)),
`som.sample-validate`
([`tom_som_dart_v0/tool/validate_samples.dart`](../tom_som_dart_v0/tool/validate_samples.dart)),
`som.sample-schema.<sample>`
([`tomspecs :spec-validate`](../tom_specs_clitool/bin/tomspecs.dart), one rule
per sample: a new sample gets its rule there) and `som.corpus-copies`
([`tool/check_corpus_copies.dart`](tool/check_corpus_copies.dart)):

```bash
buildkit :check --path tom_ai/ai_build --rule som
```

The spec-authoring app, `tom_ai/modules_forge/tom_specs_editor`, is a Flutter app
outside the release scope, so neither a Dart-only run nor a release step reaches
it; after a model change, when the editor breaks, run its suite too
(`testkit :test` there). Pub-cache damage presents as undefined classes in a
dependency — the editor's suite once read as broken for two days for exactly
that reason — so a red editor suite is read after `buildkit :doctor`, which
names a damaged cache before the code is suspected.

`sample_validate` exists because `uam_access_hub` carried eleven
`danglingReference` findings from a check that had existed for weeks: a
`refersTo` field is checked by the instance tier and by nothing else, and
nothing had run the instance tier against that file. A check that runs only on
request is a check that drifts.

`sample_schema` exists for the same reason one tier up. Four kinds of Solution
Blueprint section could not be written validly by any document, and nothing
noticed until a project did: the only schema-checked document reached part of
the model, and the exercise sample — which reaches all of it — had never been
schema-valid, so it could not be gated. Its generator
([`tool/build_exercise_sample.dart`](tool/build_exercise_sample.dart), the
`exercise-sample` step of `tom_som_dart_v0`'s `regenerate:` section) now emits
a schema-valid document: items keyed by their list's id pattern, a fenced block
for every diagram or code format, every required form field filled, a required
`@OneOf` discriminator set to one case per instance, and every `refersTo` value
naming an id the sample declares.

`corpus_copies` is here rather than in the package it checks, and the reason is
the point of it. `dart pub publish` ships `test/`, so a shipped test that reads
a sibling workspace project cannot run from a hosted install; two of
`tom_som_dart_runtime`'s tests did, and now carry copies of the corpus fixtures
instead. Comparing a copy against its original means reading across the
workspace — exactly what the copy exists to spare the published package. This
folder is source-only, so it can do the reading; the owner of a file is also
the right place to ask whether its copies still agree with it.

A runner, writer or tester whose program is absent is **skipped with the reason
stated**, never reported as a pass. testkit resolves the programs on the PATH it
is started with: rustup and the Go tarball wire themselves into the
*interactive* shell profile only, so start it from a shell that has `cargo` and
`go`, or a host that can run them reports them skipped.

#### The suites read their root set from the generated registry

Each `tom_som_<lang>_v0` package's meta-agreement suite checks the generated
metadata module against the tree the runtime bridge derives from
`meta/spec_model.meta.json`. Those suites used to **hand-list** the document
roots, so adding a fourteenth root left nine suites listing thirteen.

They now read the root set from the generated module's own
`SOM_META_ROOTS` registry (SOM §8) instead, which is emitted from the same root
list that produced the trees — so a new document root reaches every suite by
regeneration rather than by recollection.

That does not make the coverage check circular. `meta/spec_model.meta.json` is
written by the **model JSON exporter**, a different code path from the meta
emitters, so a suite still fails loudly when an emitter drops a root — verified
by seeding exactly that and watching the Dart and Rust suites go red with a
root-count mismatch.

### Discoverable path access — metadata tree, nav, and ID-tree (SOM §8)

The former per-root `<Root>Paths` flat constant holders are **retired** (SOM §8).
In their place every generated `tom_som_<lang>_v0` facade emits a
**metadata library** carrying, per document root, three discoverable surfaces
over the same section paths — so generic consumers (and the golden generators
above) reference a compiler-checked symbol instead of a raw path literal:

| Surface | Entry point | What it gives |
| --- | --- | --- |
| Metadata tree | `<camelRoot>MetaTree` (a `SomMetaTree`) | Resolve any node by path — `metaTree.byPath('SBP/currentLandscape/CUOPME-OPER-LST')` — then read `kind` / `sectionId` / `contentHelp` / `comment` / `docComment`. |
| Dot-notation nav (SOM §8) | `d00SolutionBlueprint` (a `<Root>$Nav`) | Member-named accessors — `d00SolutionBlueprint.currentLandscape.operationalMetrics` — resolving to a `SomMetaRef`. |
| ID-tree (SOM §8) | `SBP` (a `<Root>$Id`) | Section-id-named accessors that hoist through id-less members — `SBP.RVENT_REVS_LST.item(0)` — resolving to the *same* `SomMetaRef` instance the nav position finds. |

Each nav / id accessor is a `SomMetaRef` exposing `.path` (the absolute generic
path string) and `.meta` (its metadata node), so navigating to a symbol and
reading `.path` yields the exact path literal the old holder constant used to
carry — now discoverable by navigation. **The tree, nav, and ID-tree data are
identical across all nine languages**; only the accessor *names* differ per
language convention (dot-notation members, id members with `-` → `_`).

Fixed navigable positions are reachable through nav; dynamic list *items*
(`…-<seq>`) are reached with `.item(n)` off a list node, and form-field sub-keys
are read off the form node — neither is a navigable member. See the Dart hybrid
sample
([`tom_som_dart_v0/example/f_sample_hybrid_access.dart`](../tom_som_dart_v0/example/f_sample_hybrid_access.dart))
for reaching a path without a literal by navigate-then-read off a node's `.path`.

## Architecture

```text
tom_som_conformance/
├── samples/                 the shared specification documents
│   ├── meridian_order_management.tomspecs.yaml   the golden harness's diet
│   ├── meridian_order_management.tomspecs.md              …and its markdown rendition
│   ├── uam_access_hub.tomspecs.yaml              reaches what Meridian does not
│   ├── exercise_full_model.tomspecs.yaml         generated; drives coverage to empty
│   ├── invalid_demo_document.tomspecs.md                  invalid on purpose
│   └── meridian_codespecs/                       the Phase-4 CodeSpecs trio
├── corpus/                  language-agnostic case tables + expected outputs
├── golden/                  per-language logs — git-ignored, regenerated on demand
│   ├── embedded/            the embedded-sections logs — committed
│   ├── release/             the release-checks logs — committed
│   ├── release_marks/       the release-change-marks logs — committed
│   └── change_write/        the release write-path logs — committed
├── generated-doc/           generator output, never hand-edited
│   └── codespecs_extracts/  27 area extracts (.yaml of record + .md view)
└── tool/                    the cross-language drivers and gates
```

| Path | Purpose |
| --- | --- |
| [`samples/`](samples/) | The shared specification samples: the Meridian pair (`meridian_order_management.tomspecs.yaml` + `.md`, authored through the Dart typed facade and loaded by every language's golden generator), the hand-authored UAM access-hub sample, the generated full-model exercise sample, and the deliberately invalid companion fixture. Together the `*.tomspecs.yaml` samples instantiate the **full** SBP-reachable model (the coverage manifest is empty); only the Meridian pair feeds the golden harness. See [`samples/README.md`](samples/README.md). |
| [`samples/meridian_codespecs/`](samples/meridian_codespecs/) | The Phase-4 CodeSpecs trio authored from the Meridian sample's extracts — `meridian_codespec_shared` / `_client` / `_server`, the three-project split. Skeletal `Cs*`-annotated Dart depending only on [`tom_code_specs`](../tom_code_specs/), kept as a worked reference for what Phase 4 produces; outside the golden harness and outside the coverage gate, which read `*.tomspecs.yaml` only. |
| [`corpus/`](corpus/) | Language-agnostic case tables plus their expected outputs, consumed by each runtime's conformance runner. **Every tier has a `##### …and so does the <tier>` subsection above, and each one names its own tables** — the tiers are not listed here, because a list in two places is a list that goes stale in one of them (it did: the scripting tier and the version check were both added without this row noticing). What keeps the tables *complete* is the enum-coverage guard — see "Corpus completeness" above before adding a check to any runtime. |
| `golden/` | Per-language golden logs (`<lang>.log`) written by the nine golden generators. **Git-ignored** — regenerated on demand by the golden family (`testkit :test --family golden` in `tom_som_dart_v0`). The exceptions are `golden/embedded/`, `golden/release/`, `golden/release_marks/`, `golden/change_write/`, `golden/release_folder/`, `golden/round_end/`, `golden/section_history/`, `golden/diff/`, `golden/impact_set/`, `golden/release_report/`, `golden/change_set/`, `golden/three_way_merge/`, `golden/take_in/`, `golden/replay/`, `golden/sync_check/`, `golden/consolidate/`, `golden/major_baseline/`, `golden/clarification/`, `golden/release_views/` and `golden/defect_criteria/`: the embedded-sections, release-checks, release-change-marks, release write-path, release-folder, round-end, section-history, semantic-diff, impact-set, release-report, change-set, three-way-merge, take-in, replay, cross-product-check, consolidation, history-reset, clarification-merge, release-views and defect-criteria logs of the conformance runners, committed (each with its own `.gitignore`). |
| [`generated-doc/`](generated-doc/) | Generator output, kept out of the hand-written tree so a stray ad-hoc run cannot leave a stale copy among authored files. One type so far: `codespecs_extracts/`, the 27 per-area Phase-4 extracts emitted by `spec_codespecs_extract` over the Meridian sample, as `.extract.yaml` (the artifact of record) / `.extract.md` (the rendered view) pairs plus `gate.verdicts.yaml`. |
| [`tool/`](tool/) | The programs the sections and rules of the SOM packages run (none of them is run by hand): the `sample_coverage` gate — [`check_sample_coverage.dart`](tool/check_sample_coverage.dart) with its committed remaining set [`sample_coverage_manifest.yaml`](tool/sample_coverage_manifest.yaml) (now empty — see "The parity claim's bound"), the rule `som.sample-coverage`; the exercise-sample generator [`build_exercise_sample.dart`](tool/build_exercise_sample.dart), the `exercise-sample` step of `tom_som_dart_v0`'s `regenerate:`; the corpus-copies gate [`check_corpus_copies.dart`](tool/check_corpus_copies.dart), the rule `som.corpus-copies`; the bundled schemas of the embedded sections — [`bundle_embedded_schemas.dart`](tool/bundle_embedded_schemas.dart), the `embedded-schemas` step of `tom_som_dart_runtime`'s `regenerate:`. The golden harness is the `golden:` section of `tom_som_dart_v0`, the parity gate `testkit :parity` in `tom_som_dart_runtime`, the `sample_decode` and `sample_validate` gates programs of `tom_som_dart_v0`. |

## Ecosystem

```text
        tom_specs_model            the annotated Dart model — the single source
              │
              ▼
        tom_specs_clitool          generates the nine language packages
              │
      ┌───────┴───────────────────────────────┐
      ▼                                       ▼
 tom_som_<lang>_runtime  ×9            tom_som_<lang>_v0  ×9
 (hand-authored, generic)              (generated, typed facade)
      │                                       │
      │   each tested by testkit :test        │   each ships a golden generator
      └───────────────┬───────────────────────┘
                      ▼
             tom_som_conformance          ← you are here
             one sample set · one corpus · one golden harness
```

Nothing depends on this directory; it depends on the eighteen packages it tests
and on [`tom_code_specs`](../tom_code_specs/) for the CodeSpecs sample trio. It
is a test fixture at repository scale, not a library.

## Further documentation

**TomSpecs subject matter** — the documents that *decide* the rules this
harness enforces:

| Document | Decides |
| --- | --- |
| [index.md](../tom_specs_model/doc/index.md) | The catalogue of all fifteen subject-matter documents, and the `§` citation convention this README uses |
| [som_multiplatform_spec_model.md](../tom_specs_model/doc/som_multiplatform_spec_model.md) | The Spec Object Model itself — the nine-language generation, the validator tiers (SOM §9, SOM §14), the editing and scripting surfaces (SOM §15), the discoverable metadata (SOM §8), the golden-harness contract (SOM §19) and packaging (SOM §17) |
| [som_toolchains.md](../tom_specs_model/doc/som_toolchains.md) | Which toolchain each language's suite needs, and how to run the Dart host without an installed SDK |
| [som_generator_config.md](../tom_specs_model/doc/som_generator_config.md) | The `tom-spec-object-model` config block the nine packages are generated from |
| [tom_specs_model_meta_schema.md](../tom_specs_model/doc/tom_specs_model_meta_schema.md) | The on-disk shape of `spec_model.meta.json`, which the coverage gate walks |
| [codespecs_mapping.md](../tom_core_codespecs/doc/codespecs_mapping.md) | The Phase-4 area catalogue and routing verdicts the extract tier pins |
| [codespecs_derivation_contract.md](../tom_core_codespecs/doc/codespecs_derivation_contract.md) | The verbatim guard **C1** — no summarising, no rephrasing — that the extract tier makes checkable |

**This directory:**

| Document | Covers |
| --- | --- |
| [doc/index.md](doc/index.md) | The catalogue of this package's documentation |
| [doc/running_the_harness.md](doc/running_the_harness.md) | The drivers, the corpus layout, reading a golden mismatch, and proving a corpus table is load-bearing |
| [samples/README.md](samples/README.md) | Each shared sample, the two wire formats, the gates over them, and how to regenerate |

**Siblings:**

| Package | Role |
| --- | --- |
| [tom_specs_model](../tom_specs_model/) | The annotated Dart model everything here is generated from |
| [tom_specs_clitool](../tom_specs_clitool/) | The generator that emits the nine language packages and their metadata |
| [tom_som_dart_v0](../tom_som_dart_v0/) | The reference facade — its golden generator defines the log format |
| [tom_som_dart_runtime](../tom_som_dart_runtime/) | The reference runtime — hosts the enum-coverage guard |
| [tom_code_specs](../tom_code_specs/) | The `Cs*` annotation framework the CodeSpecs sample trio depends on |

## Status

**No manifest and no version.** This is not a package: the assets are consumed in
place by the eighteen SOM packages' own test runners and by the programs in
[`tool/`](tool/), so there is nothing to publish and nothing to pin.

The eighteen hand-authored suites (`testkit :test`), the nine sample/corpus rules
(`buildkit :check --rule som`) and the editor's Flutter suite all pass on a host
with the nine toolchains and Flutter present; a runner whose program is absent
is skipped with the reason stated. The **nine golden logs are at `FORMAT 10` and byte-identical**, and the
instantiation-coverage manifest is **empty**.
