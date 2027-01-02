# Review annotations — `tom_som_cpp_runtime`

Reviewers comment on a TomSpecs document inside its text, the agent asks its
questions there, and suggestions are written as inline marks.
`som::SpecReviewAnnotations` reads those annotations out of a document's
content and form-field values and edits them in place. Every edit leaves the
rest of the value byte for byte as it was.

## Table of Contents

- [Overview](#overview)
- [Quick Start](#quick-start)
- [Core Components](#core-components)
- [Operations](#operations)
- [Reviewing inline marks](#reviewing-inline-marks)
- [Release change marks](#release-change-marks)
- [Comparing versions and the semantic diff](#comparing-versions-and-the-semantic-diff)
- [Comments on changes](#comments-on-changes)
- [Extracting answers for a step folder](#extracting-answers-for-a-step-folder)
- [Team reviews](#team-reviews)
- [Three-way merges, take-ins and replays](#three-way-merges-take-ins-and-replays)
- [Change times](#change-times)
- [Ending a review round](#ending-a-review-round)
- [Validation](#validation)
- [Error Handling](#error-handling)
- [Best Practices](#best-practices)

## Overview

The notation is `som_multiplatform_spec_model.md` §11.9 (the subject-matter
tier); this guide covers only the API, declared in
`include/spec_review_annotations.hpp` and included by `tom_som_cpp_runtime.hpp`.
There are three kinds of annotation:

| Kind | Written as |
| --- | --- |
| Comment block | `> ⬆️ **C-12** (Alexis): text` — id and author optional |
| Question block | `> **❓ BQ-81 — topic:** question` … `> **Answer:**`, or the combined `> **❓ Open questions on these fields**` form |
| Inline mark | `{>> … <<}`, `{== … ==}{>> … <<}`, `{++ … ++}`, `{-- … --}`, `{~~ old ~> new ~~}` |

Nothing inside fenced code or an inline code span is an annotation.

The values are visited in one fixed order in all nine runtimes, and that order
is "document order" for every operation: content paths sorted, then form paths
sorted, each with its field names sorted. A position is the 0-based line
within the value; this runtime works on UTF-8 bytes internally and never
exports a byte offset.

## Quick Start

```cpp
#include <iostream>

#include "tom_som_cpp_runtime.hpp"

int main() {
  som::SpecDocument doc;
  doc.setContent("DEMO/SUM",
                 "Sessions expire after 30 minutes.\n\n"
                 "> ⬆️ (Alexis): Too long for kiosks.");
  som::SpecReviewAnnotations review(doc, "DEMO");
  std::cout << review.assignCommentIds().front() << "\n";
  std::cout << *review.list().front().qualifiedId << "\n";
  som::SpecQuestionDraft question;
  question.id = "BQ-1";
  question.topic = "C-1 kiosks";
  question.text = "Kiosks only?";
  review.insertQuestionAfterComment("C-1", question);
  review.setAnswer("BQ-1", "yes");
  std::cout << review.counts().toJson() << "\n";
}
```

Output:

```text
C-1
DEMO C-1
{"questions":1,"openQuestions":0,"answeredQuestions":1,"comments":1,"marks":0}
```

## Core Components

All in namespace `som`.

| Type / function | Role |
| --- | --- |
| `SpecReviewAnnotations` | The operations, over one borrowed `SpecDocument`; `qualifier` is the document id written in front of a comment id cited outside it (`SBP C-12`) |
| `SpecReviewAnnotation` | One listed annotation: `kind`, `path`, `field`, `line`, `id`, `qualifiedId`, `author`, `text`, `context`, `topic`, `starred`, `combined`, `answer`, `markKind`, `newText`, `comment` (`std::nullopt` for the Dart `null`). `toJson()` is the form the conformance corpus pins; `open()` says whether a question is open |
| `SpecReviewAnnotationKind` | `Comment`, `Question`, `Mark`, and `Conflict` for a team review's conflict block (`specReviewAnnotationKindName`) |
| `SpecMarkKind` | `Comment`, `Highlight`, `Insertion`, `Deletion`, `Substitution` (`specMarkKindName`) |
| `SpecQuestionDraft` | A question to insert: `id`, `topic`, `text`, `options`, `recommendation`, `assumption`, `starred`, and `recommended`, the letter whose option is written bold |
| `SpecQuestionOption` | One option of a question: `letter`, `text` (continuation lines joined), `bold` |
| `SpecReviewAnnotationCounts` | `questions`, `openQuestions`, `answeredQuestions`, `comments`, `marks`; `toJson()` |
| `SpecReviewAnnotationError` | An operation named something that is not there (a `std::exception`) |
| `stripAnnotationsText` | One value without its annotations |
| `annotationIssuesText` | The malformed annotations of one value, one `line N: …` each |
| `formatCommentBlock`, `formatQuestionBlock` | The lines a comment or question block is written as |
| `validateReviewAnnotations` | The annotation findings of a `const SpecDocument&` |

## Operations

| Operation | Does |
| --- | --- |
| `list()` | Every annotation, in document order. A question carries its `options`, its `recommended` letter (the bold option, else the option that says "recommended", else the letter of a `*Recommendation:*` line) and its `answerLetter()` (`(b)` or `**(b)**` at the start of the answer). A question of a combined block carries `combined` and the field it asks about as its topic; a comment carries the paragraph before it as `context` |
| `counts()` | The counts a report needs |
| `nextCommentId(floor)` | The id the next comment gets: the highest `C-<n>` in the document (or `floor`, when higher) plus one. Writes nothing |
| `assignCommentIds(floor)` | Writes `**C-<n>**` after the marker of every comment without an id, in document order; returns the ids |
| `paragraphs(path, field)` | The value's paragraphs as `SpecParagraph`, each with its `index` (what `afterParagraph` takes), `startLine` / `endLine` within the value, its `text` and `annotation` (`comment` / `question` for an annotation block). The rule is SOM §11.9.1 "Paragraphs": blank-line separated, a blank line inside fenced code does not end one. A value the document does not hold throws `SpecReviewAnnotationError` |
| `insertComment(path, field, afterParagraph, text, author, id, at)` | A comment block after paragraph `afterParagraph` (0-based; -1 is the start), one blank line on each side; returns its id (the next free one unless `id` is given) |
| `insertQuestion(path, field, afterParagraph, question, at)` | A question block after a paragraph, its header carrying the change time |
| `insertQuestionAfterComment(commentId, question, at)` | A question block directly after a comment block, its header carrying the change time |
| `setAnswer(questionId, answer, author, at)` | Writes the team answer as `**Answer (<time>):**`; an empty answer reopens the question (`**Answer:**`); adds the line when it is missing. With `author`, writes that member's individual answer instead ([Team reviews](#team-reviews)) |
| `editComment(commentId, text, at)` | New text; the marker, id and author stay as written, the change time is updated ([Change times](#change-times)) |
| `resolve(id)` | Removes one comment or question (a qualified comment id is accepted) and one adjacent blank line. A question of a combined block takes only its own lines; the block goes with its last question |
| `applyMark(path, field, index, accept)` | Accepts or rejects inline mark `index` of one value. Accept takes the insertion, the deletion or the new text; reject keeps the old. A highlight or comment mark is removed either way, its text staying |
| `stripped()` | A copy of the document without any annotation, every mark accepted, headlines included, for reading: the strip with `drop: [comments]` (`SpecDocumentStrip`). The document is unchanged |

`field` is `std::nullopt` for a content value. Record each applied comment or
answer in the project's log **before** `resolve` removes it
(`tom_specs_project_flow.md` PF-ITR-REV).

## Reviewing inline marks

| Operation | Does |
| --- | --- |
| `revision()` | The revision the mark ids are stable for (16 hex digits); any change to a value changes it |
| `listMarks(path)` | Every inline mark of the document (`path` omitted) or of a subtree, as `SpecMarkEntry`: `M-<n>` id, `markKind`, `path`, `field`, `oldText` and `newText`, `markup`, the paragraph holding it as `context` |
| `decideMarks(decisions, revision)` | One write: a `std::map<std::string, SpecMarkDecision>` `{id → Accept / Reject / Leave}`. Throws `SpecReviewAnnotationError` (nothing changes) when the document is no longer at `revision`, or when an id is unknown |
| `acceptAllMarks(path)`, `rejectAllMarks(path)` | Every mark under a path, or in the whole document, except change comments, which stay |
| `removeAllAnnotations()` | Every mark accepted (change comments removed too), every conflict's decision applied, and every comment, question and conflict block removed, written back ([Team reviews](#team-reviews)) |
| `som::decideAllMarksText(text, accept)` | One value as accept all / reject all write it |
| `som::applyInlineMarksText(text, accept)` | One value with every mark accepted or rejected and every comment removed |

Each returns a `SpecMarkReport`. `applied` holds one `SpecMarkOutcome` per
mark: id, kind, path, decision, markup and result. `malformed` holds the
`SpecMarkIssue`s in scope (`unclosed`, `nested`, `noArrow`); those marks are
left as written. Every type has a `toJson()`.

| Mark | Accept | Reject |
| --- | --- | --- |
| `{++ added ++}` | `added` | nothing |
| `{-- removed --}` | nothing | `removed` |
| `{~~ old ~> new ~~}` | `new` | `old` |
| `{== text ==}{>> c <<}`, `{== text ==}` | `text` | `text` |
| `{>> c <<}` | nothing | nothing |

A headline takes inline marks too (never a comment or question block, which
`insertComment` / `insertQuestion` refuse with `SpecReviewAnnotationError`): a
marked headline is listed, decided and written under the reserved field
`kSpecHeadlineField` (`@headline`). A headline without a mark is no value of
these operations, so `revision()` is unchanged by it. A typed value (an enum,
`int`, `double`, `num`, `bool`) or a reference holding a change reads as its
**old** value until the change is decided: the typed parsers
(`somTypedReading`) and the validator see that value, never the markup.

The whitespace rules (words never join, an edge space written inside a change
mark is kept after punctuation — `sentence.{++ Next sentence.++}` accepts to
`sentence. Next sentence.` —, no double space and no space before punctuation,
a whole-line mark leaves no blank line) are SOM §11.9.3.

```cpp
som::SpecReviewAnnotations review(doc);
const std::string rev = review.revision();
const auto marks = review.listMarks();
const som::SpecMarkReport report = review.decideMarks(
    {{marks.front().id, som::SpecMarkDecision::Accept}}, rev);
```

### Writing changes as marks

| Operation | Does |
| --- | --- |
| `som::markChangeText(old, new)` | `new` with every difference from `old` marked. Accepting all marks gives `new`, rejecting all gives `old`. Returns a `SpecMarkedChange` (`text`, `exact`) |
| `setMarked(path, field, text, author, at)` | Writes `text` as a marked change against the value there. A value that already holds marks is compared from its original, so a second edit updates its mark |
| `markAgainst(path, field, earlier, author, at)` | Marks the value already written against an earlier version |

`exact` is false only when a difference could not be marked, i.e. a change
inside fenced code. The new text is then written unmarked.

```cpp
const som::SpecMarkedChange r = som::markChangeText(
    "Sessions expire after 30 minutes.", "Sessions expire after 15 minutes.");
std::cout << r.text << "\n";  // Sessions expire after {~~ 30 ~> 15 ~~} minutes.
```

## Release change marks

A release in work marks every change with the change items it serves: the
mark is followed by its change-item token after its attribution (SOM §11.9.3,
*Release change marks*):

```text
Sessions expire after {~~ 30 ~> 15 ~~}{@agent_spec_author 2027-01-01T10:00+01:00}{#CHI-ITEM-3} minutes.
```

| Operation | Does |
| --- | --- |
| `listMarks()` | Lists them too, `releaseChange` true and `changeItems` the items |
| `decideMarks` / `acceptAllMarks` / `rejectAllMarks` | Never decide one: an explicit decision is refused, accept all and reject all report it as skipped (`SpecMarkReport::skipped`, `SpecMarkSkip`) |
| `som::changeMarkText(original, current, next, items, author, at)` | `next` marked against the round `original`, the marks already in `current` updated, never nested (`SpecChangeMarkedText`) |
| `som::releaseCleanText(text)` | The text as the release has it so far: release change marks accepted, review marks left |
| `som::acceptReleaseChangesText` / `som::rejectReleaseChangesText` | The release change marks accepted or rejected |
| `som::releaseChangeMarksOf(text)` | The release change marks with their items (`SpecReleaseChangeMark`) |
| `som::removeAnnotationBlocksText(text)` | The comment, question and conflict blocks removed, the marks kept |

With a change writer (`setChangeWriter`, a `SpecChangeWriter` of the release):

- `setMarked` and `markAgainst` write release change marks of the writer's
  items;
- `decideMarks` and `acceptAllMarks` write an accepted proposal as a release
  change mark, decided in document order;
- `removeAllAnnotations` keeps the release change marks, writes every
  accepted proposal as one, and refuses a conflict block.

A value the document's embedded binding refuses is reported in
`SpecMarkReport::refused` (`SpecMarkRefusal`) and left as it was. The
validation reports a change-item token without a mark
(`changeTokenWithoutMark`), a malformed one (`changeTokenMalformed`) and an
item of neither form (`changeItemInvalid`).

## Comparing versions and the semantic diff

`compareSpecVersions` (spec_version_compare.hpp) compares two versions of one
document per document and per section, never on the whole text:

| Change (`SpecVersionValueKind`) | What it is about |
| --- | --- |
| `content`, `formField`, `headline`, `codeSpec`, `units` | one value; an empty value is no value, a Markdown value differing only in form is no change |
| `item` | a list item of one version only (its values are not listed again) |
| `itemId` | a matched item whose section id changed |
| `order` | a list whose matched items stand in another order |

Items match by section id (stored, else the one the list's pattern gives
their position), then by path; `renamed` maps the earlier item paths to the
later ones. An embedded value's change carries `embedded`: its changes by entry
(`diffEmbeddedValues`, entries matched by the member's item key,
`embeddedValuesEqual` comparing data). `specCompareViewText` and
`specRoundOriginalText` read a value as a view and as the round began;
`specListItemSectionId` and `specListOfItem` name an item's id and its list.

```cpp
som::SpecVersionComparison cmp =
    som::compareSpecVersions(before, after, &model, som::SpecCompareView::Raw);
for (const som::SpecVersionChange& c : cmp.changes)
  std::cout << c.toJson() << "\n";
```

`specDiff` builds the semantic diff of two document sets on it (the files of
one root are fragments, assembled first; a side that is no set is refused,
`SpecDiffRefusal` `fromDocuments` / `toDocuments`):

- each side's marks are read first (`SpecDiffMarks`: `Accept`, `Reject`,
  `Keep`);
- each change is `added`, `removed`, `moved` or `changed` at its path
  (`SpecDiffChange`): a moved item gives `from` / `to` — also an item of one
  side only whose stored section id the other side holds in another list, its
  values then compared by their place inside it; a renamed item `@sectionId`;
  an embedded value one change per entry (`#<key><pointer>`);
- a changed text carries `textDiff` (`markChangeText`), every change the
  heading change ids of its section (`changeIds`);
- `path` keeps the changes at or below a document path.

`specDiffMarkdown` writes the report: the two sides and the counts, then per
document and per section its changes with old, new and diff (a value of several
lines fenced).

## Comments on changes

A change comment is a comment mark that starts with a quote of the change it
is about, written directly after that change:
`{~~ 30 ~> 15 ~~}{>> [~~ 30 ~> 15 ~~] why shorter? <<}`. The quote keeps the
comment readable once the change is decided. The notation is SOM §11.9.3.

| Operation | Does |
| --- | --- |
| `listMarks()` | A change comment's `SpecMarkEntry` carries `quotedChange` (a `SpecQuotedChange`: `kind`, `oldText`, `newText`, `outcome`) and `changeId`, its `comment` being the text after the quote. Its change's entry carries `commentId`. All three are `std::nullopt` on other marks and left out of `toJson()` then |
| `decideMarks`, `applyMark`, `acceptAllMarks`, `rejectAllMarks` | Deciding a change leaves its attached comment, the quote recording `\| accepted` or `\| rejected`. Deciding the comment itself removes it |
| `commentChange(markId, text, author, revision, at)` | Writes a change comment after the change `markId`, its quote taken from the mark; returns the comment's id. `author` and `revision` are optional |
| `editMarkComment(markId, text, revision, at)` | Replaces the comment of a comment mark, change comment or commented highlight. A change comment keeps its quote; the attribution token stays |
| `setMarked(path, field, text)` | Keeps the value's change comments; a comment on a change marked again follows the new mark, detached, with its old quote |

Both writing operations throw `SpecReviewAnnotationError` (nothing changes)
for an unknown id, a stale `revision`, and a text that is empty or holds a
mark delimiter or a blank line; `commentChange` also for a mark that is not a
change or already has a comment, and an `author` that is not a member id. A
quote opened and never closed makes the comment a plain one, and `validate()`
reports it as `annotationMalformed`.

```cpp
som::SpecReviewAnnotations review(doc);
const std::string rev = review.revision();
const som::SpecMarkEntry change = review.listMarks().front();  // {~~ 30 ~> 15 ~~}
const std::string commentId =
    review.commentChange(change.id, "why shorter?", "alice", rev);
review.decideMarks({{change.id, som::SpecMarkDecision::Accept}},
                   review.revision());
// after 15{>> [~~ 30 ~> 15 ~~ | accepted] why shorter? <<}{@alice <now>} minutes
// (<now>: the change time, e.g. 2026-11-07T14:05+01:00 — see Change times)
```

`commentId` is the new comment's `M-<n>`, valid for the revision after the
write.

## Extracting answers for a step folder

A step of the TomSpecs process opens by collecting the reviewer's answers and
comments into its step folder's `answers.md`. The annotations stay in the
document, and the extraction never writes. The API is declared in
`include/spec_answers.hpp`.

| Operation | Does |
| --- | --- |
| `som::extractAnswers(model, doc, label, path)` | A `SpecAnswerExtract`: every question (answered or open), comment and inline mark of the document or of a subtree (`path`, default `std::nullopt`), with its section-id chain and its line in the document's Markdown rendition, in rendition order. Throws as `markdownExportRootWithMap` does |
| `som::renderAnswers(extracts, options)` | The `answers.md` text. Deterministic: the documents in the order given, then their entries. `SpecAnswerRenderOptions` adds the open questions (`includeOpen`) the inline comment threads (`includeCommentThreads`) and the inline marks (`includeMarks`), and sets the `title` |
| `SpecAnswerExtract::counts()` | answered, open, comments, marks: what a step's closing item reports |

An entry (`SpecAnswerEntry`) has a `kind` (`SpecAnswerKind::Answered`, `Open`,
`Comment`, `Mark`). A comment is cited with the document root's id in front
(`SBP C-12`). A comment without an id is listed by its line;
`assignCommentIds` gives it one, when asked. The command line is
`tom_specs_clitool`'s `tomspecs :spec-answers`.

```cpp
som::SpecAnswerExtract x = som::extractAnswers(model, doc, "tom_uam.sbp");
som::SpecAnswerRenderOptions options;
options.includeOpen = true;
std::ofstream("answers.md") << som::renderAnswers({x}, options);
std::cout << x.counts().toJson() << "\n";
// {"answered":75,"open":269,"comments":0,"marks":0}
```

## Team reviews

A team review adds four notations to a merged document: an attribution token
after a mark (`{++ text ++}{@alice}`, votes as `{@agent +alice -bob}`),
individual answers (`**Answer (alice, bob):**` before the team's
`**Answer:**`), conflict blocks (`> ⚖️ **X-3 — topic:** …` with a
`**Decision:**`) and `open:` answers for items the team leaves unresolved. They
are `som_multiplatform_spec_model.md` §11.9.8, with their cases in
`tom_som_conformance/corpus/team_annotation_cases.json`. The merge of a round's
returned copies into one document in that notation, `mergeReviews`, is SOM §11.9.9,
with its cases in `tom_som_conformance/corpus/review_merge_cases.json`.

The runtime reads and writes all four, and its conformance driver runs both
case files.

**Reading.** `SpecReviewAnnotations` lists the notation with the operations
above:

| Notation | Listed as |
| --- | --- |
| Attribution token | Part of its mark: in the `markup`, removed with the mark by every decision. `SpecReviewAnnotation` and `SpecMarkEntry` carry `authors` (member ids) and `votes` (`SpecMarkVote`: `member`, `accept`), both empty without a token |
| Individual answers | `SpecReviewAnnotation::answers`: `SpecIndividualAnswer` (`members`, `answer`, `answerLetter()`), in the order written. The question's `text` ends before the first of them; `answer` stays the team's |
| Conflict block | Kind `SpecReviewAnnotationKind::Conflict` (`"conflict"`): `id`, `qualifiedId`, `topic`, `text`, `base`, `alternatives` (`SpecConflictAlternative`: `letter`, `members`, `text`), the decision as `answer` (`decision` in JSON), `decisionLetter()` (`a`…, `base` or nullopt), `open()`, `unresolved()`. `paragraphs()` marks the block `conflict` |
| `open:` | `unresolved()` true and `open()` false on the question or conflict; a question's `answerLetter()` is then nullopt |

`counts()` adds `unresolvedQuestions` (also counted as answered), `conflicts`
and `openConflicts`. The `toJson(bool team = false)` of the listing types,
`SpecReviewAnnotationCounts` and `SpecMarkReport` gives with `team` the members
`team_annotation_cases.json` pins; without it they are the forms of the older
case files.

**Writing.** `setAnswer(questionId, answer, author)` writes that member's
individual answer instead of the team's, grouped by SOM §11.9.8: a plain
letter answer joins the line with the same answer, a commented one gets its own
line, an empty one only takes the member out. An author that is not a member id
(`som::isReviewMemberId`) throws `SpecReviewAnnotationError`.
`removeAllAnnotations()` applies every conflict's decision and lists it in the
report's `conflicts` (`SpecConflictOutcome`: `id`, `path`, `field`, `line`,
`decision`, `result`); it throws `SpecReviewAnnotationError`, changing nothing,
while a conflict is open, unresolved or malformed. A structural conflict
(`Item removed`, `Item moved`, `Headline changed`) only loses its block: its
decision is the caller's to apply. `stripped()` keeps a conflict's base text and
drops the block. `som::formatConflictBlock(id, topic, text, base,
alternatives)` gives the lines of a block.

**Merging.** `som::mergeReviews` (`spec_review_merge.hpp`) merges the returned
copies into a new document and returns a `SpecReviewMergeResult<D>` (`merged`,
`report`); neither the base nor a copy is changed.

| Overload | Merges |
| --- | --- |
| `mergeReviews(model, base, copies, options)` | A `SpecDocument` by the paths of `model`, list items matched by section id; `copies` are `SpecReviewedDocument`s (`member`, `document`) |
| `mergeReviews(base, copies, options)` | A Markdown string by heading path; `copies` are `SpecReviewedMarkdown`s (`member`, `document`) |

`copies` are in round order, each `member` a `SpecReviewMember` (`memberId`,
`displayName`, `role`). `SpecReviewMergeOptions` holds `team` (the members the
round started with), `date` (ISO 8601: the revision entry's date and every
generated list-item id's), `author` and `questionPrefix` (default `RQ`).

A copy whose structure does not fit the base (a path the model does not
resolve; other headings in Markdown) throws `SpecReviewMergeError` and nothing
is merged. The report, `SpecReviewMergeReport`, lists in merged document
order `reviewers` (with `guest`), `conflicts` (`id`, `path`, `field`,
`paragraph`, `members`), `votes`, `unanimous`, `answers`, `comments`,
`additions`, `guestQuestions` and the `revision` entry (nullopt without a
revision history); `toJson()` is the form `review_merge_cases.json` pins.

```cpp
#include "tom_som_cpp_runtime.hpp"

auto doc = [](const std::string& text) {
  som::SpecDocument d;
  d.setContent("DEMO/SUM", text);
  return d;
};
const std::vector<som::SpecReviewMember> team{
    {"alice", "Alice Owner", "Product owner"},
    {"bob", "Bob Dev", "Developer"},
};
som::SpecReviewMergeOptions options;
options.team = team;
options.date = "2026-11-05";
options.author = "Alice Owner";
const auto result = som::mergeReviews(
    model, doc("Sessions expire after 30 minutes."),
    {{team[0], doc("Sessions expire after 15 minutes.")},
     {team[1], doc("Sessions expire after 15 minutes.")}},
    options);
std::cout << result.merged.content("DEMO/SUM") << "\n";
std::cout << result.report.conflicts.size() << "\n";
```

Output:

```text
Sessions expire after {~~ 30 ~> 15 ~~}{@alice,bob} minutes.
0
```

A unit whose copy no longer holds more than 16 of the base's marks as written
is read as an edit (step 4 of SOM §11.9.9): the decision combinations would
grow past 65536.

## Three-way merges, take-ins and replays

The team review merge's engine also merges two versions of a specification
against their common base (`tom_specs_release_cycles.md` §RCY-PAR-TAK). Where
the review merge writes each copy's change as an attributed mark, the
three-way merge takes a change as written.

| Function | What it does |
| --- | --- |
| `mergeThreeWay(base, ours, theirs, options)` (`spec_three_way_merge.hpp`) | Ours with their changes taken: list items matched by section id (added, removed, moved within a list or to another one), values merged per paragraph, form field (by name), typed value and headline, embedded YAML as data by the section type's item key, heading change ids as sets; a value both sides changed differently keeps the base's (or ours, `conflictKeepsOurs`) beside an `X-<n>` conflict block. `SpecThreeWayOptions`: `model`, `oursLabel`, `theirsLabel`, `path` (only their changes at or below it), `view` (how texts are compared), `mergeChangeIds`. Answers `SpecThreeWayResult` (`merged`, `report`: `merged`, `conflicts`, `added`, `removed`, `moved`, `renamed`; `clean()`). |
| `splitIntoFragments(model, merged, fragments)` | A merged assembly cut back into its fragments, every value to the fragment holding it or its nearest ancestor, by section id. |
| `takeIn(model, release, from, base, options)` (`spec_take_in.hpp`) | Another line's released release taken into a release in work: merged per root with the release's change marks accepted for comparison and kept, every taken change written as release change marks naming the qualified items of its section in `from` (`1.0.2:CHI-ITEM-1`), the `PRM`'s `takenIn` entry, the set checks (`syncReport`) and the overlap with the impact set (`options.impact`). Throws `SpecTakeInRefusal` (`noBase`, `pastPhase3`, `notReleased`, `wrongDirection`, `baseMismatch`, `prmInvalid`); a version taken in already answers `alreadyTakenIn`. |
| `takeInFlowsForward(from, into)` | Whether results may flow from one release into another (§RCY-PAR-FWD). |
| `replay(model, items, onto, options)` (`spec_replay.hpp`) | A new patch release on the released release `onto` (`createReleaseFolder`) whose change set replays the items of the released release `items` (`replaces: <version>:<item>`, status `proposed`) and whose `replays` names the version. Throws `SpecReplayRefusal` (`SpecReplayRefusalCode`) or `SpecReleaseFolderRefusal`. |
| `oweReplay(model, release, items, date)` | Records in a release in work that it owes a replay (`owedReplays`); `alreadyOwed` when it does. |
| `owedReplayStates(release, product)` | Each owed replay of the release, settled once a release of the product names the version in its `replays`. |

The conformance corpus pins them in `three_way_merge_cases.json`,
`take_in_cases.json` and `replay_cases.json`.

## Change times

Every annotation records when it was last changed, next to its author, so a
reviewer sees what is new since the last round (SOM §11.9.10). The time is
minutes with the writer's UTC offset, `2026-11-07T14:05+01:00`:

| Annotation | Written as |
| --- | --- |
| Inline mark | last word of its attribution token, `{@alice 2026-11-07T14:05+01:00}` or `{@2026-11-07T14:05+01:00}` |
| Comment block | last part of the header's parentheses, `(Alexis, 2026-11-07T14:05+01:00):` |
| Individual answer | last part of the member list, `**Answer (alice, 2026-11-07T14:05+01:00):**` |
| Question | in parentheses after the id, `**❓ BQ-1 (2026-11-07T14:05+01:00) — Timeout:**` |
| Team answer | in the label's parentheses, `**Answer (2026-11-07T14:05+01:00):**` (a time alone marks the team's answer) |

The writes record it, each with an optional `at` (ISO 8601 with an offset or
`Z`; seconds are cut, any other shape throws `SpecReviewAnnotationError` and
nothing changes): `insertComment`, `editComment` (the author stays),
`commentChange`, `editMarkComment` (authors and votes stay), `setMarked` and
`markAgainst` (both take an optional `author`; a mark written again unchanged
keeps its token), `insertQuestion` and `insertQuestionAfterComment` (the
header), and `setAnswer` (an individual answer with an `author`, else the team
answer; reopening writes `**Answer:**` without a time). Without `at` the time comes
from the `SpecReviewAnnotations::Clock` (a `std::function<std::string()>`) the
`SpecReviewAnnotations` was constructed with, else from the system clock.
Deciding, voting, answering and merging keep the times; removing an
annotation takes its time with it. `som::normalizeReviewTime`,
`som::isReviewTime` and `som::systemReviewTime` are the helpers.

Reading reports `changedAt` on `SpecReviewAnnotation` (comments, marks and
questions — a question's is its header time), `SpecMarkEntry` and
`SpecIndividualAnswer`, and `answerChangedAt` (the team answer's time) on a
question; `toJson()` writes each only when there is one.
`reviewTeamAnswerTimes` lists the team answers' times by question id; merging
copies carries a copy's team-answer time into the member's individual
answer.

```cpp
som::SpecDocument doc;
doc.setContent("SBP/INSC", "Sessions expire after 15 minutes.");
som::SpecReviewAnnotations review(
    doc, std::nullopt, [] { return std::string("2026-11-07T14:05+01:00"); });
review.insertComment("SBP/INSC", std::nullopt, 0, "Why 15?", "alexis");
// > ⬆️ **C-1** (alexis, 2026-11-07T14:05+01:00): Why 15?
review.editComment("C-1", "Why 15 and not 20?", "2026-11-08T09:00Z");
// > ⬆️ **C-1** (alexis, 2026-11-08T09:00Z): Why 15 and not 20?
```

## Ending a review round

When a review round of a release in work ends, `roundEnd` writes the round
change report and clears the release change marks. It takes the release
document and the documents as they were at the round start and as they are
now (file name and document; the files of one root are fragments):

```cpp
som::SpecRoundEnd r = som::roundEnd(model, prm, atStart, now, "round-2",
                                    "03_review", fromCommit, toCommit);
r.report;   // change-report/1.0 Markdown, its CHANGES YAML section
r.changes;  // SpecRoundChange: the change, chain, changeItems, unattributed
r.cleaned;  // the documents with every release change mark accepted
```

- A change's change items are the tokens of the release change marks in its
  value, else (an item, an order, `codeSpec`, `units`, a key of an embedded
  value that is no prose) the heading change ids of its section. A value
  whose text with every mark rejected differs from the round start's, or a
  recorded change whose heading names no id, is `unattributed` — never in the
  initial development.
- The dependency update's planning writes (`specPlanningWrites`, spec_dep_update) are listed
  apart (`planningWrites`, the report's `PLANNING` section, `change-report/1.2`)
  and never unattributed.
- Reviewers' proposals and heading change ids stay in `cleaned`; only the
  release change marks are accepted. `reportOnly` writes the report alone.
- Refusals: `SpecRoundEndRefusal` — `prmInvalid`, `notInWork`,
  `fromDocuments`, `toDocuments` (the set's refusal in `setJson`).

`baseToReleaseReport` compares a release with its base the same way
(`kind: base-to-release`), each change attributed by its section's heading
change ids. `SpecChangeReport::read` reads a report back (its embedded section
checked against `change-report/1.1`); `sectionHistory` follows one section
through a release's round reports — by path, then by its section-id chain,
whose renames the reports record — and writes its history: the section at the
release's base with every change of the release marked, then round by round.
`releaseReport` puts the round reports, the base-to-release report, the
completeness check (`escapedChange`) and the index together.

## Validation

`validateDocument` reports annotation findings as its last group, ordered by
path (`validate()` / `validateReviewAnnotations` give the group alone):

| Code | When |
| --- | --- |
| `kSpecValidationCodeAnnotationMisplaced` (`annotationMisplaced`) | A comment or question block inside a form field's value |
| `kSpecValidationCodeAnnotationMalformed` (`annotationMalformed`) | An unclosed or nested mark, a substitution without `~>`, a comment id that is not `C-<n>`, a question header that is not `**❓ <ID> — <topic>:**`, a question or answer inside a comment block |
| `kSpecValidationCodeDuplicateAnnotationId` (`duplicateAnnotationId`) | A comment or question id used twice in one document |

They are findings, never parse rejections: the document still loads.

## Error Handling

Every operation that names a comment, a question, a paragraph or a mark that is
not there throws `SpecReviewAnnotationError` and changes nothing. `list`,
`counts`, `nextCommentId` and `stripped` never throw.

## Best Practices

- Call `assignCommentIds` when a reviewed document comes back, so every
  comment can be cited and logged by id.
- Pass the comment log's highest number as `floor`, so a number freed by a
  resolved comment is not handed out again.
- Never write `stripped()` back: annotations are removed one at a time, after
  their item is applied and logged.
