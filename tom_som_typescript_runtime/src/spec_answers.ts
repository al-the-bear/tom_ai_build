/**
 * The answers of a review round, extracted for a step folder (SOM §11.9.7) —
 * a port of `tom_som_dart_runtime/lib/src/spec_answers.dart`.
 *
 * A step of the TomSpecs process starts by collecting what the reviewer
 * wrote into the document — answers to the agent's questions, comments, and
 * optionally the questions still open, the inline comment threads and the
 * inline marks — into the step folder's `answers.md`. The annotations stay in the document; this reads
 * them through {@link SpecReviewAnnotations.list} and never writes.
 */

import { SpecDocument } from './spec_document';
import { SpecDocumentMarkdown } from './spec_document_markdown';
import { SpecModel } from './spec_model';
import {
  SpecMarkEntry,
  SpecMarkKind,
  SpecMarkKindValue,
  SpecReviewAnnotationKind,
  SpecReviewAnnotations,
} from './spec_review_annotations';

/** What an extracted entry is. */
export const SpecAnswerKind = {
  /** A question with an answer. */
  ANSWERED: 'answered',
  /** A question without an answer. */
  OPEN: 'open',
  /** A comment block. */
  COMMENT: 'comment',
  /** An inline mark. */
  MARK: 'mark',
  /**
   * An inline comment thread (SOM §11.9.3): a commented highlight, a change
   * comment or a comment mark, with the comment marks that answer it.
   */
  THREAD: 'thread',
} as const;

export type SpecAnswerKindValue = (typeof SpecAnswerKind)[keyof typeof SpecAnswerKind];

/** One comment of an inline comment thread. */
export class SpecThreadComment {
  /** The comment mark's id, `M-<n>` (for the thread's own comment, the id of the mark that opens the thread). */
  readonly id: string;
  /** The authors its attribution token names, joined with `, `; null without a token. */
  readonly author: string | null;
  /** The time in its attribution token, or null. */
  readonly at: string | null;
  /** The comment's text (of a change comment or a resolved comment, the text after its quote). */
  readonly text: string;

  constructor(init: { id: string; author?: string | null; at?: string | null; text: string }) {
    this.id = init.id;
    this.author = init.author ?? null;
    this.at = init.at ?? null;
    this.text = init.text;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { id: this.id, author: this.author, at: this.at, text: this.text };
  }
}

/** The constructor options of a {@link SpecAnswerEntry}. */
export interface SpecAnswerEntryInit {
  kind: SpecAnswerKindValue;
  id?: string | null;
  section: string;
  line: number;
  path: string;
  field?: string | null;
  topic?: string | null;
  combined?: boolean;
  text?: string;
  answer?: string;
  author?: string | null;
  markKind?: SpecMarkKindValue | null;
  oldText?: string | null;
  newText?: string | null;
  comment?: string | null;
  passage?: string | null;
  change?: string | null;
  status?: string | null;
  comments?: SpecThreadComment[];
}

/** One extracted entry. */
export class SpecAnswerEntry {
  /** What it is. */
  readonly kind: SpecAnswerKindValue;
  /** The question or comment id (`BQ-81`, `C-12`), or `M-<n>` for a mark; null for a comment without an id. */
  readonly id: string | null;
  /** The section-id chain of the rendition heading the entry sits under (`SBP > INSC > SYSUM`). */
  readonly section: string;
  /** The 1-based line in the document's Markdown rendition. */
  readonly line: number;
  /** The document path of the value holding the entry. */
  readonly path: string;
  /** The form field holding it, or null for content. */
  readonly field: string | null;
  /** A question's topic. */
  readonly topic: string | null;
  /** Whether a question is part of a combined form block. */
  readonly combined: boolean;
  /** A question's text, a comment's text, or a mark's markup. */
  readonly text: string;
  /** A question's answer (empty when open). */
  readonly answer: string;
  /** A comment's author. */
  readonly author: string | null;
  /** A mark's kind. */
  readonly markKind: SpecMarkKindValue | null;
  /** A mark's text when rejected. */
  readonly oldText: string | null;
  /** A mark's text when accepted. */
  readonly newText: string | null;
  /** A mark's comment. */
  readonly comment: string | null;
  /** A thread's passage: the highlighted text, or the text a resolved comment quotes; null for a change comment and a bare comment mark. */
  readonly passage: string | null;
  /** A change comment thread's change as markup (`{~~ 30 ~> 15 ~~}`). */
  readonly change: string | null;
  /** A thread's state: `resolved`, a change comment's `accepted` / `rejected`, or null while open. */
  readonly status: string | null;
  /** A thread's comments in the order written, its own comment first. */
  readonly comments: SpecThreadComment[];

  constructor(init: SpecAnswerEntryInit) {
    this.kind = init.kind;
    this.id = init.id ?? null;
    this.section = init.section;
    this.line = init.line;
    this.path = init.path;
    this.field = init.field ?? null;
    this.topic = init.topic ?? null;
    this.combined = init.combined ?? false;
    this.text = init.text ?? '';
    this.answer = init.answer ?? '';
    this.author = init.author ?? null;
    this.markKind = init.markKind ?? null;
    this.oldText = init.oldText ?? null;
    this.newText = init.newText ?? null;
    this.comment = init.comment ?? null;
    this.passage = init.passage ?? null;
    this.change = init.change ?? null;
    this.status = init.status ?? null;
    this.comments = init.comments ?? [];
  }

  /**
   * The canonical JSON form; `passage`, `change`, `status` and `comments`
   * appear on thread entries only.
   */
  toJson(): Record<string, unknown> {
    const json: Record<string, unknown> = {
      kind: this.kind,
      id: this.id,
      section: this.section,
      line: this.line,
      path: this.path,
      field: this.field,
      topic: this.topic,
      combined: this.combined,
      text: this.text,
      answer: this.answer,
      author: this.author,
      markKind: this.markKind,
      oldText: this.oldText,
      newText: this.newText,
      comment: this.comment,
    };
    if (this.kind === SpecAnswerKind.THREAD) {
      json.passage = this.passage;
      json.change = this.change;
      json.status = this.status;
      json.comments = this.comments.map((c) => c.toJson());
    }
    return json;
  }
}

/** The counts a step's closing item reports. */
export class SpecAnswerCounts {
  /** Questions with an answer. */
  readonly answered: number;
  /** Questions without one. */
  readonly open: number;
  /** Comment blocks. */
  readonly comments: number;
  /** Inline marks. */
  readonly marks: number;
  /** Inline comment threads. */
  readonly threads: number;

  constructor(
    init: {
      answered?: number;
      open?: number;
      comments?: number;
      marks?: number;
      threads?: number;
    } = {},
  ) {
    this.answered = init.answered ?? 0;
    this.open = init.open ?? 0;
    this.comments = init.comments ?? 0;
    this.marks = init.marks ?? 0;
    this.threads = init.threads ?? 0;
  }

  /** The sum of two counts. */
  plus(o: SpecAnswerCounts): SpecAnswerCounts {
    return new SpecAnswerCounts({
      answered: this.answered + o.answered,
      open: this.open + o.open,
      comments: this.comments + o.comments,
      marks: this.marks + o.marks,
      threads: this.threads + o.threads,
    });
  }

  /** The canonical JSON form. */
  toJson(): Record<string, number> {
    return {
      answered: this.answered,
      open: this.open,
      comments: this.comments,
      marks: this.marks,
      threads: this.threads,
    };
  }
}

/** The extraction of one document. */
export class SpecAnswerExtract {
  /** The document's label in `answers.md` (its file name, e.g. `tom_uam.sbp`). */
  readonly label: string;
  /** The document root's section id, written in front of a comment id (`SBP C-12`). */
  readonly qualifier: string;
  /** Every entry, in document order. */
  readonly entries: SpecAnswerEntry[];

  constructor(init: { label: string; qualifier: string; entries: SpecAnswerEntry[] }) {
    this.label = init.label;
    this.qualifier = init.qualifier;
    this.entries = init.entries;
  }

  /** The counts over {@link entries}. */
  get counts(): SpecAnswerCounts {
    let a = 0;
    let o = 0;
    let c = 0;
    let m = 0;
    let t = 0;
    for (const e of this.entries) {
      switch (e.kind) {
        case SpecAnswerKind.ANSWERED:
          a++;
          break;
        case SpecAnswerKind.OPEN:
          o++;
          break;
        case SpecAnswerKind.COMMENT:
          c++;
          break;
        case SpecAnswerKind.MARK:
          m++;
          break;
        case SpecAnswerKind.THREAD:
          t++;
          break;
      }
    }
    return new SpecAnswerCounts({ answered: a, open: o, comments: c, marks: m, threads: t });
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      label: this.label,
      qualifier: this.qualifier,
      entries: this.entries.map((e) => e.toJson()),
      counts: this.counts.toJson(),
    };
  }
}

const _heading = /^(#+) <!--\[([^\]]+)\]-->/;

/**
 * Extracts the annotations of `doc` (or of the subtree at `path`) with their
 * place in the document's Markdown rendition under `model`, in rendition
 * order (by line).
 */
export function extractAnswers(
  model: SpecModel,
  doc: SpecDocument,
  options: { label: string; path?: string | null },
): SpecAnswerExtract {
  const path = options.path ?? null;
  const root =
    model.roots.find((r) => doc.hasValuesUnder(r.sectionId ?? r.type)) ?? model.roots[0];
  const qualifier = root.sectionId ?? root.type;
  const rendition = new SpecDocumentMarkdown(model, doc).exportRootWithMap(root);
  const lines = rendition.markdown.split('\n');

  // The section-id chain of every heading line (1-based).
  const chains = new Map<number, string>();
  const stack: Array<[number, string]> = [];
  for (let i = 0; i < lines.length; i++) {
    const m = _heading.exec(lines[i]);
    if (m === null) continue;
    const level = m[1].length;
    while (stack.length > 0 && stack[stack.length - 1][0] >= level) {
      stack.pop();
    }
    stack.push([level, m[2]]);
    chains.set(i + 1, stack.map((e) => e[1]).join(' > '));
  }

  const headingKeys = [...rendition.headingPaths.keys()].sort((a, b) => a - b);
  // The heading line of a value: the heading whose path is the longest
  // prefix of the value's path (on equal length, the first).
  const headingLine = (valuePath: string): number => {
    let best = 0;
    let bestLen = -1;
    for (const l of headingKeys) {
      const hp = rendition.headingPaths.get(l)!;
      if ((valuePath === hp || valuePath.startsWith(`${hp}/`)) && hp.length > bestLen) {
        best = l;
        bestLen = hp.length;
      }
    }
    return best;
  };

  const chainAt = (line: number): string => {
    for (let l = line; l >= 1; l--) {
      const c = chains.get(l);
      if (c !== undefined) return c;
    }
    return qualifier;
  };

  const claimed = new Set<number>();
  // The rendition line of an annotation: the first unclaimed line after the
  // value's heading whose trimmed text is the annotation's first line. A
  // form field's first line renders behind its label (`Owner: …`).
  const locate = (
    valuePath: string,
    field: string | null,
    valueLine: number,
    firstLine: string,
  ): number => {
    const h = headingLine(valuePath);
    const want = firstLine.trim();
    const labelled =
      field === null || valueLine !== 0
        ? null
        : `${field[0].toUpperCase()}${field.substring(1)}: ${want}`.trim();
    for (let i = h; i < lines.length; i++) {
      const l = i + 1;
      if (l <= h || claimed.has(l)) continue;
      const t = lines[i].trim();
      if (t === want || (labelled !== null && t === labelled)) {
        claimed.add(l);
        return l;
      }
    }
    return h === 0 ? 1 : h;
  };

  const inScope = (p: string): boolean =>
    path === null || p === path || p.startsWith(`${path}/`);

  const api = new SpecReviewAnnotations(doc);
  // `list()` and `listMarks()` give the marks in the same order.
  const marks = api.listMarks();
  let markIndex = 0;
  const entries: SpecAnswerEntry[] = [];
  for (const a of api.list()) {
    // Every mark consumes its listing entry, in scope or not, so marks in a
    // subtree keep their document-wide `M-<n>` ids.
    const m = a.kind === SpecReviewAnnotationKind.MARK ? marks[markIndex++] : null;
    if (!inScope(a.path)) continue;
    const value =
      (a.field === null ? doc.content(a.path) : doc.formField(a.path, a.field)) ?? '';
    const first = value.split('\n')[a.line];
    switch (a.kind) {
      case SpecReviewAnnotationKind.QUESTION: {
        const line = locate(a.path, a.field, a.line, first);
        entries.push(
          new SpecAnswerEntry({
            kind: a.open ? SpecAnswerKind.OPEN : SpecAnswerKind.ANSWERED,
            id: a.id,
            section: chainAt(line),
            line,
            path: a.path,
            field: a.field,
            topic: a.topic,
            combined: a.combined,
            text: a.text,
            answer: a.answer,
          }),
        );
        break;
      }
      case SpecReviewAnnotationKind.COMMENT: {
        const line = locate(a.path, a.field, a.line, first);
        entries.push(
          new SpecAnswerEntry({
            kind: SpecAnswerKind.COMMENT,
            id: a.id,
            section: chainAt(line),
            line,
            path: a.path,
            field: a.field,
            text: a.text,
            author: a.author,
          }),
        );
        break;
      }
      case SpecReviewAnnotationKind.MARK: {
        const line = locate(a.path, a.field, a.line, first);
        // A line holding several marks is found once; later marks on it
        // share the line.
        claimed.delete(line);
        entries.push(
          new SpecAnswerEntry({
            kind: SpecAnswerKind.MARK,
            id: m!.id,
            section: chainAt(line),
            line,
            path: a.path,
            field: a.field,
            text: m!.markup,
            markKind: a.markKind,
            oldText: m!.oldText,
            newText: m!.newText,
            comment: a.comment,
          }),
        );
        break;
      }
    }
  }
  const placed = new Map<string, SpecAnswerEntry>();
  for (const e of entries) {
    if (e.kind === SpecAnswerKind.MARK) placed.set(e.id!, e);
  }
  entries.push(..._commentThreads(doc, marks, placed));
  // Rendition order: by line; entries on one line keep their order.
  const ordered = entries
    .map((e, i) => [i, e] as [number, SpecAnswerEntry])
    .sort((x, y) => (x[1].line !== y[1].line ? x[1].line - y[1].line : x[0] - y[0]))
    .map((x) => x[1]);
  return new SpecAnswerExtract({ label: options.label, qualifier, entries: ordered });
}

/** A resolved comment's quote: `[== passage ==| resolved]` (SOM §11.9.3). */
const _resolvedQuote = /^\[==\s*([\s\S]*?)\s*==\|\s*resolved\]\s*/;

/** The delimiters of a quoted change, by its kind. */
const _changeDelims: Record<string, [string, string]> = {
  insertion: ['{++ ', ' ++}'],
  deletion: ['{-- ', ' --}'],
  substitution: ['{~~ ', ' ~~}'],
};

/**
 * The inline comment threads among `marks` (SOM §11.9.3), each placed on the
 * line of the mark that opens it (`placed`: the mark entries in scope).
 *
 * A thread opens with a commented highlight, a change comment or any other
 * comment mark; a comment mark written directly after the mark before it
 * (after that mark's attribution token) whose text does not open with a
 * quote `[` answers the thread.
 */
function _commentThreads(
  doc: SpecDocument,
  marks: SpecMarkEntry[],
  placed: Map<string, SpecAnswerEntry>,
): SpecAnswerEntry[] {
  const out: SpecAnswerEntry[] = [];
  let key: string | null = null;
  let value = '';
  let cursor = 0;
  let prevEnd = -1;
  // The thread being read: its first mark, passage, change, state, comments.
  let first: SpecMarkEntry | null = null;
  let passage: string | null = null;
  let change: string | null = null;
  let status: string | null = null;
  let comments: SpecThreadComment[] = [];

  const commentOf = (m: SpecMarkEntry, text: string): SpecThreadComment =>
    new SpecThreadComment({
      id: m.id,
      author: m.authors.length === 0 ? null : m.authors.join(', '),
      at: m.changedAt,
      text,
    });

  const close = (): void => {
    const f = first;
    first = null;
    if (f === null) return;
    const at = placed.get(f.id);
    if (at === undefined) return;
    out.push(
      new SpecAnswerEntry({
        kind: SpecAnswerKind.THREAD,
        id: f.id,
        section: at.section,
        line: at.line,
        path: f.path,
        field: f.field,
        passage,
        change,
        status,
        comments,
      }),
    );
  };

  for (const m of marks) {
    const k = `${m.path}\u0000${m.field ?? ''}`;
    if (k !== key) {
      close();
      key = k;
      value = (m.field === null ? doc.content(m.path) : doc.formField(m.path, m.field)) ?? '';
      cursor = 0;
      prevEnd = -1;
    }
    // The marks of a value come in order, each written as its markup.
    const start = value.indexOf(m.markup, cursor);
    const adjacent = start === prevEnd;
    cursor = prevEnd = start + m.markup.length;
    const text = m.comment ?? '';
    if (
      m.markKind === SpecMarkKind.COMMENT &&
      m.quotedChange === null &&
      first !== null &&
      adjacent &&
      !text.startsWith('[')
    ) {
      comments.push(commentOf(m, text));
      continue;
    }
    close();
    if (m.markKind === SpecMarkKind.HIGHLIGHT && m.comment !== null) {
      first = m;
      passage = m.oldText;
      change = status = null;
      comments = [commentOf(m, text)];
    } else if (m.markKind === SpecMarkKind.COMMENT) {
      first = m;
      passage = change = status = null;
      const q = m.quotedChange;
      const resolved = _resolvedQuote.exec(text);
      let own = text;
      if (q !== null) {
        const d = _changeDelims[q.kind as string];
        change =
          q.kind === 'insertion'
            ? `${d[0]}${q.newText}${d[1]}`
            : q.kind === 'deletion'
              ? `${d[0]}${q.oldText}${d[1]}`
              : `${d[0]}${q.oldText} ~> ${q.newText}${d[1]}`;
        status = (q.outcome as string | null) ?? null;
      } else if (resolved !== null) {
        passage = resolved[1];
        status = 'resolved';
        own = text.substring(resolved[0].length);
      }
      comments = [commentOf(m, own)];
    }
  }
  close();
  return out;
}

/** What `answers.md` includes besides the answered questions and comments. */
export class SpecAnswerRenderOptions {
  /** List the questions still open. */
  readonly includeOpen: boolean;
  /** List the inline marks. */
  readonly includeMarks: boolean;
  /** List the inline comment threads, each as one entry: its passage, then each comment with its author and time. */
  readonly includeCommentThreads: boolean;
  /** The file's title. */
  readonly title: string;

  constructor(
    init: {
      includeOpen?: boolean;
      includeMarks?: boolean;
      includeCommentThreads?: boolean;
      title?: string;
    } = {},
  ) {
    this.includeOpen = init.includeOpen ?? false;
    this.includeMarks = init.includeMarks ?? false;
    this.includeCommentThreads = init.includeCommentThreads ?? false;
    this.title = init.title ?? 'Answers';
  }
}

/** A labelled value: `- **Label:** first line`, further lines indented two spaces. */
function _item(label: string, value: string): string {
  const ls = value.split('\n');
  let b = `- **${label}:**`;
  if (ls[0].length > 0) b += ` ${ls[0]}`;
  for (const l of ls.slice(1)) {
    b += l.length === 0 ? '\n' : `\n  ${l}`;
  }
  return b;
}

function _countLine(c: SpecAnswerCounts, o: SpecAnswerRenderOptions): string {
  const parts = [
    `${c.answered} answered question${c.answered === 1 ? '' : 's'}`,
    `${c.open} open question${c.open === 1 ? '' : 's'}`,
    `${c.comments} comment${c.comments === 1 ? '' : 's'}`,
  ];
  if (o.includeCommentThreads) {
    parts.push(`${c.threads} comment thread${c.threads === 1 ? '' : 's'}`);
  }
  if (o.includeMarks) parts.push(`${c.marks} inline mark${c.marks === 1 ? '' : 's'}`);
  return `${parts.join(', ')}.`;
}

function _entryHeading(x: SpecAnswerExtract, e: SpecAnswerEntry): string {
  switch (e.kind) {
    case SpecAnswerKind.ANSWERED:
    case SpecAnswerKind.OPEN:
      return `${e.id} — ${e.topic}`;
    case SpecAnswerKind.COMMENT:
      return e.id === null ? `Comment without id (line ${e.line})` : `${x.qualifier} ${e.id}`;
    case SpecAnswerKind.MARK:
      return `${e.id} — ${e.markKind}`;
    case SpecAnswerKind.THREAD:
      return `${e.id} — comment thread`;
  }
}

/**
 * Renders `extracts` as a step folder's `answers.md`: deterministic, grouped
 * per document in the order given, entries in document order.
 */
export function renderAnswers(
  extracts: SpecAnswerExtract[],
  options: SpecAnswerRenderOptions = new SpecAnswerRenderOptions(),
): string {
  let total = new SpecAnswerCounts();
  for (const x of extracts) {
    total = total.plus(x.counts);
  }
  const out: string[] = [`# ${options.title}`, '', _countLine(total, options)];
  for (const x of extracts) {
    out.push('', `## ${x.label}`, '', _countLine(x.counts, options));
    const section = (heading: string, kind: SpecAnswerKindValue): void => {
      const es = x.entries.filter((e) => e.kind === kind);
      out.push('', `### ${heading}`);
      if (es.length === 0) {
        out.push('', 'None.');
        return;
      }
      for (const e of es) {
        out.push(
          '',
          `#### ${_entryHeading(x, e)}`,
          '',
          _item('Section', `\`${e.section}\``),
          _item('Line', `${e.line}`),
        );
        if (e.field !== null) out.push(_item('Field', `\`${e.field}\``));
        switch (kind) {
          case SpecAnswerKind.ANSWERED:
          case SpecAnswerKind.OPEN:
            out.push(_item('Question', e.text));
            if (kind === SpecAnswerKind.ANSWERED) out.push(_item('Answer', e.answer));
            break;
          case SpecAnswerKind.COMMENT:
            if (e.author !== null) out.push(_item('Author', e.author));
            out.push(_item('Comment', e.text));
            break;
          case SpecAnswerKind.MARK:
            out.push(
              _item('Markup', `\`${e.text}\``),
              _item('Old', e.oldText ?? ''),
              _item('New', e.newText ?? ''),
            );
            if (e.comment !== null) out.push(_item('Note', e.comment));
            break;
          case SpecAnswerKind.THREAD:
            if (e.passage !== null) out.push(_item('Passage', e.passage));
            if (e.change !== null) out.push(_item('Change', `\`${e.change}\``));
            if (e.status !== null) out.push(_item('Status', e.status));
            out.push('- **Comments:**');
            for (const c of e.comments) {
              const who = [c.author, c.at].filter((v) => v !== null).join(', ');
              const ls = c.text.split('\n');
              let b = who.length === 0 ? `  - ${ls[0]}` : `  - **${who}:** ${ls[0]}`;
              for (const l of ls.slice(1)) {
                b += l.length === 0 ? '\n' : `\n    ${l}`;
              }
              out.push(b.trimEnd());
            }
            break;
        }
      }
    };
    section('Answered questions', SpecAnswerKind.ANSWERED);
    section('Comments', SpecAnswerKind.COMMENT);
    if (options.includeOpen) section('Open questions', SpecAnswerKind.OPEN);
    if (options.includeCommentThreads) section('Comment threads', SpecAnswerKind.THREAD);
    if (options.includeMarks) section('Inline marks', SpecAnswerKind.MARK);
  }
  return `${out.join('\n')}\n`;
}
