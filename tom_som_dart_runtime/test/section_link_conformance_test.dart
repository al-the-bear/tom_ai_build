/// The section-link conformance tables (idea `section_automation`,
/// part-conformance): the link fixture model `corpus/links.meta.json` and the
/// tables built over it, written by the live runtime under `UPDATE_CORPUS=1`
/// and checked on every other run.
///
/// Tables so far:
///
/// * `link_reader_cases.json` — the typed readers of the link annotations
///   (`syncedWith`, `summaryOf`, `derivedFrom`, `extractsLinks`, `sameAs`, the
///   form-field qualifiers), the `@SameAs` holder of each copy, an older meta
///   loading unchanged, and `textCases` for the place grammar ([SpecPlace])
///   and the filter ([SpecPlaceFilter]), malformed ones included.
///
/// * `link_validation_cases.json` — `validateLinks` over one Blueprint of the
///   fixture: a base document in which every link holds, and one case per
///   finding, each the base with one edit; every case also records the
///   instance tier (`validateDocument`), which is where a `countOf` with `|`
///   is checked.
///
/// * `document_set_cases.json` — `SpecDocumentSet`, `syncReport` and
///   `renameId`: the set's construction (its pairs, its missing roots, every
///   refusal — the last over an inline model), one report case per finding of
///   the set and per comparison rule, scoping, and the global rename.
///
/// * `derive_cases.json` — `deriveFields`: each step, plain and under review
///   (marked), a dry run, what it leaves unresolved; every case run twice, the
///   second run's result the proof of idempotence, with both tiers' findings
///   on the document after it.
///
/// * `backfill_cases.json` — `backfill` over the document set: each
///   resolution written as a plain value, what it leaves and why, the refusal
///   of a set under review, a dry run and scoping; every case run twice.
///
/// * `prefill_cases.json` — `prefill`: a Phase 3 document created from the
///   Blueprint, its derived places derived, a pair skipped because its anchor
///   holds a value, the `pairs` filter, the refusals; every case run twice.
///
/// * `link_rendition_cases.json` — the rendition's navigation (SOM §11.2,
///   §11.11): one fixture document rendered, the parse of that text (or of it
///   with its markers deleted or edited by hand) and the rendition of what it
///   staged.
///
/// Each case carries a hand-written `intent`: what it exists to show. A run
/// checks that the intent holds in the expectation, so a case that silently
/// stops showing it fails even though Dart reproduces its own output.
///
/// ## Manual review of the generated expectations (DP-part-conformance-1)
///
/// Reviewed 2026-11-24, case by case, against the intents and the decisions
/// of `section_automation.docspecs.md` (part-vocabulary, part-meta,
/// part-operations section 1, part-conformance section 1):
///
/// * **fixture meta read back** — every class sync (`Acceptance` → Screens,
///   `Criteria` and `Requirements` → Detail) has its document as a class name,
///   `detailOnly` / `heldHere` as written and each relation with its prefix
///   stripped (`subset`, the `where` with its `|` kept); `Criteria`'s relation
///   is the only one with a filter. Member links: `KeyRequirements.items`
///   (`subset`, match `KEY.requirementRef`, one repeat),
///   `ScreenOverview.rows` (`document: Screens`, `equal`), `Requirement.links`
///   with two `@ExtractsLinks` in source order (`generate`, then `warn`), the
///   member `@DerivedFrom.copy` on `abstract` and `.rows` with its `map` on
///   `prerequisites`, `CriteriaSummary.criteria` with its `@SameAs` holder.
///   Form-field qualifiers: `conflictsWith` (`rows`, `where`, `take`),
///   `lastVersion` (`lookup`, `key` / `by`), `relatedScreens` and
///   `relatedRequirements` naming each other, the symmetric `LNK-REF.ref`
///   (`@self`, `where`), `focusScreens` (`summaryOf` across documents, its
///   default relation written). Defaults are written where the annotation
///   has one (`relation`, `mode`, empty `repeats` / `map` / `take`), nulls
///   left out. The one binding: Blueprint's `criteriaSummary/criteria` copy
///   held by `acceptance/criteria`; Detail and Screens reach `Criteria` once
///   and have no copy. Correct.
/// * **older meta** — a meta with an unknown annotation and an unknown
///   form-field key, and none of the link keys, loads; every reader answers
///   absent. Correct (part-meta: an older meta loads unchanged).
/// * **places** — each resolved path is the document path where the value is
///   stored: a form field in its form (`…/content` for a class's own form,
///   `…/REQD` for a form member), a headline and a section id at the list
///   item, the list at its container, list items below the anchor as `-*`,
///   items at and above it as written. `./` resolves beneath the nearest list
///   element at or above the anchor; a `/` path names every section on the
///   way but `-LST` containers and the scope's own id. Every problem appears
///   once with the case that should provoke it: `CRITE.text` from the
///   Blueprint root is `ambiguous` (the copy and its holder), from
///   `acceptance` it resolves. Correct.
/// * **filters** — parsed parts, the entries' place, `matches` comparing
///   trimmed stored values against the alternatives, malformed texts (no `=`,
///   an empty alternative, a `/` path, no id) refused; `REQ.nope=x` is
///   `noSuchField`. Correct.
/// * **fixture additions for the link validation table** — the one-way
///   inverse pair `REQT.relatedCriteria` ↔ `CRITE.relatedRequirements` and the
///   `equal` field summary `REQS-SUM.allRequirements` read back as written
///   (bare `equal`, empty `repeats`). Correct.
///
/// ## Manual review of `link_validation_cases.json` (DP-part-conformance-1)
///
/// Reviewed 2026-11-24 against the intents and part-operations section 2:
///
/// * **the clean base** reports nothing, on either tier: REQ-EXPORT's text
///   names REQ-PURGE, which it has a conflict row for (an id with a row of
///   any type is a reference, DP-part-cleanup-7); the screen overview and the
///   focus screens summarise another document and are skipped; the relatedScreens
///   end names a registry the Blueprint does not hold and is skipped. A derived
///   value left empty is not reported (deriveFields writes it). Correct.
/// * **derivedValueMismatch** — the copy (`REQAB`), the collected conflict ids
///   (`REQC`), the looked-up version (`content`), the derived prerequisite list
///   (`PRE-ITEM-LST`) and a repeated summary title, each at the place holding
///   the stored value. Correct.
/// * **derivedLookupMiss** — REQ-PURGE with its revision removed, REQ-EXPORT
///   with two; the stored version is then not compared. Correct.
/// * **duplicateLinkRow** at the second `namedInText` row naming REQ-IMPORT;
///   **inverseMissing** at REQ-EXPORT's conflict row once REQ-PURGE's is gone,
///   and at REQ-EXPORT's `REQT` once the criterion no longer names it back
///   (cleared in holder and copy, so no copy finding). Correct.
/// * **extractedLinkMissing** at the link list of REQ-IMPORT, once from the
///   generate-mode description and once from the warn-mode constraints;
///   **extractedLinkStale** at the generated row whose id the text dropped.
///   Correct.
/// * **summaryNotInDetail** for a row and for the field summary naming
///   REQ-GONE — the instance tier reports the same id as a dangling reference,
///   as it should; **summaryDuplicate** at the second key row;
///   **detailNotInSummary** at REQ-PURGE, which the `equal` field summary
///   leaves out. Correct.
/// * **sameAsMismatch** at the copy's differing criterion text, and once — not
///   per field — for a criterion the copy lacks. Correct.
/// * **countMismatch** (instance tier) for `settled: 3` against approved|done;
///   **linkValuePending** at a description holding a pending change, read with
///   the mark rejected, so nothing else moves. Correct.
/// * The base gained a `weight` and names the one screen of the base set
///   (`SCRN-LOGIN`) in its overview and focus, so the document-set table can
///   reuse it; every case above reads the same after it.
///
/// ## Manual review of `document_set_cases.json` (DP-part-conformance-1)
///
/// Reviewed 2026-11-24 against the intents and part-operations sections 3–4:
///
/// * **construction** — the base set's three pairs (`REQS` and `CRIT` with
///   Detail, `ACC` with Screens), `CRIT` paired at the acceptance's criteria,
///   not at the summary's `@SameAs` copy; without Screens its root is missing
///   and the pairs stay; two Blueprint fragments assembled under the first
///   fragment's name; the refusals `sameRoot` (both documents named),
///   `noRoot`, `twoRoots`, `projection`, `overlap` (both fragments) and
///   `unpairable` (the inline model's `Part`, reached twice). Correct.
/// * **the base set** is clean: Detail's rationale (detailOnly `REQX`), the
///   criteria under the Screens' acceptance (detailOnly `CRIT`), the derived
///   `lastVersion` and counts, and the copy are not compared. Correct.
/// * **values** — a status differing (`backfill`, held by Detail); the owner,
///   which the Blueprint holds (`heldHere`), differing (`agent`, holder
///   `blueprint`); a description the Blueprint lacks (`sharedValueMissing`)
///   and one only the Blueprint fills (`sharedValueOnlyInBlueprint`, the
///   agent's: nothing tells whether Detail emptied it or the Blueprint is
///   newer, and the message claims neither), each side naming the field; a
///   value rewrapped (`sharedValueDiffersInWhitespace`), two differing in
///   notation only — a link for a plain id and trace citations for a
///   parenthesised run, the legacy provenance note and a section path for
///   their notation (`sharedValueDiffersInNotation`) — and one whose words
///   differ behind a link (`sharedValueDiffers`), all three `backfill`; a
///   text value whose Blueprint text says more than Detail's — longer, and
///   not contained in it — the agent's (`sharedValueBlueprintSaysMore`),
///   while the enum status `approved` against `done` stays
///   `sharedValueDiffers`.
///   Correct.
/// * **elements** — a requirement only in Detail (`sharedElementMissing`,
///   the Blueprint side the list it goes in), with Detail's own count and
///   equal summary moving in its document findings; a key row only in the
///   Blueprint; under the criteria's `subset` with `where`, a quality
///   criterion only in Detail may be added (`info`, the report clean) and a
///   legal one, outside the filter, is held to equal; the `subset` reference
///   field `relatedScreens` one screen more in Detail (`info`) and one only in
///   the Blueprint (`sharedElementOnlyInBlueprint`); both elements only in
///   the Blueprint are the agent's. Correct.
/// * **across documents** — a screen the Blueprint's `equal` overview leaves
///   out, a focus screen the Screens document lacks (`crossSummaryMismatch`),
///   and a requirement in Detail naming a screen that does not name it back
///   (`crossInverseMissing`, read from Detail, the requirements' own
///   document, never twice from the Blueprint). Correct.
/// * **rules** — a pending mark listed as `pendingReview` (`info`, clean) with
///   Detail's own `linkValuePending` beside; trimmed text, `2` / `2.0` in a
///   double and reordered criteria agree; Screens missing is `notStarted`;
///   scoping to `CRIT` drops a `REQS` finding, scoping to `REQS` keeps it;
///   findings of two pairs come in pair order. Correct.
/// * **renameId** — `REQ-IMPORT` renamed in both documents: the element, the
///   references (link rows, a revision, the prerequisite, the summary field)
///   and the texts naming it; the set is clean after it. A rename onto
///   `REQ-PURGE` is refused, naming the two documents that hold it. Correct.
/// * **unmarkable** (added with `deriveFields`) — a description whose copy
///   differs inside fenced code, in the Blueprint and in Detail: one
///   `unmarkable` finding per document, resolution `agent`. Correct.
/// * **derivedChangePending** (sauvoc7) — a description's derived copy
///   (`REQAB`) out of step in the Blueprint and in Detail: one finding per
///   document for the change a marked dry run of `deriveFields` would write,
///   resolution `deriveFields`; the finding names the place, never the marked
///   new value, which carries the run's time.
/// * **the real model** (DP-part-conformance-3) — the cut of Tom UAM
///   (`uam_requirements_cut.json`: `FRE-REQU-TENANT-LIFECYCLE` and
///   `FRE-REQU-TENANT-FEATURES` in the Blueprint and the Requirements
///   Specification, checked by hand against both source documents) agrees:
///   no finding, the five RSP pairs the cut does not hold (`TR1`, `SR1`,
///   `OR`, `RERE`, `REQCOV`) not started; the document findings are the
///   references the cut leaves pointing outside it. The cut in Tom UAM's
///   shapes: the status drift (`proposed` / `approved`, backfill), the
///   category only the Blueprint fills (`sharedValueOnlyInBlueprint`), the
///   second requirement only in the RSP (`sharedElementMissing`),
///   `relatedScreens` broken on both sides under `subset` (`SCREN-ITEM-OLD`
///   only in the Blueprint, `SCREN-ITEM-NEW` an `info` the RSP may add), and
///   no finding for the description differing in trailing whitespace only.
///   Correct.
/// * **a scalar list of a pair** (real model, reviewed 2026-11-25) — the
///   global navigation `IA-GLOB-LST` of `SCRDZ`, two entries in the
///   Blueprint, three in the Experience Design Specification: its items are
///   elements keyed by their effective id (`IA-GLOB-LST[IA-GLOB-3]`, where
///   they once had no key and crashed the report), the reworded second one
///   `sharedValueDiffers`, the third `sharedElementMissing`. Correct.
///
/// ## Manual review of `derive_cases.json` (DP-part-conformance-1)
///
/// Reviewed 2026-11-24 against the intents and part-operations section 5:
///
/// * **the base Blueprint** (every derived place filled, `REQAB` of all three
///   requirements included) writes nothing; the `relatedScreens` end, whose
///   screens the document does not hold, is not written. Correct.
/// * **step 1** — REQ-PURGE's missing conflict row added back (`conflict`,
///   naming REQ-EXPORT), and step 2 then deriving its `conflictsWith`; the
///   criterion's missing `relatedRequirements` written back, and step 2
///   copying it into the `@SameAs` copy; a row added for REQ-EXPORT named in
///   REQ-IMPORT's description (`namedInText`), the description's copy
///   following; the stale `namedInText` row of REQ-EXPORT removed, its copy
///   re-derived; a link row with no value removed. Each leaves the document
///   clean on both tiers, and a second run writes nothing. Correct.
/// * **step 2** — the copy (`REQAB`), the collected conflict ids, the
///   looked-up version, the prerequisite list (one element added for the
///   prerequisite row), the key row's repeated title and the `@SameAs` copy
///   (the holder's element added with its section id, the copy's own element
///   removed, a differing text rewritten). Correct.
/// * **step 3** — `total` 3, `settled` 2 (approved | done), the products
///   weight × effort written as doubles (`6.0`, `3.0`, `4.0`) and the ranks by
///   score, highest first. Correct.
/// * **unresolved** — REQ-PURGE's lookup without its revision row
///   (`derivedLookupMiss`), nothing written for it. Correct.
/// * **dry run** — the same changes answered, the given document unchanged
///   (its second run answers them again). Correct.
/// * **under review** — every value written as a mark attributed to
///   `agent_spec_author`: insertions for empty places, a substitution for
///   the rewritten copy text, typed values (`{~~ 3 ~> 2 ~~}`, `{++ 6.0 ++}`)
///   alike; a removed row's values proposed for deletion, the row kept;
///   a change inside fenced code left `unmarkable` while the rest is written.
///   The findings after a marked run are those of the reviewed state (the
///   marks pending), as they should be; a second run writes nothing. Correct.
///
/// ## Manual review of `backfill_cases.json` (DP-part-conformance-1)
///
/// Reviewed 2026-11-24 against the intents and part-operations section 5:
///
/// * **a set that agrees** writes nothing and adds no revision entry.
/// * **values** — a differing status written as Detail's (`done`), plainly,
///   with one revision entry (version 1.0 → 1.1, the pair `REQS` named); a
///   typed weight and a headline written, the key row repeating the headline
///   re-derived (a summary's repeated value is derived, never shared, so the
///   second run writes nothing); a description the Blueprint lacked filled;
///   a value differing in notation only written as Detail's. Correct.
/// * **elements** — REQ-PRESETS, only in Detail, added with its stored id
///   after REQ-EXPORT (its preceding neighbour in Detail), its headline,
///   status and description carried and its detailOnly rationale not, the
///   derived total moving to 4. Correct.
/// * **the Blueprint says more** — a text value whose Blueprint text is
///   longer and not contained in Detail's: left for the agent (`agent`),
///   nothing written. Correct.
/// * **only in the Blueprint** — a value only the Blueprint
///   fills, a key row only in the Blueprint and an id only the Blueprint names
///   in the subset `relatedScreens`: left for the agent (`agent`), nothing
///   written, because nothing tells whether Detail removed them or the
///   Blueprint is newer. Correct.
/// * **left** — the heldHere owner (`heldHere`), the subset criterion and
///   screen that may be added (`mayBeAdded`), the link across two documents
///   (`agent`): nothing written for any of them. Correct.
/// * **refused** — an inline mark in Detail and a comment block in the
///   Blueprint: `setHasMarks`, each place named, nothing written. Correct.
/// * **dry run and scope** — a dry run answers the change and the revision
///   entry while the set stays as it was; scoped to `CRIT`, only the legal
///   criterion is added (its `@SameAs` copy derived), the status left;
///   scoped to `BLU/requirements`, only the status. Every write case's second
///   run writes nothing. Correct.
/// * **a pair not started** (added with `prefill`) — Detail without criteria:
///   the set reports `CRIT` in `notStartedPairs`, no finding; backfill writes
///   nothing for it, the Blueprint's criteria kept. Correct.
/// * **the real model** (DP-part-conformance-3) — the cut in Tom UAM's
///   shapes backfilled: status `approved`, the category cleared,
///   `SCREN-ITEM-OLD` removed from `relatedScreens`, `FRE-REQU-LST-2` added
///   with its stored id, one revision entry (`RVENT-REVS-LST-1`) with the
///   header's version, date and author and the inverse `conflictsWith`
///   re-derived; `SCREN-ITEM-NEW` left (`mayBeAdded`); the second run writes
///   nothing and the report after it is clean. Correct.
/// * **a scalar list of a pair** (real model) — the reworded entry written,
///   the third added with its value (`Audit`), a revision entry; the second
///   run writes nothing, the report after it is clean. Correct.
/// * **link rows at neither end** (reviewed 2026-12-01) — the Detail without
///   both rows between REQ-IMPORT and REQ-PURGE: neither comes back when the
///   Detail is derived, so both Blueprint rows stay, left as the agent's
///   `sharedLinkRowOnlyInBlueprint`; nothing written, on either run. A row
///   the Detail's own text generates would not do: compared as derived, the
///   Detail holds it. Correct.
/// * **inverse ends named at one end only** (real model, 04_sau17, reviewed
///   2026-12-01) — the design goal's `relatedPrinciples` written with the
///   principle's `relatedGoals` the XDS derives; the use case's
///   `relatedRequirements` written with the requirement's `relatedUseCases`
///   the ISC's end supplies across documents; one revision entry, the header
///   derived and nothing else. The ISC → RSP link stays the agent's
///   (`crossInverseMissing`), and the second run writes nothing. Correct.
///
/// ## Manual review of `prefill_cases.json` (DP-part-conformance-1)
///
/// Reviewed 2026-11-24 against the intents and part-operations section 5:
///
/// * **a new Detail** — `REQS` and `CRIT` filled: the three requirements
///   with their stored ids, headlines, forms and link rows (an anonymous row
///   stored under the id it had, `LNK-1`), the key row, the criteria; the
///   derived places not copied but derived after it (the copies `REQAB`, the
///   conflict ids, the prerequisite list, the key row's title, the counts
///   3 and 2), the lookup with no revision rows left out; no front matter;
///   the document clean, the set agreeing. The second run fills nothing,
///   both pairs skipped, nothing derived. Correct.
/// * **a new Screens** — `ACC` filled with the acceptance's owner only: the
///   criteria under it are detailOnly for Screens and a pair of Detail. The
///   set then reports the Blueprint's screen overview and focus naming a
///   screen the new document does not hold (`crossSummaryMismatch`, the
///   agent's). Correct.
/// * **skipped** — Detail holding its requirements and no criteria: `REQS`
///   skipped, `CRIT` filled. Correct.
/// * **the pairs filter** — only `CRIT` in a new Detail; the requirements,
///   unwritten, are a pair not started, so the set reports no finding for
///   them; the criterion's reference to REQ-EXPORT dangles in Detail until
///   its requirements are written. Correct.
/// * **refused** — no Blueprint (`noBlueprint`), the Blueprint's own root
///   (`unknownRoot`). Correct.
///
/// ## Manual review of `link_rendition_cases.json` (DP-part-conformance-1)
///
/// Reviewed 2026-11-25 against the intents and part-navigation of the
/// working document:
///
/// * **the Blueprint** — `REQS` reads `Also in [DET REQS](links.det…#REQS),
///   held there except REQ.owner` (the Phase 3 document holds the values, the
///   owner the exception), each requirement the same for its id, REQ-EXPORT
///   `Summarised in [KEY-1](#KEY-1)` (the records row's anchor), and
///   `Derived from` the requirement itself (score, a product of its own
///   form), its list (rank) and the revisions (lastVersion, a lookup):
///   `score, rank, lastVersion`; `REQS-SUM` derived from `REQ-ITEM-LST`
///   (total, settled, counts); `REQC` from its link rows (conflictsWith),
///   `REQAB` from `REQD` (a copy, no field), the link rows `Extracted from
///   [REQD]`, the prerequisites from the link rows. `ACC` and `CRIT` are
///   held there, `CRIT` `Copied to [CRIT](#CSUM/CRIT)`, the copy `Copy of
///   [CRIT](#CRIT), edit it there`, its rows anchored `CSUM/CRIT/CRIT-SPEED`.
///   Below a requirement every anchor is qualified (`REQ-EXPORT/REQD`, the
///   link rows `REQ-EXPORT/LNK-1`). Correct.
/// * **the Phase 3 document** — the same pairs `held here except REQ.owner`,
///   no lookup link (Detail holds no revisions); **Screens** — `ACC held
///   here`, no exception; its criteria are detailOnly there and unmarked.
///   Correct.
/// * **a summary element under a heading** (a title of two paragraphs fits
///   no cell) — the key row is an element of the shared key list and a
///   summary: `Also in …; Summary of [REQ-EXPORT](#REQ-EXPORT)`. Correct.
/// * **three levels down** — `LNK-REF` with a headline of its own gets the
///   heading anchor `REQ-EXPORT/LNK-1/LNK-REF`. Correct.
/// * **without markers** — every marker gone, every anchor kept, the parse
///   unchanged. **Deleted** and **edited by hand** — the parse stages the
///   same document and the next rendition is the original text. Correct.
/// * **the empty marker** — in the projection (no pair), a key row naming
///   nothing has no entry, and its preamble begins with a `linked` span:
///   `[]{.linked}` before it, the span kept. **An unmarkable section** — the
///   criteria summary's own text beginning with a `linked` span is its
///   value. Correct.
/// * **dangling** — REQ-PRESETS, only in Detail, links
///   `links.blu.tomspecs.md#REQ-PRESETS`, which the Blueprint does not hold.
///   Correct.
/// * **generated parts** (SOM §11.12, real model, reviewed 2026-11-25) — the
///   Requirements Specification of the Tom UAM cut, which holds no value at
///   `RSP-TRAC`, `RERE-REQU-LST` or `REQCOV`: each heading is written for its
///   table, after its marker; one row per requirement with its use cases,
///   screens, data entities and tests as links into the other documents;
///   one row per dependency with its holder, its type as Tom UAM stores it
///   and the requirement named; coverage `yes` with the test cases the
///   requirements cite (prose there, kept as text). The Blueprint writes the
///   same tables in its requirements overview (`RO-TRAC`). The interaction
///   scenarios write the use-case table, empty cells where a link is
///   missing. A coverage table edited by hand parses to the same document
///   and is written again; without generated parts the parse is the same;
///   a use-case traceability without interactions whose text opens with a
///   `derived` block gets the empty block first. Correct.
/// * **a summary row without match** (SOM §11.5, a case-local model,
///   reviewed 2026-11-25) — the highlights, a records table whose
///   `@SummaryOf` names each topic by the topic's own id: the row's `Id` cell
///   is `<a id="TOP-BETA"></a>[TOP-BETA](#TOP-BETA)`, the topics' rows keep
///   their plain anchored ids; the parse stages exactly the document and the
///   rendition of it is the same text. Correct.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

void main() {
  final corpusDir = Directory(
    '${Directory.current.path}/../tom_som_conformance/corpus',
  );
  final update = Platform.environment['UPDATE_CORPUS'] == '1';
  final meta = buildLinksMeta();
  final readerCases = buildLinkReaderCases(meta);
  final validationCases = buildLinkValidationCases(meta);
  final setCases = buildDocumentSetCases(meta);
  final deriveCases = buildDeriveCases(meta);
  final backfillCases = buildBackfillCases(meta);
  final prefillCases = buildPrefillCases(meta);
  final renditionCases = buildRenditionCases(meta);
  final setRenditionCases = buildSetRenditionCases(meta);

  String encode(Object? json) =>
      '${const JsonEncoder.withIndent('  ').convert(json)}\n';

  setUpAll(() {
    if (!update) return;
    File('${corpusDir.path}/links.meta.json').writeAsStringSync(encode(meta));
    File(
      '${corpusDir.path}/link_reader_cases.json',
    ).writeAsStringSync(encode(readerCases));
    File(
      '${corpusDir.path}/link_validation_cases.json',
    ).writeAsStringSync(encode(validationCases));
    File(
      '${corpusDir.path}/document_set_cases.json',
    ).writeAsStringSync(encode(setCases));
    File(
      '${corpusDir.path}/derive_cases.json',
    ).writeAsStringSync(encode(deriveCases));
    File(
      '${corpusDir.path}/backfill_cases.json',
    ).writeAsStringSync(encode(backfillCases));
    File(
      '${corpusDir.path}/prefill_cases.json',
    ).writeAsStringSync(encode(prefillCases));
    File(
      '${corpusDir.path}/link_rendition_cases.json',
    ).writeAsStringSync(encode(renditionCases));
    File(
      '${corpusDir.path}/set_rendition_cases.json',
    ).writeAsStringSync(encode(setRenditionCases));
  });

  Object? onDisk(String name) =>
      jsonDecode(File('${corpusDir.path}/$name').readAsStringSync());

  group('corpus files', () {
    test('LRC1: links.meta.json is the fixture the builder writes', () {
      expect(onDisk('links.meta.json'), jsonDecode(jsonEncode(meta)));
    });

    test('LRC2: link_reader_cases.json is the table the builder writes', () {
      expect(
        onDisk('link_reader_cases.json'),
        jsonDecode(jsonEncode(readerCases)),
      );
    });

    test('LRC3: the table on disk is reproduced from its own inputs', () {
      // What a runner of another language does: read the inputs of each case
      // from the files and compare its own results with `expect`.
      final diskMeta = onDisk('links.meta.json') as Map<String, dynamic>;
      final table = onDisk('link_reader_cases.json') as Map<String, dynamic>;
      for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
        final m = c['model'] == 'links.meta.json'
            ? diskMeta
            : c['meta'] as Map<String, dynamic>;
        expect(
          jsonDecode(jsonEncode(linkReadBack(SpecModel.fromJson(m)))),
          c['expect'],
          reason: c['name'] as String,
        );
      }
      final refl = SpecReflection(SpecModel.fromJson(diskMeta));
      final text = table['textCases'] as Map<String, dynamic>;
      for (final c in (text['places'] as List).cast<Map<String, dynamic>>()) {
        expect(
          jsonDecode(jsonEncode(placeCase(refl, c))),
          c['expect'],
          reason: c['name'] as String,
        );
      }
      for (final c in (text['filters'] as List).cast<Map<String, dynamic>>()) {
        expect(
          jsonDecode(jsonEncode(filterCase(refl, c))),
          c['expect'],
          reason: c['name'] as String,
        );
      }
    });

    test('LRC4: every case shows its intent', () {
      for (final c
          in (readerCases['cases'] as List).cast<Map<String, dynamic>>()) {
        final expectation = c['expect'] as Map<String, dynamic>;
        for (final token in (c['intent'] as List).cast<String>()) {
          expect(
            _readerIntentHolds(token, expectation),
            isTrue,
            reason: '${c['name']}: intent "$token"',
          );
        }
      }
      final text = readerCases['textCases'] as Map<String, dynamic>;
      for (final c in [
        ...(text['places'] as List).cast<Map<String, dynamic>>(),
        ...(text['filters'] as List).cast<Map<String, dynamic>>(),
      ]) {
        final shown = _tokens(c['expect']);
        for (final token in (c['intent'] as List).cast<String>()) {
          expect(
            shown,
            contains(token),
            reason: '${c['name']}: intent "$token"',
          );
        }
      }
    });
  });

  group('link validation', () {
    test(
      'LVC1: link_validation_cases.json is the table the builder writes',
      () {
        expect(
          onDisk('link_validation_cases.json'),
          jsonDecode(jsonEncode(validationCases)),
        );
      },
    );

    test('LVC2: the table on disk is reproduced from its own inputs', () {
      final model = SpecModel.fromJson(
        onDisk('links.meta.json') as Map<String, dynamic>,
      );
      final table =
          onDisk('link_validation_cases.json') as Map<String, dynamic>;
      for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
        final got = linkValidationCase(model, c['state'] as Map);
        expect(got['errors'], c['errors'], reason: c['name'] as String);
        expect(
          got['documentErrors'],
          c['documentErrors'],
          reason: c['name'] as String,
        );
        // The tables agree: validateDocument is the instance tier's phases 1
        // to 8, then validateLinks' findings (phases 9 and 10), then the
        // review annotations.
        final document = c['documentErrors'] as List;
        final errors = c['errors'] as List;
        final annotations = [
          for (final e in SpecReviewAnnotations(
            SpecDocument()..loadJson(c['state'] as Map),
          ).validate())
            {'path': e.path, 'code': e.code.name},
        ];
        final phases = document.length - errors.length - annotations.length;
        expect(phases, greaterThanOrEqualTo(0), reason: c['name'] as String);
        expect(document, [
          ...document.take(phases),
          ...errors,
          ...annotations,
        ], reason: '${c['name']}: documentErrors agree');
      }
    });

    test('LVC3: every case shows its intent', () {
      for (final c
          in (validationCases['cases'] as List).cast<Map<String, dynamic>>()) {
        final codes = {
          for (final e in [
            ...(c['errors'] as List),
            ...(c['documentErrors'] as List),
          ])
            (e as Map)['code'] as String,
        };
        for (final token in (c['intent'] as List).cast<String>()) {
          if (token == 'clean') {
            expect(codes, isEmpty, reason: '${c['name']}: intent "clean"');
          } else {
            expect(
              codes,
              contains(token),
              reason: '${c['name']}: intent "$token"',
            );
          }
        }
      }
    });

    test('LVC4: every link code has a provoking case', () {
      final provoked = {
        for (final c in (validationCases['cases'] as List))
          for (final e in ((c as Map)['errors'] as List))
            (e as Map)['code'] as String,
      };
      const linkCodes = [
        SpecValidationCode.derivedValueMismatch,
        SpecValidationCode.derivedLookupMiss,
        SpecValidationCode.derivedValueUnbacked,
        SpecValidationCode.derivedItemMissing,
        SpecValidationCode.derivedItemUnbacked,
        SpecValidationCode.duplicateLinkRow,
        SpecValidationCode.inverseMissing,
        SpecValidationCode.extractedLinkMissing,
        SpecValidationCode.extractedLinkStale,
        SpecValidationCode.summaryNotInDetail,
        SpecValidationCode.detailNotInSummary,
        SpecValidationCode.summaryDuplicate,
        SpecValidationCode.sameAsMismatch,
        SpecValidationCode.linkValuePending,
      ];
      expect(provoked, containsAll(linkCodes.map((c) => c.name)));
    });
  });

  group('set rendition', () {
    test('SRC1: set_rendition_cases.json is the table the builder writes', () {
      expect(
        onDisk('set_rendition_cases.json'),
        jsonDecode(jsonEncode(setRenditionCases)),
      );
    });

    test('SRC2: the table on disk is reproduced from its own inputs', () {
      final model = SpecModel.fromJson(
        onDisk('links.meta.json') as Map<String, dynamic>,
      );
      final table = onDisk('set_rendition_cases.json') as Map<String, dynamic>;
      for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
        expect(
          jsonDecode(jsonEncode(setRenditionCase(model, c))),
          c['expect'],
          reason: c['name'] as String,
        );
      }
    });

    test('SRC3: every case shows its intent', () {
      final table = onDisk('set_rendition_cases.json') as Map<String, dynamic>;
      for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
        for (final token in (c['intent'] as List).cast<String>()) {
          expect(
            _setRenditionIntentHolds(token, c),
            isTrue,
            reason: '${c['name']}: intent "$token"',
          );
        }
      }
    });
  });

  group('rendition', () {
    test('RNC1: link_rendition_cases.json is the table the builder writes', () {
      expect(
        onDisk('link_rendition_cases.json'),
        jsonDecode(jsonEncode(renditionCases)),
      );
    });

    test('RNC2: the table on disk is reproduced from its own inputs', () {
      final model = SpecModel.fromJson(
        onDisk('links.meta.json') as Map<String, dynamic>,
      );
      final table = onDisk('link_rendition_cases.json') as Map<String, dynamic>;
      for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
        expect(
          jsonDecode(jsonEncode(renditionCase(model, c))),
          c['expect'],
          reason: c['name'] as String,
        );
      }
    });

    test('RNC4: a stripped rendition dropping or unmarking linked writes no '
        'marker; the anchors stay', () {
      final model = SpecModel.fromJson(meta);
      final blu = _baseSet()['blueprint']!;
      String readable(SpecStripOptions o) => SpecDocumentStrip.strip(
        blu,
        o,
        model: model,
        fileStem: _renditionStem,
      ).readable!;
      final kept = readable(SpecStripOptions.fromNames(drop: ['comments']));
      expect(kept, contains('{.linked}'));
      for (final o in [
        SpecStripOptions.fromNames(drop: ['linked']),
        SpecStripOptions.fromNames(unmark: ['linked']),
        SpecStripOptions.fromNames(drop: ['all']),
      ]) {
        final md = readable(o);
        expect(md, isNot(contains('{.linked}')));
        expect(md, contains('<a id="REQ-EXPORT/REQD"></a>'));
        expect(md, startsWith('<!-- docspec:'));
      }
    });

    test('RNC5: the schema tier finds nothing in the markers and generated '
        'parts (real model)', () {
      final docs = _uamCut();
      final isc = SpecDocument();
      final item = isc.addListItem(
        'ISC/interactionCatalog/INEN-INTE-LST',
        sectionId: 'INEN-INTE-UC-01',
      );
      isc.setFormField(
        '$item/INTR',
        'relatedRequirements',
        'FRE-REQU-TENANT-LIFECYCLE',
      );
      for (final (doc, schemaName) in [
        (docs['tom_uam.rsp.tomspecs.yaml']!, 'requirements-specification'),
        (docs['tom_uam.sbp.tomspecs.yaml']!, 'solution-blueprint'),
        (isc, 'interaction-scenarios'),
      ]) {
        final schema = DocSpecsSchema.fromYamlText(
          File(
            '${Directory.current.path}/../tom_som_dart_v0/schemas/$schemaName/'
            '$schemaName.1.0.docspecs-schema.yaml',
          ).readAsStringSync(),
        );
        List<String> findings({required bool navigation}) {
          final root = _som.roots.firstWhere(
            (r) => doc.hasValuesUnder(r.sectionId ?? r.type),
          );
          final md = SpecDocumentMarkdown(
            _som,
            doc,
            linkedMarkers: navigation,
            generatedParts: navigation,
          ).exportRoot(root);
          if (navigation) {
            expect(md, contains('{.derived'), reason: schemaName);
          }
          return [
            for (final v in DocSpecsValidator(
              schema,
              tomSpecs: true,
            ).validateMarkdown(md))
              '${v.rule.name} ${v.sectionId}',
          ]..sort();
        }

        expect(
          findings(navigation: true),
          findings(navigation: false),
          reason: schemaName,
        );
      }
    });

    test('RNC3: every case shows its intent', () {
      for (final c
          in (jsonDecode(jsonEncode(renditionCases))['cases'] as List)
              .cast<Map<String, dynamic>>()) {
        for (final token in (c['intent'] as List).cast<String>()) {
          expect(
            _renditionIntentHolds(token, c),
            isTrue,
            reason: '${c['name']}: intent "$token"',
          );
        }
      }
    });
  });

  group('prefill', () {
    test('PFC1: prefill_cases.json is the table the builder writes', () {
      expect(
        onDisk('prefill_cases.json'),
        jsonDecode(jsonEncode(prefillCases)),
      );
    });

    test('PFC2: the table on disk is reproduced from its own inputs', () {
      final model = SpecModel.fromJson(
        onDisk('links.meta.json') as Map<String, dynamic>,
      );
      final table = onDisk('prefill_cases.json') as Map<String, dynamic>;
      for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
        expect(
          jsonDecode(jsonEncode(prefillCase(model, c))),
          c['expect'],
          reason: c['name'] as String,
        );
      }
    });

    test('PFC3: every case shows its intent', () {
      for (final c
          in (jsonDecode(jsonEncode(prefillCases))['cases'] as List)
              .cast<Map<String, dynamic>>()) {
        for (final token in (c['intent'] as List).cast<String>()) {
          expect(
            _prefillIntentHolds(token, c),
            isTrue,
            reason: '${c['name']}: intent "$token"',
          );
        }
      }
    });
  });

  group('backfill', () {
    test('BFC1: backfill_cases.json is the table the builder writes', () {
      expect(
        onDisk('backfill_cases.json'),
        jsonDecode(jsonEncode(backfillCases)),
      );
    });

    test('BFC2: the table on disk is reproduced from its own inputs', () {
      final model = SpecModel.fromJson(
        onDisk('links.meta.json') as Map<String, dynamic>,
      );
      final table = onDisk('backfill_cases.json') as Map<String, dynamic>;
      for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
        expect(
          jsonDecode(jsonEncode(backfillCase(model, c))),
          c['expect'],
          reason: c['name'] as String,
        );
      }
    });

    test('BFC3: every case shows its intent', () {
      for (final c
          in (jsonDecode(jsonEncode(backfillCases))['cases'] as List)
              .cast<Map<String, dynamic>>()) {
        for (final token in (c['intent'] as List).cast<String>()) {
          expect(
            _backfillIntentHolds(token, c),
            isTrue,
            reason: '${c['name']}: intent "$token"',
          );
        }
      }
    });
  });

  group('deriveFields', () {
    test('DRC1: derive_cases.json is the table the builder writes', () {
      expect(onDisk('derive_cases.json'), jsonDecode(jsonEncode(deriveCases)));
    });

    test('DRC2: the table on disk is reproduced from its own inputs', () {
      final model = SpecModel.fromJson(
        onDisk('links.meta.json') as Map<String, dynamic>,
      );
      final table = onDisk('derive_cases.json') as Map<String, dynamic>;
      for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
        expect(
          jsonDecode(jsonEncode(deriveCase(model, c))),
          c['expect'],
          reason: c['name'] as String,
        );
      }
    });

    test('DRC3: every case shows its intent', () {
      for (final c
          in (jsonDecode(jsonEncode(deriveCases))['cases'] as List)
              .cast<Map<String, dynamic>>()) {
        for (final token in (c['intent'] as List).cast<String>()) {
          expect(
            _deriveIntentHolds(token, c),
            isTrue,
            reason: '${c['name']}: intent "$token"',
          );
        }
      }
    });
  });

  group('document set', () {
    test('DSC1: document_set_cases.json is the table the builder writes', () {
      expect(
        onDisk('document_set_cases.json'),
        jsonDecode(jsonEncode(setCases)),
      );
    });

    test('DSC2: the table on disk is reproduced from its own inputs', () {
      final model = SpecModel.fromJson(
        onDisk('links.meta.json') as Map<String, dynamic>,
      );
      final table = onDisk('document_set_cases.json') as Map<String, dynamic>;
      for (final c
          in (table['construction'] as List).cast<Map<String, dynamic>>()) {
        final m = c['meta'] == null
            ? model
            : SpecModel.fromJson(c['meta'] as Map<String, dynamic>);
        expect(
          jsonDecode(jsonEncode(setConstructionCase(m, c))),
          c['expect'],
          reason: c['name'] as String,
        );
      }
      for (final c in (table['reports'] as List).cast<Map<String, dynamic>>()) {
        expect(
          jsonDecode(jsonEncode(setReportCase(model, c))),
          c['expect'],
          reason: c['name'] as String,
        );
      }
      for (final c in (table['renames'] as List).cast<Map<String, dynamic>>()) {
        expect(
          jsonDecode(jsonEncode(setRenameCase(model, c))),
          c['expect'],
          reason: c['name'] as String,
        );
      }
    });

    test('DSC3: every case shows its intent', () {
      for (final group in ['construction', 'reports', 'renames']) {
        for (final c
            in (setCases[group] as List).cast<Map<String, dynamic>>()) {
          final shown = _setTokens(
            jsonDecode(jsonEncode(c['expect'])) as Map<String, dynamic>,
          );
          for (final token in (c['intent'] as List).cast<String>()) {
            expect(
              shown,
              contains(token),
              reason: '${c['name']}: intent "$token"',
            );
          }
        }
      }
    });

    test('DSC4: the real model pairs every synced class', () {
      final real = SpecModel.fromJson(
        jsonDecode(
              File(
                '${Directory.current.path}/../tom_som_dart_v0/meta/'
                'spec_model.meta.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>,
      );
      final set = SpecDocumentSet(real, const {});
      expect(set.blueprintRoot, 'D00SolutionBlueprint');
      expect(set.pairs, hasLength(133));
    });
  });

  group('readers', () {
    final model = SpecModel.fromJson(meta);

    test('LR1: the class sync is read with its relations', () {
      final sync = model.classes['Requirements']!.syncedWith!;
      expect(sync.document, 'Detail');
      expect(sync.detailOnly, ['REQX']);
      expect(sync.heldHere, ['REQ.owner']);
      expect(sync.relations.single.relation, 'subset');
      expect(
        model.classes['Criteria']!.syncedWith!.relations.single.where,
        'CRITE.kind=functional|quality',
      );
      expect(model.classes['Blueprint']!.syncedWith, isNull);
    });

    test('LR2: member links and the repeated @ExtractsLinks', () {
      final req = model.classes['Requirement']!;
      final links = req.fieldNamed('links')!.extractsLinks;
      expect(links.map((e) => e.mode), ['generate', 'warn']);
      expect(links.first.set, {'LNK.linkType': 'namedInText'});
      expect(req.fieldNamed('abstract')!.derivedFrom!.kind, 'copy');
      expect(req.fieldNamed('prerequisites')!.derivedFrom!.map, {
        'PRE.ref': 'LNK-REF.ref',
      });
      expect(req.fieldNamed('links')!.summaryOf, isNull);
    });

    test('LR3: the form-field qualifiers', () {
      FormFieldSpec ff(String cls, String field, String name) => model
          .classes[cls]!
          .fieldNamed(field)!
          .formFields
          .firstWhere((f) => f.name == name);
      expect(
        ff('Requirement', 'constraints', 'conflictsWith').derivedFrom!.where,
        'LNK.linkType=conflict',
      );
      expect(ff('Link', 'ref', 'ref').inverseOf!.symmetric, isTrue);
      expect(
        ff('Requirement', 'trace', 'relatedScreens').inverseOf!.symmetric,
        isFalse,
      );
      expect(
        ff('Blueprint', 'focus', 'focusScreens').summaryOf!.document,
        'Screens',
      );
    });

    test('LR4: the real model declares no copy — the acceptance-criteria '
        'summary names its criteria instead (S1 has no binding)', () {
      final real = SpecModel.fromJson(
        jsonDecode(
              File(
                '${Directory.current.path}/../tom_som_dart_v0/meta/'
                'spec_model.meta.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>,
      );
      final refl = SpecReflection(real);
      for (final root in ['D00SolutionBlueprint', 'D10QualityAcceptancePlan']) {
        expect(specSameAsBindings(refl, root), isEmpty, reason: root);
      }
    });
  });

  group('countOf reads the filter', () {
    final model = SpecModel.fromJson(meta);
    const reqs = 'BLU/requirements';

    SpecDocument doc(String settled, {String total = '3'}) {
      final d = SpecDocument();
      for (final status in ['approved', 'done', 'draft']) {
        final item = d.addListItem('$reqs/REQ-ITEM-LST');
        d.setFormField('$item/content', 'status', status);
      }
      d.setFormField('$reqs/REQS-SUM', 'total', total);
      d.setFormField('$reqs/REQS-SUM', 'settled', settled);
      return d;
    }

    List<String> counts(SpecDocument d) => [
      for (final e in validateDocument(model, d))
        if (e.code == SpecValidationCode.countMismatch) e.path,
    ];

    test('CO1: `|` counts the entries holding either alternative', () {
      expect(counts(doc('2')), isEmpty);
    });

    test('CO2: a count that disagrees with the alternatives is reported', () {
      expect(counts(doc('3')), ['$reqs/REQS-SUM']);
      expect(counts(doc('2', total: '2')), ['$reqs/REQS-SUM']);
    });
  });
}

// ---------------------------------------------------------------------------
// The evaluation a runner of every language performs
// ---------------------------------------------------------------------------

/// What the readers return for [model], in canonical JSON: every class sync,
/// every member link, every form-field qualifier, and the `@SameAs` bindings
/// per root. Classes by name, fields and form fields in declaration order.
Map<String, Object?> linkReadBack(SpecModel model) {
  final names = model.classes.keys.toList()..sort();
  return {
    'classes': [
      for (final n in names)
        if (model.classes[n]!.syncedWith != null)
          {'class': n, 'syncedWith': model.classes[n]!.syncedWith!.toJson()},
    ],
    'fields': [
      for (final n in names)
        for (final f in model.classes[n]!.fields)
          if (f.syncedWith != null ||
              f.summaryOf != null ||
              f.derivedFrom != null ||
              f.extractsLinks.isNotEmpty ||
              f.sameAs != null)
            {
              'class': n,
              'field': f.name,
              if (f.syncedWith != null) 'syncedWith': f.syncedWith!.toJson(),
              if (f.summaryOf != null) 'summaryOf': f.summaryOf!.toJson(),
              if (f.derivedFrom != null) 'derivedFrom': f.derivedFrom!.toJson(),
              if (f.extractsLinks.isNotEmpty)
                'extractsLinks': [for (final e in f.extractsLinks) e.toJson()],
              if (f.sameAs != null) 'sameAs': f.sameAs!.toJson(),
            },
    ],
    'formFields': [
      for (final n in names)
        for (final f in model.classes[n]!.fields)
          for (final ff in f.formFields)
            if (ff.derivedFrom != null ||
                ff.inverseOf != null ||
                ff.summaryOf != null)
              {
                'class': n,
                'field': f.name,
                'formField': ff.name,
                if (ff.derivedFrom != null)
                  'derivedFrom': ff.derivedFrom!.toJson(),
                if (ff.inverseOf != null) 'inverseOf': ff.inverseOf!.toJson(),
                if (ff.summaryOf != null) 'summaryOf': ff.summaryOf!.toJson(),
              },
    ],
    'sameAsBindings': [
      for (final r in model.roots)
        for (final b in specSameAsBindings(SpecReflection(model), r.type))
          b.toJson(),
    ],
    'classCount': model.classes.length,
  };
}

/// One place case: the text parsed, then resolved under `anchor` when given.
Map<String, Object?> placeCase(SpecReflection refl, Map<String, dynamic> c) {
  final text = c['text'] as String;
  final place = SpecPlace.tryParse(text);
  if (place == null) return {'problem': SpecPlaceProblem.malformed.name};
  final anchor = c['anchor'] as String?;
  if (anchor == null) return {'parsed': place.toJson()};
  try {
    return {
      'parsed': place.toJson(),
      'resolved': place.resolve(refl, anchor).toJson(),
    };
  } on SpecPlaceException catch (e) {
    return {'parsed': place.toJson(), 'problem': e.problem.name};
  }
}

/// One filter case: the text parsed, resolved under `anchor` when given, and
/// matched against `stored` when given.
Map<String, Object?> filterCase(SpecReflection refl, Map<String, dynamic> c) {
  final text = c['text'] as String;
  final filter = SpecPlaceFilter.tryParse(text);
  if (filter == null) return {'problem': SpecPlaceProblem.malformed.name};
  final out = <String, Object?>{'parsed': filter.toJson()};
  final stored = c['stored'] as List?;
  if (stored != null) out['matches'] = filter.matches(stored.cast<String>());
  final anchor = c['anchor'] as String?;
  if (anchor != null) {
    try {
      out['resolved'] = filter.resolve(refl, anchor).toJson();
    } on SpecPlaceException catch (e) {
      out['problem'] = e.problem.name;
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// The intents
// ---------------------------------------------------------------------------

/// Whether the reader-case intent [token] holds in [e].
bool _readerIntentHolds(String token, Map<String, dynamic> e) {
  List<Map<String, dynamic>> rows(String key) =>
      (e[key] as List).cast<Map<String, dynamic>>();
  bool fieldHas(String key) => rows('fields').any((r) => r.containsKey(key));
  bool formHas(String key) => rows('formFields').any((r) => r.containsKey(key));
  return switch (token) {
    'syncedWith' => rows('classes').isNotEmpty,
    'syncRelationWhere' => rows('classes').any(
      (r) => ((r['syncedWith'] as Map)['relations'] as List).any(
        (x) => (x as Map).containsKey('where'),
      ),
    ),
    'summaryOf' => fieldHas('summaryOf'),
    'summaryOfDocument' => rows(
      'fields',
    ).any((r) => (r['summaryOf'] as Map?)?.containsKey('document') ?? false),
    'derivedFrom' => fieldHas('derivedFrom'),
    'extractsLinksRepeated' => rows(
      'fields',
    ).any((r) => ((r['extractsLinks'] as List?)?.length ?? 0) > 1),
    'sameAs' => fieldHas('sameAs'),
    'formDerivedFrom' => formHas('derivedFrom'),
    'formInverseOf' => formHas('inverseOf'),
    'formSymmetric' => rows('formFields').any(
      (r) =>
          ((r['inverseOf'] as Map?)?['fields'] as List?)?.contains('@self') ??
          false,
    ),
    'formSummaryOf' => formHas('summaryOf'),
    'sameAsHolder' => rows(
      'sameAsBindings',
    ).any((r) => r.containsKey('holder')),
    'loadsUnchanged' =>
      (e['classCount'] as int) > 0 &&
          rows('classes').isEmpty &&
          rows('fields').isEmpty &&
          rows('formFields').isEmpty &&
          rows('sameAsBindings').isEmpty,
    _ => throw StateError('unknown intent token "$token"'),
  };
}

/// Every string a text case's expectation shows: kinds, problems, and
/// `matches` / `noMatch`.
Set<String> _tokens(Object? e) {
  final out = <String>{};
  void walk(Object? v, [String? key]) {
    if (v is Map) {
      v.forEach((k, x) => walk(x, k as String));
    } else if (v is List) {
      v.forEach(walk);
    } else if (key == 'matches' && v is bool) {
      out.add(v ? 'matches' : 'noMatch');
    } else if (v is String && (key == 'kind' || key == 'problem')) {
      out.add(v);
    }
  }

  walk(e);
  return out;
}

// ---------------------------------------------------------------------------
// The cases
// ---------------------------------------------------------------------------

/// The table `link_reader_cases.json`, its expectations computed live.
Map<String, Object?> buildLinkReaderCases(Map<String, dynamic> meta) {
  final model = SpecModel.fromJson(meta);
  final refl = SpecReflection(model);
  final older = _olderMeta();

  Map<String, Object?> place(
    String name,
    List<String> intent,
    String text, [
    String? anchor,
  ]) {
    final c = <String, dynamic>{
      'name': name,
      'intent': intent,
      'text': text,
      if (anchor != null) 'anchor': anchor,
    };
    return {...c, 'expect': placeCase(refl, c)};
  }

  Map<String, Object?> filter(
    String name,
    List<String> intent,
    String text, {
    String? anchor,
    List<String>? stored,
  }) {
    final c = <String, dynamic>{
      'name': name,
      'intent': intent,
      'text': text,
      if (anchor != null) 'anchor': anchor,
      if (stored != null) 'stored': stored,
    };
    return {...c, 'expect': filterCase(refl, c)};
  }

  const blu = 'BLU';
  const reqs = 'BLU/requirements';
  const item = 'BLU/requirements/REQ-ITEM-LST-1';

  return {
    'model': 'links.meta.json',
    'cases': [
      {
        'name': 'the fixture meta read back',
        'intent': [
          'syncedWith',
          'syncRelationWhere',
          'summaryOf',
          'summaryOfDocument',
          'derivedFrom',
          'extractsLinksRepeated',
          'sameAs',
          'formDerivedFrom',
          'formInverseOf',
          'formSymmetric',
          'formSummaryOf',
          'sameAsHolder',
        ],
        'model': 'links.meta.json',
        'expect': linkReadBack(model),
      },
      {
        'name': 'an older meta without the link keys loads unchanged',
        'intent': ['loadsUnchanged'],
        'meta': older,
        'expect': linkReadBack(SpecModel.fromJson(older)),
      },
    ],
    'textCases': {
      'places': [
        place(
          'a form field of a form member',
          ['formField'],
          'REQD.description',
          reqs,
        ),
        place(
          "a form field of a class's own form",
          ['formField'],
          'REQ.status',
          reqs,
        ),
        place('a whole form member', ['form'], 'REQD', reqs),
        place('a heading', ['headline'], 'REQ.@headline', reqs),
        place('a list', ['list'], 'REQ-ITEM-LST', blu),
        place('a section', ['section'], 'REQS', blu),
        place('a registry id', ['sectionId'], 'REQ.@sectionId', reqs),
        place('a content member', ['content'], 'REQAB', reqs),
        place(
          '@content of a narrative section',
          ['content'],
          'CSUM.@content',
          blu,
        ),
        place(
          'a ./ place beneath the list element of the anchor',
          ['formField'],
          './LNK.linkType',
          item,
        ),
        place(
          'a ./ place resolves beneath the nearest list element only',
          ['unresolved'],
          './REQD.description',
          '$item/LNK-ITEM-LST-1',
        ),
        place('a / path', ['formField'], 'REQ/LNK.description', reqs),
        place(
          'a / path naming the copy',
          ['formField'],
          'CSUM/CRIT/CRITE.text',
          blu,
        ),
        place(
          'one id reached twice is ambiguous',
          ['ambiguous'],
          'CRITE.text',
          blu,
        ),
        place(
          'the same id under one of the two positions',
          ['formField'],
          'CRITE.text',
          'BLU/acceptance',
        ),
        place(
          'an id the scope does not reach',
          ['unresolved'],
          'SCRN.purpose',
          blu,
        ),
        place(
          'a / path skipping a section',
          ['unresolved'],
          'REQS/LNK.description',
          blu,
        ),
        place('no such form field', ['noSuchField'], 'REQ.nope', reqs),
        place(
          '@content of a form section',
          ['noContent'],
          'REQ.@content',
          reqs,
        ),
        place(
          '@sectionId of no list element',
          ['notListElement'],
          'REQS.@sectionId',
          blu,
        ),
        place('a reserved slot', ['reservedSlot'], 'REQ.@title', reqs),
        place(
          './ with no list element at or above',
          ['notScoped'],
          './LNK',
          reqs,
        ),
        place(
          'an anchor that resolves to no section',
          ['anchorUnresolved'],
          'REQ.status',
          'BLU/nowhere',
        ),
        place('parsed only', [], 'FRE/REQDEP/RQDEP.description'),
        place('empty', ['malformed'], ''),
        place('a bare ./', ['malformed'], './'),
        place('an empty slot', ['malformed'], 'REQ.'),
        place('two dots', ['malformed'], 'REQ.status.x'),
        place('an id starting with a hyphen', ['malformed'], '-REQ.status'),
        place('an empty / segment', ['malformed'], 'REQ//LNK'),
      ],
      'filters': [
        filter('every entry', ['section'], 'REQ', anchor: blu),
        filter('a ./ entry', ['section'], './LNK', anchor: item),
        filter(
          'one value',
          ['section', 'matches'],
          'REQ.status=approved',
          anchor: reqs,
          stored: ['approved'],
        ),
        filter(
          'alternatives, the stored value trimmed',
          ['matches'],
          'REQ.status=approved|done',
          stored: [' done '],
        ),
        filter(
          'alternatives, none stored',
          ['noMatch'],
          'REQ.status=approved|done',
          stored: ['draft'],
        ),
        filter(
          'alternatives, nothing stored',
          ['noMatch'],
          'REQ.status=approved|done',
          stored: [],
        ),
        filter(
          'without a field every entry matches',
          ['matches'],
          'REQ',
          stored: [],
        ),
        filter(
          'a scoped filter with alternatives',
          ['section'],
          './LNK.linkType=conflict|namedInText',
          anchor: item,
        ),
        filter(
          'no such form field',
          ['noSuchField'],
          'REQ.nope=x',
          anchor: reqs,
        ),
        filter(
          './ with no list element at or above',
          ['notScoped'],
          './LNK',
          anchor: reqs,
        ),
        filter('a field without a value', ['malformed'], 'REQ.status'),
        filter('an empty value', ['malformed'], 'REQ.status='),
        filter('an empty trailing alternative', [
          'malformed',
        ], 'REQ.status=approved|'),
        filter('an empty leading alternative', [
          'malformed',
        ], 'REQ.status=|approved'),
        filter('a / path', ['malformed'], 'REQ/LNK.linkType=conflict'),
        filter('no id', ['malformed'], '.status=x'),
        filter('a bare ./', ['malformed'], './'),
      ],
    },
  };
}

/// An older meta: none of the link annotations or keys, an annotation and a
/// form-field key no reader knows.
Map<String, dynamic> _olderMeta() => {
  'metaSchemaVersion': 1,
  'modelVersion': 1,
  'modelVersionLabel': 'links-older-1.0',
  'generatedAt': '2026-11-24T08:00:00.000000Z',
  'classCount': 2,
  'rootCount': 1,
  'roots': [
    {'type': 'Old', 'title': 'Old Document', 'sectionId': 'OLD'},
  ],
  'classes': {
    'Old': _cls(
      'Old',
      'OLD',
      [_list('entries', 'ENT-LST', 'ENT-xxx', 'OldEntry')],
      annotations: [
        _a('Document', {'name': 'Old Document', 'description': 'older'}),
        _a('DetailedIn', {'target': 'Old'}),
      ],
    ),
    'OldEntry': _cls(
      'OldEntry',
      'ENT',
      [
        _form('content', null, [
          _ff('ref', 'String', {
            'refersTo': ['ENT.@sectionId'],
            'futureKey': {'kind': 'something'},
          }),
        ]),
      ],
      annotations: [
        _a('FutureLink', {'place': 'ENT.ref', 'relation': 'Future.kind'}),
      ],
    ),
  },
};

// ---------------------------------------------------------------------------
// The table `link_validation_cases.json`
// ---------------------------------------------------------------------------

/// One validation case: [state] loaded, then `validateLinks` (`errors`) and
/// the whole instance tier (`documentErrors`: `validateDocument`, the link
/// checks as its phases 9 and 10), each finding as `{path, code}`.
///
/// `documentErrors` ends with `errors`, then the review-annotation findings:
/// the two tables agree.
Map<String, Object?> linkValidationCase(
  SpecModel model,
  Map<dynamic, dynamic> state,
) {
  final doc = SpecDocument()..loadJson(state);
  List<Map<String, String>> pairs(List<SpecValidationError> errors) => [
    for (final e in errors) {'path': e.path, 'code': e.code.name},
  ];
  return {
    'errors': pairs(validateLinks(model, doc)),
    'documentErrors': pairs(validateDocument(model, doc)),
  };
}

/// Adds one process per entry of [flows] to [d]: a flow with the entry's key
/// as its id, and a flow summary with one row per id of its value.
void _processes(SpecDocument d, Map<String, List<String>> flows) {
  for (final MapEntry(key: flow, value: rows) in flows.entries) {
    final p = d.addListItem('BLU/PRC-ITEM-LST');
    final f = d.addListItem('$p/FLW-ITEM-LST', sectionId: flow);
    d.setFormField('$f/content', 'title', flow);
    for (final ref in rows) {
      final r = d.addListItem('$p/FSU-ITEM-LST');
      d.setFormField('$r/content', 'flowRef', ref);
    }
  }
}

/// The paths of the base Blueprint.
const _req = 'BLU/requirements';
const _reqList = '$_req/REQ-ITEM-LST';
const _ra = '$_reqList-1';
const _rb = '$_reqList-2';
const _rc = '$_reqList-3';
const _holder = 'BLU/acceptance/criteria/CRIT-ITEM-LST';
const _copy = 'BLU/criteriaSummary/criteria/CRIT-ITEM-LST';

/// The base Blueprint of the link validation cases: every link of the fixture
/// holds. Three requirements (`REQ-EXPORT`, `REQ-IMPORT`, `REQ-PURGE`) with
/// their link rows, revisions, a key requirement, the full-list summary, the
/// acceptance criteria and their `@SameAs` copy, and two cross-document
/// references (a screen overview row, the focus screens) that `validateLinks`
/// leaves to the document set.
SpecDocument _baseBlueprint() {
  final d = SpecDocument();
  void form(String path, Map<String, String> values) =>
      values.forEach((k, v) => d.setFormField(path, k, v));
  String row(String list, String type, String ref, [String? id]) {
    final r = d.addListItem(list, sectionId: id);
    form('$r/content', {'linkType': type});
    form('$r/LNK-REF', {'ref': ref});
    return r;
  }

  form('$_req/REQS-SUM', {
    'total': '3',
    'settled': '2',
    'allRequirements': 'REQ-EXPORT, REQ-IMPORT, REQ-PURGE',
  });
  for (final (id, title, status, version) in [
    ('REQ-EXPORT', 'Export presets', 'approved', '1.1'),
    ('REQ-IMPORT', 'Import', 'done', '1.0'),
    ('REQ-PURGE', 'Purge', 'draft', '0.9'),
  ]) {
    final item = d.addListItem(_reqList, sectionId: id);
    d.setHeadline(item, title);
    form('$item/content', {'status': status, 'lastVersion': version});
  }
  // REQ-EXPORT names REQ-IMPORT (its generated row) and REQ-PURGE, which it
  // has a conflict row for: an id with a row of another type is a reference
  // and not reported (DP-part-cleanup-7).
  const exportText =
      'Exports use the formats of REQ-IMPORT and never run with REQ-PURGE.';
  form('$_ra/content', {'owner': 'ana', 'weight': '2'});
  form('$_ra/REQD', {'description': exportText});
  d.setContent('$_ra/REQAB', exportText);
  form('$_ra/REQC', {'conflictsWith': 'REQ-PURGE'});
  form('$_ra/REQT', {
    'relatedScreens': 'SCRN-LOGIN',
    'relatedCriteria': 'CRIT-SPEED',
  });
  row('$_ra/LNK-ITEM-LST', 'namedInText', 'REQ-IMPORT');
  row('$_ra/LNK-ITEM-LST', 'conflict', 'REQ-PURGE');

  form('$_rb/REQD', {'description': 'Imports files.'});
  d.setContent('$_rb/REQAB', 'Imports files.');
  form('$_rb/REQC', {'constraints': 'Bounded by REQ-PURGE.'});
  row('$_rb/LNK-ITEM-LST', 'constrainedBy', 'REQ-PURGE');

  form('$_rc/REQD', {'description': 'Purges old data.'});
  d.setContent('$_rc/REQAB', 'Purges old data.');
  form('$_rc/REQC', {'conflictsWith': 'REQ-EXPORT'});
  row('$_rc/LNK-ITEM-LST', 'conflict', 'REQ-EXPORT');
  row('$_rc/LNK-ITEM-LST', 'prerequisite', 'REQ-IMPORT');
  final pre = d.addListItem('$_rc/PRE-ITEM-LST');
  form('$pre/content', {'ref': 'REQ-IMPORT'});

  for (final (ref, version) in [
    ('REQ-EXPORT', '1.1'),
    ('REQ-IMPORT', '1.0'),
    ('REQ-PURGE', '0.9'),
  ]) {
    final r = d.addListItem('BLU/REV-ITEM-LST');
    form('$r/content', {'requirementRef': ref, 'version': version});
  }
  final key = d.addListItem('$_req/keyRequirements/KEY-ITEM-LST');
  form('$key/content', {
    'requirementRef': 'REQ-EXPORT',
    'title': 'Export presets',
  });

  form('BLU/acceptance/content', {'owner': 'quality team'});
  d.setContent('BLU/criteriaSummary/content', 'The criteria at a glance.');
  for (final list in [_holder, _copy]) {
    for (final (id, kind, text, refs) in [
      ('CRIT-SPEED', 'functional', 'Exports finish in 5 s.', 'REQ-EXPORT'),
      ('CRIT-AUDIT', 'quality', 'Every purge is logged.', ''),
    ]) {
      final c = d.addListItem(list, sectionId: id);
      form('$c/content', {
        'kind': kind,
        'text': text,
        if (refs.isNotEmpty) 'relatedRequirements': refs,
      });
    }
  }
  final ovr = d.addListItem('BLU/screenOverview/OVR-ITEM-LST');
  form('$ovr/content', {'screenRef': 'SCRN-LOGIN'});
  form('BLU/FOC', {'focusScreens': 'SCRN-LOGIN'});
  form('BLU/STA', {'newestVersion': '1.0'});
  final rev = d.addListItem('BLU/RVENT-REVS-LST');
  form('$rev/content', {
    'version': '1.0',
    'date': '2026-11-01',
    'author': 'ana',
    'summary': 'First version.',
  });
  return d;
}

/// The base Blueprint's requirements headed by their numbers, as Tom UAM's
/// are (`FR-74 — Item sharing`): `R-1 — Export presets`, `R-2 — Import`,
/// `R-3 — Purge`. A text may name a requirement by that number. The key
/// requirement's title repeats its requirement's headline, so it follows.
void _numberHeadlines(SpecDocument d) {
  d.setHeadline(_ra, 'R-1 — Export presets');
  d.setHeadline(_rb, 'R-2 — Import');
  d.setHeadline(_rc, 'R-3 — Purge');
  d.setFormField(
    '$_req/keyRequirements/KEY-ITEM-LST-1/content',
    'title',
    'R-1 — Export presets',
  );
}

/// The table `link_validation_cases.json`, its expectations computed live.
Map<String, Object?> buildLinkValidationCases(Map<String, dynamic> meta) {
  final model = SpecModel.fromJson(meta);
  Map<String, Object?> kase(
    String name,
    List<String> intent, [
    void Function(SpecDocument d)? edit,
  ]) {
    final d = _baseBlueprint();
    edit?.call(d);
    final state = d.toJson();
    return {
      'name': name,
      'intent': intent,
      'state': state,
      ...linkValidationCase(model, state),
    };
  }

  return {
    'model': 'links.meta.json',
    'cases': [
      kase(
        'a clean Blueprint: every link holds; an id with a row of another '
        'type, a summary of another document and an end whose registry the '
        'document does not hold are not reported',
        ['clean'],
      ),
      kase('a derived value not written yet is not reported', [
        'clean',
      ], (d) => d.setContent('$_ra/REQAB', '')),
      kase('a copy differing from its source', [
        'derivedValueMismatch',
      ], (d) => d.setContent('$_ra/REQAB', 'Exports use other formats.')),
      kase(
        'collected rows naming an id the field lacks',
        ['derivedValueMismatch'],
        (d) {
          // REQ-PURGE conflicts with REQ-IMPORT too (rows at both ends), and
          // REQ-PURGE's field does not name it.
          for (final (item, ref) in [(_rc, 'REQ-IMPORT'), (_rb, 'REQ-PURGE')]) {
            final r = d.addListItem('$item/LNK-ITEM-LST');
            d.setFormField('$r/content', 'linkType', 'conflict');
            d.setFormField('$r/LNK-REF', 'ref', ref);
          }
        },
      ),
      kase(
        'a derived list lacking the item a new row gives: missing, reported '
        'once at the list; the item it holds keeps its own note',
        ['derivedItemMissing'],
        (d) {
          d.setContent('$_rc/PRE-ITEM-LST-1/PREN', 'Import must run first.');
          final r = d.addListItem('$_rc/LNK-ITEM-LST');
          d.setFormField('$r/content', 'linkType', 'prerequisite');
          d.setFormField('$r/LNK-REF', 'ref', 'REQ-EXPORT');
        },
      ),
      kase(
        'a collected field naming an id no row gives (REQ-IMPORT has a row of '
        'another type only): unbacked, not a plain mismatch',
        ['derivedValueUnbacked'],
        (d) => d.setFormField('$_ra/REQC', 'conflictsWith', 'REQ-IMPORT'),
      ),
      kase(
        'a keyed collected field (the dependency rows whose `from` is this '
        'requirement) naming an id no row gives',
        ['derivedValueUnbacked'],
        (d) => d.setFormField('$_rb/content', 'dependsOn', 'REQ-EXPORT'),
      ),
      kase('a keyed collected field whose rows give it: clean', ['clean'], (d) {
        final r = d.addListItem('BLU/DEPX-ITEM-LST');
        d.setFormField('$r/content', 'from', 'REQ-IMPORT');
        d.setFormField('$r/content', 'to', 'REQ-EXPORT');
        d.setFormField('$r/content', 'kind', 'requires');
        d.setFormField('$_rb/content', 'dependsOn', 'REQ-EXPORT');
      }),
      kase(
        'a collected field naming a backed id and one no row gives',
        ['derivedValueUnbacked'],
        (d) => d.setFormField(
          '$_ra/REQC',
          'conflictsWith',
          'REQ-PURGE, REQ-IMPORT',
        ),
      ),
      kase('a looked-up value differing', [
        'derivedValueMismatch',
      ], (d) => d.setFormField('$_ra/content', 'lastVersion', '1.0')),
      kase(
        'a derived list differing from its rows, item by item: the row\'s '
        'item missing, the item no row gives unbacked',
        ['derivedItemMissing', 'derivedItemUnbacked'],
        (d) =>
            d.setFormField('$_rc/PRE-ITEM-LST-1/content', 'ref', 'REQ-EXPORT'),
      ),
      kase(
        'a summary row repeating a value its detail element does not hold',
        ['derivedValueMismatch'],
        (d) => d.setFormField(
          '$_req/keyRequirements/KEY-ITEM-LST-1/content',
          'title',
          'Presets',
        ),
      ),
      kase(
        'a lookup with newest: the highest version holds, though an older '
        'revision entry stands last',
        ['clean'],
        (d) {
          for (final v in ['1.2', '1.1']) {
            final r = d.addListItem('BLU/RVENT-REVS-LST');
            d.setFormField('$r/content', 'version', v);
          }
          d.setFormField('BLU/STA', 'newestVersion', '1.2');
        },
      ),
      kase(
        'a lookup with newest holding the last entry\'s version instead of '
        'the highest',
        ['derivedValueMismatch'],
        (d) {
          for (final v in ['1.2', '1.1']) {
            final r = d.addListItem('BLU/RVENT-REVS-LST');
            d.setFormField('$r/content', 'version', v);
          }
          d.setFormField('BLU/STA', 'newestVersion', '1.1');
        },
      ),
      kase('a lookup finding no row', [
        'derivedLookupMiss',
      ], (d) => d.removeListItem('BLU/REV-ITEM-LST-3')),
      kase('a lookup finding two rows', ['derivedLookupMiss'], (d) {
        final r = d.addListItem('BLU/REV-ITEM-LST');
        d.setFormField('$r/content', 'requirementRef', 'REQ-EXPORT');
        d.setFormField('$r/content', 'version', '1.2');
      }),
      kase('a link row twice', ['duplicateLinkRow'], (d) {
        final r = d.addListItem('$_ra/LNK-ITEM-LST');
        d.setFormField('$r/content', 'linkType', 'namedInText');
        d.setFormField('$r/LNK-REF', 'ref', 'REQ-IMPORT');
      }),
      kase('a symmetric row without its counterpart', ['inverseMissing'], (d) {
        d.removeListItem('$_rc/LNK-ITEM-LST-1');
        d.setFormField('$_rc/REQC', 'conflictsWith', '');
      }),
      kase('a one-way link not named back', ['inverseMissing'], (d) {
        for (final list in [_holder, _copy]) {
          d.setFormField('$list-1/content', 'relatedRequirements', '');
        }
      }),
      // spchk1: an end named by its entry's headline names it back.
      kase('an inverse end named by its headline', [], (d) {
        for (final list in [_holder, _copy]) {
          d.setFormField(
            '$list-1/content',
            'relatedRequirements',
            'Export presets',
          );
        }
      }),
      kase(
        'an inverse end named by a headline two entries share',
        ['inverseMissing'],
        (d) {
          d.setHeadline(_rb, 'Export presets');
          for (final list in [_holder, _copy]) {
            d.setFormField(
              '$list-1/content',
              'relatedRequirements',
              'Export presets',
            );
          }
        },
      ),
      kase(
        'an id named in a generate-mode text without a row',
        ['extractedLinkMissing'],
        (d) => d.setFormField(
          '$_rb/REQD',
          'description',
          'Imports files for REQ-EXPORT.',
        ),
      ),
      kase(
        'an id named in a warn-mode text without a row',
        ['extractedLinkMissing'],
        (d) => d.setFormField(
          '$_rb/REQC',
          'constraints',
          'Bounded by REQ-PURGE and REQ-EXPORT.',
        ),
      ),
      kase(
        'requirements named by the number their headline starts with (R-2 '
        'for REQ-IMPORT, headline "R-2 — Import"): the rows they have are '
        'references to them, nothing is stale or missing',
        ['clean'],
        (d) {
          _numberHeadlines(d);
          const text = 'Exports use the formats of R-2 and never run with R-3.';
          d.setFormField('$_ra/REQD', 'description', text);
          d.setContent('$_ra/REQAB', text);
        },
      ),
      kase(
        'a requirement named by its number in a generate-mode text without a '
        'row',
        ['extractedLinkMissing'],
        (d) {
          _numberHeadlines(d);
          const text = 'Imports files for R-1.';
          d.setFormField('$_rb/REQD', 'description', text);
          d.setContent('$_rb/REQAB', text);
        },
      ),
      kase(
        'a number shaped like the requirements\' numbers that no requirement '
        'carries is reported as an unknown reference',
        ['danglingReference'],
        (d) {
          _numberHeadlines(d);
          const text = 'Imports files, as R-9 asks.';
          d.setFormField('$_rb/REQD', 'description', text);
          d.setContent('$_rb/REQAB', text);
        },
      ),
      kase('a generated row the text no longer names', ['extractedLinkStale'], (
        d,
      ) {
        const text = 'Exports never run with REQ-PURGE.';
        d.setFormField('$_ra/REQD', 'description', text);
        d.setContent('$_ra/REQAB', text);
      }),
      kase(
        'a summary row naming no element of the detail list',
        ['summaryNotInDetail'],
        (d) => d.setFormField(
          '$_req/keyRequirements/KEY-ITEM-LST-1/content',
          'requirementRef',
          'REQ-GONE',
        ),
      ),
      kase(
        'a summary field naming no element of the detail list',
        ['summaryNotInDetail'],
        (d) => d.setFormField(
          '$_req/REQS-SUM',
          'allRequirements',
          'REQ-EXPORT, REQ-IMPORT, REQ-PURGE, REQ-GONE',
        ),
      ),
      kase(
        'summaries inside a repeated parent: each process\'s flow summary '
        'names its own flows and is held to them alone',
        ['clean'],
        (d) => _processes(d, {
          'FLW-A': ['FLW-A'],
          'FLW-B': ['FLW-B'],
        }),
      ),
      kase(
        'a summary row naming a flow of a sibling process',
        ['summaryNotInDetail'],
        (d) => _processes(d, {
          'FLW-A': ['FLW-A', 'FLW-B'],
          'FLW-B': ['FLW-B'],
        }),
      ),
      kase('two summary rows naming one element', ['summaryDuplicate'], (d) {
        final k = d.addListItem('$_req/keyRequirements/KEY-ITEM-LST');
        d.setFormField('$k/content', 'requirementRef', 'REQ-EXPORT');
        d.setFormField('$k/content', 'title', 'Export presets');
      }),
      kase(
        'an element missing from an equal summary',
        ['detailNotInSummary'],
        (d) => d.setFormField(
          '$_req/REQS-SUM',
          'allRequirements',
          'REQ-EXPORT, REQ-IMPORT',
        ),
      ),
      kase(
        'a copy edited apart from its holder',
        ['sameAsMismatch'],
        (d) => d.setFormField('$_copy-2/content', 'text', 'Purges are logged.'),
      ),
      kase('a copy missing an element of its holder', [
        'sameAsMismatch',
      ], (d) => d.removeListItem('$_copy-2')),
      kase('a count over alternatives drifting (the instance tier)', [
        'countMismatch',
      ], (d) => d.setFormField('$_req/REQS-SUM', 'settled', '3')),
      kase(
        'a source holding a pending change, read with the mark rejected',
        ['linkValuePending'],
        (d) => d.setFormField(
          '$_ra/REQD',
          'description',
          'Exports use the formats of REQ-IMPORT and never run with '
              '{~~REQ-PURGE~>nothing~~}.',
        ),
      ),
    ],
  };
}

// ---------------------------------------------------------------------------
// The table `derive_cases.json`
// ---------------------------------------------------------------------------

/// One derive case: `deriveFields` run twice on the case's document (the
/// second run shows idempotence), each as its result, then the findings of
/// `validateDocument` (the link checks its phases 9 and 10) on the document
/// after it, and the given document after both runs (unchanged on a dry
/// run).
Map<String, Object?> deriveCase(SpecModel model, Map<String, dynamic> c) {
  final doc = SpecDocument()..loadJson(c['state'] as Map);
  SpecDeriveResult run() => deriveFields(
    model,
    doc,
    marked: c['marked'] as bool? ?? true,
    author: c['author'] as String?,
    at: c['at'] as String?,
    dryRun: c['dryRun'] as bool? ?? false,
    proposeUnbackedRows: c['proposeUnbackedRows'] as bool? ?? true,
    baseline: c['baseline'] == null
        ? null
        : (SpecDocument()..loadJson(c['baseline'] as Map)),
    scope: (c['scope'] as List?)?.cast<String>(),
  );
  final first = run();
  final second = run();
  List<Map<String, String>> pairs(List<SpecValidationError> errors) => [
    for (final e in errors) {'path': e.path, 'code': e.code.name},
  ];
  return {
    'first': first.toJson(),
    'second': second.toJson(),
    'findingsAfter': pairs(validateDocument(model, second.document)),
    'given': doc.toJson(),
  };
}

/// The table `derive_cases.json`, its expectations computed live.
Map<String, Object?> buildDeriveCases(Map<String, dynamic> meta) {
  final model = SpecModel.fromJson(meta);
  const author = 'agent_spec_author';
  const at = '2026-11-24T10:00+01:00';

  Map<String, Object?> kase(
    String name,
    List<String> intent,
    void Function(SpecDocument d)? edit, {
    bool marked = false,
    bool dryRun = false,
    bool proposeUnbackedRows = true,
    SpecDocument? baseline,
    List<String>? scope,
  }) {
    final d = _baseBlueprint();
    edit?.call(d);
    final c = <String, dynamic>{
      'name': name,
      'intent': intent,
      'marked': marked,
      if (marked) 'author': author,
      // Also the date the ids of added rows carry.
      'at': at,
      if (dryRun) 'dryRun': true,
      if (!proposeUnbackedRows) 'proposeUnbackedRows': false,
      if (baseline != null) 'baseline': baseline.toJson(),
      if (scope != null) 'scope': scope,
      'state': d.toJson(),
    };
    return {...c, 'expect': deriveCase(model, jsonDecode(jsonEncode(c)))};
  }

  void clearDerived(SpecDocument d) {
    d.setContent('$_ra/REQAB', '');
    d.setFormField('$_ra/REQC', 'conflictsWith', '');
    d.setFormField('$_ra/content', 'lastVersion', '');
    d.setFormField('$_req/keyRequirements/KEY-ITEM-LST-1/content', 'title', '');
    d.removeListItem('$_rc/PRE-ITEM-LST-1');
    d.setFormField('$_copy-1/content', 'text', '');
    d.removeListItem('$_copy-2');
  }

  // The copy ahead of its holder: a text of its own, and an element only it
  // holds.
  void copyAhead(SpecDocument d) {
    d.setFormField('$_copy-1/content', 'text', 'A newer text of the copy.');
    final extra = d.addListItem(_copy, sectionId: 'CRIT-EXTRA');
    d.setFormField('$extra/content', 'text', 'Not in the holder.');
  }

  // REQ-A's conflicts naming REQ-IMPORT, which no row gives.
  void unbackedConflict(SpecDocument d) =>
      d.setFormField('$_ra/REQC', 'conflictsWith', 'REQ-PURGE, REQ-IMPORT');

  // The same document after its rows for REQ-IMPORT were written: the
  // baseline of a caller that has removed them again.
  SpecDocument withImportRows() {
    final d = _baseBlueprint();
    unbackedConflict(d);
    return deriveFields(model, d, marked: false, at: at).document;
  }

  void scores(SpecDocument d) {
    for (final (item, weight, effort) in [
      (_ra, '2', '3'),
      (_rb, '1.5', '2'),
      (_rc, '4', '1'),
    ]) {
      d.setFormField('$item/content', 'weight', weight);
      d.setFormField('$item/content', 'effort', effort);
    }
  }

  return {
    'model': 'links.meta.json',
    'cases': [
      kase(
        'a document whose derived places hold: nothing is written, and the '
        'end whose registry the document does not hold is not written',
        ['nothing', 'clean'],
        null,
      ),
      kase(
        'step 1: a missing symmetric row restored, step 2 deriving from it',
        ['step1', 'rowAdded', 'step2', 'clean', 'idempotent'],
        (d) {
          d.removeListItem('$_rc/LNK-ITEM-LST-1');
          d.setFormField('$_rc/REQC', 'conflictsWith', '');
        },
      ),
      kase(
        'step 2: a derived list item by item: the new row\'s item added '
        '(marked), the item no row gives proposed for deletion, the kept '
        'item\'s own note untouched',
        ['step2', 'rowAdded', 'rowRemoved', 'marked', 'idempotent'],
        (d) {
          d.setContent('$_rc/PRE-ITEM-LST-1/PREN', 'Import must run first.');
          final r = d.addListItem('$_rc/LNK-ITEM-LST');
          d.setFormField('$r/content', 'linkType', 'prerequisite');
          d.setFormField('$r/LNK-REF', 'ref', 'REQ-EXPORT');
          final stray = d.addListItem('$_rc/PRE-ITEM-LST');
          d.setFormField('$stray/content', 'ref', 'REQ-PURGE');
          d.setContent('$stray/PREN', 'A stray note.');
        },
        marked: true,
      ),
      kase(
        'step 1: an id the collected field names but no row gives '
        '(REQ-IMPORT): a conflict row proposed for it, marked, with the other '
        'end; the field left as it is',
        ['step1', 'rowAdded', 'marked', 'idempotent'],
        (d) => d.setFormField(
          '$_ra/REQC',
          'conflictsWith',
          'REQ-PURGE, REQ-IMPORT',
        ),
        marked: true,
      ),
      kase(
        'step 1: an unbacked id of a keyed derivation: one row proposed, '
        'carrying this requirement as its key and a generated id of its '
        'own, the field left; its required kind, which no source gives, is '
        'listed for the agent',
        [
          'step1',
          'rowAdded',
          'marked',
          'storedIds',
          'missingRequiredField',
          'idempotent',
        ],
        (d) => d.setFormField('$_rb/content', 'dependsOn', 'REQ-EXPORT'),
        marked: true,
      ),
      kase(
        'step 1: a link unbacked at both ends (REQ-IMPORT dependsOn '
        'REQ-EXPORT, REQ-EXPORT\'s dependents REQ-IMPORT): one row proposed, '
        'not two',
        ['step1', 'rowAdded', 'marked', 'idempotent'],
        (d) {
          d.setFormField('$_rb/content', 'dependsOn', 'REQ-EXPORT');
          d.setFormField('$_ra/content', 'dependents', 'REQ-IMPORT');
        },
        marked: true,
      ),
      kase(
        'step 1: an unbacked id in a new document: its row added plainly, '
        'with the other end',
        ['step1', 'rowAdded', 'clean', 'idempotent'],
        (d) => d.setFormField(
          '$_ra/REQC',
          'conflictsWith',
          'REQ-PURGE, REQ-IMPORT',
        ),
      ),
      kase(
        'step 1: an inverse written back into an empty single-reference '
        'field',
        ['step1', 'clean', 'idempotent'],
        (d) {
          for (final list in [_holder, _copy]) {
            d.setFormField('$list-1/content', 'mainFor', 'REQ-EXPORT');
          }
        },
      ),
      kase(
        'step 1: a single-reference field naming another entry keeps it — no '
        'second id is written; the missing inverse is left reported',
        ['nothing', 'inverseMissing', 'idempotent'],
        (d) {
          for (final list in [_holder, _copy]) {
            d.setFormField('$list-1/content', 'mainFor', 'REQ-EXPORT');
          }
          d.setFormField('$_ra/REQT', 'mainCriterion', 'CRIT-AUDIT');
          for (final list in [_holder, _copy]) {
            d.setFormField('$list-2/content', 'mainFor', 'REQ-EXPORT');
          }
        },
      ),
      kase(
        'step 1: a one-way end written back, step 2 copying it into the '
        '@SameAs copy',
        ['step1', 'step2', 'clean', 'idempotent'],
        (d) {
          for (final list in [_holder, _copy]) {
            d.setFormField('$list-1/content', 'relatedRequirements', '');
          }
        },
      ),
      kase(
        'step 1: requirements named by their headline numbers (R-2, R-3) '
        'keep their generated rows — nothing is removed or written',
        ['nothing', 'clean'],
        (d) {
          _numberHeadlines(d);
          const text = 'Exports use the formats of R-2 and never run with R-3.';
          d.setFormField('$_ra/REQD', 'description', text);
          d.setContent('$_ra/REQAB', text);
        },
      ),
      kase(
        'step 1: a row added for a requirement named by its headline number '
        '(R-1) in a generate-mode text, naming its id',
        ['step1', 'rowAdded', 'clean', 'idempotent'],
        (d) {
          _numberHeadlines(d);
          const text = 'Imports files for R-1.';
          d.setFormField('$_rb/REQD', 'description', text);
          d.setContent('$_rb/REQAB', text);
        },
      ),
      kase(
        'step 1: a row added for an id named in a generate-mode text',
        ['step1', 'rowAdded', 'clean', 'idempotent'],
        (d) => d.setFormField(
          '$_rb/REQD',
          'description',
          'Imports files for REQ-EXPORT.',
        ),
      ),
      kase(
        'step 1: a stale generated row removed, step 2 re-deriving the copy '
        'of the text',
        ['step1', 'rowRemoved', 'step2', 'clean', 'idempotent'],
        (d) => d.setFormField(
          '$_ra/REQD',
          'description',
          'Exports never run with REQ-PURGE.',
        ),
      ),
      // tspubnondart105: the row removed has no stored id and two id-less
      // rows follow it, so their positional ids move up by one; each keeps
      // its own note.
      kase(
        'step 2: a derived list in plain mode: an id-less row no link gives, '
        'ahead of two id-less rows that stay, is removed, and the rows '
        'after it keep their values at their new positions',
        ['step2', 'rowRemoved', 'clean', 'idempotent'],
        (d) {
          final r = d.addListItem('$_rc/LNK-ITEM-LST');
          d.setFormField('$r/content', 'linkType', 'prerequisite');
          d.setFormField('$r/LNK-REF', 'ref', 'REQ-EXPORT');
          d.removeListItem('$_rc/PRE-ITEM-LST-1');
          for (final (ref, note) in [
            ('REQ-PURGE', 'A stray note.'),
            ('REQ-IMPORT', 'Import must run first.'),
            ('REQ-EXPORT', 'Export must run first.'),
          ]) {
            final p = d.addListItem('$_rc/PRE-ITEM-LST');
            d.setFormField('$p/content', 'ref', ref);
            d.setContent('$p/PREN', note);
          }
        },
      ),
      kase('a link row left with no value is removed', [
        'rowRemoved',
        'clean',
        'idempotent',
      ], (d) => d.addListItem('$_ra/LNK-ITEM-LST')),
      kase(
        'step 2: a copy, collected rows, a lookup, a derived list, a repeated '
        'value and a @SameAs copy filled',
        ['step2', 'rowAdded', 'clean', 'idempotent'],
        clearDerived,
      ),
      kase(
        'step 2: a lookup with newest takes the highest version, not the last '
        'revision entry (1.10.0 after 1.9.2, an older entry appended)',
        ['step2', 'idempotent'],
        (d) {
          for (final v in ['1.9.2', '1.10.0', '1.9.3']) {
            final r = d.addListItem('BLU/RVENT-REVS-LST');
            d.setFormField('$r/content', 'version', v);
          }
        },
      ),
      kase(
        'step 2: a @SameAs copy ahead of its holder — a text of its own, an '
        'element only it holds — is neither overwritten nor removed; it is '
        'reported',
        ['nothing', 'sameAsMismatch', 'idempotent'],
        copyAhead,
      ),
      kase(
        'step 2: an empty place of a @SameAs copy is filled beside a text of '
        'its own, which stays',
        ['step2', 'sameAsMismatch', 'idempotent'],
        (d) {
          copyAhead(d);
          d.removeListItem('$_copy-2');
        },
      ),
      kase(
        'without proposed rows: an id the collected field names but no row '
        'gives is left in the value and reported, no row added',
        ['nothing', 'derivedValueUnbacked', 'idempotent'],
        unbackedConflict,
        proposeUnbackedRows: false,
      ),
      kase(
        'without proposed rows: an id whose rows the caller removed (a row of '
        'the baseline gave it) leaves the value with them',
        ['step2', 'clean', 'idempotent'],
        unbackedConflict,
        proposeUnbackedRows: false,
        baseline: withImportRows(),
      ),
      kase(
        'scoped: only the places beneath the scope are written',
        ['step2', 'inScope', 'idempotent'],
        clearDerived,
        scope: [_ra],
      ),
      kase(
        'step 3: counts, products and ranks written',
        ['step3', 'clean', 'idempotent'],
        (d) {
          scores(d);
          d.setFormField('$_req/REQS-SUM', 'total', '');
          d.setFormField('$_req/REQS-SUM', 'settled', '3');
        },
      ),
      kase(
        'step 3: a product written with the precision of its factors '
        '(0.7 × 3 = 2.1)',
        ['step3', 'precise', 'clean', 'idempotent'],
        (d) {
          scores(d);
          d.setFormField('$_rb/content', 'weight', '0.7');
          d.setFormField('$_rb/content', 'effort', '3');
          d.setFormField('$_req/REQS-SUM', 'settled', '3');
        },
      ),
      kase('a lookup without its row is left unresolved', [
        'derivedLookupMiss',
      ], (d) => d.removeListItem('BLU/REV-ITEM-LST-3')),
      kase(
        'a dry run writes nothing and answers the same changes',
        ['step2', 'unchanged'],
        clearDerived,
        dryRun: true,
      ),
      kase(
        'under review: every derived value written as marks, typed values '
        'and the copy included; a second run writes nothing',
        ['marked', 'step2', 'rowAdded', 'idempotent'],
        clearDerived,
        marked: true,
      ),
      kase(
        'under review: counts, products and ranks as typed marks',
        ['marked', 'step3', 'idempotent'],
        (d) {
          scores(d);
          d.setFormField('$_req/REQS-SUM', 'settled', '3');
        },
        marked: true,
      ),
      kase(
        'under review: a stale row proposed for deletion, not removed',
        ['marked', 'rowRemoved', 'idempotent'],
        (d) {
          const text = 'Exports never run with REQ-PURGE.';
          d.setFormField('$_ra/REQD', 'description', text);
          d.setContent('$_ra/REQAB', text);
        },
        marked: true,
      ),
      kase(
        'under review: a change inside fenced code cannot be marked and is '
        'left unmarkable',
        ['unmarkable'],
        (d) {
          const text = 'Exports run:\n\n```\nexport --all\n```';
          d.setFormField('$_ra/REQD', 'description', text);
          d.setContent('$_ra/REQAB', 'Exports run:\n\n```\nexport --some\n```');
        },
        marked: true,
      ),
    ],
  };
}

/// Whether the derive-case intent [token] holds in [e].
bool _deriveIntentHolds(String token, Map<String, dynamic> c) {
  final e = c['expect'] as Map<String, dynamic>;
  final first = e['first'] as Map<String, dynamic>;
  final second = e['second'] as Map<String, dynamic>;
  final changes = (first['changes'] as List).cast<Map<String, dynamic>>();
  bool unresolved(String code) =>
      (first['unresolved'] as List).any((u) => (u as Map)['code'] == code);
  return switch (token) {
    'nothing' => changes.isEmpty,
    'step1' => changes.any((x) => x['step'] == 1),
    'step2' => changes.any((x) => x['step'] == 2),
    'step3' => changes.any((x) => x['step'] == 3),
    'rowAdded' => changes.any((x) => x['kind'] == 'rowAdded'),
    'rowRemoved' => changes.any((x) => x['kind'] == 'rowRemoved'),
    'marked' => changes.any((x) => (x['new'] as String).contains('{')),
    'clean' => (e['findingsAfter'] as List).isEmpty,
    'idempotent' =>
      (second['changes'] as List).isEmpty &&
          jsonEncode(second['document']) == jsonEncode(first['document']),
    'unchanged' => jsonEncode(e['given']) == jsonEncode(c['state']),
    'unmarkable' => unresolved('unmarkable'),
    'derivedLookupMiss' => unresolved('derivedLookupMiss'),
    'derivedValueUnbacked' => unresolved('derivedValueUnbacked'),
    'missingRequiredField' => unresolved('missingRequiredField'),
    'inverseMissing' => (e['findingsAfter'] as List).any(
      (f) => (f as Map)['code'] == 'inverseMissing',
    ),
    'storedIds' => _addedRowsStoreIds(first),
    'sameAsMismatch' => (e['findingsAfter'] as List).any(
      (f) => (f as Map)['code'] == 'sameAsMismatch',
    ),
    'inScope' => changes.every((x) {
      final p = x['path'] as String;
      return (c['scope'] as List).any((s) => p == s || p.startsWith('$s/'));
    }),
    'precise' =>
      changes.isNotEmpty &&
          changes.every(
            (x) =>
                !RegExp(r'\d\.\d*(0000|9999)\d').hasMatch(x['new'] as String),
          ),
    _ => throw StateError('unknown intent token "$token"'),
  };
}

/// Every row the run added stores an id no position can mean (not
/// `<prefix><number>`).
bool _addedRowsStoreIds(Map<String, dynamic> first) {
  final added = [
    for (final x in (first['changes'] as List).cast<Map<String, dynamic>>())
      if (x['kind'] == 'rowAdded') x['path'] as String,
  ];
  final lists = (first['document'] as Map)['lists'] as Map;
  return added.isNotEmpty &&
      added.every((p) {
        final list = p.substring(0, p.lastIndexOf('-'));
        final id = ((lists[list] as Map?)?['ids'] as Map?)?[p] as String?;
        return id != null && !RegExp(r'-[0-9]+$').hasMatch(id);
      });
}

// ---------------------------------------------------------------------------
// The table `prefill_cases.json`
// ---------------------------------------------------------------------------

/// One prefill case: `prefill` run twice for the case's root (the second run
/// writes nothing), or its refusal; then the set's report after it.
Map<String, Object?> prefillCase(SpecModel model, Map<String, dynamic> c) {
  final set = SpecDocumentSet(model, _documentsFrom(c['documents'] as List));
  final pairs = (c['pairs'] as List?)?.cast<String>().toSet();
  Map<String, Object?> run() {
    try {
      return prefill(
        set,
        c['root'] as String,
        name: c['name_'] as String?,
        pairs: pairs,
        date: c['date'] as String?,
      ).toJson();
    } on SpecPrefillError catch (e) {
      return {'refused': e.code};
    }
  }

  final first = run();
  final second = run();
  final after = syncReport(set);
  return {
    'first': first,
    'second': second,
    'reportAfter': {
      'countsByCode': [
        for (final e in after.countsByCode().entries) [e.key, e.value],
      ],
      'notStartedPairs': after.notStartedPairs,
    },
  };
}

/// The table `prefill_cases.json`, its expectations computed live.
Map<String, Object?> buildPrefillCases(Map<String, dynamic> meta) {
  final model = SpecModel.fromJson(meta);

  Map<String, Object?> kase(
    String name,
    List<String> intent,
    String root,
    Map<String, SpecDocument> Function(Map<String, SpecDocument> base) pick, {
    String? docName,
    List<String>? pairs,
  }) {
    final c = <String, dynamic>{
      'name': name,
      'intent': intent,
      'root': root,
      if (docName != null) 'name_': docName,
      if (pairs != null) 'pairs': pairs,
      // The date the ids of rows the derivation adds carry.
      'date': '2026-11-24',
      'documents': _documentsJson(pick(_baseSet())),
    };
    return {...c, 'expect': prefillCase(model, jsonDecode(jsonEncode(c)))};
  }

  return {
    'model': 'links.meta.json',
    'cases': [
      kase(
        'a new Detail document from the Blueprint: its pairs copied with the '
            'elements\' stored ids, the derived places derived, the front matter '
            'left empty, the set agreeing after it',
        ['created', 'filled', 'derived', 'idempotent', 'agrees'],
        'DET',
        (b) => {'blueprint': b['blueprint']!, 'screens': b['screens']!},
        docName: 'detail',
      ),
      kase(
        'a new Screens document: the acceptance copied, the criteria beneath '
            'it (detailOnly there, and a pair of Detail) not',
        ['created', 'filled', 'idempotent'],
        'SCR',
        (b) => {'blueprint': b['blueprint']!, 'detail': b['detail']!},
        docName: 'screens',
      ),
      kase(
        'a pair whose anchor holds a value is skipped, the other filled',
        ['filled', 'skipped', 'idempotent'],
        'DET',
        (b) {
          final det = b['detail']!;
          det.removeValuesUnder('DET/criteria');
          return b;
        },
      ),
      kase(
        'the pairs filter: only the criteria; the requirements, not written, '
            'are a pair not started',
        ['created', 'filled', 'idempotent', 'agrees'],
        'DET',
        (b) => {'blueprint': b['blueprint']!},
        docName: 'detail',
        pairs: ['CRIT'],
      ),
      kase(
        'a set without the Blueprint is refused',
        ['noBlueprint'],
        'DET',
        (b) => {'screens': b['screens']!},
      ),
      kase(
        'the Blueprint\'s own root is refused',
        ['unknownRoot'],
        'BLU',
        (b) => {'blueprint': b['blueprint']!},
      ),
    ],
  };
}

/// Whether the prefill-case intent [token] holds in case [c].
bool _prefillIntentHolds(String token, Map<String, dynamic> c) {
  final e = c['expect'] as Map<String, dynamic>;
  final first = e['first'] as Map<String, dynamic>;
  final second = e['second'] as Map<String, dynamic>;
  return switch (token) {
    'created' => first['created'] == true,
    'filled' => (first['filledPairs'] as List? ?? const []).isNotEmpty,
    'skipped' => (first['skippedPairs'] as List? ?? const []).isNotEmpty,
    'derived' =>
      ((first['derived'] as Map?)?['changes'] as List? ?? const []).isNotEmpty,
    'idempotent' =>
      (second['filledPairs'] as List).isEmpty &&
          ((second['derived'] as Map)['changes'] as List).isEmpty &&
          jsonEncode(second['document']) == jsonEncode(first['document']),
    'agrees' => ((e['reportAfter'] as Map)['countsByCode'] as List).every(
      (x) => !'${(x as List)[0]}'.startsWith('shared'),
    ),
    'noBlueprint' || 'unknownRoot' => first['refused'] == token,
    _ => throw StateError('unknown intent token "$token"'),
  };
}

// ---------------------------------------------------------------------------
// The table `backfill_cases.json`
// ---------------------------------------------------------------------------

/// One backfill case: `backfill` run twice on the case's set (the second run
/// shows idempotence), or its refusal; then the set's report after it, and
/// the documents as the set holds them after both runs.
Map<String, Object?> backfillCase(SpecModel model, Map<String, dynamic> c) {
  model = _modelOf(model, c);
  final set = SpecDocumentSet(model, _documentsFrom(c['documents'] as List));
  final pairs = (c['pairs'] as List?)?.cast<String>().toSet();
  Map<String, Object?> run() {
    try {
      return backfill(
        set,
        pairs: pairs,
        path: c['path'] as String?,
        dryRun: c['dryRun'] as bool? ?? false,
        author: c['author'] as String?,
        date: c['date'] as String?,
      ).toJson();
    } on SpecBackfillError catch (e) {
      return {'refused': e.toJson()};
    }
  }

  final first = run();
  final second = run();
  final after = syncReport(set);
  return {
    'first': first,
    'second': second,
    'reportAfter': {
      'countsByCode': [
        for (final e in after.countsByCode().entries) [e.key, e.value],
      ],
      'clean': after.clean,
    },
    'given': _documentsJson({for (final n in set.names) n: set[n]!}),
  };
}

/// The table `backfill_cases.json`, its expectations computed live.
Map<String, Object?> buildBackfillCases(Map<String, dynamic> meta) {
  final model = SpecModel.fromJson(meta);

  Map<String, Object?> kase(
    String name,
    List<String> intent,
    void Function(Map<String, SpecDocument> docs)? edit, {
    List<String>? pairs,
    String? path,
    bool dryRun = false,
    bool som = false,
    bool withAuthor = true,
    List<String>? within,
    Map<String, SpecDocument> Function()? documents,
    bool deriveInputs = true,
  }) {
    final docs = documents?.call() ?? (som ? _uamCut() : _baseSet());
    edit?.call(docs);
    // The Phase 3 documents hold their own derived places, as documents of
    // record do: what a case leaves is backfill's, not a pending deriveFields
    // in the document it reads (sauvoc7). A document under review is left as
    // it is. Derived on the case's date: an added row's generated id carries
    // a date code, and the table must not change with the day it is built.
    const date = '2026-11-24';
    final m = som ? _som : model;
    final set = SpecDocumentSet(m, docs);
    for (final MapEntry(key: n, value: d) in docs.entries) {
      if (set.rootOf(n) == set.blueprintRoot) continue;
      if (!deriveInputs) break;
      if (SpecReviewAnnotations(d).list().isNotEmpty) continue;
      deriveFields(m, d, marked: false, at: date);
    }
    final c = <String, dynamic>{
      'name': name,
      'intent': intent,
      if (som) 'model': 'som',
      if (pairs != null) 'pairs': pairs,
      if (path != null) 'path': path,
      if (dryRun) 'dryRun': true,
      if (within != null) 'within': within,
      if (withAuthor) 'author': 'agent_spec_author',
      'date': date,
      'documents': _documentsJson(docs),
    };
    return {...c, 'expect': backfillCase(model, jsonDecode(jsonEncode(c)))};
  }

  void statusDone(Map<String, SpecDocument> d) =>
      d['detail']!.setFormField('$_det-1/content', 'status', 'done');
  void legalCriterion(Map<String, SpecDocument> d) {
    final c = d['detail']!.addListItem(
      'DET/criteria/CRIT-ITEM-LST',
      sectionId: 'CRIT-LEGAL',
    );
    d['detail']!.setFormField('$c/content', 'kind', 'legal');
    d['detail']!.setFormField('$c/content', 'text', 'Data stays in the EU.');
  }

  return {
    'model': 'links.meta.json',
    'cases': [
      // sauvoc11: the Phase 3 inputs are not derived beforehand, so backfill's
      // own derived copy adds the link rows. They come into the Blueprint as
      // link rows do, named by the element they name, without the copy's id;
      // the row the Blueprint derives itself carries an id dated by the run's
      // date (2026-11-24: `LNK-KX1`), whatever day the run is.
      kase(
        'a Phase 3 document not yet derived: the link row its derivation adds '
        'comes into the Blueprint, and the row the Blueprint derives carries '
        'an id dated by the run\'s date',
        ['elementAdded', 'idempotent'],
        (d) => d['detail']!.setFormField(
          '$_det-1/REQC',
          'conflictsWith',
          'REQ-PURGE, REQ-IMPORT',
        ),
        deriveInputs: false,
      ),
      kase(
        'link rows: a row the Blueprint holds only at the other end comes in '
        'with its values, the converse goes, a type follows the Phase 3 '
        'document; nothing is left',
        ['elementAdded', 'elementRemoved', 'value', 'idempotent', 'cleanAfter'],
        (d) {
          d['blueprint']!.removeListItem('$_ra/LNK-ITEM-LST-1');
          _linkRow(
            d['blueprint']!,
            '$_rb/LNK-ITEM-LST',
            'namedInText',
            'REQ-EXPORT',
          );
          d['detail']!.setFormField(
            '$_det-3/LNK-ITEM-LST-2/content',
            'description',
            'Purge needs the import first.',
          );
        },
      ),
      kase(
        'link rows: a second row that is the converse of a Phase 3 row of its '
        'type goes, the Phase 3 row comes in; nothing is left (uamsau6)',
        ['elementRemoved', 'elementAdded', 'idempotent', 'cleanAfter'],
        (d) {
          _linkRow(
            d['blueprint']!,
            '$_ra/LNK-ITEM-LST',
            'prerequisite',
            'REQ-IMPORT',
            'Exports read the presets the import wrote.',
          );
          _linkRow(
            d['detail']!,
            '$_det-2/LNK-ITEM-LST',
            'prerequisite',
            'REQ-EXPORT',
            'Imports run first; from REQ-EXPORT\'s side: Exports read the '
                'presets the import wrote.',
          );
        },
      ),
      kase(
        'link rows: a converse saying more than its near end stays, left for '
        'the agent',
        ['agent', 'idempotent'],
        (d) => _linkRow(
          d['blueprint']!,
          '$_rb/LNK-ITEM-LST',
          'prerequisite',
          'REQ-EXPORT',
          'Exports read the presets the import wrote, so the import comes '
              'first.',
        ),
      ),
      kase(
        'link rows: a row only the Blueprint holds, at neither end of the '
        'Phase 3 document, stays, left for the agent',
        ['agent', 'idempotent'],
        // The rows between REQ-IMPORT and REQ-PURGE, at both ends: no
        // derivation of the Detail gives them back (a generated row would
        // come back, and the Detail is compared as derived).
        (d) => d['detail']!
          ..removeListItem('$_det-3/LNK-ITEM-LST-2')
          ..removeListItem('$_det-2/LNK-ITEM-LST-1'),
      ),
      kase(
        'the real model: the cut of Tom UAM\'s requirements in its shapes '
        'is brought level with the RSP, a revision entry naming FRE; the '
        'dependency rows only the RSP holds, at neither end of the '
        'Blueprint, are left for the agent (uamsau4)',
        [
          'value',
          'elementAdded',
          'revision',
          'derived',
          'mayBeAdded',
          'agent',
          'idempotent',
        ],
        _uamShapes,
        som: true,
      ),
      kase(
        'the real model: a write whose YAML reads back as itself — an '
        'element only in the Blueprint, at the head of its list, left for '
        'the agent while the one only in the RSP comes in, the feature–stage '
        'matrix\'s stages derived from its features\' target stages, the '
        'acceptance-criteria summary kept in its own words, every list '
        'numbered <list>-1 … <list>-n',
        [
          'agent',
          'elementAdded',
          'derived',
          'positional',
          'stagesDerived',
          'summaryKept',
          'idempotent',
        ],
        (d) {
          _uamShapes(d);
          _uamStagesAndSummary(d);
        },
        som: true,
      ),
      kase(
        'the real model: a scalar list of a pair (IA-GLOB-LST) brought level '
        'with the Experience Design Specification, element by element',
        ['value', 'elementAdded', 'revision', 'idempotent', 'cleanAfter'],
        null,
        som: true,
        documents: _xdsScalarList,
      ),
      kase(
        'the real model: reference fields with an inverse end the Phase 3 '
        'documents name at one end only — inside one document (a design goal '
        'naming a principle) and across two (a use case naming a '
        'requirement) — are compared as derived, so the Blueprint\'s own '
        'derivation is what the next run finds; the link across two '
        'documents is left for the agent (04_sau17)',
        ['value', 'revision', 'derived', 'agent', 'idempotent'],
        null,
        som: true,
        documents: _uamInverseEnds,
      ),
      kase(
        'a @SameAs copy holding its holder\'s criteria in another '
        'order is written in its holder\'s order when the run writes '
        '(04_sau16)',
        ['value', 'derived', 'copyInHolderOrder', 'idempotent'],
        (d) {
          final bp = d['blueprint']!;
          bp.moveListItem(model, bp.listItems(_copy).last, 0);
          statusDone(d);
        },
      ),
      kase('a set that agrees: nothing written, no revision entry', [
        'nothing',
      ], null),
      kase(
        'a differing enum value: the Phase 3 value written, plainly, with a '
        'revision entry naming the pair',
        ['value', 'revision', 'idempotent', 'cleanAfter'],
        statusDone,
      ),
      kase(
        'a typed value and a headline the Phase 3 document changed',
        ['value', 'idempotent', 'cleanAfter'],
        (d) {
          d['detail']!.setFormField('$_det-1/content', 'weight', '2.5');
          d['detail']!.setHeadline('$_det-1', 'Export presets and profiles');
        },
      ),
      kase('a value the Blueprint leaves empty is filled', [
        'value',
        'idempotent',
        'cleanAfter',
      ], (d) => d['blueprint']!.setFormField('$_rb/REQD', 'description', '')),
      kase(
        'a text value whose Blueprint text says more is left for the agent, '
        'never overwritten',
        ['agent', 'nothing'],
        (d) => d['blueprint']!.setFormField(
          '$_rb/REQC',
          'constraints',
          'Bounded by REQ-PURGE; an import waits for a running purge.',
        ),
      ),
      kase(
        'a value only the Blueprint fills is left for the agent, never cleared',
        ['agent', 'nothing'],
        (d) => d['detail']!.setFormField('$_det-3/REQD', 'description', ''),
      ),
      kase(
        'a value differing in notation only is written as the Phase 3 '
        "document's",
        ['value', 'idempotent', 'cleanAfter'],
        (d) {
          d['blueprint']!.setFormField(
            '$_rb/REQC',
            'constraints',
            'Bounded by REQ-PURGE (C5.1).',
          );
          d['detail']!.setFormField(
            '$_det-2/REQC',
            'constraints',
            'Bounded by [REQ-PURGE](#REQ-PURGE) (-> C5.1).',
          );
        },
      ),
      kase(
        'an element only in the Phase 3 document is added after its nearest '
        'preceding neighbour, with its shared values and its stored id; its '
        'detailOnly rationale stays behind; the derived count follows',
        ['elementAdded', 'derived', 'idempotent'],
        (d) {
          final det = d['detail']!;
          final x = det.addListItem(
            'DET/requirements/REQ-ITEM-LST',
            sectionId: 'REQ-PRESETS',
          );
          det.setHeadline(x, 'Presets');
          det.setFormField('$x/content', 'status', 'draft');
          det.setFormField('$x/REQD', 'description', 'Presets are kept.');
          det.setFormField('$x/REQX', 'rationale', 'Only in Detail.');
          det.moveListItem(model, x, 1);
        },
      ),
      kase(
        'an element only in the Blueprint is left for the agent, never removed',
        ['agent', 'nothing'],
        (d) {
          final k = d['blueprint']!.addListItem(
            '$_req/keyRequirements/KEY-ITEM-LST',
          );
          d['blueprint']!.setFormField(
            '$k/content',
            'requirementRef',
            'REQ-IMPORT',
          );
          d['blueprint']!.setFormField('$k/content', 'title', 'Import');
        },
      ),
      kase(
        'an id only the Blueprint names in a subset reference field is left '
        'for the agent',
        ['agent', 'nothing'],
        (d) => d['blueprint']!.setFormField(
          '$_ra/REQT',
          'relatedScreens',
          'SCRN-LOGIN, SCRN-OLD',
        ),
      ),
      kase('a heldHere value the documents disagree on is left for the agent', [
        'heldHere',
        'nothing',
      ], (d) => d['detail']!.setFormField('$_det-1/content', 'owner', 'bo')),
      kase(
        'under subset, elements that may be added are left',
        ['mayBeAdded', 'nothing'],
        (d) {
          final c = d['detail']!.addListItem(
            'DET/criteria/CRIT-ITEM-LST',
            sectionId: 'CRIT-NEW',
          );
          d['detail']!.setFormField('$c/content', 'kind', 'quality');
          d['detail']!.setFormField(
            '$_det-1/REQT',
            'relatedScreens',
            'SCRN-LOGIN, SCRN-HOME',
          );
        },
      ),
      kase(
        'a finding across two documents is left for the agent',
        ['agent', 'nothing'],
        (d) => d['screens']!.setFormField(
          'SCR/SCRN-ITEM-LST-1/content',
          'relatedRequirements',
          '',
        ),
      ),
      kase(
        'a pair the Phase 3 document has not written yet leaves the Blueprint '
        'as it is',
        ['nothing'],
        (d) => d['detail']!.removeValuesUnder('DET/criteria'),
      ),
      kase(
        'a set holding an inline mark is refused, the place named',
        ['setHasMarks'],
        (d) => d['detail']!.setFormField(
          '$_det-2/REQD',
          'description',
          'Imports {++all ++}files.',
        ),
      ),
      kase(
        'a set holding a comment block is refused',
        ['setHasMarks'],
        (d) => d['blueprint']!.setFormField(
          '$_rc/REQD',
          'description',
          'Purges old data.\n\n> ⬆️ **C-1** (ana): which data?',
        ),
      ),
      kase(
        'a dry run writes a copy: the set unchanged, the same changes '
        'answered',
        ['value', 'unchanged'],
        statusDone,
        dryRun: true,
      ),
      kase(
        'scoped to one pair, another pair\'s finding is left alone, and so '
        'are the derived places outside the pair (the summary\'s copy of the '
        'criteria)',
        ['elementAdded', 'within'],
        (d) {
          statusDone(d);
          legalCriterion(d);
        },
        pairs: ['CRIT'],
        within: ['BLU/acceptance/criteria/', 'BLU/RVENT-REVS-LST-'],
      ),
      kase(
        'scoped to a path, only the places beneath it, derived places included',
        ['value', 'within'],
        (d) {
          statusDone(d);
          legalCriterion(d);
          d['blueprint']!.setFormField('$_req/REQS-SUM', 'total', '');
        },
        path: 'BLU/requirements/REQ-ITEM-LST-1',
        within: ['BLU/requirements/REQ-ITEM-LST-1/', 'BLU/RVENT-REVS-LST-'],
      ),
      kase(
        'a run naming no author: the revision entry names the backfill and '
        'keeps the author of the entry before it',
        ['value', 'revision', 'authorKept', 'idempotent'],
        statusDone,
        withAuthor: false,
      ),
      kase(
        'an id a derived reference list names and no row gives stays in it '
        'and no row is proposed for it (the derivation after the levelling)',
        ['value', 'unbackedKept', 'idempotent'],
        (d) {
          statusDone(d);
          // REQ-A's conflicts: REQ-PURGE (its row) and REQ-IMPORT (no row).
          d['blueprint']!.setFormField(
            '$_ra/REQC',
            'conflictsWith',
            'REQ-PURGE, REQ-IMPORT',
          );
        },
      ),
    ],
  };
}

/// Whether the backfill-case intent [token] holds in case [c].
bool _backfillIntentHolds(String token, Map<String, dynamic> c) {
  final e = c['expect'] as Map<String, dynamic>;
  final first = e['first'] as Map<String, dynamic>;
  final second = e['second'] as Map<String, dynamic>;
  final changes = (first['changes'] as List? ?? const [])
      .cast<Map<String, dynamic>>();
  final left = (first['left'] as List? ?? const [])
      .cast<Map<String, dynamic>>();
  return switch (token) {
    'nothing' => first['refused'] == null && changes.isEmpty,
    'value' ||
    'elementAdded' ||
    'elementRemoved' ||
    'revision' ||
    'derived' => changes.any((x) => x['kind'] == token),
    'heldHere' ||
    'mayBeAdded' ||
    'agent' => left.any((x) => x['reason'] == token),
    'setHasMarks' =>
      (first['refused'] as Map?)?['code'] == 'setHasMarks' &&
          ((first['refused'] as Map)['places'] as List).isNotEmpty,
    'idempotent' => (second['changes'] as List).isEmpty,
    'unchanged' => jsonEncode(e['given']) == jsonEncode(c['documents']),
    'positional' => _blueprintPositional(e),
    'copyInHolderOrder' => _copyInHolderOrder(e),
    'stagesDerived' => _stagesDerived(e),
    'summaryKept' => _summaryKept(e),
    'within' =>
      changes.isNotEmpty &&
          changes.every(
            (x) => (c['within'] as List).any(
              (s) => (x['path'] as String).startsWith(s as String),
            ),
          ),
    'authorKept' => _revisionAuthors(e).last == _revisionAuthors(e).first,
    'unbackedKept' => _blueprintValue(
      e,
      '$_ra/REQC',
      'conflictsWith',
    ).contains('REQ-IMPORT'),
    'cleanAfter' => (e['reportAfter'] as Map)['clean'] == true,
    _ => throw StateError('unknown intent token "$token"'),
  };
}

/// The Blueprint after the case: every list numbered `<list>-1 … <list>-n`
/// with its counter at n, and its YAML reading back as itself.
bool _blueprintPositional(Map<String, dynamic> e) {
  final given = (e['given'] as List).cast<List>();
  final bp = given.firstWhere((g) => '${g[0]}'.contains('.sbp.'))[1] as Map;
  for (final MapEntry(key: list, value: spec) in (bp['lists'] as Map).entries) {
    final items = ((spec as Map)['items'] as List).cast<String>();
    if (spec['seq'] != items.length) return false;
    for (var i = 0; i < items.length; i++) {
      if (items[i] != '$list-${i + 1}') return false;
    }
  }
  final doc = SpecDocument()..loadJson(bp);
  final tree = buildSomMetaTree(_som, rootType: 'D00SolutionBlueprint');
  final again = SpecDocumentYaml.decode(
    SpecDocumentYaml.encode(document: doc, tree: tree, modelVersion: '1.0'),
    tree,
  ).document;
  return jsonEncode(again.toJson()) == jsonEncode(doc.toJson());
}

/// The acceptance criteria's copy holds its holder's ids, in its order.
/// The authors of the Blueprint's revision entries after the case, oldest
/// first.
List<String> _revisionAuthors(Map<String, dynamic> e) {
  final given = (e['given'] as List).cast<List>();
  final bp = SpecDocument()
    ..loadJson(
      given.firstWhere((g) => '${g[0]}'.contains('blueprint'))[1] as Map,
    );
  return [
    for (final i in bp.listItems('BLU/RVENT-REVS-LST'))
      bp.formField('$i/content', 'author') ?? '',
  ];
}

/// A form field of the Blueprint after the case.
String _blueprintValue(Map<String, dynamic> e, String path, String field) {
  final given = (e['given'] as List).cast<List>();
  final bp = SpecDocument()
    ..loadJson(
      given.firstWhere((g) => '${g[0]}'.contains('blueprint'))[1] as Map,
    );
  return bp.formField(path, field) ?? '';
}

bool _copyInHolderOrder(Map<String, dynamic> e) {
  final given = (e['given'] as List).cast<List>();
  final bp = given.firstWhere((g) => '${g[0]}' == 'blueprint')[1] as Map;
  final lists = bp['lists'] as Map;
  List<String> ids(String list) {
    final spec = lists[list] as Map?;
    if (spec == null) return const [];
    final stored = (spec['ids'] as Map?) ?? const {};
    return [for (final i in spec['items'] as List) '${stored[i]}'];
  }

  final holder = ids(_holder);
  return holder.isNotEmpty && jsonEncode(ids(_copy)) == jsonEncode(holder);
}

/// The real model's Blueprint after the case.
SpecDocument _givenUamBlueprint(Map<String, dynamic> e) {
  final given = (e['given'] as List).cast<List>();
  return SpecDocument()
    ..loadJson(given.firstWhere((g) => '${g[0]}'.contains('.sbp.'))[1] as Map);
}

/// Every feature–stage matrix entry carries the target stage of the feature
/// it names.
bool _stagesDerived(Map<String, dynamic> e) {
  final bp = _givenUamBlueprint(e);
  final stageOf = {
    for (final f in bp.listItems('$_uamFeatures/FPE-ITEM-LST'))
      bp.itemSectionId(f): bp.formField('$f/FESTAS', 'targetStage') ?? '',
  };
  final rows = bp.listItems('$_uamMatrix/FSM-ITEM-LST');
  return rows.isNotEmpty &&
      rows.every((r) {
        final stage = bp.formField('$r/content', 'stage') ?? '';
        return stage.isNotEmpty &&
            stage == stageOf[bp.formField('$r/content', 'featureId')];
      });
}

/// The acceptance-criteria summary keeps the texts it was given.
bool _summaryKept(Map<String, dynamic> e) {
  final bp = _givenUamBlueprint(e);
  return jsonEncode([
        for (final i in bp.listItems('$_uamSummary/ACSUM-ITEM-LST'))
          bp.formField('$i/content', 'summary'),
      ]) ==
      jsonEncode([for (final (_, s) in _uamCriteria.reversed) _uamShort(s)]);
}

// ---------------------------------------------------------------------------
// The table `document_set_cases.json`
// ---------------------------------------------------------------------------

/// [into] gains every value of [from] beneath [src], moved beneath [dst].
void _copyTree(SpecDocument from, String src, SpecDocument into, String dst) {
  String move(String path) => path == src
      ? dst
      : path.startsWith('$src/')
      ? '$dst${path.substring(src.length)}'
      : path;
  bool under(String path) => path == src || path.startsWith('$src/');
  final a = from.toJson();
  final b = into.toJson();
  for (final store in ['content', 'forms', 'headlines']) {
    final target = <String, Object?>{
      ...?(b[store] as Map?)?.cast<String, Object?>(),
    };
    (a[store] as Map? ?? {}).forEach((k, v) {
      if (under(k as String)) target[move(k)] = v;
    });
    if (target.isNotEmpty) b[store] = target;
  }
  final lists = <String, Object?>{
    ...?(b['lists'] as Map?)?.cast<String, Object?>(),
  };
  (a['lists'] as Map? ?? {}).forEach((k, v) {
    if (!under(k as String)) return;
    final l = v as Map;
    lists[move(k)] = {
      'seq': l['seq'],
      'items': [for (final i in l['items'] as List) move(i as String)],
      if (l['ids'] != null)
        'ids': {
          for (final e in (l['ids'] as Map).entries)
            move(e.key as String): e.value,
        },
    };
  });
  if (lists.isNotEmpty) b['lists'] = lists;
  into.loadJson(b);
}

/// The base set: the Blueprint of the validation table, the Detail
/// document holding its requirements and criteria, and the Screens document
/// holding the one screen the Blueprint names and the acceptance. Every
/// shared place agrees; the places only Detail and Screens carry
/// (`detailOnly`) differ, and are not compared.
Map<String, SpecDocument> _baseSet() {
  final blu = _baseBlueprint();
  final det = SpecDocument();
  _copyTree(blu, 'BLU/requirements', det, 'DET/requirements');
  _copyTree(blu, 'BLU/acceptance/criteria', det, 'DET/criteria');
  // Only Detail carries a requirement's rationale (detailOnly REQX).
  det.setFormField(
    'DET/requirements/REQ-ITEM-LST-1/REQX',
    'rationale',
    'Presets save the export settings once.',
  );
  final scr = SpecDocument();
  final screen = scr.addListItem('SCR/SCRN-ITEM-LST', sectionId: 'SCRN-LOGIN');
  scr.setHeadline(screen, 'Login');
  scr.setFormField('$screen/content', 'purpose', 'Sign in.');
  scr.setFormField('$screen/content', 'relatedRequirements', 'REQ-EXPORT');
  scr.setFormField('SCR/acceptance/content', 'owner', 'quality team');
  // The criteria under the Screens' acceptance are detailOnly there.
  final c = scr.addListItem(
    'SCR/acceptance/criteria/CRIT-ITEM-LST',
    sectionId: 'CRIT-UX',
  );
  scr.setFormField('$c/content', 'text', 'Every screen is reachable by key.');
  return {'blueprint': blu, 'detail': det, 'screens': scr};
}

/// The canonical form of a set's documents: `[[name, state], …]`.
List<Object?> _documentsJson(Map<String, SpecDocument> docs) => [
  for (final e in docs.entries) [e.key, e.value.toJson()],
];

Map<String, SpecDocument> _documentsFrom(List<dynamic> json) => {
  for (final e in json)
    (e as List)[0] as String: SpecDocument()..loadJson(e[1] as Map),
};

/// One construction case: the set built (from fragments when [fragments]),
/// answered as its pairs and roots, or the refusal.
Map<String, Object?> setConstructionCase(
  SpecModel model,
  Map<String, dynamic> c,
) {
  final docs = _documentsFrom(c['documents'] as List);
  try {
    final set = c['fragments'] == true
        ? SpecDocumentSet.fromFragments(model, docs)
        : SpecDocumentSet(model, docs);
    return {
      'blueprintRoot': set.blueprintRoot,
      'names': set.names,
      'roots': set.roots.toList(),
      'missingRoots': set.missingRoots,
      'pairs': [for (final p in set.pairs) p.toJson()],
    };
  } on SpecDocumentSetError catch (e) {
    return {'refused': e.toJson()};
  }
}

/// The real model (`tom_som_dart_v0/meta/`), which a case naming
/// `"model": "som"` runs against.
final SpecModel _som = SpecModel.fromJson(
  jsonDecode(
        File(
          '${Directory.current.path}/../tom_som_dart_v0/meta/spec_model.meta.json',
        ).readAsStringSync(),
      )
      as Map<String, dynamic>,
);

/// The model a case runs against: the fixture, or the real one.
SpecModel _modelOf(SpecModel fixture, Map<String, dynamic> c) =>
    c['inline'] is Map
    ? SpecModel.fromJson(c['inline'] as Map<String, dynamic>)
    : c['model'] == 'som'
    ? _som
    : fixture;

/// The cut of Tom UAM's requirements in the corpus
/// (`uam_requirements_cut.json`): the Blueprint's and the Requirements
/// Specification's two functional requirements, as stores.
Map<String, SpecDocument> _uamCut() {
  final cut =
      jsonDecode(
            File(
              '${Directory.current.path}/../tom_som_conformance/corpus/'
              'uam_requirements_cut.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  return {
    'tom_uam.sbp.tomspecs.yaml': SpecDocument()
      ..loadJson(cut['blueprint'] as Map),
    'tom_uam.rsp.tomspecs.yaml': SpecDocument()..loadJson(cut['rsp'] as Map),
  };
}

const _uamFr = 'SBP/introductionAndScope/requirements/functionalRequirements';

/// The cut in Tom UAM's measured shapes (part-operations, Context): a status
/// drifted between the two (the 95), a requirement only in the Requirements
/// Specification, `relatedScreens` broken on both sides under `subset` (the
/// 12), a value only the Blueprint fills (the 17), and a drift in
/// whitespace only.
void _uamShapes(Map<String, SpecDocument> d) {
  final bp = d['tom_uam.sbp.tomspecs.yaml']!;
  final rsp = d['tom_uam.rsp.tomspecs.yaml']!;
  const item = '$_uamFr/FRE-REQU-LST-1';
  const rspItem = 'RSP/functionalRequirements/FRE-REQU-LST-1';
  bp.setFormField('$item/content', 'status', 'proposed');
  bp.removeListItem('$_uamFr/FRE-REQU-LST-2');
  final screens = bp.formField('$item/traceability/RETRAR', 'relatedScreens')!;
  bp.setFormField(
    '$item/traceability/RETRAR',
    'relatedScreens',
    '$screens, SCREN-ITEM-OLD',
  );
  rsp.setFormField(
    '$rspItem/traceability/RETRAR',
    'relatedScreens',
    '${rsp.formField('$rspItem/traceability/RETRAR', 'relatedScreens')}, '
        'SCREN-ITEM-NEW',
  );
  rsp.setFormField('$rspItem/FRED', 'category', '');
  bp.setFormField(
    '$item/FRED',
    'description',
    '${bp.formField('$item/FRED', 'description')}  ',
  );
}

const _uamHolder =
    'SBP/qualityAndAcceptanceModel/deliveryAcceptance/acceptancePlan/'
    'acceptanceCriteria/DACEN-ITEM-LST';
const _uamSummary =
    'SBP/qualityAndAcceptanceModel/systemQualityGoals/acceptanceCriteria';
const _uamPlan = 'SBP/deliveryTransitionAndRollout/systemStagePlan';
const _uamFeatures = '$_uamPlan/featurePrioritization/featurePriorityRegister';
const _uamMatrix = '$_uamPlan/featurePrioritization/featureStageMatrix';

/// A criterion in short: its first three words.
String _uamShort(String text) => text.split(' ').take(3).join(' ');

const _uamCriteria = [
  ('SELF-SERVICE-TENANT', 'A tenant is set up without the vendor.'),
  ('AUDIT-ANSWER', 'An auditor answers who could do what, when.'),
  ('NO-LOCKOUT', 'No administrator locks the tenant out.'),
];

/// Tom UAM's Blueprint in the shape whose backfill could not be written
/// (04_sau16), with a stage plan: a requirement only the Blueprint holds sits
/// at the head of its list, which backfill leaves for the agent while it adds
/// the requirement only the RSP holds; the features name their target stages
/// and the feature–stage matrix names the features without their stages,
/// which `deriveFields` writes from each feature (DEP-33); the
/// acceptance-criteria summary names each criterion in its own words, in
/// another order. Before positional numbering the result held paths its YAML
/// does not (`…-LST-4` … for a list of three).
void _uamStagesAndSummary(Map<String, SpecDocument> d) {
  final bp = d['tom_uam.sbp.tomspecs.yaml']!;
  for (final (id, text) in _uamCriteria) {
    final h = bp.addListItem(_uamHolder, sectionId: 'DACEN-ITEM-$id');
    bp.setFormField('$h/content', 'criterion', text);
  }
  for (final (id, text) in _uamCriteria.reversed) {
    final s = bp.addListItem('$_uamSummary/ACSUM-ITEM-LST');
    bp.setFormField('$s/content', 'criterionId', 'DACEN-ITEM-$id');
    bp.setFormField('$s/content', 'summary', _uamShort(text));
  }
  for (final s in ['STAGE-STAG-MVP', 'STAGE-STAG-GA']) {
    bp.addListItem('$_uamPlan/STAGE-STAG-LST', sectionId: s);
  }
  for (final (f, stage) in [
    ('FPE-ITEM-LOGIN', 'STAGE-STAG-MVP'),
    ('FPE-ITEM-AUDIT', 'STAGE-STAG-GA'),
  ]) {
    final item = bp.addListItem('$_uamFeatures/FPE-ITEM-LST', sectionId: f);
    bp.setFormField('$item/FESTAS', 'targetStage', stage);
    final row = bp.addListItem('$_uamMatrix/FSM-ITEM-LST');
    bp.setFormField('$row/content', 'featureId', f);
  }
  final only = bp.addListItem(
    '$_uamFr/FRE-REQU-LST',
    sectionId: 'FRE-REQU-ONLY-IN-BLUEPRINT',
  );
  bp.setFormField('$only/FRED', 'description', 'Only the Blueprint names it.');
  bp.moveListItem(_som, only, 0);
}

/// Tom UAM's Blueprint and Experience Design Specification in the shape that
/// crashed `syncReport` (`IA-GLOB-LST`, a scalar list of the `SCRDZ` pair:
/// its items were keyed without `[ID]`): the global navigation entries, two
/// in the Blueprint, three in the Experience Design Specification, the second
/// one reworded.
Map<String, SpecDocument> _xdsScalarList() {
  SpecDocument doc(String anchor, List<String> entries) {
    final d = SpecDocument();
    for (final e in entries) {
      final item = d.addListItem('$anchor/informationArchitecture/IA-GLOB-LST');
      d.setContent(item, e);
    }
    return d;
  }

  return {
    'tom_uam.sbp.tomspecs.yaml': doc(
      'SBP/experienceAndInterfaceDesign/experienceCodeSpecs/screens',
      ['Tenants', 'Users'],
    ),
    'tom_uam.xds.tomspecs.yaml': doc('XDS/screens', [
      'Tenants',
      'Users and groups',
      'Audit',
    ]),
  };
}

/// Reference fields with an `inverseOf` end in Tom UAM's shapes, each named
/// at one end only in the Phase 3 documents (04_sau17): inside one document,
/// the Experience Design Specification's design goal names a principle that
/// does not name it back; across two, the Interaction Scenarios' use case
/// names a requirement whose Requirements Specification entry names no use
/// case. The Blueprint holds both ends of both in one document, and its
/// values are older: the goal names no principle and the use case no
/// requirement.
Map<String, SpecDocument> _uamInverseEnds() {
  const fr = 'introductionAndScope/requirements/functionalRequirements';
  const inen =
      'targetOperatingModelConcept/processStepsAndActorInteractions/'
      'interactionCatalog';
  const vision = 'experienceAndInterfaceDesign/designFollowUp/designVision';
  void requirement(SpecDocument d, String list) {
    final r = d.addListItem('$list/FRE-REQU-LST', sectionId: 'FRE-REQU-AUDIT');
    d.setHeadline(r, 'Audit trail');
  }

  void useCase(SpecDocument d, String list, String? requirements) {
    final u = d.addListItem(
      '$list/INEN-INTE-LST',
      sectionId: 'INEN-INTE-UC-01',
    );
    d.setHeadline(u, 'Review the audit trail');
    if (requirements != null) {
      d.setFormField('$u/INTR', 'relatedRequirements', requirements);
    }
  }

  void design(SpecDocument d, String list, String? principles) {
    final p = d.addListItem(
      '$list/designPrinciples/DPEN-ITEM-LST',
      sectionId: 'DPEN-ITEM-PLAIN',
    );
    d.setHeadline(p, 'Plain language');
    final g = d.addListItem(
      '$list/designGoals/DGOEN-ITEM-LST',
      sectionId: 'DGOEN-ITEM-CALM',
    );
    d.setHeadline(g, 'Calm');
    if (principles != null) {
      d.setFormField('$g/content', 'relatedPrinciples', principles);
    }
  }

  final sbp = SpecDocument();
  requirement(sbp, 'SBP/$fr');
  useCase(sbp, 'SBP/$inen', null);
  design(sbp, 'SBP/$vision', null);
  final rsp = SpecDocument();
  requirement(rsp, 'RSP/functionalRequirements');
  final isc = SpecDocument();
  useCase(isc, 'ISC/interactionCatalog', 'FRE-REQU-AUDIT');
  final xds = SpecDocument();
  design(xds, 'XDS/designVision', 'DPEN-ITEM-PLAIN');
  return {
    'tom_uam.sbp.tomspecs.yaml': sbp,
    'tom_uam.rsp.tomspecs.yaml': rsp,
    'tom_uam.isc.tomspecs.yaml': isc,
    'tom_uam.xds.tomspecs.yaml': xds,
  };
}

/// One report case: `syncReport` over the documents, optionally scoped.
Map<String, Object?> setReportCase(SpecModel model, Map<String, dynamic> c) {
  model = _modelOf(model, c);
  final set = SpecDocumentSet(model, _documentsFrom(c['documents'] as List));
  final pairs = (c['pairs'] as List?)?.cast<String>().toSet();
  return syncReport(set, pairs: pairs).toJson();
}

/// One rename case: `renameId`, answered as its changes and the report after
/// it, or the documents that refused it.
Map<String, Object?> setRenameCase(SpecModel model, Map<String, dynamic> c) {
  final set = SpecDocumentSet(model, _documentsFrom(c['documents'] as List));
  try {
    final changes = renameId(set, c['from'] as String, c['to'] as String);
    final after = syncReport(set);
    return {
      'changes': [for (final x in changes) x.toJson()],
      'cleanAfter': after.clean,
      'findingsAfter': after.findings.where((f) => !f.isInfo).length,
    };
  } on SpecRenameError catch (e) {
    return {'refused': e.documents};
  }
}

/// A small inline model whose synced class is reached twice in the
/// Blueprint and once in its document: the positions cannot be paired.
Map<String, dynamic> _unpairableMeta() => {
  'metaSchemaVersion': 1,
  'modelVersion': 1,
  'modelVersionLabel': 'links-unpairable-1.0',
  'generatedAt': '2026-11-24T08:00:00.000000Z',
  'classCount': 3,
  'rootCount': 2,
  'roots': [
    {'type': 'Mini', 'title': 'Mini', 'sectionId': 'MINI'},
    {'type': 'MiniDetail', 'title': 'Mini Detail', 'sectionId': 'MDET'},
  ],
  'classes': {
    'Mini': _cls(
      'Mini',
      'MINI',
      [_complex('first', 'Part'), _complex('second', 'Part')],
      annotations: [
        _a('Document', {'name': 'Mini', 'description': 'two positions'}),
      ],
    ),
    'MiniDetail': _cls(
      'MiniDetail',
      'MDET',
      [_complex('part', 'Part')],
      annotations: [
        _a('Document', {
          'name': 'Mini Detail',
          'description': 'one position',
          'basedOn': ['Mini'],
        }),
      ],
    ),
    'Part': _cls(
      'Part',
      'PART',
      [
        _form('content', null, [_ff('note', 'String')]),
      ],
      annotations: [
        _a('DetailedIn', {'target': 'MiniDetail'}),
        _a('SyncedWith', {
          'document': 'MiniDetail',
          'detailOnly': <String>[],
          'heldHere': <String>[],
          'relations': <Object?>[],
        }),
      ],
    ),
  },
};

/// A link row added to [list] in [doc]: its type, the id it names, and an
/// optional description.
String _linkRow(
  SpecDocument doc,
  String list,
  String type,
  String ref, [
  String description = '',
]) {
  final r = doc.addListItem(list);
  doc.setFormField('$r/content', 'linkType', type);
  if (description.isNotEmpty) {
    doc.setFormField('$r/content', 'description', description);
  }
  doc.setFormField('$r/LNK-REF', 'ref', ref);
  return r;
}

const _det = 'DET/requirements/REQ-ITEM-LST';

/// The table `document_set_cases.json`, its expectations computed live.
Map<String, Object?> buildDocumentSetCases(Map<String, dynamic> meta) {
  final model = SpecModel.fromJson(meta);

  Map<String, Object?> construct(
    String name,
    List<String> intent,
    Map<String, SpecDocument> docs, {
    bool fragments = false,
    Map<String, dynamic>? inline,
  }) {
    final c = <String, dynamic>{
      'name': name,
      'intent': intent,
      if (inline != null) 'meta': inline,
      if (fragments) 'fragments': true,
      'documents': _documentsJson(docs),
    };
    final m = inline == null ? model : SpecModel.fromJson(inline);
    return {...c, 'expect': setConstructionCase(m, jsonDecode(jsonEncode(c)))};
  }

  Map<String, Object?> report(
    String name,
    List<String> intent,
    void Function(Map<String, SpecDocument> docs)? edit, {
    List<String>? pairs,
  }) {
    final docs = _baseSet();
    edit?.call(docs);
    final c = <String, dynamic>{
      'name': name,
      'intent': intent,
      if (pairs != null) 'pairs': pairs,
      'documents': _documentsJson(docs),
    };
    return {...c, 'expect': setReportCase(model, jsonDecode(jsonEncode(c)))};
  }

  Map<String, Object?> rename(
    String name,
    List<String> intent,
    String from,
    String to,
  ) {
    final c = <String, dynamic>{
      'name': name,
      'intent': intent,
      'from': from,
      'to': to,
      'documents': _documentsJson(_baseSet()),
    };
    return {...c, 'expect': setRenameCase(model, jsonDecode(jsonEncode(c)))};
  }

  final base = _baseSet();
  SpecDocument part(SpecDocument d, String keep) {
    final j = d.toJson();
    bool k(String p) => p == keep || p.startsWith('$keep/');
    for (final store in ['content', 'forms', 'headlines']) {
      (j[store] as Map?)?.removeWhere((key, _) => !k(key as String));
    }
    (j['lists'] as Map?)?.removeWhere((key, _) => !k(key as String));
    return SpecDocument()..loadJson(j);
  }

  final projection = SpecDocument()
    ..setFormField('PRJ/requirements/REQS-SUM', 'total', '0');
  final twoRoots = _baseBlueprint()
    ..setFormField('DET/requirements/REQS-SUM', 'total', '0');
  final overlapA = part(_baseBlueprint(), 'BLU/requirements');
  final overlapB = part(_baseBlueprint(), 'BLU/requirements');
  final mini = SpecDocument()..setFormField('MINI/first/content', 'note', 'a');

  return {
    'model': 'links.meta.json',
    'construction': [
      construct('the base set: three documents, the pairs computed', [
        'built',
      ], base),
      construct(
        'without the Screens document: its root is missing, not a finding',
        ['missingRoots'],
        {'blueprint': base['blueprint']!, 'detail': base['detail']!},
      ),
      construct(
        'fragments of one root assembled into one document',
        ['built'],
        {
          'blueprint-requirements': part(_baseBlueprint(), 'BLU/requirements'),
          'blueprint-acceptance': part(_baseBlueprint(), 'BLU/acceptance'),
          'detail': base['detail']!,
        },
        fragments: true,
      ),
      construct(
        'two documents of one root',
        ['sameRoot'],
        {'a': _baseBlueprint(), 'b': _baseBlueprint()},
      ),
      construct(
        'a document with no root',
        ['noRoot'],
        {'blueprint': base['blueprint']!, 'empty': SpecDocument()},
      ),
      construct('a document with two roots', ['twoRoots'], {'both': twoRoots}),
      construct(
        'the CodeSpecs projection',
        ['projection'],
        {'blueprint': base['blueprint']!, 'projection': projection},
      ),
      construct(
        'fragments of one root that overlap',
        ['overlap'],
        {'one': overlapA, 'two': overlapB},
        fragments: true,
      ),
      construct(
        'a synced class whose positions cannot be paired',
        ['unpairable'],
        {'mini': mini},
        inline: _unpairableMeta(),
      ),
    ],
    'reports': [
      report(
        'the base set agrees: detailOnly places, derived places and the '
        '@SameAs copy are not compared',
        ['clean'],
        null,
      ),
      // Link rows (uamsau4): matched by the element they belong to and the
      // one they name, at the same end or as the converse at the other.
      report(
        'a link row held at the same end with another type: the Phase 3 '
        'type is carried',
        ['sharedLinkRowDiffers', 'backfill'],
        (d) => d['detail']!.setFormField(
          '$_det-3/LNK-ITEM-LST-2/content',
          'linkType',
          'constrainedBy',
        ),
      ),
      report(
        'a link row the Blueprint holds as the converse of a Phase 3 row, '
        'saying no more than it: the Blueprint keeps it once',
        ['sharedLinkRowConverse', 'backfill'],
        (d) => _linkRow(
          d['blueprint']!,
          '$_rb/LNK-ITEM-LST',
          'namedInText',
          'REQ-EXPORT',
        ),
      ),
      report(
        'a converse whose text is longer than its near end\'s: reported for '
        'the agent, never dropped',
        ['sharedLinkRowConverse', 'agent'],
        (d) => _linkRow(
          d['blueprint']!,
          '$_rb/LNK-ITEM-LST',
          'namedInText',
          'REQ-EXPORT',
          'Exports read the presets the import wrote, so the import comes '
              'first.',
        ),
      ),
      report(
        'a second Blueprint row at an end the Phase 3 document holds once, '
        'whose type the Phase 3 document holds at the other end: matched to '
        'that converse by its type and judged against its text (uamsau6)',
        ['sharedLinkRowConverse', 'sharedLinkRowMissing', 'backfill'],
        (d) {
          _linkRow(
            d['blueprint']!,
            '$_ra/LNK-ITEM-LST',
            'prerequisite',
            'REQ-IMPORT',
            'Exports read the presets the import wrote.',
          );
          _linkRow(
            d['detail']!,
            '$_det-2/LNK-ITEM-LST',
            'prerequisite',
            'REQ-EXPORT',
            'Imports run first; from REQ-EXPORT\'s side: Exports read the '
                'presets the import wrote.',
          );
        },
      ),
      report(
        'a link row only the Blueprint holds, at neither end of the Phase 3 '
        'document: the agent\'s',
        ['sharedLinkRowOnlyInBlueprint', 'agent'],
        (d) => d['detail']!.removeListItem('$_det-1/LNK-ITEM-LST-1'),
      ),
      report(
        'a link row only the Phase 3 document holds, at neither end of the '
        'Blueprint: the agent\'s',
        ['sharedLinkRowMissing', 'agent'],
        (d) => d['blueprint']!.removeListItem('$_ra/LNK-ITEM-LST-1'),
      ),
      report(
        'a link row the Blueprint holds only at the other end: missing here '
        '(backfill adds it), the converse there (backfill removes it)',
        ['sharedLinkRowMissing', 'sharedLinkRowConverse', 'backfill'],
        (d) {
          d['blueprint']!.removeListItem('$_ra/LNK-ITEM-LST-1');
          _linkRow(
            d['blueprint']!,
            '$_rb/LNK-ITEM-LST',
            'namedInText',
            'REQ-EXPORT',
          );
        },
      ),
      report('an enum value differs', [
        'sharedValueDiffers',
      ], (d) => d['detail']!.setFormField('$_det-1/content', 'status', 'done')),
      report(
        'a value the Blueprint holds (heldHere) differs: the agent corrects '
        'the Phase 3 document',
        ['sharedValueDiffers', 'agent'],
        (d) => d['detail']!.setFormField('$_det-1/content', 'owner', 'bo'),
      ),
      report('a value the Blueprint leaves empty', [
        'sharedValueMissing',
      ], (d) => d['blueprint']!.setFormField('$_rb/REQD', 'description', '')),
      report(
        'a value only the Blueprint fills: the agent decides, as nothing tells '
        'whether the Phase 3 document emptied it or the Blueprint is newer',
        ['sharedValueOnlyInBlueprint', 'agent'],
        (d) => d['detail']!.setFormField('$_det-3/REQD', 'description', ''),
      ),
      report(
        'a value differing in line wrapping only',
        ['sharedValueDiffersInWhitespace', 'backfill'],
        (d) => d['detail']!.setFormField(
          '$_det-2/REQC',
          'constraints',
          'Bounded\n  by   REQ-PURGE.',
        ),
      ),
      report(
        'a value differing in notation only: a link for a plain id and a '
        'trace citation for a parenthesised one',
        ['sharedValueDiffersInNotation', 'backfill'],
        (d) {
          d['blueprint']!.setFormField(
            '$_rb/REQC',
            'constraints',
            'Bounded by REQ-PURGE (C5.1, C5.2).',
          );
          d['detail']!.setFormField(
            '$_det-2/REQC',
            'constraints',
            'Bounded by [REQ-PURGE](#REQ-PURGE) (-> C5.1) (-> C5.2).',
          );
        },
      ),
      report(
        'a value differing in notation only: the legacy provenance note for '
        'its citation, a section path for a link',
        ['sharedValueDiffersInNotation', 'backfill'],
        (d) {
          d['blueprint']!.setFormField(
            '$_rb/REQC',
            'constraints',
            'Bounded by `REQ-ITEM-LST > REQ-PURGE`.\n\n'
                '_Extrapolated — see iterations/notes.md._',
          );
          d['detail']!.setFormField(
            '$_det-2/REQC',
            'constraints',
            'Bounded by [REQ-PURGE](#REQ-PURGE).\n\n(<~ iterations/notes.md)',
          );
        },
      ),
      report(
        'a text value whose Blueprint text says more than the Phase 3 text '
        '(longer, and not contained in it): the agent decides',
        ['sharedValueBlueprintSaysMore', 'agent'],
        (d) => d['blueprint']!.setFormField(
          '$_rb/REQC',
          'constraints',
          'Bounded by REQ-PURGE; an import waits for a running purge.',
        ),
      ),
      report(
        'a value whose words differ is content, whatever its notation',
        ['sharedValueDiffers', 'backfill'],
        (d) => d['detail']!.setFormField(
          '$_det-2/REQC',
          'constraints',
          'Bounded by [REQ-EXPORT](#REQ-EXPORT).',
        ),
      ),
      report(
        'an element only in the Phase 3 document (equal), its counts and '
        'summary moving in its own findings',
        ['sharedElementMissing', 'countMismatch', 'detailNotInSummary'],
        (d) {
          final x = d['detail']!.addListItem(
            'DET/requirements/REQ-ITEM-LST',
            sectionId: 'REQ-PRESETS',
          );
          d['detail']!.setFormField('$x/content', 'status', 'draft');
        },
      ),
      report(
        'an element only in the Blueprint (equal): the agent decides',
        ['sharedElementOnlyInBlueprint', 'agent'],
        (d) {
          final k = d['blueprint']!.addListItem(
            '$_req/keyRequirements/KEY-ITEM-LST',
          );
          d['blueprint']!.setFormField(
            '$k/content',
            'requirementRef',
            'REQ-IMPORT',
          );
          d['blueprint']!.setFormField('$k/content', 'title', 'Import');
        },
      ),
      report(
        'under subset, a matching element only in the Phase 3 document may '
        'be added; the report stays clean',
        ['sharedElementMayBeAdded', 'clean'],
        (d) {
          final c = d['detail']!.addListItem(
            'DET/criteria/CRIT-ITEM-LST',
            sectionId: 'CRIT-NEW',
          );
          d['detail']!.setFormField('$c/content', 'kind', 'quality');
        },
      ),
      report(
        'under subset with where, an element outside the filter is held to '
        'equal',
        ['sharedElementMissing'],
        (d) {
          final c = d['detail']!.addListItem(
            'DET/criteria/CRIT-ITEM-LST',
            sectionId: 'CRIT-LEGAL',
          );
          d['detail']!.setFormField('$c/content', 'kind', 'legal');
        },
      ),
      report(
        'a subset reference field naming one more screen in the Phase 3 '
        'document',
        ['sharedElementMayBeAdded'],
        (d) => d['detail']!.setFormField(
          '$_det-1/REQT',
          'relatedScreens',
          'SCRN-LOGIN, SCRN-HOME',
        ),
      ),
      report(
        'a subset reference field naming a screen only in the Blueprint: the '
        'agent decides',
        ['sharedElementOnlyInBlueprint', 'agent'],
        (d) => d['blueprint']!.setFormField(
          '$_ra/REQT',
          'relatedScreens',
          'SCRN-LOGIN, SCRN-OLD',
        ),
      ),
      report(
        'a summary of another document leaving out an element (equal)',
        ['crossSummaryMismatch'],
        (d) {
          final x = d['screens']!.addListItem(
            'SCR/SCRN-ITEM-LST',
            sectionId: 'SCRN-HOME',
          );
          d['screens']!.setFormField('$x/content', 'purpose', 'Start.');
        },
      ),
      report(
        'a summary field naming no element of the other document',
        ['crossSummaryMismatch'],
        (d) => d['blueprint']!.setFormField(
          'BLU/FOC',
          'focusScreens',
          'SCRN-LOGIN, SCRN-GONE',
        ),
      ),
      report(
        'a link across two documents not named back',
        ['crossInverseMissing'],
        (d) => d['screens']!.setFormField(
          'SCR/SCRN-ITEM-LST-1/content',
          'relatedRequirements',
          '',
        ),
      ),
      // spchk2: a section id of another document's registry named in prose
      // resolves against the set; one no document declares is reported.
      report(
        'prose naming an id of another document of the set',
        ['clean'],
        (d) => d['screens']!.setFormField(
          'SCR/SCRN-ITEM-LST-1/content',
          'purpose',
          'Sign in, as REQ-EXPORT asks.',
        ),
      ),
      report(
        'prose naming an id no document of the set declares',
        ['crossProseReferenceDangling'],
        (d) => d['screens']!.setFormField(
          'SCR/SCRN-ITEM-LST-1/content',
          'purpose',
          'Sign in, as REQ-GONE asks.',
        ),
      ),
      report(
        'a value holding a pending change is listed; the report stays clean',
        ['pendingReview', 'clean'],
        (d) {
          // The derived copy carries the same pending change, so a dry run
          // of deriveFields has nothing to write (sauvoc7).
          d['detail']!.setFormField(
            '$_det-2/REQD',
            'description',
            'Imports {++all ++}files.',
          );
          d['detail']!.setContent('$_det-2/REQAB', 'Imports {++all ++}files.');
        },
      ),
      report(
        'the comparison rules: text trimmed, 2 and 2.0 in a double, list '
        'order ignored',
        ['clean'],
        (d) {
          final det = d['detail']!;
          det.setFormField('$_det-2/REQD', 'description', '  Imports files. ');
          det.setFormField('$_det-1/content', 'weight', '2.0');
          // The criteria in the other order.
          final j = det.toJson();
          final lists = j['lists'] as Map;
          final crit = lists['DET/criteria/CRIT-ITEM-LST'] as Map;
          crit['items'] = (crit['items'] as List).reversed.toList();
          det.loadJson(j);
        },
      ),
      report('a document not started yet', [
        'notStarted',
      ], (d) => d.remove('screens')),
      report(
        'a pair the Phase 3 document has not written yet is not started, '
        'never findings',
        ['notStartedPairs', 'clean'],
        (d) => d['detail']!.removeValuesUnder('DET/criteria'),
      ),
      report(
        'scoped to one pair, a finding of another pair is left out',
        ['clean'],
        (d) => d['detail']!.setFormField('$_det-1/content', 'status', 'done'),
        pairs: ['CRIT'],
      ),
      report(
        'scoped to its own pair, the finding is reported',
        ['sharedValueDiffers'],
        (d) => d['detail']!.setFormField('$_det-1/content', 'status', 'done'),
        pairs: ['REQS'],
      ),
      report(
        'a derived change that cannot be marked is left for the agent',
        ['unmarkable', 'agent'],
        (d) {
          const text = 'Exports run:\n\n```\nexport --all\n```';
          const stale = 'Exports run:\n\n```\nexport --some\n```';
          for (final (doc, item) in [
            (d['blueprint']!, _ra),
            (d['detail']!, '$_det-1'),
          ]) {
            doc.setFormField('$item/REQD', 'description', text);
            doc.setContent('$item/REQAB', stale);
          }
        },
      ),
      report(
        'a derived copy out of step in each document is pending deriveFields '
        '(sauvoc7): one finding per change a marked dry run would write',
        ['derivedChangePending', 'deriveFields'],
        (d) {
          for (final (doc, item) in [
            (d['blueprint']!, _ra),
            (d['detail']!, '$_det-1'),
          ]) {
            doc.setContent('$item/REQAB', 'Exports use other formats.');
          }
        },
      ),
      report(
        'findings of several pairs, in pair order',
        ['sharedValueDiffers', 'sharedElementMissing'],
        (d) {
          final c = d['detail']!.addListItem(
            'DET/criteria/CRIT-ITEM-LST',
            sectionId: 'CRIT-LEGAL',
          );
          d['detail']!.setFormField('$c/content', 'kind', 'legal');
          d['detail']!.setFormField('$_det-1/content', 'status', 'done');
        },
      ),
      for (final (name, intent, shaped) in [
        (
          'the real model: a cut of Tom UAM\'s requirements and their RSP '
              'counterpart agrees in every pair; the ids its prose names in '
              'sections the cut leaves out dangle',
          ['danglingProseReference', 'crossProseReferenceDangling'],
          false,
        ),
        (
          'the real model: the cut in Tom UAM\'s shapes — a status drift, a '
              'requirement only in the RSP, relatedScreens broken on both '
              'sides under subset, a value only the Blueprint fills, a '
              'drift in whitespace only',
          [
            'sharedValueDiffers',
            'sharedElementMissing',
            'sharedElementMayBeAdded',
            'sharedElementOnlyInBlueprint',
            'sharedValueOnlyInBlueprint',
          ],
          true,
        ),
      ])
        () {
          final docs = _uamCut();
          // The cut's own derived places written first, as a document of
          // record holds them: what is left is the set's comparison
          // (sauvoc7). On a fixed date: an added row's generated id carries
          // a date code, and the table must not change with the day.
          for (final d in docs.values) {
            deriveFields(_som, d, marked: false, at: '2026-11-24');
          }
          if (shaped) _uamShapes(docs);
          final c = <String, dynamic>{
            'name': name,
            'intent': intent,
            'model': 'som',
            'documents': _documentsJson(docs),
          };
          return {
            ...c,
            'expect': setReportCase(model, jsonDecode(jsonEncode(c))),
          };
        }(),
      () {
        final c = <String, dynamic>{
          'name':
              'the real model: a scalar list of a pair (Tom UAM\'s global '
              'navigation, IA-GLOB-LST) is compared element by element',
          'intent': ['sharedValueDiffers', 'sharedElementMissing'],
          'model': 'som',
          'documents': _documentsJson(_xdsScalarList()),
        };
        return {
          ...c,
          'expect': setReportCase(model, jsonDecode(jsonEncode(c))),
        };
      }(),
    ],
    'renames': [
      rename(
        'an id renamed in every document at once',
        ['renamed'],
        'REQ-IMPORT',
        'REQ-INGEST',
      ),
      rename(
        'a rename onto an id that exists is refused',
        ['refused'],
        'REQ-IMPORT',
        'REQ-PURGE',
      ),
    ],
  };
}

/// Every token a set case's expectation shows, for its intent.
Set<String> _setTokens(Map<String, dynamic> e) {
  final out = <String>{};
  if (e['refused'] is Map) out.add((e['refused'] as Map)['refusal'] as String);
  if (e['refused'] is List) out.add('refused');
  if (e['pairs'] != null && e['refused'] == null) {
    out.add('built');
    if ((e['missingRoots'] as List).isNotEmpty) out.add('missingRoots');
  }
  if (e['findings'] != null) {
    if (e['clean'] == true) out.add('clean');
    if ((e['notStarted'] as List).isNotEmpty) out.add('notStarted');
    if ((e['notStartedPairs'] as List).isNotEmpty) out.add('notStartedPairs');
    for (final f in (e['findings'] as List).cast<Map<String, dynamic>>()) {
      out
        ..add(f['code'] as String)
        ..add(f['resolution'] as String);
    }
    for (final d in e['documentFindings'] as List) {
      for (final x in (d as List)[1] as List) {
        out.add((x as Map)['code'] as String);
      }
    }
  }
  if (e['changes'] != null && (e['changes'] as List).isNotEmpty) {
    out.add('renamed');
  }
  return out;
}

// ---------------------------------------------------------------------------
// The fixture model `links.meta.json` (part-conformance, section 1)
// ---------------------------------------------------------------------------

/// The link fixture model: a Blueprint (`BLU`), two Phase 3 roots based on it
/// (`DET`, `SCR`) and a projection root (`PRJ`), holding each construct of the
/// link vocabulary once, in the meta shapes of part-meta.
Map<String, dynamic> buildLinksMeta() {
  final classes = <String, dynamic>{
    'Blueprint': _cls(
      'Blueprint',
      'BLU',
      [
        _complex('requirements', 'Requirements'),
        _complex('acceptance', 'Acceptance'),
        _complex('criteriaSummary', 'CriteriaSummary'),
        _complex('screenOverview', 'ScreenOverview'),
        _form('focus', 'FOC', [
          _ff('focusScreens', 'String', {
            'refersTo': ['SCRN.@sectionId'],
            'multiple': true,
            'summaryOf': {
              'detail': 'SCRN-ITEM-LST',
              'document': 'Screens',
              'relation': 'subset',
              'repeats': <String, String>{},
            },
          }),
        ]),
        // The newest revision entry, wherever it stands in the history
        // (`newest`: the highest version wins, as the header's version does).
        _form('status', 'STA', [
          _ff('newestVersion', 'String', {
            'derivedFrom': {
              'kind': 'lookup',
              'source': 'RVENT',
              'take': ['RVENT.version'],
              'map': <String, String>{},
              'newest': 'RVENT.version',
            },
          }),
        ]),
        _list('revisions', 'REV-ITEM-LST', 'REV-xxx', 'Revision'),
        // The requirements' dependencies, one shared list keyed by the
        // dependent requirement (`REQ.dependsOn` reads its own rows).
        _list('dependencies', 'DEPX-ITEM-LST', 'DEPX-xxx', 'Dependency'),
        _list(
          'revisionHistory',
          'RVENT-REVS-LST',
          'RVENT-REVS-xxx',
          'RevisionEntry',
        ),
        // A repeated parent holding a detail list and its summary
        // (uamsau12): each process's flow summary names that process's
        // flows, not every flow of the document.
        _list('processes', 'PRC-ITEM-LST', 'PRC-xxx', 'Process'),
      ],
      annotations: [
        _a('Document', {
          'name': 'Blueprint',
          'description': 'The overview every other document starts from.',
        }),
      ],
    ),
    'Detail': _cls(
      'Detail',
      'DET',
      [
        _complex('requirements', 'Requirements'),
        _complex('criteria', 'Criteria'),
      ],
      annotations: [
        _a('Document', {
          'name': 'Detail',
          'description': 'The requirements in detail (the RSP role).',
          'basedOn': ['Blueprint'],
        }),
      ],
    ),
    'Screens': _cls(
      'Screens',
      'SCR',
      [
        _list('screens', 'SCRN-ITEM-LST', 'SCRN-xxx', 'Screen'),
        _complex('acceptance', 'Acceptance'),
      ],
      annotations: [
        _a('Document', {
          'name': 'Screens',
          'description': 'The screens in detail (the XDS role).',
          'basedOn': ['Blueprint'],
        }),
      ],
    ),
    'Projection': _cls(
      'Projection',
      'PRJ',
      [_complex('requirements', 'Requirements')],
      annotations: [
        _a('Document', {
          'name': 'Projection',
          'description': 'A CodeSpecs projection, refused by the set.',
        }),
        _a('CodeSpecsProjection', {}),
      ],
    ),
    'Requirements': _cls(
      'Requirements',
      'REQS',
      [
        _form('summary', 'REQS-SUM', [
          _ff('total', 'int', {
            'countOf': ['REQ'],
          }),
          _ff('settled', 'int', {
            'countOf': ['REQ.status=approved|done'],
          }),
          _ff('allRequirements', 'String', {
            'refersTo': ['REQ.@sectionId'],
            'multiple': true,
            'summaryOf': {
              'detail': 'REQ-ITEM-LST',
              'relation': 'equal',
              'repeats': <String, String>{},
            },
          }),
        ]),
        _list('items', 'REQ-ITEM-LST', 'REQ-xxx', 'Requirement'),
        _complex('keyRequirements', 'KeyRequirements'),
      ],
      annotations: [
        _a('DetailedIn', {'target': 'Detail'}),
        _a('SyncedWith', {
          'document': 'Detail',
          'detailOnly': ['REQX'],
          'heldHere': ['REQ.owner'],
          'relations': [
            {'place': 'REQT.relatedScreens', 'relation': 'LinkRelation.subset'},
          ],
          'note': 'the requirements of the Blueprint are those of Detail',
        }),
      ],
    ),
    'Process': _cls('Process', 'PRC', [
      _list('flows', 'FLW-ITEM-LST', 'FLW-xxx', 'Flow'),
      _list(
        'flowSummary',
        'FSU-ITEM-LST',
        'FSU-xxx',
        'FlowSummary',
        annotations: [
          _a('SummaryOf', {
            'detail': 'FLW-ITEM-LST',
            'match': 'FSU.flowRef',
            'relation': 'LinkRelation.equal',
            'note': 'one row per flow of the same process',
          }),
        ],
      ),
    ]),
    'Flow': _cls('Flow', 'FLW', [
      _form('content', null, [_ff('title', 'String')]),
    ]),
    'FlowSummary': _cls('FlowSummary', 'FSU', [
      _form('content', null, [
        _ff('flowRef', 'String', {
          'refersTo': ['FLW.@sectionId'],
        }),
      ]),
    ]),
    'KeyRequirements': _cls('KeyRequirements', 'KEYS', [
      _list(
        'items',
        'KEY-ITEM-LST',
        'KEY-xxx',
        'KeyRequirement',
        annotations: [
          _a('SummaryOf', {
            'detail': 'REQ-ITEM-LST',
            'match': 'KEY.requirementRef',
            'relation': 'LinkRelation.subset',
            'repeats': {'KEY.title': 'REQ.@headline'},
            'note': 'the key requirements are a selection of the full list',
          }),
        ],
      ),
    ]),
    'KeyRequirement': _cls('KeyRequirement', 'KEY', [
      _form('content', null, [
        _ff('requirementRef', 'String', {
          'refersTo': ['REQ.@sectionId'],
        }),
        _ff('title', 'String'),
      ]),
    ]),
    'Requirement': _cls('Requirement', 'REQ', [
      _form('content', null, [
        _ff('status', 'RequirementStatus', {
          'enumValues': ['draft', 'approved', 'done'],
        }),
        _ff('owner', 'String'),
        _ff('weight', 'double'),
        _ff('effort', 'int'),
        _ff('score', 'double', {
          'productOf': ['weight', 'effort'],
        }),
        _ff('rank', 'int', {'rankOf': 'score'}),
        _ff('dependsOn', 'String', {
          'refersTo': ['REQ.@sectionId'],
          'multiple': true,
          'derivedFrom': {
            'kind': 'rows',
            'source': 'DEPX',
            'take': ['DEPX.to'],
            'key': 'DEPX.from',
            'by': 'REQ.@sectionId',
            'map': <String, String>{},
          },
        }),
        _ff('dependents', 'String', {
          'refersTo': ['REQ.@sectionId'],
          'multiple': true,
          'derivedFrom': {
            'kind': 'rows',
            'source': 'DEPX',
            'take': ['DEPX.from'],
            'key': 'DEPX.to',
            'by': 'REQ.@sectionId',
            'map': <String, String>{},
          },
        }),
        _ff('lastVersion', 'String', {
          'derivedFrom': {
            'kind': 'lookup',
            'source': 'REV',
            'take': ['REV.version'],
            'key': 'REV.requirementRef',
            'by': 'REQ.@sectionId',
            'map': <String, String>{},
          },
        }),
      ]),
      _form('details', 'REQD', [_ff('description', 'String')]),
      _form('constraints', 'REQC', [
        _ff('constraints', 'String'),
        _ff('conflictsWith', 'String', {
          'refersTo': ['REQ.@sectionId'],
          'multiple': true,
          'derivedFrom': {
            'kind': 'rows',
            'source': './LNK',
            'where': 'LNK.linkType=conflict',
            'take': ['LNK-REF.ref'],
            'map': <String, String>{},
          },
        }),
      ]),
      _form('trace', 'REQT', [
        _ff('relatedScreens', 'String', {
          'refersTo': ['SCRN.@sectionId'],
          'multiple': true,
          'inverseOf': {
            'fields': ['SCRN.relatedRequirements'],
          },
        }),
        _ff('relatedCriteria', 'String', {
          'refersTo': ['CRITE.@sectionId'],
          'multiple': true,
          'inverseOf': {
            'fields': ['CRITE.relatedRequirements'],
          },
        }),
        // A single reference, the inverse end of `CRITE.mainFor`.
        _ff('mainCriterion', 'String', {
          'refersTo': ['CRITE.@sectionId'],
        }),
      ]),
      _form('rationale', 'REQX', [_ff('rationale', 'String')]),
      _content(
        'abstract',
        'REQAB',
        annotations: [
          _a('DerivedFrom', {
            'kind': 'DerivationKind.copy',
            'source': 'REQD.description',
            'take': <String>[],
            'map': <String, String>{},
          }),
        ],
      ),
      _list(
        'links',
        'LNK-ITEM-LST',
        'LNK-xxx',
        'Link',
        annotations: [
          _a('ExtractsLinks', {
            'from': ['REQD.description'],
            'ref': 'LNK-REF.ref',
            'set': {'LNK.linkType': 'namedInText'},
            'mode': 'ExtractMode.generate',
          }),
          _a('ExtractsLinks', {
            'from': ['REQC.constraints'],
            'ref': 'LNK-REF.ref',
            'set': {'LNK.linkType': 'constrainedBy'},
            'mode': 'ExtractMode.warn',
            'note': 'an id in the constraints text without its row is reported',
          }),
        ],
      ),
      _list(
        'prerequisites',
        'PRE-ITEM-LST',
        'PRE-xxx',
        'Prerequisite',
        annotations: [
          _a('DerivedFrom', {
            'kind': 'DerivationKind.rows',
            'source': './LNK',
            'where': 'LNK.linkType=prerequisite',
            'take': <String>[],
            'map': {'PRE.ref': 'LNK-REF.ref'},
          }),
        ],
      ),
    ]),
    'Link': _cls('Link', 'LNK', [
      _form('content', null, [
        _ff('linkType', 'LinkType', {
          'enumValues': [
            'prerequisite',
            'conflict',
            'namedInText',
            'constrainedBy',
          ],
        }),
        _ff('description', 'String'),
      ]),
      _form(
        'ref',
        'LNK-REF',
        [
          _ff('ref', 'String', {
            'refersTo': ['REQ.@sectionId'],
            'inverseOf': {
              'fields': ['@self'],
              'where': 'LNK.linkType=conflict',
            },
          }),
        ],
        annotations: [
          _a('Reference', {'description': 'the requirement linked'}),
        ],
      ),
    ]),
    'Prerequisite': _cls('Prerequisite', 'PRE', [
      _form('content', null, [
        _ff('ref', 'String', {
          'refersTo': ['REQ.@sectionId'],
        }),
      ]),
      // The item's own subsection, which no row gives: a derivation keeps it.
      _content('note', 'PREN'),
    ]),
    'RevisionEntry': _cls('RevisionEntry', 'RVENT', [
      _form('content', null, [
        _ff('version', 'String'),
        _ff('date', 'String'),
        _ff('author', 'String'),
        _ff('summary', 'String'),
      ]),
    ]),
    'Dependency': _cls('Dependency', 'DEPX', [
      _form('content', null, [
        _ff('from', 'String', {
          'refersTo': ['REQ.@sectionId'],
        }),
        _ff('to', 'String', {
          'refersTo': ['REQ.@sectionId'],
        }),
        // Required, and given by no source: a proposed row lacks it.
        _ff('kind', 'String', {'required': true}),
      ]),
    ]),
    'Revision': _cls('Revision', 'REV', [
      _form('content', null, [
        _ff('requirementRef', 'String', {
          'refersTo': ['REQ.@sectionId'],
        }),
        _ff('version', 'String'),
      ]),
    ]),
    'Acceptance': _cls(
      'Acceptance',
      'ACC',
      [
        _form('content', null, [_ff('owner', 'String')]),
        _complex('criteria', 'Criteria'),
      ],
      annotations: [
        _a('DetailedIn', {'target': 'Screens'}),
        _a('SyncedWith', {
          'document': 'Screens',
          'detailOnly': ['CRIT'],
          'heldHere': <String>[],
          'relations': <Object?>[],
        }),
      ],
    ),
    'Criteria': _cls(
      'Criteria',
      'CRIT',
      [_list('items', 'CRIT-ITEM-LST', 'CRITE-xxx', 'Criterion')],
      annotations: [
        _a('DetailedIn', {'target': 'Detail'}),
        _a('SyncedWith', {
          'document': 'Detail',
          'detailOnly': <String>[],
          'heldHere': <String>[],
          'relations': [
            {
              'place': 'CRIT-ITEM-LST',
              'relation': 'LinkRelation.subset',
              'where': 'CRITE.kind=functional|quality',
            },
          ],
        }),
      ],
    ),
    'Criterion': _cls('Criterion', 'CRITE', [
      _form('content', null, [
        _ff('kind', 'CriterionKind', {
          'enumValues': ['functional', 'quality', 'legal'],
        }),
        _ff('text', 'String'),
        _ff('relatedRequirements', 'String', {
          'refersTo': ['REQ.@sectionId'],
          'multiple': true,
          'inverseOf': {
            'fields': ['REQT.relatedCriteria'],
          },
        }),
        _ff('mainFor', 'String', {
          'refersTo': ['REQ.@sectionId'],
          'multiple': true,
          'inverseOf': {
            'fields': ['REQT.mainCriterion'],
          },
        }),
      ]),
    ]),
    'CriteriaSummary': _cls('CriteriaSummary', 'CSUM', [
      _content('content', null),
      _complex(
        'criteria',
        'Criteria',
        annotations: [
          _a('SameAs', {
            'holder': 'ACC/CRIT',
            'note': 'the acceptance holds the criteria; this is their copy',
          }),
        ],
      ),
    ]),
    'ScreenOverview': _cls('ScreenOverview', 'SOV', [
      _list(
        'rows',
        'OVR-ITEM-LST',
        'OVR-xxx',
        'OverviewRow',
        annotations: [
          _a('SummaryOf', {
            'detail': 'SCRN-ITEM-LST',
            'document': 'Screens',
            'match': 'OVR.screenRef',
            'relation': 'LinkRelation.equal',
            'repeats': <String, String>{},
          }),
        ],
      ),
    ]),
    'OverviewRow': _cls('OverviewRow', 'OVR', [
      _form('content', null, [
        _ff('screenRef', 'String', {
          'refersTo': ['SCRN.@sectionId'],
        }),
      ]),
    ]),
    'Screen': _cls('Screen', 'SCRN', [
      _form('content', null, [
        _ff('purpose', 'String'),
        _ff('relatedRequirements', 'String', {
          'refersTo': ['REQ.@sectionId'],
          'multiple': true,
          'inverseOf': {
            'fields': ['REQT.relatedScreens'],
          },
        }),
      ]),
    ]),
  };
  return {
    'metaSchemaVersion': 1,
    'modelVersion': 1,
    'modelVersionLabel': 'links-1.0',
    'generatedAt': '2026-11-24T08:00:00.000000Z',
    'classCount': classes.length,
    'rootCount': 4,
    'roots': [
      for (final r in [
        ('Blueprint', 'BLU'),
        ('Detail', 'DET'),
        ('Screens', 'SCR'),
        ('Projection', 'PRJ'),
      ])
        {'type': r.$1, 'title': r.$1, 'sectionId': r.$2},
    ],
    'classes': classes,
  };
}

Map<String, dynamic> _a(String name, Map<String, Object?> arguments) => {
  'name': name,
  'arguments': arguments,
};

Map<String, dynamic> _cls(
  String name,
  String id,
  List<Map<String, dynamic>> fields, {
  List<Map<String, dynamic>> annotations = const [],
}) => {
  'name': name,
  'sectionId': id,
  'annotations': [
    _a('SectionId', {'id': id}),
    ...annotations,
  ],
  'fields': fields,
};

Map<String, dynamic> _form(
  String name,
  String? id,
  List<Map<String, dynamic>> formFields, {
  List<Map<String, dynamic>> annotations = const [],
}) => {
  'name': name,
  'kind': 'form',
  if (id != null) 'sectionId': id,
  if (annotations.isNotEmpty) 'annotations': annotations,
  'formFields': formFields,
};

Map<String, dynamic> _ff(
  String name,
  String type, [
  Map<String, Object?> extra = const {},
]) => {
  'name': name,
  'label': name[0].toUpperCase() + name.substring(1),
  'type': type,
  ...extra,
};

Map<String, dynamic> _content(
  String name,
  String? id, {
  List<Map<String, dynamic>> annotations = const [],
}) => {
  'name': name,
  'kind': 'content',
  if (id != null) 'sectionId': id,
  'contentType': 'markdown',
  if (annotations.isNotEmpty) 'annotations': annotations,
};

Map<String, dynamic> _list(
  String name,
  String id,
  String pattern,
  String element, {
  List<Map<String, dynamic>> annotations = const [],
}) => {
  'name': name,
  'kind': 'list',
  'sectionId': id,
  'sectionIdPattern': pattern,
  'elementType': element,
  'elementIsComplex': true,
  if (annotations.isNotEmpty) 'annotations': annotations,
};

Map<String, dynamic> _complex(
  String name,
  String type, {
  List<Map<String, dynamic>> annotations = const [],
}) => {
  'name': name,
  'kind': 'complex',
  'type': type,
  if (annotations.isNotEmpty) 'annotations': annotations,
};

// ---------------------------------------------------------------------------
// The table `link_rendition_cases.json`
// ---------------------------------------------------------------------------

/// A case-local model with a `@SummaryOf` whose `match` is null: the
/// highlights name their topics by the topics' own ids, both lists written as
/// records tables (SOM §11.5).
Map<String, dynamic> _summaryRowMeta() => {
  'metaSchemaVersion': 1,
  'modelVersion': 1,
  'modelVersionLabel': 'links-summary-row-1.0',
  'generatedAt': '2026-11-25T08:00:00.000000Z',
  'classCount': 3,
  'rootCount': 1,
  'roots': [
    {'type': 'Notes', 'title': 'Notes', 'sectionId': 'NOTS'},
  ],
  'classes': {
    'Notes': _cls(
      'Notes',
      'NOTS',
      [
        _list('topics', 'TOP-ITEM-LST', 'TOP-xxx', 'Topic'),
        _list(
          'highlights',
          'HIL-ITEM-LST',
          'TOP-xxx',
          'Highlight',
          annotations: [
            _a('SummaryOf', {
              'detail': 'TOP-ITEM-LST',
              'relation': 'LinkRelation.subset',
            }),
          ],
        ),
      ],
      annotations: [
        _a('Document', {'name': 'Notes', 'description': 'a summary row'}),
      ],
    ),
    'Topic': _cls('Topic', 'TOP', [
      _form('content', null, [_ff('subject', 'String')]),
    ]),
    'Highlight': _cls('Highlight', 'HIL', [
      _form('content', null, [_ff('note', 'String')]),
    ]),
  },
};

/// The rendition file stem the cases use (`links.<root>.tomspecs.md`).
const _renditionStem = 'links';

/// [doc] rendered as its root's rendition.
String _rendition(
  SpecModel model,
  SpecDocument doc, {
  bool markers = true,
  bool generated = true,
}) {
  final root = model.roots.firstWhere(
    (r) => doc.hasValuesUnder(r.sectionId ?? r.type),
  );
  return SpecDocumentMarkdown(
    model,
    doc,
    fileStem: _renditionStem,
    linkedMarkers: markers,
    generatedParts: generated,
  ).exportRoot(root);
}

/// [markdown] with its `linked` marker paragraphs removed.
String _withoutMarkers(String markdown) {
  final lines = markdown.split('\n');
  final out = <String>[];
  for (var i = 0; i < lines.length; i++) {
    if (RegExp(r'^\[.*\]\{\.linked\}$').hasMatch(lines[i])) {
      if (i + 1 < lines.length && lines[i + 1].isEmpty) i++;
      continue;
    }
    out.add(lines[i]);
  }
  return out.join('\n');
}

/// One rendition case: the document rendered, the text handed to the parser
/// (the rendition, its markers removed, or edited by hand), what the parser
/// stages from it and the rendition of that.
Map<String, Object?> renditionCase(SpecModel model, Map<String, dynamic> c) {
  model = _modelOf(model, c);
  final doc = SpecDocument()..loadJson(c['state'] as Map);
  final markers = c['linkedMarkers'] as bool? ?? true;
  final generated = c['generatedParts'] as bool? ?? true;
  final markdown = _rendition(
    model,
    doc,
    markers: markers,
    generated: generated,
  );
  var given = markdown;
  if (c['dropMarkers'] == true) given = _withoutMarkers(given);
  for (final e in (c['edits'] as List? ?? const []).cast<List>()) {
    final from = e[0] as String, to = e[1] as String;
    if (!given.contains(from)) {
      throw StateError('${c['name']}: the rendition has no "$from"');
    }
    given = given.replaceFirst(from, to);
  }
  final parsed = SpecDocument.fromMarkdown(given, model);
  return {
    'markdown': markdown,
    if (given != markdown) 'given': given,
    'rejections': [for (final r in parsed.rejections) r.reason.name],
    // The parser stages each Markdown value in its canonical form (SOM
    // §11.7): the round trip gives the document with its values canonical.
    'parseMatches':
        jsonEncode(parsed.document.toJson()) ==
        jsonEncode(specCanonicalValues(model, doc).toJson()),
    'reemitMatches':
        _rendition(
          model,
          parsed.document,
          markers: markers,
          generated: generated,
        ) ==
        markdown,
  };
}

/// The table `link_rendition_cases.json`, its expectations computed live.
Map<String, Object?> buildRenditionCases(Map<String, dynamic> meta) {
  final model = SpecModel.fromJson(meta);
  // Each document is read back once first, so it holds what a parse of its
  // rendition holds (positional ids stored, SOM §11.6) and a case can ask
  // for exactly its values.
  SpecDocument canonical(SpecDocument d) =>
      SpecDocument.fromMarkdown(_rendition(model, d), model).document;

  Map<String, Object?> kase(
    String name,
    List<String> intent,
    String document,
    void Function(Map<String, SpecDocument> docs)? edit, {
    bool dropMarkers = false,
    bool linkedMarkers = true,
    List<List<String>> edits = const [],
  }) {
    final docs = _baseSet();
    edit?.call(docs);
    final c = <String, dynamic>{
      'name': name,
      'intent': intent,
      'fileStem': _renditionStem,
      'state': canonical(docs[document]!).toJson(),
      if (dropMarkers) 'dropMarkers': true,
      if (!linkedMarkers) 'linkedMarkers': false,
      if (edits.isNotEmpty) 'edits': edits,
    };
    return {...c, 'expect': renditionCase(model, jsonDecode(jsonEncode(c)))};
  }

  // Cases over the real model (`"model": "som"`): the requirement views'
  // generated tables (SOM §11.12) need its classes.
  SpecDocument canonicalSom(SpecDocument d) =>
      SpecDocument.fromMarkdown(_rendition(_som, d), _som).document;

  Map<String, Object?> somKase(
    String name,
    List<String> intent,
    SpecDocument Function() build, {
    bool generatedParts = true,
    List<List<String>> edits = const [],
  }) {
    final c = <String, dynamic>{
      'name': name,
      'intent': intent,
      'model': 'som',
      'fileStem': _renditionStem,
      'state': canonicalSom(build()).toJson(),
      if (!generatedParts) 'generatedParts': false,
      if (edits.isNotEmpty) 'edits': edits,
    };
    return {...c, 'expect': renditionCase(model, jsonDecode(jsonEncode(c)))};
  }

  SpecDocument rsp() => _uamCut()['tom_uam.rsp.tomspecs.yaml']!;
  SpecDocument isc({bool interactions = true}) {
    final d = SpecDocument();
    if (interactions) {
      for (final (id, process, reqs, tests) in [
        (
          'INEN-INTE-UC-01',
          'BPREN-ONBOARDING',
          'FRE-REQU-TENANT-LIFECYCLE, FRE-REQU-TENANT-FEATURES',
          'RQTSC-TENANT-1',
        ),
        ('INEN-INTE-UC-02', '', 'FRE-REQU-TENANT-FEATURES', ''),
      ]) {
        final item = d.addListItem(
          'ISC/interactionCatalog/INEN-INTE-LST',
          sectionId: id,
        );
        d.setFormField('$item/INID', 'useCaseName', 'Use case $id');
        d.setFormField('$item/INTR', 'relatedRequirements', reqs);
        if (process.isNotEmpty) {
          d.setFormField('$item/INTR', 'relatedProcess', process);
        }
        if (tests.isNotEmpty) {
          d.setFormField('$item/INTR', 'relatedTestCases', tests);
        }
      }
    }
    return d;
  }

  // A case over a case-local model (`inline`): a summary row whose
  // `@SummaryOf` has no `match` links its detail element from its Id cell.
  final inline = _summaryRowMeta();
  final inlineModel = SpecModel.fromJson(inline);
  Map<String, Object?> inlineKase(
    String name,
    List<String> intent,
    SpecDocument doc,
  ) {
    final c = <String, dynamic>{
      'name': name,
      'intent': intent,
      'inline': inline,
      'fileStem': _renditionStem,
      'state': SpecDocument.fromMarkdown(
        _rendition(inlineModel, doc),
        inlineModel,
      ).document.toJson(),
    };
    return {...c, 'expect': renditionCase(model, jsonDecode(jsonEncode(c)))};
  }

  final notes = SpecDocument();
  for (final (id, title) in [
    ('TOP-ALPHA', 'The first topic'),
    ('TOP-BETA', 'The second topic'),
  ]) {
    final t = notes.addListItem('NOTS/TOP-ITEM-LST', sectionId: id);
    notes.setFormField('$t/content', 'subject', title);
  }
  final h = notes.addListItem('NOTS/HIL-ITEM-LST', sectionId: 'TOP-BETA');
  notes.setFormField('$h/content', 'note', 'The one that matters.');
  final inlineCases = [
    inlineKase(
      'a records row of a summary without match links its detail element '
      'from its Id cell; the parser reads the cell as the id',
      ['summaryRowLink', 'roundTrip', 'clean'],
      notes,
    ),
  ];

  final somCases = [
    somKase(
      'the real model: the Requirements Specification writes its traceability '
      'matrix, coverage and relationships from the requirements, the '
      'sections holding no value of their own',
      [
        'generatedTrace',
        'generatedCoverage',
        'generatedRelationships',
        'generatedFirst',
        'roundTrip',
        'clean',
      ],
      rsp,
    ),
    somKase(
      'the real model: the Blueprint writes the same tables in its '
      'requirements overview',
      ['generatedOverview', 'roundTrip', 'clean'],
      () => _uamCut()['tom_uam.sbp.tomspecs.yaml']!,
    ),
    somKase(
      'the real model: the use-case traceability of the Interaction '
      'Scenarios, written from each interaction\'s links',
      ['generatedUseCases', 'roundTrip', 'clean'],
      isc,
    ),
    somKase(
      'the real model: a generated table edited by hand is discarded on '
      'parse and written again',
      ['generatedEditDiscarded', 'clean'],
      rsp,
      edits: [
        ['| Requirement | Covered | By |', '| Requirement | Covered |'],
        ['| yes |', '| no |'],
      ],
    ),
    somKase(
      'the real model: a rendition without generated parts '
      '(`-drop:derived`) parses to the same document',
      ['noGenerated', 'roundTrip', 'clean'],
      rsp,
      generatedParts: false,
    ),
    somKase(
      'the real model: a generated place without rows whose value begins '
      'with a derived block gets the empty block',
      ['emptyGenerated', 'roundTrip', 'clean'],
      () => isc(interactions: false)
        ..setContent(
          'ISC/useCaseTraceability/content',
          '::: {.derived}\nTraced by hand.\n:::\n\nThe use cases are traced '
              'in the catalog.',
        ),
    ),
  ];

  return {
    'model': 'links.meta.json',
    'cases': [
      ...inlineCases,
      ...somCases,
      kase(
        'the Blueprint: a sync held there with an exception, a detail element '
            'summarised, derived values with two fields, extracted rows, a copy '
            'and its holder',
        [
          'alsoInHeldThere',
          'heldException',
          'summarisedIn',
          'derivedTwoFields',
          'extractedFrom',
          'copyOf',
          'copiedTo',
          'copyAnchors',
          'roundTrip',
          'clean',
        ],
        'blueprint',
        null,
      ),
      kase(
        'the Phase 3 document: the same sync held here with the exception',
        ['alsoInHeldHere', 'heldException', 'roundTrip', 'clean'],
        'detail',
        null,
      ),
      kase(
        'a sync held here without an exception',
        ['alsoInHeldHere', 'roundTrip', 'clean'],
        'screens',
        null,
      ),
      kase(
        'a summary element with a heading of its own links its detail element',
        ['summaryOf', 'roundTrip', 'clean'],
        'blueprint',
        // A title of two paragraphs fits no records cell: the item is
        // written under a heading of its own.
        (d) => d['blueprint']!.setFormField(
          '$_req/keyRequirements/KEY-ITEM-LST-1/content',
          'title',
          'Export presets.\n\nThe key one.',
        ),
      ),
      kase(
        'a heading three levels below the outermost item takes the qualified '
            'anchor',
        ['qualifiedThree', 'roundTrip', 'clean'],
        'blueprint',
        (d) => d['blueprint']!.setHeadline(
          '$_ra/LNK-ITEM-LST-1/LNK-REF',
          'The requirement named',
        ),
      ),
      kase(
        'a rendition whose markers were deleted parses to the same document; '
            'the next rendition writes them again',
        ['markerRestored', 'clean'],
        'blueprint',
        null,
        dropMarkers: true,
      ),
      kase(
        'a rendition written without markers (`-drop:linked`) keeps its '
            'anchors and parses to the same document',
        ['noMarkers', 'roundTrip', 'clean'],
        'blueprint',
        null,
        linkedMarkers: false,
      ),
      kase(
        'a marker edited by hand is discarded on parse and rewritten',
        ['handEditDiscarded', 'clean'],
        'blueprint',
        null,
        edits: [
          [
            '[Also in [DET REQS](links.det.tomspecs.md#REQS), held there '
                'except REQ.owner]{.linked}',
            '[Also in [DET REQS](links.det.tomspecs.md#REQS), held here; '
                'Copy of [X](#X)]{.linked}',
          ],
        ],
      ),
      kase(
        'a markable place without an entry whose value begins with a linked '
            'span gets the empty marker: a key requirement naming nothing, in '
            'a document that syncs with none (the projection)',
        ['emptyMarker', 'roundTrip', 'clean'],
        'projection',
        (d) {
          final prj = SpecDocument();
          _copyTree(d['blueprint']!, _req, prj, 'PRJ/requirements');
          const key = 'PRJ/requirements/keyRequirements/KEY-ITEM-LST-1';
          prj
            ..setHeadline(key, 'A key requirement not chosen yet')
            ..setFormField('$key/content', 'requirementRef', '')
            ..setContent(
              '$key/content',
              '[To be chosen in the next review]{.linked}',
            );
          d['projection'] = prj;
        },
      ),
      kase(
        'a linked span in a value of an unmarkable section is the value\'s',
        ['spanKept', 'roundTrip', 'clean'],
        'blueprint',
        (d) => d['blueprint']!.setContent(
          'BLU/criteriaSummary/content',
          '[Read with the acceptance]{.linked}\n\nThe criteria at a glance.',
        ),
      ),
      kase(
        'an element only in the Phase 3 document links its Blueprint place, '
            'which does not exist yet',
        ['dangling', 'roundTrip', 'clean'],
        'detail',
        (d) {
          final item = d['detail']!.addListItem(_det, sectionId: 'REQ-PRESETS');
          d['detail']!
            ..setHeadline(item, 'Presets')
            ..setFormField('$item/content', 'status', 'draft');
        },
      ),
    ],
  };
}

/// Whether the rendition-case intent [token] holds in case [c].
bool _renditionIntentHolds(String token, Map<String, dynamic> c) {
  final e = c['expect'] as Map<String, dynamic>;
  final md = e['markdown'] as String;
  final parsed = e['parseMatches'] == true;
  final reemit = e['reemitMatches'] == true;
  final edited = e['given'] != null;
  return switch (token) {
    'alsoInHeldThere' => md.contains(
      RegExp(r'\[Also in \[[^\]]+\]\([^)]+\), held there'),
    ),
    'alsoInHeldHere' => md.contains(
      RegExp(r'\[Also in \[[^\]]+\]\([^)]+\), held here'),
    ),
    'heldException' => md.contains(' except REQ.owner'),
    'summaryOf' => md.contains(
      'held there except REQ.owner; Summary of [REQ-EXPORT](#REQ-EXPORT)]'
      '{.linked}',
    ),
    'summarisedIn' => md.contains('Summarised in [KEY-1](#KEY-1)'),
    'derivedTwoFields' => md.contains(
      RegExp(r'Derived from (\[[^\]]+\]\([^)]+\)(, )?)+: \w+, \w+'),
    ),
    'extractedFrom' => md.contains(
      '[Extracted from [REQD](#REQ-EXPORT/REQD)]{.linked}',
    ),
    'copyOf' => md.contains('[Copy of [CRIT](#CRIT), edit it there]{.linked}'),
    'copiedTo' => md.contains('Copied to [CRIT](#CSUM/CRIT)'),
    'copyAnchors' => md.contains('<a id="CSUM/CRIT/CRIT-SPEED"></a>'),
    'qualifiedThree' => RegExp(
      r'^#+ <!--\[LNK-REF\]--> <a id="REQ-EXPORT/LNK-1/LNK-REF"></a> ',
      multiLine: true,
    ).hasMatch(md),
    'markerRestored' =>
      edited &&
          !(e['given'] as String).contains('{.linked}') &&
          parsed &&
          reemit,
    'handEditDiscarded' =>
      edited &&
          (e['given'] as String).contains('Copy of [X]') &&
          parsed &&
          reemit,
    'emptyMarker' => md.contains('[]{.linked}\n\n[To be chosen') && parsed,
    'spanKept' => jsonEncode(c['state']).contains('{.linked}') && parsed,
    'dangling' => md.contains(
      '[Also in [BLU REQ-PRESETS](links.blu.tomspecs.md#REQ-PRESETS), held '
      'here',
    ),
    'generatedTrace' => md.contains(
      '::: {.derived label="Generated from each requirement\'s traceability; '
      'edit it there"}\n\n| Requirement | Use cases | Screens | Data entities | '
      'Tests |',
    ),
    'generatedCoverage' => RegExp(
      r'\| Requirement \| Covered \| By \|\n\| --- \| --- \| --- \|\n'
      r'\| \[FRE-REQU-TENANT-LIFECYCLE\]\(#FRE-REQU-TENANT-LIFECYCLE\) \| '
      r'(yes|no) \|',
    ).hasMatch(md),
    'generatedRelationships' => md.contains(
      '| Requirement | Dependency | Related requirement |',
    ),
    'generatedFirst' => RegExp(
      r'^## <!--\[REQCOV\]--> <a id="REQCOV"></a> [^\n]*\n\n'
      r'(\[[^\n]*\]\{\.linked\}\n\n)?::: \{\.derived ',
      multiLine: true,
    ).hasMatch(md),
    'generatedOverview' =>
      md.contains('<!--[RO-TRAC]-->') &&
          md.contains('| Requirement | Use cases | Screens |'),
    'generatedUseCases' => md.contains(
      '| [INEN-INTE-UC-02](#INEN-INTE-UC-02) | | '
      '[FRE-REQU-TENANT-FEATURES](',
    ),
    'generatedEditDiscarded' =>
      edited &&
          (e['given'] as String).contains('| Requirement | Covered |\n') &&
          parsed &&
          reemit,
    'noGenerated' => !md.contains('{.derived'),
    'emptyGenerated' => md.contains(
      '::: {.derived}\n:::\n\n::: {.derived}\nTraced by hand.\n:::',
    ),
    'summaryRowLink' =>
      md.contains('| <a id="TOP-BETA"></a>[TOP-BETA](#TOP-BETA) |') &&
          md.contains('| <a id="TOP-BETA"></a>TOP-BETA |'),
    'noMarkers' =>
      !md.contains('{.linked}') && md.contains('<a id="REQ-EXPORT/REQD"></a>'),
    'roundTrip' => !edited && parsed && reemit,
    'clean' => (e['rejections'] as List).isEmpty,
    _ => throw StateError('unknown intent token "$token"'),
  };
}

// ---------------------------------------------------------------------------
// set_rendition_cases.json — a document set rendered together (SOM §11.11)
// ---------------------------------------------------------------------------

/// The roots of the fixture set and the file each rendition is written to:
/// a stem of the set's own, the root id in lower case (`acme.blu.tomspecs.md`).
const _setFiles = {
  'blueprint': ('acme.blu.tomspecs.md', 'BLU'),
  'detail': ('acme.det.tomspecs.md', 'DET'),
  'screens': ('acme.scr.tomspecs.md', 'SCR'),
};

/// One set rendition case: every member `[file, rootSectionId, state]`
/// rendered by [renderSpecDocumentSet], the renditions by file.
Map<String, Object?> setRenditionCase(SpecModel model, Map<String, dynamic> c) {
  model = _modelOf(model, c);
  final members = [
    for (final m in (c['members'] as List).cast<List>())
      SpecSetRenditionMember(
        m[0] as String,
        SpecDocument()..loadJson(m[2] as Map),
        model.roots.firstWhere((r) => (r.sectionId ?? r.type) == m[1]),
      ),
  ];
  return {'renditions': renderSpecDocumentSet(model, members)};
}

/// The table `set_rendition_cases.json`, its expectations computed live.
Map<String, Object?> buildSetRenditionCases(Map<String, dynamic> meta) {
  final model = SpecModel.fromJson(meta);
  SpecDocument canonical(SpecDocument d) =>
      SpecDocument.fromMarkdown(_rendition(model, d), model).document;

  Map<String, Object?> kase(
    String name,
    List<String> intent,
    List<String> members,
    void Function(Map<String, SpecDocument> docs)? edit,
  ) {
    final docs = _baseSet();
    edit?.call(docs);
    final c = <String, dynamic>{
      'name': name,
      'intent': intent,
      'members': [
        for (final m in members)
          [_setFiles[m]!.$1, _setFiles[m]!.$2, canonical(docs[m]!).toJson()],
      ],
    };
    return {...c, 'expect': setRenditionCase(model, jsonDecode(jsonEncode(c)))};
  }

  return {
    'model': 'links.meta.json',
    'cases': [
      kase(
        'a set with a stem: every link into another document names its file '
        'as the set has it, with no path, and every link resolves',
        ['namedFiles', 'noDeadLinks', 'crossLinks'],
        ['blueprint', 'detail', 'screens'],
        null,
      ),
      kase(
        'a counterpart missing: the Blueprint keeps REQ-PURGE, the detail '
        'document does not, so its pair note says it is held only here and '
        'names no copy there, linked or plain',
        ['namedFiles', 'noDeadLinks', 'heldOnlyHere'],
        ['blueprint', 'detail', 'screens'],
        (d) => d['detail']!.removeListItem('$_det-3'),
      ),
      kase(
        'a document alone links to nothing outside itself',
        ['noDeadLinks', 'noForeignLinks'],
        ['blueprint'],
        null,
      ),
    ],
  };
}

/// Every `(file#anchor)` link target of [md] that names another file.
Iterable<(String, String)> _foreignLinks(String md) sync* {
  for (final m in RegExp(r'\]\(([^)#\s]+)#([^)\s]+)\)').allMatches(md)) {
    yield (m.group(1)!, m.group(2)!);
  }
}

/// Whether the set-rendition intent [token] holds in [c].
bool _setRenditionIntentHolds(String token, Map<String, dynamic> c) {
  final r = ((c['expect'] as Map)['renditions'] as Map).cast<String, String>();
  final anchors = {
    for (final e in r.entries) e.key: specRenditionAnchors(e.value),
  };
  final links = [
    for (final e in r.entries)
      for (final l in _foreignLinks(e.value)) (e.key, l.$1, l.$2),
  ];
  return switch (token) {
    'namedFiles' => links.isNotEmpty && links.every((l) => r.containsKey(l.$2)),
    'noDeadLinks' => links.every((l) => anchors[l.$2]?.contains(l.$3) ?? false),
    'crossLinks' => links.any((l) => l.$1 != l.$2),
    'plainWhereMissing' =>
      r['acme.blu.tomspecs.md']!.contains('DET REQ-PURGE') &&
          !r['acme.blu.tomspecs.md']!.contains('[DET REQ-PURGE]'),
    'heldOnlyHere' =>
      r['acme.blu.tomspecs.md']!.contains('[Held only here, not in DET') &&
          !r['acme.blu.tomspecs.md']!.contains('DET REQ-PURGE'),
    'noForeignLinks' => links.isEmpty,
    _ => false,
  };
}
