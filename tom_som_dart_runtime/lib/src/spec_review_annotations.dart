/// Review annotations in content values (SOM §11.9): comment blocks, question
/// blocks and CriticMarkup inline marks, and the team-review notation built on
/// them (SOM §11.9.8): attribution tokens, individual answers, conflict blocks and
/// `open:` answers.
///
/// An annotation is text inside a content value or a form-field value. This
/// library reads it out of that text and edits it in place, and every edit is
/// byte-stable outside the annotation it touches. The notation itself is
/// `som_multiplatform_spec_model.md` §11.9.
///
/// Positions are **0-based line numbers within the value**, never character
/// offsets: the nine runtimes count characters in different units, and a line
/// number is the same in all of them.
library;

import 'dart:convert';

import 'spec_document.dart';
import 'spec_value_markdown.dart';
import 'spec_document_strip.dart';
import 'spec_embedded.dart';
import 'spec_model.dart';
import 'spec_reflection.dart';
import 'release/spec_change_items.dart';
import 'release/spec_change_marks.dart';
import 'spec_validator.dart';

/// The kinds of annotation (SOM §11.9): the three of SOM §11.9.1–11.9.3 and the
/// conflict block a team review adds (SOM §11.9.8).
enum SpecReviewAnnotationKind {
  /// A reviewer's comment block, `> ⬆️ **C-12** (Alexis): …`.
  comment,

  /// One question of a question block, `> **❓ BQ-81 — topic:** …`.
  question,

  /// A CriticMarkup inline mark.
  mark,

  /// A conflict block, `> ⚖️ **X-3 — Conflicting changes:** …` (SOM §11.9.8).
  conflict,
}

/// The five CriticMarkup inline marks (SOM §11.9.3).
enum SpecMarkKind {
  /// `{>> comment <<}`.
  comment,

  /// `{== text ==}`, optionally followed by `{>> comment <<}`.
  highlight,

  /// `{++ added ++}`.
  insertion,

  /// `{-- removed --}`.
  deletion,

  /// `{~~ old ~> new ~~}`.
  substitution,
}

/// One paragraph of a value (SOM §11.9.1, "Paragraphs"): a run of non-blank
/// lines, where a blank line inside fenced code does not end the run. Its
/// [index] is what `afterParagraph` of the inserts takes.
class SpecParagraph {
  /// The 0-based position among the value's paragraphs.
  final int index;

  /// The 0-based first line within the value.
  final int startLine;

  /// The 0-based last line within the value (inclusive).
  final int endLine;

  /// The paragraph's lines, verbatim, joined with `\n`.
  final String text;

  /// `comment`, `question` or `conflict` when the paragraph opens with an
  /// annotation block of that kind, else null.
  final String? annotation;

  /// Creates a paragraph.
  const SpecParagraph({
    required this.index,
    required this.startLine,
    required this.endLine,
    required this.text,
    this.annotation,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'index': index,
    'startLine': startLine,
    'endLine': endLine,
    'text': text,
    'annotation': annotation,
  };
}

/// One option of a question (SOM §11.9.2): `- (a) text`, or `- **(b)** text`
/// for the recommended one.
class SpecQuestionOption {
  /// The lowercase letter.
  final String letter;

  /// The option's text, its continuation lines joined with one space.
  final String text;

  /// Whether the option is written bold — the recommended one.
  final bool bold;

  /// Creates an option.
  const SpecQuestionOption(this.letter, this.text, {this.bold = false});

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'letter': letter,
    'text': text,
    'bold': bold,
  };
}

/// A reviewer's vote on a mark someone else proposed (SOM §11.9.8): `+id`
/// accepts it, `-id` rejects it.
enum SpecVote {
  /// `+<id>`: the reviewer takes the change.
  accept,

  /// `-<id>`: the reviewer undoes the change.
  reject,
}

/// One reviewer's vote on a mark someone else proposed (SOM §11.9.8).
class SpecMarkVote {
  /// The voter's member id.
  final String member;

  /// `accept` (`+id`) or `reject` (`-id`).
  final SpecVote vote;

  /// Creates a vote.
  const SpecMarkVote(this.member, this.vote);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {'member': member, 'vote': vote.name};
}

/// One line of individual answers, `**Answer (alice, bob):** (a)`
/// (SOM §11.9.8).
class SpecIndividualAnswer {
  /// The members who gave this answer, in the order written.
  final List<String> members;

  /// The answer, trimmed.
  final String answer;

  /// When the answer was last written (SOM §11.9.10), or null.
  final String? changedAt;

  /// Creates an individual answer.
  const SpecIndividualAnswer(this.members, this.answer, {this.changedAt});

  /// The letter the answer starts with (`(a)` or `**(a)**`), or null.
  String? get answerLetter => _leadingLetter(answer);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'members': members,
    'answer': answer,
    'answerLetter': answerLetter,
    if (changedAt != null) 'changedAt': changedAt,
  };
}

/// One lettered alternative of a conflict block, `- (a) **alice:** text`
/// (SOM §11.9.8).
class SpecConflictAlternative {
  /// The lowercase letter.
  final String letter;

  /// The members who made this change.
  final List<String> members;

  /// The alternative's text; its continuation lines kept as lines.
  final String text;

  /// Creates an alternative.
  const SpecConflictAlternative(this.letter, this.members, this.text);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'letter': letter,
    'members': members,
    'text': text,
  };
}

/// One annotation, located by the value that holds it.
class SpecReviewAnnotation {
  /// The kind.
  final SpecReviewAnnotationKind kind;

  /// The document path of the value: a content path, or a form path when
  /// [field] is set.
  final String path;

  /// The form field whose value holds the annotation; null for content.
  final String? field;

  /// The 0-based line within the value where the annotation starts (a
  /// question: its header line).
  final int line;

  /// The comment id (`C-12`) or question id (`BQ-81`); null for a comment
  /// without an id and for a mark.
  final String? id;

  /// A comment's id with the document qualifier in front (`SBP C-12`), when
  /// the listing was given a qualifier and the comment has an id.
  final String? qualifiedId;

  /// A comment's author; null when none is written.
  final String? author;

  /// A comment's text, a question's text (options included), or a mark's
  /// text (the added, removed or highlighted text; a substitution's old text;
  /// empty for a comment mark).
  final String text;

  /// A comment's context: the paragraph before the block, verbatim (empty at
  /// the start of the value).
  final String context;

  /// A question's topic (in a combined block: the field it asks about).
  final String? topic;

  /// Whether a question carries `★` before its topic.
  final bool starred;

  /// Whether a question is part of a combined block
  /// (`**❓ Open questions on these fields**`).
  final bool combined;

  /// A question's team answer, trimmed; empty when open. For a conflict, its
  /// decision.
  final String answer;

  /// A question's options, in order (empty when it states none).
  final List<SpecQuestionOption> options;

  /// A question's recommended letter: the bold option, else the option that
  /// says "recommended", else the letter of a `*Recommendation:*` line.
  final String? recommended;

  /// The letter a question's team answer starts with (`(b)` or `**(b)**`),
  /// or null; null too for an unresolved answer.
  String? get answerLetter =>
      kind == SpecReviewAnnotationKind.question && !unresolved
      ? _leadingLetter(answer)
      : null;

  /// A conflict's decision letter: `a`…, `base`, or null for rewritten text
  /// or none.
  String? get decisionLetter => kind == SpecReviewAnnotationKind.conflict
      ? _decisionLetter(answer)
      : null;

  /// A mark's kind.
  final SpecMarkKind? markKind;

  /// A substitution's new text.
  final String? newText;

  /// The comment of a comment mark, or of a highlight followed by one.
  final String? comment;

  /// A mark's authors from its attribution token; empty without one.
  final List<String> authors;

  /// A mark's votes from its attribution token; empty without one.
  final List<SpecMarkVote> votes;

  /// A question's individual answers, in the order written.
  final List<SpecIndividualAnswer> answers;

  /// When a comment, mark or question was last changed (SOM §11.9.10), or
  /// null. A question's is the time in its header.
  final String? changedAt;

  /// When a question's team answer was last changed (SOM §11.9.10): the time
  /// in `**Answer (<time>):**`, or null.
  final String? answerChangedAt;

  /// A conflict's `(base)` text.
  final String base;

  /// A conflict's lettered alternatives.
  final List<SpecConflictAlternative> alternatives;

  /// Whether a mark is a release change mark (SOM §11.9.3): a change-item
  /// token `{#…}` follows it. Listed as the kind `change`.
  final bool releaseChange;

  /// A release change mark's change items, as its token names them; empty
  /// for a review mark.
  final List<String> changeItems;

  /// Creates an annotation.
  const SpecReviewAnnotation({
    required this.kind,
    required this.path,
    this.field,
    required this.line,
    this.id,
    this.qualifiedId,
    this.author,
    this.text = '',
    this.context = '',
    this.topic,
    this.starred = false,
    this.combined = false,
    this.answer = '',
    this.options = const [],
    this.recommended,
    this.markKind,
    this.newText,
    this.comment,
    this.authors = const [],
    this.votes = const [],
    this.answers = const [],
    this.base = '',
    this.alternatives = const [],
    this.changedAt,
    this.answerChangedAt,
    this.releaseChange = false,
    this.changeItems = const [],
  });

  /// Whether a question is still open (no team answer written), or a
  /// conflict (no decision written).
  bool get open =>
      (kind == SpecReviewAnnotationKind.question ||
          kind == SpecReviewAnnotationKind.conflict) &&
      answer.isEmpty;

  /// Whether a question's team answer or a conflict's decision begins with
  /// `open:` — answered for a gate, but handed back (SOM §11.9.8).
  bool get unresolved => _isUnresolved(answer);

  /// The canonical JSON form the conformance corpus pins. [team] adds the
  /// members of the team form `team_annotation_cases.json` pins (SOM §11.9.8):
  /// a mark's `authors` and `votes`, a question's `unresolved` and `answers`.
  /// Without it the form is the one of SOM §11.9.1–11.9.7 the older case files
  /// pin.
  Map<String, Object?> toJson({bool team = false}) => switch (kind) {
    SpecReviewAnnotationKind.comment => {
      'kind': 'comment',
      'path': path,
      'field': field,
      'line': line,
      'id': id,
      'qualifiedId': qualifiedId,
      'author': author,
      'text': text,
      'context': context,
      if (changedAt != null) 'changedAt': changedAt,
    },
    SpecReviewAnnotationKind.question => {
      'kind': 'question',
      'path': path,
      'field': field,
      'line': line,
      'id': id,
      'topic': topic,
      'starred': starred,
      'combined': combined,
      'text': text,
      'answer': answer,
      'open': open,
      if (team) 'unresolved': unresolved,
      'options': [for (final o in options) o.toJson()],
      'recommended': recommended,
      'answerLetter': answerLetter,
      if (team) 'answers': [for (final a in answers) a.toJson()],
      if (changedAt != null) 'changedAt': changedAt,
      if (answerChangedAt != null) 'answerChangedAt': answerChangedAt,
    },
    SpecReviewAnnotationKind.conflict => {
      'kind': 'conflict',
      'path': path,
      'field': field,
      'line': line,
      'id': id,
      'qualifiedId': qualifiedId,
      'topic': topic,
      'text': text,
      'base': base,
      'alternatives': [for (final a in alternatives) a.toJson()],
      'decision': answer,
      'decisionLetter': decisionLetter,
      'open': open,
      'unresolved': unresolved,
    },
    SpecReviewAnnotationKind.mark => {
      'kind': releaseChange ? 'change' : 'mark',
      'path': path,
      'field': field,
      'line': line,
      'markKind': markKind!.name,
      'text': text,
      'newText': newText,
      'comment': comment,
      if (releaseChange) 'changeItems': changeItems,
      if (changedAt != null) 'changedAt': changedAt,
      if (team) 'authors': authors,
      if (team) 'votes': [for (final v in votes) v.toJson()],
    },
  };
}

/// The counts a report needs (SOM §11.9).
class SpecReviewAnnotationCounts {
  /// Every question.
  final int questions;

  /// Questions without an answer.
  final int openQuestions;

  /// Questions with an answer.
  final int answeredQuestions;

  /// Comment blocks.
  final int comments;

  /// Inline marks.
  final int marks;

  /// Questions whose team answer begins `open:` (also counted as answered).
  final int unresolvedQuestions;

  /// Conflict blocks.
  final int conflicts;

  /// Conflict blocks without a decision.
  final int openConflicts;

  /// Creates counts.
  const SpecReviewAnnotationCounts({
    this.questions = 0,
    this.openQuestions = 0,
    this.answeredQuestions = 0,
    this.comments = 0,
    this.marks = 0,
    this.unresolvedQuestions = 0,
    this.conflicts = 0,
    this.openConflicts = 0,
  });

  /// The canonical JSON form; [team] adds the three team counts
  /// (SOM §11.9.8).
  Map<String, int> toJson({bool team = false}) => {
    'questions': questions,
    'openQuestions': openQuestions,
    'answeredQuestions': answeredQuestions,
    'comments': comments,
    'marks': marks,
    if (team) 'unresolvedQuestions': unresolvedQuestions,
    if (team) 'conflicts': conflicts,
    if (team) 'openConflicts': openConflicts,
  };
}

/// A question to insert (SOM §11.9.2).
class SpecQuestionDraft {
  /// The question id (`BQ-90`).
  final String id;

  /// The topic.
  final String topic;

  /// The question text; may span lines.
  final String text;

  /// Option lines, written as `- <option>` (e.g. `(a) lower only`).
  final List<String> options;

  /// The recommendation, or empty.
  final String recommendation;

  /// The working assumption, or empty.
  final String assumption;

  /// Whether the question carries `★`.
  final bool starred;

  /// The recommended option's letter; that option is written bold.
  final String? recommended;

  /// Creates a draft.
  const SpecQuestionDraft({
    required this.id,
    required this.topic,
    required this.text,
    this.options = const [],
    this.recommendation = '',
    this.assumption = '',
    this.starred = false,
    this.recommended,
  });

  /// Reads a draft from its corpus JSON form.
  factory SpecQuestionDraft.fromJson(Map<String, dynamic> j) =>
      SpecQuestionDraft(
        id: j['id'] as String,
        topic: j['topic'] as String,
        text: j['text'] as String,
        options: [for (final o in (j['options'] as List? ?? const [])) '$o'],
        recommendation: j['recommendation'] as String? ?? '',
        assumption: j['assumption'] as String? ?? '',
        starred: j['starred'] as bool? ?? false,
        recommended: j['recommended'] as String?,
      );
}

/// What to do with one inline mark (SOM §11.9.3).
enum SpecMarkDecision {
  /// Take the change: an insertion's text, nothing for a deletion, a
  /// substitution's new text.
  accept,

  /// Undo the change: nothing for an insertion, a deletion's text, a
  /// substitution's old text.
  reject,

  /// Keep the mark as written.
  leave,
}

/// One inline mark as `listMarks` reports it.
class SpecMarkEntry {
  /// `M-<n>`: the mark's 1-based position among all marks of the document, in
  /// document order. Stable for one [SpecReviewAnnotations.revision].
  final String id;

  /// The value's path.
  final String path;

  /// The form field, or null for content.
  final String? field;

  /// The 0-based line within the value where the mark opens.
  final int line;

  /// The mark's kind.
  final SpecMarkKind markKind;

  /// The text after rejecting the mark.
  final String oldText;

  /// The text after accepting the mark.
  final String newText;

  /// A comment mark's or a commented highlight's comment.
  final String? comment;

  /// The mark as written.
  final String markup;

  /// The paragraph holding the mark, verbatim — for display.
  final String context;

  /// The authors its attribution token names (SOM §11.9.8); empty without
  /// one.
  final List<String> authors;

  /// The votes its attribution token records; empty without one.
  final List<SpecMarkVote> votes;

  /// A change comment's quote (SOM §11.9.3): `kind`, `oldText`, `newText`
  /// and `outcome`; null for any other mark. Its [comment] is the text after
  /// the quote.
  final Map<String, Object?>? quotedChange;

  /// A change's attached comment, by id; null without one.
  final String? commentId;

  /// When the mark was last changed (SOM §11.9.10), or null.
  final String? changedAt;

  /// The change an attached change comment is about, by id; null otherwise.
  final String? changeId;

  /// Whether the mark is a release change mark (SOM §11.9.3): listed with
  /// the kind `change`, never decided in a review.
  final bool releaseChange;

  /// A release change mark's change items, as its token names them; empty
  /// for a review mark.
  final List<String> changeItems;

  /// Creates an entry.
  const SpecMarkEntry({
    required this.id,
    required this.path,
    this.field,
    required this.line,
    required this.markKind,
    required this.oldText,
    required this.newText,
    this.comment,
    required this.markup,
    required this.context,
    this.authors = const [],
    this.votes = const [],
    this.quotedChange,
    this.commentId,
    this.changeId,
    this.changedAt,
    this.releaseChange = false,
    this.changeItems = const [],
  });

  /// The canonical JSON form the conformance corpus pins; [team] adds the
  /// mark's `authors` and `votes` (SOM §11.9.8). `quotedChange`, `commentId`
  /// and `changeId` appear only on the marks they describe.
  Map<String, Object?> toJson({bool team = false}) => {
    'id': id,
    'path': path,
    'field': field,
    'line': line,
    'markKind': markKind.name,
    'oldText': oldText,
    'newText': newText,
    'comment': comment,
    'markup': markup,
    'context': context,
    if (releaseChange) 'kind': 'change',
    if (releaseChange) 'changeItems': changeItems,
    if (quotedChange != null) 'quotedChange': quotedChange,
    if (commentId != null) 'commentId': commentId,
    if (changeId != null) 'changeId': changeId,
    if (changedAt != null) 'changedAt': changedAt,
    if (team) 'authors': authors,
    if (team) 'votes': [for (final v in votes) v.toJson()],
  };
}

/// What was done to one mark.
class SpecMarkOutcome {
  /// The mark's id at the revision the operation ran on.
  final String id;

  /// The value's path.
  final String path;

  /// The form field, or null for content.
  final String? field;

  /// The 0-based line within the value where the mark opened.
  final int line;

  /// The mark's kind.
  final SpecMarkKind markKind;

  /// Accepted or rejected.
  final SpecMarkDecision decision;

  /// The mark as written.
  final String markup;

  /// The text that replaced it.
  final String result;

  /// Creates an outcome.
  const SpecMarkOutcome({
    required this.id,
    required this.path,
    this.field,
    required this.line,
    required this.markKind,
    required this.decision,
    required this.markup,
    required this.result,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'id': id,
    'path': path,
    'field': field,
    'line': line,
    'markKind': markKind.name,
    'decision': decision.name,
    'markup': markup,
    'result': result,
  };
}

/// A mark the scanner could not read; it is left as written.
class SpecMarkIssue {
  /// The value's path.
  final String path;

  /// The form field, or null for content.
  final String? field;

  /// The 0-based line within the value.
  final int line;

  /// `unclosed`, `nested` or `noArrow`.
  final String issue;

  /// Creates an issue.
  const SpecMarkIssue({
    required this.path,
    this.field,
    required this.line,
    required this.issue,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'field': field,
    'line': line,
    'issue': issue,
  };
}

/// What `removeAllAnnotations` did with one conflict block (SOM §11.9.8).
class SpecConflictOutcome {
  /// The conflict id, `X-<n>`.
  final String id;

  /// The value's path.
  final String path;

  /// The form field, or null for content.
  final String? field;

  /// The 0-based line within the value where the block opened.
  final int line;

  /// The decision as written.
  final String decision;

  /// The text the decision chose.
  final String result;

  /// Creates an outcome.
  const SpecConflictOutcome({
    required this.id,
    required this.path,
    this.field,
    required this.line,
    required this.decision,
    required this.result,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'id': id,
    'path': path,
    'field': field,
    'line': line,
    'decision': decision,
    'result': result,
  };
}

/// The report of a mark operation, for the decision log.
class SpecMarkReport {
  /// What was done, in document order.
  final List<SpecMarkOutcome> applied;

  /// Malformed marks in scope, left as written.
  final List<SpecMarkIssue> malformed;

  /// The conflicts `removeAllAnnotations` applied, in document order; null
  /// for the mark operations, which do not touch conflicts.
  final List<SpecConflictOutcome>? conflicts;

  /// The values the decisions were refused for, in document order: an
  /// embedded member of a bound document (SOM §11.3 rule 7) whose decided
  /// text would not read as YAML or not pass its schema keeps its text, and
  /// its decisions are not in [applied].
  final List<SpecMarkRefusal> refused;

  /// The release change marks in scope that accept all and reject all left
  /// as they are (SOM §11.9.3: a review never decides one), in document
  /// order, each answered as `changeMark`.
  final List<SpecMarkSkip> skipped;

  /// Creates a report.
  const SpecMarkReport({
    this.applied = const [],
    this.malformed = const [],
    this.conflicts,
    this.refused = const [],
    this.skipped = const [],
  });

  /// The canonical JSON form; [team] adds the applied `conflicts` of a
  /// removal (SOM §11.9.8); `refused` and `skipped` are written only when
  /// not empty.
  Map<String, Object?> toJson({bool team = false}) => {
    'applied': [for (final a in applied) a.toJson()],
    'malformed': [for (final m in malformed) m.toJson()],
    if (team && conflicts != null)
      'conflicts': [for (final c in conflicts!) c.toJson()],
    if (refused.isNotEmpty) 'refused': [for (final r in refused) r.toJson()],
    if (skipped.isNotEmpty) 'skipped': [for (final x in skipped) x.toJson()],
  };
}

/// A mark a decision left as it is, and why: a release change mark
/// (`changeMark`, SOM §11.9.3), which a review never decides.
class SpecMarkSkip {
  /// The mark's id at the revision the operation ran on.
  final String id;

  /// The value's path.
  final String path;

  /// The form field, or null for content.
  final String? field;

  /// The 0-based line within the value where the mark opens.
  final int line;

  /// The mark's kind.
  final SpecMarkKind markKind;

  /// Its change items, as its token names them.
  final List<String> changeItems;

  /// The mark as written.
  final String markup;

  /// Why it was left: `changeMark`.
  final String reason;

  /// Creates a skip.
  const SpecMarkSkip({
    required this.id,
    required this.path,
    this.field,
    required this.line,
    required this.markKind,
    required this.changeItems,
    required this.markup,
    this.reason = 'changeMark',
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'id': id,
    'path': path,
    'field': field,
    'line': line,
    'markKind': markKind.name,
    'changeItems': changeItems,
    'markup': markup,
    'reason': reason,
  };
}

/// The decisions on one value refused: an embedded member whose decided text
/// does not read or does not pass its schema ([SpecEmbeddedBinding]).
class SpecMarkRefusal {
  /// The value's path.
  final String path;

  /// The embedded finding's code, e.g. `embeddedSchema`.
  final String code;

  /// Why.
  final String message;

  /// Creates a refusal.
  const SpecMarkRefusal({
    required this.path,
    required this.code,
    required this.message,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'code': code,
    'message': message,
  };
}

/// Thrown when an operation names an annotation, value or paragraph that does
/// not exist.
class SpecReviewAnnotationError implements Exception {
  /// What went wrong.
  final String message;

  /// Creates the error.
  SpecReviewAnnotationError(this.message);

  @override
  String toString() => 'SpecReviewAnnotationError: $message';
}

// ---------------------------------------------------------------------------
// Text level: one value.
// ---------------------------------------------------------------------------

const _arrow = '⬆';
const _vs16 = '️';
const _questionOpen = '**❓';
const _combinedOpener = '**❓ Open questions on these fields**';
const _answerLabel = '**Answer:**';
const _emDashSep = ' — ';
const _star = '★';
const _scales = '⚖';
const _decisionLabel = '**Decision:**';
const _unresolvedPrefix = 'open:';

/// The start of an individual answer line, `**Answer (alice, bob):**`.
final _individualAnswer = RegExp(r'^\*\*Answer \(([^)]*)\):\*\*');

/// A member id (SOM §11.9.8): lowercase letters, digits and `_`.
final _memberId = RegExp(r'^[a-z0-9_]+$');

/// Whether [s] is a member id (SOM §11.9.8): lowercase letters, digits and
/// `_`.
bool isReviewMemberId(String s) => _memberId.hasMatch(s);

/// A change time as annotations write it (SOM §11.9.10): minutes with the
/// writer's UTC offset, `2026-11-07T14:05+01:00` or `2026-11-07T13:05Z`.
final _reviewTime = RegExp(
  r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?:Z|[+-]\d{2}:\d{2})$',
);

/// An ISO 8601 time a caller may pass as `at`: minutes, optional seconds and
/// fraction, and an offset or `Z`.
final _reviewTimeIn = RegExp(
  r'^(\d{4}-\d{2}-\d{2}T\d{2}:\d{2})(?::\d{2}(?:\.\d+)?)?(Z|[+-]\d{2}:\d{2})$',
);

/// Whether [s] is a change time of the form SOM §11.9.10 fixes.
bool isReviewTime(String s) => _reviewTime.hasMatch(s);

/// [at] as a change time (SOM §11.9.10): seconds and fractions cut, the
/// offset kept as given. Throws [SpecReviewAnnotationError] for any other
/// shape.
String normalizeReviewTime(String at) {
  final m = _reviewTimeIn.firstMatch(at.trim());
  if (m == null) {
    throw SpecReviewAnnotationError(
      '"$at" is not an ISO 8601 time with an offset or Z '
      '(e.g. 2026-11-07T14:05+01:00)',
    );
  }
  return '${m[1]}${m[2]}';
}

/// [now] (default: the system clock) as a change time in its local offset.
String systemReviewTime([DateTime? now]) {
  final t = now ?? DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final off = t.timeZoneOffset;
  final sign = off.isNegative ? '-' : '+';
  final mins = off.inMinutes.abs();
  return '${t.year.toString().padLeft(4, '0')}-${two(t.month)}-${two(t.day)}'
      'T${two(t.hour)}:${two(t.minute)}$sign${two(mins ~/ 60)}:${two(mins % 60)}';
}

/// [parts] (a header's or an answer's comma-separated parts) split into the
/// parts before a trailing change time and the time (SOM §11.9.10).
(List<String>, String?) _splitTime(List<String> parts) {
  if (parts.isNotEmpty && isReviewTime(parts.last.trim())) {
    return (parts.sublist(0, parts.length - 1), parts.last.trim());
  }
  return (parts, null);
}

bool _isUnresolved(String answer) => answer.startsWith(_unresolvedPrefix);

/// A conflict decision's letter: `a`…, `base`, or null (rewritten text or
/// none).
String? _decisionLetter(String decision) {
  final t = decision.trimLeft();
  if (t.startsWith('(base)') || t.startsWith('**(base)**')) return 'base';
  return _isUnresolved(t) ? null : _leadingLetter(t);
}

/// One `**Answer (<ids>):**` entry of a question (SOM §11.9.8).
class _IndividualAnswer {
  final int line; // value line of the `**Answer (…):**` line
  final int end; // last value line of the entry with text (inclusive)
  final List<String> members;
  final String answer;
  final String? changedAt;
  _IndividualAnswer(
    this.line,
    this.end,
    this.members,
    this.answer,
    this.changedAt,
  );
}

/// One parsed block of a value (lines [start, end] inclusive).
class _Block {
  final int start;
  final int end;
  final SpecReviewAnnotationKind kind;
  _Block(this.start, this.end, this.kind);
}

/// One question region inside a question block.
class _Question {
  final int header; // value line of the header
  final int regionEnd; // last value line of the region (inclusive)
  final int? answerLine; // value line of `**Answer:**`, or null
  final String id;
  final String topic;
  final bool starred;
  final String text;
  final String answer;
  final List<SpecQuestionOption> options;
  final String? recommended;
  final List<_IndividualAnswer> answers;
  final String? changedAt; // the time in the header (SOM §11.9.10)
  final String? answerChangedAt; // the time of the team answer
  _Question(
    this.header,
    this.regionEnd,
    this.answerLine,
    this.id,
    this.topic,
    this.starred,
    this.text,
    this.answer,
    this.options,
    this.recommended,
    this.answers,
    this.changedAt,
    this.answerChangedAt,
  );
}

/// One parsed conflict block (SOM §11.9.8).
class _Conflict {
  final _Block block;

  /// Null when the header is malformed: the block is then not listed.
  final String? id;
  final String topic;
  final String text;

  /// The `(base)` text, or null when the block has none.
  String? base;
  final List<SpecConflictAlternative> alternatives = [];
  String decision = '';
  _Conflict(this.block, this.id, this.topic, this.text);
}

bool _isLetter(String c) =>
    c.length == 1 && c.codeUnitAt(0) >= 0x61 && c.codeUnitAt(0) <= 0x7a;

/// The options of a question and its recommended letter (SOM §11.9.2): one
/// option per line, `- (a) …`, the recommended one bold, `- **(b)** …`. The
/// recommended letter is the first bold option's; else the first option's
/// whose text says "recommended"; else the letter a `*Recommendation:*` line
/// names; else none.
(List<SpecQuestionOption>, String?) _parseOptions(List<String> lines) {
  final options = <SpecQuestionOption>[];
  String? letter, text;
  var bold = false;
  void close() {
    if (letter != null) {
      options.add(SpecQuestionOption(letter!, text!.trim(), bold: bold));
    }
    letter = null;
  }

  for (final l in lines) {
    if (l.startsWith('- ')) {
      final r = l.substring(2);
      if (r.length >= 7 &&
          r.startsWith('**(') &&
          _isLetter(r[3]) &&
          r.substring(4, 7) == ')**') {
        close();
        letter = r[3];
        text = r.substring(7);
        bold = true;
        continue;
      }
      if (r.length >= 3 && r[0] == '(' && _isLetter(r[1]) && r[2] == ')') {
        close();
        letter = r[1];
        text = r.substring(3);
        bold = false;
        continue;
      }
    }
    if (letter != null && l.startsWith(' ') && l.trim().isNotEmpty) {
      text = '${text!.trim()} ${l.trim()}';
      continue;
    }
    close();
  }
  close();
  for (final o in options) {
    if (o.bold) return (options, o.letter);
  }
  for (final o in options) {
    if (o.text.toLowerCase().contains('recommended'))
      return (options, o.letter);
  }
  const label = '*Recommendation:*';
  for (final l in lines) {
    final i = l.indexOf(label);
    if (i < 0) continue;
    final x = _leadingLetter(l.substring(i + label.length));
    if (x != null) return (options, x);
  }
  return (options, null);
}

/// The letter of a leading `(x)` or `**(x)**` in [s] (spaces skipped).
String? _leadingLetter(String s) {
  var t = s.trimLeft();
  if (t.startsWith('**')) t = t.substring(2);
  if (t.length >= 3 && t[0] == '(' && _isLetter(t[1]) && t[2] == ')') {
    return t[1];
  }
  return null;
}

/// One parsed comment block.
class _Comment {
  final _Block block;
  final String? id;
  final String? author;
  final String text;
  final String context;

  /// The first line up to where the text starts (kept by an edit).
  final String headerPrefix;

  /// Where an id is inserted into the first line, and how.
  final int markerEnd;

  /// The first line up to where the author's parentheses (or the text) start.
  final String beforeAuthor;

  /// When the comment was last changed (SOM §11.9.10), or null.
  final String? changedAt;
  _Comment(
    this.block,
    this.id,
    this.author,
    this.text,
    this.context,
    this.headerPrefix,
    this.markerEnd,
    this.beforeAuthor,
    this.changedAt,
  );
}

/// One parsed mark; [start]/[end] are offsets into the value (this runtime's
/// own string units — never exported). [end] lies after the attribution token
/// when the mark has one, [bodyEnd] always right after the mark itself, so
/// the token can be rewritten in place.
class _Mark {
  final int start;
  int end;
  final int bodyEnd;

  /// Right after the attribution token (SOM §11.9.8), or [bodyEnd] without
  /// one; a change-item token follows here (SOM §11.9.3).
  int attrEnd;
  final int line;
  final SpecMarkKind kind;
  final String text;
  final String? newText;
  final String? comment;
  List<String> authors = const [];
  List<SpecMarkVote> votes = const [];

  /// Whether a change-item token `{#…}` follows the mark: a release change
  /// mark (SOM §11.9.3), never decided in a review.
  bool release = false;

  /// The change items its token names, as written; empty for a review mark
  /// and for a token that does not read as a list of items.
  List<String> changeItems = const [];

  /// A comment mark's quote of a change (SOM §11.9.3), or null.
  _Quote? quote;

  /// The time in the mark's attribution token (SOM §11.9.10), or null.
  String? changedAt;

  /// The index (among the value's marks) of the change this change comment
  /// is attached to, or null.
  int? changeIndex;

  /// The index of this change's attached comment, or null.
  int? commentIndex;

  /// Whether whitespace was written inside the delimiters at the leading /
  /// trailing edge of [text] and of [newText] (SOM §11.9.3, edge spaces).
  bool textLead = false, textTrail = false, newLead = false, newTrail = false;
  _Mark(
    this.start,
    this.end,
    this.line,
    this.kind,
    this.text,
    this.newText,
    this.comment,
  ) : bodyEnd = end,
      attrEnd = end;
}

/// The quote a change comment opens with (SOM §11.9.3); offsets are into the
/// value.
class _Quote {
  final SpecMarkKind kind;
  final String oldText;
  final String newText;

  /// `accepted`, `rejected`, or null while the change is open.
  final String? outcome;

  /// Right after the quote's closing delimiter.
  final int delimEnd;

  /// Right after the quote's `]`.
  final int end;

  /// The comment: the text after the quote, trimmed.
  final String comment;
  const _Quote(
    this.kind,
    this.oldText,
    this.newText,
    this.outcome,
    this.delimEnd,
    this.end,
    this.comment,
  );

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'oldText': oldText,
    'newText': newText,
    'outcome': outcome,
  };
}

const _quoteKinds = {
  '++': SpecMarkKind.insertion,
  '--': SpecMarkKind.deletion,
  '~~': SpecMarkKind.substitution,
};

bool _isBlankChar(String c) => c == ' ' || c == '\t';

/// Reads the quote at the start of a comment mark's inner text [s], whose
/// first character is at value offset [at]: the quote, null when [s] opens
/// no quote, or the issue (`unclosed`, `noArrow`) of one that is malformed.
Object? _readQuote(String s, int at) {
  var a = 0;
  while (a < s.length && ' \t\r\n'.contains(s[a])) {
    a++;
  }
  if (a + 3 > s.length || s[a] != '[') return null;
  final d = s.substring(a + 1, a + 3);
  final kind = _quoteKinds[d];
  if (kind == null) return null;
  var j = s.indexOf(d, a + 3);
  while (j >= 0) {
    var t = j + 2;
    while (t < s.length && _isBlankChar(s[t])) {
      t++;
    }
    String? outcome;
    var close = -1;
    if (t < s.length && s[t] == ']') {
      close = t;
    } else if (t < s.length && s[t] == '|') {
      t++;
      while (t < s.length && _isBlankChar(s[t])) {
        t++;
      }
      for (final w in const ['accepted', 'rejected']) {
        if (!s.startsWith(w, t)) continue;
        var u = t + w.length;
        while (u < s.length && _isBlankChar(s[u])) {
          u++;
        }
        if (u < s.length && s[u] == ']') {
          outcome = w;
          close = u;
        }
        break;
      }
    }
    if (close >= 0) {
      final body = s.substring(a + 3, j);
      var oldText = '';
      var newText = '';
      switch (kind) {
        case SpecMarkKind.insertion:
          newText = body.trim();
        case SpecMarkKind.deletion:
          oldText = body.trim();
        default:
          final arrow = body.indexOf('~>');
          if (arrow < 0) return 'noArrow';
          oldText = body.substring(0, arrow).trim();
          newText = body.substring(arrow + 2).trim();
      }
      return _Quote(
        kind,
        oldText,
        newText,
        outcome,
        at + j + 2,
        at + close + 1,
        s.substring(close + 1).trim(),
      );
    }
    j = s.indexOf(d, j + 1);
  }
  return 'unclosed';
}

/// Links each change comment to the change written directly before it whose
/// kind and texts it quotes (SOM §11.9.3).
void _attachChangeComments(List<_Mark> marks) {
  for (var k = 1; k < marks.length; k++) {
    final q = marks[k].quote;
    final c = marks[k - 1];
    if (q == null || q.outcome != null || !_isChangeMark(c.kind)) continue;
    if (c.end != marks[k].start || c.kind != q.kind) continue;
    if (_markReplacement(c, false) != q.oldText ||
        _markReplacement(c, true) != q.newText) {
      continue;
    }
    marks[k].changeIndex = k - 1;
    c.commentIndex = k;
  }
}

/// Everything one value holds.
class _Parsed {
  final List<String> lines;
  final List<bool> code; // per line: inside a fenced block (fence lines too)
  final List<_Block> blocks = [];
  final List<_Comment> comments = [];
  final Map<_Block, List<_Question>> questions = {};
  final Map<_Block, bool> combined = {};
  final Map<_Block, _Conflict> conflicts = {};
  final List<_Mark> marks = [];
  final List<String> malformed = [];

  /// Malformed inline marks as (value line, issue code): `unclosed`,
  /// `nested`, `noArrow`.
  final List<(int, String)> markIssues = [];

  /// The findings on change-item tokens (SOM §11.9.5), each with its code:
  /// `changeTokenWithoutMark`, `changeTokenMalformed`, `changeItemInvalid`.
  final List<(SpecValidationCode, String)> tokenIssues = [];
  _Parsed(this.lines, this.code);
}

String _lstrip(String s) {
  var i = 0;
  while (i < s.length && (s[i] == ' ' || s[i] == '\t')) {
    i++;
  }
  return s.substring(i);
}

bool _isBlank(String s) => s.trim().isEmpty;

/// The fenced-code flag of every line.
List<bool> _codeLines(List<String> lines) {
  final code = List<bool>.filled(lines.length, false);
  String? fenceChar;
  var fenceLen = 0;
  for (var i = 0; i < lines.length; i++) {
    final t = _lstrip(lines[i]);
    if (fenceChar == null) {
      final c = t.isNotEmpty ? t[0] : '';
      if (c == '`' || c == '~') {
        var n = 0;
        while (n < t.length && t[n] == c) {
          n++;
        }
        if (n >= 3) {
          fenceChar = c;
          fenceLen = n;
          code[i] = true;
        }
      }
    } else {
      code[i] = true;
      var n = 0;
      while (n < t.length && t[n] == fenceChar) {
        n++;
      }
      if (n >= fenceLen && t.substring(n).trim().isEmpty) {
        fenceChar = null;
      }
    }
  }
  return code;
}

bool _isQuoteLine(String line) => _lstrip(line).startsWith('>');

/// The line inside the quote: after `>` and one following space.
String _inner(String line) {
  final t = _lstrip(line);
  var s = t.substring(1);
  if (s.startsWith(' ')) s = s.substring(1);
  return s;
}

_Parsed _parse(String value) {
  final lines = value.split('\n');
  final code = _codeLines(lines);
  final p = _Parsed(lines, code);

  // Blocks.
  var i = 0;
  while (i < lines.length) {
    if (code[i] || !_isQuoteLine(lines[i])) {
      i++;
      continue;
    }
    final s = i;
    while (i + 1 < lines.length && !code[i + 1] && _isQuoteLine(lines[i + 1])) {
      i++;
    }
    final e = i;
    final first = _inner(lines[s]);
    if (first.startsWith(_arrow)) {
      final b = _Block(s, e, SpecReviewAnnotationKind.comment);
      p.blocks.add(b);
      p.comments.add(_parseComment(p, b));
    } else if (first.startsWith(_questionOpen)) {
      final b = _Block(s, e, SpecReviewAnnotationKind.question);
      p.blocks.add(b);
      _parseQuestions(p, b);
    } else if (first.startsWith(_scales)) {
      final b = _Block(s, e, SpecReviewAnnotationKind.conflict);
      p.blocks.add(b);
      p.conflicts[b] = _parseConflict(p, b);
    }
    i = e + 1;
  }

  _parseMarks(p);
  return p;
}

String _context(_Parsed p, int blockStart) {
  var k = blockStart - 1;
  while (k >= 0 && (_isBlank(p.lines[k]) || _isQuoteLine(p.lines[k]))) {
    k--;
  }
  if (k < 0) return '';
  final end = k;
  while (k - 1 >= 0 &&
      !_isBlank(p.lines[k - 1]) &&
      !_isQuoteLine(p.lines[k - 1])) {
    k--;
  }
  return p.lines.sublist(k, end + 1).join('\n');
}

_Comment _parseComment(_Parsed p, _Block b) {
  final raw0 = p.lines[b.start];
  var rest = _inner(raw0).substring(_arrow.length);
  if (rest.startsWith(_vs16)) rest = rest.substring(_vs16.length);
  final markerEnd = raw0.length - rest.length;
  rest = _lstrip(rest);
  String? id;
  if (rest.startsWith('**C-')) {
    final close = rest.indexOf('**', 4);
    if (close >= 0) {
      final n = rest.substring(4, close);
      if (RegExp(r'^[1-9][0-9]*$').hasMatch(n)) {
        id = 'C-$n';
      } else {
        p.malformed.add(
          'line ${b.start}: comment id "C-$n" is not C-<number> '
          '(SOM §11.9.1)',
        );
      }
      rest = _lstrip(rest.substring(close + 2));
    }
  }
  String? author;
  String? changedAt;
  final beforeAuthor = raw0.substring(0, raw0.length - rest.length);
  if (rest.startsWith('(')) {
    final close = rest.indexOf(')');
    if (close > 0) {
      final (parts, time) = _splitTime(rest.substring(1, close).split(','));
      changedAt = time;
      final a = parts.join(',').trim();
      author = time == null ? rest.substring(1, close) : (a.isEmpty ? null : a);
      rest = rest.substring(close + 1);
      if (rest.startsWith(':')) rest = rest.substring(1);
      rest = _lstrip(rest);
    }
  } else if (rest.startsWith(':')) {
    rest = _lstrip(rest.substring(1));
  }
  final headerPrefix = raw0.substring(0, raw0.length - rest.length);
  final textLines = [rest];
  for (var k = b.start + 1; k <= b.end; k++) {
    final inner = _inner(p.lines[k]);
    final t = _lstrip(inner);
    if (t.startsWith(_questionOpen) ||
        t.startsWith(_answerLabel) ||
        _individualAnswer.hasMatch(t)) {
      p.malformed.add(
        'line $k: a comment block holds a question or an answer; the '
        'question goes into its own block after the comment (SOM §11.9.1)',
      );
    }
    textLines.add(inner);
  }
  return _Comment(
    b,
    id,
    author,
    textLines.join('\n').trim(),
    _context(p, b.start),
    headerPrefix,
    markerEnd,
    beforeAuthor,
    changedAt,
  );
}

/// A question header's id with its optional change time (SOM §11.9.2,
/// §11.9.10): `BQ-81` or `BQ-81 (2026-11-07T14:05+01:00)`.
final _headerId = RegExp(r'^([A-Z][A-Z0-9]*-[0-9]+)(?: \(([^)]*)\))?$');

/// Parses a question header's remainder after `**❓ `; null when malformed.
({String id, String topic, bool starred, String rest, String? changedAt})?
_parseHeader(String inner) {
  final h = inner.substring(_questionOpen.length + 1);
  final sep = h.indexOf(_emDashSep);
  if (sep <= 0) return null;
  final idMatch = _headerId.firstMatch(h.substring(0, sep));
  if (idMatch == null) return null;
  final id = idMatch[1]!;
  final changedAt = idMatch[2];
  if (changedAt != null && !isReviewTime(changedAt)) return null;
  var t = h.substring(sep + _emDashSep.length);
  var starred = false;
  if (t.startsWith('$_star ')) {
    starred = true;
    t = t.substring(_star.length + 1);
  }
  final close = t.indexOf(':**');
  if (close < 0) return null;
  final topic = t.substring(0, close);
  var rest = t.substring(close + 3);
  if (rest.startsWith(' ')) rest = rest.substring(1);
  return (
    id: id,
    topic: topic,
    starred: starred,
    rest: rest,
    changedAt: changedAt,
  );
}

/// The time of a team answer line `**Answer (<time>):**` (SOM §11.9.10), or
/// null when [line] is no such line.
String? _teamAnswerTime(String line) {
  final m = _individualAnswer.firstMatch(line);
  if (m == null) return null;
  final t = m[1]!.trim();
  return isReviewTime(t) ? t : null;
}

/// The length of a team answer's label on [line] (`**Answer:**` or
/// `**Answer (<time>):**`), or null when [line] does not start with one.
int? _teamAnswerLabelLength(String line) {
  if (line.startsWith(_answerLabel)) return _answerLabel.length;
  return _teamAnswerTime(line) == null
      ? null
      : _individualAnswer.firstMatch(line)![0]!.length;
}

void _parseQuestions(_Parsed p, _Block b) {
  final inner = [for (var k = b.start; k <= b.end; k++) _inner(p.lines[k])];
  final combined = inner.first.startsWith(_combinedOpener);
  p.combined[b] = combined;
  final headers =
      <
        int,
        ({
          String id,
          String topic,
          bool starred,
          String rest,
          String? changedAt,
        })
      >{};
  for (var k = 0; k < inner.length; k++) {
    if (!inner[k].startsWith('$_questionOpen ')) continue;
    if (inner[k].startsWith(_combinedOpener)) continue;
    final h = _parseHeader(inner[k]);
    if (h == null) {
      p.malformed.add(
        'line ${b.start + k}: question header is not '
        '"**❓ <ID> — <topic>:**" or "**❓ <ID> (<time>) — <topic>:**" '
        '(SOM §11.9.2)',
      );
      continue;
    }
    headers[k] = h;
  }
  final keys = headers.keys.toList();
  final list = <_Question>[];
  for (var q = 0; q < keys.length; q++) {
    final k = keys[q];
    final h = headers[k]!;
    final regionEnd = q + 1 < keys.length ? keys[q + 1] - 1 : inner.length - 1;
    // Every `**Answer` line of the region: the individual ones and the team's.
    final answerLines = [
      for (var m = k + 1; m <= regionEnd; m++)
        if (inner[m].startsWith(_answerLabel) ||
            _individualAnswer.hasMatch(inner[m]))
          m,
    ];
    // An answer runs to the next `**Answer` line or the end of the region.
    int answerEnd(int m) {
      for (final x in answerLines) {
        if (x > m) return x - 1;
      }
      return regionEnd;
    }

    String answerText(int m, int label) => [
      inner[m].substring(label),
      ...inner.sublist(m + 1, answerEnd(m) + 1),
    ].join('\n').trim();
    // The question's text ends before its first answer line of either kind.
    final textEnd = answerLines.isEmpty ? regionEnd : answerLines.first - 1;
    final (options, recommended) = _parseOptions(
      inner.sublist(k + 1, textEnd + 1),
    );
    final text = [
      h.rest,
      ...inner.sublist(k + 1, textEnd + 1),
    ].join('\n').trim();
    int? answer;
    final individual = <_IndividualAnswer>[];
    final answered = <String>{};
    for (final m in answerLines) {
      if (_teamAnswerLabelLength(inner[m]) != null) {
        answer ??= m;
        continue;
      }
      final match = _individualAnswer.firstMatch(inner[m])!;
      final (memberParts, answerTime) = _splitTime(match.group(1)!.split(','));
      final members = [for (final x in memberParts) x.trim()];
      for (final member in members) {
        if (!answered.add(member)) {
          p.malformed.add(
            'line ${b.start + m}: $member already answered ${h.id}; a member '
            'answers a question at most once (SOM §11.9.8)',
          );
        }
      }
      var end = answerEnd(m);
      while (end > m && inner[end].trim().isEmpty) {
        end--;
      }
      individual.add(
        _IndividualAnswer(
          b.start + m,
          b.start + end,
          members,
          answerText(m, match.group(0)!.length),
          answerTime,
        ),
      );
    }
    final answerText0 = answer == null
        ? ''
        : answerText(answer, _teamAnswerLabelLength(inner[answer])!);
    list.add(
      _Question(
        b.start + k,
        b.start + regionEnd,
        answer == null ? null : b.start + answer,
        h.id,
        h.topic,
        h.starred,
        text,
        answerText0,
        options,
        recommended,
        individual,
        h.changedAt,
        answer == null ? null : _teamAnswerTime(inner[answer]),
      ),
    );
  }
  p.questions[b] = list;
}

/// `- (base) …`: the base line of a conflict block.
final _conflictBase = RegExp(r'^- \(base\)(?: (.*))?$');

/// `- (a) **alice, bob:** …`: a lettered alternative.
final _conflictAlternative = RegExp(
  r'^- \(([a-z])\)(?: \*\*([^*]*):\*\*)?(?: (.*))?$',
);

/// The header after the marker: `**X-<n> — <topic>:** <text>`.
final _conflictHeader = RegExp(r'^\*\*(X-[1-9][0-9]*) — (.+?):\*\*(?: (.*))?$');

/// A conflict block (SOM §11.9.8): the header, the `(base)` line and the
/// lettered alternatives — each continuing on lines indented under it, its
/// line breaks kept — then `**Decision:**`. A malformed header leaves the
/// block unlisted; a missing base line or alternative is a finding.
_Conflict _parseConflict(_Parsed p, _Block b) {
  final inner = [for (var k = b.start; k <= b.end; k++) _inner(p.lines[k])];
  var rest = inner.first.substring(_scales.length);
  if (rest.startsWith(_vs16)) rest = rest.substring(_vs16.length);
  final header = _conflictHeader.firstMatch(rest.trimLeft());
  final c = _Conflict(
    b,
    header?.group(1),
    header?.group(2) ?? '',
    (header?.group(3) ?? '').trim(),
  );
  if (header == null) {
    p.malformed.add(
      'line ${b.start}: conflict header is not "⚖️ **X-<n> — <topic>:**" '
      '(SOM §11.9.8)',
    );
  }
  var decisionLine = inner.length;
  for (var k = 1; k < inner.length; k++) {
    if (inner[k].startsWith(_decisionLabel)) {
      decisionLine = k;
      break;
    }
  }
  // The open entry: the base (letter null) or an alternative.
  ({String? letter, List<String> members, List<String> lines})? open;
  void close() {
    final o = open;
    if (o == null) return;
    final text = o.lines.join('\n').trim();
    if (o.letter == null) {
      c.base = text;
    } else {
      c.alternatives.add(SpecConflictAlternative(o.letter!, o.members, text));
    }
    open = null;
  }

  for (var k = 1; k < decisionLine; k++) {
    final l = inner[k];
    final base = _conflictBase.firstMatch(l);
    final alt = base == null ? _conflictAlternative.firstMatch(l) : null;
    if (base != null) {
      close();
      open = (letter: null, members: <String>[], lines: [base.group(1) ?? '']);
    } else if (alt != null) {
      close();
      final members = [
        for (final x in (alt.group(2) ?? '').split(','))
          if (x.trim().isNotEmpty) x.trim(),
      ];
      open = (
        letter: alt.group(1),
        members: members,
        lines: [alt.group(3) ?? ''],
      );
    } else if (open != null && l.startsWith(' ')) {
      open!.lines.add(l.startsWith('  ') ? l.substring(2) : _lstrip(l));
    } else {
      close();
    }
  }
  close();
  if (decisionLine < inner.length) {
    c.decision = [
      inner[decisionLine].substring(_decisionLabel.length),
      ...inner.sublist(decisionLine + 1),
    ].join('\n').trim();
  }
  if (header != null && c.base == null) {
    p.malformed.add(
      'line ${b.start}: conflict ${c.id} has no "(base)" line (SOM §11.9.8)',
    );
  }
  if (header != null && c.alternatives.isEmpty) {
    p.malformed.add(
      'line ${b.start}: conflict ${c.id} has no lettered alternative '
      '(SOM §11.9.8)',
    );
  }
  return c;
}

const _openers = ['{>>', '{==', '{++', '{--', '{~~'];
const _closers = {
  '{>>': '<<}',
  '{==': '==}',
  '{++': '++}',
  '{--': '--}',
  '{~~': '~~}',
};

/// The offset of the first blank line's start after [from] (the paragraph
/// end), or the text length.
int _paragraphEnd(String text, int from) {
  var i = text.indexOf('\n', from);
  while (i >= 0) {
    final next = text.indexOf('\n', i + 1);
    final line = text.substring(i + 1, next < 0 ? text.length : next);
    if (line.trim().isEmpty) return i;
    i = next;
  }
  return text.length;
}

void _parseMarks(_Parsed p) {
  // Offsets of each line's start in the value.
  final lineStart = <int>[];
  var off = 0;
  for (final l in p.lines) {
    lineStart.add(off);
    off += l.length + 1;
  }
  final value = p.lines.join('\n');
  int lineOf(int offset) {
    var lo = 0;
    for (var k = 0; k < lineStart.length; k++) {
      if (lineStart[k] <= offset) lo = k;
    }
    return lo;
  }

  var k = 0;
  while (k < p.lines.length) {
    if (p.code[k]) {
      k++;
      continue;
    }
    // A run of non-code lines is scanned as one segment.
    final segStartLine = k;
    while (k < p.lines.length && !p.code[k]) {
      k++;
    }
    final segStart = lineStart[segStartLine];
    final segEnd = lineStart[k - 1] + p.lines[k - 1].length;
    final seg = value.substring(segStart, segEnd);
    _scanSegment(p, seg, segStart, lineOf);
  }
  _attachChangeComments(p.marks);
}

void _scanSegment(_Parsed p, String seg, int base, int Function(int) lineOf) {
  var i = 0;
  while (i < seg.length) {
    final c = seg[i];
    if (c == '`') {
      var n = 0;
      while (i + n < seg.length && seg[i + n] == '`') {
        n++;
      }
      // Find the next run of exactly n backticks.
      var j = i + n;
      var closeAt = -1;
      while (j < seg.length) {
        if (seg[j] == '`') {
          var m = 0;
          while (j + m < seg.length && seg[j + m] == '`') {
            m++;
          }
          if (m == n) {
            closeAt = j;
            break;
          }
          j += m;
        } else {
          j++;
        }
      }
      i = closeAt < 0 ? i + n : closeAt + n;
      continue;
    }
    if (c == '{' && seg.startsWith('{@', i)) {
      // A token that no mark precedes directly (a mark's own token is read
      // with the mark, below).
      p.malformed.add(
        'line ${lineOf(base + i)}: an attribution token "{@" does not follow '
        'a mark directly (SOM §11.9.8)',
      );
      final close = seg.indexOf('}', i + 2);
      i = close < 0 ? i + 2 : close + 1;
      continue;
    }
    if (c == '{' && seg.startsWith('{#', i)) {
      // A change-item token no change mark precedes directly (a mark's own
      // token is read with the mark, below). `{#…}` is also the reading
      // notation's id attribute (`::: {#n1}`): only a token naming a change
      // item is read as one.
      final lineEnd = seg.indexOf('\n', i);
      final close = seg.indexOf('}', i + 2);
      if (close >= 0 && (lineEnd < 0 || close < lineEnd)) {
        final inside = seg.substring(i + 2, close);
        if (inside.contains('CHI-ITEM')) {
          p.tokenIssues.add((
            SpecValidationCode.changeTokenWithoutMark,
            'line ${lineOf(base + i)}: the change-item token "{#$inside}" '
                'does not follow an insert, delete or substitute mark '
                'directly (SOM §11.9.3)',
          ));
          i = close + 1;
          continue;
        }
      }
      i += 2;
      continue;
    }
    if (c != '{' || i + 3 > seg.length) {
      i++;
      continue;
    }
    final opener = seg.substring(i, i + 3);
    if (!_openers.contains(opener)) {
      i++;
      continue;
    }
    final closer = _closers[opener]!;
    final close = seg.indexOf(closer, i + 3);
    final pend = _paragraphEnd(seg, i);
    final line = lineOf(base + i);
    if (close < 0 || close > pend) {
      p.malformed.add(
        'line $line: inline mark "$opener" is not closed in its paragraph '
        '(SOM §11.9.3)',
      );
      p.markIssues.add((line, 'unclosed'));
      i += 3;
      continue;
    }
    final inner = seg.substring(i + 3, close);
    if (_openers.any(inner.contains)) {
      p.malformed.add('line $line: inline marks do not nest (SOM §11.9.3)');
      p.markIssues.add((line, 'nested'));
      i = close + 3;
      continue;
    }
    var end = close + 3;
    final before = p.marks.length;
    switch (opener) {
      case '{>>':
        final m = _Mark(
          base + i,
          base + end,
          line,
          SpecMarkKind.comment,
          '',
          null,
          inner.trim(),
        );
        final q = _readQuote(inner, base + i + 3);
        if (q is _Quote) {
          m.quote = q;
        } else if (q == 'unclosed') {
          p.malformed.add(
            'line $line: the quote of a change comment is not closed; '
            'it is read as a plain comment (SOM §11.9.3)',
          );
        } else if (q == 'noArrow') {
          p.malformed.add(
            'line $line: the quote of a change comment has no "~>"; '
            'it is read as a plain comment (SOM §11.9.3)',
          );
        }
        p.marks.add(m);
      case '{==':
        String? comment;
        if (seg.startsWith('{>>', end)) {
          final c2 = seg.indexOf('<<}', end + 3);
          if (c2 >= 0 && c2 <= _paragraphEnd(seg, end)) {
            final ci = seg.substring(end + 3, c2);
            if (!_openers.any(ci.contains)) {
              comment = ci.trim();
              end = c2 + 3;
            }
          }
        }
        p.marks.add(
          _Mark(
            base + i,
            base + end,
            line,
            SpecMarkKind.highlight,
            inner.trim(),
            null,
            comment,
          ),
        );
      case '{++':
        p.marks.add(
          _Mark(
              base + i,
              base + end,
              line,
              SpecMarkKind.insertion,
              inner.trim(),
              null,
              null,
            )
            ..textLead = _wsEdge(inner, true)
            ..textTrail = _wsEdge(inner, false),
        );
      case '{--':
        p.marks.add(
          _Mark(
              base + i,
              base + end,
              line,
              SpecMarkKind.deletion,
              inner.trim(),
              null,
              null,
            )
            ..textLead = _wsEdge(inner, true)
            ..textTrail = _wsEdge(inner, false),
        );
      case '{~~':
        final arrow = inner.indexOf('~>');
        if (arrow < 0) {
          p.malformed.add(
            'line $line: a substitution has no "~>" (SOM §11.9.3)',
          );
          p.markIssues.add((line, 'noArrow'));
          i = end;
          continue;
        }
        final oldRaw = inner.substring(0, arrow);
        final newRaw = inner.substring(arrow + 2);
        p.marks.add(
          _Mark(
              base + i,
              base + end,
              line,
              SpecMarkKind.substitution,
              oldRaw.trim(),
              newRaw.trim(),
              null,
            )
            ..textLead = _wsEdge(oldRaw, true)
            ..textTrail = _wsEdge(oldRaw, false)
            ..newLead = _wsEdge(newRaw, true)
            ..newTrail = _wsEdge(newRaw, false),
        );
    }
    if (p.marks.length > before) {
      final m = p.marks.last;
      if (seg.startsWith('{@', end)) end = _attachToken(p, seg, end, base, m);
      m.attrEnd = base + end;
      if (_isChangeMark(m.kind) && seg.startsWith('{#', end)) {
        end = _attachChangeToken(p, seg, end, base, m);
      }
    }
    i = end;
  }
}

/// Reads the change-item token `{#…}` at [at] (SOM §11.9.3) into [m], which
/// it directly follows (after its attribution token), and returns the
/// segment offset after it. The token makes [m] a release change mark and is
/// part of it — its markup, its decision. A token that breaks the grammar
/// (SOM §11.9.5) still makes the mark one and is a finding.
int _attachChangeToken(_Parsed p, String seg, int at, int base, _Mark m) {
  final lineEnd = seg.indexOf('\n', at);
  final close = seg.indexOf('}', at + 2);
  if (close < 0 || (lineEnd >= 0 && close > lineEnd)) {
    p.tokenIssues.add((
      SpecValidationCode.changeTokenMalformed,
      'line ${m.line}: the change-item token "{#" is not closed on its line '
          '(SOM §11.9.3)',
    ));
    return at;
  }
  final inside = seg.substring(at + 2, close);
  m.release = true;
  final problem = changeTokenProblem(inside);
  if (problem != null) {
    p.tokenIssues.add((
      SpecValidationCode.changeTokenMalformed,
      'line ${m.line}: the change-item token "{#$inside}" is not a '
          'comma-separated list of items: $problem (SOM §11.9.5)',
    ));
  } else {
    m.changeItems = inside.split(',');
    for (final item in m.changeItems) {
      if (!kChangeItemPattern.hasMatch(item)) {
        p.tokenIssues.add((
          SpecValidationCode.changeItemInvalid,
          'line ${m.line}: item "$item" of the change-item token is neither '
              'CHI-ITEM-<n> nor <version>:CHI-ITEM-<n> (SOM §11.9.5)',
        ));
      }
    }
  }
  m.end = base + close + 1;
  return close + 1;
}

/// Why the inside of a change-item token (between `{#` and `}`) does not
/// read as a comma-separated list of items (SOM §11.9.5,
/// `changeTokenMalformed`), or `null` when it does: it is empty, holds a
/// space, or has an empty item. Whether each item is a change item is
/// `changeItemInvalid`'s.
String? changeTokenProblem(String inside) {
  if (inside.isEmpty) return 'it is empty';
  if (RegExp(r'\s').hasMatch(inside)) return 'it holds a space';
  final items = inside.split(',');
  for (var i = 0; i < items.length; i++) {
    if (items[i].isEmpty) return 'item ${i + 1} is empty';
  }
  return null;
}

/// The change-item token `{#…}` for [items] (SOM §11.9.3), written after a
/// mark's attribution token.
String formatChangeToken(List<String> items) => '{#${items.join(',')}}';

/// Reads the attribution token `{@…}` at [at] (SOM §11.9.8) into [m], which
/// it directly follows, and returns the segment offset after it. The token is
/// part of the mark — its markup, its decision — so `m.end` moves past it. A
/// token that breaks the grammar is still part of the mark (it goes with the
/// mark on a decision) and is a finding; its members are then not listed.
int _attachToken(_Parsed p, String seg, int at, int base, _Mark m) {
  final lineEnd = seg.indexOf('\n', at);
  final close = seg.indexOf('}', at + 2);
  if (close < 0 || (lineEnd >= 0 && close > lineEnd)) {
    p.malformed.add(
      'line ${m.line}: attribution token "{@" is not closed (SOM §11.9.8)',
    );
    return at;
  }
  final read = _readToken(seg.substring(at + 2, close), m.kind);
  m.changedAt = read.$4;
  switch (read) {
    case (String reason, _, _, _):
      p.malformed.add(
        'line ${m.line}: attribution token $reason (SOM §11.9.8)',
      );
    case (null, final authors, final votes, _):
      m.authors = authors;
      m.votes = votes;
  }
  m.end = base + close + 1;
  return close + 1;
}

/// Whether a mark kind is a change, which alone takes votes (SOM §11.9.8).
bool _isChangeMark(SpecMarkKind kind) =>
    kind == SpecMarkKind.insertion ||
    kind == SpecMarkKind.deletion ||
    kind == SpecMarkKind.substitution;

/// The members of a token's inside, `<authors>[ <votes>]`, or (as the first
/// member) the reason it breaks the grammar of SOM §11.9.8.
(String?, List<String>, List<SpecMarkVote>, String?) _readToken(
  String inside,
  SpecMarkKind kind,
) {
  final words = [
    for (final w
        in inside.replaceAll(RegExp(r',\s+'), ',').trim().split(RegExp(r'\s+')))
      if (w.isNotEmpty) w,
  ];
  if (words.isEmpty) return ('is empty', const [], const [], null);
  String? time;
  if (isReviewTime(words.last)) time = words.removeLast();
  final read = _readMembers(words, kind);
  return (read.$1, read.$2, read.$3, time);
}

/// The authors and votes of a token's words (its time taken off), or (as the
/// first member) the reason they break the grammar of SOM §11.9.8.
(String?, List<String>, List<SpecMarkVote>) _readMembers(
  List<String> words,
  SpecMarkKind kind,
) {
  const none = (<String>[], <SpecMarkVote>[]);
  if (words.isEmpty) return (null, none.$1, none.$2);
  final authors = <String>[];
  final votes = <SpecMarkVote>[];
  var k = 0;
  if (!words.first.startsWith('+') && !words.first.startsWith('-')) {
    authors.addAll(words.first.split(','));
    k = 1;
  }
  for (; k < words.length; k++) {
    final w = words[k];
    if (!w.startsWith('+') && !w.startsWith('-')) {
      return ('has "$w" where a vote belongs', none.$1, none.$2);
    }
    votes.add(
      SpecMarkVote(
        w.substring(1),
        w.startsWith('+') ? SpecVote.accept : SpecVote.reject,
      ),
    );
  }
  final seen = <String>{};
  for (final id in [...authors, for (final v in votes) v.member]) {
    if (!_memberId.hasMatch(id)) {
      return ('names "$id", which is not a member id', none.$1, none.$2);
    }
    if (!seen.add(id)) {
      return ('names $id twice, or as author and voter', none.$1, none.$2);
    }
  }
  if (votes.isNotEmpty && !_isChangeMark(kind)) {
    return (
      'carries votes on a ${kind.name} mark, which takes authors only',
      none.$1,
      none.$2,
    );
  }
  return (null, authors, votes);
}

/// The annotations of one value, in order: by line, blocks before marks, marks
/// in scan order.
List<SpecReviewAnnotation> _annotationsOf(
  _Parsed p,
  String path,
  String? field,
  String? qualifier,
) {
  final out = <(int, int, int, SpecReviewAnnotation)>[];
  var seq = 0;
  for (final b in p.blocks) {
    if (b.kind == SpecReviewAnnotationKind.comment) {
      final c = p.comments.firstWhere((c) => c.block == b);
      out.add((
        b.start,
        0,
        seq++,
        SpecReviewAnnotation(
          kind: SpecReviewAnnotationKind.comment,
          path: path,
          field: field,
          line: b.start,
          id: c.id,
          qualifiedId: qualifier != null && c.id != null
              ? '$qualifier ${c.id}'
              : null,
          author: c.author,
          text: c.text,
          context: c.context,
          changedAt: c.changedAt,
        ),
      ));
    } else if (b.kind == SpecReviewAnnotationKind.conflict) {
      final c = p.conflicts[b]!;
      if (c.id == null) continue;
      out.add((
        b.start,
        0,
        seq++,
        SpecReviewAnnotation(
          kind: SpecReviewAnnotationKind.conflict,
          path: path,
          field: field,
          line: b.start,
          id: c.id,
          qualifiedId: qualifier != null ? '$qualifier ${c.id}' : null,
          topic: c.topic,
          text: c.text,
          base: c.base ?? '',
          alternatives: c.alternatives,
          answer: c.decision,
        ),
      ));
    } else {
      for (final q in p.questions[b]!) {
        out.add((
          q.header,
          0,
          seq++,
          SpecReviewAnnotation(
            kind: SpecReviewAnnotationKind.question,
            path: path,
            field: field,
            line: q.header,
            id: q.id,
            topic: q.topic,
            starred: q.starred,
            combined: p.combined[b]!,
            text: q.text,
            answer: q.answer,
            options: q.options,
            recommended: q.recommended,
            answers: [
              for (final a in q.answers)
                SpecIndividualAnswer(
                  a.members,
                  a.answer,
                  changedAt: a.changedAt,
                ),
            ],
            changedAt: q.changedAt,
            answerChangedAt: q.answerChangedAt,
          ),
        ));
      }
    }
  }
  for (final m in p.marks) {
    out.add((
      m.line,
      1,
      seq++,
      SpecReviewAnnotation(
        kind: SpecReviewAnnotationKind.mark,
        path: path,
        field: field,
        line: m.line,
        markKind: m.kind,
        text: m.text,
        newText: m.newText,
        comment: m.comment,
        authors: m.authors,
        votes: m.votes,
        changedAt: m.changedAt,
        releaseChange: m.release,
        changeItems: m.changeItems,
      ),
    ));
  }
  out.sort((a, b) {
    if (a.$1 != b.$1) return a.$1.compareTo(b.$1);
    if (a.$2 != b.$2) return a.$2.compareTo(b.$2);
    return a.$3.compareTo(b.$3);
  });
  return [for (final e in out) e.$4];
}

/// The paragraphs of a value as (first line, last line), blank-separated and
/// fence-aware (a blank line inside a fenced block does not split).
List<(int, int)> _paragraphs(List<String> lines, List<bool> code) {
  final out = <(int, int)>[];
  var k = 0;
  while (k < lines.length) {
    if (_isBlank(lines[k]) && !code[k]) {
      k++;
      continue;
    }
    final s = k;
    while (k + 1 < lines.length && !(_isBlank(lines[k + 1]) && !code[k + 1])) {
      k++;
    }
    out.add((s, k));
    k++;
  }
  return out;
}

/// Inserts [block] after value line [end] (-1: at the start), one blank line
/// on each side.
String _insertAfterLine(String value, int end, List<String> block) {
  if (value.isEmpty) return block.join('\n');
  final lines = value.split('\n');
  final before = lines.sublist(0, end + 1);
  final rest = lines.sublist(end + 1);
  final out = <String>[...before];
  if (before.isNotEmpty) out.add('');
  out.addAll(block);
  if (rest.isNotEmpty) {
    if (!_isBlank(rest.first)) out.add('');
    out.addAll(rest);
  } else if (before.isEmpty) {
    // nothing
  }
  return out.join('\n');
}

/// Removes value lines [s, e] and one adjacent blank line.
String _removeLines(String value, int s, int e) {
  final lines = value.split('\n');
  var from = s;
  var to = e;
  if (to + 1 < lines.length && _isBlank(lines[to + 1])) {
    to++;
  } else if (from - 1 >= 0 && _isBlank(lines[from - 1])) {
    from--;
  }
  lines.removeRange(from, to + 1);
  final out = lines.join('\n');
  return out.trim().isEmpty ? '' : out;
}

List<String> _quoted(List<String> lines) => [
  for (final l in lines) l.isEmpty ? '>' : '> $l',
];

/// The lines of a comment block.
List<String> formatCommentBlock({
  required String id,
  required String text,
  String? author,
  String? changedAt,
}) {
  final t = text.split('\n');
  final head = StringBuffer('> $_arrow$_vs16 **$id**');
  final who = _authorAndTime(author, changedAt);
  if (who != null) head.write(' ($who):');
  if (t.first.isNotEmpty) head.write(' ${t.first}');
  return [head.toString(), ..._quoted(t.sublist(1))];
}

/// A comment header's parentheses: the author and the change time, either
/// alone, or null when there is neither (SOM §11.9.10).
String? _authorAndTime(String? author, String? changedAt) {
  final a = author != null && author.isNotEmpty ? author : null;
  if (a == null) return changedAt;
  return changedAt == null ? a : '$a, $changedAt';
}

/// The lines of a question block; [changedAt] is written after the id
/// (SOM §11.9.10).
List<String> formatQuestionBlock(SpecQuestionDraft q, {String? changedAt}) {
  final t = q.text.split('\n');
  final id = changedAt == null ? q.id : '${q.id} ($changedAt)';
  final lines = <String>[
    '> $_questionOpen $id$_emDashSep${q.starred ? '$_star ' : ''}'
        '${q.topic}:** ${t.first}',
    ..._quoted(t.sublist(1)),
    for (final o in q.options)
      q.recommended != null && o.startsWith('(${q.recommended})')
          ? '> - **(${q.recommended})**${o.substring(3)}'
          : '> - $o',
  ];
  if (q.recommendation.isNotEmpty || q.assumption.isNotEmpty) {
    lines.add('>');
    if (q.recommendation.isNotEmpty) {
      lines.add('> *Recommendation:* ${q.recommendation}');
    }
    if (q.assumption.isNotEmpty) {
      lines.add('> *Working assumption until answered:* ${q.assumption}');
    }
  }
  lines
    ..add('>')
    ..add('> $_answerLabel');
  return lines;
}

/// Applies a mark's replacement with the whitespace rules of SOM §11.9.3:
/// never join two words, keep an edge space written inside a change mark
/// after punctuation and before a word, never leave a double space or a space
/// before punctuation, and a mark that was a whole line leaves no blank line.
/// [accept] names the decision the replacement comes from; null when the mark
/// is removed rather than decided.
String _replaceMark(
  String value,
  _Mark m,
  String replacement0, {
  bool? accept,
}) {
  var replacement = replacement0;
  var before = value.substring(0, m.start);
  var after = value.substring(m.end);
  bool isSpace(String c) => c == ' ' || c == '\t';
  String trimEndSpaces(String s) {
    var k = s.length;
    while (k > 0 && isSpace(s[k - 1])) {
      k--;
    }
    return s.substring(0, k);
  }

  String trimStartSpaces(String s) {
    var k = 0;
    while (k < s.length && isSpace(s[k])) {
      k++;
    }
    return s.substring(k);
  }

  if (replacement.isEmpty) {
    final lineStart =
        trimEndSpaces(before).isEmpty || trimEndSpaces(before).endsWith('\n');
    final lineEnd =
        trimStartSpaces(after).isEmpty ||
        trimStartSpaces(after).startsWith('\n');
    if (lineStart && lineEnd) {
      // The mark was the whole line: the line goes, and with it one of the
      // newlines around it; a blank line left doubled is merged.
      before = trimEndSpaces(before);
      after = trimStartSpaces(after);
      if (after.startsWith('\n')) {
        after = after.substring(1);
      } else if (before.endsWith('\n')) {
        before = before.substring(0, before.length - 1);
      }
      if ((before.isEmpty || before.endsWith('\n\n')) &&
          after.startsWith('\n')) {
        after = after.substring(1);
      }
      if (after.isEmpty) {
        while (before.endsWith('\n')) {
          before = before.substring(0, before.length - 1);
        }
      }
      return '$before$after';
    }
    if (before.isNotEmpty && isSpace(before[before.length - 1])) {
      if (after.isNotEmpty && isSpace(after[0])) {
        after = trimStartSpaces(after);
      } else if (after.isEmpty ||
          after.startsWith('\n') ||
          _closingPunctuation.contains(after[0])) {
        before = trimEndSpaces(before);
      }
    } else if ((before.isEmpty || before.endsWith('\n')) &&
        after.isNotEmpty &&
        isSpace(after[0])) {
      after = trimStartSpaces(after);
    }
    return '$before$after';
  }
  // Never join two words: a mark written flush against a word keeps a space
  // on that side. An edge space written inside a change mark, beside the
  // text the decision keeps, is kept after punctuation and before a word or
  // an opening bracket.
  final (lead, trail) = accept == null ? (false, false) : _keptEdges(m, accept);
  if ((_wordChar(before) && _wordCharAt(replacement, 0)) ||
      (lead &&
          before.isNotEmpty &&
          _closingPunctuation.contains(before[before.length - 1]))) {
    replacement = ' $replacement';
  }
  if (after.isNotEmpty &&
      ((_wordCharAt(replacement, replacement.length - 1) &&
              _wordCharAt(after, 0)) ||
          (trail && (_wordCharAt(after, 0) || '(['.contains(after[0]))))) {
    replacement = '$replacement ';
  }
  return '$before$replacement$after';
}

/// The punctuation no space is left before, and after which an edge space is
/// kept (SOM §11.9.3).
const _closingPunctuation = '.,;:!?)]}';

/// Whether [raw], a mark's text as written between its delimiters, begins
/// ([leading]) or ends with whitespace.
bool _wsEdge(String raw, bool leading) =>
    raw.isNotEmpty && _isWs(raw[leading ? 0 : raw.length - 1]);

/// The edge spaces written beside the text [accept] keeps of [m]: the
/// leading and the trailing one.
(bool, bool) _keptEdges(_Mark m, bool accept) => switch (m.kind) {
  SpecMarkKind.insertion when accept => (m.textLead, m.textTrail),
  SpecMarkKind.deletion when !accept => (m.textLead, m.textTrail),
  SpecMarkKind.substitution =>
    accept ? (m.newLead, m.newTrail) : (m.textLead, m.textTrail),
  _ => (false, false),
};

bool _wordChar(String s) => s.isNotEmpty && _wordCharAt(s, s.length - 1);

/// Letters and digits (any script); punctuation and spaces are not.
bool _wordCharAt(String s, int i) {
  if (i < 0 || i >= s.length) return false;
  final c = s[i];
  return c.toLowerCase() != c.toUpperCase() ||
      (c.codeUnitAt(0) >= 0x30 && c.codeUnitAt(0) <= 0x39);
}

String _markReplacement(_Mark m, bool accept) => switch (m.kind) {
  SpecMarkKind.insertion => accept ? m.text : '',
  SpecMarkKind.deletion => accept ? '' : m.text,
  SpecMarkKind.substitution => accept ? m.newText! : m.text,
  SpecMarkKind.highlight => m.text,
  SpecMarkKind.comment => '',
};

/// The reserved field name under which a headline is a value of the review
/// operations ([SpecReviewAnnotations.setMarked], the mark listing, the
/// decisions): a headline takes inline marks (SOM §11.9.3), named as the place
/// grammar names it (`<SECTIONID>.@headline`).
const String kSpecHeadlineField = '@headline';

/// [value] with every inline mark accepted ([accept]) or rejected, and every
/// highlight and comment mark removed, by the rules of SOM §11.9.3. Marks in
/// code and malformed marks stay as written.
///
/// It reads a value: a release change mark (SOM §11.9.3) is accepted or
/// rejected like any other, so the old and the new text of a value come out
/// whole. [skipReleaseChanges] makes it a decision instead, as a review takes
/// it: the release change marks stay as written (with their tokens).
String applyInlineMarksText(
  String value, {
  required bool accept,
  bool skipReleaseChanges = false,
}) {
  var v = value;
  final marks = _parse(v).marks;
  for (final m in marks.reversed) {
    if (skipReleaseChanges && m.release) continue;
    v = _replaceMark(v, m, _markReplacement(m, accept), accept: accept);
  }
  return v;
}

/// [value] with its marks decided by [decide] — true accepts, false rejects,
/// null leaves a mark — from the last up, by the whitespace rules of SOM
/// §11.9.3.
String _decideWhere(String value, bool? Function(_Mark m) decide) {
  if (!value.contains('{')) return value;
  var v = value;
  final marks = _parse(v).marks;
  for (final m in marks.reversed) {
    final accept = decide(m);
    if (accept == null) continue;
    v = _replaceMark(v, m, _markReplacement(m, accept), accept: accept);
  }
  return v;
}

/// Whether [value] holds a release change mark (SOM §11.9.3): an insert,
/// delete or substitute mark followed by a change-item token.
bool hasReleaseChangeMarks(String value) =>
    value.contains('{#') && _parse(value).marks.any((m) => m.release);

/// [value] as the release has it so far: every release change mark accepted
/// (its token removed with it), every review mark left as written.
String acceptReleaseChangesText(String value) =>
    _decideWhere(value, (m) => m.release ? true : null);

/// [value] as the release has it so far, read clean: every release change
/// mark accepted, every review mark rejected (a proposal is not the
/// release's) — the text a writer of the release compares its own with.
String releaseCleanText(String value) => _decideWhere(value, (m) => m.release);

/// One release change mark of a text (SOM §11.9.3), as
/// [releaseChangeMarksOf] reads it.
class SpecReleaseChangeMark {
  /// An insertion, a deletion or a substitution.
  final SpecMarkKind kind;

  /// The text the mark removes: a deletion's text, a substitution's old
  /// text; empty for an insertion.
  final String removed;

  /// The text the mark adds: an insertion's text, a substitution's new
  /// text; empty for a deletion.
  final String added;

  /// The change items its token names, as written.
  final List<String> changeItems;

  /// Creates a mark.
  const SpecReleaseChangeMark(
    this.kind,
    this.removed,
    this.added,
    this.changeItems,
  );

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'removed': removed,
    'added': added,
    'changeItems': changeItems,
  };
}

/// The release change marks of [value], in order: every insert, delete or
/// substitute mark followed by a change-item token (SOM §11.9.3). Marks in
/// code and malformed marks are not read.
List<SpecReleaseChangeMark> releaseChangeMarksOf(String value) {
  if (!value.contains('{#')) return const [];
  return [
    for (final m in _parse(value).marks)
      if (m.release)
        SpecReleaseChangeMark(
          m.kind,
          m.kind == SpecMarkKind.insertion ? '' : m.text,
          switch (m.kind) {
            SpecMarkKind.insertion => m.text,
            SpecMarkKind.substitution => m.newText ?? '',
            _ => '',
          },
          m.changeItems,
        ),
  ];
}

/// The conflict blocks of [value] (SOM §11.9.8), in order, each its lines
/// as written joined by line breaks.
List<String> conflictBlocksOf(String value) {
  if (!value.contains('X-')) return const [];
  final p = _parse(value);
  return [
    for (final b in p.blocks)
      if (b.kind == SpecReviewAnnotationKind.conflict)
        p.lines.sublist(b.start, b.end + 1).join('\n'),
  ];
}

/// [value] as the round began: every release change mark rejected, every
/// review mark left as written (SOM §11.9.3, the value's round original).
String rejectReleaseChangesText(String value) =>
    _decideWhere(value, (m) => m.release ? false : null);

/// [value] with every inline mark accepted ([accept]) or rejected, as accept
/// all / reject all write it (SOM §11.9.3): change comments and release
/// change marks stay, an attached comment records the outcome; every other
/// highlight and comment mark is removed. Marks in code and malformed marks
/// stay as written.
String decideAllMarksText(String value, {required bool accept}) {
  final marks = _parse(value).marks;
  var v = value;
  for (var k = marks.length - 1; k >= 0; k--) {
    if (marks[k].quote != null || marks[k].release) continue;
    v = _decideMark(v, marks, k, accept);
  }
  return v;
}

/// [value] with the mark [k] of [marks] decided; a change's attached comment
/// records the outcome (SOM §11.9.3).
String _decideMark(String value, List<_Mark> marks, int k, bool accept) {
  final m = marks[k];
  var v = value;
  final ci = m.commentIndex;
  if (ci != null) v = _recordOutcome(v, marks[ci].quote!, accept);
  return _replaceMark(v, m, _markReplacement(m, accept), accept: accept);
}

/// [value] with the outcome written into the quote [q]: everything from its
/// closing delimiter to its `]` becomes ` | accepted]` or ` | rejected]`.
String _recordOutcome(String value, _Quote q, bool accept) =>
    '${value.substring(0, q.delimEnd)} | ${accept ? 'accepted' : 'rejected'}]'
    '${value.substring(q.end)}';

/// Why a review does not decide the release change mark [m] ([what] names
/// it), as the refusal says.
String _releaseRefusal(String what, List<String> items) =>
    '$what is a release change mark of ${items.join(',')}: a review does not '
    'decide it; it is removed, its change kept, at the round\'s end '
    '(SOM §11.9.3)';

/// The trimmed [text] of an inline comment, refused when it is empty or
/// holds a mark delimiter or a blank line.
String _checkInlineComment(String text) {
  final t = text.trim();
  if (t.isEmpty) {
    throw SpecReviewAnnotationError('a comment needs text');
  }
  if ([..._openers, '<<}'].any(t.contains) ||
      RegExp(r'\n[ \t\r]*\n').hasMatch(t)) {
    throw SpecReviewAnnotationError(
      'a comment cannot hold a mark delimiter or a blank line',
    );
  }
  return t;
}

/// The whitespace of the change-comment anchors (SOM §11.9.3).
bool _isAnchorSpace(String c) =>
    c == ' ' || c == '\t' || c == '\r' || c == '\n';

int _nonSpaceCount(String s) {
  var n = 0;
  for (var i = 0; i < s.length; i++) {
    if (!_isAnchorSpace(s[i])) n++;
  }
  return n;
}

/// [after] (a value just written as marks) with an attribution token on every
/// change mark it lacks one on (SOM §11.9.10): the token of the same change
/// in [before] (same kind, old and new text; each used once, in order) when
/// [before] held it, else a new one with [author] and [time].
String _stampMarks(String before, String after, String? author, String time) {
  String key(_Mark m) =>
      '${m.kind.name}\u0000${_markReplacement(m, false)}'
      '\u0000${_markReplacement(m, true)}';
  final old = [
    for (final m in _parse(before).marks)
      if (_isChangeMark(m.kind))
        (key(m), before.substring(m.bodyEnd, m.attrEnd)),
  ];
  final used = List<bool>.filled(old.length, false);
  final fresh = formatAttributionToken(
    [if (author != null) author],
    const [],
    changedAt: time,
  );
  final inserts = <(int, String)>[];
  for (final m in _parse(after).marks) {
    if (!_isChangeMark(m.kind) || m.attrEnd > m.bodyEnd) continue;
    final k = key(m);
    var token = fresh;
    for (var i = 0; i < old.length; i++) {
      if (!used[i] && old[i].$1 == k) {
        used[i] = true;
        token = old[i].$2;
        break;
      }
    }
    if (token.isNotEmpty) inserts.add((m.bodyEnd, token));
  }
  var v = after;
  for (final (at, token) in inserts.reversed) {
    v = '${v.substring(0, at)}$token${v.substring(at)}';
  }
  return v;
}

/// `setMarked` with the value's change comments kept (SOM §11.9.3): taken
/// out of the original, then written back where their anchor falls.
SpecMarkedChange _markKeepingChangeComments(String current, String text) {
  // 1. The original: every mark rejected except the change comments.
  var original = current;
  final marks = _parse(current).marks;
  for (var k = marks.length - 1; k >= 0; k--) {
    if (marks[k].quote != null) continue;
    original = _replaceMark(
      original,
      marks[k],
      _markReplacement(marks[k], false),
      accept: false,
    );
  }
  // 2. Each change comment's markup, anchor and leading space.
  final kept = [
    for (final m in _parse(original).marks)
      if (m.quote != null) m,
  ];
  final anchors = <(String, int, bool)>[];
  var counted = 0;
  var from = 0;
  for (final m in kept) {
    counted += _nonSpaceCount(original.substring(from, m.start));
    from = m.end;
    anchors.add((
      original.substring(m.start, m.end),
      counted,
      m.start > 0 && _isBlankChar(original[m.start - 1]),
    ));
  }
  // 3. Removed, compared.
  var base = original;
  for (final m in kept.reversed) {
    base = _replaceMark(base, m, '');
  }
  final result = markChangeText(base, text);
  if (anchors.isEmpty) return result;
  // 4. Written back where k non-whitespace characters have passed.
  final r = result.text;
  final rm = _parse(r).marks;
  final at = [for (final a in anchors) _placeAfter(r, rm, a.$2)];
  var out = r;
  for (var j = anchors.length - 1; j >= 0; j--) {
    final (markup, _, space) = anchors[j];
    out =
        '${out.substring(0, at[j])}${space ? ' ' : ''}$markup'
        '${out.substring(at[j])}';
  }
  return SpecMarkedChange(out, exact: result.exact);
}

/// The offset in [r] (whose marks are [rm]) where [k] non-whitespace
/// characters of its original have passed (SOM §11.9.3, the change-comment
/// anchors): text outside marks counts, and so does the old text of a
/// deletion or substitution; an insertion counts nothing. A position inside
/// a mark moves to the mark's end; the end of [r] when the count never
/// reaches [k].
int _placeAfter(String r, List<_Mark> rm, int k) {
  if (k == 0) return 0;
  var n = 0;
  var i = 0;
  var mi = 0;
  while (i < r.length) {
    if (mi < rm.length && rm[mi].start == i) {
      final m = rm[mi++];
      n += m.kind == SpecMarkKind.insertion ? 0 : _nonSpaceCount(m.text);
      i = m.end;
      if (n >= k) return i;
      continue;
    }
    if (!_isAnchorSpace(r[i])) n++;
    i++;
    if (n >= k) return i;
  }
  return r.length;
}

/// How many comment and question blocks and inline marks [value] holds: what
/// [stripAnnotationsText] removes, as a strip's report counts it.
int countAnnotationsText(String value) {
  final p = _parse(value);
  return p.blocks.length + p.marks.length;
}

/// The malformed review annotations of [value] (SOM §11.9.3), one message
/// each; empty when every block and mark is well formed. What a merge back
/// (SOM §11.10) checks a merged value against.
List<String> annotationIssuesText(String value) {
  final p = _parse(value);
  return List.unmodifiable([
    ...p.malformed,
    for (final (_, m) in p.tokenIssues) m,
  ]);
}

/// [value] without its comment, question and conflict blocks; its inline
/// marks stay as written. Two values that differ only in their blocks — an
/// answer written, a comment added — are equal here: what the release write
/// path takes for no change of the specification (an annotation is review
/// state, SOM §11.9.5).
String removeAnnotationBlocksText(String value) {
  var v = value;
  while (true) {
    final p = _parse(v);
    if (p.blocks.isEmpty) return v;
    final b = p.blocks.last;
    v = _removeLines(v, b.start, b.end);
  }
}

/// [value] with its comment, question and conflict blocks replaced, in
/// order, by those of [blocksFrom]; null when the two hold a different
/// number of blocks. The text between the blocks stays [value]'s: an answer
/// written in [blocksFrom] taken over plainly, its other edits left out.
String? replaceAnnotationBlocksText(String value, String blocksFrom) {
  final mine = _parse(value), theirs = _parse(blocksFrom);
  if (mine.blocks.length != theirs.blocks.length) return null;
  final lines = [...mine.lines];
  for (var k = mine.blocks.length - 1; k >= 0; k--) {
    final b = mine.blocks[k], o = theirs.blocks[k];
    lines.replaceRange(
      b.start,
      b.end + 1,
      theirs.lines.sublist(o.start, o.end + 1),
    );
  }
  return lines.join('\n');
}

/// [value] without any comment block, question block or inline mark (every
/// mark accepted). Plain quotes and code stay.
String stripAnnotationsText(String value) {
  var v = value;
  // Blocks, from the last up, so earlier line numbers stay valid.
  while (true) {
    final p = _parse(v);
    if (p.blocks.isEmpty) break;
    final b = p.blocks.last;
    v = _removeLines(v, b.start, b.end);
  }
  while (true) {
    final p = _parse(v);
    if (p.marks.isEmpty) break;
    final m = p.marks.last;
    v = _replaceMark(v, m, _markReplacement(m, true), accept: true);
  }
  return v;
}

// ---------------------------------------------------------------------------
// Team reviews (SOM §11.9.8): individual answers and applying conflicts.
// ---------------------------------------------------------------------------

/// Whether an answer carries anything beyond an option letter (SOM §11.9.8):
/// such a commented answer always gets a line of its own.
bool _isCommentedAnswer(String answer, List<SpecQuestionOption> options) {
  final letter = _leadingLetter(answer);
  if (letter == null) return true;
  final t = answer.trimLeft();
  final bold =
      t.startsWith('**(') && t.length >= 7 && t.substring(4, 7) == ')**';
  final skip = bold ? 7 : (t.startsWith('**') ? 5 : 3);
  final rest = (skip <= t.length ? t.substring(skip) : '').trim();
  if (rest.isEmpty) return false;
  final option = options.where((o) => o.letter == letter).firstOrNull;
  return option == null || rest != option.text;
}

/// The lines of one individual-answer entry.
List<String> _individualAnswerLines(
  List<String> members,
  String answer, [
  String? changedAt,
]) {
  final a = answer.split('\n');
  final who = [...members, if (changedAt != null) changedAt].join(', ');
  return [
    '> **Answer ($who):** ${a.first}'.trimRight(),
    ..._quoted(a.sublist(1)),
  ];
}

/// One individual-answer entry while [_setIndividualAnswer] regroups them;
/// [lines] are its bytes as written, null once it has to be written anew.
class _AnswerEntry {
  final List<String> members;
  final String answer;
  final String? changedAt;
  List<String>? lines;
  _AnswerEntry(this.members, this.answer, this.lines, [this.changedAt]);
}

/// [value] with member [member]'s individual answer to question [q] set to
/// [answer] (SOM §11.9.8): the member leaves the line it was on (a line left
/// empty goes); a non-empty answer that is not commented joins the line whose
/// answer is identical and not commented, at its end, and otherwise gets a
/// new line after the last individual answer. The first individual answer
/// opens the run before the team's `**Answer:**`, with a `>` line between run
/// and team answer, and a run left empty takes that line with it. Entries left
/// alone keep their bytes.
String _setIndividualAnswer(
  String value,
  _Question q,
  String member,
  String answer, [
  String? changedAt,
]) {
  final lines = value.split('\n');
  final entries = [
    for (final a in q.answers)
      _AnswerEntry(
        List.of(a.members),
        a.answer,
        lines.sublist(a.line, a.end + 1),
        a.changedAt,
      ),
  ];
  for (final e in entries) {
    if (e.members.remove(member)) e.lines = null;
  }
  final kept = [
    for (final e in entries)
      if (e.members.isNotEmpty) e,
  ];
  final text = answer.trim();
  if (text.isNotEmpty) {
    final join = _isCommentedAnswer(text, q.options)
        ? null
        : kept
              .where(
                (e) =>
                    e.answer == text &&
                    e.changedAt == changedAt &&
                    !_isCommentedAnswer(e.answer, q.options),
              )
              .firstOrNull;
    if (join != null) {
      join.members.add(member);
      join.lines = null;
    } else {
      kept.add(_AnswerEntry([member], text, null, changedAt));
    }
  }
  final run = [
    for (final e in kept)
      ...e.lines ?? _individualAnswerLines(e.members, e.answer, e.changedAt),
  ];
  if (q.answers.isNotEmpty) {
    final from = q.answers.first.line;
    var to = q.answers.last.end;
    // A run left empty takes its separating `>` line with it.
    if (run.isEmpty &&
        to + 1 < lines.length &&
        _inner(lines[to + 1]).trim().isEmpty) {
      to++;
    }
    lines.replaceRange(from, to + 1, run);
  } else if (run.isNotEmpty) {
    if (q.answerLine != null) {
      lines.insertAll(q.answerLine!, [...run, '>']);
    } else {
      var last = q.regionEnd;
      while (last > q.header && _inner(lines[last]).trim().isEmpty) {
        last--;
      }
      lines.insertAll(last + 1, ['>', ...run]);
    }
  }
  return lines.join('\n');
}

/// Topics of the structural conflicts a merge writes (SOM §11.9.9); their
/// decisions are not text.
const _structuralTopics = {'Item removed', 'Item moved', 'Headline changed'};

/// A decided conflict, as `removeAllAnnotations` found it before any change.
class _DecidedConflict {
  final String path;
  final String? field;

  /// The block's position among the value's conflict blocks.
  final int index;
  final String id;
  final int line;
  final String decision;
  _DecidedConflict(
    this.path,
    this.field,
    this.index,
    this.id,
    this.line,
    this.decision,
  );
}

/// The text a conflict's decision chooses: the base, an alternative, or the
/// rewritten text.
String _chosenText(_Conflict c) {
  final letter = _decisionLetter(c.decision);
  if (letter == 'base') return c.base ?? '';
  if (letter != null) {
    return c.alternatives.firstWhere((a) => a.letter == letter).text;
  }
  return c.decision;
}

/// The text paragraphs (no annotation block) of a parsed value, as
/// (first, last) lines.
List<(int, int)> _textParagraphs(_Parsed p) => [
  for (final r in _paragraphs(p.lines, p.code))
    if (!p.blocks.any((b) => b.start == r.$1)) r,
];

/// [value] with the lines [s, e] replaced by [text].
String _replaceLines(String value, int s, int e, String text) {
  final lines = value.split('\n');
  lines.replaceRange(s, e + 1, text.split('\n'));
  return lines.join('\n');
}

/// [value] with the text paragraph directly before block [b] (annotation
/// blocks between them skipped) replaced by [text]; with none, [text] goes
/// before the block.
String _replaceParagraphBefore(String value, _Block b, String text) {
  final before = [
    for (final r in _textParagraphs(_parse(value)))
      if (r.$2 < b.start) r,
  ];
  if (before.isEmpty) {
    return _insertAfterLine(value, b.start - 1, text.split('\n'));
  }
  final (s, e) = before.last;
  return _replaceLines(value, s, e, text);
}

/// [value] with the run of text paragraphs directly before block [b] — a
/// whole-value unit (SOM §11.9.9) — replaced by [text].
String _replaceTextRun(String value, _Block b, String text) {
  final p = _parse(value);
  final paras = [
    for (final r in _paragraphs(p.lines, p.code))
      if (r.$2 < b.start) r,
  ];
  var k = paras.length;
  while (k > 0 && !p.blocks.any((x) => x.start == paras[k - 1].$1)) {
    k--;
  }
  final run = paras.sublist(k);
  if (run.isEmpty) {
    return _insertAfterLine(value, b.start - 1, text.split('\n'));
  }
  return _replaceLines(value, run.first.$1, run.last.$2, text);
}

// ---------------------------------------------------------------------------
// Document level.
// ---------------------------------------------------------------------------

/// The annotations of a document, and the operations that edit them
/// (SOM §11.9). Values are visited in a fixed order — content paths sorted,
/// then form paths sorted with their field names sorted — so "document order"
/// is the same in every runtime.
class SpecReviewAnnotations {
  /// The document.
  final SpecDocument doc;

  /// The document's id or name, written in front of a comment id cited
  /// outside the document (`SBP` → `SBP C-12`); null for bare ids.
  final String? qualifier;

  /// The clock the write operations take a change time from when no `at` is
  /// passed (SOM §11.9.10); null: the system clock in the writer's offset.
  final String Function()? clock;

  /// The write path of a release in work (SOM §11.9.3, *Release change
  /// marks*): when set, [setMarked] and [markAgainst] write release change
  /// marks naming its change items instead of review marks. Null: review
  /// marks, as in a review round.
  final SpecChangeWriter? changeWriter;

  /// The document's model, when known: [setMarked] and [markAgainst] then
  /// compare and write a Markdown value in its canonical form (SOM §11.3,
  /// *Markdown inside a value*), so a reformatting is no change mark. Null:
  /// every value as written.
  final SpecModel? model;

  /// Wraps [doc]. [clock] fixes the change time the writes record (the
  /// conformance drivers pass a fixed one). [changeWriter], given, writes
  /// [setMarked] and [markAgainst] as release change marks. [model], given,
  /// makes them compare Markdown values in their canonical form.
  SpecReviewAnnotations(
    this.doc, {
    this.qualifier,
    this.clock,
    this.changeWriter,
    this.model,
  });

  /// The model's reflection, for [specValueIsMarkdown].
  late final SpecReflection? _reflection = model == null
      ? null
      : SpecReflection(model!);

  /// Whether the value at [path] / [field] is Markdown in [model].
  bool _isMarkdown(String path, String? field) {
    final r = _reflection;
    return r != null && specValueIsMarkdown(r, path, field);
  }

  /// The change time a write records: [at] normalized, else the clock's.
  String _time(String? at) => at != null
      ? normalizeReviewTime(at)
      : (clock?.call() ?? systemReviewTime());

  /// Every value as (path, field or null, text), in document order: content,
  /// form fields, then the headlines that hold an inline mark, under the
  /// reserved field [kSpecHeadlineField] (SOM §11.9.3). A headline without a
  /// mark is no value here, so a document's revision is what it was before
  /// headlines could be marked.
  List<(String, String?, String)> _values() {
    final out = <(String, String?, String)>[];
    for (final path in doc.contentPaths.toList()..sort()) {
      out.add((path, null, doc.content(path) ?? ''));
    }
    for (final path in doc.formPaths.toList()..sort()) {
      for (final f in doc.formFieldNames(path).toList()..sort()) {
        out.add((path, f, doc.formField(path, f) ?? ''));
      }
    }
    for (final path in doc.headlinePaths.toList()..sort()) {
      final text = doc.headline(path) ?? '';
      if (text.contains('{') && _parse(text).marks.isNotEmpty) {
        out.add((path, kSpecHeadlineField, text));
      }
    }
    return out;
  }

  String _get(String path, String? field) =>
      (field == kSpecHeadlineField
          ? doc.headline(path)
          : field == null
          ? doc.content(path)
          : doc.formField(path, field)) ??
      '';

  void _set(String path, String? field, String value) {
    if (field == kSpecHeadlineField) {
      doc.setHeadline(path, value);
    } else if (field == null) {
      doc.setContent(path, value);
    } else {
      doc.setFormField(path, field, value);
    }
  }

  /// [value] as it is written at [path] / [field]: an embedded member of a
  /// bound document canonically ([SpecEmbeddedBinding.canonical]); `null`,
  /// with the refusal added to [refused], when it does not read or pass.
  String? _writable(
    String path,
    String? field,
    String value,
    List<SpecMarkRefusal> refused,
  ) {
    final binding = doc.embeddedBinding;
    if (field != null ||
        value.isEmpty ||
        binding == null ||
        binding.contentAt(path) == null) {
      return value;
    }
    try {
      return binding.canonical(doc, path, value);
    } on SpecEmbeddedException catch (e) {
      refused.add(
        SpecMarkRefusal(path: path, code: e.code.name, message: e.message),
      );
      return null;
    }
  }

  /// A headline is one line: it takes inline marks, never a block.
  void _refuseBlockIn(String? field) {
    if (field == kSpecHeadlineField) {
      throw SpecReviewAnnotationError(
        'a headline takes inline marks only, not a comment or question block',
      );
    }
  }

  /// Every annotation, in document order.
  List<SpecReviewAnnotation> list() => [
    for (final (path, field, text) in _values())
      ..._annotationsOf(_parse(text), path, field, qualifier),
  ];

  /// The counts a report needs.
  SpecReviewAnnotationCounts counts() {
    var q = 0, open = 0, unresolved = 0, c = 0, m = 0, x = 0, openX = 0;
    for (final a in list()) {
      switch (a.kind) {
        case SpecReviewAnnotationKind.question:
          q++;
          if (a.open) open++;
          if (a.unresolved) unresolved++;
        case SpecReviewAnnotationKind.comment:
          c++;
        case SpecReviewAnnotationKind.mark:
          m++;
        case SpecReviewAnnotationKind.conflict:
          x++;
          if (a.open) openX++;
      }
    }
    return SpecReviewAnnotationCounts(
      questions: q,
      openQuestions: open,
      answeredQuestions: q - open,
      comments: c,
      marks: m,
      unresolvedQuestions: unresolved,
      conflicts: x,
      openConflicts: openX,
    );
  }

  int _highestCommentNumber() {
    var high = 0;
    for (final a in list()) {
      if (a.kind == SpecReviewAnnotationKind.comment && a.id != null) {
        final n = int.parse(a.id!.substring(2));
        if (n > high) high = n;
      }
    }
    return high;
  }

  /// The id the next comment gets: `C-<n>`, n = the highest number in the
  /// document (or [floor], when higher) plus one. Writes nothing.
  String nextCommentId({int floor = 0}) {
    final high = _highestCommentNumber();
    return 'C-${(high > floor ? high : floor) + 1}';
  }

  /// Gives every comment without an id the next one, in document order, and
  /// returns the ids assigned. Nothing else changes.
  List<String> assignCommentIds({int floor = 0}) {
    final high = _highestCommentNumber();
    var next = (high > floor ? high : floor) + 1;
    final assigned = <String>[];
    for (final (path, field, text) in _values()) {
      final p = _parse(text);
      final bare = [
        for (final c in p.comments)
          if (c.id == null) c,
      ];
      if (bare.isEmpty) continue;
      final lines = text.split('\n');
      for (final c in bare) {
        final id = 'C-${next++}';
        assigned.add(id);
        final raw = lines[c.block.start];
        final at = c.markerEnd;
        if (at < raw.length && raw[at] == ' ') {
          lines[c.block.start] =
              '${raw.substring(0, at + 1)}**$id** ${raw.substring(at + 1)}';
        } else if (at >= raw.length) {
          lines[c.block.start] = '$raw **$id**';
        } else {
          lines[c.block.start] =
              '${raw.substring(0, at)} **$id** ${raw.substring(at)}';
        }
      }
      _set(path, field, lines.join('\n'));
    }
    return assigned;
  }

  /// Inserts a comment block after paragraph [afterParagraph] (0-based; -1:
  /// at the start) of the value at [path] / [field], and returns its id —
  /// [id] when given, else the next free one.
  String insertComment({
    required String path,
    String? field,
    required int afterParagraph,
    required String text,
    String? author,
    String? id,
    String? at,
  }) {
    final time = _time(at);
    final cid = id ?? nextCommentId();
    _refuseBlockIn(field);
    final value = _get(path, field);
    final end = _paragraphLastLine(value, afterParagraph);
    _set(
      path,
      field,
      _insertAfterLine(
        value,
        end,
        formatCommentBlock(
          id: cid,
          text: text,
          author: author,
          changedAt: time,
        ),
      ),
    );
    return cid;
  }

  /// Inserts a question block after paragraph [afterParagraph] (0-based; -1:
  /// at the start) of the value at [path] / [field]; its header carries the
  /// time [at] or the clock's (SOM §11.9.10).
  void insertQuestion({
    required String path,
    String? field,
    required int afterParagraph,
    required SpecQuestionDraft question,
    String? at,
  }) {
    final time = _time(at);
    _refuseBlockIn(field);
    final value = _get(path, field);
    final end = _paragraphLastLine(value, afterParagraph);
    _set(
      path,
      field,
      _insertAfterLine(
        value,
        end,
        formatQuestionBlock(question, changedAt: time),
      ),
    );
  }

  /// Inserts a question block directly after the comment [commentId]; its
  /// header carries the time [at] or the clock's (SOM §11.9.10).
  void insertQuestionAfterComment(
    String commentId,
    SpecQuestionDraft question, {
    String? at,
  }) {
    final time = _time(at);
    final (path, field, text, c) = _findComment(commentId);
    _set(
      path,
      field,
      _insertAfterLine(
        text,
        c.block.end,
        formatQuestionBlock(question, changedAt: time),
      ),
    );
  }

  /// Writes [answer] as the question's team answer, `**Answer (<time>):**`
  /// with the time [at] or the clock's (SOM §11.9.10); empty reopens it as
  /// `**Answer:**`. With [author], writes that member's individual answer
  /// instead, grouped and placed by the rules of SOM §11.9.8 (empty: only
  /// takes the member out); an author that is not a member id is refused.
  void setAnswer(
    String questionId,
    String answer, {
    String? author,
    String? at,
  }) {
    if (author != null && !_memberId.hasMatch(author)) {
      throw SpecReviewAnnotationError(
        '"$author" is not a member id (lowercase letters, digits and _)',
      );
    }
    final (path, field, text, _, q) = _findQuestion(questionId);
    if (author != null) {
      final time = answer.trim().isEmpty ? null : _time(at);
      _set(path, field, _setIndividualAnswer(text, q, author, answer, time));
      return;
    }
    final lines = text.split('\n');
    final a = answer.split('\n');
    final written = [
      answer.isEmpty
          ? '> $_answerLabel'
          : '> **Answer (${_time(at)}):** ${a.first}',
      if (answer.isNotEmpty) ..._quoted(a.sublist(1)),
    ];
    // The answer runs to the region's last non-empty line.
    var last = q.regionEnd;
    while (last > q.header && _inner(lines[last]).trim().isEmpty) {
      last--;
    }
    if (q.answerLine != null) {
      final from = q.answerLine!;
      final to = last < from ? from : last;
      lines.replaceRange(from, to + 1, written);
    } else {
      lines.insertAll(last + 1, ['>', ...written]);
    }
    _set(path, field, lines.join('\n'));
  }

  /// Replaces a comment's text; its marker, id and author stay as written.
  void editComment(String commentId, String text, {String? at}) {
    final time = _time(at);
    final (path, field, value, c) = _findComment(commentId);
    final lines = value.split('\n');
    final t = text.split('\n');
    final who = _authorAndTime(c.author, time);
    final block = [
      '${c.beforeAuthor.trimRight()} ($who): ${t.first}'.trimRight(),
      ..._quoted(t.sublist(1)),
    ];
    lines.replaceRange(c.block.start, c.block.end + 1, block);
    _set(path, field, lines.join('\n'));
  }

  /// Removes one comment or question by id (a qualified comment id, `SBP C-12`,
  /// is accepted). A question of a combined block takes only its own lines;
  /// the block goes when its last question does.
  void resolve(String id) {
    final bare = id.contains(' ') ? id.split(' ').last : id;
    if (bare.startsWith('C-')) {
      final (path, field, value, c) = _findComment(bare);
      _set(path, field, _removeLines(value, c.block.start, c.block.end));
      return;
    }
    final (path, field, value, b, q) = _findQuestion(bare);
    final p = _parse(value);
    final qs = p.questions.entries
        .firstWhere((e) => e.key.start == b.start)
        .value;
    if (qs.length == 1) {
      _set(path, field, _removeLines(value, b.start, b.end));
      return;
    }
    final lines = value.split('\n');
    lines.removeRange(q.header, q.regionEnd + 1);
    // A last question leaves the separator `>` lines of the one before it.
    var end = b.end - (q.regionEnd - q.header + 1);
    while (end > b.start && _inner(lines[end]).trim().isEmpty) {
      lines.removeAt(end);
      end--;
    }
    _set(path, field, lines.join('\n'));
  }

  /// Accepts ([accept]) or rejects the inline mark [index] (0-based among the
  /// marks of the value at [path] / [field]).
  void applyMark({
    required String path,
    String? field,
    required int index,
    bool accept = true,
  }) {
    final value = _get(path, field);
    final marks = _parse(value).marks;
    if (index < 0 || index >= marks.length) {
      throw SpecReviewAnnotationError(
        'no inline mark $index at $path${field == null ? '' : ' / $field'}',
      );
    }
    if (marks[index].release) {
      throw SpecReviewAnnotationError(
        _releaseRefusal(
          'mark $index at $path${field == null ? '' : ' / $field'}',
          marks[index].changeItems,
        ),
      );
    }
    _set(path, field, _decideMark(value, marks, index, accept));
  }

  /// The revision the mark ids are stable for: FNV-1a 64-bit over the UTF-8
  /// of every value in document order (path, NUL, field or empty, NUL, text,
  /// NUL), as 16 lower-case hex digits. Any change to a value changes it.
  String revision() {
    var h = BigInt.parse('cbf29ce484222325', radix: 16);
    final prime = BigInt.parse('100000001b3', radix: 16);
    final mask = (BigInt.one << 64) - BigInt.one;
    void add(String s) {
      for (final b in utf8.encode(s)) {
        h = ((h ^ BigInt.from(b)) * prime) & mask;
      }
      h = ((h ^ BigInt.zero) * prime) & mask;
    }

    for (final (path, field, text) in _values()) {
      add(path);
      add(field ?? '');
      add(text);
    }
    return h.toRadixString(16).padLeft(16, '0');
  }

  static bool _under(String path, String? under) =>
      under == null || path == under || path.startsWith('$under/');

  /// Every inline mark of the document, or of the subtree at [path], in
  /// document order.
  List<SpecMarkEntry> listMarks({String? path}) {
    final out = <SpecMarkEntry>[];
    var n = 0;
    for (final (vpath, field, text) in _values()) {
      final p = _parse(text);
      final paras = _paragraphs(p.lines, p.code);
      final first = n + 1;
      for (final m in p.marks) {
        final id = 'M-${++n}';
        if (!_under(vpath, path)) continue;
        final para = paras.firstWhere(
          (r) => r.$1 <= m.line && m.line <= r.$2,
          orElse: () => (m.line, m.line),
        );
        out.add(
          SpecMarkEntry(
            id: id,
            path: vpath,
            field: field,
            line: m.line,
            markKind: m.kind,
            oldText: _markReplacement(m, false),
            newText: _markReplacement(m, true),
            comment: m.quote?.comment ?? m.comment,
            markup: text.substring(m.start, m.end),
            context: p.lines.sublist(para.$1, para.$2 + 1).join('\n'),
            authors: m.authors,
            votes: m.votes,
            quotedChange: m.quote?.toJson(),
            commentId: m.commentIndex == null
                ? null
                : 'M-${first + m.commentIndex!}',
            changeId: m.changeIndex == null
                ? null
                : 'M-${first + m.changeIndex!}',
            changedAt: m.changedAt,
            releaseChange: m.release,
            changeItems: m.changeItems,
          ),
        );
      }
    }
    return out;
  }

  /// Applies [decide] to every mark in the subtree [under] (null: the whole
  /// document), one write per value.
  SpecMarkReport _applyMarks(
    SpecMarkDecision? Function(String id, _Mark mark) decide, {
    String? under,
    bool skipReleaseChanges = false,
  }) {
    final applied = <SpecMarkOutcome>[];
    final issues = <SpecMarkIssue>[];
    final refused = <SpecMarkRefusal>[];
    final skipped = <SpecMarkSkip>[];
    var n = 0;
    for (final (path, field, text) in _values()) {
      final p = _parse(text);
      final ids = [for (final _ in p.marks) 'M-${++n}'];
      if (!_under(path, under)) continue;
      for (final (line, code) in p.markIssues) {
        issues.add(
          SpecMarkIssue(path: path, field: field, line: line, issue: code),
        );
      }
      if (skipReleaseChanges) {
        for (var k = 0; k < p.marks.length; k++) {
          final m = p.marks[k];
          if (!m.release) continue;
          skipped.add(
            SpecMarkSkip(
              id: ids[k],
              path: path,
              field: field,
              line: m.line,
              markKind: m.kind,
              changeItems: m.changeItems,
              markup: text.substring(m.start, m.end),
            ),
          );
        }
      }
      var v = text;
      final outcomes = <SpecMarkOutcome>[];
      final decided = [
        for (var k = 0; k < p.marks.length; k++) decide(ids[k], p.marks[k]),
      ];
      bool isDecided(int k) =>
          decided[k] != null && decided[k] != SpecMarkDecision.leave;
      for (var k = p.marks.length - 1; k >= 0; k--) {
        if (!isDecided(k)) continue;
        final d = decided[k]!;
        final m = p.marks[k];
        final repl = _markReplacement(m, d == SpecMarkDecision.accept);
        final ci = m.commentIndex;
        if (ci != null && !isDecided(ci)) {
          v = _recordOutcome(
            v,
            p.marks[ci].quote!,
            d == SpecMarkDecision.accept,
          );
        }
        outcomes.insert(
          0,
          SpecMarkOutcome(
            id: ids[k],
            path: path,
            field: field,
            line: m.line,
            markKind: m.kind,
            decision: d,
            markup: text.substring(m.start, m.end),
            result: repl,
          ),
        );
        v = _replaceMark(v, m, repl, accept: d == SpecMarkDecision.accept);
      }
      if (v != text) {
        final written = _writable(path, field, v, refused);
        if (written == null) continue;
        _set(path, field, written);
      }
      applied.addAll(outcomes);
    }
    return SpecMarkReport(
      applied: applied,
      malformed: issues,
      refused: refused,
      skipped: skipped,
    );
  }

  /// Applies one decision per named mark in one write. Refused — nothing
  /// changes — when the document is no longer at [revision], or when a
  /// decision names a mark that does not exist. Marks not named, and marks
  /// decided `leave`, stay.
  SpecMarkReport decideMarks(
    Map<String, SpecMarkDecision> decisions, {
    required String revision,
  }) {
    final current = this.revision();
    if (revision != current) {
      throw SpecReviewAnnotationError(
        'the document changed since revision $revision (now $current); '
        'list the marks again',
      );
    }
    final known = {for (final m in listMarks()) m.id: m};
    for (final MapEntry(key: id, value: d) in decisions.entries) {
      final m = known[id];
      if (m == null) {
        throw SpecReviewAnnotationError('no inline mark $id in the document');
      }
      if (m.releaseChange && d != SpecMarkDecision.leave) {
        throw SpecReviewAnnotationError(_releaseRefusal(id, m.changeItems));
      }
    }
    final writer = changeWriter;
    if (writer != null) return _decideWithWriter(decisions, writer);
    return _applyMarks((id, _) => decisions[id]);
  }

  /// Whether [kind] is a change a reviewer proposes: an insertion, a deletion
  /// or a substitution.
  static bool _isChangeKind(SpecMarkKind kind) =>
      kind == SpecMarkKind.insertion ||
      kind == SpecMarkKind.deletion ||
      kind == SpecMarkKind.substitution;

  /// [decisions] in a release in work (SOM §11.9.3, *Release change marks*):
  /// an accepted change proposal becomes a release change mark through
  /// [writer]. The proposal is rejected, then its value is written through
  /// the writer as it reads with the proposal accepted — every other proposal
  /// rejected, the release's own marks accepted — so the writer marks it
  /// against the round original, keeps the other proposals and records the
  /// section's heading change ids. Every other decision (a rejection, a
  /// comment or highlight removed) is applied as without a writer. With
  /// [skipReleaseChanges] the release change marks are reported as skipped.
  SpecMarkReport _decideWithWriter(
    Map<String, SpecMarkDecision> decisions,
    SpecChangeWriter writer, {
    String? under,
    bool skipReleaseChanges = false,
  }) {
    final marks = listMarks();
    final byId = {for (final m in marks) m.id: m};
    final plain = <String, SpecMarkDecision>{};
    final accepted = <String, (String, String?, Set<String>)>{};
    for (final MapEntry(key: id, value: d) in decisions.entries) {
      final m = byId[id]!;
      if (d == SpecMarkDecision.accept &&
          _isChangeKind(m.markKind) &&
          !m.releaseChange) {
        final key = '${m.path}\u0000${m.field ?? ''}';
        accepted
            .putIfAbsent(key, () => (m.path, m.field, <String>{}))
            .$3
            .add(id);
        plain[id] = SpecMarkDecision.reject;
      } else {
        plain[id] = d;
      }
    }
    // What each value reads with its accepted proposals taken, on a scratch
    // copy of the value, before anything changes.
    final targets = <(String, String?, String)>[];
    for (final (path, field, ids) in accepted.values) {
      final scratch = SpecDocument();
      _setOn(scratch, path, field, _getOn(doc, path, field));
      final own = [
        for (final m in marks)
          if (m.path == path && m.field == field) m,
      ];
      final local = SpecReviewAnnotations(scratch);
      final localMarks = local.listMarks();
      local.decideMarks({
        for (var k = 0; k < own.length; k++)
          localMarks[k].id: ids.contains(own[k].id)
              ? SpecMarkDecision.accept
              : SpecMarkDecision.leave,
      }, revision: local.revision());
      targets.add((
        path,
        field,
        releaseCleanText(_getOn(scratch, path, field)),
      ));
    }
    final report = _applyMarks(
      (id, _) => plain[id],
      under: under,
      skipReleaseChanges: skipReleaseChanges,
    );
    for (final (path, field, text) in targets) {
      writer.setValue(path, field, text);
    }
    final taken = {for (final v in accepted.values) ...v.$3};
    return SpecMarkReport(
      applied: [
        for (final o in report.applied)
          if (taken.contains(o.id))
            SpecMarkOutcome(
              id: o.id,
              path: o.path,
              field: o.field,
              line: o.line,
              markKind: o.markKind,
              decision: SpecMarkDecision.accept,
              markup: o.markup,
              result: o.markKind == SpecMarkKind.deletion
                  ? ''
                  : byId[o.id]!.newText,
            )
          else
            o,
      ],
      malformed: report.malformed,
      conflicts: report.conflicts,
      refused: report.refused,
      skipped: report.skipped,
    );
  }

  /// A value of [doc]: content ([field] null), the headline
  /// ([kSpecHeadlineField]) or a form field.
  static String _getOn(SpecDocument doc, String path, String? field) =>
      (field == null
          ? doc.content(path)
          : field == kSpecHeadlineField
          ? doc.headline(path)
          : doc.formField(path, field)) ??
      '';

  static void _setOn(
    SpecDocument doc,
    String path,
    String? field,
    String text,
  ) {
    if (field == null) {
      doc.setContent(path, text);
    } else if (field == kSpecHeadlineField) {
      doc.setHeadline(path, text);
    } else {
      doc.setFormField(path, field, text);
    }
  }

  /// Accepts every inline mark under [path] (null: the whole document),
  /// except change comments and release change marks, which stay (SOM
  /// §11.9.3); the release change marks are reported as skipped. With a
  /// [changeWriter] (a release in work) every accepted change proposal
  /// becomes a release change mark, as [decideMarks] writes it.
  SpecMarkReport acceptAllMarks({String? path}) {
    final writer = changeWriter;
    if (writer == null) {
      return _applyMarks(
        (_, m) =>
            m.quote == null && !m.release ? SpecMarkDecision.accept : null,
        under: path,
        skipReleaseChanges: true,
      );
    }
    return _decideWithWriter(
      {
        for (final m in listMarks(path: path))
          if (m.quotedChange == null && !m.releaseChange)
            m.id: SpecMarkDecision.accept,
      },
      writer,
      under: path,
      skipReleaseChanges: true,
    );
  }

  /// Rejects every inline mark under [path] (null: the whole document),
  /// except change comments and release change marks, which stay (SOM
  /// §11.9.3); the release change marks are reported as skipped.
  SpecMarkReport rejectAllMarks({String? path}) => _applyMarks(
    (_, m) => m.quote == null && !m.release ? SpecMarkDecision.reject : null,
    under: path,
    skipReleaseChanges: true,
  );

  /// The mark `M-<n>` [markId] with its value, refused when the document is
  /// no longer at [revision] (when given) or holds no such mark.
  (String, String?, String, _Parsed, int) _findMark(
    String markId,
    String? revision,
  ) {
    if (revision != null) {
      final current = this.revision();
      if (revision != current) {
        throw SpecReviewAnnotationError(
          'the document changed since revision $revision (now $current); '
          'list the marks again',
        );
      }
    }
    var n = 0;
    for (final (path, field, text) in _values()) {
      final p = _parse(text);
      for (var k = 0; k < p.marks.length; k++) {
        if ('M-${++n}' == markId) return (path, field, text, p, k);
      }
    }
    throw SpecReviewAnnotationError('no inline mark $markId in the document');
  }

  /// Writes a change comment (SOM §11.9.3) directly after the change mark
  /// [markId], its quote written from the mark and [text] after it, with an
  /// attribution token `{@author}` when [author] is given, and returns the
  /// new comment's id. Refused — nothing changes — for an unknown id, a
  /// stale [revision], a mark that is not a change or already has an
  /// attached comment, a change its quote cannot hold, a [text] that is
  /// empty or holds a mark delimiter or a blank line, and an [author] that
  /// is not a member id.
  String commentChange(
    String markId,
    String text, {
    String? author,
    String? revision,
    String? at,
  }) {
    final time = _time(at);
    final (path, field, value, p, k) = _findMark(markId, revision);
    final m = p.marks[k];
    if (!_isChangeMark(m.kind)) {
      throw SpecReviewAnnotationError(
        '$markId is a ${m.kind.name} mark, not a change',
      );
    }
    if (m.commentIndex != null) {
      throw SpecReviewAnnotationError(
        '$markId already has a comment; edit it instead',
      );
    }
    final comment = _checkInlineComment(text);
    if (author != null && !_memberId.hasMatch(author)) {
      throw SpecReviewAnnotationError('"$author" is not a member id');
    }
    final d = switch (m.kind) {
      SpecMarkKind.insertion => '++',
      SpecMarkKind.deletion => '--',
      _ => '~~',
    };
    final body = m.kind == SpecMarkKind.substitution
        ? '${m.text} ~> ${m.newText}'
        : m.text;
    if (body.contains('$d]') || body.contains('<<}')) {
      throw SpecReviewAnnotationError(
        '$markId holds "$d]" or "<<}", which its quote cannot hold',
      );
    }
    final markup =
        '{>> [$d $body $d] $comment <<}'
        '${formatAttributionToken([if (author != null) author], const [], changedAt: time)}';
    _set(
      path,
      field,
      '${value.substring(0, m.end)}$markup${value.substring(m.end)}',
    );
    return 'M-${int.parse(markId.substring(2)) + 1}';
  }

  /// Replaces the comment of the comment mark, change comment or commented
  /// highlight [markId] with [text] (SOM §11.9.3). A change comment keeps
  /// its quote as written, and the attribution token stays. Refused —
  /// nothing changes — for an unknown id, a stale [revision], a mark that
  /// holds no comment, and a [text] that is empty or holds a mark delimiter
  /// or a blank line.
  void editMarkComment(
    String markId,
    String text, {
    String? revision,
    String? at,
  }) {
    final time = _time(at);
    final (path, field, value, p, k) = _findMark(markId, revision);
    final m = p.marks[k];
    final comment = _checkInlineComment(text);
    final String markup;
    if (m.kind == SpecMarkKind.comment) {
      final q = m.quote;
      final open = m.start + 3;
      markup = q == null
          ? '{>> $comment <<}'
          : '{>> ${value.substring(open, q.end).trimLeft()} $comment <<}';
    } else if (m.kind == SpecMarkKind.highlight && m.comment != null) {
      markup = '{== ${m.text} ==}{>> $comment <<}';
    } else {
      throw SpecReviewAnnotationError('$markId holds no comment');
    }
    final token = formatAttributionToken(m.authors, m.votes, changedAt: time);
    _set(
      path,
      field,
      '${value.substring(0, m.start)}$markup$token${value.substring(m.end)}',
    );
  }

  /// Removes every annotation and writes the result back: every inline mark
  /// accepted, every conflict's decision applied (SOM §11.9.8), every
  /// comment, question and conflict block removed. Malformed marks stay and
  /// are reported. Refused — nothing changes — while a conflict is open,
  /// unresolved (`open:`), malformed, or decided for a letter it has no
  /// alternative for.
  SpecMarkReport removeAllAnnotations() {
    final writer = changeWriter;
    if (writer != null) return _removeAllInRelease(writer);
    final decided = _decidedConflicts();
    final marks = _applyMarks((_, _) => SpecMarkDecision.accept);
    final outcomes = <SpecConflictOutcome>[];
    final refused = [...marks.refused];
    final refusedPaths = {for (final r in refused) r.path};
    for (final (path, field, text) in _values()) {
      if (field == null && refusedPaths.contains(path)) continue;
      var v = text;
      final here = [
        for (final d in decided)
          if (d.path == path && d.field == field) d,
      ];
      if (here.isNotEmpty) v = _applyConflicts(path, field, v, here, outcomes);
      while (true) {
        final p = _parse(v);
        if (p.blocks.isEmpty) break;
        final b = p.blocks.last;
        v = _removeLines(v, b.start, b.end);
      }
      if (v != text) {
        final written = _writable(path, field, v, refused);
        if (written != null) _set(path, field, written);
      }
    }
    outcomes.removeWhere(
      (o) => o.field == null && refused.any((r) => r.path == o.path),
    );
    return SpecMarkReport(
      applied: marks.applied,
      malformed: marks.malformed,
      conflicts: outcomes,
      refused: refused,
    );
  }

  /// [removeAllAnnotations] in a release in work: the release change marks
  /// stay (the round end removes them, after its report), every other mark is
  /// accepted — a change proposal as a release change mark through [writer],
  /// as [decideMarks] writes it — and every comment and question block is
  /// removed. A conflict block is refused, nothing removed: applying its
  /// decision is a change of the release's text, written with the change
  /// writer as a value of its own.
  SpecMarkReport _removeAllInRelease(SpecChangeWriter writer) {
    final conflicts = [
      for (final a in list())
        if (a.kind == SpecReviewAnnotationKind.conflict) a.id ?? a.path,
    ];
    if (conflicts.isNotEmpty) {
      throw SpecReviewAnnotationError(
        'the document holds conflict blocks (${conflicts.join(', ')}): in a '
        'release in work a decided conflict is not applied by removing the '
        'annotations; write the decided text and remove the block',
      );
    }
    final marks = _decideWithWriter({
      for (final m in listMarks())
        if (!m.releaseChange) m.id: SpecMarkDecision.accept,
    }, writer);
    final refused = [...marks.refused];
    for (final (path, field, text) in _values()) {
      var v = text;
      while (true) {
        final p = _parse(v);
        if (p.blocks.isEmpty) break;
        final b = p.blocks.last;
        v = _removeLines(v, b.start, b.end);
      }
      if (v != text) {
        final written = _writable(path, field, v, refused);
        if (written != null) _set(path, field, written);
      }
    }
    return SpecMarkReport(
      applied: marks.applied,
      malformed: marks.malformed,
      conflicts: const [],
      refused: refused,
    );
  }

  /// Every conflict block of the document with the line it opens on, in
  /// document order — or the refusal of [removeAllAnnotations] when one of
  /// them cannot be applied.
  List<_DecidedConflict> _decidedConflicts() {
    final out = <_DecidedConflict>[];
    for (final (path, field, text) in _values()) {
      final p = _parse(text);
      var index = 0;
      for (final b in p.blocks) {
        if (b.kind != SpecReviewAnnotationKind.conflict) continue;
        final c = p.conflicts[b]!;
        final where =
            '$path${field == null ? '' : ' / $field'}, line ${b.start}';
        if (c.id == null || c.base == null || c.alternatives.isEmpty) {
          throw SpecReviewAnnotationError(
            '$where: a malformed conflict block cannot be applied',
          );
        }
        if (c.decision.isEmpty || _isUnresolved(c.decision)) {
          throw SpecReviewAnnotationError(
            '$where: conflict ${c.id} is '
            '${c.decision.isEmpty ? 'open' : 'unresolved'}; decide it before '
            'removing the annotations',
          );
        }
        final letter = _decisionLetter(c.decision);
        if (letter != null &&
            letter != 'base' &&
            !c.alternatives.any((a) => a.letter == letter)) {
          throw SpecReviewAnnotationError(
            '$where: conflict ${c.id} has no alternative ($letter)',
          );
        }
        out.add(
          _DecidedConflict(path, field, index++, c.id!, b.start, c.decision),
        );
      }
    }
    return out;
  }

  /// Applies the decided conflicts of one value (marks already accepted),
  /// from the last block up so earlier line numbers stay valid, and records
  /// each. Where the chosen text goes follows the conflict's text (SOM
  /// §11.9.8, "Applying"): a form field, another value, this value's text
  /// paragraphs, or — the default — the text paragraph directly before the
  /// block.
  String _applyConflicts(
    String path,
    String? field,
    String value,
    List<_DecidedConflict> decided,
    List<SpecConflictOutcome> outcomes,
  ) {
    var v = value;
    final recorded = <SpecConflictOutcome>[];
    final p = _parse(v);
    final conflicts = [
      for (final b in p.blocks)
        if (b.kind == SpecReviewAnnotationKind.conflict) p.conflicts[b]!,
    ];
    for (var k = conflicts.length - 1; k >= 0; k--) {
      final d = decided.firstWhere((x) => x.index == k);
      final c = conflicts[k];
      final result = _chosenText(c);
      recorded.insert(
        0,
        SpecConflictOutcome(
          id: d.id,
          path: path,
          field: field,
          line: d.line,
          decision: d.decision,
          result: result,
        ),
      );
      v = _applyConflict(path, field, v, c, result);
    }
    outcomes.addAll(recorded);
    return v;
  }

  String _applyConflict(
    String path,
    String? field,
    String value,
    _Conflict c,
    String result,
  ) {
    if (_structuralTopics.contains(c.topic)) return value;
    final target = RegExp(r'^(\S+) (\S+)$').firstMatch(c.text);
    // A heading's markers (a three-way merge's `Value changed`): the chosen
    // codeSpec or units goes to the heading.
    if (target != null && target.group(2) == 'codeSpec') {
      doc.setCodeSpec(target.group(1)!, result);
      return value;
    }
    if (target != null && target.group(2) == 'units') {
      doc.setUnits(target.group(1)!, result);
      return value;
    }
    if (target != null &&
        doc.formField(target.group(1)!, target.group(2)!) != null) {
      doc.setFormField(target.group(1)!, target.group(2)!, result);
      return value;
    }
    if (field == null && c.text == path) {
      return _replaceTextRun(value, c.block, result);
    }
    if (RegExp(r'^[^\s,]+/[^\s,]+$').hasMatch(c.text) && c.text != path) {
      doc.setContent(c.text, result);
      return value;
    }
    return _replaceParagraphBefore(value, c.block, result);
  }

  /// Writes [text] at [path] / [field] as a marked change against the value
  /// there now (SOM §11.9.3). A value that already holds change marks is
  /// compared from its original — every mark rejected — so a second edit of
  /// the same passage updates its mark instead of nesting one.
  ///
  /// With a [changeWriter] (a release in work) the change is written as
  /// release change marks of its change items, attributed to its author and
  /// time ([author] and [at] are not used). Without one, a value holding
  /// release change marks takes the change as a reviewer's proposal on the
  /// release's text: the release change marks stay as they are, and a
  /// proposal that would touch one is refused.
  SpecMarkedChange setMarked({
    required String path,
    String? field,
    required String text,
    String? author,
    String? at,
  }) {
    final writer = changeWriter;
    if (writer != null) {
      final r = writer.setValue(path, field, text);
      return SpecMarkedChange(r.text, exact: r.exact);
    }
    _checkAuthor(author);
    final time = _time(at);
    final current = _get(path, field);
    final base = acceptReleaseChangesText(current);
    // A Markdown value is marked in its canonical form: a reformatting is no
    // change mark (SOM §11.3, *Markdown inside a value*).
    final canonical = base == current && _isMarkdown(path, field);
    final from = canonical ? specNormalizeValueMarkdown(base) : base;
    final result = _markKeepingChangeComments(
      from,
      canonical ? specNormalizeValueMarkdown(text) : text,
    );
    final stamped = SpecMarkedChange(
      _keepReleaseChanges(
        path,
        field,
        current,
        base,
        _stampMarks(from, result.text, author, time),
      ),
      exact: result.exact,
    );
    _set(path, field, stamped.text);
    return stamped;
  }

  /// [proposed], marks written against [base] ([current] with its release
  /// change marks accepted), carried onto [current] so that its release
  /// change marks stay as they are (SOM §11.9.3: a reviewer's proposal stays
  /// a separate mark). Refused when a proposal touches one.
  String _keepReleaseChanges(
    String path,
    String? field,
    String current,
    String base,
    String proposed,
  ) {
    if (base == current) return proposed;
    final kept = transplantEdits(base, proposed, current);
    if (kept == null) {
      throw SpecReviewAnnotationError(
        'the change at $path${field == null ? '' : ' / $field'} touches a '
        'release change mark; a proposal stays a separate mark beside it '
        '(SOM §11.9.3)',
      );
    }
    return kept;
  }

  void _checkAuthor(String? author) {
    if (author != null && !_memberId.hasMatch(author)) {
      throw SpecReviewAnnotationError(
        '"$author" is not a member id (lowercase letters, digits and _)',
      );
    }
  }

  /// Marks the value at [path] / [field] as a change against [earlier], an
  /// earlier version of it.
  SpecMarkedChange markAgainst({
    required String path,
    String? field,
    required String earlier,
    String? author,
    String? at,
  }) {
    final writer = changeWriter;
    if (writer != null) {
      final r = writer.markAgainst(path, field, earlier);
      return SpecMarkedChange(r.text, exact: r.exact);
    }
    _checkAuthor(author);
    final time = _time(at);
    final current = _get(path, field);
    final base = acceptReleaseChangesText(current);
    final canonical = base == current && _isMarkdown(path, field);
    final from = canonical ? specNormalizeValueMarkdown(base) : base;
    final result = markChangeText(
      canonical ? specNormalizeValueMarkdown(earlier) : earlier,
      from,
    );
    final stamped = SpecMarkedChange(
      _keepReleaseChanges(
        path,
        field,
        current,
        base,
        _stampMarks(from, result.text, author, time),
      ),
      exact: result.exact,
    );
    _set(path, field, stamped.text);
    return stamped;
  }

  /// The paragraphs of the value at [path] / [field], in order — the units
  /// `afterParagraph` of [insertComment] and [insertQuestion] counts. Throws
  /// [SpecReviewAnnotationError] when the document holds no such value.
  List<SpecParagraph> paragraphs({required String path, String? field}) {
    final value = field == null
        ? doc.content(path)
        : doc.formField(path, field);
    if (value == null) {
      throw SpecReviewAnnotationError(
        'no value at $path${field == null ? '' : ' / $field'}',
      );
    }
    final p = _parse(value);
    final paras = _paragraphs(p.lines, p.code);
    return [
      for (var i = 0; i < paras.length; i++)
        SpecParagraph(
          index: i,
          startLine: paras[i].$1,
          endLine: paras[i].$2,
          text: p.lines.sublist(paras[i].$1, paras[i].$2 + 1).join('\n'),
          annotation: [
            for (final b in p.blocks)
              if (b.start == paras[i].$1) b.kind.name,
          ].firstOrNull,
        ),
    ];
  }

  /// A copy of the document without any annotation, for reading. The
  /// document itself is unchanged.
  ///
  /// The strip of SOM §11.10 with `drop: [comments]`
  /// ([SpecDocumentStrip.strip]): every value is stripped, headlines
  /// included.
  SpecDocument stripped() => SpecDocumentStrip.strip(
    doc,
    const SpecStripOptions(drop: {'comments'}),
  ).document;

  int _paragraphLastLine(String value, int afterParagraph) {
    if (afterParagraph < 0) return -1;
    final lines = value.split('\n');
    final paras = _paragraphs(lines, _codeLines(lines));
    if (value.isEmpty || afterParagraph >= paras.length) {
      throw SpecReviewAnnotationError(
        'the value has ${value.isEmpty ? 0 : paras.length} paragraph(s); '
        'there is no paragraph $afterParagraph',
      );
    }
    return paras[afterParagraph].$2;
  }

  (String, String?, String, _Comment) _findComment(String id) {
    for (final (path, field, text) in _values()) {
      for (final c in _parse(text).comments) {
        if (c.id == id) return (path, field, text, c);
      }
    }
    throw SpecReviewAnnotationError('no comment $id in the document');
  }

  (String, String?, String, _Block, _Question) _findQuestion(String id) {
    for (final (path, field, text) in _values()) {
      final p = _parse(text);
      for (final b in p.blocks) {
        for (final q in p.questions[b] ?? const <_Question>[]) {
          if (q.id == id) return (path, field, text, b, q);
        }
      }
    }
    throw SpecReviewAnnotationError('no question $id in the document');
  }

  /// The instance-tier findings on annotations (SOM §11.9.5), ordered by path.
  List<SpecValidationError> validate() {
    final errors = <SpecValidationError>[];
    final seen = <String>{};
    for (final (path, field, text) in _values()) {
      final p = _parse(text);
      final where = field == null ? path : '$path / $field';
      for (final m in p.malformed) {
        errors.add(
          SpecValidationError(
            path: path,
            code: SpecValidationCode.annotationMalformed,
            message: '$where, $m',
          ),
        );
      }
      for (final (code, m) in p.tokenIssues) {
        errors.add(
          SpecValidationError(path: path, code: code, message: '$where, $m'),
        );
      }
      if (field != null) {
        for (final b in p.blocks) {
          errors.add(
            SpecValidationError(
              path: path,
              code: SpecValidationCode.annotationMisplaced,
              message:
                  '$where, line ${b.start}: a ${b.kind.name} block sits in a '
                  'form field value; it belongs in the form\'s preamble, '
                  'above the first field (SOM §11.9.4)',
            ),
          );
        }
      }
      final ids = [
        for (final c in p.comments)
          if (c.id != null) c.id!,
        for (final qs in p.questions.values)
          for (final q in qs) q.id,
        for (final c in p.conflicts.values)
          if (c.id != null) c.id!,
      ];
      for (final id in ids) {
        if (!seen.add(id)) {
          errors.add(
            SpecValidationError(
              path: path,
              code: SpecValidationCode.duplicateAnnotationId,
              message: '$where: $id is used more than once in the document',
            ),
          );
        }
      }
    }
    final indexed = [for (var i = 0; i < errors.length; i++) (i, errors[i])];
    indexed.sort((a, b) {
      final c = a.$2.path.compareTo(b.$2.path);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
    return [for (final e in indexed) e.$2];
  }
}

// ---------------------------------------------------------------------------
// Writing changes as inline marks (SOM §11.9.3, annot5).
// ---------------------------------------------------------------------------

/// A value written as a marked change.
class SpecMarkedChange {
  /// The value with every difference marked.
  final String text;

  /// Whether accepting the marks gives exactly the new value and rejecting
  /// them exactly the old one. A value of white space alone reads as empty:
  /// a mark alone on its line is a whole line (SOM §11.9.3), so that side
  /// comes back empty. False when a difference cannot be marked — a change
  /// inside fenced code, or text that holds mark delimiters — and the new
  /// value was written unmarked instead.
  final bool exact;

  /// Creates a result.
  const SpecMarkedChange(this.text, {required this.exact});

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {'text': text, 'exact': exact};
}

/// One token of a value: a run of whitespace, a word (a run of non-whitespace
/// with inline code spans kept whole) or a fenced code block (its lines).
/// With punctuation split, each punctuation mark at a word's start or end is
/// a token of its own.
class _Tok {
  final String text;
  final bool space;
  _Tok(this.text, this.space);
}

bool _isWs(String c) => c == ' ' || c == '\t' || c == '\n';

/// The punctuation a word's ends are split at when [_tokens] splits
/// punctuation (never a mark delimiter, an emphasis marker or a backtick).
bool _isEdgePunct(String c) => '.,;:!?()[]"\'«»…'.contains(c);

List<_Tok> _tokens(String value, {bool splitPunct = false}) {
  final out = <_Tok>[];
  void add(String t, bool space) {
    if (t.isEmpty) return;
    if (space && out.isNotEmpty && out.last.space) {
      out[out.length - 1] = _Tok(out.last.text + t, true);
    } else {
      out.add(_Tok(t, space));
    }
  }

  void words(String s) {
    var i = 0;
    while (i < s.length) {
      if (_isWs(s[i])) {
        final st = i;
        while (i < s.length && _isWs(s[i])) {
          i++;
        }
        add(s.substring(st, i), true);
        continue;
      }
      final st = i;
      while (i < s.length && !_isWs(s[i])) {
        if (s[i] == '`') {
          var n = 0;
          while (i + n < s.length && s[i + n] == '`') {
            n++;
          }
          // The matching run of exactly n backticks ends the span.
          var j = i + n;
          var close = -1;
          while (j < s.length) {
            if (s[j] == '`') {
              var m = 0;
              while (j + m < s.length && s[j + m] == '`') {
                m++;
              }
              if (m == n) {
                close = j;
                break;
              }
              j += m;
            } else {
              j++;
            }
          }
          i = close < 0 ? i + n : close + n;
          continue;
        }
        i++;
      }
      final w = s.substring(st, i);
      if (!splitPunct || w.contains('`')) {
        add(w, false);
        continue;
      }
      var a = 0, b = w.length;
      while (a < b && _isEdgePunct(w[a])) {
        a++;
      }
      while (b > a && _isEdgePunct(w[b - 1])) {
        b--;
      }
      // Each punctuation mark is a token, so `).` still keeps its `.`.
      for (var q = 0; q < a; q++) {
        add(w[q], false);
      }
      add(w.substring(a, b), false);
      for (var q = b; q < w.length; q++) {
        add(w[q], false);
      }
    }
  }

  final lines = value.split('\n');
  final code = _codeLines(lines);
  var k = 0;
  while (k < lines.length) {
    if (k > 0) add('\n', true);
    final st = k;
    final isCode = code[k];
    while (k + 1 < lines.length && code[k + 1] == isCode) {
      k++;
    }
    final run = lines.sublist(st, k + 1).join('\n');
    if (isCode) {
      add(run, false);
    } else {
      words(run);
    }
    k++;
  }
  return out;
}

/// The diff of two token lists as ops: 0 keep, 1 delete (old), 2 insert
/// (new), with their tokens. LCS over token text; ties prefer the deletion.
List<(int, _Tok)> _diff(List<_Tok> a, List<_Tok> b) {
  final n = a.length, m = b.length;
  final l = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      l[i][j] = a[i].text == b[j].text
          ? l[i + 1][j + 1] + 1
          : (l[i + 1][j] >= l[i][j + 1] ? l[i + 1][j] : l[i][j + 1]);
    }
  }
  final ops = <(int, _Tok)>[];
  var i = 0, j = 0;
  while (i < n || j < m) {
    if (i < n && j < m && a[i].text == b[j].text) {
      ops.add((0, a[i]));
      i++;
      j++;
    } else if (j >= m || (i < n && l[i + 1][j] >= l[i][j + 1])) {
      ops.add((1, a[i]));
      i++;
    } else {
      ops.add((2, b[j]));
      j++;
    }
  }
  return ops;
}

/// [s] with its leading and trailing whitespace removed (spaces, tabs,
/// newlines).
String _trimWs(String s) {
  var a = 0, b = s.length;
  while (a < b && _isWs(s[a])) {
    a++;
  }
  while (b > a && _isWs(s[b - 1])) {
    b--;
  }
  return s.substring(a, b);
}

/// The markup for one region whose old text is [o] and new text is [n] (both
/// trimmed, not both empty).
String _markup(String o, String n) {
  if (o.isEmpty) return '{++ $n ++}';
  if (n.isEmpty) return '{-- $o --}';
  return '{~~ $o ~> $n ~~}';
}

/// The marked emission for the region [r0, r1) of [ops], with the old and the
/// new text around it, or null when no mark round-trips there.
String? _emitRegion(
  List<(int, _Tok)> ops,
  int r0,
  int r1,
  String oldBefore,
  String newBefore,
  String oldAfter,
  String newAfter,
) {
  final o = StringBuffer(), n = StringBuffer();
  for (var k = r0; k < r1; k++) {
    final (kind, t) = ops[k];
    if (kind != 2) o.write(t.text);
    if (kind != 1) n.write(t.text);
  }
  final os = o.toString(), ns = n.toString();
  // Whitespace the two sides share at the edges stays outside the mark.
  var lead = 0;
  while (lead < os.length &&
      lead < ns.length &&
      os[lead] == ns[lead] &&
      _isWs(os[lead])) {
    lead++;
  }
  var trail = 0;
  while (trail < os.length - lead &&
      trail < ns.length - lead &&
      os[os.length - 1 - trail] == ns[ns.length - 1 - trail] &&
      _isWs(os[os.length - 1 - trail])) {
    trail++;
  }
  final oi = os.substring(lead, os.length - trail);
  final ni = ns.substring(lead, ns.length - trail);
  // The mark's content is trimmed when read, so it must already be trimmed;
  // the whitespace still differing is placed outside, on the side whose text
  // keeps it, and the tidy rules then have to restore the other side.
  final ot = _trimWs(oi), nt = _trimWs(ni);
  if (ot.isEmpty && nt.isEmpty) return null;
  final pre = os.substring(0, lead);
  final post = os.substring(os.length - trail);
  String leadWs(String x) => x.substring(0, x.length - x.trimLeft().length);
  String trailWs(String x) => x.substring(x.trimRight().length);
  final candidates = [
    (leadWs(ni), trailWs(ni)),
    (leadWs(oi), trailWs(oi)),
    ('', ''),
    (leadWs(ni), ''),
    ('', trailWs(ni)),
  ];
  for (final (wl, wr) in candidates) {
    final emission = '$pre$wl${_markup(ot, nt)}$wr$post';
    final acc = applyInlineMarksText(
      '$newBefore$emission$newAfter',
      accept: true,
    );
    final rej = applyInlineMarksText(
      '$oldBefore$emission$oldAfter',
      accept: false,
    );
    if (acc == '$newBefore$ns$newAfter' && rej == '$oldBefore$os$oldAfter') {
      return emission;
    }
  }
  return null;
}

/// Marks the token-level differences of [o] → [n], where the text before
/// them is [ob] (old) / [nb] (new) and after them [oa] / [na]. Null when the
/// marks do not round-trip. [splitPunct] splits a word's punctuation off
/// (see [_tokens]).
String? _markTokens(
  String o,
  String n,
  String ob,
  String nb,
  String oa,
  String na, {
  bool splitPunct = false,
}) {
  final a = _tokens(o, splitPunct: splitPunct);
  final b = _tokens(n, splitPunct: splitPunct);
  final forward = _markOps(_diff(a, b), o, n, ob, nb, oa, na);
  if (forward != null || !splitPunct) return forward;
  // Split punctuation repeats: `)` against ` (see))` keeps the first `)` and
  // cuts the insertion around it, where keeping the last marks it whole.
  final fromEnd = _diff(a.reversed.toList(), b.reversed.toList()).reversed;
  return _markOps(fromEnd.toList(), o, n, ob, nb, oa, na);
}

/// [_markTokens] for one alignment [ops] of [o] → [n].
String? _markOps(
  List<(int, _Tok)> ops,
  String o,
  String n,
  String ob,
  String nb,
  String oa,
  String na,
) {
  var runs = <(int, int)>[];
  var k = 0;
  while (k < ops.length) {
    if (ops[k].$1 == 0) {
      k++;
      continue;
    }
    final s = k;
    while (k < ops.length && ops[k].$1 != 0) {
      k++;
    }
    runs.add((s, k));
  }
  // Changes separated by at most two unchanged words are one mark.
  final merged = <(int, int)>[];
  for (final r in runs) {
    if (merged.isNotEmpty) {
      var words = 0;
      for (var q = merged.last.$2; q < r.$1; q++) {
        if (!ops[q].$2.space) words++;
      }
      if (words <= 2) {
        merged[merged.length - 1] = (merged.last.$1, r.$2);
        continue;
      }
    }
    merged.add(r);
  }
  runs = merged;

  String side(int from, int to, int skip) {
    final b = StringBuffer();
    for (var q = from; q < to; q++) {
      if (ops[q].$1 != skip) b.write(ops[q].$2.text);
    }
    return b.toString();
  }

  // Left to right; a region that does not round-trip grows by one token on
  // each side and is tried again.
  final out = StringBuffer();
  var pos = 0;
  for (var ri = 0; ri < runs.length; ri++) {
    var (r0, r1) = runs[ri];
    if (r0 < pos) r0 = pos;
    String? emission;
    while (true) {
      emission = _emitRegion(
        ops,
        r0,
        r1,
        '$ob${side(0, r0, 2)}',
        '$nb${side(0, r0, 1)}',
        '${side(r1, ops.length, 2)}$oa',
        '${side(r1, ops.length, 1)}$na',
      );
      if (emission != null || (r0 <= pos && r1 >= ops.length)) break;
      if (r0 > pos) r0--;
      if (r1 < ops.length) r1++;
    }
    if (emission == null) return null;
    out
      ..write(side(pos, r0, 1))
      ..write(emission);
    pos = r1;
    while (ri + 1 < runs.length && runs[ri + 1].$2 <= pos) {
      ri++;
    }
  }
  out.write(side(pos, ops.length, 1));
  final text = out.toString();
  if (applyInlineMarksText('$nb$text$na', accept: true) != '$nb$n$na' ||
      applyInlineMarksText('$ob$text$oa', accept: false) != '$ob$o$oa') {
    return null;
  }
  return text;
}

/// A whole line marked as inserted (`++`) or deleted (`--`): its indentation
/// stays outside the mark; a blank line stays blank.
String _lineMark(String line, String d) {
  final body = line.trimLeft();
  if (body.trim().isEmpty) return line;
  final indent = line.substring(0, line.length - body.length);
  return '$indent{$d ${body.trimRight()} $d}';
}

/// [newValue] with its differences from [oldValue] marked, so that accepting
/// every mark gives exactly [newValue] and rejecting every mark exactly
/// [oldValue] (SOM §11.9.3). The diff runs by line, then by word inside a
/// changed run of lines; changes separated by at most two unchanged words are
/// one mark, and nothing inside code is marked. Words are kept whole; only
/// when no mark of whole words round-trips is a word's punctuation split off
/// (`. Next` → ` only. Next` marks ` {++ only ++}. Next`), before a changed
/// line is marked whole.
///
/// [before] and [after], when given, are the text of the line around a
/// stretch: [oldValue] and [newValue] are then that stretch, the same
/// [before] and [after] standing on both sides (they may hold marks of their
/// own). The stretch's marks are checked in its line — accepting every mark
/// of `before + marked + after` gives the line with [newValue], rejecting
/// every mark the line with [oldValue] — and a stretch is never marked with
/// whole-line marks: when no inline mark round-trips, the whole stretch is
/// one substitution and the result is not [SpecMarkedChange.exact].
SpecMarkedChange markChangeText(
  String oldValue,
  String newValue, {
  String? before,
  String? after,
}) {
  if (oldValue == newValue) {
    return SpecMarkedChange(newValue, exact: true);
  }
  // A stretch with no text around it is a whole line: its line is marked
  // as a value's is.
  if ((before ?? '').isNotEmpty || (after ?? '').isNotEmpty) {
    return _markStretch(oldValue, newValue, before ?? '', after ?? '');
  }
  final ol = oldValue.split('\n'), nl = newValue.split('\n');
  final oc = _codeLines(ol), nc = _codeLines(nl);
  final lops = _diff(
    [for (final l in ol) _Tok(l, false)],
    [for (final l in nl) _Tok(l, false)],
  );
  final out = <String>[];
  var exact = true;
  var oi = 0, ni = 0, k = 0;
  String join(List<String> ls) => ls.join('\n');
  while (k < lops.length) {
    if (lops[k].$1 == 0) {
      out.add(nl[ni]);
      oi++;
      ni++;
      k++;
      continue;
    }
    final d0 = oi, n0 = ni;
    while (k < lops.length && lops[k].$1 != 0) {
      if (lops[k].$1 == 1) {
        oi++;
      } else {
        ni++;
      }
      k++;
    }
    final del = ol.sublist(d0, oi), ins = nl.sublist(n0, ni);
    final ob = ol.sublist(0, d0), oa = ol.sublist(oi);
    final nb = nl.sublist(0, n0), na = nl.sublist(ni);
    bool roundTrips(List<String> e) =>
        applyInlineMarksText(join([...nb, ...e, ...na]), accept: true) ==
            newValue &&
        applyInlineMarksText(join([...ob, ...e, ...oa]), accept: false) ==
            oldValue;
    List<String>? emitted;
    final inCode = [
      for (var q = d0; q < oi; q++) oc[q],
      for (var q = n0; q < ni; q++) nc[q],
    ].any((c) => c);
    if (!inCode) {
      final candidates = <List<String>>[];
      if (del.isNotEmpty && ins.isNotEmpty) {
        String? tokens({required bool splitPunct}) => _markTokens(
          join(del),
          join(ins),
          ob.isEmpty ? '' : '${join(ob)}\n',
          nb.isEmpty ? '' : '${join(nb)}\n',
          oa.isEmpty ? '' : '\n${join(oa)}',
          na.isEmpty ? '' : '\n${join(na)}',
          splitPunct: splitPunct,
        );
        // Whole words first, so every change they mark keeps its marks.
        final t = tokens(splitPunct: false) ?? tokens(splitPunct: true);
        if (t != null) candidates.add(t.split('\n'));
      }
      final dm = [for (final l in del) _lineMark(l, '--')];
      final im = [for (final l in ins) _lineMark(l, '++')];
      bool blank(String l) => l.trim().isEmpty;
      candidates
        ..add([...dm, ...im])
        ..add([...dm.where((l) => !blank(l)), ...im])
        ..add([...dm, ...im.where((l) => !blank(l))])
        ..add([...dm.where((l) => !blank(l)), ...im.where((l) => !blank(l))]);
      for (final e in candidates) {
        if (roundTrips(e)) {
          emitted = e;
          break;
        }
      }
    }
    if (emitted == null) {
      exact = false;
      out.addAll(ins);
    } else {
      out.addAll(emitted);
    }
  }
  final text = join(out);
  if (exact &&
      (applyInlineMarksText(text, accept: true) != newValue ||
          applyInlineMarksText(text, accept: false) != oldValue)) {
    return _whitespaceSideChange(oldValue, newValue) ??
        SpecMarkedChange(newValue, exact: false);
  }
  if (!exact) {
    return _whitespaceSideChange(oldValue, newValue) ??
        SpecMarkedChange(text, exact: false);
  }
  return SpecMarkedChange(text, exact: exact);
}

/// [markChangeText] for a stretch of a line: [o] → [n] between [before] and
/// [after]. The token marks are made against the line's text with the other
/// marks of [before] and [after] taken (the accepted side) or undone (the
/// rejected side); every candidate is then checked in the line as written.
/// Whole-line marks are never tried.
SpecMarkedChange _markStretch(String o, String n, String before, String after) {
  final wantNew = applyInlineMarksText('$before$n$after', accept: true);
  final wantOld = applyInlineMarksText('$before$o$after', accept: false);
  bool inLine(String m) =>
      applyInlineMarksText('$before$m$after', accept: true) == wantNew &&
      applyInlineMarksText('$before$m$after', accept: false) == wantOld;
  final bA = applyInlineMarksText(before, accept: true);
  final bR = applyInlineMarksText(before, accept: false);
  final aA = applyInlineMarksText(after, accept: true);
  final aR = applyInlineMarksText(after, accept: false);
  final inCode =
      _codeLines('$bR$o$aR'.split('\n')).any((c) => c) ||
      _codeLines('$bA$n$aA'.split('\n')).any((c) => c);
  if (!inCode) {
    for (final splitPunct in [false, true]) {
      final t = _markTokens(o, n, bR, bA, aR, aA, splitPunct: splitPunct);
      if (t != null && inLine(t)) return SpecMarkedChange(t, exact: true);
    }
    for (final m in _stretchMarks(o, n)) {
      if (inLine(m)) return SpecMarkedChange(m, exact: true);
    }
  }
  final fallback = _stretchMarks(o, n);
  return SpecMarkedChange(fallback.isEmpty ? n : fallback.first, exact: false);
}

/// The whole stretch [o] → [n] as one mark — a substitution, an insertion
/// or a deletion of its text without the white space at its ends — with
/// that white space outside the mark, taken from either side or left out.
/// The mark is written with its delimiters padded first, then tight
/// (`{~~. Next~> only~~}`): text that starts with closing punctuation, tight
/// against the mark, keeps the tidy rules' space before it out when the
/// mark in front of the stretch is undone.
List<String> _stretchMarks(String o, String n) {
  final ot = o.trim(), nt = n.trim();
  final List<String> marks;
  if (ot.isNotEmpty && nt.isNotEmpty) {
    marks = ['{~~ $ot ~> $nt ~~}', '{~~$ot~> $nt~~}'];
  } else if (nt.isNotEmpty) {
    marks = ['{++ $nt ++}', '{++$nt++}'];
  } else if (ot.isNotEmpty) {
    marks = ['{-- $ot --}', '{--$ot--}'];
  } else {
    return const [];
  }
  String lead(String s) => s.substring(0, s.length - s.trimLeft().length);
  String trail(String s) => s.substring(s.trimRight().length);
  final out = <String>[];
  for (final mark in marks) {
    for (final l in {lead(n), lead(o), ''}) {
      for (final t in {trail(n), trail(o), ''}) {
        final m = '$l$mark$t';
        if (!out.contains(m)) out.add(m);
      }
    }
  }
  return out;
}

/// The change from or to a value of white space alone: every line of the
/// other side marked whole, its white space outside the mark. Null when
/// neither side is white space alone, when both are, or when the marks do
/// not give the other side back.
///
/// A line holding nothing but a mark is a whole line (SOM §11.9.3): taking
/// the mark away removes the line with its spaces, so the white-space side
/// comes back empty. A value of white space alone reads as empty, so the
/// change is exact all the same.
SpecMarkedChange? _whitespaceSideChange(String oldValue, String newValue) {
  final oldBlank = oldValue.trim().isEmpty, newBlank = newValue.trim().isEmpty;
  if (oldBlank == newBlank) return null;
  final added = oldBlank;
  final side = added ? newValue : oldValue;
  final lines = side.split('\n');
  if (_codeLines(lines).any((c) => c)) return null;
  final d = added ? '++' : '--';
  final text = [
    for (final l in lines)
      if (l.trim().isEmpty)
        l
      else
        '${l.substring(0, l.length - l.trimLeft().length)}'
            '{$d ${l.trim()} $d}'
            '${l.substring(l.trimRight().length)}',
  ].join('\n');
  final kept = applyInlineMarksText(text, accept: added);
  final gone = applyInlineMarksText(text, accept: !added);
  if (kept != side || gone.trim().isNotEmpty) return null;
  return SpecMarkedChange(text, exact: true);
}

// ---------------------------------------------------------------------------
// Text-level building blocks of the merge (SOM §11.9.9). Internal: used by
// `spec_review_merge.dart` only and hidden from the package library.
// ---------------------------------------------------------------------------

/// One paragraph of a value as the merge sees it: text, or an annotation
/// block.
class ReviewPiece {
  /// The annotation kind of the block the paragraph opens with; null for a
  /// text paragraph.
  final SpecReviewAnnotationKind? kind;

  /// The paragraph's lines, verbatim.
  final String text;

  /// A comment's id (null without one), a conflict's id (null when
  /// malformed).
  final String? id;

  /// A comment's author, null without one.
  final String? author;

  /// A comment's text.
  final String commentText;

  /// A comment's change time (SOM §11.9.10), null without one.
  final String? changedAt;

  /// The ids of a question block's questions.
  final List<String> questionIds;

  /// Creates a piece.
  const ReviewPiece({
    required this.kind,
    required this.text,
    this.id,
    this.author,
    this.commentText = '',
    this.questionIds = const [],
    this.changedAt,
  });

  /// Whether the paragraph is text, not an annotation block.
  bool get isText => kind == null;
}

/// The paragraphs of [value] (SOM §11.9.1), each classified.
List<ReviewPiece> reviewPieces(String value) {
  if (value.isEmpty) return const [];
  final p = _parse(value);
  return [
    for (final (s, e) in _paragraphs(p.lines, p.code))
      _piece(p, p.blocks.where((x) => x.start == s).firstOrNull, s, e),
  ];
}

ReviewPiece _piece(_Parsed p, _Block? b, int s, int e) {
  final comment = b == null
      ? null
      : p.comments.where((c) => c.block == b).firstOrNull;
  return ReviewPiece(
    kind: b?.kind,
    text: p.lines.sublist(s, e + 1).join('\n'),
    id: comment?.id ?? (b == null ? null : p.conflicts[b]?.id),
    author: comment?.author,
    commentText: comment?.text ?? '',
    changedAt: comment?.changedAt,
    questionIds: [
      if (b != null)
        for (final q in p.questions[b] ?? const <_Question>[]) q.id,
    ],
  );
}

/// One inline mark of a value, with what its decisions leave.
class ReviewMark {
  /// Where the mark starts in the value.
  final int start;

  /// Where the mark ends, after its attribution token.
  final int end;

  /// Where the mark itself ends, before its attribution token.
  final int bodyEnd;

  /// Where its attribution token ends ([bodyEnd] without one); a release
  /// change mark's change-item token follows here (SOM §11.9.3).
  final int attributionEnd;

  /// Whether a change-item token follows: a release change mark.
  final bool releaseChange;

  /// A release change mark's change items; empty for a review mark.
  final List<String> changeItems;

  /// The mark's kind.
  final SpecMarkKind kind;

  /// The mark as written, its attribution token included.
  final String markup;

  /// Its token's authors.
  final List<String> authors;

  /// Its token's votes.
  final List<SpecMarkVote> votes;

  /// Its token's change time (SOM §11.9.10), or null.
  final String? changedAt;

  /// The text accepting it leaves.
  final String accepted;

  /// The text rejecting it leaves.
  final String rejected;

  /// Creates a mark.
  const ReviewMark({
    required this.start,
    required this.end,
    required this.bodyEnd,
    required this.kind,
    required this.markup,
    required this.authors,
    required this.votes,
    required this.accepted,
    required this.rejected,
    this.changedAt,
    int? attributionEnd,
    this.releaseChange = false,
    this.changeItems = const [],
  }) : attributionEnd = attributionEnd ?? end;

  /// Whether the mark carries an attribution token.
  bool get hasToken => attributionEnd > bodyEnd;
}

/// The inline marks of [value], in order (marks in code are not marks).
List<ReviewMark> reviewMarks(String value) => [
  for (final m in _parse(value).marks)
    ReviewMark(
      start: m.start,
      end: m.end,
      bodyEnd: m.bodyEnd,
      kind: m.kind,
      markup: value.substring(m.start, m.end),
      authors: m.authors,
      votes: m.votes,
      accepted: _markReplacement(m, true),
      rejected: _markReplacement(m, false),
      changedAt: m.changedAt,
      attributionEnd: m.attrEnd,
      releaseChange: m.release,
      changeItems: m.changeItems,
    ),
];

/// [value] with the marks [decisions] names (by index into [reviewMarks])
/// accepted (true) or rejected (false), by the whitespace rules of
/// SOM §11.9.3.
String decideReviewMarks(String value, Map<int, bool> decisions) {
  final marks = _parse(value).marks;
  var v = value;
  for (var k = marks.length - 1; k >= 0; k--) {
    final accept = decisions[k];
    if (accept == null) continue;
    v = _replaceMark(
      v,
      marks[k],
      _markReplacement(marks[k], accept),
      accept: accept,
    );
  }
  return v;
}

/// The attribution token for [authors], [votes] and [changedAt],
/// `{@agent +alice -bob 2026-11-07T14:05+01:00}` (SOM §11.9.8, §11.9.10);
/// empty when there is nothing to write.
String formatAttributionToken(
  List<String> authors,
  List<SpecMarkVote> votes, {
  String? changedAt,
}) {
  final parts = [
    if (authors.isNotEmpty) authors.join(','),
    for (final x in votes)
      '${x.vote == SpecVote.accept ? '+' : '-'}${x.member}',
    if (changedAt != null) changedAt,
  ];
  return parts.isEmpty ? '' : '{@${parts.join(' ')}}';
}

/// [value] with mark [m]'s token replaced by one for [authors] and [votes].
String withAttribution(
  String value,
  ReviewMark m,
  List<String> authors,
  List<SpecMarkVote> votes,
) =>
    value.substring(0, m.bodyEnd) +
    formatAttributionToken(authors, votes, changedAt: m.changedAt) +
    value.substring(m.attributionEnd);

/// The team answer of every question of [value], by id (the first, when an
/// id repeats).
Map<String, String> reviewTeamAnswers(String value) {
  final out = <String, String>{};
  final p = _parse(value);
  for (final b in p.blocks) {
    for (final q in p.questions[b] ?? const <_Question>[]) {
      out.putIfAbsent(q.id, () => q.answer);
    }
  }
  return out;
}

/// The time of every question's team answer in [value], by id (SOM
/// §11.9.10): the first question with that id; null for an answer written
/// without one.
Map<String, String?> reviewTeamAnswerTimes(String value) {
  final out = <String, String?>{};
  final p = _parse(value);
  for (final b in p.blocks) {
    for (final q in p.questions[b] ?? const <_Question>[]) {
      out.putIfAbsent(q.id, () => q.answerChangedAt);
    }
  }
  return out;
}

/// [value] with [member]'s individual answer to question [questionId] set,
/// as [SpecReviewAnnotations.setAnswer] with an `author` does; null when the
/// value holds no such question.
String? setIndividualAnswerText(
  String value,
  String questionId,
  String member,
  String answer, {
  String? changedAt,
}) {
  final p = _parse(value);
  for (final b in p.blocks) {
    for (final q in p.questions[b] ?? const <_Question>[]) {
      if (q.id == questionId) {
        return _setIndividualAnswer(value, q, member, answer, changedAt);
      }
    }
  }
  return null;
}

/// The lines of a conflict's text: the first after its prefix, the rest
/// indented under it.
List<String> _alternativeLines(String prefix, String text) {
  final t = text.split('\n');
  return [
    '> - $prefix ${t.first}'.trimRight(),
    for (final l in t.sublist(1)) '>   $l',
  ];
}

/// The lines of a conflict block (SOM §11.9.8): the header, the `(base)`
/// line, one lettered alternative per entry naming its members, and an empty
/// `**Decision:**`. A text's further lines are indented under it, so a reader
/// gets them back with their line breaks.
List<String> formatConflictBlock({
  required String id,
  required String topic,
  required String text,
  required String base,
  required List<SpecConflictAlternative> alternatives,
}) => [
  '> $_scales$_vs16 **$id$_emDashSep$topic:** $text'.trimRight(),
  ..._alternativeLines('(base)', base),
  for (final a in alternatives)
    ..._alternativeLines('(${a.letter}) **${a.members.join(', ')}:**', a.text),
  '>',
  '> $_decisionLabel',
];

/// Carries the edits [x] → [y] over to [b], a text equal to [x] except where
/// marks of [b] were decided in [x] (SOM §11.9.9, step 3): every edit lands
/// in [b] at the place [x] and [b] agree on. Null when an edit touches or
/// borders a place where they differ — the edit overlaps a decided mark. Both
/// diffs are the token diffs of [markChangeText].
String? transplantEdits(String x, String y, String b) {
  final xt = _tokens(x);
  final bt = _tokens(b);
  // Where each token of x is in b (-1: x and b differ there).
  final toB = List<int>.filled(xt.length, -1);
  var i = 0, j = 0;
  for (final (kind, _) in _diff(xt, bt)) {
    if (kind == 0) {
      toB[i++] = j++;
    } else if (kind == 1) {
      i++;
    } else {
      j++;
    }
  }
  // The edits x → y as (first x token, end x token, inserted text).
  final hunks = <(int, int, String)>[];
  i = 0;
  (int, int, String)? open;
  for (final (kind, t) in _diff(xt, _tokens(y))) {
    if (kind == 0) {
      if (open != null) hunks.add(open);
      open = null;
      i++;
      continue;
    }
    open ??= (i, i, '');
    if (kind == 1) {
      open = (open.$1, ++i, open.$3);
    } else {
      open = (open.$1, open.$2, open.$3 + t.text);
    }
  }
  if (open != null) hunks.add(open);
  final out = [for (final t in bt) t.text];
  for (var h = hunks.length - 1; h >= 0; h--) {
    final (x0, x1, ins) = hunks[h];
    final at = _landing(toB, x0, x1, bt.length);
    if (at == null) return null;
    out.replaceRange(at.$1, at.$2, [ins]);
  }
  return out.join();
}

/// The b-token range an x-token range [x0, x1) lands on, or null when it is
/// not one.
///
/// A replaced range lands where its tokens are in b, which must be contiguous
/// there; its neighbours are not consulted, because the token diff may align
/// a neighbouring space with another space of b (beside a decided mark)
/// without the range touching that mark. A pure insertion (`x0 == x1`) has no
/// tokens of its own, so both neighbours must sit next to each other in b.
(int, int)? _landing(List<int> toB, int x0, int x1, int bLength) {
  for (var k = x0; k < x1; k++) {
    if (toB[k] < 0 || (k > x0 && toB[k] != toB[k - 1] + 1)) return null;
  }
  if (x1 > x0) return (toB[x0], toB[x1 - 1] + 1);
  // The neighbours must sit next to the insertion point in b too.
  final left = x0 == 0 ? -1 : toB[x0 - 1];
  final right = x1 == toB.length ? bLength : toB[x1];
  if ((x0 > 0 && left < 0) || (x1 < toB.length && right < 0)) return null;
  if (left + 1 != right) return null;
  return (left + 1, left + 1);
}

// ---------------------------------------------------------------------------
// Release change marks written (SOM §11.9.3, *Release change marks*).
// ---------------------------------------------------------------------------

/// A value written as release change marks ([changeMarkText]).
class SpecChangeMarkedText {
  /// The value as written: the new text marked against the round original,
  /// every mark carrying its change-item token; the current value unchanged
  /// when nothing changed or the write was refused.
  final String text;

  /// Whether accepting the marks gives exactly the new text and rejecting
  /// them the round original ([markChangeText]'s `exact`).
  final bool exact;

  /// Whether [text] differs from the value before the write.
  final bool changed;

  /// The review mark (a proposal without a token) the write could not keep
  /// as a mark of its own, as written; null when the write went through.
  final String? refusedMark;

  /// Creates a result.
  const SpecChangeMarkedText(
    this.text, {
    required this.exact,
    required this.changed,
    this.refusedMark,
  });

  /// Whether the write was refused ([refusedMark]).
  bool get refused => refusedMark != null;

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'text': text,
    'exact': exact,
    'changed': changed,
    'refusedMark': refusedMark,
  };
}

/// The range a mark covers in the value with every mark rejected, counted in
/// non-whitespace characters: its start, and its end (equal for an
/// insertion or a comment, which reject to nothing).
List<(int, int)> _rejectedRanges(String value, List<_Mark> marks) {
  final out = <(int, int)>[];
  var n = 0;
  var pos = 0;
  for (final m in marks) {
    n += _nonSpaceCount(value.substring(pos, m.start));
    final ext = _nonSpaceCount(_markReplacement(m, false));
    out.add((n, n + ext));
    n += ext;
    pos = m.end;
  }
  return out;
}

/// Whether two ranges of [_rejectedRanges] overlap: they share a character,
/// or one is empty (an insertion) and lies within or at an edge of the
/// other.
bool _rangesOverlap((int, int) a, (int, int) b) {
  if (a.$1 == a.$2) return b.$1 <= a.$1 && a.$1 <= b.$2;
  if (b.$1 == b.$2) return a.$1 <= b.$1 && b.$1 <= a.$2;
  return a.$1 < b.$2 && b.$1 < a.$2;
}

/// Writes [text] into the value [current] of a release in work as release
/// change marks (SOM §11.9.3, *Release change marks*), the write path every
/// writer of a release goes through (`SpecChangeWriter`):
///
/// 1. **The writer's text.** [text] equal to [current] is no change. Any
///    other is read clean: its release change marks accepted, its review
///    marks rejected (a proposal is never the writer's). Equal to the value
///    as the release has it ([current] with its release change marks
///    accepted and its review marks rejected), it is no change either.
/// 2. **The round original** is [current] with every mark rejected; the
///    clean text is marked against it with [markChangeText], so a second
///    edit in the same round updates its marks and never nests one.
/// 3. **The tokens.** A mark equal to a release change mark of [current]
///    (kind, old and new text, and place) keeps that mark's attribution and
///    change-item tokens. Every other mark gets an attribution token for
///    [author] and [changedAt] (none when both are null) and a change-item
///    token naming the items of every release change mark of [current] it
///    overlaps, in their order, then [changeItems] — first-written order, no
///    item twice: two items changing one sentence make one mark naming both.
/// 4. **Review marks** of [current] (proposals and comments without a token)
///    stay separate marks where they are (`transplantEdits`); an edit that
///    touches or borders one is refused, naming it
///    ([SpecChangeMarkedText.refusedMark]), and nothing changes.
/// 5. **Lines it leaves alone.** A line of [current] (a fenced code block,
///    or lines a mark spans, count as one) whose text the new text still
///    holds is kept as written, its marks and their tokens with it; only the
///    runs of changed lines are marked again (steps 2–4). When the lines do
///    not give the new text and the round original back, the whole value is
///    marked again.
/// 6. **Marks it leaves alone on a changed line.** A release change mark
///    whose text in the release the new text keeps whole is held while its
///    run is marked again (one placeholder for its round-original and its
///    release text) and put back as written, its tokens with it; the write's
///    own change beside it becomes a mark of its own. When the marks put
///    back do not give the new text and the round original, the run is
///    marked as in steps 2–4.
///
/// With [canonical] (a Markdown value, SOM §11.3 *Markdown inside a value*)
/// the two are compared in their canonical form first: a text that differs
/// from the release's only by what [specNormalizeValueMarkdown] rewrites is
/// no change. Any other is marked as written; the writer that stores the
/// canonical form ([SpecEditor]) normalizes the text it passes.
SpecChangeMarkedText changeMarkText(
  String current,
  String text, {
  required List<String> changeItems,
  String? author,
  String? changedAt,
  bool canonical = false,
}) {
  if (text == current) {
    return SpecChangeMarkedText(current, exact: true, changed: false);
  }
  if (canonical) {
    final clean = specNormalizeValueMarkdown(
      _decideWhere(text, (m) => m.release),
    );
    final release = _decideWhere(current, (m) => m.release);
    if (clean == specNormalizeValueMarkdown(release)) {
      return SpecChangeMarkedText(current, exact: true, changed: false);
    }
  }
  final clean = _decideWhere(text, (m) => m.release);
  if (clean == _decideWhere(current, (m) => m.release)) {
    return SpecChangeMarkedText(current, exact: true, changed: false);
  }
  return _changeMarkByLine(current, clean, changeItems, author, changedAt) ??
      _changeMarkHolding(current, clean, changeItems, author, changedAt);
}

/// The units [changeMarkText] keeps or marks again: the lines of [value],
/// a line break inside one of [marks] (from to end) or inside a fenced code
/// block joining two lines into one unit.
List<String> _lineUnits(String value, List<(int, int)> marks) {
  final lines = value.split('\n');
  final code = _codeLines(lines);
  final units = <String>[];
  var pos = 0;
  for (var k = 0; k < lines.length; k++) {
    final joins =
        k > 0 &&
        ((code[k] && code[k - 1]) ||
            marks.any((m) => m.$1 < pos - 1 && pos - 1 < m.$2));
    if (joins) {
      units[units.length - 1] = '${units.last}\n${lines[k]}';
    } else {
      units.add(lines[k]);
    }
    pos += lines[k].length + 1;
  }
  return units;
}

/// [changeMarkText] line by line (its step 5): null when [current] is one
/// unit, or when its units marked one by one do not read back as [clean] and
/// the round original.
SpecChangeMarkedText? _changeMarkByLine(
  String current,
  String clean,
  List<String> changeItems,
  String? author,
  String? changedAt,
) {
  final units = _lineUnits(current, [
    for (final m in _parse(current).marks) (m.start, m.end),
  ]);
  if (units.length < 2) return null;
  // A unit's text in the release; a whole line that only a mark held is
  // gone from it (null).
  final cleans = [
    for (final u in units)
      () {
        final c = _decideWhere(u, (m) => m.release);
        return c.isEmpty && u.trim().isNotEmpty ? null : c;
      }(),
  ];
  final shown = [
    for (var k = 0; k < units.length; k++)
      if (cleans[k] != null) k,
  ];
  if ([for (final k in shown) cleans[k]].join('\n') !=
      _decideWhere(current, (m) => m.release)) {
    return null;
  }
  final target = _lineUnits(clean, const []);
  final ops = _diff(
    [for (final k in shown) _Tok(cleans[k]!, false)],
    [for (final t in target) _Tok(t, false)],
  );
  // The units kept (a unit index) and the runs marked again (the units of
  // current, the new lines), in order.
  final segments = <(List<int>, List<String>, bool)>[];
  void put(List<int> raw, List<String> neu, {required bool keep}) {
    if (segments.isNotEmpty && !segments.last.$3 && !keep) {
      segments.last.$1.addAll(raw);
      segments.last.$2.addAll(neu);
    } else {
      segments.add((raw, neu, keep));
    }
  }

  var next = 0; // the next unit of current not yet placed
  var s = 0, t = 0;
  for (final (kind, _) in ops) {
    if (kind == 2) {
      put([], [target[t++]], keep: false);
      continue;
    }
    final k = shown[s++];
    // A gone line before it stays with a change beside it, else as written.
    final gone = [for (var q = next; q < k; q++) q];
    next = k + 1;
    if (kind == 0) {
      if (gone.isNotEmpty) {
        put(gone, [], keep: segments.isNotEmpty && segments.last.$3);
      }
      put([k], [], keep: true);
      t++;
    } else {
      put([...gone, k], [], keep: false);
    }
  }
  if (next < units.length) {
    put(
      [for (var q = next; q < units.length; q++) q],
      [],
      keep: segments.isNotEmpty && segments.last.$3,
    );
  }
  if (!segments.any((g) => !g.$3)) return null;
  final out = <String>[];
  var exact = true;
  for (final (raw, neu, keep) in segments) {
    final run = [for (final k in raw) units[k]].join('\n');
    if (keep) {
      out.add(run);
      continue;
    }
    final r = _changeMarkHolding(
      run,
      neu.join('\n'),
      changeItems,
      author,
      changedAt,
    );
    if (r.refused) {
      return SpecChangeMarkedText(
        current,
        exact: r.exact,
        changed: false,
        refusedMark: r.refusedMark,
      );
    }
    exact = exact && r.exact;
    // A run whose lines are all gone, marked to nothing, leaves no line.
    if (r.text.isEmpty && neu.isEmpty) continue;
    out.add(r.text);
  }
  final text = out.join('\n');
  if (_decideWhere(text, (m) => m.release) != clean ||
      applyInlineMarksText(text, accept: false) !=
          applyInlineMarksText(current, accept: false)) {
    return null;
  }
  return SpecChangeMarkedText(text, exact: exact, changed: text != current);
}

/// [_changeMarkValue] with the release change marks the edit leaves alone
/// held: each release change mark of [current] whose text in the release the
/// edit keeps whole and in one piece stands for one placeholder on both
/// sides — its round-original text and its release text — while the rest is
/// marked again, and is put back as written, its tokens with it (SOM
/// §11.9.3, *What a write leaves alone*). Falls back to [_changeMarkValue]
/// when nothing can be held, or when the marks put back do not give the new
/// text and the round original.
SpecChangeMarkedText _changeMarkHolding(
  String current,
  String clean,
  List<String> changeItems,
  String? author,
  String? changedAt,
) {
  final held = _heldReleaseMarks(current, clean);
  if (held != null) {
    final (cur, cln, markups) = held;
    final r = _changeMarkValue(cur, cln, changeItems, author, changedAt);
    if (!r.refused) {
      var text = r.text;
      var whole = true;
      for (var i = 0; i < markups.length; i++) {
        final p = _holdToken(i);
        if (p.allMatches(text).length != 1) {
          whole = false;
          break;
        }
        text = text.replaceFirst(p, markups[i]);
      }
      final marks = _parse(text).marks;
      if (whole &&
          markups.every(
            (u) => marks.any((m) => text.substring(m.start, m.end) == u),
          ) &&
          _decideWhere(text, (m) => m.release) == clean &&
          applyInlineMarksText(text, accept: false) ==
              applyInlineMarksText(current, accept: false)) {
        return SpecChangeMarkedText(
          text,
          exact: r.exact,
          changed: text != current,
        );
      }
    }
  }
  return _changeMarkValue(current, clean, changeItems, author, changedAt);
}

/// The placeholder a held release change mark [i] stands for: a word of
/// private-use characters no value holds, which the token diff keeps or
/// marks whole like any word.
String _holdToken(int i) => '\uE000$i\uE001';

/// [current] and [clean] with the release change marks the edit leaves
/// alone replaced by their placeholders, and those marks as written (their
/// tokens with them), in order; null when there is none. A mark carrying a
/// change comment is not held (the comment travels with its change).
(String, String, List<String>)? _heldReleaseMarks(
  String current,
  String clean,
) {
  final c = _parse(current);
  if (current.contains('\uE000') || clean.contains('\uE000')) return null;
  bool commented(int k) =>
      c.marks.any((m) => m.quote != null && m.changeIndex == k);
  final candidates = [
    for (var k = 0; k < c.marks.length; k++)
      if (c.marks[k].release && !commented(k)) k,
  ];
  if (candidates.isEmpty) return null;
  // [current] with the marks [ks] standing for their placeholders, in order.
  String withHolds(List<int> ks) {
    var out = current;
    for (var i = ks.length - 1; i >= 0; i--) {
      final m = c.marks[ks[i]];
      out =
          '${out.substring(0, m.start)}${_holdToken(i)}'
          '${out.substring(m.end)}';
    }
    return out;
  }

  // The span each mark's text takes in the release text: what stands
  // between the text before and after its placeholder, the mark held alone
  // (taking a mark may move a space beside it).
  final release = _decideWhere(current, (m) => m.release);
  final spans = <(int, int)?>[];
  for (final k in candidates) {
    final one = _decideWhere(withHolds([k]), (m) => m.release);
    final p = _holdToken(0);
    final at = one.indexOf(p);
    final before = one.substring(0, at);
    final after = one.substring(at + p.length);
    final fits =
        at >= 0 &&
        before.length + after.length <= release.length &&
        release.startsWith(before) &&
        release.endsWith(after);
    spans.add(fits ? (before.length, release.length - after.length) : null);
  }
  // Where each span stands in the new text: every character kept, and
  // nothing inserted between them.
  final at = _keptCharacters(release, clean);
  final kept = <int>[];
  final cleanSpans = <(int, int)>[];
  for (var i = 0; i < candidates.length; i++) {
    final span = spans[i];
    if (span == null) continue;
    final (from, to) = span;
    if (from == to) continue;
    final first = at[from];
    var whole = first >= 0;
    for (var q = from; whole && q < to; q++) {
      whole = at[q] == first + (q - from);
    }
    if (!whole) continue;
    kept.add(candidates[i]);
    cleanSpans.add((first, first + (to - from)));
  }
  if (kept.isEmpty) return null;
  var cln = clean;
  for (var i = kept.length - 1; i >= 0; i--) {
    final (from, to) = cleanSpans[i];
    cln = '${cln.substring(0, from)}${_holdToken(i)}${cln.substring(to)}';
  }
  return (
    withHolds(kept),
    cln,
    [for (final k in kept) current.substring(c.marks[k].start, c.marks[k].end)],
  );
}

/// For each character of [a], its index in [b] when the character diff
/// keeps it, else -1 (the shared start and end matched first).
List<int> _keptCharacters(String a, String b) {
  final out = List<int>.filled(a.length, -1);
  var head = 0;
  while (head < a.length && head < b.length && a[head] == b[head]) {
    out[head] = head;
    head++;
  }
  var tail = 0;
  while (tail < a.length - head &&
      tail < b.length - head &&
      a[a.length - 1 - tail] == b[b.length - 1 - tail]) {
    out[a.length - 1 - tail] = b.length - 1 - tail;
    tail++;
  }
  final am = a.substring(head, a.length - tail);
  final bm = b.substring(head, b.length - tail);
  final ops = _diff(
    [for (final ch in am.split('')) _Tok(ch, false)],
    [for (final ch in bm.split('')) _Tok(ch, false)],
  );
  var i = head, j = head;
  for (final (kind, _) in ops) {
    if (kind == 0) {
      out[i++] = j++;
    } else if (kind == 1) {
      i++;
    } else {
      j++;
    }
  }
  return out;
}

/// [changeMarkText] for the whole value (its steps 2–4), [clean] the
/// writer's text read clean.
SpecChangeMarkedText _changeMarkValue(
  String current,
  String clean,
  List<String> changeItems,
  String? author,
  String? changedAt,
) {
  final c = _parse(current);
  // A change comment attached to a release change mark travels with it.
  bool travels(_Mark m) =>
      m.quote != null &&
      m.changeIndex != null &&
      c.marks[m.changeIndex!].release;
  final reviewMarks = [
    for (final m in c.marks)
      if (!m.release && !travels(m)) m,
  ];
  // The round original, without the proposals and with them.
  var withProposals = current;
  for (final m in c.marks.reversed) {
    if (m.release) {
      withProposals = _replaceMark(
        withProposals,
        m,
        _markReplacement(m, false),
        accept: false,
      );
    } else if (travels(m)) {
      withProposals = _replaceMark(withProposals, m, '');
    }
  }
  final original = applyInlineMarksText(withProposals, accept: false);
  final marked = markChangeText(original, clean);
  // Each mark's tokens.
  final released = [
    for (final m in c.marks)
      if (m.release) m,
  ];
  final oldRanges = _rejectedRanges(current, c.marks);
  final releasedRanges = [
    for (var k = 0; k < c.marks.length; k++)
      if (c.marks[k].release) oldRanges[k],
  ];
  final newMarks = _parse(marked.text).marks;
  final newRanges = _rejectedRanges(marked.text, newMarks);
  final used = List<bool>.filled(released.length, false);
  // Which new mark each release change mark went to: the one keeping it,
  // else the first overlapping it; -1 when its change is undone.
  final wentTo = List<int>.filled(released.length, -1);
  final fresh = formatAttributionToken(
    [if (author != null) author],
    const [],
    changedAt: changedAt,
  );
  final inserts = <(int, String)>[];
  for (var j = 0; j < newMarks.length; j++) {
    final m = newMarks[j];
    if (!_isChangeMark(m.kind)) continue;
    String? token;
    for (var i = 0; i < released.length; i++) {
      final r = released[i];
      if (used[i] ||
          r.kind != m.kind ||
          releasedRanges[i].$1 != newRanges[j].$1 ||
          _markReplacement(r, false) != _markReplacement(m, false) ||
          _markReplacement(r, true) != _markReplacement(m, true)) {
        continue;
      }
      used[i] = true;
      wentTo[i] = j;
      token = current.substring(r.bodyEnd, r.end);
      break;
    }
    if (token == null) {
      final items = <String>[];
      for (var i = 0; i < released.length; i++) {
        if (!_rangesOverlap(releasedRanges[i], newRanges[j])) continue;
        if (wentTo[i] < 0) wentTo[i] = j;
        for (final item in released[i].changeItems) {
          if (!items.contains(item)) items.add(item);
        }
      }
      for (final item in changeItems) {
        if (!items.contains(item)) items.add(item);
      }
      token = '$fresh${formatChangeToken(items)}';
    }
    inserts.add((m.bodyEnd, token));
  }
  // The change comments of the release change marks, after the mark their
  // change went to (attached again when it kept it), else where their
  // change stood (SOM §11.9.3: a comment on a change marked again detaches
  // and keeps its quote).
  final comments = <(int, String)>[];
  for (var k = 0; k < c.marks.length; k++) {
    final m = c.marks[k];
    if (!travels(m)) continue;
    final i = released.indexWhere((r) => identical(r, c.marks[m.changeIndex!]));
    final markup = current.substring(m.start, m.end);
    final j = wentTo[i];
    comments.add((
      j >= 0
          ? newMarks[j].bodyEnd
          : _placeAfter(marked.text, newMarks, releasedRanges[i].$2),
      markup,
    ));
  }
  final all = [
    for (final (at, token) in inserts) (at, 0, token),
    for (var k = 0; k < comments.length; k++)
      (comments[k].$1, 1 + k, comments[k].$2),
  ]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  var out = marked.text;
  for (final (at, _, token) in all.reversed) {
    out = '${out.substring(0, at)}$token${out.substring(at)}';
  }
  // The proposals put back where they stood.
  if (reviewMarks.isNotEmpty) {
    final kept = transplantEdits(original, out, withProposals);
    if (kept == null) {
      // Name the first proposal the edits cannot keep.
      for (final r in reviewMarks) {
        final alone = _decideWhere(
          current,
          (m) => m.release ? false : (m.start == r.start ? null : false),
        );
        if (transplantEdits(original, out, alone) == null) {
          return SpecChangeMarkedText(
            current,
            exact: marked.exact,
            changed: false,
            refusedMark: current.substring(r.start, r.end),
          );
        }
      }
      return SpecChangeMarkedText(
        current,
        exact: marked.exact,
        changed: false,
        refusedMark: current.substring(
          reviewMarks.first.start,
          reviewMarks.first.end,
        ),
      );
    }
    out = kept;
  }
  return SpecChangeMarkedText(
    out,
    exact: marked.exact,
    changed: out != current,
  );
}
