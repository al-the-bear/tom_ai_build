'use strict';

/**
 * The canonical form of Markdown inside a value (SOM §11.3, *Markdown inside
 * a value*) — a port of `tom_som_dart_runtime/lib/src/spec_value_markdown.dart`
 * (through its TypeScript twin).
 *
 * {@link specNormalizeValueMarkdown} writes a value's Markdown in the form the
 * workspace's Markdown lint accepts, without changing what it says: compact
 * tables, `*` emphasis, same-document references as `[ID]`, bold lines as
 * lead-ins, `{name}` placeholders, autolinked URLs, single blank lines and
 * two-space list nesting. Fenced code, code spans, blockquotes (which hold the
 * review notation's comment, question and conflict blocks), the inline review
 * marks and their tokens, the reading notation's fences, attributes and
 * citation shapes, and the divs the codec writes (`refs`, `records`,
 * `rejected`) pass through as written. The result is a fixed point:
 * normalizing it again changes nothing.
 */

const { specMarkdownTableRow } = require('./spec_markdown_table');
const { SpecNodeKind } = require('./spec_reflection');

/**
 * `text` in the canonical form of value Markdown (SOM §11.3).
 *
 * ```js
 * specNormalizeValueMarkdown('_Extrapolated — see x_notes.md._');
 * // '*Extrapolated — see x_notes.md.*'
 * ```
 */
function specNormalizeValueMarkdown(text) {
  const lines = text.split('\n');
  const kinds = _classify(lines);
  const inline = _normalizeInline(lines, kinds);
  return _normalizeBlocks(inline[0], inline[1]).join('\n');
}

/**
 * Whether the value at `path` (a form's `field`, when given) holds Markdown
 * the canonical form applies to (SOM §11.3, *Markdown inside a value*): the
 * text of a content leaf, a section's own body or a form's preamble, unless
 * it is an embedded member (rule 7); or a form field of type `String` that is
 * no `code`, `url`, enum or reference field. A headline (the reserved field
 * `@headline`), a typed scalar, an enum value, a scalar list item and a path
 * `reflection` does not resolve are not.
 */
function specValueIsMarkdown(reflection, path, field = null) {
  if (field === '@headline') return false;
  const r = reflection.resolve(path);
  if (r === null) return false;
  if (field === null) {
    return (
      r.kind !== SpecNodeKind.SCALAR &&
      r.kind !== SpecNodeKind.ENUM_VALUE &&
      r.kind !== SpecNodeKind.LIST_ITEM_SCALAR &&
      !_isEmbedded(r.field)
    );
  }
  if (r.kind !== SpecNodeKind.FORM) return false;
  for (const f of r.field?.formFields ?? []) {
    if (f.name !== field) continue;
    return (
      !f.code &&
      !f.url &&
      f.enumValues.length === 0 &&
      f.refersTo.length === 0 &&
      f.type.replace(/\?/g, '') === 'String'
    );
  }
  return false;
}

/**
 * Whether the value at `path` / `field` is a URL field (`Field.url`): stored
 * bare and never normalized as Markdown (SOM §11.3); {@link specUrlAutolink}
 * writes it, {@link specNormalizeUrlValue} reads it.
 *
 * @param {import('./spec_reflection').SpecReflection} reflection
 * @param {string} path
 * @param {string} field
 * @returns {boolean}
 */
function specValueIsUrl(reflection, path, field) {
  const r = reflection.resolve(path);
  if (r === null || r.kind !== SpecNodeKind.FORM) return false;
  for (const f of r.field?.formFields ?? []) {
    if (f.name === field) return f.url === true;
  }
  return false;
}

/** One absolute URL (`http`, `https`, `ftp`) and nothing else. */
const _oneUrl = /^(?:https?|ftp):\/\/[^\s<>`…{}]+$/;

/** One absolute URL as an autolink. */
const _oneAutolink = /^<((?:https?|ftp):\/\/[^\s<>`]+)>$/;

/**
 * A URL field's value as a rendition writes it (SOM §11.4): a value that is
 * one absolute URL as the autolink `<url>`, any other value as it is.
 *
 * @param {string} value
 * @returns {string}
 */
function specUrlAutolink(value) {
  return _oneUrl.test(value) ? `<${value}>` : value;
}

/**
 * A URL field's value in its stored form (SOM §11.3): an autolink `<url>`
 * that is the whole value is read as the bare URL; any other value stays as
 * it is. A fixed point, and the inverse of {@link specUrlAutolink}.
 *
 * @param {string} value
 * @returns {string}
 */
function specNormalizeUrlValue(value) {
  const m = _oneAutolink.exec(value.trim());
  return m === null ? value : m[1];
}

/**
 * The canonical form of the value at `path` / `field`: a Markdown value
 * ({@link specValueIsMarkdown}) normalized, a URL field's value
 * ({@link specValueIsUrl}) in its stored form, any other value as it is.
 *
 * @param {import('./spec_reflection').SpecReflection} reflection
 * @param {string} path
 * @param {string|null} field
 * @param {string} value
 * @returns {string}
 */
function specCanonicalValue(reflection, path, field, value) {
  if (specValueIsMarkdown(reflection, path, field)) {
    return specNormalizeValueMarkdown(value);
  }
  if (field !== null && field !== undefined && specValueIsUrl(reflection, path, field)) {
    return specNormalizeUrlValue(value);
  }
  return value;
}

/**
 * A copy of `doc` with every Markdown value ({@link specValueIsMarkdown}) in
 * its canonical form and every URL field's value ({@link specValueIsUrl}) in
 * its stored form: what reading the document's rendition stages (SOM §11.7),
 * so `parse(render(doc))` equals it.
 *
 * @param {import('./spec_model').SpecModel} model
 * @param {import('./spec_document').SpecDocument} doc
 * @returns {import('./spec_document').SpecDocument}
 */
function specCanonicalValues(model, doc) {
  // Required here: spec_document loads the codecs that load this module.
  const { SpecDocument } = require('./spec_document');
  const { SpecReflection } = require('./spec_reflection');
  const out = new SpecDocument();
  out.loadJson(doc.toJson());
  const reflection = new SpecReflection(model);
  for (const path of [...out.contentPaths]) {
    if (!specValueIsMarkdown(reflection, path)) continue;
    const v = out.content(path) ?? '';
    const c = specNormalizeValueMarkdown(v);
    if (c !== v) out.setContent(path, c);
  }
  for (const path of [...out.formPaths]) {
    for (const field of [...out.formFieldNames(path)]) {
      const v = out.formField(path, field) ?? '';
      const c = specCanonicalValue(reflection, path, field, v);
      if (c !== v) out.setFormField(path, field, c);
    }
  }
  return out;
}

/**
 * `markdown` (a rendition) with every bare same-document reference `[ID]` in
 * its prose written as a link to the heading's anchor (SOM §11.3, *Markdown
 * inside a value*): `[ID](#ID)`, or `[ID](#A/B/ID)` for the one qualified
 * anchor ending in `/ID`; `anchorOf` answers the anchor, null for none, and
 * the reference then stays `[ID]`. What the normalizer never touches is left
 * as written, so the parser's normalization reads every link written here
 * back as `[ID]`.
 */
function specLinkValueReferences(markdown, anchorOf) {
  const lines = markdown.split('\n');
  const kinds = _classify(lines);
  const out = [];
  let i = 0;
  while (i < lines.length) {
    if (kinds[i] !== _Line.PROSE) {
      out.push(lines[i++]);
      continue;
    }
    let j = i;
    while (j < lines.length && kinds[j] === _Line.PROSE) {
      j++;
    }
    const text = lines.slice(i, j).join('\n');
    out.push(text.includes('[') ? _linkReferences(text, anchorOf) : text);
    i = j;
  }
  return out.join('\n');
}

/**
 * A bare reference: `[ID]` not followed by a link destination, a second
 * bracket, span attributes or a definition's colon, and no image.
 */
const _bareReference = /(?<![\]!\\])\[([A-Za-z0-9][A-Za-z0-9_.-]*)\](?![(\[{:])/g;

function _linkReferences(text, anchorOf) {
  const [masked, m] = _maskLiterals(text);
  const s = masked.replace(_bareReference, (all, id) => {
    const anchor = anchorOf(id);
    return anchor === null ? all : `[${id}](#${anchor})`;
  });
  return m.restore(s);
}

/**
 * `text` with what the normalizer never touches inline masked: code spans,
 * escapes, review marks and tokens, citation shapes, span attributes, link
 * destinations, autolinks and allowed HTML.
 */
function _maskLiterals(text) {
  const m = new _Masks();
  let s = _maskCodeSpans(text, m);
  s = m.maskAll(s, _escape);
  for (const re of _reviewMarks) {
    s = m.maskAll(s, re);
  }
  s = m.maskAll(s, _citation);
  s = m.maskAll(s, _spanAttributes);
  s = m.maskAll(s, _linkDestination);
  s = m.maskAll(s, _autolink);
  s = m.maskAll(s, _allowedHtml);
  return [s, m];
}

/** What a line of a value is, for the normalizer. */
const _Line = Object.freeze({
  /** Text the normalizer writes canonically. */
  PROSE: 0,
  /** A fence line or a line inside fenced code: kept as written. */
  CODE: 1,
  /** A blockquote line: kept as written. */
  QUOTE: 2,
  /** A reading-notation div fence (`:::`): kept as written. */
  DIV: 3,
});

const _fenceOpen = /^ {0,3}(`{3,}|~{3,})(.*)$/;
const _fenceClose = /^ {0,3}(`{3,}|~{3,})\s*$/;
const _divFence = /^ {0,3}:{3,}/;
const _quoteLine = /^ {0,3}>/;

/**
 * The opening fence of a div the codec writes itself (SOM §11.3 rule 6): the
 * list bodies `refs` and `records` and an import's `rejected` blocks.
 */
const _codecDivOpen =
  /^ {0,3}:{3,}\s*(?:\{\.(?:refs|records|rejected)(?:[\s}])[^}]*\}?|(?:refs|records|rejected))\s*$/;
const _divClose = /^ {0,3}:{3,}\s*$/;

function _classify(lines) {
  const kinds = [];
  let fence = null;
  // Inside a div the codec writes (its fences included): kept as written, the
  // depth of the divs open in it.
  let codecDiv = 0;
  for (const line of lines) {
    if (codecDiv > 0) {
      kinds.push(_Line.DIV);
      if (_divClose.test(line)) {
        codecDiv--;
      } else if (_divFence.test(line)) {
        codecDiv++;
      }
      continue;
    }
    if (fence === null && _codecDivOpen.test(line)) {
      kinds.push(_Line.DIV);
      codecDiv = 1;
      continue;
    }
    if (fence !== null) {
      kinds.push(_Line.CODE);
      const close = _fenceClose.exec(line);
      if (close !== null && close[1][0] === fence[0] && close[1].length >= fence.length) {
        fence = null;
      }
      continue;
    }
    const open = _fenceOpen.exec(line);
    if (open !== null && !(open[1][0] === '`' && open[2].includes('`'))) {
      fence = open[1];
      kinds.push(_Line.CODE);
    } else if (_quoteLine.test(line)) {
      kinds.push(_Line.QUOTE);
    } else if (_divFence.test(line)) {
      kinds.push(_Line.DIV);
    } else {
      kinds.push(_Line.PROSE);
    }
  }
  return kinds;
}

// ---------------------------------------------------------------------------
// Inline: each run of prose lines, its literal parts masked.
// ---------------------------------------------------------------------------

/** A masked part: `<n>`. */
const _placeholder = /(\d+)/g;

class _Masks {
  constructor() {
    this.parts = [];
  }

  mask(s) {
    this.parts.push(s);
    return `${this.parts.length - 1}`;
  }

  maskAll(s, re) {
    return s.replace(re, (m) => this.mask(m));
  }

  restore(s) {
    let out = s;
    while (/(\d+)/.test(out)) {
      out = out.replace(_placeholder, (_m, n) => this.parts[Number(n)]);
    }
    return out;
  }
}

const _escape = /\\[!-/:-@[-`{-~]/g;
const _reviewMarks = [
  /\{\+\+[\s\S]*?\+\+\}/g,
  /\{--[\s\S]*?--\}/g,
  /\{~~[\s\S]*?~~\}/g,
  /\{==[\s\S]*?==\}/g,
  /\{>>[\s\S]*?<<\}/g,
  /\{[@#][^}\n]*\}/g,
];
const _citation = /\((?:->|<-|<~) [^()\n]*(?:\([^()\n]*\)[^()\n]*)*\)/g;
const _spanAttributes = /\]\{[^}\n]*\}/g;
const _sameDocumentLink = /\[([^[\]\n]+)\]\(#([^()\s]+)\)/g;
const _linkDestination = /\]\([^)\n]*\)/g;
const _autolink = /<(?:[A-Za-z][A-Za-z0-9+.-]{1,31}:[^\s<>]*|[^\s<>@]+@[^\s<>@]+)>/g;
const _allowedHtml = /<!--[\s\S]*?-->|<\/?(?:a|br|details|summary)(?:\s[^<>]*)?\/?>/gi;
const _placeholderTag =
  /(?<![\]\p{L}\p{N}])<([A-Za-z][A-Za-z0-9_.-]*(?: [A-Za-z0-9_.-]+)*)>/gu;
/** The marks of a schematic URL: an ellipsis or a `{placeholder}`. */
const _schematicUrl = /[…{}]/;
const _bareUrl = /(?<![\w/:.@-])(?:https?|ftp):\/\/[^\s<>]+/g;
const _strong = /(?<![\p{L}\p{N}_])__(?![\s_])([^\n]*?[^\s_])__(?![\p{L}\p{N}_])/gu;
const _emphasis = /(?<![\p{L}\p{N}_])_(?![\s_])([^\n]*?[^\s_])_(?![\p{L}\p{N}_])/gu;

function _normalizeInline(lines, kinds) {
  const out = [];
  let i = 0;
  while (i < lines.length) {
    if (kinds[i] !== _Line.PROSE) {
      out.push(lines[i++]);
      continue;
    }
    let j = i;
    while (j < lines.length && kinds[j] === _Line.PROSE) {
      j++;
    }
    out.push(..._inline(lines.slice(i, j).join('\n')).split('\n'));
    i = j;
  }
  return [out, kinds];
}

function _inline(text) {
  const m = new _Masks();
  let s = _maskCodeSpans(text, m);
  s = m.maskAll(s, _escape);
  for (const re of _reviewMarks) {
    s = m.maskAll(s, re);
  }
  s = m.maskAll(s, _citation);
  s = m.maskAll(s, _spanAttributes);
  // A reference to a section of this document is its id in brackets.
  s = s.replace(_sameDocumentLink, (all, id, anchor) => {
    const parts = anchor.split('/');
    return parts[parts.length - 1] === id ? `[${id}]` : all;
  });
  s = m.maskAll(s, _linkDestination);
  s = m.maskAll(s, _autolink);
  s = m.maskAll(s, _allowedHtml);
  s = s.replace(_placeholderTag, (_all, name) => `{${name}}`);
  s = s.replace(_bareUrl, (all) => {
    const [url, rest] = _trimUrl(all);
    // A schematic URL (`https://…/t/{slug}`) names no address: an autolink
    // would link to nothing, so it is left for the author (a code span).
    if (_schematicUrl.test(url)) return all;
    return `${m.mask(`<${url}>`)}${rest}`;
  });
  s = s.replace(_strong, (all, inner) => (inner.includes('*') ? all : `**${inner}**`));
  s = s.replace(_emphasis, (all, inner) => (inner.includes('*') ? all : `*${inner}*`));
  return m.restore(s);
}

/**
 * Masks every code span (CommonMark: a backtick run closed by the next run of
 * the same length); an unclosed run and an escaped backtick stay text.
 */
function _maskCodeSpans(s, m) {
  let b = '';
  let i = 0;
  while (i < s.length) {
    // A backslash escape outside a code span: an escaped backtick opens none.
    if (s[i] === '\\' && i + 1 < s.length) {
      b += s.substring(i, i + 2);
      i += 2;
      continue;
    }
    if (s[i] !== '`') {
      b += s[i++];
      continue;
    }
    let n = i;
    while (n < s.length && s[n] === '`') {
      n++;
    }
    const run = n - i;
    let k = n;
    let close = -1;
    while (k < s.length) {
      if (s[k] !== '`') {
        k++;
        continue;
      }
      let e = k;
      while (e < s.length && s[e] === '`') {
        e++;
      }
      if (e - k === run) {
        close = e;
        break;
      }
      k = e;
    }
    if (close < 0) {
      b += s.substring(i, n);
      i = n;
    } else {
      b += m.mask(s.substring(i, close));
      i = close;
    }
  }
  return b;
}

function _count(s, c) {
  return s.split(c).length - 1;
}

/**
 * A bare URL without the punctuation that ends its sentence (GFM's autolink
 * rule): trailing `.,:;!?'"*_` and a `)` the URL does not open.
 */
function _trimUrl(url) {
  let end = url.length;
  while (end > 0) {
    const c = url[end - 1];
    if ('.,:;!?\'"*_'.includes(c)) {
      end--;
    } else if (c === ')' && _count(url.substring(0, end), ')') > _count(url.substring(0, end), '(')) {
      end--;
    } else {
      break;
    }
  }
  return [url.substring(0, end), url.substring(end)];
}

// ---------------------------------------------------------------------------
// Blocks: tables, lead-ins, lists and blank lines, over the prose lines.
// ---------------------------------------------------------------------------

const _delimiterRow = /^ {0,3}\|?\s*:?-+:?\s*(?:\|\s*:?-+:?\s*)*\|?\s*$/;
const _boldLine = /^\*\*(?![\s*])([^*\n]*[^\s*])\*\*$/;
const _listItem = /^( *)([-*+]|\d{1,9}[.)])( +|$)/;
const _bulletItem = /^( *)[-*+] +\S/;

function _normalizeBlocks(lines, kinds) {
  let ls = lines.map((l, i) => [l, kinds[i]]);
  ls = _tables(ls);
  ls = _leadIns(ls);
  ls = _lists(ls);
  return _blankLines(ls);
}

function _isBlank(l) {
  return l[1] === _Line.PROSE && l[0].trim() === '';
}

/** Splits a table row on its unescaped pipes, the outer ones dropped. */
function _cells(row) {
  let r = row.trim();
  if (r.startsWith('|')) r = r.substring(1);
  if (r.endsWith('|') && !r.endsWith('\\|')) {
    r = r.substring(0, r.length - 1);
  }
  const cells = [];
  let b = '';
  for (let i = 0; i < r.length; i++) {
    if (r[i] === '\\' && i + 1 < r.length) {
      b += r[i] + r[i + 1];
      i++;
    } else if (r[i] === '|') {
      cells.push(b.trim());
      b = '';
    } else {
      b += r[i];
    }
  }
  cells.push(b.trim());
  return cells;
}

function _delimiterCell(c) {
  return `${c.startsWith(':') ? ':' : ''}---${c.endsWith(':') ? ':' : ''}`;
}

function _hasPipe(s) {
  return /(?<!\\)\|/.test(s);
}

function _tables(ls) {
  const out = [];
  let i = 0;
  while (i < ls.length) {
    const [line, kind] = ls[i];
    const isTable =
      kind === _Line.PROSE &&
      _hasPipe(line) &&
      i + 1 < ls.length &&
      ls[i + 1][1] === _Line.PROSE &&
      _hasPipe(ls[i + 1][0]) &&
      _delimiterRow.test(ls[i + 1][0]) &&
      _cells(line).length === _cells(ls[i + 1][0]).length;
    if (!isTable) {
      out.push(ls[i++]);
      continue;
    }
    if (out.length > 0 && !_isBlank(out[out.length - 1])) out.push(['', _Line.PROSE]);
    out.push(
      [specMarkdownTableRow(_cells(line)), _Line.PROSE],
      [specMarkdownTableRow(_cells(ls[i + 1][0]).map(_delimiterCell)), _Line.PROSE],
    );
    let j = i + 2;
    while (j < ls.length && ls[j][1] === _Line.PROSE && ls[j][0].trim() !== '' && _hasPipe(ls[j][0])) {
      out.push([specMarkdownTableRow(_cells(ls[j][0])), _Line.PROSE]);
      j++;
    }
    if (j < ls.length && !_isBlank(ls[j])) out.push(['', _Line.PROSE]);
    i = j;
  }
  return out;
}

/** Whether `l` can follow a bold line as the paragraph it heads. */
function _isParagraphLine(l) {
  return (
    l[1] === _Line.PROSE &&
    l[0].trim() !== '' &&
    !l[0].startsWith(' ') &&
    !l[0].startsWith('**') &&
    !l[0].startsWith('|') &&
    !l[0].startsWith('\\#') &&
    !l[0].startsWith('<') &&
    !_listItem.test(l[0])
  );
}

function _leadIns(ls) {
  const out = [];
  let i = 0;
  while (i < ls.length) {
    const [line, kind] = ls[i];
    const bold = kind === _Line.PROSE ? _boldLine.exec(line) : null;
    const startsBlock = out.length === 0 || _isBlank(out[out.length - 1]);
    if (bold !== null && startsBlock) {
      let j = i + 1;
      if (j < ls.length && _isBlank(ls[j])) j++;
      if (j < ls.length && _isParagraphLine(ls[j])) {
        const label = bold[1];
        const stop = '.:!?'.includes(label[label.length - 1]) ? '' : '.';
        out.push([`**${label}${stop}** ${ls[j][0]}`, _Line.PROSE]);
        i = j + 1;
        continue;
      }
    }
    out.push(ls[i++]);
  }
  return out;
}

/**
 * Bullet lists nested by three or four spaces are written with two-space
 * nesting, where that keeps the structure: every line of the list a bullet
 * item, every indent a multiple of the unit, no level skipped.
 */
function _lists(ls) {
  const out = [...ls];
  let i = 0;
  while (i < out.length) {
    if (out[i][1] !== _Line.PROSE || !_bulletItem.test(out[i][0])) {
      i++;
      continue;
    }
    let j = i;
    while (j < out.length && out[j][1] === _Line.PROSE && out[j][0].trim() !== '') {
      j++;
    }
    const block = out.slice(i, j);
    const indents = [];
    let safe = true;
    for (const [line] of block) {
      const m = _bulletItem.exec(line);
      if (m === null) {
        safe = false;
        break;
      }
      indents.push(m[1].length);
    }
    const nonZero = indents.filter((n) => n > 0);
    const unit = nonZero.length === 0 ? 0 : Math.min(...nonZero);
    // Four spaces under a two-column bullet still nest; more would read as
    // indented code, so only a unit of three or four is rewritten.
    if (safe && unit > 2 && unit <= 4 && indents[0] === 0) {
      let level = 0;
      for (const n of indents) {
        if (n % unit !== 0 || Math.trunc(n / unit) > level + 1) safe = false;
        level = Math.trunc(n / unit);
      }
      if (safe) {
        for (let k = 0; k < block.length; k++) {
          const lvl = Math.trunc(indents[k] / unit);
          out[i + k] = [`${'  '.repeat(lvl)}${block[k][0].substring(indents[k])}`, _Line.PROSE];
        }
      }
    }
    i = j;
  }
  return out;
}

/**
 * Single blank lines, none at the start or the end; a prose line of white
 * space alone is blank.
 */
function _blankLines(ls) {
  const out = [];
  let blank = false;
  for (const l of ls) {
    if (_isBlank(l)) {
      blank = out.length > 0;
      continue;
    }
    if (blank) out.push('');
    blank = false;
    out.push(l[0]);
  }
  return out;
}

/**
 * Whether `field` is an embedded member (SOM §11.3 rule 7): content of type
 * `Embedded` (its `contentType`, or the `@ContentType(type:)` annotation).
 */
function _isEmbedded(field) {
  if (field === null || field === undefined) return false;
  const annotation = field.annotation('ContentType');
  const type = field.contentType ?? annotation?.argument('type');
  return type === 'Embedded';
}

/**
 * The section ids the prose of a stored value names, for the instance tier's
 * prose-reference check (`danglingProseReference`, SOM §9) and the document
 * set's (`crossProseReferenceDangling`). Read from the prose lines only, with
 * what the normalizer never touches masked: fenced code, blockquotes, code
 * spans, review marks, citations and divs the codec writes name nothing.
 *
 * Answers `{sameDocument, bare, links}`: the ids of bare references `[ID]`
 * (a section of the same document); the section-id shaped words written
 * without brackets (`INEN-INTE-UC-12`: upper-case segments joined by hyphens,
 * two segments at least); and the links into another document,
 * `[ID](<file>#<anchor>)`, as `[id, file]` — each in the order the value
 * names them. Internal: not part of the package surface.
 *
 * @param {string} value
 * @returns {{sameDocument: string[], bare: string[], links: Array<[string, string]>}}
 */
function specProseReferences(value) {
  const same = [];
  const bare = [];
  const links = [];
  const lines = value.split('\n');
  const kinds = _classify(lines);
  let i = 0;
  while (i < lines.length) {
    if (kinds[i] !== _Line.PROSE) {
      i++;
      continue;
    }
    let j = i;
    while (j < lines.length && kinds[j] === _Line.PROSE) {
      j++;
    }
    const [s, m] = _maskLiterals(lines.slice(i, j).join('\n'));
    for (const x of s.matchAll(_bareReference)) {
      same.push(x[1]);
    }
    for (const x of s.matchAll(_maskedLink)) {
      const dest = m.parts[Number(x[2])];
      // `](<file>#<anchor>)`: a file before the hash names another document.
      const d = /^\]\(([^#()\s]+)#([^()\s]+)\)$/.exec(dest);
      if (d !== null) links.push([x[1], d[1]]);
    }
    for (const x of s.matchAll(_bareSectionId)) {
      bare.push(x[1]);
    }
    i = j;
  }
  return { sameDocument: same, bare, links };
}

/** A link whose destination `_maskLiterals` masked: `[text` and the mask. */
const _maskedLink = /\[([A-Za-z0-9][A-Za-z0-9_.-]*)\uE000(\d+)\uE001/g;

/**
 * A section-id shaped word outside brackets: upper-case letters and digits
 * in two segments at least, joined by single hyphens.
 */
const _bareSectionId =
  /(?<![A-Za-z0-9_\-[/#.:])([A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+)(?![A-Za-z0-9_-])/g;

module.exports = {
  specNormalizeValueMarkdown,
  specValueIsMarkdown,
  specValueIsUrl,
  specUrlAutolink,
  specNormalizeUrlValue,
  specCanonicalValue,
  specCanonicalValues,
  specLinkValueReferences,
  specProseReferences,
  // Internal: whether a field is an embedded member (not prose).
  specFieldIsEmbedded: _isEmbedded,
};
