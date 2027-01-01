'use strict';

/**
 * Review annotations in content values (SOM §11.9): comment blocks, question
 * blocks and CriticMarkup inline marks — a port of
 * `tom_som_dart_runtime/lib/src/spec_review_annotations.dart`.
 *
 * An annotation is text inside a content value or a form-field value. This
 * module reads it out of that text and edits it in place, and every edit is
 * byte-stable outside the annotation it touches. The notation itself is
 * `som_multiplatform_spec_model.md` §11.9.
 *
 * Positions are **0-based line numbers within the value**, never character
 * offsets: the nine runtimes count characters in different units, and a line
 * number is the same in all of them.
 */

const { K_CHANGE_ITEM_PATTERN } = require('./release/spec_change_items');
const { SpecEmbeddedException } = require('./spec_embedded');

/** The validation codes, read lazily: spec_validator requires this module. */
function _validationCodes() {
  return require('./spec_validator').SpecValidationCode;
}

/**
 * The kinds of annotation (SOM §11.9): the three of §11.9.1–11.9.3 and the
 * conflict block a team review adds (§11.9.8).
 */
const SpecReviewAnnotationKind = Object.freeze({
  /** A reviewer's comment block, `> ⬆️ **C-12** (Alexis): …`. */
  COMMENT: 'comment',
  /** One question of a question block, `> **❓ BQ-81 — topic:** …`. */
  QUESTION: 'question',
  /** A CriticMarkup inline mark. */
  MARK: 'mark',
  /** A conflict block, `> ⚖️ **X-3 — Conflicting changes:** …` (SOM §11.9.8). */
  CONFLICT: 'conflict',
});

/** The five CriticMarkup inline marks (SOM §11.9.3). */
const SpecMarkKind = Object.freeze({
  /** `{>> comment <<}`. */
  COMMENT: 'comment',
  /** `{== text ==}`, optionally followed by `{>> comment <<}`. */
  HIGHLIGHT: 'highlight',
  /** `{++ added ++}`. */
  INSERTION: 'insertion',
  /** `{-- removed --}`. */
  DELETION: 'deletion',
  /** `{~~ old ~> new ~~}`. */
  SUBSTITUTION: 'substitution',
});

/**
 * One paragraph of a value (SOM §11.9.1, "Paragraphs"): a run of non-blank
 * lines, where a blank line inside fenced code does not end the run. Its
 * `index` is what `afterParagraph` of the inserts takes.
 */
class SpecParagraph {
  /**
   * @param {{index: number, startLine: number, endLine: number, text: string,
   *   annotation?: string|null}} options
   */
  constructor({ index, startLine, endLine, text, annotation = null }) {
    /** The 0-based position among the value's paragraphs. */
    this.index = index;
    /** The 0-based first line within the value. */
    this.startLine = startLine;
    /** The 0-based last line within the value (inclusive). */
    this.endLine = endLine;
    /** The paragraph's lines, verbatim, joined with `\n`. */
    this.text = text;
    /**
     * `comment`, `question` or `conflict` when the paragraph opens with an
     * annotation block of that kind, else null.
     */
    this.annotation = annotation;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      index: this.index,
      startLine: this.startLine,
      endLine: this.endLine,
      text: this.text,
      annotation: this.annotation,
    };
  }
}

/**
 * One option of a question (SOM §11.9.2): `- (a) text`, or `- **(b)** text`
 * for the recommended one.
 */
class SpecQuestionOption {
  /**
   * @param {string} letter
   * @param {string} text
   * @param {{bold?: boolean}} [options]
   */
  constructor(letter, text, { bold = false } = {}) {
    /** The lowercase letter. */
    this.letter = letter;
    /** The option's text, its continuation lines joined with one space. */
    this.text = text;
    /** Whether the option is written bold — the recommended one. */
    this.bold = bold;
  }

  /** The canonical JSON form. */
  toJson() {
    return { letter: this.letter, text: this.text, bold: this.bold };
  }
}

/*
 * The JSON options of the listing classes: `{team: true}` gives the extended
 * form `team_annotation_cases.json` pins (SOM §11.9.8): marks with `authors`
 * and `votes`, questions with `unresolved` and `answers`, the counts with the
 * team counts, a removal report with its `conflicts`. Without it the form is
 * the one of §11.9.1–11.9.7, which the older case files pin.
 */

/** One reviewer's vote on a mark someone else proposed (SOM §11.9.8). */
class SpecMarkVote {
  /**
   * @param {string} member
   * @param {'accept'|'reject'} vote
   */
  constructor(member, vote) {
    /** The voter's member id. */
    this.member = member;
    /** `accept` (`+id`) or `reject` (`-id`). */
    this.vote = vote;
  }

  /** The canonical JSON form. */
  toJson() {
    return { member: this.member, vote: this.vote };
  }
}

/** One line of individual answers, `**Answer (alice, bob):** (a)` (SOM §11.9.8). */
class SpecIndividualAnswer {
  /**
   * @param {string[]} members
   * @param {string} answer
   * @param {string|null} [changedAt]
   */
  constructor(members, answer, changedAt = null) {
    /** The members who gave this answer, in the order written. */
    this.members = members;
    /** The answer, trimmed. */
    this.answer = answer;
    /** The letter the answer starts with (`(a)` or `**(a)**`), or null. */
    this.answerLetter = _leadingLetter(answer);
    /** When the answer was last written (SOM §11.9.10), or null. */
    this.changedAt = changedAt;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      members: this.members,
      answer: this.answer,
      answerLetter: this.answerLetter,
      ...(this.changedAt !== null ? { changedAt: this.changedAt } : {}),
    };
  }
}

/** One lettered alternative of a conflict block, `- (a) **alice:** text`. */
class SpecConflictAlternative {
  /**
   * @param {string} letter
   * @param {string[]} members
   * @param {string} text
   */
  constructor(letter, members, text) {
    /** The lowercase letter. */
    this.letter = letter;
    /** The members who made this change. */
    this.members = members;
    /** The alternative's text; its continuation lines kept as lines. */
    this.text = text;
  }

  /** The canonical JSON form. */
  toJson() {
    return { letter: this.letter, members: this.members, text: this.text };
  }
}

/** One annotation, located by the value that holds it. */
class SpecReviewAnnotation {
  /**
   * @param {{kind: string, path: string, field?: string|null, line: number,
   *   id?: string|null, qualifiedId?: string|null, author?: string|null,
   *   text?: string, context?: string, topic?: string|null, starred?: boolean,
   *   combined?: boolean, answer?: string, options?: SpecQuestionOption[],
   *   recommended?: string|null, markKind?: string|null,
   *   newText?: string|null, comment?: string|null, authors?: string[],
   *   votes?: SpecMarkVote[], answers?: SpecIndividualAnswer[], base?: string,
   *   alternatives?: SpecConflictAlternative[], changedAt?: string|null,
   *   answerChangedAt?: string|null, releaseChange?: boolean,
   *   changeItems?: string[]}} options
   */
  constructor({
    kind,
    path,
    field = null,
    line,
    id = null,
    qualifiedId = null,
    author = null,
    text = '',
    context = '',
    topic = null,
    starred = false,
    combined = false,
    answer = '',
    options = [],
    recommended = null,
    markKind = null,
    newText = null,
    comment = null,
    authors = [],
    votes = [],
    answers = [],
    base = '',
    alternatives = [],
    changedAt = null,
    answerChangedAt = null,
    releaseChange = false,
    changeItems = [],
  }) {
    /** The kind (a {@link SpecReviewAnnotationKind} value). */
    this.kind = kind;
    /** The document path of the value: a content path, or a form path when `field` is set. */
    this.path = path;
    /** The form field whose value holds the annotation; null for content. */
    this.field = field;
    /** The 0-based line within the value where the annotation starts (a question: its header line). */
    this.line = line;
    /** The comment id (`C-12`) or question id (`BQ-81`); null for a comment without an id and for a mark. */
    this.id = id;
    /** A comment's id with the document qualifier in front (`SBP C-12`). */
    this.qualifiedId = qualifiedId;
    /** A comment's author; null when none is written. */
    this.author = author;
    /** A comment's, question's or mark's text. */
    this.text = text;
    /** A comment's context: the paragraph before the block, verbatim. */
    this.context = context;
    /** A question's topic (in a combined block: the field it asks about). */
    this.topic = topic;
    /** Whether a question carries `★` before its topic. */
    this.starred = starred;
    /** Whether a question is part of a combined block. */
    this.combined = combined;
    /** A question's answer, trimmed; empty when open. */
    this.answer = answer;
    /** A question's options, in order (empty when it states none). */
    this.options = options;
    /**
     * A question's recommended letter: the bold option, else the option that
     * says "recommended", else the letter of a `*Recommendation:*` line.
     */
    this.recommended = recommended;
    /** A mark's kind (a {@link SpecMarkKind} value). */
    this.markKind = markKind;
    /** A substitution's new text. */
    this.newText = newText;
    /** The comment of a comment mark, or of a highlight followed by one. */
    this.comment = comment;
    /** A mark's authors from its attribution token; empty without one. */
    this.authors = authors;
    /** A mark's votes from its attribution token; empty without one. */
    this.votes = votes;
    /** A question's individual answers, in the order written. */
    this.answers = answers;
    /** A conflict's `(base)` text. */
    this.base = base;
    /** A conflict's lettered alternatives. */
    this.alternatives = alternatives;
    /**
     * When a comment, mark or question was last changed (SOM §11.9.10), or
     * null. A question's is the time in its header.
     */
    this.changedAt = changedAt;
    /**
     * When a question's team answer was last changed (SOM §11.9.10): the time
     * in `**Answer (<time>):**`, or null.
     */
    this.answerChangedAt = answerChangedAt;
    /**
     * Whether a mark is a release change mark (SOM §11.9.3): an insert,
     * delete or substitute mark followed by a change-item token.
     */
    this.releaseChange = releaseChange;
    /** A release change mark's change items, as its token names them. */
    this.changeItems = changeItems;
  }

  /**
   * Whether a question is still open (no team answer written), or a conflict
   * (no decision written). For a conflict, `answer` holds the decision.
   */
  get open() {
    return (
      (this.kind === SpecReviewAnnotationKind.QUESTION ||
        this.kind === SpecReviewAnnotationKind.CONFLICT) &&
      this.answer.length === 0
    );
  }

  /**
   * Whether a question's team answer or a conflict's decision begins with
   * `open:` — answered for a gate, but handed back (SOM §11.9.8).
   */
  get unresolved() {
    return _isUnresolved(this.answer);
  }

  /**
   * The letter a question's team answer starts with (`(b)` or `**(b)**`), or
   * null; null too for an unresolved answer.
   */
  get answerLetter() {
    return this.kind === SpecReviewAnnotationKind.QUESTION && !this.unresolved
      ? _leadingLetter(this.answer)
      : null;
  }

  /** A conflict's decision letter: `a`…, `base`, or null for rewritten text or none. */
  get decisionLetter() {
    return this.kind === SpecReviewAnnotationKind.CONFLICT ? _decisionLetter(this.answer) : null;
  }

  /**
   * The canonical JSON form the conformance corpus pins; `{team: true}` adds
   * the members of SOM §11.9.8.
   */
  toJson({ team = false } = {}) {
    switch (this.kind) {
      case SpecReviewAnnotationKind.COMMENT:
        return {
          kind: 'comment',
          path: this.path,
          field: this.field,
          line: this.line,
          id: this.id,
          qualifiedId: this.qualifiedId,
          author: this.author,
          text: this.text,
          context: this.context,
          ...(this.changedAt !== null ? { changedAt: this.changedAt } : {}),
        };
      case SpecReviewAnnotationKind.QUESTION:
        return {
          kind: 'question',
          path: this.path,
          field: this.field,
          line: this.line,
          id: this.id,
          topic: this.topic,
          starred: this.starred,
          combined: this.combined,
          text: this.text,
          answer: this.answer,
          open: this.open,
          ...(team ? { unresolved: this.unresolved } : {}),
          options: this.options.map((o) => o.toJson()),
          recommended: this.recommended,
          answerLetter: this.answerLetter,
          ...(team ? { answers: this.answers.map((a) => a.toJson()) } : {}),
          ...(this.changedAt !== null ? { changedAt: this.changedAt } : {}),
          ...(this.answerChangedAt !== null ? { answerChangedAt: this.answerChangedAt } : {}),
        };
      case SpecReviewAnnotationKind.CONFLICT:
        return {
          kind: 'conflict',
          path: this.path,
          field: this.field,
          line: this.line,
          id: this.id,
          qualifiedId: this.qualifiedId,
          topic: this.topic,
          text: this.text,
          base: this.base,
          alternatives: this.alternatives.map((a) => a.toJson()),
          decision: this.answer,
          decisionLetter: this.decisionLetter,
          open: this.open,
          unresolved: this.unresolved,
        };
      default:
        return {
          kind: this.releaseChange ? 'change' : 'mark',
          path: this.path,
          field: this.field,
          line: this.line,
          markKind: this.markKind,
          text: this.text,
          newText: this.newText,
          comment: this.comment,
          ...(this.releaseChange ? { changeItems: this.changeItems } : {}),
          ...(this.changedAt !== null ? { changedAt: this.changedAt } : {}),
          ...(team ? { authors: this.authors, votes: this.votes.map((v) => v.toJson()) } : {}),
        };
    }
  }
}

/** The counts a report needs (SOM §11.9). */
class SpecReviewAnnotationCounts {
  constructor({
    questions = 0,
    openQuestions = 0,
    answeredQuestions = 0,
    comments = 0,
    marks = 0,
    unresolvedQuestions = 0,
    conflicts = 0,
    openConflicts = 0,
  } = {}) {
    this.questions = questions;
    this.openQuestions = openQuestions;
    this.answeredQuestions = answeredQuestions;
    this.comments = comments;
    this.marks = marks;
    /** Questions whose team answer begins `open:` (also counted as answered). */
    this.unresolvedQuestions = unresolvedQuestions;
    /** Conflict blocks. */
    this.conflicts = conflicts;
    /** Conflict blocks without a decision. */
    this.openConflicts = openConflicts;
  }

  /** The canonical JSON form; `{team: true}` adds the team counts (SOM §11.9.8). */
  toJson({ team = false } = {}) {
    const out = {
      questions: this.questions,
      openQuestions: this.openQuestions,
      answeredQuestions: this.answeredQuestions,
      comments: this.comments,
      marks: this.marks,
    };
    if (team) {
      out.unresolvedQuestions = this.unresolvedQuestions;
      out.conflicts = this.conflicts;
      out.openConflicts = this.openConflicts;
    }
    return out;
  }
}

/** A question to insert (SOM §11.9.2). */
class SpecQuestionDraft {
  /**
   * @param {{id: string, topic: string, text: string, options?: string[],
   *   recommendation?: string, assumption?: string, starred?: boolean,
   *   recommended?: string|null}} options
   */
  constructor({
    id,
    topic,
    text,
    options = [],
    recommendation = '',
    assumption = '',
    starred = false,
    recommended = null,
  }) {
    /** The question id (`BQ-90`). */
    this.id = id;
    /** The topic. */
    this.topic = topic;
    /** The question text; may span lines. */
    this.text = text;
    /** Option lines, written as `- <option>`. */
    this.options = options;
    /** The recommendation, or empty. */
    this.recommendation = recommendation;
    /** The working assumption, or empty. */
    this.assumption = assumption;
    /** Whether the question carries `★`. */
    this.starred = starred;
    /** The recommended option's letter; that option is written bold. */
    this.recommended = recommended;
  }

  /** Reads a draft from its corpus JSON form. */
  static fromJson(j) {
    return new SpecQuestionDraft({
      id: j.id,
      topic: j.topic,
      text: j.text,
      options: (j.options || []).map((o) => `${o}`),
      recommendation: j.recommendation ?? '',
      assumption: j.assumption ?? '',
      starred: j.starred ?? false,
      recommended: j.recommended ?? null,
    });
  }
}

/** What to do with one inline mark (SOM §11.9.3). */
const SpecMarkDecision = Object.freeze({
  /** Take the change: an insertion's text, nothing for a deletion, a substitution's new text. */
  ACCEPT: 'accept',
  /** Undo the change: nothing for an insertion, a deletion's text, a substitution's old text. */
  REJECT: 'reject',
  /** Keep the mark as written. */
  LEAVE: 'leave',
});

/** One inline mark as `listMarks` reports it. */
class SpecMarkEntry {
  /**
   * @param {{id: string, path: string, field?: string|null, line: number,
   *   markKind: string, oldText: string, newText: string,
   *   comment?: string|null, markup: string, context: string,
   *   authors?: string[], votes?: SpecMarkVote[],
   *   quotedChange?: Object|null, commentId?: string|null,
   *   changeId?: string|null, changedAt?: string|null,
   *   releaseChange?: boolean, changeItems?: string[]}} options
   */
  constructor({
    id,
    path,
    field = null,
    line,
    markKind,
    oldText,
    newText,
    comment = null,
    markup,
    context,
    authors = [],
    votes = [],
    quotedChange = null,
    commentId = null,
    changeId = null,
    changedAt = null,
    releaseChange = false,
    changeItems = [],
  }) {
    /** `M-<n>`: the mark's 1-based position among all marks of the document. */
    this.id = id;
    /** The value's path. */
    this.path = path;
    /** The form field, or null for content. */
    this.field = field;
    /** The 0-based line within the value where the mark opens. */
    this.line = line;
    /** The mark's kind (a {@link SpecMarkKind} value). */
    this.markKind = markKind;
    /** The text after rejecting the mark. */
    this.oldText = oldText;
    /** The text after accepting the mark. */
    this.newText = newText;
    /** A comment mark's or a commented highlight's comment. */
    this.comment = comment;
    /** The mark as written. */
    this.markup = markup;
    /** The paragraph holding the mark, verbatim — for display. */
    this.context = context;
    /** The authors its attribution token names (SOM §11.9.8); empty without one. */
    this.authors = authors;
    /** The votes its attribution token records; empty without one. */
    this.votes = votes;
    /**
     * A change comment's quote (SOM §11.9.3): `kind`, `oldText`, `newText`
     * and `outcome`; null for any other mark. Its `comment` is the text after
     * the quote.
     */
    this.quotedChange = quotedChange;
    /** A change's attached comment, by id; null without one. */
    this.commentId = commentId;
    /** The change an attached change comment is about, by id; null otherwise. */
    this.changeId = changeId;
    /** When the mark was last changed (SOM §11.9.10), or null. */
    this.changedAt = changedAt;
    /**
     * Whether the mark is a release change mark (SOM §11.9.3): never decided
     * in a review.
     */
    this.releaseChange = releaseChange;
    /** A release change mark's change items, as its token names them. */
    this.changeItems = changeItems;
  }

  /**
   * The canonical JSON form the conformance corpus pins; `{team: true}` adds
   * authors and votes. `quotedChange`, `commentId` and `changeId` appear only
   * on the marks they describe.
   */
  toJson({ team = false } = {}) {
    const out = {
      id: this.id,
      path: this.path,
      field: this.field,
      line: this.line,
      markKind: this.markKind,
      oldText: this.oldText,
      newText: this.newText,
      comment: this.comment,
      markup: this.markup,
      context: this.context,
    };
    if (this.releaseChange) {
      out.kind = 'change';
      out.changeItems = this.changeItems;
    }
    if (this.quotedChange !== null) out.quotedChange = this.quotedChange;
    if (this.commentId !== null) out.commentId = this.commentId;
    if (this.changeId !== null) out.changeId = this.changeId;
    if (this.changedAt !== null) out.changedAt = this.changedAt;
    if (team) {
      out.authors = this.authors;
      out.votes = this.votes.map((v) => v.toJson());
    }
    return out;
  }
}

/** What was done to one mark. */
class SpecMarkOutcome {
  /**
   * @param {{id: string, path: string, field?: string|null, line: number,
   *   markKind: string, decision: string, markup: string, result: string}} options
   */
  constructor({ id, path, field = null, line, markKind, decision, markup, result }) {
    /** The mark's id at the revision the operation ran on. */
    this.id = id;
    /** The value's path. */
    this.path = path;
    /** The form field, or null for content. */
    this.field = field;
    /** The 0-based line within the value where the mark opened. */
    this.line = line;
    /** The mark's kind. */
    this.markKind = markKind;
    /** Accepted or rejected (a {@link SpecMarkDecision} value). */
    this.decision = decision;
    /** The mark as written. */
    this.markup = markup;
    /** The text that replaced it. */
    this.result = result;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      id: this.id,
      path: this.path,
      field: this.field,
      line: this.line,
      markKind: this.markKind,
      decision: this.decision,
      markup: this.markup,
      result: this.result,
    };
  }
}

/** A mark the scanner could not read; it is left as written. */
class SpecMarkIssue {
  /** @param {{path: string, field?: string|null, line: number, issue: string}} options */
  constructor({ path, field = null, line, issue }) {
    /** The value's path. */
    this.path = path;
    /** The form field, or null for content. */
    this.field = field;
    /** The 0-based line within the value. */
    this.line = line;
    /** `unclosed`, `nested` or `noArrow`. */
    this.issue = issue;
  }

  /** The canonical JSON form. */
  toJson() {
    return { path: this.path, field: this.field, line: this.line, issue: this.issue };
  }
}

/** What `removeAllAnnotations` did with one conflict block (SOM §11.9.8). */
class SpecConflictOutcome {
  /**
   * @param {{id: string, path: string, field?: string|null, line: number,
   *   decision: string, result: string}} options
   */
  constructor({ id, path, field = null, line, decision, result }) {
    /** The conflict id, `X-<n>`. */
    this.id = id;
    /** The value's path. */
    this.path = path;
    /** The form field, or null for content. */
    this.field = field;
    /** The 0-based line within the value where the block opened. */
    this.line = line;
    /** The decision as written. */
    this.decision = decision;
    /** The text the decision chose. */
    this.result = result;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      id: this.id,
      path: this.path,
      field: this.field,
      line: this.line,
      decision: this.decision,
      result: this.result,
    };
  }
}

/** The report of a mark operation, for the decision log. */
class SpecMarkReport {
  /**
   * @param {{applied?: SpecMarkOutcome[], malformed?: SpecMarkIssue[],
   *   conflicts?: SpecConflictOutcome[]|null, refused?: SpecMarkRefusal[],
   *   skipped?: SpecMarkSkip[]}} [options]
   */
  constructor({
    applied = [],
    malformed = [],
    conflicts = null,
    refused = [],
    skipped = [],
  } = {}) {
    /** What was done, in document order. */
    this.applied = applied;
    /** Malformed marks in scope, left as written. */
    this.malformed = malformed;
    /**
     * The conflicts `removeAllAnnotations` applied, in document order; null for
     * the mark operations, which do not touch conflicts.
     */
    this.conflicts = conflicts;
    /** What was refused, in document order (a write a binding refused). */
    this.refused = refused;
    /** The marks a decision left as they are (release change marks). */
    this.skipped = skipped;
  }

  /**
   * The canonical JSON form; `{team: true}` adds the applied conflicts;
   * `refused` and `skipped` are written only when not empty.
   */
  toJson({ team = false } = {}) {
    const out = {
      applied: this.applied.map((a) => a.toJson()),
      malformed: this.malformed.map((m) => m.toJson()),
    };
    if (team && this.conflicts !== null) {
      out.conflicts = this.conflicts.map((c) => c.toJson());
    }
    if (this.refused.length > 0) out.refused = this.refused.map((r) => r.toJson());
    if (this.skipped.length > 0) out.skipped = this.skipped.map((x) => x.toJson());
    return out;
  }
}

/**
 * A mark a decision left as it is, and why: a release change mark
 * (`changeMark`, SOM §11.9.3), which a review never decides.
 */
class SpecMarkSkip {
  constructor(init) {
    this.id = init.id;
    this.path = init.path;
    this.field = init.field ?? null;
    this.line = init.line;
    this.markKind = init.markKind;
    this.changeItems = init.changeItems;
    this.markup = init.markup;
    this.reason = init.reason ?? 'changeMark';
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      id: this.id,
      path: this.path,
      field: this.field,
      line: this.line,
      markKind: this.markKind,
      changeItems: this.changeItems,
      markup: this.markup,
      reason: this.reason,
    };
  }
}

/**
 * The decisions on one value refused: an embedded member whose decided text
 * does not read or does not pass its schema (`SpecEmbeddedBinding`).
 */
class SpecMarkRefusal {
  constructor(init) {
    this.path = init.path;
    this.code = init.code;
    this.message = init.message;
  }

  /** The canonical JSON form. */
  toJson() {
    return { path: this.path, code: this.code, message: this.message };
  }
}

/**
 * Thrown when an operation names an annotation, value or paragraph that does
 * not exist. Nothing is changed before it is thrown.
 */
class SpecReviewAnnotationError extends Error {
  constructor(message) {
    super(message);
    this.name = 'SpecReviewAnnotationError';
  }

  toString() {
    return `SpecReviewAnnotationError: ${this.message}`;
  }
}

// ---------------------------------------------------------------------------
// Text level: one value.
// ---------------------------------------------------------------------------

const _ARROW = '⬆';
const _VS16 = '️';
const _QUESTION_OPEN = '**❓';
const _COMBINED_OPENER = '**❓ Open questions on these fields**';
const _ANSWER_LABEL = '**Answer:**';
const _EM_DASH_SEP = ' — ';
const _STAR = '★';
const _SCALES = '⚖';
const _DECISION_LABEL = '**Decision:**';
const _UNRESOLVED_PREFIX = 'open:';
/** The start of an individual answer line, `**Answer (alice, bob):**`. */
const _INDIVIDUAL_ANSWER = /^\*\*Answer \(([^)]*)\):\*\*/;
/** A member id (SOM §11.9.8): lowercase letters, digits and `_`. */
const _MEMBER_ID = /^[a-z0-9_]+$/;

/** Whether `s` is a member id (SOM §11.9.8). */
function isReviewMemberId(s) {
  return _MEMBER_ID.test(s);
}

/**
 * A change time as annotations write it (SOM §11.9.10): minutes with the
 * writer's UTC offset, `2026-11-07T14:05+01:00` or `2026-11-07T13:05Z`.
 */
const _REVIEW_TIME = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?:Z|[+-]\d{2}:\d{2})$/;

/** An ISO 8601 time a caller may pass as `at`: minutes, optional seconds and fraction, and an offset or `Z`. */
const _REVIEW_TIME_IN = /^(\d{4}-\d{2}-\d{2}T\d{2}:\d{2})(?::\d{2}(?:\.\d+)?)?(Z|[+-]\d{2}:\d{2})$/;

/** Whether `s` is a change time of the form SOM §11.9.10 fixes. */
function isReviewTime(s) {
  return _REVIEW_TIME.test(s);
}

/**
 * `at` as a change time (SOM §11.9.10): seconds and fractions cut, the offset
 * kept as given. Throws {@link SpecReviewAnnotationError} for any other shape.
 *
 * @param {string} at
 * @returns {string}
 */
function normalizeReviewTime(at) {
  const m = _REVIEW_TIME_IN.exec(at.trim());
  if (m === null) {
    throw new SpecReviewAnnotationError(
      `"${at}" is not an ISO 8601 time with an offset or Z (e.g. 2026-11-07T14:05+01:00)`,
    );
  }
  return `${m[1]}${m[2]}`;
}

/**
 * `now` (default: the system clock) as a change time in its local offset.
 *
 * @param {Date} [now]
 * @returns {string}
 */
function systemReviewTime(now) {
  const t = now ?? new Date();
  const two = (n) => String(n).padStart(2, '0');
  const off = -t.getTimezoneOffset();
  const sign = off < 0 ? '-' : '+';
  const mins = Math.abs(off);
  return (
    `${String(t.getFullYear()).padStart(4, '0')}-${two(t.getMonth() + 1)}-${two(t.getDate())}` +
    `T${two(t.getHours())}:${two(t.getMinutes())}${sign}${two(Math.floor(mins / 60))}:${two(mins % 60)}`
  );
}

/**
 * `parts` (a header's or an answer's comma-separated parts) split into the
 * parts before a trailing change time and the time (SOM §11.9.10).
 *
 * @param {string[]} parts
 * @returns {[string[], string|null]}
 */
function _splitTime(parts) {
  if (parts.length > 0 && isReviewTime(parts[parts.length - 1].trim())) {
    return [parts.slice(0, parts.length - 1), parts[parts.length - 1].trim()];
  }
  return [parts, null];
}

function _isUnresolved(answer) {
  return answer.startsWith(_UNRESOLVED_PREFIX);
}

/** A conflict decision's letter: `a`…, `base`, or null (rewritten text or none). */
function _decisionLetter(decision) {
  const t = decision.trimStart();
  if (t.startsWith('(base)') || t.startsWith('**(base)**')) return 'base';
  return _isUnresolved(t) ? null : _leadingLetter(t);
}

function _lstrip(s) {
  let i = 0;
  while (i < s.length && (s[i] === ' ' || s[i] === '\t')) {
    i++;
  }
  return s.substring(i);
}

function _isBlank(s) {
  return s.trim().length === 0;
}

/** The fenced-code flag of every line. */
function _codeLines(lines) {
  const code = new Array(lines.length).fill(false);
  let fenceChar = null;
  let fenceLen = 0;
  for (let i = 0; i < lines.length; i++) {
    const t = _lstrip(lines[i]);
    if (fenceChar === null) {
      const c = t.length > 0 ? t[0] : '';
      if (c === '`' || c === '~') {
        let n = 0;
        while (n < t.length && t[n] === c) {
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
      let n = 0;
      while (n < t.length && t[n] === fenceChar) {
        n++;
      }
      if (n >= fenceLen && t.substring(n).trim().length === 0) {
        fenceChar = null;
      }
    }
  }
  return code;
}

function _isQuoteLine(line) {
  return _lstrip(line).startsWith('>');
}

/** The line inside the quote: after `>` and one following space. */
function _inner(line) {
  const t = _lstrip(line);
  let s = t.substring(1);
  if (s.startsWith(' ')) s = s.substring(1);
  return s;
}

/**
 * Everything one value holds. A block is `{start, end, kind}` (lines inclusive);
 * a comment block also carries `comment`, a question block `questions` and
 * `combined`, a conflict block `conflict`. A mark is `{start, end, bodyEnd,
 * line, kind, text, newText, comment, authors, votes}`: `end` lies after the
 * attribution token when the mark has one, `bodyEnd` always right after the
 * mark itself, so the token can be rewritten in place.
 */
function _parse(value) {
  const lines = value.split('\n');
  const code = _codeLines(lines);
  const p = {
    lines,
    code,
    blocks: [],
    comments: [],
    marks: [],
    malformed: [],
    markIssues: [],
    tokenIssues: [],
  };

  let i = 0;
  while (i < lines.length) {
    if (code[i] || !_isQuoteLine(lines[i])) {
      i++;
      continue;
    }
    const s = i;
    while (i + 1 < lines.length && !code[i + 1] && _isQuoteLine(lines[i + 1])) {
      i++;
    }
    const e = i;
    const first = _inner(lines[s]);
    if (first.startsWith(_ARROW)) {
      const b = { start: s, end: e, kind: SpecReviewAnnotationKind.COMMENT };
      p.blocks.push(b);
      const c = _parseComment(p, b);
      b.comment = c;
      p.comments.push(c);
    } else if (first.startsWith(_QUESTION_OPEN)) {
      const b = { start: s, end: e, kind: SpecReviewAnnotationKind.QUESTION };
      p.blocks.push(b);
      _parseQuestions(p, b);
    } else if (first.startsWith(_SCALES)) {
      const b = { start: s, end: e, kind: SpecReviewAnnotationKind.CONFLICT };
      p.blocks.push(b);
      b.conflict = _parseConflict(p, b);
    }
    i = e + 1;
  }

  _parseMarks(p);
  return p;
}

function _context(p, blockStart) {
  let k = blockStart - 1;
  while (k >= 0 && (_isBlank(p.lines[k]) || _isQuoteLine(p.lines[k]))) {
    k--;
  }
  if (k < 0) return '';
  const end = k;
  while (k - 1 >= 0 && !_isBlank(p.lines[k - 1]) && !_isQuoteLine(p.lines[k - 1])) {
    k--;
  }
  return p.lines.slice(k, end + 1).join('\n');
}

function _parseComment(p, b) {
  const raw0 = p.lines[b.start];
  let rest = _inner(raw0).substring(_ARROW.length);
  if (rest.startsWith(_VS16)) rest = rest.substring(_VS16.length);
  const markerEnd = raw0.length - rest.length;
  rest = _lstrip(rest);
  let id = null;
  if (rest.startsWith('**C-')) {
    const close = rest.indexOf('**', 4);
    if (close >= 0) {
      const n = rest.substring(4, close);
      if (/^[1-9][0-9]*$/.test(n)) {
        id = `C-${n}`;
      } else {
        p.malformed.push(
          `line ${b.start}: comment id "C-${n}" is not C-<number> (SOM §11.9.1)`,
        );
      }
      rest = _lstrip(rest.substring(close + 2));
    }
  }
  let author = null;
  let changedAt = null;
  const beforeAuthor = raw0.substring(0, raw0.length - rest.length);
  if (rest.startsWith('(')) {
    const close = rest.indexOf(')');
    if (close > 0) {
      const [parts, time] = _splitTime(rest.substring(1, close).split(','));
      changedAt = time;
      const a = parts.join(',').trim();
      author = time === null ? rest.substring(1, close) : a.length === 0 ? null : a;
      rest = rest.substring(close + 1);
      if (rest.startsWith(':')) rest = rest.substring(1);
      rest = _lstrip(rest);
    }
  } else if (rest.startsWith(':')) {
    rest = _lstrip(rest.substring(1));
  }
  const headerPrefix = raw0.substring(0, raw0.length - rest.length);
  const textLines = [rest];
  for (let k = b.start + 1; k <= b.end; k++) {
    const inner = _inner(p.lines[k]);
    const t = _lstrip(inner);
    if (
      t.startsWith(_QUESTION_OPEN) ||
      t.startsWith(_ANSWER_LABEL) ||
      _INDIVIDUAL_ANSWER.test(t)
    ) {
      p.malformed.push(
        `line ${k}: a comment block holds a question or an answer; the ` +
          'question goes into its own block after the comment (SOM §11.9.1)',
      );
    }
    textLines.push(inner);
  }
  return {
    block: b,
    id,
    author,
    text: textLines.join('\n').trim(),
    context: _context(p, b.start),
    headerPrefix,
    markerEnd,
    beforeAuthor,
    changedAt,
  };
}

/**
 * A question header's id with its optional change time (SOM §11.9.2,
 * §11.9.10): `BQ-81` or `BQ-81 (2026-11-07T14:05+01:00)`.
 */
const _HEADER_ID = /^([A-Z][A-Z0-9]*-[0-9]+)(?: \(([^)]*)\))?$/;

/** Parses a question header's remainder after `**❓ `; null when malformed. */
function _parseHeader(inner) {
  const h = inner.substring(_QUESTION_OPEN.length + 1);
  const sep = h.indexOf(_EM_DASH_SEP);
  if (sep <= 0) return null;
  const idMatch = _HEADER_ID.exec(h.substring(0, sep));
  if (idMatch === null) return null;
  const id = idMatch[1];
  const changedAt = idMatch[2] ?? null;
  if (changedAt !== null && !isReviewTime(changedAt)) return null;
  let t = h.substring(sep + _EM_DASH_SEP.length);
  let starred = false;
  if (t.startsWith(`${_STAR} `)) {
    starred = true;
    t = t.substring(_STAR.length + 1);
  }
  const close = t.indexOf(':**');
  if (close < 0) return null;
  const topic = t.substring(0, close);
  let rest = t.substring(close + 3);
  if (rest.startsWith(' ')) rest = rest.substring(1);
  return { id, topic, starred, rest, changedAt };
}

/**
 * The time of a team answer line `**Answer (<time>):**` (SOM §11.9.10), or
 * null when `line` is no such line.
 */
function _teamAnswerTime(line) {
  const m = _INDIVIDUAL_ANSWER.exec(line);
  if (m === null) return null;
  const t = m[1].trim();
  return isReviewTime(t) ? t : null;
}

/**
 * The length of a team answer's label on `line` (`**Answer:**` or
 * `**Answer (<time>):**`), or null when `line` does not start with one.
 */
function _teamAnswerLabelLength(line) {
  if (line.startsWith(_ANSWER_LABEL)) return _ANSWER_LABEL.length;
  return _teamAnswerTime(line) === null ? null : _INDIVIDUAL_ANSWER.exec(line)[0].length;
}

function _isLetter(c) {
  return c.length === 1 && c >= 'a' && c <= 'z';
}

/**
 * The options of a question and its recommended letter (SOM §11.9.2): one
 * option per line, `- (a) …`, the recommended one bold, `- **(b)** …`. The
 * recommended letter is the first bold option's; else the first option's
 * whose text says "recommended"; else the letter a `*Recommendation:*` line
 * names; else none.
 * @param {string[]} lines
 * @returns {{options: SpecQuestionOption[], recommended: string|null}}
 */
function _parseOptions(lines) {
  const options = [];
  let letter = null;
  let text = null;
  let bold = false;
  const close = () => {
    if (letter !== null) options.push(new SpecQuestionOption(letter, text.trim(), { bold }));
    letter = null;
  };
  for (const l of lines) {
    if (l.startsWith('- ')) {
      const r = l.substring(2);
      if (
        r.length >= 7 &&
        r.startsWith('**(') &&
        _isLetter(r[3]) &&
        r.substring(4, 7) === ')**'
      ) {
        close();
        letter = r[3];
        text = r.substring(7);
        bold = true;
        continue;
      }
      if (r.length >= 3 && r[0] === '(' && _isLetter(r[1]) && r[2] === ')') {
        close();
        letter = r[1];
        text = r.substring(3);
        bold = false;
        continue;
      }
    }
    if (letter !== null && l.startsWith(' ') && l.trim().length > 0) {
      text = `${text.trim()} ${l.trim()}`;
      continue;
    }
    close();
  }
  close();
  for (const o of options) {
    if (o.bold) return { options, recommended: o.letter };
  }
  for (const o of options) {
    if (o.text.toLowerCase().includes('recommended')) return { options, recommended: o.letter };
  }
  const label = '*Recommendation:*';
  for (const l of lines) {
    const i = l.indexOf(label);
    if (i < 0) continue;
    const x = _leadingLetter(l.substring(i + label.length));
    if (x !== null) return { options, recommended: x };
  }
  return { options, recommended: null };
}

/** The letter of a leading `(x)` or `**(x)**` in `s` (spaces skipped), or null. */
function _leadingLetter(s) {
  let t = s.trimStart();
  if (t.startsWith('**')) t = t.substring(2);
  if (t.length >= 3 && t[0] === '(' && _isLetter(t[1]) && t[2] === ')') return t[1];
  return null;
}

function _parseQuestions(p, b) {
  const inner = [];
  for (let k = b.start; k <= b.end; k++) inner.push(_inner(p.lines[k]));
  b.combined = inner[0].startsWith(_COMBINED_OPENER);
  const headers = []; // [k, header], ascending k
  for (let k = 0; k < inner.length; k++) {
    if (!inner[k].startsWith(`${_QUESTION_OPEN} `)) continue;
    if (inner[k].startsWith(_COMBINED_OPENER)) continue;
    const h = _parseHeader(inner[k]);
    if (h === null) {
      p.malformed.push(
        `line ${b.start + k}: question header is not ` +
          '"**❓ <ID> — <topic>:**" or "**❓ <ID> (<time>) — <topic>:**" ' +
          '(SOM §11.9.2)',
      );
      continue;
    }
    headers.push([k, h]);
  }
  const list = [];
  for (let q = 0; q < headers.length; q++) {
    const [k, h] = headers[q];
    const regionEnd = q + 1 < headers.length ? headers[q + 1][0] - 1 : inner.length - 1;
    // Every `**Answer` line of the region: the individual ones and the team's.
    const answerLines = [];
    for (let m = k + 1; m <= regionEnd; m++) {
      if (inner[m].startsWith(_ANSWER_LABEL) || _INDIVIDUAL_ANSWER.test(inner[m])) {
        answerLines.push(m);
      }
    }
    // An answer runs to the next `**Answer` line or the end of the region.
    const answerEnd = (m) => {
      const next = answerLines.find((x) => x > m);
      return next === undefined ? regionEnd : next - 1;
    };
    const answerText = (m, label) =>
      [inner[m].substring(label), ...inner.slice(m + 1, answerEnd(m) + 1)].join('\n').trim();
    // The question's text ends before its first answer line of either kind.
    const textEnd = answerLines.length === 0 ? regionEnd : answerLines[0] - 1;
    const { options, recommended } = _parseOptions(inner.slice(k + 1, textEnd + 1));
    const text = [h.rest, ...inner.slice(k + 1, textEnd + 1)].join('\n').trim();
    let answer = null;
    // Individual answers as {line, end (last value line with text), members, answer}.
    const individual = [];
    const answered = new Set();
    for (const m of answerLines) {
      if (_teamAnswerLabelLength(inner[m]) !== null) {
        if (answer === null) answer = m;
        continue;
      }
      const match = _INDIVIDUAL_ANSWER.exec(inner[m]);
      const [memberParts, answerTime] = _splitTime(match[1].split(','));
      const members = memberParts.map((x) => x.trim());
      for (const member of members) {
        if (answered.has(member)) {
          p.malformed.push(
            `line ${b.start + m}: ${member} already answered ${h.id}; a member answers ` +
              'a question at most once (SOM §11.9.8)',
          );
        }
        answered.add(member);
      }
      let end = answerEnd(m);
      while (end > m && inner[end].trim().length === 0) end--;
      individual.push({
        line: b.start + m,
        end: b.start + end,
        members,
        answer: answerText(m, match[0].length),
        changedAt: answerTime,
      });
    }
    list.push({
      header: b.start + k,
      regionEnd: b.start + regionEnd,
      answerLine: answer === null ? null : b.start + answer,
      id: h.id,
      topic: h.topic,
      starred: h.starred,
      text,
      answer: answer === null ? '' : answerText(answer, _teamAnswerLabelLength(inner[answer])),
      options,
      recommended,
      answers: individual,
      changedAt: h.changedAt,
      answerChangedAt: answer === null ? null : _teamAnswerTime(inner[answer]),
    });
  }
  b.questions = list;
}

/** `- (base) …`: the base line of a conflict block. */
const _CONFLICT_BASE = /^- \(base\)(?: (.*))?$/;
/** `- (a) **alice, bob:** …`: a lettered alternative. */
const _CONFLICT_ALTERNATIVE = /^- \(([a-z])\)(?: \*\*([^*]*):\*\*)?(?: (.*))?$/;
/** The header after the marker: `**X-<n> — <topic>:** <text>`. */
const _CONFLICT_HEADER = /^\*\*(X-[1-9][0-9]*) — (.+?):\*\*(?: (.*))?$/;

/**
 * A conflict block (SOM §11.9.8): the header, the `(base)` line and the
 * lettered alternatives — each continuing on lines indented under it, its line
 * breaks kept — then `**Decision:**`. A malformed header leaves the block
 * unlisted (`id` null); a missing base line or alternative is a finding.
 * Returns `{block, id, topic, text, base (null without one), alternatives,
 * decision}`.
 */
function _parseConflict(p, b) {
  const inner = [];
  for (let k = b.start; k <= b.end; k++) inner.push(_inner(p.lines[k]));
  let rest = inner[0].substring(_SCALES.length);
  if (rest.startsWith(_VS16)) rest = rest.substring(_VS16.length);
  const header = _CONFLICT_HEADER.exec(rest.trimStart());
  const c = {
    block: b,
    id: header === null ? null : header[1],
    topic: header === null ? '' : header[2],
    text: header === null ? '' : (header[3] ?? '').trim(),
    base: null,
    alternatives: [],
    decision: '',
  };
  if (header === null) {
    p.malformed.push(
      `line ${b.start}: conflict header is not "⚖️ **X-<n> — <topic>:**" (SOM §11.9.8)`,
    );
  }
  let decisionLine = inner.findIndex((l, k) => k > 0 && l.startsWith(_DECISION_LABEL));
  if (decisionLine < 0) decisionLine = inner.length;
  // The open entry: the base (letter null) or an alternative.
  let open = null;
  const close = () => {
    if (open === null) return;
    const text = open.lines.join('\n').trim();
    if (open.letter === null) {
      c.base = text;
    } else {
      c.alternatives.push(new SpecConflictAlternative(open.letter, open.members, text));
    }
    open = null;
  };
  for (let k = 1; k < decisionLine; k++) {
    const l = inner[k];
    const base = _CONFLICT_BASE.exec(l);
    const alt = base === null ? _CONFLICT_ALTERNATIVE.exec(l) : null;
    if (base !== null) {
      close();
      open = { letter: null, members: [], lines: [base[1] ?? ''] };
    } else if (alt !== null) {
      close();
      const members = (alt[2] ?? '')
        .split(',')
        .map((x) => x.trim())
        .filter((x) => x.length > 0);
      open = { letter: alt[1], members, lines: [alt[3] ?? ''] };
    } else if (open !== null && l.startsWith(' ')) {
      open.lines.push(l.startsWith('  ') ? l.substring(2) : _lstrip(l));
    } else {
      close();
    }
  }
  close();
  if (decisionLine < inner.length) {
    c.decision = [
      inner[decisionLine].substring(_DECISION_LABEL.length),
      ...inner.slice(decisionLine + 1),
    ]
      .join('\n')
      .trim();
  }
  if (header !== null && c.base === null) {
    p.malformed.push(`line ${b.start}: conflict ${c.id} has no "(base)" line (SOM §11.9.8)`);
  }
  if (header !== null && c.alternatives.length === 0) {
    p.malformed.push(
      `line ${b.start}: conflict ${c.id} has no lettered alternative (SOM §11.9.8)`,
    );
  }
  return c;
}

const _OPENERS = ['{>>', '{==', '{++', '{--', '{~~'];
const _CLOSERS = {
  '{>>': '<<}',
  '{==': '==}',
  '{++': '++}',
  '{--': '--}',
  '{~~': '~~}',
};

function _hasOpener(s) {
  return _OPENERS.some((o) => s.includes(o));
}

/** The offset of the first blank line's start after `from` (the paragraph end), or the text length. */
function _paragraphEnd(text, from) {
  let i = text.indexOf('\n', from);
  while (i >= 0) {
    const next = text.indexOf('\n', i + 1);
    const line = text.substring(i + 1, next < 0 ? text.length : next);
    if (line.trim().length === 0) return i;
    i = next;
  }
  return text.length;
}

function _parseMarks(p) {
  const lineStart = [];
  let off = 0;
  for (const l of p.lines) {
    lineStart.push(off);
    off += l.length + 1;
  }
  const value = p.lines.join('\n');
  const lineOf = (offset) => {
    let lo = 0;
    for (let k = 0; k < lineStart.length; k++) {
      if (lineStart[k] <= offset) lo = k;
    }
    return lo;
  };

  let k = 0;
  while (k < p.lines.length) {
    if (p.code[k]) {
      k++;
      continue;
    }
    // A run of non-code lines is scanned as one segment.
    const segStartLine = k;
    while (k < p.lines.length && !p.code[k]) {
      k++;
    }
    const segStart = lineStart[segStartLine];
    const segEnd = lineStart[k - 1] + p.lines[k - 1].length;
    _scanSegment(p, value.substring(segStart, segEnd), segStart, lineOf);
  }
  _attachChangeComments(p.marks);
}

/** The quote of a change comment's kinds (SOM §11.9.3). */
const _QUOTE_KINDS = {
  '++': SpecMarkKind.INSERTION,
  '--': SpecMarkKind.DELETION,
  '~~': SpecMarkKind.SUBSTITUTION,
};

function _isBlankChar(c) {
  return c === ' ' || c === '\t';
}

/** A quote's JSON form: `kind`, `oldText`, `newText`, `outcome`. */
function _quoteJson(q) {
  return { kind: q.kind, oldText: q.oldText, newText: q.newText, outcome: q.outcome };
}

/**
 * Reads the quote at the start of a comment mark's inner text `s`, whose first
 * character is at value offset `at`: the quote (`kind`, `oldText`, `newText`,
 * `outcome` — `accepted`, `rejected` or null —, `delimEnd` right after the
 * closing delimiter, `end` right after the `]`, `comment` the text after it,
 * trimmed), null when `s` opens no quote, or the issue (`unclosed`,
 * `noArrow`) of one that is malformed.
 *
 * @param {string} s
 * @param {number} at
 * @returns {Object|string|null}
 */
function _readQuote(s, at) {
  let a = 0;
  while (a < s.length && ' \t\r\n'.includes(s[a])) {
    a++;
  }
  if (a + 3 > s.length || s[a] !== '[') return null;
  const d = s.substring(a + 1, a + 3);
  const kind = Object.prototype.hasOwnProperty.call(_QUOTE_KINDS, d) ? _QUOTE_KINDS[d] : undefined;
  if (kind === undefined) return null;
  let j = s.indexOf(d, a + 3);
  while (j >= 0) {
    let t = j + 2;
    while (t < s.length && _isBlankChar(s[t])) {
      t++;
    }
    let outcome = null;
    let close = -1;
    if (t < s.length && s[t] === ']') {
      close = t;
    } else if (t < s.length && s[t] === '|') {
      t++;
      while (t < s.length && _isBlankChar(s[t])) {
        t++;
      }
      for (const w of ['accepted', 'rejected']) {
        if (!s.startsWith(w, t)) continue;
        let u = t + w.length;
        while (u < s.length && _isBlankChar(s[u])) {
          u++;
        }
        if (u < s.length && s[u] === ']') {
          outcome = w;
          close = u;
        }
        break;
      }
    }
    if (close >= 0) {
      const body = s.substring(a + 3, j);
      let oldText = '';
      let newText = '';
      if (kind === SpecMarkKind.INSERTION) {
        newText = body.trim();
      } else if (kind === SpecMarkKind.DELETION) {
        oldText = body.trim();
      } else {
        const arrow = body.indexOf('~>');
        if (arrow < 0) return 'noArrow';
        oldText = body.substring(0, arrow).trim();
        newText = body.substring(arrow + 2).trim();
      }
      return {
        kind,
        oldText,
        newText,
        outcome,
        delimEnd: at + j + 2,
        end: at + close + 1,
        comment: s.substring(close + 1).trim(),
      };
    }
    j = s.indexOf(d, j + 1);
  }
  return 'unclosed';
}

/**
 * Links each change comment to the change written directly before it whose
 * kind and texts it quotes (SOM §11.9.3).
 */
function _attachChangeComments(marks) {
  for (let k = 1; k < marks.length; k++) {
    const q = marks[k].quote;
    const c = marks[k - 1];
    if (q === null || q.outcome !== null || !_isChangeMark(c.kind)) continue;
    if (c.end !== marks[k].start || c.kind !== q.kind) continue;
    if (_markReplacement(c, false) !== q.oldText || _markReplacement(c, true) !== q.newText) {
      continue;
    }
    marks[k].changeIndex = k - 1;
    c.commentIndex = k;
  }
}

function _scanSegment(p, seg, base, lineOf) {
  let i = 0;
  while (i < seg.length) {
    const c = seg[i];
    if (c === '`') {
      let n = 0;
      while (i + n < seg.length && seg[i + n] === '`') {
        n++;
      }
      // Find the next run of exactly n backticks.
      let j = i + n;
      let closeAt = -1;
      while (j < seg.length) {
        if (seg[j] === '`') {
          let m = 0;
          while (j + m < seg.length && seg[j + m] === '`') {
            m++;
          }
          if (m === n) {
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
    if (c === '{' && seg.startsWith('{@', i)) {
      // A token that no mark precedes directly (a mark's own token is read
      // with the mark, below).
      const tokenLine = lineOf(base + i);
      p.malformed.push(
        `line ${tokenLine}: an attribution token "{@" does not follow a mark directly (SOM §11.9.8)`,
      );
      const tokenClose = seg.indexOf('}', i + 2);
      i = tokenClose < 0 ? i + 2 : tokenClose + 1;
      continue;
    }
    if (c === '{' && seg.startsWith('{#', i)) {
      // A change-item token no change mark precedes directly (a mark's own
      // token is read with the mark, below). `{#…}` is also the reading
      // notation's id attribute (`::: {#n1}`): only a token naming a change
      // item is read as one.
      const lineEnd = seg.indexOf('\n', i);
      const close = seg.indexOf('}', i + 2);
      if (close >= 0 && (lineEnd < 0 || close < lineEnd)) {
        const inside = seg.substring(i + 2, close);
        if (inside.includes('CHI-ITEM')) {
          p.tokenIssues.push([
            _validationCodes().CHANGE_TOKEN_WITHOUT_MARK,
            `line ${lineOf(base + i)}: the change-item token "{#${inside}}" ` +
              'does not follow an insert, delete or substitute mark ' +
              'directly (SOM §11.9.3)',
          ]);
          i = close + 1;
          continue;
        }
      }
      i += 2;
      continue;
    }
    if (c !== '{' || i + 3 > seg.length) {
      i++;
      continue;
    }
    const opener = seg.substring(i, i + 3);
    if (!_OPENERS.includes(opener)) {
      i++;
      continue;
    }
    const closer = _CLOSERS[opener];
    const close = seg.indexOf(closer, i + 3);
    const pend = _paragraphEnd(seg, i);
    const line = lineOf(base + i);
    if (close < 0 || close > pend) {
      p.malformed.push(
        `line ${line}: inline mark "${opener}" is not closed in its paragraph (SOM §11.9.3)`,
      );
      p.markIssues.push([line, 'unclosed']);
      i += 3;
      continue;
    }
    const inner = seg.substring(i + 3, close);
    if (_hasOpener(inner)) {
      p.malformed.push(`line ${line}: inline marks do not nest (SOM §11.9.3)`);
      p.markIssues.push([line, 'nested']);
      i = close + 3;
      continue;
    }
    let end = close + 3;
    const mark = (kind, text, newText, comment) => ({
      start: base + i,
      end: base + end,
      bodyEnd: base + end,
      attrEnd: base + end,
      release: false,
      changeItems: [],
      line,
      kind,
      text,
      newText,
      comment,
      authors: [],
      votes: [],
      quote: null,
      changedAt: null,
      changeIndex: null,
      commentIndex: null,
    });
    const before = p.marks.length;
    switch (opener) {
      case '{>>': {
        const m = mark(SpecMarkKind.COMMENT, '', null, inner.trim());
        const q = _readQuote(inner, base + i + 3);
        if (q === 'unclosed') {
          p.malformed.push(
            `line ${line}: the quote of a change comment is not closed; ` +
              'it is read as a plain comment (SOM §11.9.3)',
          );
        } else if (q === 'noArrow') {
          p.malformed.push(
            `line ${line}: the quote of a change comment has no "~>"; ` +
              'it is read as a plain comment (SOM §11.9.3)',
          );
        } else if (q !== null) {
          m.quote = q;
        }
        p.marks.push(m);
        break;
      }
      case '{==': {
        let comment = null;
        if (seg.startsWith('{>>', end)) {
          const c2 = seg.indexOf('<<}', end + 3);
          if (c2 >= 0 && c2 <= _paragraphEnd(seg, end)) {
            const ci = seg.substring(end + 3, c2);
            if (!_hasOpener(ci)) {
              comment = ci.trim();
              end = c2 + 3;
            }
          }
        }
        p.marks.push(mark(SpecMarkKind.HIGHLIGHT, inner.trim(), null, comment));
        break;
      }
      case '{++':
      case '{--': {
        const m = mark(
          opener === '{++' ? SpecMarkKind.INSERTION : SpecMarkKind.DELETION,
          inner.trim(),
          null,
          null,
        );
        m.textLead = _wsEdge(inner, true);
        m.textTrail = _wsEdge(inner, false);
        p.marks.push(m);
        break;
      }
      case '{~~': {
        const arrow = inner.indexOf('~>');
        if (arrow < 0) {
          p.malformed.push(`line ${line}: a substitution has no "~>" (SOM §11.9.3)`);
          p.markIssues.push([line, 'noArrow']);
          i = end;
          continue;
        }
        const oldRaw = inner.substring(0, arrow);
        const newRaw = inner.substring(arrow + 2);
        const m = mark(SpecMarkKind.SUBSTITUTION, oldRaw.trim(), newRaw.trim(), null);
        m.textLead = _wsEdge(oldRaw, true);
        m.textTrail = _wsEdge(oldRaw, false);
        m.newLead = _wsEdge(newRaw, true);
        m.newTrail = _wsEdge(newRaw, false);
        p.marks.push(m);
        break;
      }
      default:
        break;
    }
    if (p.marks.length > before) {
      const m = p.marks[p.marks.length - 1];
      if (seg.startsWith('{@', end)) end = _attachToken(p, seg, end, base, m);
      m.attrEnd = base + end;
      if (_isChangeMark(m.kind) && seg.startsWith('{#', end)) {
        end = _attachChangeToken(p, seg, end, base, m);
      }
    }
    i = end;
  }
}

/**
 * Reads the change-item token `{#…}` at `at` (SOM §11.9.3) into `m`, which it
 * directly follows (after its attribution token), and returns the segment
 * offset after it. The token makes `m` a release change mark and is part of
 * it — its markup, its decision. A token that breaks the grammar (SOM
 * §11.9.5) still makes the mark one and is a finding.
 */
function _attachChangeToken(p, seg, at, base, m) {
  const lineEnd = seg.indexOf('\n', at);
  const close = seg.indexOf('}', at + 2);
  if (close < 0 || (lineEnd >= 0 && close > lineEnd)) {
    p.tokenIssues.push([
      _validationCodes().CHANGE_TOKEN_MALFORMED,
      `line ${m.line}: the change-item token "{#" is not closed on its line ` +
        '(SOM §11.9.3)',
    ]);
    return at;
  }
  const inside = seg.substring(at + 2, close);
  m.release = true;
  const problem = changeTokenProblem(inside);
  if (problem !== null) {
    p.tokenIssues.push([
      _validationCodes().CHANGE_TOKEN_MALFORMED,
      `line ${m.line}: the change-item token "{#${inside}}" is not a ` +
        `comma-separated list of items: ${problem} (SOM §11.9.5)`,
    ]);
  } else {
    m.changeItems = inside.split(',');
    for (const item of m.changeItems) {
      if (!K_CHANGE_ITEM_PATTERN.test(item)) {
        p.tokenIssues.push([
          _validationCodes().CHANGE_ITEM_INVALID,
          `line ${m.line}: item "${item}" of the change-item token is neither ` +
            'CHI-ITEM-<n> nor <version>:CHI-ITEM-<n> (SOM §11.9.5)',
        ]);
      }
    }
  }
  m.end = base + close + 1;
  return close + 1;
}

/**
 * Why the inside of a change-item token (between `{#` and `}`) does not read
 * as a comma-separated list of items (SOM §11.9.5, `changeTokenMalformed`),
 * or `null` when it does: it is empty, holds a space, or has an empty item.
 * Whether each item is a change item is `changeItemInvalid`'s.
 */
function changeTokenProblem(inside) {
  if (inside.length === 0) return 'it is empty';
  if (/\s/.test(inside)) return 'it holds a space';
  const items = inside.split(',');
  for (let i = 0; i < items.length; i++) {
    if (items[i].length === 0) return `item ${i + 1} is empty`;
  }
  return null;
}

/**
 * The change-item token `{#…}` for `items` (SOM §11.9.3), written after a
 * mark's attribution token.
 */
function formatChangeToken(items) {
  return `{#${items.join(',')}}`;
}

/**
 * Reads the attribution token `{@…}` at `at` (SOM §11.9.8) into `m`, which it
 * directly follows, and returns the segment offset after it. The token is part
 * of the mark — its markup, its decision — so `m.end` moves past it. A token
 * that breaks the grammar is still part of the mark (it goes with the mark on a
 * decision) and is a finding; its members are then not listed.
 */
function _attachToken(p, seg, at, base, m) {
  const lineEnd = seg.indexOf('\n', at);
  const close = seg.indexOf('}', at + 2);
  if (close < 0 || (lineEnd >= 0 && close > lineEnd)) {
    p.malformed.push(`line ${m.line}: attribution token "{@" is not closed (SOM §11.9.8)`);
    return at;
  }
  const inside = seg.substring(at + 2, close);
  const read = _readToken(inside, m.kind);
  m.changedAt = typeof read === 'string' ? _tokenTime(inside) : read.changedAt;
  if (typeof read === 'string') {
    p.malformed.push(`line ${m.line}: attribution token ${read} (SOM §11.9.8)`);
  } else {
    m.authors = read.authors;
    m.votes = read.votes;
  }
  m.end = base + close + 1;
  return close + 1;
}

/** Whether a mark kind is a change, which alone takes votes (SOM §11.9.8). */
function _isChangeMark(kind) {
  return (
    kind === SpecMarkKind.INSERTION ||
    kind === SpecMarkKind.DELETION ||
    kind === SpecMarkKind.SUBSTITUTION
  );
}

/** The words of a token's inside, `, ` folded to `,`. */
function _tokenWords(inside) {
  return inside
    .replace(/,\s+/g, ',')
    .trim()
    .split(/\s+/)
    .filter((w) => w.length > 0);
}

/** The change time a token's inside ends with (SOM §11.9.10), or null. */
function _tokenTime(inside) {
  const words = _tokenWords(inside);
  return words.length > 0 && isReviewTime(words[words.length - 1]) ? words[words.length - 1] : null;
}

/**
 * The members of a token's inside, `<authors>[ <votes>][ <time>]` as
 * `{authors, votes, changedAt}`, or the reason (a string) it breaks the
 * grammar of SOM §11.9.8.
 */
function _readToken(inside, kind) {
  const words = _tokenWords(inside);
  if (words.length === 0) return 'is empty';
  let changedAt = null;
  if (isReviewTime(words[words.length - 1])) changedAt = words.pop();
  const read = _readMembers(words, kind);
  return typeof read === 'string' ? read : { ...read, changedAt };
}

/**
 * The authors and votes of a token's words (its time taken off) as
 * `{authors, votes}`, or the reason (a string) they break the grammar of
 * SOM §11.9.8.
 */
function _readMembers(words, kind) {
  if (words.length === 0) return { authors: [], votes: [] };
  const authors = [];
  const votes = [];
  let k = 0;
  if (!words[0].startsWith('+') && !words[0].startsWith('-')) {
    authors.push(...words[0].split(','));
    k = 1;
  }
  for (; k < words.length; k++) {
    const w = words[k];
    if (!w.startsWith('+') && !w.startsWith('-')) return `has "${w}" where a vote belongs`;
    votes.push(new SpecMarkVote(w.substring(1), w.startsWith('+') ? 'accept' : 'reject'));
  }
  const seen = new Set();
  for (const id of [...authors, ...votes.map((v) => v.member)]) {
    if (!_MEMBER_ID.test(id)) return `names "${id}", which is not a member id`;
    if (seen.has(id)) return `names ${id} twice, or as author and voter`;
    seen.add(id);
  }
  if (votes.length > 0 && !_isChangeMark(kind)) {
    return `carries votes on a ${kind} mark, which takes authors only`;
  }
  return { authors, votes };
}

/** The annotations of one value, in order: by line, blocks before marks, marks in scan order. */
function _annotationsOf(p, path, field, qualifier) {
  const out = []; // [line, group, seq, annotation]
  let seq = 0;
  for (const b of p.blocks) {
    if (b.kind === SpecReviewAnnotationKind.COMMENT) {
      const c = b.comment;
      out.push([
        b.start,
        0,
        seq++,
        new SpecReviewAnnotation({
          kind: SpecReviewAnnotationKind.COMMENT,
          path,
          field,
          line: b.start,
          id: c.id,
          qualifiedId: qualifier != null && c.id != null ? `${qualifier} ${c.id}` : null,
          author: c.author,
          text: c.text,
          context: c.context,
          changedAt: c.changedAt,
        }),
      ]);
    } else if (b.kind === SpecReviewAnnotationKind.CONFLICT) {
      const c = b.conflict;
      if (c.id === null) continue;
      out.push([
        b.start,
        0,
        seq++,
        new SpecReviewAnnotation({
          kind: SpecReviewAnnotationKind.CONFLICT,
          path,
          field,
          line: b.start,
          id: c.id,
          qualifiedId: qualifier != null ? `${qualifier} ${c.id}` : null,
          topic: c.topic,
          text: c.text,
          base: c.base ?? '',
          alternatives: c.alternatives,
          answer: c.decision,
        }),
      ]);
    } else {
      for (const q of b.questions) {
        out.push([
          q.header,
          0,
          seq++,
          new SpecReviewAnnotation({
            kind: SpecReviewAnnotationKind.QUESTION,
            path,
            field,
            line: q.header,
            id: q.id,
            topic: q.topic,
            starred: q.starred,
            combined: b.combined,
            text: q.text,
            answer: q.answer,
            options: q.options,
            recommended: q.recommended,
            answers: q.answers.map(
              (a) => new SpecIndividualAnswer(a.members, a.answer, a.changedAt),
            ),
            changedAt: q.changedAt,
            answerChangedAt: q.answerChangedAt,
          }),
        ]);
      }
    }
  }
  for (const m of p.marks) {
    out.push([
      m.line,
      1,
      seq++,
      new SpecReviewAnnotation({
        kind: SpecReviewAnnotationKind.MARK,
        path,
        field,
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
      }),
    ]);
  }
  out.sort((a, b) => a[0] - b[0] || a[1] - b[1] || a[2] - b[2]);
  return out.map((e) => e[3]);
}

/**
 * The paragraphs of a value as `[first line, last line]`, blank-separated and
 * fence-aware (a blank line inside a fenced block does not split).
 */
function _paragraphs(lines, code) {
  const out = [];
  let k = 0;
  while (k < lines.length) {
    if (_isBlank(lines[k]) && !code[k]) {
      k++;
      continue;
    }
    const s = k;
    while (k + 1 < lines.length && !(_isBlank(lines[k + 1]) && !code[k + 1])) {
      k++;
    }
    out.push([s, k]);
    k++;
  }
  return out;
}

/** Inserts `block` after value line `end` (-1: at the start), one blank line on each side. */
function _insertAfterLine(value, end, block) {
  if (value.length === 0) return block.join('\n');
  const lines = value.split('\n');
  const before = lines.slice(0, end + 1);
  const rest = lines.slice(end + 1);
  const out = [...before];
  if (before.length > 0) out.push('');
  out.push(...block);
  if (rest.length > 0) {
    if (!_isBlank(rest[0])) out.push('');
    out.push(...rest);
  }
  return out.join('\n');
}

/** Removes value lines `[s, e]` and one adjacent blank line. */
function _removeLines(value, s, e) {
  const lines = value.split('\n');
  let from = s;
  let to = e;
  if (to + 1 < lines.length && _isBlank(lines[to + 1])) {
    to++;
  } else if (from - 1 >= 0 && _isBlank(lines[from - 1])) {
    from--;
  }
  lines.splice(from, to - from + 1);
  const out = lines.join('\n');
  return out.trim().length === 0 ? '' : out;
}

function _quoted(lines) {
  return lines.map((l) => (l.length === 0 ? '>' : `> ${l}`));
}

/**
 * The lines of a comment block.
 *
 * @param {{id: string, text: string, author?: string|null}} options
 * @returns {string[]}
 */
function formatCommentBlock({ id, text, author = null, changedAt = null }) {
  const t = text.split('\n');
  let head = `> ${_ARROW}${_VS16} **${id}**`;
  const who = _authorAndTime(author, changedAt);
  if (who !== null) head += ` (${who}):`;
  if (t[0].length > 0) head += ` ${t[0]}`;
  return [head, ..._quoted(t.slice(1))];
}

/**
 * A comment header's parentheses: the author and the change time, either
 * alone, or null when there is neither (SOM §11.9.10).
 *
 * @param {string|null|undefined} author
 * @param {string|null|undefined} changedAt
 * @returns {string|null}
 */
function _authorAndTime(author, changedAt) {
  const a = author != null && author.length > 0 ? author : null;
  if (a === null) return changedAt ?? null;
  return changedAt == null ? a : `${a}, ${changedAt}`;
}

/**
 * The lines of a question block; `changedAt` is written after the id
 * (SOM §11.9.10).
 *
 * @param {SpecQuestionDraft} q
 * @param {string|null} [changedAt]
 * @returns {string[]}
 */
function formatQuestionBlock(q, changedAt = null) {
  const t = q.text.split('\n');
  const id = changedAt == null ? q.id : `${q.id} (${changedAt})`;
  const lines = [
    `> ${_QUESTION_OPEN} ${id}${_EM_DASH_SEP}${q.starred ? `${_STAR} ` : ''}` +
      `${q.topic}:** ${t[0]}`,
    ..._quoted(t.slice(1)),
    ...q.options.map((o) =>
      q.recommended != null && o.startsWith(`(${q.recommended})`)
        ? `> - **(${q.recommended})**${o.substring(3)}`
        : `> - ${o}`,
    ),
  ];
  if (q.recommendation.length > 0 || q.assumption.length > 0) {
    lines.push('>');
    if (q.recommendation.length > 0) {
      lines.push(`> *Recommendation:* ${q.recommendation}`);
    }
    if (q.assumption.length > 0) {
      lines.push(`> *Working assumption until answered:* ${q.assumption}`);
    }
  }
  lines.push('>');
  lines.push(`> ${_ANSWER_LABEL}`);
  return lines;
}

/** Letters and digits (any script); punctuation and spaces are not. */
function _wordCharAt(s, i) {
  if (i < 0 || i >= s.length) return false;
  const c = s[i];
  const u = c.charCodeAt(0);
  return c.toLowerCase() !== c.toUpperCase() || (u >= 0x30 && u <= 0x39);
}

function _wordChar(s) {
  return s.length > 0 && _wordCharAt(s, s.length - 1);
}

function _isSpace(c) {
  return c === ' ' || c === '\t';
}

function _trimEndSpaces(s) {
  let k = s.length;
  while (k > 0 && _isSpace(s[k - 1])) k--;
  return s.substring(0, k);
}

function _trimStartSpaces(s) {
  let k = 0;
  while (k < s.length && _isSpace(s[k])) k++;
  return s.substring(k);
}

/**
 * Applies a mark's replacement with the whitespace rules of SOM §11.9.3: never
 * join two words, keep an edge space written inside a change mark after
 * punctuation and before a word, never leave a double space or a space before
 * punctuation, and a mark that was a whole line leaves no blank line. `accept`
 * names the decision the replacement comes from; null when the mark is removed
 * rather than decided.
 */
function _replaceMark(value, m, replacement0, accept = null) {
  let replacement = replacement0;
  let before = value.substring(0, m.start);
  let after = value.substring(m.end);
  if (replacement.length === 0) {
    const b0 = _trimEndSpaces(before);
    const a0 = _trimStartSpaces(after);
    const lineStart = b0.length === 0 || b0.endsWith('\n');
    const lineEnd = a0.length === 0 || a0.startsWith('\n');
    if (lineStart && lineEnd) {
      // The mark was the whole line: the line goes, and with it one of the
      // newlines around it; a blank line left doubled is merged.
      before = b0;
      after = a0;
      if (after.startsWith('\n')) {
        after = after.substring(1);
      } else if (before.endsWith('\n')) {
        before = before.substring(0, before.length - 1);
      }
      if ((before.length === 0 || before.endsWith('\n\n')) && after.startsWith('\n')) {
        after = after.substring(1);
      }
      if (after.length === 0) {
        while (before.endsWith('\n')) before = before.substring(0, before.length - 1);
      }
      return `${before}${after}`;
    }
    if (before.length > 0 && _isSpace(before[before.length - 1])) {
      if (after.length > 0 && _isSpace(after[0])) {
        after = _trimStartSpaces(after);
      } else if (
        after.length === 0 ||
        after.startsWith('\n') ||
        _CLOSING_PUNCTUATION.includes(after[0])
      ) {
        before = _trimEndSpaces(before);
      }
    } else if (
      (before.length === 0 || before.endsWith('\n')) &&
      after.length > 0 &&
      _isSpace(after[0])
    ) {
      after = _trimStartSpaces(after);
    }
    return `${before}${after}`;
  }
  // Never join two words: a mark written flush against a word keeps a space
  // on that side. An edge space written inside a change mark, beside the
  // text the decision keeps, is kept after punctuation and before a word or
  // an opening bracket.
  const [lead, trail] = accept === null ? [false, false] : _keptEdges(m, accept);
  if (
    (_wordChar(before) && _wordCharAt(replacement, 0)) ||
    (lead && before.length > 0 && _CLOSING_PUNCTUATION.includes(before[before.length - 1]))
  ) {
    replacement = ` ${replacement}`;
  }
  if (
    after.length > 0 &&
    ((_wordCharAt(replacement, replacement.length - 1) && _wordCharAt(after, 0)) ||
      (trail && (_wordCharAt(after, 0) || '(['.includes(after[0]))))
  ) {
    replacement = `${replacement} `;
  }
  return `${before}${replacement}${after}`;
}

/**
 * The punctuation no space is left before, and after which an edge space is
 * kept (SOM §11.9.3).
 */
const _CLOSING_PUNCTUATION = '.,;:!?)]}';

/** Whether `raw`, a mark's text as written between its delimiters, begins (`leading`) or ends with whitespace. */
function _wsEdge(raw, leading) {
  return raw.length > 0 && _isWs(raw[leading ? 0 : raw.length - 1]);
}

/** The edge spaces written beside the text `accept` keeps of `m`: the leading and the trailing one. */
function _keptEdges(m, accept) {
  switch (m.kind) {
    case SpecMarkKind.INSERTION:
      return accept ? [!!m.textLead, !!m.textTrail] : [false, false];
    case SpecMarkKind.DELETION:
      return accept ? [false, false] : [!!m.textLead, !!m.textTrail];
    case SpecMarkKind.SUBSTITUTION:
      return accept ? [!!m.newLead, !!m.newTrail] : [!!m.textLead, !!m.textTrail];
    default:
      return [false, false];
  }
}

function _markReplacement(m, accept) {
  switch (m.kind) {
    case SpecMarkKind.INSERTION:
      return accept ? m.text : '';
    case SpecMarkKind.DELETION:
      return accept ? '' : m.text;
    case SpecMarkKind.SUBSTITUTION:
      return accept ? m.newText : m.text;
    case SpecMarkKind.HIGHLIGHT:
      return m.text;
    default:
      return '';
  }
}

/**
 * The reserved field name under which a headline is a value of the review
 * operations ({@link SpecReviewAnnotations#setMarked}, the mark listing, the
 * decisions): a headline takes inline marks (SOM §11.9.3), named as the place
 * grammar names it (`<SECTIONID>.@headline`).
 */
const K_SPEC_HEADLINE_FIELD = '@headline';

/**
 * `value` with every inline mark accepted (`accept`) or rejected, and every
 * highlight and comment mark removed, by the rules of SOM §11.9.3. Marks in
 * code and malformed marks stay as written.
 *
 * It reads a value: a release change mark (SOM §11.9.3) is accepted or
 * rejected like any other, so the old and the new text of a value come out
 * whole. `skipReleaseChanges` makes it a decision instead, as a review takes
 * it: the release change marks stay as written (with their tokens).
 *
 * @param {string} value
 * @param {{accept: boolean, skipReleaseChanges?: boolean}} options
 * @returns {string}
 */
function applyInlineMarksText(value, options) {
  const skip = options.skipReleaseChanges ?? false;
  let v = value;
  const marks = _parse(v).marks;
  for (let k = marks.length - 1; k >= 0; k--) {
    if (skip && marks[k].release) continue;
    v = _replaceMark(v, marks[k], _markReplacement(marks[k], options.accept), options.accept);
  }
  return v;
}

/**
 * `value` with its marks decided by `decide` — true accepts, false rejects,
 * null leaves a mark — from the last up, by the whitespace rules of SOM
 * §11.9.3.
 */
function _decideWhere(value, decide) {
  if (!value.includes('{')) return value;
  let v = value;
  const marks = _parse(v).marks;
  for (let k = marks.length - 1; k >= 0; k--) {
    const accept = decide(marks[k]);
    if (accept === null) continue;
    v = _replaceMark(v, marks[k], _markReplacement(marks[k], accept), accept);
  }
  return v;
}

/**
 * Whether `value` holds a release change mark (SOM §11.9.3): an insert,
 * delete or substitute mark followed by a change-item token.
 */
function hasReleaseChangeMarks(value) {
  return value.includes('{#') && _parse(value).marks.some((m) => m.release);
}

/**
 * `value` as the release has it so far: every release change mark accepted
 * (its token removed with it), every review mark left as written.
 */
function acceptReleaseChangesText(value) {
  return _decideWhere(value, (m) => (m.release ? true : null));
}

/**
 * `value` as the release has it so far, read clean: every release change mark
 * accepted, every review mark rejected (a proposal is not the release's) — the
 * text a writer of the release compares its own with.
 */
function releaseCleanText(value) {
  return _decideWhere(value, (m) => m.release);
}

/**
 * One release change mark of a text (SOM §11.9.3), as
 * {@link releaseChangeMarksOf} reads it.
 */
class SpecReleaseChangeMark {
  constructor(
    /** An insertion, a deletion or a substitution. */
    kind,
    /**
     * The text the mark removes: a deletion's text, a substitution's old
     * text; empty for an insertion.
     */
    removed,
    /**
     * The text the mark adds: an insertion's text, a substitution's new text;
     * empty for a deletion.
     */
    added,
    /** The change items its token names, as written. */
    changeItems,
  ) {
    this.kind = kind;
    this.removed = removed;
    this.added = added;
    this.changeItems = changeItems;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      kind: this.kind,
      removed: this.removed,
      added: this.added,
      changeItems: [...this.changeItems],
    };
  }
}

/**
 * The release change marks of `value`, in order: every insert, delete or
 * substitute mark followed by a change-item token (SOM §11.9.3). Marks in code
 * and malformed marks are not read.
 */
function releaseChangeMarksOf(value) {
  if (!value.includes('{#')) return [];
  const out = [];
  for (const m of _parse(value).marks) {
    if (!m.release) continue;
    const added =
      m.kind === SpecMarkKind.INSERTION
        ? m.text
        : m.kind === SpecMarkKind.SUBSTITUTION
          ? (m.newText ?? '')
          : '';
    out.push(
      new SpecReleaseChangeMark(
        m.kind,
        m.kind === SpecMarkKind.INSERTION ? '' : m.text,
        added,
        [...m.changeItems],
      ),
    );
  }
  return out;
}

/**
 * The conflict blocks of `value` (SOM §11.9.8), in order, each its lines as
 * written joined by line breaks.
 */
function conflictBlocksOf(value) {
  if (!value.includes('X-')) return [];
  const p = _parse(value);
  return p.blocks
    .filter((b) => b.kind === SpecReviewAnnotationKind.CONFLICT)
    .map((b) => p.lines.slice(b.start, b.end + 1).join('\n'));
}

/**
 * `value` as the round began: every release change mark rejected, every review
 * mark left as written (SOM §11.9.3, the value's round original).
 */
function rejectReleaseChangesText(value) {
  return _decideWhere(value, (m) => (m.release ? false : null));
}

/**
 * `value` with every inline mark accepted (`accept`) or rejected, as accept all
 * / reject all write it (SOM §11.9.3): change comments and release change
 * marks stay, an attached comment records the outcome; every other highlight
 * and comment mark is removed. Marks in code and malformed marks stay as
 * written.
 *
 * @param {string} value
 * @param {{accept: boolean}} options
 * @returns {string}
 */
function decideAllMarksText(value, { accept }) {
  const marks = _parse(value).marks;
  let v = value;
  for (let k = marks.length - 1; k >= 0; k--) {
    if (marks[k].quote !== null || marks[k].release) continue;
    v = _decideMark(v, marks, k, accept);
  }
  return v;
}

/** `value` with the mark `k` of `marks` decided; a change's attached comment records the outcome (SOM §11.9.3). */
function _decideMark(value, marks, k, accept) {
  const m = marks[k];
  let v = value;
  const ci = m.commentIndex;
  if (ci !== null) v = _recordOutcome(v, marks[ci].quote, accept);
  return _replaceMark(v, m, _markReplacement(m, accept), accept);
}

/**
 * `value` with the outcome written into the quote `q`: everything from its
 * closing delimiter to its `]` becomes ` | accepted]` or ` | rejected]`.
 */
function _recordOutcome(value, q, accept) {
  return (
    `${value.substring(0, q.delimEnd)} | ${accept ? 'accepted' : 'rejected'}]` +
    value.substring(q.end)
  );
}

/**
 * Why a review does not decide the release change mark `what` names, as the
 * refusal says.
 */
function _releaseRefusal(what, items) {
  return (
    `${what} is a release change mark of ${items.join(',')}: a review does not ` +
    "decide it; it is removed, its change kept, at the round's end " +
    '(SOM §11.9.3)'
  );
}

/** The trimmed `text` of an inline comment, refused when it is empty or holds a mark delimiter or a blank line. */
function _checkInlineComment(text) {
  const t = text.trim();
  if (t.length === 0) {
    throw new SpecReviewAnnotationError('a comment needs text');
  }
  if ([..._OPENERS, '<<}'].some((d) => t.includes(d)) || /\n[ \t\r]*\n/.test(t)) {
    throw new SpecReviewAnnotationError('a comment cannot hold a mark delimiter or a blank line');
  }
  return t;
}

/** The whitespace of the change-comment anchors (SOM §11.9.3). */
function _isAnchorSpace(c) {
  return c === ' ' || c === '\t' || c === '\r' || c === '\n';
}

function _nonSpaceCount(s) {
  let n = 0;
  for (let i = 0; i < s.length; i++) {
    if (!_isAnchorSpace(s[i])) n++;
  }
  return n;
}

/** Refuses an author that is not a member id (SOM §11.9.8). */
function _checkAuthor(author) {
  if (author != null && !_MEMBER_ID.test(author)) {
    throw new SpecReviewAnnotationError(
      `"${author}" is not a member id (lowercase letters, digits and _)`,
    );
  }
}

/**
 * `after` (a value just written as marks) with an attribution token on every
 * change mark it lacks one on (SOM §11.9.10): the token of the same change in
 * `before` (same kind, old and new text; each used once, in order) when
 * `before` held it, else a new one with `author` and `time`.
 *
 * @param {string} before
 * @param {string} after
 * @param {string|null} author
 * @param {string} time
 * @returns {string}
 */
function _stampMarks(before, after, author, time) {
  const key = (m) =>
    `${m.kind}\u0000${_markReplacement(m, false)}\u0000${_markReplacement(m, true)}`;
  const old = _parse(before)
    .marks.filter((m) => _isChangeMark(m.kind))
    .map((m) => [key(m), before.substring(m.bodyEnd, m.attrEnd)]);
  const used = old.map(() => false);
  const fresh = formatAttributionToken(author != null ? [author] : [], [], time);
  const inserts = [];
  for (const m of _parse(after).marks) {
    if (!_isChangeMark(m.kind) || m.attrEnd > m.bodyEnd) continue;
    const k = key(m);
    let token = fresh;
    for (let i = 0; i < old.length; i++) {
      if (!used[i] && old[i][0] === k) {
        used[i] = true;
        token = old[i][1];
        break;
      }
    }
    if (token.length > 0) inserts.push([m.bodyEnd, token]);
  }
  let v = after;
  for (let i = inserts.length - 1; i >= 0; i--) {
    const [at, token] = inserts[i];
    v = `${v.substring(0, at)}${token}${v.substring(at)}`;
  }
  return v;
}

/**
 * `setMarked` with the value's change comments kept (SOM §11.9.3): taken out
 * of the original, then written back where their anchor falls.
 *
 * @param {string} current
 * @param {string} text
 * @returns {SpecMarkedChange}
 */
function _markKeepingChangeComments(current, text) {
  // 1. The original: every mark rejected except the change comments.
  let original = current;
  const marks = _parse(current).marks;
  for (let k = marks.length - 1; k >= 0; k--) {
    if (marks[k].quote !== null) continue;
    original = _replaceMark(original, marks[k], _markReplacement(marks[k], false), false);
  }
  // 2. Each change comment's markup, anchor and leading space.
  const kept = _parse(original).marks.filter((m) => m.quote !== null);
  const anchors = [];
  let counted = 0;
  let from = 0;
  for (const m of kept) {
    counted += _nonSpaceCount(original.substring(from, m.start));
    from = m.end;
    anchors.push([
      original.substring(m.start, m.end),
      counted,
      m.start > 0 && _isBlankChar(original[m.start - 1]),
    ]);
  }
  // 3. Removed, compared.
  let base = original;
  for (let k = kept.length - 1; k >= 0; k--) {
    base = _replaceMark(base, kept[k], '');
  }
  const result = markChangeText(base, text);
  if (anchors.length === 0) return result;
  // 4. Written back where k non-whitespace characters have passed.
  const r = result.text;
  const rm = _parse(r).marks;
  const at = anchors.map((a) => _placeAfter(r, rm, a[1]));
  let out = r;
  for (let j = anchors.length - 1; j >= 0; j--) {
    const [markup, , space] = anchors[j];
    out = `${out.substring(0, at[j])}${space ? ' ' : ''}${markup}${out.substring(at[j])}`;
  }
  return new SpecMarkedChange(out, { exact: result.exact });
}

/**
 * The offset in `r` (whose marks are `rm`) where `k` non-whitespace characters
 * of its original have passed (SOM §11.9.3, the change-comment anchors): text
 * outside marks counts, and so does the old text of a deletion or
 * substitution; an insertion counts nothing. A position inside a mark moves to
 * the mark's end; the end of `r` when the count never reaches `k`.
 */
function _placeAfter(r, rm, k) {
  if (k === 0) return 0;
  let n = 0;
  let i = 0;
  let mi = 0;
  while (i < r.length) {
    if (mi < rm.length && rm[mi].start === i) {
      const m = rm[mi++];
      n += m.kind === SpecMarkKind.INSERTION ? 0 : _nonSpaceCount(m.text);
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

/**
 * How many review annotations `value` holds: its comment, question and
 * conflict blocks plus its inline marks (SOM §11.9).
 *
 * @param {string} value
 * @returns {number}
 */
function countAnnotationsText(value) {
  const p = _parse(value);
  return p.blocks.length + p.marks.length;
}

/**
 * The malformed review annotations of `value` (SOM §11.9.3), one message each;
 * empty when every block and mark is well formed. What a merge back (SOM
 * §11.10) checks a merged value against.
 *
 * @param {string} value
 * @returns {string[]}
 */
function annotationIssuesText(value) {
  const p = _parse(value);
  return [...p.malformed, ...p.tokenIssues.map((t) => t[1])];
}

/**
 * `value` without its comment, question and conflict blocks; its inline marks
 * stay as written. Two values that differ only in their blocks — an answer
 * written, a comment added — are equal here: what the release write path
 * takes for no change of the specification (an annotation is review state,
 * SOM §11.9.5).
 */
function removeAnnotationBlocksText(value) {
  let v = value;
  for (;;) {
    const p = _parse(v);
    if (p.blocks.length === 0) return v;
    const b = p.blocks[p.blocks.length - 1];
    v = _removeLines(v, b.start, b.end);
  }
}

/**
 * `value` with its comment, question and conflict blocks replaced, in order,
 * by those of `blocksFrom`; null when the two hold a different number of
 * blocks. The text between the blocks stays `value`'s: an answer written in
 * `blocksFrom` taken over plainly, its other edits left out.
 */
function replaceAnnotationBlocksText(value, blocksFrom) {
  const mine = _parse(value);
  const theirs = _parse(blocksFrom);
  if (mine.blocks.length !== theirs.blocks.length) return null;
  const lines = [...mine.lines];
  for (let k = mine.blocks.length - 1; k >= 0; k--) {
    const b = mine.blocks[k];
    const o = theirs.blocks[k];
    lines.splice(b.start, b.end - b.start + 1, ...theirs.lines.slice(o.start, o.end + 1));
  }
  return lines.join('\n');
}

/**
 * `value` without any comment block, question block or inline mark (every mark
 * accepted). Plain quotes and code stay.
 *
 * @param {string} value
 * @returns {string}
 */
function stripAnnotationsText(value) {
  let v = value;
  // Blocks, from the last up, so earlier line numbers stay valid.
  for (;;) {
    const p = _parse(v);
    if (p.blocks.length === 0) break;
    const b = p.blocks[p.blocks.length - 1];
    v = _removeLines(v, b.start, b.end);
  }
  for (;;) {
    const p = _parse(v);
    if (p.marks.length === 0) break;
    const m = p.marks[p.marks.length - 1];
    v = _replaceMark(v, m, _markReplacement(m, true), true);
  }
  return v;
}

// ---------------------------------------------------------------------------
// Team reviews (SOM §11.9.8): individual answers and applying conflicts.
// ---------------------------------------------------------------------------

/** Whether an answer carries anything beyond an option letter (SOM §11.9.8). */
function _isCommentedAnswer(answer, options) {
  const letter = _leadingLetter(answer);
  if (letter === null) return true;
  const t = answer.trimStart();
  const bold = t.startsWith('**(') && t.substring(4, 7) === ')**';
  const rest = t.substring(bold ? 7 : t.startsWith('**') ? 2 + 3 : 3).trim();
  if (rest.length === 0) return false;
  const option = options.find((o) => o.letter === letter);
  return option === undefined || rest !== option.text;
}

/** The lines of one individual-answer entry. */
function _individualAnswerLines(members, answer, changedAt = null) {
  const a = answer.split('\n');
  const who = [...members, ...(changedAt !== null ? [changedAt] : [])].join(', ');
  return [`> **Answer (${who}):** ${a[0]}`.trimEnd(), ..._quoted(a.slice(1))];
}

/**
 * `value` with member `member`'s individual answer to question `q` set to
 * `answer` (SOM §11.9.8): the member leaves the line it was on (a line left
 * empty goes); a non-empty answer that is not commented joins the line whose
 * answer is identical and not commented, at its end, and otherwise gets a new
 * line after the last individual answer. The first individual answer opens the
 * run before the team's `**Answer:**`, with a `>` line between run and team
 * answer, and a run left empty takes that line with it. Entries left alone
 * keep their bytes.
 */
function _setIndividualAnswer(value, q, member, answer, changedAt = null) {
  const lines = value.split('\n');
  // An entry's `lines` are its verbatim lines, or null once it must be rewritten.
  const entries = q.answers.map((a) => ({
    members: a.members.slice(),
    answer: a.answer,
    lines: lines.slice(a.line, a.end + 1),
    changedAt: a.changedAt,
  }));
  for (const e of entries) {
    const at = e.members.indexOf(member);
    if (at >= 0) {
      e.members.splice(at, 1);
      e.lines = null;
    }
  }
  const kept = entries.filter((e) => e.members.length > 0);
  const text = answer.trim();
  if (text.length > 0) {
    const join = _isCommentedAnswer(text, q.options)
      ? undefined
      : kept.find(
          (e) =>
            e.answer === text &&
            e.changedAt === changedAt &&
            !_isCommentedAnswer(e.answer, q.options),
        );
    if (join !== undefined) {
      join.members.push(member);
      join.lines = null;
    } else {
      kept.push({ members: [member], answer: text, lines: null, changedAt });
    }
  }
  const run = kept.flatMap(
    (e) => e.lines ?? _individualAnswerLines(e.members, e.answer, e.changedAt),
  );
  if (q.answers.length > 0) {
    const from = q.answers[0].line;
    let to = q.answers[q.answers.length - 1].end;
    // A run left empty takes its separating `>` line with it.
    if (run.length === 0 && to + 1 < lines.length && _inner(lines[to + 1]).trim().length === 0) {
      to++;
    }
    lines.splice(from, to - from + 1, ...run);
  } else if (run.length > 0) {
    if (q.answerLine !== null) {
      lines.splice(q.answerLine, 0, ...run, '>');
    } else {
      let last = q.regionEnd;
      while (last > q.header && _inner(lines[last]).trim().length === 0) last--;
      lines.splice(last + 1, 0, '>', ...run);
    }
  }
  return lines.join('\n');
}

/** Topics of the structural conflicts a merge writes (SOM §11.9.9); their decisions are not text. */
const _STRUCTURAL_TOPICS = new Set(['Item removed', 'Item moved', 'Headline changed']);

/** The text a conflict's decision chooses: the base, an alternative, or the rewritten text. */
function _chosenText(c) {
  const letter = _decisionLetter(c.decision);
  if (letter === 'base') return c.base ?? '';
  if (letter !== null) return c.alternatives.find((a) => a.letter === letter).text;
  return c.decision;
}

/** The text paragraphs (no annotation block) of a parsed value, as `[first, last]` lines. */
function _textParagraphs(p) {
  return _paragraphs(p.lines, p.code).filter(([s]) => !p.blocks.some((b) => b.start === s));
}

/** `value` with the lines `[s, e]` replaced by `text`. */
function _replaceLines(value, s, e, text) {
  const lines = value.split('\n');
  lines.splice(s, e - s + 1, ...text.split('\n'));
  return lines.join('\n');
}

/**
 * `value` with the text paragraph directly before block `b` (annotation
 * blocks between them skipped) replaced by `text`; with none, `text` goes
 * before the block.
 */
function _replaceParagraphBefore(value, b, text) {
  const before = _textParagraphs(_parse(value)).filter(([, e]) => e < b.start);
  if (before.length === 0) return _insertAfterLine(value, b.start - 1, text.split('\n'));
  const [s, e] = before[before.length - 1];
  return _replaceLines(value, s, e, text);
}

/**
 * `value` with the run of text paragraphs directly before block `b` — a
 * whole-value unit (SOM §11.9.9) — replaced by `text`.
 */
function _replaceTextRun(value, b, text) {
  const p = _parse(value);
  const paras = _paragraphs(p.lines, p.code).filter(([, e]) => e < b.start);
  let k = paras.length;
  while (k > 0 && !p.blocks.some((x) => x.start === paras[k - 1][0])) k--;
  const run = paras.slice(k);
  if (run.length === 0) return _insertAfterLine(value, b.start - 1, text.split('\n'));
  return _replaceLines(value, run[0][0], run[run.length - 1][1], text);
}

// ---------------------------------------------------------------------------
// Document level.
// ---------------------------------------------------------------------------

/** {@link specNormalizeValueMarkdown}, required where it is used. */
function _normalizeValueMarkdown(text) {
  return require('./spec_value_markdown').specNormalizeValueMarkdown(text);
}

/**
 * The annotations of a document, and the operations that edit them (SOM
 * §11.9). Values are visited in a fixed order — content paths sorted, then form
 * paths sorted with their field names sorted — so "document order" is the same
 * in every runtime.
 */
/** Whether `kind` is a change a reviewer proposes: an insertion, a deletion or a substitution. */
function _isChangeKind(kind) {
  return (
    kind === SpecMarkKind.INSERTION ||
    kind === SpecMarkKind.DELETION ||
    kind === SpecMarkKind.SUBSTITUTION
  );
}

/** A value of `doc`: content (`field` null), the headline (`K_SPEC_HEADLINE_FIELD`) or a form field. */
function _getOn(doc, path, field) {
  const v =
    field === null
      ? doc.content(path)
      : field === K_SPEC_HEADLINE_FIELD
        ? doc.headline(path)
        : doc.formField(path, field);
  return v ?? '';
}

function _setOn(doc, path, field, text) {
  if (field === null) {
    doc.setContent(path, text);
  } else if (field === K_SPEC_HEADLINE_FIELD) {
    doc.setHeadline(path, text);
  } else {
    doc.setFormField(path, field, text);
  }
}

class SpecReviewAnnotations {
  /**
   * @param {import('./spec_document').SpecDocument} doc
   * @param {{qualifier?: string|null}} [options] `qualifier`: the document's id
   *   or name, written in front of a comment id cited outside the document
   *   (`SBP` → `SBP C-12`); null for bare ids.
   * @param {{clock?: (() => string)|null}} [options] `clock`: fixes the change
   *   time the writes record when no `at` is passed (SOM §11.9.10; the
   *   conformance drivers pass a fixed one); null: the system clock in the
   *   writer's offset.
   * @param {{model?: import('./spec_model').SpecModel|null}} [options]
   *   `model`: the document's model, when known — {@link setMarked} and
   *   {@link markAgainst} then compare and write a Markdown value in its
   *   canonical form (SOM §11.3, *Markdown inside a value*), so a
   *   reformatting is no change mark; null: every value as written.
   * @param {{changeWriter?: import('./release/spec_change_marks').SpecChangeWriter|null}} [options]
   *   `changeWriter`: a release in work — {@link setMarked} and
   *   {@link markAgainst} write release change marks through it, and an
   *   accepted proposal becomes a release change mark (SOM §11.9.3).
   */
  constructor(doc, { qualifier = null, clock = null, model = null, changeWriter = null } = {}) {
    /** The document. */
    this.doc = doc;
    /** The qualifier written in front of a cited comment id, or null. */
    this.qualifier = qualifier;
    /** The clock the write operations take a change time from, or null. */
    this.clock = clock;
    /** The document's model, or null. */
    this.model = model;
    /** The write path of a release in work, or null. */
    this.changeWriter = changeWriter;
    this._reflectionCache = null;
  }

  /** Whether the value at `path` / `field` is Markdown in {@link model}. */
  _isMarkdown(path, field) {
    if (this.model === null) return false;
    // Required here: spec_value_markdown reads the reflection, loaded late.
    const { SpecReflection } = require('./spec_reflection');
    const { specValueIsMarkdown } = require('./spec_value_markdown');
    this._reflectionCache ??= new SpecReflection(this.model);
    return specValueIsMarkdown(this._reflectionCache, path, field);
  }

  /** The change time a write records: `at` normalized, else the clock's. */
  _time(at) {
    if (at != null) return normalizeReviewTime(at);
    return this.clock != null ? this.clock() : systemReviewTime();
  }

  /**
   * Every value as `[path, field or null, text]`, in document order: content,
   * form fields, then the headlines that hold an inline mark, under the
   * reserved field {@link K_SPEC_HEADLINE_FIELD} (SOM §11.9.3). A headline
   * without a mark is no value here, so a document's revision is what it was
   * before headlines could be marked.
   */
  _values() {
    const out = [];
    for (const path of Array.from(this.doc.contentPaths).sort()) {
      out.push([path, null, this.doc.content(path) ?? '']);
    }
    for (const path of Array.from(this.doc.formPaths).sort()) {
      for (const f of Array.from(this.doc.formFieldNames(path)).sort()) {
        out.push([path, f, this.doc.formField(path, f) ?? '']);
      }
    }
    for (const path of Array.from(this.doc.headlinePaths).sort()) {
      const text = this.doc.headline(path) ?? '';
      if (text.includes('{') && _parse(text).marks.length > 0) {
        out.push([path, K_SPEC_HEADLINE_FIELD, text]);
      }
    }
    return out;
  }

  _get(path, field) {
    return (
      (field === K_SPEC_HEADLINE_FIELD
        ? this.doc.headline(path)
        : field == null
          ? this.doc.content(path)
          : this.doc.formField(path, field)) ?? ''
    );
  }

  _set(path, field, value) {
    if (field === K_SPEC_HEADLINE_FIELD) {
      this.doc.setHeadline(path, value);
    } else if (field == null) {
      this.doc.setContent(path, value);
    } else {
      this.doc.setFormField(path, field, value);
    }
  }

  /**
   * `value` as it is written at `path` / `field`: an embedded member of a
   * bound document canonically (`SpecEmbeddedBinding.canonical`); `null`, with
   * the refusal added to `refused`, when it does not read or pass.
   */
  _writable(
    path,
    field,
    value,
    refused,
  ) {
    const binding = this.doc.embeddedBinding;
    if (field !== null || value === '' || binding === null || binding.contentAt(path) === null) {
      return value;
    }
    try {
      return binding.canonical(this.doc, path, value);
    } catch (e) {
      if (!(e instanceof SpecEmbeddedException)) throw e;
      refused.push(new SpecMarkRefusal({ path, code: e.code, message: e.message }));
      return null;
    }
  }

  /** A headline is one line: it takes inline marks, never a block. */
  _refuseBlockIn(field) {
    if (field === K_SPEC_HEADLINE_FIELD) {
      throw new SpecReviewAnnotationError(
        'a headline takes inline marks only, not a comment or question block',
      );
    }
  }

  /** Every annotation, in document order. @returns {SpecReviewAnnotation[]} */
  list() {
    const out = [];
    for (const [path, field, text] of this._values()) {
      out.push(..._annotationsOf(_parse(text), path, field, this.qualifier));
    }
    return out;
  }

  /** The counts a report needs. @returns {SpecReviewAnnotationCounts} */
  counts() {
    let q = 0;
    let open = 0;
    let unresolved = 0;
    let c = 0;
    let m = 0;
    let x = 0;
    let openX = 0;
    for (const a of this.list()) {
      if (a.kind === SpecReviewAnnotationKind.QUESTION) {
        q++;
        if (a.open) open++;
        if (a.unresolved) unresolved++;
      } else if (a.kind === SpecReviewAnnotationKind.COMMENT) {
        c++;
      } else if (a.kind === SpecReviewAnnotationKind.CONFLICT) {
        x++;
        if (a.open) openX++;
      } else {
        m++;
      }
    }
    return new SpecReviewAnnotationCounts({
      questions: q,
      openQuestions: open,
      answeredQuestions: q - open,
      comments: c,
      marks: m,
      unresolvedQuestions: unresolved,
      conflicts: x,
      openConflicts: openX,
    });
  }

  _highestCommentNumber() {
    let high = 0;
    for (const a of this.list()) {
      if (a.kind === SpecReviewAnnotationKind.COMMENT && a.id != null) {
        const n = parseInt(a.id.substring(2), 10);
        if (n > high) high = n;
      }
    }
    return high;
  }

  /**
   * The id the next comment gets: `C-<n>`, n = the highest number in the
   * document (or `floor`, when higher) plus one. Writes nothing.
   *
   * @param {{floor?: number}} [options]
   * @returns {string}
   */
  nextCommentId({ floor = 0 } = {}) {
    const high = this._highestCommentNumber();
    return `C-${(high > floor ? high : floor) + 1}`;
  }

  /**
   * Gives every comment without an id the next one, in document order, and
   * returns the ids assigned. Nothing else changes.
   *
   * @param {{floor?: number}} [options]
   * @returns {string[]}
   */
  assignCommentIds({ floor = 0 } = {}) {
    const high = this._highestCommentNumber();
    let next = (high > floor ? high : floor) + 1;
    const assigned = [];
    for (const [path, field, text] of this._values()) {
      const p = _parse(text);
      const bare = p.comments.filter((c) => c.id == null);
      if (bare.length === 0) continue;
      const lines = text.split('\n');
      for (const c of bare) {
        const id = `C-${next++}`;
        assigned.push(id);
        const raw = lines[c.block.start];
        const at = c.markerEnd;
        if (at < raw.length && raw[at] === ' ') {
          lines[c.block.start] = `${raw.substring(0, at + 1)}**${id}** ${raw.substring(at + 1)}`;
        } else if (at >= raw.length) {
          lines[c.block.start] = `${raw} **${id}**`;
        } else {
          lines[c.block.start] = `${raw.substring(0, at)} **${id}** ${raw.substring(at)}`;
        }
      }
      this._set(path, field, lines.join('\n'));
    }
    return assigned;
  }

  /**
   * Inserts a comment block after paragraph `afterParagraph` (0-based; -1: at
   * the start) of the value at `path` / `field`, and returns its id — `id`
   * when given, else the next free one.
   *
   * @param {{path: string, field?: string|null, afterParagraph: number,
   *   text: string, author?: string|null, id?: string|null,
   *   at?: string|null}} options
   * @returns {string}
   */
  insertComment({ path, field = null, afterParagraph, text, author = null, id = null, at = null }) {
    const time = this._time(at);
    const cid = id ?? this.nextCommentId();
    this._refuseBlockIn(field);
    const value = this._get(path, field);
    const end = this._paragraphLastLine(value, afterParagraph);
    this._set(
      path,
      field,
      _insertAfterLine(value, end, formatCommentBlock({ id: cid, text, author, changedAt: time })),
    );
    return cid;
  }

  /**
   * Inserts a question block after paragraph `afterParagraph` (0-based; -1: at
   * the start) of the value at `path` / `field`; its header carries the time
   * `at` or the clock's (SOM §11.9.10).
   *
   * @param {{path: string, field?: string|null, afterParagraph: number,
   *   question: SpecQuestionDraft, at?: string|null}} options
   */
  insertQuestion({ path, field = null, afterParagraph, question, at = null }) {
    const time = this._time(at);
    this._refuseBlockIn(field);
    const value = this._get(path, field);
    const end = this._paragraphLastLine(value, afterParagraph);
    this._set(path, field, _insertAfterLine(value, end, formatQuestionBlock(question, time)));
  }

  /**
   * Inserts a question block directly after the comment `commentId`; its
   * header carries the time `at` or the clock's (SOM §11.9.10).
   *
   * @param {string} commentId
   * @param {SpecQuestionDraft} question
   * @param {{at?: string|null}} [options]
   */
  insertQuestionAfterComment(commentId, question, { at = null } = {}) {
    const time = this._time(at);
    const [path, field, text, c] = this._findComment(commentId);
    this._set(path, field, _insertAfterLine(text, c.block.end, formatQuestionBlock(question, time)));
  }

  /**
   * Writes `answer` as the question's team answer, `**Answer (<time>):**` with
   * the time `at` or the clock's (SOM §11.9.10); empty reopens it as
   * `**Answer:**`. With `author`, writes that member's individual answer instead, grouped and
   * placed by the rules of SOM §11.9.8 (empty: only takes the member out); an
   * author that is not a member id is refused.
   *
   * @param {string} questionId
   * @param {string} answer
   * @param {{author?: string|null, at?: string|null}} [options]
   */
  setAnswer(questionId, answer, { author = null, at = null } = {}) {
    if (author != null && !_MEMBER_ID.test(author)) {
      throw new SpecReviewAnnotationError(
        `"${author}" is not a member id (lowercase letters, digits and _)`,
      );
    }
    const [path, field, text, , q] = this._findQuestion(questionId);
    if (author != null) {
      const time = answer.trim().length === 0 ? null : this._time(at);
      this._set(path, field, _setIndividualAnswer(text, q, author, answer, time));
      return;
    }
    const lines = text.split('\n');
    const a = answer.split('\n');
    const written =
      answer.length === 0
        ? [`> ${_ANSWER_LABEL}`]
        : [`> **Answer (${this._time(at)}):** ${a[0]}`, ..._quoted(a.slice(1))];
    // The answer runs to the region's last non-empty line.
    let last = q.regionEnd;
    while (last > q.header && _inner(lines[last]).trim().length === 0) {
      last--;
    }
    if (q.answerLine !== null) {
      const from = q.answerLine;
      const to = last < from ? from : last;
      lines.splice(from, to - from + 1, ...written);
    } else {
      lines.splice(last + 1, 0, '>', ...written);
    }
    this._set(path, field, lines.join('\n'));
  }

  /** Replaces a comment's text; its marker, id and author stay as written. */
  editComment(commentId, text, { at = null } = {}) {
    const time = this._time(at);
    const [path, field, value, c] = this._findComment(commentId);
    const lines = value.split('\n');
    const t = text.split('\n');
    const who = _authorAndTime(c.author, time);
    const block = [
      `${c.beforeAuthor.trimEnd()} (${who}): ${t[0]}`.trimEnd(),
      ..._quoted(t.slice(1)),
    ];
    lines.splice(c.block.start, c.block.end - c.block.start + 1, ...block);
    this._set(path, field, lines.join('\n'));
  }

  /**
   * Removes one comment or question by id (a qualified comment id, `SBP C-12`,
   * is accepted). A question of a combined block takes only its own lines; the
   * block goes when its last question does.
   */
  resolve(id) {
    const bare = id.includes(' ') ? id.split(' ').pop() : id;
    if (bare.startsWith('C-')) {
      const [path, field, value, c] = this._findComment(bare);
      this._set(path, field, _removeLines(value, c.block.start, c.block.end));
      return;
    }
    const [path, field, value, b, q] = this._findQuestion(bare);
    if (b.questions.length === 1) {
      this._set(path, field, _removeLines(value, b.start, b.end));
      return;
    }
    const lines = value.split('\n');
    lines.splice(q.header, q.regionEnd - q.header + 1);
    // A last question leaves the separator `>` lines of the one before it.
    let end = b.end - (q.regionEnd - q.header + 1);
    while (end > b.start && _inner(lines[end]).trim().length === 0) {
      lines.splice(end, 1);
      end--;
    }
    this._set(path, field, lines.join('\n'));
  }

  /**
   * Accepts (`accept`) or rejects the inline mark `index` (0-based among the
   * marks of the value at `path` / `field`).
   *
   * @param {{path: string, field?: string|null, index: number, accept?: boolean}} options
   */
  applyMark({ path, field = null, index, accept = true }) {
    const value = this._get(path, field);
    const marks = _parse(value).marks;
    if (index < 0 || index >= marks.length) {
      throw new SpecReviewAnnotationError(
        `no inline mark ${index} at ${path}${field == null ? '' : ` / ${field}`}`,
      );
    }
    if (marks[index].release) {
      throw new SpecReviewAnnotationError(
        _releaseRefusal(
          `mark ${index} at ${path}${field === null ? '' : ` / ${field}`}`,
          marks[index].changeItems,
        ),
      );
    }
    this._set(path, field, _decideMark(value, marks, index, accept));
  }

  /**
   * The revision the mark ids are stable for: FNV-1a 64-bit over the UTF-8 of
   * every value in document order (path, NUL, field or empty, NUL, text, NUL),
   * as 16 lower-case hex digits. Any change to a value changes it.
   *
   * @returns {string}
   */
  revision() {
    const prime = 0x100000001b3n;
    const mask = 0xffffffffffffffffn;
    let h = 0xcbf29ce484222325n;
    const enc = new TextEncoder();
    const add = (s) => {
      for (const b of enc.encode(s)) {
        h = ((h ^ BigInt(b)) * prime) & mask;
      }
      h = (h * prime) & mask;
    };
    for (const [path, field, text] of this._values()) {
      add(path);
      add(field ?? '');
      add(text);
    }
    return h.toString(16).padStart(16, '0');
  }

  static _under(path, under) {
    return under == null || path === under || path.startsWith(`${under}/`);
  }

  /**
   * Every inline mark of the document, or of the subtree at `path`, in document
   * order.
   *
   * @param {{path?: string|null}} [options]
   * @returns {SpecMarkEntry[]}
   */
  listMarks({ path = null } = {}) {
    const out = [];
    let n = 0;
    for (const [vpath, field, text] of this._values()) {
      const p = _parse(text);
      const paras = _paragraphs(p.lines, p.code);
      const first = n + 1;
      for (const m of p.marks) {
        const id = `M-${++n}`;
        if (!SpecReviewAnnotations._under(vpath, path)) continue;
        const para = paras.find((r) => r[0] <= m.line && m.line <= r[1]) ?? [m.line, m.line];
        out.push(
          new SpecMarkEntry({
            id,
            path: vpath,
            field,
            line: m.line,
            markKind: m.kind,
            oldText: _markReplacement(m, false),
            newText: _markReplacement(m, true),
            comment: m.quote !== null ? m.quote.comment : m.comment,
            markup: text.substring(m.start, m.end),
            context: p.lines.slice(para[0], para[1] + 1).join('\n'),
            authors: m.authors,
            votes: m.votes,
            quotedChange: m.quote !== null ? _quoteJson(m.quote) : null,
            commentId: m.commentIndex === null ? null : `M-${first + m.commentIndex}`,
            changeId: m.changeIndex === null ? null : `M-${first + m.changeIndex}`,
            changedAt: m.changedAt,
            releaseChange: m.release,
            changeItems: m.changeItems,
          }),
        );
      }
    }
    return out;
  }

  /** Applies `decide(id, mark)` to every mark in the subtree `under` (null: all), one write per value. */
  _applyMarks(
    decide,
    under = null,
    skipReleaseChanges = false,
  ) {
    const applied = [];
    const issues = [];
    const refused = [];
    const skipped = [];
    let n = 0;
    for (const [path, field, text] of this._values()) {
      const p = _parse(text);
      const ids = p.marks.map(() => `M-${++n}`);
      if (!SpecReviewAnnotations._under(path, under)) continue;
      for (const [line, issue] of p.markIssues) {
        issues.push(new SpecMarkIssue({ path, field, line, issue }));
      }
      if (skipReleaseChanges) {
        for (let k = 0; k < p.marks.length; k++) {
          const m = p.marks[k];
          if (!m.release) continue;
          skipped.push(
            new SpecMarkSkip({
              id: ids[k],
              path,
              field,
              line: m.line,
              markKind: m.kind,
              changeItems: m.changeItems,
              markup: text.substring(m.start, m.end),
            }),
          );
        }
      }
      let v = text;
      const outcomes = [];
      const decided = p.marks.map((m, k) => decide(ids[k], m));
      const isDecided = (k) => decided[k] != null && decided[k] !== SpecMarkDecision.LEAVE;
      for (let k = p.marks.length - 1; k >= 0; k--) {
        if (!isDecided(k)) continue;
        const d = decided[k];
        const m = p.marks[k];
        const repl = _markReplacement(m, d === SpecMarkDecision.ACCEPT);
        const ci = m.commentIndex;
        if (ci !== null && !isDecided(ci)) {
          v = _recordOutcome(v, p.marks[ci].quote, d === SpecMarkDecision.ACCEPT);
        }
        outcomes.unshift(
          new SpecMarkOutcome({
            id: ids[k],
            path,
            field,
            line: m.line,
            markKind: m.kind,
            decision: d,
            markup: text.substring(m.start, m.end),
            result: repl,
          }),
        );
        v = _replaceMark(v, m, repl, d === SpecMarkDecision.ACCEPT);
      }
      if (v !== text) {
        const written = this._writable(path, field, v, refused);
        if (written === null) continue;
        this._set(path, field, written);
      }
      applied.push(...outcomes);
    }
    return new SpecMarkReport({ applied, malformed: issues, refused, skipped });
  }

  /**
   * Applies one decision per named mark in one write. Refused — nothing
   * changes — when the document is no longer at `revision`, or when a decision
   * names a mark that does not exist. Marks not named, and marks decided
   * `leave`, stay.
   *
   * @param {Object<string, string>|Map<string, string>} decisions mark id →
   *   {@link SpecMarkDecision} value
   * @param {{revision: string}} options
   * @returns {SpecMarkReport}
   */
  decideMarks(decisions, { revision }) {
    const map = decisions instanceof Map ? decisions : new Map(Object.entries(decisions));
    const current = this.revision();
    if (revision !== current) {
      throw new SpecReviewAnnotationError(
        `the document changed since revision ${revision} (now ${current}); list the marks again`,
      );
    }
    const known = new Map(this.listMarks().map((m) => [m.id, m]));
    const values = Object.values(SpecMarkDecision);
    for (const [id, d] of map) {
      const m = known.get(id);
      if (m === undefined) {
        throw new SpecReviewAnnotationError(`no inline mark ${id} in the document`);
      }
      if (m.releaseChange && d !== SpecMarkDecision.LEAVE) {
        throw new SpecReviewAnnotationError(_releaseRefusal(id, m.changeItems));
      }
      if (!values.includes(d)) {
        throw new SpecReviewAnnotationError(`unknown mark decision ${d} for ${id}`);
      }
    }
    const writer = this.changeWriter;
    if (writer !== null) return this._decideWithWriter(map, writer);
    return this._applyMarks((id) => map.get(id));
  }

  /**
   * `decisions` in a release in work (SOM §11.9.3, *Release change marks*):
   * an accepted change proposal becomes a release change mark through
   * `writer`. The proposal is rejected, then its value is written through the
   * writer as it reads with the proposal accepted — every other proposal
   * rejected, the release's own marks accepted — so the writer marks it
   * against the round original, keeps the other proposals and records the
   * section's heading change ids. Every other decision (a rejection, a
   * comment or highlight removed) is applied as without a writer. With
   * `skipReleaseChanges` the release change marks are reported as skipped.
   */
  _decideWithWriter(
    decisions,
    writer,
    under = null,
    skipReleaseChanges = false,
  ) {
    const marks = this.listMarks();
    const byId = new Map(marks.map((m) => [m.id, m]));
    const plain = new Map();
    const accepted = new Map();
    for (const [id, d] of decisions) {
      const m = byId.get(id);
      if (d === SpecMarkDecision.ACCEPT && _isChangeKind(m.markKind) && !m.releaseChange) {
        const key = `${m.path}\u0000${m.field ?? ''}`;
        let at = accepted.get(key);
        if (at === undefined) {
          at = { path: m.path, field: m.field, ids: new Set() };
          accepted.set(key, at);
        }
        at.ids.add(id);
        plain.set(id, SpecMarkDecision.REJECT);
      } else {
        plain.set(id, d);
      }
    }
    // What each value reads with its accepted proposals taken, on a scratch
    // copy of the value, before anything changes.
    const targets = [];
    for (const { path, field, ids } of accepted.values()) {
      const { SpecDocument } = require('./spec_document');
      const scratch = new SpecDocument();
      _setOn(scratch, path, field, _getOn(this.doc, path, field));
      const own = marks.filter((m) => m.path === path && m.field === field);
      const local = new SpecReviewAnnotations(scratch);
      const localMarks = local.listMarks();
      const take = new Map();
      for (let k = 0; k < own.length; k++) {
        take.set(
          localMarks[k].id,
          ids.has(own[k].id) ? SpecMarkDecision.ACCEPT : SpecMarkDecision.LEAVE,
        );
      }
      local.decideMarks(take, { revision: local.revision() });
      targets.push([path, field, releaseCleanText(_getOn(scratch, path, field))]);
    }
    const report = this._applyMarks((id) => plain.get(id), under, skipReleaseChanges);
    for (const [path, field, text] of targets) {
      writer.setValue(path, field, text);
    }
    const taken = new Set();
    for (const v of accepted.values()) for (const id of v.ids) taken.add(id);
    return new SpecMarkReport({
      applied: report.applied.map((o) =>
        taken.has(o.id)
          ? new SpecMarkOutcome({
              id: o.id,
              path: o.path,
              field: o.field,
              line: o.line,
              markKind: o.markKind,
              decision: SpecMarkDecision.ACCEPT,
              markup: o.markup,
              result: o.markKind === SpecMarkKind.DELETION ? '' : byId.get(o.id).newText,
            })
          : o,
      ),
      malformed: report.malformed,
      conflicts: report.conflicts,
      refused: report.refused,
      skipped: report.skipped,
    });
  }

  /**
   * Accepts every inline mark under `path` (null: the whole document), except
   * change comments and release change marks, which stay (SOM §11.9.3); the
   * release change marks are reported as skipped. With a `changeWriter` (a
   * release in work) every accepted change proposal becomes a release change
   * mark, as `decideMarks` writes it.
   */
  acceptAllMarks(options = {}) {
    const writer = this.changeWriter;
    if (writer === null) {
      return this._applyMarks(
        (_, m) => (m.quote === null && !m.release ? SpecMarkDecision.ACCEPT : null),
        options.path ?? null,
        true,
      );
    }
    const decisions = new Map();
    for (const m of this.listMarks({ path: options.path ?? null })) {
      if (m.quotedChange === null && !m.releaseChange) decisions.set(m.id, SpecMarkDecision.ACCEPT);
    }
    return this._decideWithWriter(decisions, writer, options.path ?? null, true);
  }

  /**
   * Rejects every inline mark under `path` (null: the whole document), except
   * change comments and release change marks, which stay (SOM §11.9.3); the
   * release change marks are reported as skipped.
   */
  rejectAllMarks(options = {}) {
    return this._applyMarks(
      (_, m) => (m.quote === null && !m.release ? SpecMarkDecision.REJECT : null),
      options.path ?? null,
      true,
    );
  }

  /**
   * The mark `M-<n>` `markId` with its value as `[path, field, text, parsed,
   * index]`, refused when the document is no longer at `revision` (when
   * given) or holds no such mark.
   */
  _findMark(markId, revision) {
    if (revision != null) {
      const current = this.revision();
      if (revision !== current) {
        throw new SpecReviewAnnotationError(
          `the document changed since revision ${revision} (now ${current}); list the marks again`,
        );
      }
    }
    let n = 0;
    for (const [path, field, text] of this._values()) {
      const p = _parse(text);
      for (let k = 0; k < p.marks.length; k++) {
        if (`M-${++n}` === markId) return [path, field, text, p, k];
      }
    }
    throw new SpecReviewAnnotationError(`no inline mark ${markId} in the document`);
  }

  /**
   * Writes a change comment (SOM §11.9.3) directly after the change mark
   * `markId`, its quote written from the mark and `text` after it, with an
   * attribution token `{@author}` when `author` is given, and returns the new
   * comment's id. Refused — nothing changes — for an unknown id, a stale
   * `revision`, a mark that is not a change or already has an attached
   * comment, a change its quote cannot hold, a `text` that is empty or holds a
   * mark delimiter or a blank line, and an `author` that is not a member id.
   *
   * @param {string} markId
   * @param {string} text
   * @param {{author?: string|null, revision?: string|null, at?: string|null}} [options]
   * @returns {string}
   */
  commentChange(markId, text, { author = null, revision = null, at = null } = {}) {
    const time = this._time(at);
    const [path, field, value, p, k] = this._findMark(markId, revision);
    const m = p.marks[k];
    if (!_isChangeMark(m.kind)) {
      throw new SpecReviewAnnotationError(`${markId} is a ${m.kind} mark, not a change`);
    }
    if (m.commentIndex !== null) {
      throw new SpecReviewAnnotationError(`${markId} already has a comment; edit it instead`);
    }
    const comment = _checkInlineComment(text);
    if (author != null && !_MEMBER_ID.test(author)) {
      throw new SpecReviewAnnotationError(`"${author}" is not a member id`);
    }
    const d =
      m.kind === SpecMarkKind.INSERTION ? '++' : m.kind === SpecMarkKind.DELETION ? '--' : '~~';
    const body = m.kind === SpecMarkKind.SUBSTITUTION ? `${m.text} ~> ${m.newText}` : m.text;
    if (body.includes(`${d}]`) || body.includes('<<}')) {
      throw new SpecReviewAnnotationError(
        `${markId} holds "${d}]" or "<<}", which its quote cannot hold`,
      );
    }
    const markup =
      `{>> [${d} ${body} ${d}] ${comment} <<}` +
      formatAttributionToken(author == null ? [] : [author], [], time);
    this._set(path, field, `${value.substring(0, m.end)}${markup}${value.substring(m.end)}`);
    return `M-${parseInt(markId.substring(2), 10) + 1}`;
  }

  /**
   * Replaces the comment of the comment mark, change comment or commented
   * highlight `markId` with `text` (SOM §11.9.3). A change comment keeps its
   * quote as written, and the attribution token stays. Refused — nothing
   * changes — for an unknown id, a stale `revision`, a mark that holds no
   * comment, and a `text` that is empty or holds a mark delimiter or a blank
   * line.
   *
   * @param {string} markId
   * @param {string} text
   * @param {{revision?: string|null, at?: string|null}} [options]
   */
  editMarkComment(markId, text, { revision = null, at = null } = {}) {
    const time = this._time(at);
    const [path, field, value, p, k] = this._findMark(markId, revision);
    const m = p.marks[k];
    const comment = _checkInlineComment(text);
    let markup;
    if (m.kind === SpecMarkKind.COMMENT) {
      const q = m.quote;
      const open = m.start + 3;
      markup =
        q === null
          ? `{>> ${comment} <<}`
          : `{>> ${value.substring(open, q.end).trimStart()} ${comment} <<}`;
    } else if (m.kind === SpecMarkKind.HIGHLIGHT && m.comment !== null) {
      markup = `{== ${m.text} ==}{>> ${comment} <<}`;
    } else {
      throw new SpecReviewAnnotationError(`${markId} holds no comment`);
    }
    const token = formatAttributionToken(m.authors, m.votes, time);
    this._set(path, field, `${value.substring(0, m.start)}${markup}${token}${value.substring(m.end)}`);
  }

  /**
   * Removes every annotation and writes the result back: every inline mark
   * accepted, every conflict's decision applied (SOM §11.9.8), every comment,
   * question and conflict block removed. Malformed marks stay and are
   * reported. Refused — nothing changes — while a conflict is open, unresolved
   * (`open:`), malformed, or decided for a letter it has no alternative for.
   *
   * @returns {SpecMarkReport}
   */
  removeAllAnnotations() {
    const writer = this.changeWriter;
    if (writer !== null) return this._removeAllInRelease(writer);
    const decided = this._decidedConflicts();
    const marks = this._applyMarks(() => SpecMarkDecision.ACCEPT);
    const outcomes = [];
    const refused = [...marks.refused];
    const refusedPaths = new Set(refused.map((r) => r.path));
    for (const [path, field, text] of this._values()) {
      if (field === null && refusedPaths.has(path)) continue;
      let v = text;
      const here = decided.filter((d) => d.path === path && d.field === field);
      if (here.length > 0) v = this._applyConflicts(path, field, v, here, outcomes);
      for (;;) {
        const p = _parse(v);
        if (p.blocks.length === 0) break;
        const b = p.blocks[p.blocks.length - 1];
        v = _removeLines(v, b.start, b.end);
      }
      if (v !== text) {
        const written = this._writable(path, field, v, refused);
        if (written !== null) this._set(path, field, written);
      }
    }
    const kept = outcomes.filter(
      (o) => !(o.field === null && refused.some((r) => r.path === o.path)),
    );
    return new SpecMarkReport({
      applied: marks.applied,
      malformed: marks.malformed,
      conflicts: kept,
      refused,
    });
  }

  /**
   * `removeAllAnnotations` in a release in work: the release change marks
   * stay (the round end removes them, after its report), every other mark is
   * accepted — a change proposal as a release change mark through `writer`,
   * as `decideMarks` writes it — and every comment and question block is
   * removed. A conflict block is refused, nothing removed: applying its
   * decision is a change of the release's text, written with the change
   * writer as a value of its own.
   */
  _removeAllInRelease(writer) {
    const conflicts = this.list()
      .filter((a) => a.kind === SpecReviewAnnotationKind.CONFLICT)
      .map((a) => a.id ?? a.path);
    if (conflicts.length > 0) {
      throw new SpecReviewAnnotationError(
        `the document holds conflict blocks (${conflicts.join(', ')}): in a ` +
          'release in work a decided conflict is not applied by removing the ' +
          'annotations; write the decided text and remove the block',
      );
    }
    const decisions = new Map();
    for (const m of this.listMarks()) {
      if (!m.releaseChange) decisions.set(m.id, SpecMarkDecision.ACCEPT);
    }
    const marks = this._decideWithWriter(decisions, writer);
    const refused = [...marks.refused];
    for (const [path, field, text] of this._values()) {
      let v = text;
      for (;;) {
        const p = _parse(v);
        if (p.blocks.length === 0) break;
        const b = p.blocks[p.blocks.length - 1];
        v = _removeLines(v, b.start, b.end);
      }
      if (v !== text) {
        const written = this._writable(path, field, v, refused);
        if (written !== null) this._set(path, field, written);
      }
    }
    return new SpecMarkReport({
      applied: marks.applied,
      malformed: marks.malformed,
      conflicts: [],
      refused,
    });
  }

  /**
   * Every conflict block of the document as `{path, field, index (among the
   * value's conflict blocks), id, line, decision}`, in document order — or the
   * refusal of `removeAllAnnotations` when one of them cannot be applied. Read
   * before any change, so the lines are the ones the report names.
   */
  _decidedConflicts() {
    const out = [];
    for (const [path, field, text] of this._values()) {
      const p = _parse(text);
      let index = 0;
      for (const b of p.blocks) {
        if (b.kind !== SpecReviewAnnotationKind.CONFLICT) continue;
        const c = b.conflict;
        const where = `${path}${field == null ? '' : ` / ${field}`}, line ${b.start}`;
        if (c.id === null || c.base === null || c.alternatives.length === 0) {
          throw new SpecReviewAnnotationError(`${where}: a malformed conflict block cannot be applied`);
        }
        if (c.decision.length === 0 || _isUnresolved(c.decision)) {
          throw new SpecReviewAnnotationError(
            `${where}: conflict ${c.id} is ${c.decision.length === 0 ? 'open' : 'unresolved'}; ` +
              'decide it before removing the annotations',
          );
        }
        const letter = _decisionLetter(c.decision);
        if (letter !== null && letter !== 'base' && !c.alternatives.some((a) => a.letter === letter)) {
          throw new SpecReviewAnnotationError(`${where}: conflict ${c.id} has no alternative (${letter})`);
        }
        out.push({ path, field, index: index++, id: c.id, line: b.start, decision: c.decision });
      }
    }
    return out;
  }

  /**
   * Applies the decided conflicts of one value (marks already accepted), from
   * the last block up so earlier line numbers stay valid, and records each.
   * Where the chosen text goes follows the conflict's text (SOM §11.9.8,
   * "Applying"): a form field, another value, this value's text paragraphs, or
   * — the default — the text paragraph directly before the block.
   */
  _applyConflicts(path, field, value, decided, outcomes) {
    let v = value;
    const recorded = [];
    const conflicts = _parse(v).blocks.filter((b) => b.kind === SpecReviewAnnotationKind.CONFLICT);
    for (let k = conflicts.length - 1; k >= 0; k--) {
      const d = decided.find((x) => x.index === k);
      const c = conflicts[k].conflict;
      const result = _chosenText(c);
      recorded.unshift(
        new SpecConflictOutcome({ id: d.id, path, field, line: d.line, decision: d.decision, result }),
      );
      v = this._applyConflict(path, field, v, c, result);
    }
    outcomes.push(...recorded);
    return v;
  }

  /** Puts one conflict's chosen text in place; returns the (possibly unchanged) value. */
  _applyConflict(path, field, value, c, result) {
    if (_STRUCTURAL_TOPICS.has(c.topic)) return value;
    const target = /^(\S+) (\S+)$/.exec(c.text);
    // A heading's markers (a three-way merge's `Value changed`): the chosen
    // codeSpec or units goes to the heading.
    if (target !== null && target[2] === 'codeSpec') {
      this.doc.setCodeSpec(target[1], result);
      return value;
    }
    if (target !== null && target[2] === 'units') {
      this.doc.setUnits(target[1], result);
      return value;
    }
    if (target !== null && this.doc.formField(target[1], target[2]) !== null) {
      this.doc.setFormField(target[1], target[2], result);
      return value;
    }
    if (field == null && c.text === path) return _replaceTextRun(value, c.block, result);
    if (/^[^\s,]+\/[^\s,]+$/.test(c.text) && c.text !== path) {
      this.doc.setContent(c.text, result);
      return value;
    }
    return _replaceParagraphBefore(value, c.block, result);
  }

  /**
   * Writes `text` at `path` / `field` as a marked change against the value
   * there now (SOM §11.9.3). A value that already holds change marks is
   * compared from its original — every mark rejected — so a second edit of
   * the same passage updates its mark instead of nesting one.
   *
   * @param {{path: string, field?: string|null, text: string,
   *   author?: string|null, at?: string|null}} args
   * @returns {SpecMarkedChange}
   */
  setMarked(options) {
    const writer = this.changeWriter;
    if (writer !== null) {
      const r = writer.setValue(options.path, options.field ?? null, options.text);
      return new SpecMarkedChange(r.text, { exact: r.exact });
    }
    const author = options.author ?? null;
    _checkAuthor(author);
    const time = this._time(options.at);
    const field = options.field ?? null;
    const current = this._get(options.path, field);
    const base = acceptReleaseChangesText(current);
    // A Markdown value is marked in its canonical form: a reformatting is no
    // change mark (SOM §11.3, *Markdown inside a value*).
    const canonical = base === current && this._isMarkdown(options.path, field);
    const from = canonical ? _normalizeValueMarkdown(base) : base;
    const result = _markKeepingChangeComments(
      from,
      canonical ? _normalizeValueMarkdown(options.text) : options.text,
    );
    const stamped = new SpecMarkedChange(
      this._keepReleaseChanges(
        options.path,
        field,
        current,
        base,
        _stampMarks(from, result.text, author, time),
      ),
      { exact: result.exact },
    );
    this._set(options.path, field, stamped.text);
    return stamped;
  }

  /**
   * `proposed`, marks written against `base` (`current` with its release
   * change marks accepted), carried onto `current` so that its release change
   * marks stay as they are (SOM §11.9.3: a reviewer's proposal stays a
   * separate mark). Refused when a proposal touches one.
   */
  _keepReleaseChanges(
    path,
    field,
    current,
    base,
    proposed,
  ) {
    if (base === current) return proposed;
    const kept = transplantEdits(base, proposed, current);
    if (kept === null) {
      throw new SpecReviewAnnotationError(
        `the change at ${path}${field === null ? '' : ` / ${field}`} touches a ` +
          'release change mark; a proposal stays a separate mark beside it ' +
          '(SOM §11.9.3)',
      );
    }
    return kept;
  }

  /**
   * Marks the value at `path` / `field` as a change against `earlier`, an
   * earlier version of it.
   *
   * @param {{path: string, field?: string|null, earlier: string,
   *   author?: string|null, at?: string|null}} args
   * @returns {SpecMarkedChange}
   */
  markAgainst(options) {
    const writer = this.changeWriter;
    if (writer !== null) {
      const r = writer.markAgainst(options.path, options.field ?? null, options.earlier);
      return new SpecMarkedChange(r.text, { exact: r.exact });
    }
    const author = options.author ?? null;
    _checkAuthor(author);
    const time = this._time(options.at);
    const field = options.field ?? null;
    const current = this._get(options.path, field);
    const base = acceptReleaseChangesText(current);
    const canonical = base === current && this._isMarkdown(options.path, field);
    const from = canonical ? _normalizeValueMarkdown(base) : base;
    const result = markChangeText(
      canonical ? _normalizeValueMarkdown(options.earlier) : options.earlier,
      from,
    );
    const stamped = new SpecMarkedChange(
      this._keepReleaseChanges(
        options.path,
        field,
        current,
        base,
        _stampMarks(from, result.text, author, time),
      ),
      { exact: result.exact },
    );
    this._set(options.path, field, stamped.text);
    return stamped;
  }

  /**
   * The paragraphs of the value at `path` / `field`, in order — the units
   * `afterParagraph` of `insertComment` and `insertQuestion` counts. Throws
   * {@link SpecReviewAnnotationError} when the document holds no such value.
   *
   * @param {{path: string, field?: string|null}} args
   * @returns {SpecParagraph[]}
   */
  paragraphs({ path, field = null }) {
    const value = field == null ? this.doc.content(path) : this.doc.formField(path, field);
    if (value == null) {
      throw new SpecReviewAnnotationError(
        `no value at ${path}${field == null ? '' : ` / ${field}`}`,
      );
    }
    const p = _parse(value);
    return _paragraphs(p.lines, p.code).map(([s, e], i) => {
      const b = p.blocks.find((x) => x.start === s);
      return new SpecParagraph({
        index: i,
        startLine: s,
        endLine: e,
        text: p.lines.slice(s, e + 1).join('\n'),
        annotation: b ? b.kind : null,
      });
    });
  }

  /**
   * A copy of the document without any annotation, for reading. The document
   * itself is unchanged.
   *
   * @returns {import('./spec_document').SpecDocument}
   */
  stripped() {
    const { SpecDocument } = require('./spec_document');
    const copy = new SpecDocument();
    copy.loadJson(JSON.parse(JSON.stringify(this.doc.toJson())));
    for (const [path, field, text] of this._values()) {
      const clean = stripAnnotationsText(text);
      if (clean === text) continue;
      if (field == null) {
        copy.setContent(path, clean);
      } else {
        copy.setFormField(path, field, clean);
      }
    }
    return copy;
  }

  _paragraphLastLine(value, afterParagraph) {
    if (afterParagraph < 0) return -1;
    const lines = value.split('\n');
    const paras = _paragraphs(lines, _codeLines(lines));
    if (value.length === 0 || afterParagraph >= paras.length) {
      throw new SpecReviewAnnotationError(
        `the value has ${value.length === 0 ? 0 : paras.length} paragraph(s); ` +
          `there is no paragraph ${afterParagraph}`,
      );
    }
    return paras[afterParagraph][1];
  }

  _findComment(id) {
    for (const [path, field, text] of this._values()) {
      for (const c of _parse(text).comments) {
        if (c.id === id) return [path, field, text, c];
      }
    }
    throw new SpecReviewAnnotationError(`no comment ${id} in the document`);
  }

  _findQuestion(id) {
    for (const [path, field, text] of this._values()) {
      const p = _parse(text);
      for (const b of p.blocks) {
        for (const q of b.questions || []) {
          if (q.id === id) return [path, field, text, b, q];
        }
      }
    }
    throw new SpecReviewAnnotationError(`no question ${id} in the document`);
  }

  /**
   * The instance-tier findings on annotations (SOM §11.9.5), ordered by path.
   *
   * @returns {import('./spec_validator').SpecValidationError[]}
   */
  validate() {
    const { SpecValidationCode, SpecValidationError } = require('./spec_validator');
    const errors = [];
    const seen = new Set();
    for (const [path, field, text] of this._values()) {
      const p = _parse(text);
      const where = field == null ? path : `${path} / ${field}`;
      for (const m of p.malformed) {
        errors.push(
          new SpecValidationError(path, SpecValidationCode.ANNOTATION_MALFORMED, `${where}, ${m}`),
        );
      }
      for (const [code, m] of p.tokenIssues) {
        errors.push(new SpecValidationError(path, code, `${where}, ${m}`));
      }
      if (field !== null) {
        for (const b of p.blocks) {
          errors.push(
            new SpecValidationError(
              path,
              SpecValidationCode.ANNOTATION_MISPLACED,
              `${where}, line ${b.start}: a ${b.kind} block sits in a form field ` +
                "value; it belongs in the form's preamble, above the first field " +
                '(SOM §11.9.4)',
            ),
          );
        }
      }
      const ids = [];
      for (const c of p.comments) {
        if (c.id != null) ids.push(c.id);
      }
      for (const b of p.blocks) {
        for (const q of b.questions || []) ids.push(q.id);
        if (b.conflict && b.conflict.id) ids.push(b.conflict.id);
      }
      for (const id of ids) {
        if (seen.has(id)) {
          errors.push(
            new SpecValidationError(
              path,
              SpecValidationCode.DUPLICATE_ANNOTATION_ID,
              `${where}: ${id} is used more than once in the document`,
            ),
          );
        } else {
          seen.add(id);
        }
      }
    }
    // Array.prototype.sort is stable: a path's findings keep their order.
    return errors.sort((a, b) => (a.path < b.path ? -1 : a.path > b.path ? 1 : 0));
  }
}

// ---------------------------------------------------------------------------
// Writing changes as inline marks (SOM §11.9.3, annot5).
// ---------------------------------------------------------------------------

/** A value written as a marked change. */
class SpecMarkedChange {
  /**
   * @param {string} text The value with every difference marked.
   * @param {{exact: boolean}} options Whether accepting the marks gives
   *   exactly the new value and rejecting them exactly the old one. A value of
   *   white space alone reads as empty: a mark alone on its line is a whole
   *   line (SOM §11.9.3), so that side comes back empty. False when
   *   a difference cannot be marked — a change inside fenced code, or text that
   *   holds mark delimiters — and the new value was written unmarked instead.
   */
  constructor(text, { exact }) {
    this.text = text;
    this.exact = exact;
    Object.freeze(this);
  }

  /** The canonical JSON form. */
  toJson() {
    return { text: this.text, exact: this.exact };
  }
}

// One token of a value: a run of whitespace, a word (a run of non-whitespace
// with inline code spans kept whole) or a fenced code block (its lines).
// With punctuation split, each punctuation mark at a word's start or end is
// a token of its own.
function _tok(text, space) {
  return { text, space };
}

function _isWs(c) {
  return c === ' ' || c === '\t' || c === '\n';
}

// The punctuation a word's ends are split at when `_tokens` splits
// punctuation (never a mark delimiter, an emphasis marker or a backtick).
function _isEdgePunct(c) {
  return '.,;:!?()[]"\'«»…'.includes(c);
}

function _tokens(value, splitPunct = false) {
  const out = [];
  const add = (t, space) => {
    if (t.length === 0) return;
    if (space && out.length > 0 && out[out.length - 1].space) {
      out[out.length - 1] = _tok(out[out.length - 1].text + t, true);
    } else {
      out.push(_tok(t, space));
    }
  };
  const words = (s) => {
    let i = 0;
    while (i < s.length) {
      if (_isWs(s[i])) {
        const st = i;
        while (i < s.length && _isWs(s[i])) i++;
        add(s.substring(st, i), true);
        continue;
      }
      const st = i;
      while (i < s.length && !_isWs(s[i])) {
        if (s[i] === '`') {
          let n = 0;
          while (i + n < s.length && s[i + n] === '`') n++;
          // The matching run of exactly n backticks ends the span.
          let j = i + n;
          let close = -1;
          while (j < s.length) {
            if (s[j] === '`') {
              let m = 0;
              while (j + m < s.length && s[j + m] === '`') m++;
              if (m === n) {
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
      const w = s.substring(st, i);
      if (!splitPunct || w.includes('`')) {
        add(w, false);
        continue;
      }
      let a = 0;
      let b = w.length;
      while (a < b && _isEdgePunct(w[a])) a++;
      while (b > a && _isEdgePunct(w[b - 1])) b--;
      // Each punctuation mark is a token, so `).` still keeps its `.`.
      for (let q = 0; q < a; q++) add(w[q], false);
      add(w.substring(a, b), false);
      for (let q = b; q < w.length; q++) add(w[q], false);
    }
  };
  const lines = value.split('\n');
  const code = _codeLines(lines);
  let k = 0;
  while (k < lines.length) {
    if (k > 0) add('\n', true);
    const st = k;
    const isCode = code[k];
    while (k + 1 < lines.length && code[k + 1] === isCode) k++;
    const run = lines.slice(st, k + 1).join('\n');
    if (isCode) {
      add(run, false);
    } else {
      words(run);
    }
    k++;
  }
  return out;
}

// The diff of two token lists as ops `[kind, token]`: 0 keep, 1 delete (old),
// 2 insert (new). LCS over token text; ties prefer the deletion.
function _diff(a, b) {
  const n = a.length;
  const m = b.length;
  const l = [];
  for (let i = 0; i <= n; i++) l.push(new Array(m + 1).fill(0));
  for (let i = n - 1; i >= 0; i--) {
    for (let j = m - 1; j >= 0; j--) {
      l[i][j] =
        a[i].text === b[j].text
          ? l[i + 1][j + 1] + 1
          : l[i + 1][j] >= l[i][j + 1]
            ? l[i + 1][j]
            : l[i][j + 1];
    }
  }
  const ops = [];
  let i = 0;
  let j = 0;
  while (i < n || j < m) {
    if (i < n && j < m && a[i].text === b[j].text) {
      ops.push([0, a[i]]);
      i++;
      j++;
    } else if (j >= m || (i < n && l[i + 1][j] >= l[i][j + 1])) {
      ops.push([1, a[i]]);
      i++;
    } else {
      ops.push([2, b[j]]);
      j++;
    }
  }
  return ops;
}

// `s` with its leading and trailing whitespace removed (spaces, tabs,
// newlines).
function _trimWs(s) {
  let a = 0;
  let b = s.length;
  while (a < b && _isWs(s[a])) a++;
  while (b > a && _isWs(s[b - 1])) b--;
  return s.substring(a, b);
}

// The markup for one region whose old text is `o` and new text is `n` (both
// trimmed, not both empty).
function _markup(o, n) {
  if (o.length === 0) return `{++ ${n} ++}`;
  if (n.length === 0) return `{-- ${o} --}`;
  return `{~~ ${o} ~> ${n} ~~}`;
}

// The marked emission for the region [r0, r1) of `ops`, with the old and the
// new text around it, or null when no mark round-trips there.
function _emitRegion(ops, r0, r1, oldBefore, newBefore, oldAfter, newAfter) {
  let os = '';
  let ns = '';
  for (let k = r0; k < r1; k++) {
    const [kind, t] = ops[k];
    if (kind !== 2) os += t.text;
    if (kind !== 1) ns += t.text;
  }
  // Whitespace the two sides share at the edges stays outside the mark.
  let lead = 0;
  while (lead < os.length && lead < ns.length && os[lead] === ns[lead] && _isWs(os[lead])) {
    lead++;
  }
  let trail = 0;
  while (
    trail < os.length - lead &&
    trail < ns.length - lead &&
    os[os.length - 1 - trail] === ns[ns.length - 1 - trail] &&
    _isWs(os[os.length - 1 - trail])
  ) {
    trail++;
  }
  const oi = os.substring(lead, os.length - trail);
  const ni = ns.substring(lead, ns.length - trail);
  // The mark's content is trimmed when read, so it must already be trimmed;
  // the whitespace still differing is placed outside, on the side whose text
  // keeps it, and the tidy rules then have to restore the other side.
  const ot = _trimWs(oi);
  const nt = _trimWs(ni);
  if (ot.length === 0 && nt.length === 0) return null;
  const pre = os.substring(0, lead);
  const post = os.substring(os.length - trail);
  const leadWs = (x) => x.substring(0, x.length - x.trimStart().length);
  const trailWs = (x) => x.substring(x.trimEnd().length);
  const candidates = [
    [leadWs(ni), trailWs(ni)],
    [leadWs(oi), trailWs(oi)],
    ['', ''],
    [leadWs(ni), ''],
    ['', trailWs(ni)],
  ];
  for (const [wl, wr] of candidates) {
    const emission = `${pre}${wl}${_markup(ot, nt)}${wr}${post}`;
    const acc = applyInlineMarksText(`${newBefore}${emission}${newAfter}`, { accept: true });
    const rej = applyInlineMarksText(`${oldBefore}${emission}${oldAfter}`, { accept: false });
    if (acc === `${newBefore}${ns}${newAfter}` && rej === `${oldBefore}${os}${oldAfter}`) {
      return emission;
    }
  }
  return null;
}

// Marks the token-level differences of `o` → `n`, where the text before them
// is `ob` (old) / `nb` (new) and after them `oa` / `na`. Null when the marks
// do not round-trip. `splitPunct` splits a word's punctuation off (see
// `_tokens`).
function _markTokens(o, n, ob, nb, oa, na, splitPunct = false) {
  const a = _tokens(o, splitPunct);
  const b = _tokens(n, splitPunct);
  const forward = _markOps(_diff(a, b), o, n, ob, nb, oa, na);
  if (forward !== null || !splitPunct) return forward;
  // Split punctuation repeats: `)` against ` (see))` keeps the first `)` and
  // cuts the insertion around it, where keeping the last marks it whole.
  const fromEnd = _diff([...a].reverse(), [...b].reverse()).reverse();
  return _markOps(fromEnd, o, n, ob, nb, oa, na);
}

// `_markTokens` for one alignment `ops` of `o` → `n`.
function _markOps(ops, o, n, ob, nb, oa, na) {
  const runs = [];
  let k = 0;
  while (k < ops.length) {
    if (ops[k][0] === 0) {
      k++;
      continue;
    }
    const s = k;
    while (k < ops.length && ops[k][0] !== 0) k++;
    runs.push([s, k]);
  }
  // Changes separated by at most two unchanged words are one mark.
  const merged = [];
  for (const r of runs) {
    if (merged.length > 0) {
      const last = merged[merged.length - 1];
      let words = 0;
      for (let q = last[1]; q < r[0]; q++) {
        if (!ops[q][1].space) words++;
      }
      if (words <= 2) {
        merged[merged.length - 1] = [last[0], r[1]];
        continue;
      }
    }
    merged.push(r);
  }

  const side = (from, to, skip) => {
    let b = '';
    for (let q = from; q < to; q++) {
      if (ops[q][0] !== skip) b += ops[q][1].text;
    }
    return b;
  };

  // Left to right; a region that does not round-trip grows by one token on
  // each side and is tried again.
  let out = '';
  let pos = 0;
  for (let ri = 0; ri < merged.length; ri++) {
    let [r0, r1] = merged[ri];
    if (r0 < pos) r0 = pos;
    let emission;
    for (;;) {
      emission = _emitRegion(
        ops,
        r0,
        r1,
        `${ob}${side(0, r0, 2)}`,
        `${nb}${side(0, r0, 1)}`,
        `${side(r1, ops.length, 2)}${oa}`,
        `${side(r1, ops.length, 1)}${na}`,
      );
      if (emission !== null || (r0 <= pos && r1 >= ops.length)) break;
      if (r0 > pos) r0--;
      if (r1 < ops.length) r1++;
    }
    if (emission === null) return null;
    out += side(pos, r0, 1) + emission;
    pos = r1;
    while (ri + 1 < merged.length && merged[ri + 1][1] <= pos) ri++;
  }
  out += side(pos, ops.length, 1);
  if (
    applyInlineMarksText(`${nb}${out}${na}`, { accept: true }) !== `${nb}${n}${na}` ||
    applyInlineMarksText(`${ob}${out}${oa}`, { accept: false }) !== `${ob}${o}${oa}`
  ) {
    return null;
  }
  return out;
}

// A whole line marked as inserted (`++`) or deleted (`--`): its indentation
// stays outside the mark; a blank line stays blank.
function _lineMark(line, d) {
  const body = line.trimStart();
  if (body.trim().length === 0) return line;
  const indent = line.substring(0, line.length - body.length);
  return `${indent}{${d} ${body.trimEnd()} ${d}}`;
}

/**
 * `newValue` with its differences from `oldValue` marked, so that accepting
 * every mark gives exactly `newValue` and rejecting every mark exactly
 * `oldValue` (SOM §11.9.3). The diff runs by line, then by word inside a
 * changed run of lines; changes separated by at most two unchanged words are
 * one mark, and nothing inside code is marked. Words are kept whole; only
 * when no mark of whole words round-trips is a word's punctuation split off
 * (`. Next` → ` only. Next` marks ` {++ only ++}. Next`), before a changed
 * line is marked whole.
 *
 * `options.before` and `options.after`, when given, are the text of the line
 * around a stretch: `oldValue` and `newValue` are then that stretch, the same
 * `before` and `after` standing on both sides (they may hold marks of their
 * own). The stretch's marks are checked in its line — accepting every mark
 * of `before + marked + after` gives the line with `newValue`, rejecting
 * every mark the line with `oldValue` — and a stretch is never marked with
 * whole-line marks: when no inline mark round-trips, the whole stretch is
 * one substitution and the result is not {@link SpecMarkedChange#exact}.
 *
 * @param {string} oldValue
 * @param {string} newValue
 * @param {{before?: string|null, after?: string|null}} [options]
 * @returns {SpecMarkedChange}
 */
function markChangeText(oldValue, newValue, options = {}) {
  if (oldValue === newValue) return new SpecMarkedChange(newValue, { exact: true });
  // A stretch with no text around it is a whole line: its line is marked
  // as a value's is.
  const before = options.before ?? '';
  const after = options.after ?? '';
  if (before.length > 0 || after.length > 0) {
    return _markStretch(oldValue, newValue, before, after);
  }
  const ol = oldValue.split('\n');
  const nl = newValue.split('\n');
  const oc = _codeLines(ol);
  const nc = _codeLines(nl);
  const lops = _diff(
    ol.map((l) => _tok(l, false)),
    nl.map((l) => _tok(l, false)),
  );
  const out = [];
  let exact = true;
  let oi = 0;
  let ni = 0;
  let k = 0;
  const join = (ls) => ls.join('\n');
  const blank = (l) => l.trim().length === 0;
  while (k < lops.length) {
    if (lops[k][0] === 0) {
      out.push(nl[ni]);
      oi++;
      ni++;
      k++;
      continue;
    }
    const d0 = oi;
    const n0 = ni;
    while (k < lops.length && lops[k][0] !== 0) {
      if (lops[k][0] === 1) {
        oi++;
      } else {
        ni++;
      }
      k++;
    }
    const del = ol.slice(d0, oi);
    const ins = nl.slice(n0, ni);
    const ob = ol.slice(0, d0);
    const oa = ol.slice(oi);
    const nb = nl.slice(0, n0);
    const na = nl.slice(ni);
    const roundTrips = (e) =>
      applyInlineMarksText(join([...nb, ...e, ...na]), { accept: true }) === newValue &&
      applyInlineMarksText(join([...ob, ...e, ...oa]), { accept: false }) === oldValue;
    let emitted = null;
    const inCode = oc.slice(d0, oi).some((c) => c) || nc.slice(n0, ni).some((c) => c);
    if (!inCode) {
      const candidates = [];
      if (del.length > 0 && ins.length > 0) {
        const tokens = (splitPunct) =>
          _markTokens(
            join(del),
            join(ins),
            ob.length === 0 ? '' : `${join(ob)}\n`,
            nb.length === 0 ? '' : `${join(nb)}\n`,
            oa.length === 0 ? '' : `\n${join(oa)}`,
            na.length === 0 ? '' : `\n${join(na)}`,
            splitPunct,
          );
        // Whole words first, so every change they mark keeps its marks.
        const t = tokens(false) ?? tokens(true);
        if (t !== null) candidates.push(t.split('\n'));
      }
      const dm = del.map((l) => _lineMark(l, '--'));
      const im = ins.map((l) => _lineMark(l, '++'));
      candidates.push(
        [...dm, ...im],
        [...dm.filter((l) => !blank(l)), ...im],
        [...dm, ...im.filter((l) => !blank(l))],
        [...dm.filter((l) => !blank(l)), ...im.filter((l) => !blank(l))],
      );
      for (const e of candidates) {
        if (roundTrips(e)) {
          emitted = e;
          break;
        }
      }
    }
    if (emitted === null) {
      exact = false;
      out.push(...ins);
    } else {
      out.push(...emitted);
    }
  }
  const text = join(out);
  if (
    exact &&
    (applyInlineMarksText(text, { accept: true }) !== newValue ||
      applyInlineMarksText(text, { accept: false }) !== oldValue)
  ) {
    return (
      _whitespaceSideChange(oldValue, newValue) ??
      new SpecMarkedChange(newValue, { exact: false })
    );
  }
  if (!exact) {
    return (
      _whitespaceSideChange(oldValue, newValue) ??
      new SpecMarkedChange(text, { exact: false })
    );
  }
  return new SpecMarkedChange(text, { exact });
}

/**
 * {@link markChangeText} for a stretch of a line: `o` → `n` between `before`
 * and `after`. The token marks are made against the line's text with the
 * other marks of `before` and `after` taken (the accepted side) or undone (the
 * rejected side); every candidate is then checked in the line as written.
 * Whole-line marks are never tried.
 *
 * @param {string} o
 * @param {string} n
 * @param {string} before
 * @param {string} after
 * @returns {SpecMarkedChange}
 */
function _markStretch(o, n, before, after) {
  const wantNew = applyInlineMarksText(`${before}${n}${after}`, { accept: true });
  const wantOld = applyInlineMarksText(`${before}${o}${after}`, { accept: false });
  const inLine = (m) =>
    applyInlineMarksText(`${before}${m}${after}`, { accept: true }) === wantNew &&
    applyInlineMarksText(`${before}${m}${after}`, { accept: false }) === wantOld;
  const bA = applyInlineMarksText(before, { accept: true });
  const bR = applyInlineMarksText(before, { accept: false });
  const aA = applyInlineMarksText(after, { accept: true });
  const aR = applyInlineMarksText(after, { accept: false });
  const inCode =
    _codeLines(`${bR}${o}${aR}`.split('\n')).some((c) => c) ||
    _codeLines(`${bA}${n}${aA}`.split('\n')).some((c) => c);
  if (!inCode) {
    for (const splitPunct of [false, true]) {
      const t = _markTokens(o, n, bR, bA, aR, aA, splitPunct);
      if (t !== null && inLine(t)) return new SpecMarkedChange(t, { exact: true });
    }
    for (const m of _stretchMarks(o, n)) {
      if (inLine(m)) return new SpecMarkedChange(m, { exact: true });
    }
  }
  const fallback = _stretchMarks(o, n);
  return new SpecMarkedChange(fallback.length === 0 ? n : fallback[0], { exact: false });
}

/**
 * The whole stretch `o` → `n` as one mark — a substitution, an insertion or a
 * deletion of its text without the white space at its ends — with that white
 * space outside the mark, taken from either side or left out. The mark is
 * written with its delimiters padded first, then tight (`{~~. Next~> only~~}`):
 * text that starts with closing punctuation, tight against the mark, keeps the
 * tidy rules' space before it out when the mark in front of the stretch is
 * undone.
 *
 * @param {string} o
 * @param {string} n
 * @returns {string[]}
 */
function _stretchMarks(o, n) {
  const ot = o.trim();
  const nt = n.trim();
  let marks;
  if (ot.length > 0 && nt.length > 0) {
    marks = [`{~~ ${ot} ~> ${nt} ~~}`, `{~~${ot}~> ${nt}~~}`];
  } else if (nt.length > 0) {
    marks = [`{++ ${nt} ++}`, `{++${nt}++}`];
  } else if (ot.length > 0) {
    marks = [`{-- ${ot} --}`, `{--${ot}--}`];
  } else {
    return [];
  }
  const lead = (s) => s.substring(0, s.length - s.trimStart().length);
  const trail = (s) => s.substring(s.trimEnd().length);
  const out = [];
  for (const mark of marks) {
    for (const l of new Set([lead(n), lead(o), ''])) {
      for (const t of new Set([trail(n), trail(o), ''])) {
        const m = `${l}${mark}${t}`;
        if (!out.includes(m)) out.push(m);
      }
    }
  }
  return out;
}

/**
 * The change from or to a value of white space alone: every line of the
 * other side marked whole, its white space outside the mark. Null when
 * neither side is white space alone, when both are, or when the marks do not
 * give the other side back.
 *
 * A line holding nothing but a mark is a whole line (SOM §11.9.3): taking the
 * mark away removes the line with its spaces, so the white-space side comes
 * back empty. A value of white space alone reads as empty, so the change is
 * exact all the same.
 *
 * @param {string} oldValue
 * @param {string} newValue
 * @returns {SpecMarkedChange | null}
 */
function _whitespaceSideChange(oldValue, newValue) {
  const oldBlank = oldValue.trim().length === 0;
  const newBlank = newValue.trim().length === 0;
  if (oldBlank === newBlank) return null;
  const added = oldBlank;
  const side = added ? newValue : oldValue;
  const lines = side.split('\n');
  if (_codeLines(lines).some((c) => c)) return null;
  const d = added ? '++' : '--';
  const text = lines
    .map((l) => {
      if (l.trim().length === 0) return l;
      const lead = l.substring(0, l.length - l.trimStart().length);
      const trail = l.substring(l.trimEnd().length);
      return `${lead}{${d} ${l.trim()} ${d}}${trail}`;
    })
    .join('\n');
  const kept = applyInlineMarksText(text, { accept: added });
  const gone = applyInlineMarksText(text, { accept: !added });
  if (kept !== side || gone.trim().length !== 0) return null;
  return new SpecMarkedChange(text, { exact: true });
}

// ---------------------------------------------------------------------------
// Text-level building blocks of the merge (SOM §11.9.9). Internal: exported for
// `spec_review_merge.js` only, not from the package index.
// ---------------------------------------------------------------------------

/**
 * The paragraphs of `value` (SOM §11.9.1), each classified as the merge sees
 * it: `{kind ('text' or the kind of the block the paragraph opens with), text
 * (verbatim), id (a comment's id, a conflict's id; null without one), author
 * (a comment's, or null), commentText, changedAt (a comment's change time,
 * SOM §11.9.10, or null), questionIds}`.
 */
function reviewPieces(value) {
  if (value.length === 0) return [];
  const p = _parse(value);
  return _paragraphs(p.lines, p.code).map(([s, e]) => {
    const b = p.blocks.find((x) => x.start === s);
    return {
      kind: b ? b.kind : 'text',
      text: p.lines.slice(s, e + 1).join('\n'),
      id: b?.comment?.id ?? b?.conflict?.id ?? null,
      author: b?.comment?.author ?? null,
      commentText: b?.comment?.text ?? '',
      changedAt: b?.comment?.changedAt ?? null,
      questionIds: (b?.questions ?? []).map((q) => q.id),
    };
  });
}

/**
 * One inline mark of a value with what its decisions leave: `{start, end,
 * bodyEnd, kind, markup (as written, its token included), authors, votes,
 * accepted, rejected, changedAt (its token's change time, SOM §11.9.10, or
 * null)}`.
 */
function _reviewMark(value, m) {
  return {
    start: m.start,
    end: m.end,
    bodyEnd: m.bodyEnd,
    attributionEnd: m.attrEnd,
    releaseChange: m.release,
    changeItems: m.changeItems,
    kind: m.kind,
    markup: value.substring(m.start, m.end),
    authors: m.authors,
    votes: m.votes,
    accepted: _markReplacement(m, true),
    rejected: _markReplacement(m, false),
    changedAt: m.changedAt,
  };
}

/** The inline marks of `value`, in order (marks in code are not marks). */
function reviewMarks(value) {
  return _parse(value).marks.map((m) => _reviewMark(value, m));
}

/**
 * `value` with the marks `decisions` names (a Map from an index into
 * {@link reviewMarks} to accept = true / reject = false) decided, by the
 * whitespace rules of SOM §11.9.3.
 */
function decideReviewMarks(value, decisions) {
  const marks = _parse(value).marks;
  let v = value;
  for (let k = marks.length - 1; k >= 0; k--) {
    const accept = decisions.get(k);
    if (accept === undefined) continue;
    v = _replaceMark(v, marks[k], _markReplacement(marks[k], accept), accept);
  }
  return v;
}

/**
 * The attribution token for `authors`, `votes` and `changedAt`,
 * `{@agent +alice -bob 2026-11-07T14:05+01:00}` (SOM §11.9.8, §11.9.10);
 * empty when there is nothing to write.
 */
function formatAttributionToken(authors, votes, changedAt = null) {
  const parts = [
    ...(authors.length > 0 ? [authors.join(',')] : []),
    ...votes.map((x) => `${x.vote === 'accept' ? '+' : '-'}${x.member}`),
    ...(changedAt != null ? [changedAt] : []),
  ];
  return parts.length === 0 ? '' : `{@${parts.join(' ')}}`;
}

/** `value` with mark `m`'s token (a {@link reviewMarks} entry) replaced by one for `authors` and `votes`. */
function withAttribution(value, m, authors, votes) {
  return (
    value.substring(0, m.bodyEnd) +
    formatAttributionToken(authors, votes, m.changedAt) +
    value.substring(m.attributionEnd)
  );
}

/** The team answer of every question of `value`, as a Map by id. */
function reviewTeamAnswers(value) {
  const out = new Map();
  for (const b of _parse(value).blocks) {
    for (const q of b.questions ?? []) {
      if (!out.has(q.id)) out.set(q.id, q.answer);
    }
  }
  return out;
}

/**
 * The time of every question's team answer in `value`, as a Map by id (SOM
 * §11.9.10): the first question with that id; null for an answer written
 * without one.
 */
function reviewTeamAnswerTimes(value) {
  const out = new Map();
  for (const b of _parse(value).blocks) {
    for (const q of b.questions ?? []) {
      if (!out.has(q.id)) out.set(q.id, q.answerChangedAt);
    }
  }
  return out;
}

/**
 * `value` with `member`'s individual answer to question `questionId` set, as
 * `setAnswer` with an `author` does; null when the value holds no such
 * question.
 */
function setIndividualAnswerText(value, questionId, member, answer, changedAt = null) {
  for (const b of _parse(value).blocks) {
    for (const q of b.questions ?? []) {
      if (q.id === questionId) return _setIndividualAnswer(value, q, member, answer, changedAt);
    }
  }
  return null;
}

/** The lines of a conflict's text: the first after its prefix, the rest indented under it. */
function _alternativeLines(prefix, text) {
  const t = text.split('\n');
  return [`> - ${prefix} ${t[0]}`.trimEnd(), ...t.slice(1).map((l) => `>   ${l}`)];
}

/**
 * The lines of a conflict block (SOM §11.9.8): the header, the `(base)` line,
 * one lettered alternative per entry naming its members, and an empty
 * `**Decision:**`. A text's further lines are indented under it, so a reader
 * gets them back with their line breaks.
 *
 * @param {{id: string, topic: string, text: string, base: string,
 *   alternatives: Array<{letter: string, members: string[], text: string}>}} options
 * @returns {string[]}
 */
function formatConflictBlock({ id, topic, text, base, alternatives }) {
  return [
    `> ${_SCALES}${_VS16} **${id}${_EM_DASH_SEP}${topic}:** ${text}`.trimEnd(),
    ..._alternativeLines('(base)', base),
    ...alternatives.flatMap((a) =>
      _alternativeLines(`(${a.letter}) **${a.members.join(', ')}:**`, a.text),
    ),
    '>',
    `> ${_DECISION_LABEL}`,
  ];
}

/**
 * Carries the edits `x` → `y` over to `b`, a text equal to `x` except where
 * marks of `b` were decided in `x` (SOM §11.9.9, step 3): every edit lands in
 * `b` at the place `x` and `b` agree on. Null when an edit touches or borders
 * a place where they differ — the edit overlaps a decided mark. Both diffs are
 * the token diffs of `markChangeText`.
 */
function transplantEdits(x, y, b) {
  const xt = _tokens(x);
  const bt = _tokens(b);
  // Where each token of x is in b (-1: x and b differ there).
  const toB = new Array(xt.length).fill(-1);
  let i = 0;
  let j = 0;
  for (const [kind] of _diff(xt, bt)) {
    if (kind === 0) toB[i++] = j++;
    else if (kind === 1) i++;
    else j++;
  }
  // The edits x → y as [first x token, end x token, inserted text].
  const hunks = [];
  i = 0;
  let open = null;
  for (const [kind, t] of _diff(xt, _tokens(y))) {
    if (kind === 0) {
      if (open !== null) hunks.push(open);
      open = null;
      i++;
      continue;
    }
    if (open === null) open = [i, i, ''];
    if (kind === 1) open[1] = ++i;
    else open[2] += t.text;
  }
  if (open !== null) hunks.push(open);
  const out = bt.map((t) => t.text);
  for (let h = hunks.length - 1; h >= 0; h--) {
    const [x0, x1, ins] = hunks[h];
    const at = _landing(toB, x0, x1, bt.length);
    if (at === null) return null;
    out.splice(at[0], at[1] - at[0], ins);
  }
  return out.join('');
}

/**
 * The b-token range an x-token range `[x0, x1)` lands on, or null when it is not one.
 *
 * A replaced range lands where its tokens are in b, which must be contiguous
 * there; its neighbours are not consulted, because the token diff may align a
 * neighbouring space with another space of b (beside a decided mark) without
 * the range touching that mark. A pure insertion (`x0 === x1`) has no tokens
 * of its own, so both neighbours must sit next to each other in b.
 */
function _landing(toB, x0, x1, bLength) {
  for (let k = x0; k < x1; k++) {
    if (toB[k] < 0 || (k > x0 && toB[k] !== toB[k - 1] + 1)) return null;
  }
  if (x1 > x0) return [toB[x0], toB[x1 - 1] + 1];
  // The neighbours must sit next to the insertion point in b too.
  const left = x0 === 0 ? -1 : toB[x0 - 1];
  const right = x1 === toB.length ? bLength : toB[x1];
  if ((x0 > 0 && left < 0) || (x1 < toB.length && right < 0)) return null;
  if (left + 1 !== right) return null;
  return [left + 1, left + 1];
}

// ---------------------------------------------------------------------------
// Release change marks written (SOM §11.9.3, *Release change marks*).
// ---------------------------------------------------------------------------

/** A value written as release change marks ({@link changeMarkText}). */
class SpecChangeMarkedText {
  constructor(
    text,
    options,
  ) {
    this.text = text;
    this.exact = options.exact;
    this.changed = options.changed;
    this.refusedMark = options.refusedMark ?? null;
  }

  /** Whether the write was refused ({@link refusedMark}). */
  get refused() {
    return this.refusedMark !== null;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      text: this.text,
      exact: this.exact,
      changed: this.changed,
      refusedMark: this.refusedMark,
    };
  }
}

/**
 * The range a mark covers in the value with every mark rejected, counted in
 * non-whitespace characters: its start, and its end (equal for an insertion
 * or a comment, which reject to nothing).
 */
function _rejectedRanges(value, marks) {
  const out = [];
  let n = 0;
  let pos = 0;
  for (const m of marks) {
    n += _nonSpaceCount(value.substring(pos, m.start));
    const ext = _nonSpaceCount(_markReplacement(m, false));
    out.push([n, n + ext]);
    n += ext;
    pos = m.end;
  }
  return out;
}

/**
 * Whether two ranges of {@link _rejectedRanges} overlap: they share a
 * character, or one is empty (an insertion) and lies within or at an edge of
 * the other.
 */
function _rangesOverlap(a, b) {
  if (a[0] === a[1]) return b[0] <= a[0] && a[0] <= b[1];
  if (b[0] === b[1]) return a[0] <= b[0] && b[0] <= a[1];
  return a[0] < b[1] && b[0] < a[1];
}

/**
 * Writes `text` into the value `current` of a release in work as release
 * change marks (SOM §11.9.3, *Release change marks*), the write path every
 * writer of a release goes through (`SpecChangeWriter`):
 *
 * 1. **The writer's text.** `text` equal to `current` is no change. Any other
 *    is read clean: its release change marks accepted, its review marks
 *    rejected (a proposal is never the writer's). Equal to the value as the
 *    release has it (`current` with its release change marks accepted and its
 *    review marks rejected), it is no change either.
 * 2. **The round original** is `current` with every mark rejected; the clean
 *    text is marked against it with {@link markChangeText}, so a second edit
 *    in the same round updates its marks and never nests one.
 * 3. **The tokens.** A mark equal to a release change mark of `current` (kind,
 *    old and new text, and place) keeps that mark's attribution and
 *    change-item tokens. Every other mark gets an attribution token for
 *    `author` and `changedAt` (none when both are null) and a change-item
 *    token naming the items of every release change mark of `current` it
 *    overlaps, in their order, then `changeItems` — first-written order, no
 *    item twice: two items changing one sentence make one mark naming both.
 * 4. **Review marks** of `current` (proposals and comments without a token)
 *    stay separate marks where they are ({@link transplantEdits}); an edit that
 *    touches or borders one is refused, naming it
 *    ({@link SpecChangeMarkedText.refusedMark}), and nothing changes.
 * 5. **Lines it leaves alone.** A line of `current` (a fenced code block, or
 *    lines a mark spans, count as one) whose text the new text still holds
 *    is kept as written, its marks and their tokens with it; only the runs
 *    of changed lines are marked again (steps 2–4). When the lines do not
 *    give the new text and the round original back, the whole value is
 *    marked again.
 * 6. **Marks it leaves alone on a changed line.** A release change mark whose
 *    text in the release the new text keeps whole is held while its run is
 *    marked again (one placeholder for its round-original and its release
 *    text) and put back as written, its tokens with it; the write's own change
 *    beside it becomes a mark of its own. When the marks put back do not give
 *    the new text and the round original, the run is marked as in steps 2–4.
 *
 * With `canonical` (a Markdown value, SOM §11.3 *Markdown inside a value*)
 * the two are compared in their canonical form first: a text that differs
 * from the release's only by what {@link specNormalizeValueMarkdown} rewrites
 * is no change. Any other is marked as written; the writer that stores the
 * canonical form (`SpecEditor`) normalizes the text it passes.
 */
function changeMarkText(
  current,
  text,
  options,
) {
  const changeItems = options.changeItems;
  const author = options.author ?? null;
  const changedAt = options.changedAt ?? null;
  if (text === current) {
    return new SpecChangeMarkedText(current, { exact: true, changed: false });
  }
  if (options.canonical === true) {
    const clean = _normalizeValueMarkdown(_decideWhere(text, (m) => m.release));
    const release = _decideWhere(current, (m) => m.release);
    if (clean === _normalizeValueMarkdown(release)) {
      return new SpecChangeMarkedText(current, { exact: true, changed: false });
    }
  }
  const clean = _decideWhere(text, (m) => m.release);
  if (clean === _decideWhere(current, (m) => m.release)) {
    return new SpecChangeMarkedText(current, { exact: true, changed: false });
  }
  return (
    _changeMarkByLine(current, clean, changeItems, author, changedAt) ??
    _changeMarkHolding(current, clean, changeItems, author, changedAt)
  );
}

/**
 * The units {@link changeMarkText} keeps or marks again: the lines of
 * `value`, a line break inside one of `marks` (from to end) or inside a
 * fenced code block joining two lines into one unit.
 */
function _lineUnits(value, marks) {
  const lines = value.split('\n');
  const code = _codeLines(lines);
  const units = [];
  let pos = 0;
  for (let k = 0; k < lines.length; k++) {
    const joins =
      k > 0 &&
      ((code[k] && code[k - 1]) || marks.some(([a, b]) => a < pos - 1 && pos - 1 < b));
    if (joins) {
      units[units.length - 1] = `${units[units.length - 1]}\n${lines[k]}`;
    } else {
      units.push(lines[k]);
    }
    pos += lines[k].length + 1;
  }
  return units;
}

/**
 * {@link changeMarkText} line by line (its step 5): null when `current` is
 * one unit, or when its units marked one by one do not read back as `clean`
 * and the round original.
 */
function _changeMarkByLine(
  current,
  clean,
  changeItems,
  author,
  changedAt,
) {
  const units = _lineUnits(
    current,
    _parse(current).marks.map((m) => [m.start, m.end]),
  );
  if (units.length < 2) return null;
  // A unit's text in the release; a whole line that only a mark held is
  // gone from it null.
  const cleans = units.map((u) => {
    const c = _decideWhere(u, (m) => m.release);
    return c.length === 0 && u.trim().length > 0 ? null : c;
  });
  const shown = [];
  for (let k = 0; k < units.length; k++) if (cleans[k] !== null) shown.push(k);
  if (shown.map((k) => cleans[k]).join('\n') !== _decideWhere(current, (m) => m.release)) {
    return null;
  }
  const target = _lineUnits(clean, []);
  const ops = _diff(
    shown.map((k) => ({ text: cleans[k], space: false })),
    target.map((t) => ({ text: t, space: false })),
  );
  // The units kept (a unit index) and the runs marked again (the units of
  // current, the new lines), in order.
  const segments = [];
  const put = (raw, neu, keep) => {
    const last = segments[segments.length - 1];
    if (last !== undefined && !last[2] && !keep) {
      last[0].push(...raw);
      last[1].push(...neu);
    } else {
      segments.push([raw, neu, keep]);
    }
  };
  const lastKept = () => segments.length > 0 && segments[segments.length - 1][2];
  let next = 0; // the next unit of current not yet placed
  let s = 0;
  let t = 0;
  for (const [kind] of ops) {
    if (kind === 2) {
      put([], [target[t++]], false);
      continue;
    }
    const k = shown[s++];
    // A gone line before it stays with a change beside it, else as written.
    const gone = [];
    for (let q = next; q < k; q++) gone.push(q);
    next = k + 1;
    if (kind === 0) {
      if (gone.length > 0) put(gone, [], lastKept());
      put([k], [], true);
      t++;
    } else {
      put([...gone, k], [], false);
    }
  }
  if (next < units.length) {
    const rest = [];
    for (let q = next; q < units.length; q++) rest.push(q);
    put(rest, [], lastKept());
  }
  if (!segments.some((g) => !g[2])) return null;
  const out = [];
  let exact = true;
  for (const [raw, neu, keep] of segments) {
    const run = raw.map((k) => units[k]).join('\n');
    if (keep) {
      out.push(run);
      continue;
    }
    const r = _changeMarkHolding(run, neu.join('\n'), changeItems, author, changedAt);
    if (r.refused) {
      return new SpecChangeMarkedText(current, {
        exact: r.exact,
        changed: false,
        refusedMark: r.refusedMark,
      });
    }
    exact = exact && r.exact;
    // A run whose lines are all gone, marked to nothing, leaves no line.
    if (r.text.length === 0 && neu.length === 0) continue;
    out.push(r.text);
  }
  const text = out.join('\n');
  if (
    _decideWhere(text, (m) => m.release) !== clean ||
    applyInlineMarksText(text, { accept: false }) !==
      applyInlineMarksText(current, { accept: false })
  ) {
    return null;
  }
  return new SpecChangeMarkedText(text, { exact, changed: text !== current });
}

/**
 * {@link _changeMarkValue} with the release change marks the edit leaves
 * alone held: each release change mark of `current` whose text in the release
 * the edit keeps whole and in one piece stands for one placeholder on both
 * sides — its round-original text and its release text — while the rest is
 * marked again, and is put back as written, its tokens with it (SOM §11.9.3,
 * *What a write leaves alone*). Falls back to {@link _changeMarkValue} when
 * nothing can be held, or when the marks put back do not give the new text
 * and the round original.
 */
function _changeMarkHolding(
  current,
  clean,
  changeItems,
  author,
  changedAt,
) {
  const held = _heldReleaseMarks(current, clean);
  if (held !== null) {
    const [cur, cln, markups] = held;
    const r = _changeMarkValue(cur, cln, changeItems, author, changedAt);
    if (!r.refused) {
      let text = r.text;
      let whole = true;
      for (let i = 0; i < markups.length; i++) {
        const p = _holdToken(i);
        if (text.split(p).length - 1 !== 1) {
          whole = false;
          break;
        }
        text = text.replace(p, () => markups[i]);
      }
      const marks = _parse(text).marks;
      if (
        whole &&
        markups.every((u) => marks.some((m) => text.substring(m.start, m.end) === u)) &&
        _decideWhere(text, (m) => m.release) === clean &&
        applyInlineMarksText(text, { accept: false }) ===
          applyInlineMarksText(current, { accept: false })
      ) {
        return new SpecChangeMarkedText(text, { exact: r.exact, changed: text !== current });
      }
    }
  }
  return _changeMarkValue(current, clean, changeItems, author, changedAt);
}

/**
 * The placeholder a held release change mark `i` stands for: a word of
 * private-use characters no value holds, which the token diff keeps or marks
 * whole like any word.
 */
function _holdToken(i) {
  return `\uE000${i}\uE001`;
}

/**
 * `current` and `clean` with the release change marks the edit leaves alone
 * replaced by their placeholders, and those marks as written (their tokens
 * with them), in order; null when there is none. A mark carrying a change
 * comment is not held (the comment travels with its change).
 */
function _heldReleaseMarks(current, clean) {
  const c = _parse(current);
  if (current.includes('\uE000') || clean.includes('\uE000')) return null;
  const commented = (k) =>
    c.marks.some((m) => m.quote !== null && m.changeIndex === k);
  const candidates = [];
  for (let k = 0; k < c.marks.length; k++) {
    if (c.marks[k].release && !commented(k)) candidates.push(k);
  }
  if (candidates.length === 0) return null;
  // `current` with the marks `ks` standing for their placeholders, in order.
  const withHolds = (ks) => {
    let out = current;
    for (let i = ks.length - 1; i >= 0; i--) {
      const m = c.marks[ks[i]];
      out = `${out.substring(0, m.start)}${_holdToken(i)}${out.substring(m.end)}`;
    }
    return out;
  };
  // The span each mark's text takes in the release text: what stands between
  // the text before and after its placeholder, the mark held alone (taking a
  // mark may move a space beside it).
  const release = _decideWhere(current, (m) => m.release);
  const spans = [];
  for (const k of candidates) {
    const one = _decideWhere(withHolds([k]), (m) => m.release);
    const p = _holdToken(0);
    const at = one.indexOf(p);
    const before = one.substring(0, at);
    const after = one.substring(at + p.length);
    const fits =
      at >= 0 &&
      before.length + after.length <= release.length &&
      release.startsWith(before) &&
      release.endsWith(after);
    spans.push(fits ? [before.length, release.length - after.length] : null);
  }
  // Where each span stands in the new text: every character kept, and
  // nothing inserted between them.
  const at = _keptCharacters(release, clean);
  const kept = [];
  const cleanSpans = [];
  for (let i = 0; i < candidates.length; i++) {
    const span = spans[i];
    if (span === null) continue;
    const [from, to] = span;
    if (from === to) continue;
    const first = at[from];
    let whole = first >= 0;
    for (let q = from; whole && q < to; q++) {
      whole = at[q] === first + (q - from);
    }
    if (!whole) continue;
    kept.push(candidates[i]);
    cleanSpans.push([first, first + (to - from)]);
  }
  if (kept.length === 0) return null;
  let cln = clean;
  for (let i = kept.length - 1; i >= 0; i--) {
    const [from, to] = cleanSpans[i];
    cln = `${cln.substring(0, from)}${_holdToken(i)}${cln.substring(to)}`;
  }
  return [withHolds(kept), cln, kept.map((k) => current.substring(c.marks[k].start, c.marks[k].end))];
}

/**
 * For each character of `a`, its index in `b` when the character diff keeps
 * it, else -1 (the shared start and end matched first).
 */
function _keptCharacters(a, b) {
  const out = new Array(a.length).fill(-1);
  let head = 0;
  while (head < a.length && head < b.length && a[head] === b[head]) {
    out[head] = head;
    head++;
  }
  let tail = 0;
  while (
    tail < a.length - head &&
    tail < b.length - head &&
    a[a.length - 1 - tail] === b[b.length - 1 - tail]
  ) {
    out[a.length - 1 - tail] = b.length - 1 - tail;
    tail++;
  }
  const am = a.substring(head, a.length - tail);
  const bm = b.substring(head, b.length - tail);
  const ops = _diff(
    am.split('').map((ch) => ({ text: ch, space: false })),
    bm.split('').map((ch) => ({ text: ch, space: false })),
  );
  let i = head;
  let j = head;
  for (const [kind] of ops) {
    if (kind === 0) {
      out[i++] = j++;
    } else if (kind === 1) {
      i++;
    } else {
      j++;
    }
  }
  return out;
}

/**
 * {@link changeMarkText} for the whole value (its steps 2–4), `clean` the
 * writer's text read clean.
 */
function _changeMarkValue(
  current,
  clean,
  changeItems,
  author,
  changedAt,
) {
  const c = _parse(current);
  // A change comment attached to a release change mark travels with it.
  const travels = (m) =>
    m.quote !== null && m.changeIndex !== null && c.marks[m.changeIndex].release;
  const reviewMarks = c.marks.filter((m) => !m.release && !travels(m));
  // The round original, without the proposals and with them.
  let withProposals = current;
  for (let k = c.marks.length - 1; k >= 0; k--) {
    const m = c.marks[k];
    if (m.release) {
      withProposals = _replaceMark(withProposals, m, _markReplacement(m, false), false);
    } else if (travels(m)) {
      withProposals = _replaceMark(withProposals, m, '');
    }
  }
  const original = applyInlineMarksText(withProposals, { accept: false });
  const marked = markChangeText(original, clean);
  // Each mark's tokens.
  const released = c.marks.filter((m) => m.release);
  const oldRanges = _rejectedRanges(current, c.marks);
  const releasedRanges = [];
  for (let k = 0; k < c.marks.length; k++) {
    if (c.marks[k].release) releasedRanges.push(oldRanges[k]);
  }
  const newMarks = _parse(marked.text).marks;
  const newRanges = _rejectedRanges(marked.text, newMarks);
  const used = released.map(() => false);
  // Which new mark each release change mark went to: the one keeping it, else
  // the first overlapping it; -1 when its change is undone.
  const wentTo = released.map(() => -1);
  const fresh = formatAttributionToken(author !== null ? [author] : [], [], changedAt);
  const inserts = [];
  for (let j = 0; j < newMarks.length; j++) {
    const m = newMarks[j];
    if (!_isChangeMark(m.kind)) continue;
    let token = null;
    for (let i = 0; i < released.length; i++) {
      const r = released[i];
      if (
        used[i] ||
        r.kind !== m.kind ||
        releasedRanges[i][0] !== newRanges[j][0] ||
        _markReplacement(r, false) !== _markReplacement(m, false) ||
        _markReplacement(r, true) !== _markReplacement(m, true)
      ) {
        continue;
      }
      used[i] = true;
      wentTo[i] = j;
      token = current.substring(r.bodyEnd, r.end);
      break;
    }
    if (token === null) {
      const items = [];
      for (let i = 0; i < released.length; i++) {
        if (!_rangesOverlap(releasedRanges[i], newRanges[j])) continue;
        if (wentTo[i] < 0) wentTo[i] = j;
        for (const item of released[i].changeItems) {
          if (!items.includes(item)) items.push(item);
        }
      }
      for (const item of changeItems) {
        if (!items.includes(item)) items.push(item);
      }
      token = `${fresh}${formatChangeToken(items)}`;
    }
    inserts.push([m.bodyEnd, token]);
  }
  // The change comments of the release change marks, after the mark their
  // change went to (attached again when it kept it), else where their change
  // stood (SOM §11.9.3: a comment on a change marked again detaches and keeps
  // its quote).
  const comments = [];
  for (let k = 0; k < c.marks.length; k++) {
    const m = c.marks[k];
    if (!travels(m)) continue;
    const target = c.marks[m.changeIndex];
    const i = released.indexOf(target);
    const markup = current.substring(m.start, m.end);
    const j = wentTo[i];
    comments.push([
      j >= 0 ? newMarks[j].bodyEnd : _placeAfter(marked.text, newMarks, releasedRanges[i][1]),
      markup,
    ]);
  }
  const all = [
    ...inserts.map(([at, token]) => [at, 0, token]),
    ...comments.map(([at, markup], k) => [at, 1 + k, markup]),
  ];
  all.sort((a, b) => (a[0] !== b[0] ? a[0] - b[0] : a[1] - b[1]));
  let out = marked.text;
  for (let k = all.length - 1; k >= 0; k--) {
    const [at, , token] = all[k];
    out = `${out.substring(0, at)}${token}${out.substring(at)}`;
  }
  // The proposals put back where they stood.
  if (reviewMarks.length > 0) {
    const kept = transplantEdits(original, out, withProposals);
    if (kept === null) {
      // Name the first proposal the edits cannot keep.
      for (const r of reviewMarks) {
        const alone = _decideWhere(current, (m) =>
          m.release ? false : m.start === r.start ? null : false,
        );
        if (transplantEdits(original, out, alone) === null) {
          return new SpecChangeMarkedText(current, {
            exact: marked.exact,
            changed: false,
            refusedMark: current.substring(r.start, r.end),
          });
        }
      }
      return new SpecChangeMarkedText(current, {
        exact: marked.exact,
        changed: false,
        refusedMark: current.substring(reviewMarks[0].start, reviewMarks[0].end),
      });
    }
    out = kept;
  }
  return new SpecChangeMarkedText(out, { exact: marked.exact, changed: out !== current });
}

module.exports = {
  SpecReviewAnnotationKind,
  SpecMarkKind,
  SpecMarkDecision,
  SpecMarkEntry,
  SpecMarkOutcome,
  SpecMarkIssue,
  SpecMarkReport,
  SpecReviewAnnotation,
  SpecReviewAnnotationCounts,
  SpecQuestionDraft,
  SpecQuestionOption,
  SpecParagraph,
  SpecReviewAnnotationError,
  SpecReviewAnnotations,
  SpecMarkSkip,
  SpecMarkRefusal,
  changeTokenProblem,
  formatChangeToken,
  formatCommentBlock,
  formatQuestionBlock,
  applyInlineMarksText,
  K_SPEC_HEADLINE_FIELD,
  hasReleaseChangeMarks,
  acceptReleaseChangesText,
  releaseCleanText,
  SpecReleaseChangeMark,
  releaseChangeMarksOf,
  conflictBlocksOf,
  rejectReleaseChangesText,
  decideAllMarksText,
  stripAnnotationsText,
  countAnnotationsText,
  annotationIssuesText,
  removeAnnotationBlocksText,
  replaceAnnotationBlocksText,
  SpecMarkedChange,
  markChangeText,
  SpecMarkVote,
  SpecIndividualAnswer,
  SpecConflictAlternative,
  SpecConflictOutcome,
  isReviewMemberId,
  isReviewTime,
  normalizeReviewTime,
  systemReviewTime,
  // Internal building blocks of spec_review_merge.js (not re-exported by index.js).
  reviewPieces,
  reviewMarks,
  decideReviewMarks,
  formatAttributionToken,
  withAttribution,
  reviewTeamAnswers,
  reviewTeamAnswerTimes,
  setIndividualAnswerText,
  formatConflictBlock,
  transplantEdits,
  SpecChangeMarkedText,
  changeMarkText,
};
