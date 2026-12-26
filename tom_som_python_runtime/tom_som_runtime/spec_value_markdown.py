"""The canonical form of Markdown inside a value (SOM §11.3, *Markdown inside
a value*) — a port of `tom_som_dart_runtime/lib/src/spec_value_markdown.dart`
(through its TypeScript twin).

:func:`spec_normalize_value_markdown` writes a value's Markdown in the form the
workspace's Markdown lint accepts, without changing what it says: compact
tables, ``*`` emphasis, same-document references as ``[ID]``, bold lines as
lead-ins, ``{name}`` placeholders, autolinked URLs, single blank lines and
two-space list nesting. Fenced code, code spans, blockquotes (which hold the
review notation's comment, question and conflict blocks), the inline review
marks and their tokens, the reading notation's fences, attributes and citation
shapes, and the divs the codec writes (``refs``, ``records``, ``rejected``)
pass through as written. The result is a fixed point: normalizing it again
changes nothing.

The patterns read as the reference's do: ``\\s`` and ``trim()`` are
JavaScript's white space (:data:`_WS`), ``\\w`` in a lookbehind is ASCII, a
letter-or-digit class is Python's Unicode ``\\w`` without ``_``, and ``$`` is
the end of the text.
"""

from __future__ import annotations

import re
from typing import Callable, NamedTuple, Optional

from .spec_document import SpecDocument
from .spec_markdown_table import spec_markdown_table_row
from .spec_model import SpecModel
from .spec_reflection import SpecNodeKind, SpecReflection

# The white space JavaScript's `\s` and `trim()` know, which the reference
# decides by (Python's own `\s` and `str.strip` know more).
_WS = (
    "\t\n\x0b\x0c\r \xa0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff"
)
_WS_CHARS = (
    "\t\n\x0b\x0c\r \xa0\u1680"
    + "".join(chr(c) for c in range(0x2000, 0x200B))
    + "\u2028\u2029\u202f\u205f\u3000\ufeff"
)
_S = f"[{_WS}]"
_NS = f"[^{_WS}]"


def _trim(s: str) -> str:
    return s.strip(_WS_CHARS)


def spec_normalize_value_markdown(text: str) -> str:
    """*text* in the canonical form of value Markdown (SOM §11.3).

    >>> spec_normalize_value_markdown("_Extrapolated — see x_notes.md._")
    '*Extrapolated — see x_notes.md.*'
    """
    lines = text.split("\n")
    kinds = _classify(lines)
    inline = _normalize_inline(lines, kinds)
    return "\n".join(_normalize_blocks(inline, kinds))


def spec_value_is_markdown(
    reflection: SpecReflection, path: str, field: Optional[str] = None
) -> bool:
    """Whether the value at *path* (a form's *field*, when given) holds
    Markdown the canonical form applies to (SOM §11.3, *Markdown inside a
    value*): the text of a content leaf, a section's own body or a form's
    preamble, unless it is an embedded member (rule 7); or a form field of
    type ``String`` that is no ``code``, ``url``, enum or reference field. A
    headline
    (the reserved field ``@headline``), a typed scalar, an enum value, a
    scalar list item and a path *reflection* does not resolve are not."""
    if field == "@headline":
        return False
    r = reflection.resolve(path)
    if r is None:
        return False
    if field is None:
        return (
            r.kind is not SpecNodeKind.SCALAR
            and r.kind is not SpecNodeKind.ENUM_VALUE
            and r.kind is not SpecNodeKind.LIST_ITEM_SCALAR
            and not _is_embedded(r.field)
        )
    if r.kind is not SpecNodeKind.FORM:
        return False
    for f in (r.field.form_fields if r.field is not None else []):
        if f.name != field:
            continue
        return (
            not f.code
            and not f.url
            and not f.enum_values
            and not f.refers_to
            and (f.type or "").replace("?", "") == "String"
        )
    return False


def spec_value_is_url(reflection: SpecReflection, path: str, field: str) -> bool:
    """Whether the value at *path* / *field* is a URL field (``Field.url``):
    stored bare and never normalized as Markdown (SOM §11.3);
    :func:`spec_url_autolink` writes it, :func:`spec_normalize_url_value`
    reads it."""
    r = reflection.resolve(path)
    if r is None or r.kind is not SpecNodeKind.FORM:
        return False
    for f in (r.field.form_fields if r.field is not None else []):
        if f.name == field:
            return bool(f.url)
    return False


# One absolute URL (`http`, `https`, `ftp`) and nothing else.
_ONE_URL = re.compile(rf"(?:https?|ftp)://[^{_WS}<>`…{{}}]+")
# One absolute URL as an autolink.
_ONE_AUTOLINK = re.compile(rf"<((?:https?|ftp)://[^{_WS}<>`]+)>")


def spec_url_autolink(value: str) -> str:
    """A URL field's value as a rendition writes it (SOM §11.4): a value that
    is one absolute URL as the autolink ``<url>``, any other value as it is."""
    return f"<{value}>" if _ONE_URL.fullmatch(value) else value


def spec_normalize_url_value(value: str) -> str:
    """A URL field's value in its stored form (SOM §11.3): an autolink
    ``<url>`` that is the whole value is read as the bare URL; any other value
    stays as it is. A fixed point, and the inverse of
    :func:`spec_url_autolink`."""
    m = _ONE_AUTOLINK.fullmatch(_trim(value))
    return value if m is None else m.group(1)


def spec_canonical_value(
    reflection: SpecReflection, path: str, field: Optional[str], value: str
) -> str:
    """The canonical form of the value at *path* / *field*: a Markdown value
    (:func:`spec_value_is_markdown`) normalized, a URL field's value
    (:func:`spec_value_is_url`) in its stored form, any other value as it
    is."""
    if spec_value_is_markdown(reflection, path, field):
        return spec_normalize_value_markdown(value)
    if field is not None and spec_value_is_url(reflection, path, field):
        return spec_normalize_url_value(value)
    return value


def spec_canonical_values(model: SpecModel, doc: SpecDocument) -> SpecDocument:
    """A copy of *doc* with every Markdown value (:func:`spec_value_is_markdown`)
    in its canonical form and every URL field's value
    (:func:`spec_value_is_url`) in its stored form: what reading the
    document's rendition stages (SOM §11.7), so ``parse(render(doc))`` equals
    it."""
    out = SpecDocument()
    out.load_json(doc.to_json())
    reflection = SpecReflection(model)
    for path in list(out.content_paths):
        if not spec_value_is_markdown(reflection, path):
            continue
        v = out.content(path) or ""
        c = spec_normalize_value_markdown(v)
        if c != v:
            out.set_content(path, c)
    for path in list(out.form_paths):
        for field in list(out.form_field_names(path)):
            v = out.form_field(path, field) or ""
            c = spec_canonical_value(reflection, path, field, v)
            if c != v:
                out.set_form_field(path, field, c)
    return out


def _is_embedded(field) -> bool:
    """Whether *field* is an embedded member (SOM §11.3 rule 7): content of
    type ``Embedded`` (its ``contentType``, or the ``@ContentType(type:)``
    annotation)."""
    if field is None:
        return False
    annotation = field.annotation("ContentType")
    kind = field.content_type
    if kind is None and annotation is not None:
        kind = annotation.argument("type")
    return kind == "Embedded"


def spec_link_value_references(
    markdown: str, anchor_of: Callable[[str], Optional[str]]
) -> str:
    """*markdown* (a rendition) with every bare same-document reference
    ``[ID]`` in its prose written as a link to the heading's anchor (SOM §11.3,
    *Markdown inside a value*): ``[ID](#ID)``, or ``[ID](#A/B/ID)`` for the one
    qualified anchor ending in ``/ID``; *anchor_of* answers the anchor,
    ``None`` for none, and the reference then stays ``[ID]``. What the
    normalizer never touches is left as written, so the parser's normalization
    reads every link written here back as ``[ID]``."""
    lines = markdown.split("\n")
    kinds = _classify(lines)
    out: list[str] = []
    i = 0
    while i < len(lines):
        if kinds[i] != _PROSE:
            out.append(lines[i])
            i += 1
            continue
        j = i
        while j < len(lines) and kinds[j] == _PROSE:
            j += 1
        text = "\n".join(lines[i:j])
        out.append(_link_references(text, anchor_of) if "[" in text else text)
        i = j
    return "\n".join(out)


#: A bare reference: ``[ID]`` not followed by a link destination, a second
#: bracket, span attributes or a definition's colon, and no image.
_BARE_REFERENCE = re.compile(
    r"(?<![\]!\\])\[([A-Za-z0-9][A-Za-z0-9_.-]*)\](?![(\[{:])"
)


def _link_references(text: str, anchor_of: Callable[[str], Optional[str]]) -> str:
    masked, m = _mask_literals(text)

    def link(x: "re.Match[str]") -> str:
        anchor = anchor_of(x.group(1))
        return x.group(0) if anchor is None else f"[{x.group(1)}](#{anchor})"

    return m.restore(_BARE_REFERENCE.sub(link, masked))


def _mask_literals(text: str) -> "tuple[str, _Masks]":
    """*text* with what the normalizer never touches inline masked: code
    spans, escapes, review marks and tokens, citation shapes, span attributes,
    link destinations, autolinks and allowed HTML."""
    m = _Masks()
    s = _mask_code_spans(text, m)
    s = m.mask_all(s, _ESCAPE)
    for r in _REVIEW_MARKS:
        s = m.mask_all(s, r)
    s = m.mask_all(s, _CITATION)
    s = m.mask_all(s, _SPAN_ATTRIBUTES)
    s = m.mask_all(s, _LINK_DESTINATION)
    s = m.mask_all(s, _AUTOLINK)
    s = m.mask_all(s, _ALLOWED_HTML)
    return s, m


# What a line of a value is, for the normalizer.
#: Text the normalizer writes canonically.
_PROSE = 0
#: A fence line or a line inside fenced code: kept as written.
_CODE = 1
#: A blockquote line: kept as written.
_QUOTE = 2
#: A reading-notation div fence (``:::``): kept as written.
_DIV = 3

_FENCE_OPEN = re.compile(r"^ {0,3}(`{3,}|~{3,})([^\n\r\u2028\u2029]*)\Z")
_FENCE_CLOSE = re.compile(rf"^ {{0,3}}(`{{3,}}|~{{3,}}){_S}*\Z")
_DIV_FENCE = re.compile(r"^ {0,3}:{3,}")
_QUOTE_LINE = re.compile(r"^ {0,3}>")

#: The opening fence of a div the codec writes itself (SOM §11.3 rule 6): the
#: list bodies ``refs`` and ``records`` and an import's ``rejected`` blocks.
_CODEC_DIV_OPEN = re.compile(
    rf"^ {{0,3}}:{{3,}}{_S}*(?:\{{\.(?:refs|records|rejected)(?:[{_WS}}}])[^}}]*\}}?"
    rf"|(?:refs|records|rejected)){_S}*\Z"
)
_DIV_CLOSE = re.compile(rf"^ {{0,3}}:{{3,}}{_S}*\Z")


def _classify(lines: list[str]) -> list[int]:
    kinds: list[int] = []
    fence: Optional[str] = None
    # Inside a div the codec writes (its fences included): kept as written,
    # the depth of the divs open in it.
    codec_div = 0
    for line in lines:
        if codec_div > 0:
            kinds.append(_DIV)
            if _DIV_CLOSE.search(line):
                codec_div -= 1
            elif _DIV_FENCE.search(line):
                codec_div += 1
            continue
        if fence is None and _CODEC_DIV_OPEN.search(line):
            kinds.append(_DIV)
            codec_div = 1
            continue
        if fence is not None:
            kinds.append(_CODE)
            close = _FENCE_CLOSE.search(line)
            if (
                close is not None
                and close.group(1)[0] == fence[0]
                and len(close.group(1)) >= len(fence)
            ):
                fence = None
            continue
        opened = _FENCE_OPEN.search(line)
        if opened is not None and not (
            opened.group(1)[0] == "`" and "`" in opened.group(2)
        ):
            fence = opened.group(1)
            kinds.append(_CODE)
        elif _QUOTE_LINE.search(line):
            kinds.append(_QUOTE)
        elif _DIV_FENCE.search(line):
            kinds.append(_DIV)
        else:
            kinds.append(_PROSE)
    return kinds


# ---------------------------------------------------------------------------
# Inline: each run of prose lines, its literal parts masked.
# ---------------------------------------------------------------------------

#: A masked part: ``\uE000<n>\uE001``.
_PLACEHOLDER = re.compile("\ue000([0-9]+)\ue001")


class _Masks:
    def __init__(self) -> None:
        self.parts: list[str] = []

    def mask(self, s: str) -> str:
        self.parts.append(s)
        return f"\ue000{len(self.parts) - 1}\ue001"

    def mask_all(self, s: str, r: "re.Pattern[str]") -> str:
        return r.sub(lambda x: self.mask(x.group(0)), s)

    def restore(self, s: str) -> str:
        out = s
        while _PLACEHOLDER.search(out):
            out = _PLACEHOLDER.sub(lambda x: self.parts[int(x.group(1))], out)
        return out


_ESCAPE = re.compile(r"\\[!-/:-@\[-`{-~]")
_REVIEW_MARKS = [
    re.compile(r"\{\+\+[\s\S]*?\+\+\}"),
    re.compile(r"\{--[\s\S]*?--\}"),
    re.compile(r"\{~~[\s\S]*?~~\}"),
    re.compile(r"\{==[\s\S]*?==\}"),
    re.compile(r"\{>>[\s\S]*?<<\}"),
    re.compile(r"\{[@#][^}\n]*\}"),
]
_CITATION = re.compile(r"\((?:->|<-|<~) [^()\n]*(?:\([^()\n]*\)[^()\n]*)*\)")
_SPAN_ATTRIBUTES = re.compile(r"\]\{[^}\n]*\}")
_SAME_DOCUMENT_LINK = re.compile(rf"\[([^\[\]\n]+)\]\(#([^(){_WS}]+)\)")
_LINK_DESTINATION = re.compile(r"\]\([^)\n]*\)")
_AUTOLINK = re.compile(
    rf"<(?:[A-Za-z][A-Za-z0-9+.-]{{1,31}}:[^{_WS}<>]*|[^{_WS}<>@]+@[^{_WS}<>@]+)>"
)
# ASCII case folding only, as JavaScript's `i` without `u`.
_ALLOWED_HTML = re.compile(
    rf"<!--[\s\S]*?-->|</?(?:a|br|details|summary)(?:{_S}[^<>]*)?/?>",
    re.IGNORECASE | re.ASCII,
)
# `(?<![\]\p{L}\p{N}])`: a letter or digit is Unicode `\w` without `_`.
_PLACEHOLDER_TAG = re.compile(
    r"(?<!\])(?<![^\W_])<([A-Za-z][A-Za-z0-9_.-]*(?: [A-Za-z0-9_.-]+)*)>"
)
# JavaScript's `\w` (no `u` flag) is ASCII.
# The marks of a schematic URL: an ellipsis or a `{placeholder}`.
_SCHEMATIC_URL = re.compile(r"[…{}]")
_BARE_URL = re.compile(rf"(?<![A-Za-z0-9_/:.@-])(?:https?|ftp)://[^{_WS}<>]+")
# `[\p{L}\p{N}_]` is Unicode `\w`.
_STRONG = re.compile(rf"(?<!\w)__(?![{_WS}_])([^\n]*?[^{_WS}_])__(?!\w)")
_EMPHASIS = re.compile(rf"(?<!\w)_(?![{_WS}_])([^\n]*?[^{_WS}_])_(?!\w)")


def _normalize_inline(lines: list[str], kinds: list[int]) -> list[str]:
    out: list[str] = []
    i = 0
    while i < len(lines):
        if kinds[i] != _PROSE:
            out.append(lines[i])
            i += 1
            continue
        j = i
        while j < len(lines) and kinds[j] == _PROSE:
            j += 1
        out.extend(_inline("\n".join(lines[i:j])).split("\n"))
        i = j
    return out


def _inline(text: str) -> str:
    m = _Masks()
    s = _mask_code_spans(text, m)
    s = m.mask_all(s, _ESCAPE)
    for r in _REVIEW_MARKS:
        s = m.mask_all(s, r)
    s = m.mask_all(s, _CITATION)
    s = m.mask_all(s, _SPAN_ATTRIBUTES)

    # A reference to a section of this document is its id in brackets.
    def same_document(x: "re.Match[str]") -> str:
        ident, anchor = x.group(1), x.group(2)
        return f"[{ident}]" if anchor.split("/")[-1] == ident else x.group(0)

    s = _SAME_DOCUMENT_LINK.sub(same_document, s)
    s = m.mask_all(s, _LINK_DESTINATION)
    s = m.mask_all(s, _AUTOLINK)
    s = m.mask_all(s, _ALLOWED_HTML)
    s = _PLACEHOLDER_TAG.sub(lambda x: f"{{{x.group(1)}}}", s)

    def bare_url(x: "re.Match[str]") -> str:
        url, rest = _trim_url(x.group(0))
        # A schematic URL (`https://…/t/{slug}`) names no address: an autolink
        # would link to nothing, so it is left for the author (a code span).
        if _SCHEMATIC_URL.search(url):
            return x.group(0)
        return f"{m.mask(f'<{url}>')}{rest}"

    s = _BARE_URL.sub(bare_url, s)
    s = _STRONG.sub(
        lambda x: x.group(0) if "*" in x.group(1) else f"**{x.group(1)}**", s
    )
    s = _EMPHASIS.sub(
        lambda x: x.group(0) if "*" in x.group(1) else f"*{x.group(1)}*", s
    )
    return m.restore(s)


def _mask_code_spans(s: str, m: _Masks) -> str:
    """Masks every code span (CommonMark: a backtick run closed by the next
    run of the same length); an unclosed run and an escaped backtick stay
    text."""
    b: list[str] = []
    i = 0
    n_s = len(s)
    while i < n_s:
        # A backslash escape outside a code span: an escaped backtick opens
        # none.
        if s[i] == "\\" and i + 1 < n_s:
            b.append(s[i : i + 2])
            i += 2
            continue
        if s[i] != "`":
            b.append(s[i])
            i += 1
            continue
        n = i
        while n < n_s and s[n] == "`":
            n += 1
        run = n - i
        k = n
        close = -1
        while k < n_s:
            if s[k] != "`":
                k += 1
                continue
            e = k
            while e < n_s and s[e] == "`":
                e += 1
            if e - k == run:
                close = e
                break
            k = e
        if close < 0:
            b.append(s[i:n])
            i = n
        else:
            b.append(m.mask(s[i:close]))
            i = close
    return "".join(b)


def _trim_url(url: str) -> tuple[str, str]:
    """A bare URL without the punctuation that ends its sentence (GFM's
    autolink rule): trailing ``.,:;!?'"*_`` and a ``)`` the URL does not
    open."""
    end = len(url)
    while end > 0:
        c = url[end - 1]
        if c in ".,:;!?'\"*_":
            end -= 1
        elif c == ")" and url[:end].count(")") > url[:end].count("("):
            end -= 1
        else:
            break
    return url[:end], url[end:]


# ---------------------------------------------------------------------------
# Blocks: tables, lead-ins, lists and blank lines, over the prose lines.
# ---------------------------------------------------------------------------

_DELIMITER_ROW = re.compile(
    rf"^ {{0,3}}\|?{_S}*:?-+:?{_S}*(?:\|{_S}*:?-+:?{_S}*)*\|?{_S}*\Z"
)
_BOLD_LINE = re.compile(rf"^\*\*(?![{_WS}*])([^*\n]*[^{_WS}*])\*\*\Z")
_LIST_ITEM = re.compile(r"^( *)([-*+]|[0-9]{1,9}[.)])( +|\Z)")
_BULLET_ITEM = re.compile(rf"^( *)[-*+] +{_NS}")
_UNESCAPED_PIPE = re.compile(r"(?<!\\)\|")

_Entry = tuple[str, int]


def _normalize_blocks(lines: list[str], kinds: list[int]) -> list[str]:
    ls: list[_Entry] = [(line, kinds[i]) for i, line in enumerate(lines)]
    ls = _tables(ls)
    ls = _lead_ins(ls)
    ls = _lists(ls)
    return _blank_lines(ls)


def _is_blank(entry: _Entry) -> bool:
    return entry[1] == _PROSE and _trim(entry[0]) == ""


def _cells(row: str) -> list[str]:
    """Splits a table row on its unescaped pipes, the outer ones dropped."""
    r = _trim(row)
    if r.startswith("|"):
        r = r[1:]
    if r.endswith("|") and not r.endswith("\\|"):
        r = r[:-1]
    cells: list[str] = []
    b: list[str] = []
    i = 0
    while i < len(r):
        if r[i] == "\\" and i + 1 < len(r):
            b.append(r[i] + r[i + 1])
            i += 2
            continue
        if r[i] == "|":
            cells.append(_trim("".join(b)))
            b = []
        else:
            b.append(r[i])
        i += 1
    cells.append(_trim("".join(b)))
    return cells


def _delimiter_cell(c: str) -> str:
    return f"{':' if c.startswith(':') else ''}---{':' if c.endswith(':') else ''}"


def _has_pipe(s: str) -> bool:
    return _UNESCAPED_PIPE.search(s) is not None


def _tables(ls: list[_Entry]) -> list[_Entry]:
    out: list[_Entry] = []
    i = 0
    while i < len(ls):
        line, kind = ls[i]
        is_table = (
            kind == _PROSE
            and _has_pipe(line)
            and i + 1 < len(ls)
            and ls[i + 1][1] == _PROSE
            and _has_pipe(ls[i + 1][0])
            and _DELIMITER_ROW.search(ls[i + 1][0]) is not None
            and len(_cells(line)) == len(_cells(ls[i + 1][0]))
        )
        if not is_table:
            out.append(ls[i])
            i += 1
            continue
        if out and not _is_blank(out[-1]):
            out.append(("", _PROSE))
        out.append((spec_markdown_table_row(_cells(line)), _PROSE))
        out.append(
            (
                spec_markdown_table_row(
                    [_delimiter_cell(c) for c in _cells(ls[i + 1][0])]
                ),
                _PROSE,
            )
        )
        j = i + 2
        while (
            j < len(ls)
            and ls[j][1] == _PROSE
            and _trim(ls[j][0]) != ""
            and _has_pipe(ls[j][0])
        ):
            out.append((spec_markdown_table_row(_cells(ls[j][0])), _PROSE))
            j += 1
        if j < len(ls) and not _is_blank(ls[j]):
            out.append(("", _PROSE))
        i = j
    return out


def _is_paragraph_line(entry: _Entry) -> bool:
    """Whether *entry* can follow a bold line as the paragraph it heads."""
    line, kind = entry
    return (
        kind == _PROSE
        and _trim(line) != ""
        and not line.startswith(" ")
        and not line.startswith("**")
        and not line.startswith("|")
        and not line.startswith("\\#")
        and not line.startswith("<")
        and _LIST_ITEM.search(line) is None
    )


def _lead_ins(ls: list[_Entry]) -> list[_Entry]:
    out: list[_Entry] = []
    i = 0
    while i < len(ls):
        line, kind = ls[i]
        bold = _BOLD_LINE.search(line) if kind == _PROSE else None
        starts_block = not out or _is_blank(out[-1])
        if bold is not None and starts_block:
            j = i + 1
            if j < len(ls) and _is_blank(ls[j]):
                j += 1
            if j < len(ls) and _is_paragraph_line(ls[j]):
                label = bold.group(1)
                stop = "" if label[-1] in ".:!?" else "."
                out.append((f"**{label}{stop}** {ls[j][0]}", _PROSE))
                i = j + 1
                continue
        out.append(ls[i])
        i += 1
    return out


def _lists(ls: list[_Entry]) -> list[_Entry]:
    """Bullet lists nested by three or four spaces are written with two-space
    nesting, where that keeps the structure: every line of the list a bullet
    item, every indent a multiple of the unit, no level skipped."""
    out = list(ls)
    i = 0
    while i < len(out):
        if out[i][1] != _PROSE or _BULLET_ITEM.search(out[i][0]) is None:
            i += 1
            continue
        j = i
        while j < len(out) and out[j][1] == _PROSE and _trim(out[j][0]) != "":
            j += 1
        block = out[i:j]
        indents: list[int] = []
        safe = True
        for line, _ in block:
            m = _BULLET_ITEM.search(line)
            if m is None:
                safe = False
                break
            indents.append(len(m.group(1)))
        non_zero = [n for n in indents if n > 0]
        unit = min(non_zero) if non_zero else 0
        # Four spaces under a two-column bullet still nest; more would read as
        # indented code, so only a unit of three or four is rewritten.
        if safe and 2 < unit <= 4 and indents[0] == 0:
            level = 0
            for n in indents:
                if n % unit != 0 or n // unit > level + 1:
                    safe = False
                level = n // unit
            if safe:
                for k, (line, _) in enumerate(block):
                    lvl = indents[k] // unit
                    out[i + k] = (f"{'  ' * lvl}{line[indents[k]:]}", _PROSE)
        i = j
    return out


def _blank_lines(ls: list[_Entry]) -> list[str]:
    """Single blank lines, none at the start or the end; a prose line of white
    space alone is blank."""
    out: list[str] = []
    blank = False
    for entry in ls:
        if _is_blank(entry):
            blank = len(out) > 0
            continue
        if blank:
            out.append("")
        blank = False
        out.append(entry[0])
    return out


class SpecProseReferences(NamedTuple):
    """The section ids the prose of a stored value names, for the instance
    tier's prose-reference check (``danglingProseReference``, SOM §9) and the
    document set's (``crossProseReferenceDangling``). Read from the prose lines
    only, with what the normalizer never touches masked: fenced code,
    blockquotes, code spans, review marks, citations and divs the codec writes
    name nothing. Each kind of id in the order the value names them."""

    #: The ids of bare references ``[ID]``: a section of the same document.
    same_document: list[str]
    #: Section-id shaped words written without brackets (``INEN-INTE-UC-12``):
    #: upper-case segments joined by hyphens, two segments at least.
    bare: list[str]
    #: The links into another document, ``[ID](<file>#<anchor>)``: (id, file).
    links: list[tuple[str, str]]


def spec_prose_references(value: str) -> SpecProseReferences:
    """The section ids *value*'s prose names (see :class:`SpecProseReferences`)."""
    same: list[str] = []
    bare: list[str] = []
    links: list[tuple[str, str]] = []
    lines = value.split("\n")
    kinds = _classify(lines)
    i = 0
    while i < len(lines):
        if kinds[i] != _PROSE:
            i += 1
            continue
        j = i
        while j < len(lines) and kinds[j] == _PROSE:
            j += 1
        s, m = _mask_literals("\n".join(lines[i:j]))
        for x in _BARE_REFERENCE.finditer(s):
            same.append(x.group(1))
        for x in _MASKED_LINK.finditer(s):
            dest = m.parts[int(x.group(2))]
            # `](<file>#<anchor>)`: a file before the hash names another
            # document.
            d = _FILE_LINK_DESTINATION.fullmatch(dest)
            if d is not None:
                links.append((x.group(1), d.group(1)))
        for x in _BARE_SECTION_ID.finditer(s):
            bare.append(x.group(1))
        i = j
    return SpecProseReferences(same, bare, links)


#: A link whose destination :func:`_mask_literals` masked: ``[text`` and the
#: mask.
_MASKED_LINK = re.compile("\\[([A-Za-z0-9][A-Za-z0-9_.\\-]*)([0-9]+)")

#: A masked link destination naming a file before the hash.
_FILE_LINK_DESTINATION = re.compile(rf"\]\(([^#(){_WS}]+)#([^(){_WS}]+)\)")

#: A section-id shaped word outside brackets: upper-case letters and digits in
#: two segments at least, joined by single hyphens.
_BARE_SECTION_ID = re.compile(
    r"(?<![A-Za-z0-9_\-\[/#.:])([A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+)(?![A-Za-z0-9_\-])"
)
