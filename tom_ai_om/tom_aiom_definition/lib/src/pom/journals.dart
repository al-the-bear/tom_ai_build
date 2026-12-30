// The POM journals (04a_agkit6): the host trail, the Q&A journal, memory (curated sections, stamped fact entries,
// candidates) and the review records. Every concept here is a Markdown file of entries
// (`FileFormat.markdownEntries`): no schema is generated; each class describes ONE entry's JSON form, the fields a
// parser extracts from an entry. The grammars are in ai_runtime_261230_04a_agkit6_grammar.md; the doc comments follow
// the extension's own code (tom_vscode_extension src/services/hostTrail.ts, src/utils/qaJournal.ts,
// src/services/memory-service.ts, src/services/questMemoryFiles.ts, src/utils/reviewRecords.ts,
// src/services/reviewTools.ts), angle brackets of placeholders such as `<quest>` included.

// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment

import 'package:tom_om_generator_base/annotations.dart';

/// A host slug: the host name's first label, lower case, every character but `a-z`, `0-9`, `_` and `-` replaced by `_`
/// (src/utils/hostSlug.ts).
const hostSlugPattern = r'^[a-z0-9_-]+$';

/// A session name: letters, digits, `_` and `-`, starting with a letter or digit; a process run's session adds
/// `@<run>` (src/utils/runSessions.ts).
const journalSessionPattern = r'^[A-Za-z0-9][A-Za-z0-9_-]*(?:@[A-Za-z0-9][A-Za-z0-9_-]*)?$';

/// An ISO time as the writers stamp it (`Date.toISOString()`), UTC with milliseconds.
const isoUtcPattern = r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$';

// ---------------------------------------------------------------------------------------------------------------------
// 1. The host trail
// ---------------------------------------------------------------------------------------------------------------------

/// One prompt/answer turn of a host's compact trail `_ai/quests/<quest>/history/trail.<host>.md`: the prompt as the
/// user (or the queue) sent it and the turn's final answer, no inner steps, no tool calls. One entry per turn of every
/// session of the host whose setting `contributesToTrailAndMemory` is on, oldest first; each host writes only its own
/// file, and every host's file read together is the quest's trail (the source of its history and memory).
///
/// An entry is a block of marker lines: the header `<!--tom-trail-turn {json}-->` (the JSON holds `id`, `time`,
/// `host`, `session`, `profile`, `model`, in that order, `--` written `--`), a reader's title line
/// `### <time> · <session> · <model>` (not part of the entry), `<!--tom-trail-prompt-->`, the prompt's lines,
/// `<!--tom-trail-answer-->`, the answer's lines, `<!--tom-trail-end-->`, then a blank line. A text line that starts
/// with `<!--tom-trail-` after any number of backslashes is written with one more leading backslash and read back with
/// one less. A block without its end marker, or whose header does not read or has no `id`, is skipped.
///
/// Appended by its host (src/services/hostTrail.ts appendHostTrailTurn); over `trail.compact.maxEntries` turns the
/// file is rewritten without its oldest turns that the history watermark (`history/history.watermark.json`) covers.
/// A session's live trail (`history/<host>/sessions/<session>/live-trail.md`) is another concept, not this one.
@StoredIn('quests/{quest}/history/trail.{host}.md', format: FileFormat.markdownEntries)
@WriteDiscipline(WriteMode.appendOnlyPerHost)
class HostTrailEntry {
  /// The request id the prompt was sent with, unique per turn (observed: `<8 hex>_<8 hex>`).
  @Field(required: true, minLength: 1)
  String id = '';

  /// ISO time the prompt was sent.
  @Field(required: true, type: 'date-time')
  String time = '';

  /// The host that wrote the turn: the host slug of the file name.
  @Field(required: true, pattern: hostSlugPattern)
  String host = '';

  /// The session the turn ran in (a bare `default` is `default@default`).
  @Field(required: true, pattern: journalSessionPattern)
  String session = '';

  /// The Anthropic profile the turn ran with; empty when none was recorded.
  @Field(required: true)
  String profile = '';

  /// The model the turn ran with; empty when none was recorded.
  @Field(required: true)
  String model = '';

  /// The prompt as sent, its lines unescaped, joined with `\n`.
  @Field(required: true, mediaType: 'text/markdown')
  String prompt = '';

  /// The turn's final answer, its lines unescaped, joined with `\n`; empty when the turn gave none.
  @Field(required: true, mediaType: 'text/markdown')
  String answer = '';
}

// ---------------------------------------------------------------------------------------------------------------------
// 2. The Q&A journal
// ---------------------------------------------------------------------------------------------------------------------

/// One block of a quest's Q&A journal `_ai/quests/<quest>/qa.<host>.<quest>.md`, one file per host at the quest
/// folder's top level, tracked and written only by its host; every host's file read together, sorted by time, is the
/// quest's journal. A block is one event: `question` (a question put to the user), `answer` (the user's answer, naming
/// the question in `questionId`; a question without an answer block is still open), `answerGiven` (an answer an agent
/// gave with tomAi_answerUser) or `decision` (a process decision).
///
/// A block starts with the metadata line `<!-- qa {json} -->` (`id`, `kind`, `time`, `host` and the short fields; `<`
/// and `>` written `<` / `>`); a readable heading `### <time> · <Label>[: <title>]` and a facts list follow
/// (for people, not read); then the free texts, each a `#### <label>` line (`Question <n>`, `User's question`,
/// `Answer`, `Details`) followed by the text with every line quoted `> ` (an empty line `>`). Text before the first
/// metadata line is the preamble (`# Q&A — <quest> (<host>)` and a paragraph), written once when the file is created.
///
/// Appended by its host (src/utils/qaJournal.ts appendQaBlocks); a block is never rewritten.
@StoredIn('quests/{quest}/qa.{host}.{quest}.md', format: FileFormat.markdownEntries)
@WriteDiscipline(WriteMode.appendOnlyPerHost)
class QaJournalEntry {
  /// The block id, unique in the quest (written `<prefix><base36 time>-<pid><counter><random>`, the prefix `q`, `a`
  /// or `d`; migrated blocks `q-v11-...`).
  @Field(required: true, minLength: 1)
  String id = '';

  /// The event.
  @Field(required: true, values: ['question', 'answer', 'answerGiven', 'decision'], defaultValue: 'question')
  String kind = 'question';

  /// ISO time of the event.
  @Field(required: true, type: 'date-time')
  String time = '';

  /// The host that wrote it (the file's host); a reader takes the file name's host when it is empty.
  @Field(required: true, pattern: hostSlugPattern)
  String host = '';

  /// The asking (or answering) session.
  @Field(pattern: journalSessionPattern)
  String? session;

  /// The process run (lane) it happened in.
  String? run;

  /// The queue item it happened in.
  String? queueItemId;

  /// `question`: the asking tool (an `answer` repeats it), e.g. `tomAi_askUser`.
  String? tool;

  /// `question`, `answerGiven`, `decision`: the title (an `answer` repeats the question's).
  @Field(mediaType: 'text/markdown')
  String? title;

  /// `question`: the questions, in order (the `#### Question <n>` sections).
  List<String>? questions;

  /// `question`: the choices offered (button / item labels).
  List<String>? choices;

  /// `answer`: the id of the question it answers.
  String? questionId;

  /// `answer`, `answerGiven`: the text (the `#### Answer` section).
  @Field(mediaType: 'text/markdown')
  String? answer;

  /// `answer`: what produced it (`vscode`, `telegram`, `timeout`, `cancel`, `queue item`, ...).
  String? source;

  /// `answerGiven`: the user's question, quoted (the `#### User's question` section).
  @Field(mediaType: 'text/markdown')
  String? userQuestion;

  /// `answerGiven`: the answer's id in this machine's answer store.
  String? answerId;

  /// `answerGiven`: the suggested prompts, by label.
  List<String>? suggestedPrompts;

  /// `answerGiven`: the suggested todos, as `<id> — <title>`.
  List<String>? suggestedTodos;

  /// `decision`: the details (the `#### Details` section).
  @Field(mediaType: 'text/markdown')
  String? details;
}

// ---------------------------------------------------------------------------------------------------------------------
// 3. Memory
// ---------------------------------------------------------------------------------------------------------------------

/// One section of a curated memory file `_ai/quests/<quest>/memory/<file>.md` — every file of the memory folder that is
/// not a candidates file: `facts.md` (the default), a profile's bucket `facts-<suffix>.md`, any other name. Written
/// deliberately (the memory tools, the user's remember / forget, the Memory panel) and shared by every host.
///
/// A section is a `## <heading>` line and the lines up to the next one; a `##` line inside fenced code (``` or ~~~) is
/// no heading; the text before the first heading is the preamble, a section without a heading. The body is free
/// Markdown; its stamped bullets `- <iso time> [<host>] <text>` are the file's fact entries ([MemoryFactEntry]).
/// Edited in place (tomAi_updateMemory replaces a section's body, tomAi_saveMemory appends or replaces one); merged
/// across hosts section by section (the `ai-md-sections` merge driver).
@StoredIn('quests/{quest}/memory/{file}.md', format: FileFormat.markdownEntries)
@WriteDiscipline(WriteMode.documentEdit)
class MemoryCuratedSection {
  /// The heading's text after `## `; absent for the preamble.
  @Field(minLength: 1)
  String? heading;

  /// The n-th repeat of the same heading in the file, from 0 (sections are matched by heading and repeat).
  @Field(defaultValue: 0, minimum: 0)
  int? occurrence;

  /// The lines after the heading up to the next section, joined with `\n`, the blank lines around them trimmed.
  @Field(required: true, mediaType: 'text/markdown')
  String body = '';
}

/// A stamped fact entry of a curated memory file: one line `- <iso time> [<host>] <text>`. Lines without the stamp
/// (headings, plain bullets, prose) are no entries. The memory tools' merge-and-sort write (`prepend`) re-serialises a
/// file as its entries alone, deduplicated by `(ts, text)`, newest first.
@StoredIn('quests/{quest}/memory/{file}.md', format: FileFormat.markdownEntries)
@WriteDiscipline(WriteMode.documentEdit)
class MemoryFactEntry {
  /// When the entry was first written (ISO 8601, `Z` or an offset).
  @Field(required: true, type: 'date-time')
  String ts = '';

  /// The host that wrote it, as `os.hostname()` spelled it (e.g. `host1.local`), or `legacy` for migrated content.
  @Field(required: true)
  String host = '';

  /// The fact.
  @Field(required: true, minLength: 1, mediaType: 'text/markdown')
  String text = '';
}

/// A memory candidate: one line of a host's candidates file `_ai/quests/<quest>/memory/candidates.<host>.md`, written
/// by the automatic memory extraction on that host only, newest first:
/// `- <iso time> [<host>] {session=<session> file=<curated file>} <fact>`. The prefix names the session the fact was
/// extracted in (no space; empty when none) and the curated file it is meant for; `%`, `}`, a space in the session and
/// a line break are percent-encoded (`%25`, `%7D`, `%20`, `%0A`). To promote a candidate, its fact is saved into its
/// curated file and its line removed. The extraction rewrites its host's file whole (merge, deduplicate by
/// `(ts, text)`, newest first); no other host writes it.
@StoredIn('quests/{quest}/memory/candidates.{host}.md', format: FileFormat.markdownEntries)
@WriteDiscipline(WriteMode.appendOnlyPerHost)
class MemoryCandidate {
  /// When the candidate was extracted (ISO 8601, `Z` or an offset).
  @Field(required: true, type: 'date-time')
  String ts = '';

  /// The host that extracted it, as `os.hostname()` spelled it (the file name carries the host slug).
  @Field(required: true)
  String host = '';

  /// The session it was extracted in, decoded; absent when the prefix names none.
  @Field(pattern: journalSessionPattern)
  String? session;

  /// The curated file it is meant for, decoded (`facts.md` when none is named); absent on a line without the prefix.
  @Field(minLength: 1)
  String? targetFile;

  /// The fact.
  @Field(required: true, minLength: 1, mediaType: 'text/markdown')
  String text = '';
}

// ---------------------------------------------------------------------------------------------------------------------
// 4. Reviews
// ---------------------------------------------------------------------------------------------------------------------

/// One change range a review round looked at (a `## Ranges` line).
class ReviewRange {
  /// The repository (its repos.yaml path).
  @Field(required: true, minLength: 1)
  String repository = '';

  /// `branch` (the unit's branch from its base) or `main` (the followed branch since the unit started).
  @Field(required: true, values: ['branch', 'main'], defaultValue: 'main')
  String on = 'main';

  /// The branch, for a range on a branch.
  String? branch;

  /// The range's first commit, its first 10 characters.
  @Field(required: true, pattern: r'^[0-9a-f]{0,10}$')
  String from = '';

  /// The range's last commit, its first 10 characters.
  @Field(required: true, pattern: r'^[0-9a-f]{0,10}$')
  String to = '';

  /// The commits in the range.
  @Field(required: true, minimum: 0, defaultValue: 0)
  int commits = 0;

  /// The commits in the range by others than the unit's work; absent when none.
  @Field(minimum: 1)
  int? byOthers;
}

/// One row of the checklist (`## Checks`).
class ReviewCheckRow {
  /// The check: completeness, correctness, analysis, tests, documentation, scope, commits (rows 1–7, in that order).
  @Field(
    required: true,
    values: ['completeness', 'correctness', 'analysis', 'tests', 'documentation', 'scope', 'commits'],
    defaultValue: 'completeness',
  )
  String check = 'completeness';

  /// The result; absent when the round recorded none for the check (written `—`).
  @Field(values: ['passed', 'failed', 'n/a'])
  String? result;

  /// The note, on one line (`|` written `\|`, line breaks as spaces); absent when empty.
  @Field(mediaType: 'text/markdown')
  String? note;
}

/// One finding of the round (`## Findings`).
class ReviewFinding {
  /// `R<round>-<n>`.
  @Field(required: true, pattern: r'^R[1-9][0-9]*-[1-9][0-9]*$')
  String id = '';

  /// `blocking` or `advisory`.
  @Field(required: true, values: ['blocking', 'advisory'], defaultValue: 'blocking')
  String severity = 'blocking';

  /// The repository it is in (repos.yaml path); absent: the workspace as a whole.
  String? repository;

  /// The check it belongs to.
  @Field(values: ['completeness', 'correctness', 'analysis', 'tests', 'documentation', 'scope', 'commits'])
  String? check;

  /// What was found.
  @Field(required: true, minLength: 1, mediaType: 'text/markdown')
  String text = '';

  /// The change it requires (the `  - Required change:` line).
  @Field(mediaType: 'text/markdown')
  String? change;
}

/// A finding of an earlier round and whether this round found it fixed (`## Earlier findings`).
class ReviewEarlierFinding {
  /// The finding's id, `R<round>-<n>`.
  @Field(required: true, pattern: r'^R[1-9][0-9]*-[1-9][0-9]*$')
  String id = '';

  /// `fixed` or `still open`.
  @Field(required: true, values: ['fixed', 'still open'], defaultValue: 'fixed')
  String status = 'fixed';

  /// The finding's text.
  @Field(required: true, mediaType: 'text/markdown')
  String text = '';
}

/// A review round's record `_ai/quests/<quest>/reviews/<unit>/review-<round>.md`, written by tomAi_recordReview for a
/// group or a single todo (the unit): the title `# Review round <round> of <unit>`, the facts list (quest, verdict,
/// recorded time and recorder), then the sections `## Ranges`, `## Checks` (a table of the seven checks),
/// `## Findings` and, from round 2, `## Earlier findings`. It is for reading: the unit's machine state is
/// `reviews/<unit>/state.yaml` beside it. Written once per round (a second verdict for a round is refused); never
/// edited afterwards.
@StoredIn('quests/{quest}/reviews/{unit}/review-{round}.md', format: FileFormat.markdownEntries)
@WriteDiscipline(WriteMode.plainRewrite)
class ReviewRecord {
  /// The unit reviewed: a group or todo id of the quest (the folder's name).
  @Field(required: true, minLength: 1)
  String unit = '';

  /// The quest the unit belongs to.
  @Field(required: true, pattern: r'^[a-z0-9][a-z0-9_]*$')
  String quest = '';

  /// The round, from 1 (the file name's number).
  @Field(required: true, minimum: 1, defaultValue: 1)
  int round = 1;

  /// The verdict: round 1 fails on any finding, later rounds only on a blocking one; `inconclusive` does not count.
  @Field(required: true, values: ['passed', 'failed', 'inconclusive'], defaultValue: 'failed')
  String verdict = 'failed';

  /// When the verdict was recorded (ISO time).
  @Field(required: true, type: 'date-time')
  String at = '';

  /// Who recorded it (e.g. `agent`).
  String? by;

  /// The change ranges looked at; empty when none was recorded.
  @Field(required: true)
  List<ReviewRange> ranges = [];

  /// The checklist, in the order of the checks.
  @Field(required: true)
  List<ReviewCheckRow> checks = [];

  /// The round's findings; empty for `- none`.
  @Field(required: true)
  List<ReviewFinding> findings = [];

  /// The earlier rounds' findings with their status; absent in round 1.
  List<ReviewEarlierFinding>? earlierFindings;
}
