"""One section's history through a release, read from the release's round
change reports (``tom_specs_release_cycles.md`` §RCY-MRK-RND; the report
format, ``tom_specs_change_report.md``) — a port of
``tom_som_dart_runtime/lib/src/release/spec_section_history.dart`` (by way of
the TypeScript runtime's ``release/spec_section_history.ts``).

:meth:`SpecChangeReport.read` reads a round report: its embedded section
(checked against ``change-report/1.1``) and its changed sections as they
stood and stand. :func:`section_history` takes the reports of one release, in
round order, follows one section through them — by its path, and once known
by its section-id chain, which a move keeps and whose renames the reports
record — and writes the history document: the section as it stood at the
release's base with every change of the release marked, then the section
round by round. Finding the reports, ordering them by their end commits and
writing the file are the caller's (``tomspecs :spec-section-history``).
"""

from __future__ import annotations

import re
from typing import Any, Optional

from ..spec_embedded import parse_embedded_yaml
from ..spec_json_schema import SpecJsonSchemaChecker, SpecSchemaResolver
from ..spec_markdown_table import spec_markdown_table_row
from ..spec_review_annotations import (
    conflict_blocks_of,
    format_change_token,
    release_change_marks_of,
    release_clean_text,
    remove_annotation_blocks_text,
)
from .spec_round_end import K_CHANGE_REPORT_SCHEMA_ID


class SpecSectionHistoryRefusalCode:
    """Why reports are not read, or no history is written from them."""

    #: A report does not read: no ``CHANGES`` section, YAML that does not
    #: parse, or a value that fails ``change-report.schema.json``.
    REPORT_INVALID = "reportInvalid"
    #: A report given is not a round report (``kind: base-to-release``).
    NOT_ROUND = "notRound"
    #: The reports are of more than one release: a history covers one.
    MIXED_RELEASES = "mixedReleases"

    VALUES = ("reportInvalid", "notRound", "mixedReleases")


class SpecSectionHistoryRefusal(Exception):
    """Reports :meth:`SpecChangeReport.read` or :func:`section_history` does
    not take."""

    def __init__(self, code: str, message: str, *, concerns: Optional[str] = None) -> None:
        super().__init__(message)
        #: Why.
        self.code = code
        #: The message.
        self.message = message
        #: The report it concerns (its name), when one.
        self.concerns = concerns

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"code": self.code, "concerns": self.concerns, "message": self.message}

    def __str__(self) -> str:
        return f"SpecSectionHistoryRefusal({self.code}): {self.message}"


class SpecChangeReportSection:
    """One changed section of a change report (``CS-<n>``)."""

    def __init__(
        self,
        *,
        number: int,
        document: str,
        path: str,
        chain: str,
        start: Optional[str],
        now: Optional[str],
    ) -> None:
        #: Its number in the report.
        self.number = number
        #: The document.
        self.document = document
        #: The section's path (the earlier one for a removed item).
        self.path = path
        #: Its section-id chain.
        self.chain = chain
        #: Its part of the rendition at the round start; ``None`` when it did
        #: not exist then.
        self.start = start
        #: The same as it stood at the round's end; ``None`` when removed.
        self.now = now

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "number": self.number,
            "document": self.document,
            "path": self.path,
            "chain": self.chain,
            "start": self.start,
            "now": self.now,
        }


def _opt_string(m: dict, key: str) -> Optional[str]:
    v = m.get(key)
    return None if v is None else v


_CHANGES_HEADING = re.compile(r"## <!--\[CHANGES\]-->")
_SECTION_HEADING = re.compile(r"### <!--\[CS-([0-9]+)\]--> (.*)")
_PART_HEADING = re.compile(r"#### <!--\[(START|NOW)-[0-9]+\]-->")
_FENCE = re.compile(r"(`{3,})([A-Za-z]*)")


class SpecChangeReport:
    """A change report as :meth:`read` reads it."""

    def __init__(self, name: str, data: dict[str, Any], sections: list[SpecChangeReportSection]) -> None:
        #: What the report is called (its file).
        self.name = name
        #: The embedded section's value.
        self.data = data
        #: The changed sections, in the report's order.
        self.sections = sections

    @property
    def kind(self) -> str:
        """``round`` or ``base-to-release``."""
        return self.data.get("kind")

    @property
    def product(self) -> str:
        """The product of the release."""
        return self.data.get("product")

    @property
    def version(self) -> str:
        """The release's version."""
        return self.data.get("version")

    @property
    def round(self) -> Optional[str]:
        """The round (``round-2``); ``None`` for a report that is no round
        report."""
        return _opt_string(self.data, "round")

    @property
    def step(self) -> Optional[str]:
        """The review's step folder, or ``None``."""
        return _opt_string(self.data, "step")

    @property
    def from_commit(self) -> Optional[str]:
        """The commit the round started at."""
        return _opt_string(self.data, "fromCommit")

    @property
    def to_commit(self) -> Optional[str]:
        """The commit the round ended at."""
        return _opt_string(self.data, "toCommit")

    @property
    def changes(self) -> list[dict[str, Any]]:
        """Every change entry, in the report's order."""
        return list(self.data.get("changes"))

    @property
    def planning_writes(self) -> list[dict[str, Any]]:
        """The dependency update's planning writes, in the report's order;
        empty for a report that lists none."""
        lst = self.data.get("planningWrites")
        return list(lst) if isinstance(lst, list) else []

    @staticmethod
    def read(
        markdown: str, name: str, *, schemas: Optional[SpecSchemaResolver] = None
    ) -> "SpecChangeReport":
        """Reads the change report *markdown* (``change-report/1.0`` or
        ``1.2``), called *name*. Its embedded section is checked against
        ``change-report.schema.json``, found by *schemas* (default: the
        bundled copies). Raises a :class:`SpecSectionHistoryRefusal`
        (``reportInvalid``)."""

        def invalid(why: str) -> SpecSectionHistoryRefusal:
            return SpecSectionHistoryRefusal(
                SpecSectionHistoryRefusalCode.REPORT_INVALID, f"{name}: {why}", concerns=name
            )

        lines = markdown.split("\n")
        yaml: Optional[str] = None
        in_changes = False
        sections: list[SpecChangeReportSection] = []
        st: dict[str, Any] = {
            "cs": None,
            "document": None,
            "path": None,
            "start": None,
            "now": None,
            "part": None,
        }

        def finish() -> None:
            cs = st["cs"]
            if cs is None:
                return
            if st["document"] is None or st["path"] is None:
                raise invalid(f"CS-{cs.group(1)} names no Document or Path")
            title = cs.group(2)
            prefix = f"{st['document']}: "
            sections.append(
                SpecChangeReportSection(
                    number=int(cs.group(1)),
                    document=st["document"],
                    path=st["path"],
                    chain=title[len(prefix):] if title.startswith(prefix) else title,
                    start=st["start"],
                    now=st["now"],
                )
            )
            for k in st:
                st[k] = None

        k = 0
        while k < len(lines):
            line = lines[k]
            opened = _FENCE.fullmatch(line)
            if opened is not None:
                try:
                    close = lines.index(opened.group(1), k + 1)
                except ValueError:
                    raise invalid(f"the fenced block at line {k + 1} is not closed") from None
                text = "\n".join(lines[k + 1 : close])
                if st["cs"] is not None and st["part"] == "START":
                    st["start"] = text
                elif st["cs"] is not None and st["part"] == "NOW":
                    st["now"] = text
                elif in_changes:
                    if yaml is None:
                        yaml = text
                st["part"] = None
                k = close + 1
                continue
            if _CHANGES_HEADING.match(line):
                finish()
                in_changes = True
                k += 1
                continue
            h = _SECTION_HEADING.fullmatch(line)
            if h is not None:
                finish()
                st["cs"] = h
                k += 1
                continue
            p = _PART_HEADING.match(line)
            if p is not None:
                st["part"] = p.group(1)
                k += 1
                continue
            if line.startswith("#"):
                finish()
                in_changes = False
                k += 1
                continue
            if st["cs"] is not None:
                if line.startswith("Document: "):
                    st["document"] = line[len("Document: "):]
                elif line.startswith("Path: "):
                    st["path"] = line[len("Path: "):]
            k += 1
        finish()

        if yaml is None:
            raise invalid("it has no CHANGES section with a block")
        parsed = parse_embedded_yaml(yaml)
        if parsed.errors or not isinstance(parsed.value, dict):
            raise invalid("its CHANGES block does not read as a YAML map")
        value = parsed.value
        resolver = schemas if schemas is not None else SpecSchemaResolver()
        schema = resolver.resolve(K_CHANGE_REPORT_SCHEMA_ID)
        if schema is None:
            raise invalid(f"the schema {K_CHANGE_REPORT_SCHEMA_ID} is not found")
        result = SpecJsonSchemaChecker(resolver).check(value, schema, K_CHANGE_REPORT_SCHEMA_ID)
        if result.errors:
            e = result.errors[0]
            raise invalid(
                "its CHANGES block fails change-report/1.1 at "
                f"{'/' if not e.path else e.path}: {e.message}"
            )
        return SpecChangeReport(name, value, sections)


class SpecSectionRound:
    """One round of a section's history."""

    def __init__(
        self,
        report: SpecChangeReport,
        section: SpecChangeReportSection,
        changes: list[dict[str, Any]],
    ) -> None:
        #: The report it comes from.
        self.report = report
        #: The section as the report holds it.
        self.section = section
        #: The report's changes of the section, in the report's order.
        self.changes = changes

    @property
    def change_items(self) -> list[str]:
        """The change items of its changes, in order, each once."""
        items: list[str] = []
        for c in self.changes:
            for i in c.get("changeItems"):
                if i not in items:
                    items.append(i)
        return items

    @property
    def unattributed(self) -> int:
        """How many of its changes were made without a mark."""
        return sum(1 for c in self.changes if c.get("unattributed") is True)

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "report": self.report.name,
            "round": self.report.round,
            "step": self.report.step,
            "fromCommit": self.report.from_commit,
            "toCommit": self.report.to_commit,
            "path": self.section.path,
            "chain": self.section.chain,
            "changeItems": self.change_items,
            "unattributed": self.unattributed,
            "added": self.section.start is None,
            "removed": self.section.now is None,
        }


class SpecSectionHistory:
    """What :func:`section_history` answers."""

    def __init__(
        self,
        *,
        section: str,
        document: Optional[str],
        chain: Optional[str],
        reports: list[SpecChangeReport],
        rounds: list[SpecSectionRound],
        markdown: Optional[str],
    ) -> None:
        #: The section's path as asked.
        self.section = section
        #: The document, when the rounds name one; ``None`` without history.
        self.document = document
        #: The section's section-id chain (its latest).
        self.chain = chain
        #: The reports read, in order.
        self.reports = reports
        #: The rounds that changed the section, in order.
        self.rounds = rounds
        #: The history document; ``None`` without history.
        self.markdown = markdown

    @property
    def has_history(self) -> bool:
        """Whether any report holds the section."""
        return len(self.rounds) > 0

    @property
    def newest_commit(self) -> Optional[str]:
        """The newest end commit of the reports read."""
        return None if not self.reports else self.reports[-1].to_commit

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form (without the document's text)."""
        return {
            "section": self.section,
            "document": self.document,
            "chain": self.chain,
            "reports": [r.name for r in self.reports],
            "newestCommit": self.newest_commit,
            "rounds": [r.to_json() for r in self.rounds],
            "noHistory": not self.has_history,
        }


def section_history(
    reports: list[SpecChangeReport],
    *,
    section: str,
    chain: Optional[str] = None,
    document: Optional[str] = None,
) -> SpecSectionHistory:
    """The history of the section *section* (a document path, the root's
    section id first) through the round reports *reports* of one release, in
    round order: every report a round report (``notRound``) of one release
    (``mixedReleases``); the section followed from the newest report back by
    its path, then by the section-id chains it has held; the history
    document written. No report holding the section: no rounds, no
    document. Raises a :class:`SpecSectionHistoryRefusal`."""
    for r in reports:
        if r.kind != "round":
            raise SpecSectionHistoryRefusal(
                SpecSectionHistoryRefusalCode.NOT_ROUND,
                f"{r.name} is a {r.kind} report, not a round report",
                concerns=r.name,
            )
    for r in reports[1:]:
        first = reports[0]
        if r.product != first.product or r.version != first.version:
            raise SpecSectionHistoryRefusal(
                SpecSectionHistoryRefusalCode.MIXED_RELEASES,
                f"{r.name} is of {r.product} {r.version}, {first.name} of "
                f"{first.product} {first.version}: a history covers one release",
                concerns=r.name,
            )

    chains: dict[str, None] = {} if chain is None else {chain: None}
    found: list[SpecSectionRound] = []
    for r in reversed(reports):
        changes = r.changes
        for s in r.sections:
            if document is not None and s.document != document:
                continue
            hit = s.path == section if not chains else s.chain in chains
            if not hit:
                continue
            chains.setdefault(s.chain, None)
            own = [
                c for c in changes if c.get("document") == s.document and c.get("section") == s.path
            ]
            for c in own:
                if c.get("what") != "itemId":
                    continue
                segments = s.chain.split(" > ")
                old = c.get("old")
                if segments[-1] == c.get("new") and isinstance(old, str):
                    segments[-1] = old
                    chains.setdefault(" > ".join(segments), None)
            found.insert(0, SpecSectionRound(r, s, own))
            break
    if not found:
        return SpecSectionHistory(
            section=section,
            document=document,
            chain=chain,
            reports=reports,
            rounds=[],
            markdown=None,
        )
    last = found[-1].section
    ids = {c.split(" > ")[-1] for c in chains}
    return SpecSectionHistory(
        section=section,
        document=last.document,
        chain=last.chain,
        reports=reports,
        rounds=found,
        markdown=_history(section, last, reports, found, ids),
    )


# ---------------------------------------------------------------------------
# The document
# ---------------------------------------------------------------------------


def _str(v: Any) -> str:
    """A value as Dart's string interpolation writes it (``null`` for
    none)."""
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "true" if v else "false"
    return str(v)


def _history(
    section: str,
    last: SpecChangeReportSection,
    reports: list[SpecChangeReport],
    rounds: list[SpecSectionRound],
    ids: set[str],
) -> str:
    first = reports[0]
    out: list[str] = []

    def w(line: str = "") -> None:
        out.append(line)
        out.append("\n")

    w(f"# <!--[SECTION-HISTORY]--> Section History: {last.chain}")
    w()
    w(f"Product: {first.product}")
    w(f"Version: {first.version}")
    w(f"Document: {last.document}")
    w(f"Section: {section}")
    w(f"Chain: {last.chain}")
    w(f"Reports: {', '.join(f'{_str(r.round)} ({r.name})' for r in reports)}")
    w(f"NewestCommit: {_str(reports[-1].to_commit)}")
    w(f"Rounds: {', '.join(_str(r.report.round) for r in rounds)}")

    base = rounds[0].section.start
    last_round = rounds[-1]
    removed = last_round.section.now is None
    newest = last_round.section.now
    if newest is None:
        newest = last_round.section.start if last_round.section.start is not None else ""
    marks: list = []
    for r in rounds:
        marks.extend(release_change_marks_of(r.section.now or ""))
    w()
    w("## <!--[THROUGH-RELEASE]--> Through the Release")
    w()
    if base is None:
        w(
            "The section did not exist at the release's base: it was added in "
            f"{_str(rounds[0].report.round)}. Every change of the release is "
            "marked, each naming the change items of the round marks it "
            "overlaps."
        )
    else:
        w(
            "The section as it stood at the release's base (the start of "
            f"{_str(rounds[0].report.round)}), every change of the release "
            "marked, each naming the change items of the round marks it "
            "overlaps."
        )
    w()
    w(_marked_diff(_clean(base or "", ids), _clean(newest, ids), marks).rstrip())
    if removed:
        items = last_round.change_items
        w()
        w(
            f"Removed in {_str(last_round.report.round)}"
            + ("" if not items else " (" + ", ".join(items) + ")")
            + f"{', unattributed' if last_round.unattributed > 0 else ''}."
        )
    conflicts: list[str] = []
    for r in rounds:
        for c in conflict_blocks_of(r.section.now or ""):
            if c in conflicts:
                continue
            conflicts.append(c)
            w()
            w(f"Conflict recorded in {_str(r.report.round)}:")
            w()
            w(c)

    w()
    w("## <!--[ROUNDS]--> Round by Round")
    for k, r in enumerate(rounds):
        s = r.section
        items = r.change_items
        w()
        w(f"### <!--[ROUND-{k + 1}]--> {_str(r.report.round)}")
        w()
        w(f"Report: {r.report.name}")
        if r.report.step is not None:
            w(f"Step: {r.report.step}")
        w(f"FromCommit: {_str(r.report.from_commit)}")
        w(f"ToCommit: {_str(r.report.to_commit)}")
        w(f"Path: {s.path}")
        w(f"ChangeItems: {'-' if not items else ', '.join(items)}")
        w(f"Unattributed: {r.unattributed}")
        w(f"Changes: {'; '.join(_describe(c) for c in r.changes)}")
        w()
        if s.start is None:
            w("Added in this round.\n")
        if s.now is not None:
            w(_display(s.now).rstrip())
        else:
            w("Removed in this round; it stood:")
            w()
            w(_display(s.start or "").rstrip())
    return "".join(out)


def _describe(c: dict[str, Any]) -> str:
    """How a change entry reads in a round's ``Changes:`` field."""
    wh = c.get("what")
    if wh == "formField":
        what = f"form field {_str(c.get('field'))}"
    elif wh == "item":
        id_ = c.get("sectionId")
        what = f"item {_str(c.get('path') if id_ is None else id_)}"
    elif wh == "itemId":
        what = "section id"
    elif isinstance(wh, str):
        what = wh
    else:
        what = ""
    items = c.get("changeItems")
    return (
        f"{_str(c.get('kind'))} {what}"
        f"{'' if not items else ' (' + ', '.join(items) + ')'}"
        f"{', unattributed' if c.get('unattributed') is True else ''}"
    )


_HASH_HEADING = re.compile(r"#+ (.*)")
_DIV_HEADING = re.compile(r'<div class="heading[0-9]+"[^>]*>(.*)</div>')
_KEY_VALUE = re.compile(r"<!--\[[^\]]*\][^>]*-->\s*")
_ANCHOR = re.compile(r'<a id="[^"]*"></a>\s?')


def _display(part: str) -> str:
    """A section's part as the history shows it: its heading line a bold
    ``Heading:`` line without its key-value region, every anchor removed."""
    lines = part.split("\n")
    for k, line in enumerate(lines):
        if k == 0:
            h = _HASH_HEADING.fullmatch(line) or _DIV_HEADING.fullmatch(line)
            if h is not None:
                line = f"**Heading:** {_KEY_VALUE.sub('', h.group(1))}"
        lines[k] = _ANCHOR.sub("", line)
    return "\n".join(lines)


_HEADING_ID = re.compile(r"<!--\[([^\]]+)\]")
_CELL_SPLIT = re.compile(r"(?<!\\)\|")


def _clean(part: str, ids: set[str]) -> str:
    """*part* as the release has it, shown; a list's part holding the
    section as a row of its table cut to that row."""
    m = _HEADING_ID.search(part.split("\n")[0])
    own = None if m is None else m.group(1)
    shown = _display(remove_annotation_blocks_text(release_clean_text(part)))
    if own is None or own in ids:
        return shown
    row = _row_view(shown, ids)
    return shown if row is None else row


def _cells(row: str) -> list[str]:
    cells = _CELL_SPLIT.split(row.strip())
    return [c.strip() for c in cells[1 : len(cells) - 1]]


def _row_view(shown: str, ids: set[str]) -> Optional[str]:
    """The row of *shown* whose first cell is one of *ids*, as its item's own
    part; ``None`` when no table row names one of *ids*."""
    lines = shown.split("\n")
    for k, line in enumerate(lines):
        if not line.startswith("|"):
            continue
        cells = _cells(line)
        if not cells or cells[0] not in ids:
            continue
        h = k
        while h > 0 and lines[h - 1].startswith("|"):
            h -= 1
        if h >= k - 1:
            return None
        labels = _cells(lines[h])
        b = f"**Heading:** {cells[0]}\n\n| TomSpecField | Value |\n| --- | --- |"
        c = 1
        while c < len(cells) and c < len(labels):
            b += f"\n{spec_markdown_table_row([labels[c], cells[c]])}"
            c += 1
        return b
    return None


# ---------------------------------------------------------------------------
# The marked difference
# ---------------------------------------------------------------------------


def _lcs(a: list[str], b: list[str]) -> list[tuple[str, str]]:
    """The operations of a longest common subsequence of *a* and *b*: ``=``
    kept, ``-`` only in *a*, ``+`` only in *b*; on a tie the one in *a*
    first."""
    n = len(a)
    m = len(b)
    dp = [[0] * (m + 1) for _ in range(n + 1)]
    for i in range(n - 1, -1, -1):
        row = dp[i]
        nxt = dp[i + 1]
        ai = a[i]
        for j in range(m - 1, -1, -1):
            if ai == b[j]:
                row[j] = nxt[j + 1] + 1
            else:
                row[j] = nxt[j] if nxt[j] >= row[j + 1] else row[j + 1]
    ops: list[tuple[str, str]] = []
    i = 0
    j = 0
    while i < n and j < m:
        if a[i] == b[j]:
            ops.append(("=", a[i]))
            i += 1
            j += 1
        elif dp[i + 1][j] >= dp[i][j + 1]:
            ops.append(("-", a[i]))
            i += 1
        else:
            ops.append(("+", b[j]))
            j += 1
    while i < n:
        ops.append(("-", a[i]))
        i += 1
    while j < m:
        ops.append(("+", b[j]))
        j += 1
    return ops


def _slide(ops: list[tuple[str, str]]) -> list[tuple[str, str]]:
    """*ops* with every run of one kind that ends with the whitespace kept
    right before it moved one token left, as long as it does."""
    o = list(ops)
    k = 1
    while k < len(o):
        if o[k][0] == "=" or o[k - 1][0] != "=":
            k += 1
            continue
        e = k
        while e + 1 < len(o) and o[e + 1][0] == o[k][0]:
            e += 1
        while (
            k >= 1
            and o[k - 1][0] == "="
            and not o[k - 1][1].strip()
            and o[e][1] == o[k - 1][1]
        ):
            kind = o[k][0]
            t = o[k - 1][1]
            run = [o[i][1] for i in range(k, e)]
            replacement = [(kind, t)] + [(kind, r) for r in run] + [("=", t)]
            o[k - 1 : e + 1] = replacement
            k -= 1
            e -= 1
        k = e + 1
    return o


_TOKEN = re.compile(r"\s+|[A-Za-z0-9_]+|[^\sA-Za-z0-9_]")


def _tokens(s: str) -> list[str]:
    return _TOKEN.findall(s)


def _marked_diff(older: str, newer: str, marks: list) -> str:
    """*newer* as *older* with every difference marked: lines compared first,
    a changed line paired with the line it replaces and compared word by
    word, a line only one side holds marked whole."""
    out: list[str] = []
    ops = _lcs(older.split("\n"), newer.split("\n"))
    k = 0
    while k < len(ops):
        if ops[k][0] == "=":
            out.append(ops[k][1])
            k += 1
            continue
        gone: list[str] = []
        come: list[str] = []
        while k < len(ops) and ops[k][0] != "=":
            (gone if ops[k][0] == "-" else come).append(ops[k][1])
            k += 1
        paired = min(len(gone), len(come))
        for p in range(paired):
            out.append(_marked_line(gone[p], come[p], marks))
        for g in gone[paired:]:
            if g.strip():
                out.append(_mark(g, "", marks))
        for c in come[paired:]:
            out.append(c if not c.strip() else _mark("", c, marks))
    return "\n".join(out)


def _marked_line(older: str, newer: str, marks: list) -> str:
    """*newer* against *older*, one line, word by word; changes separated
    only by whitespace are one mark."""
    ops = _slide(_lcs(_tokens(older), _tokens(newer)))
    b = ""
    k = 0
    while k < len(ops):
        if ops[k][0] == "=":
            b += ops[k][1]
            k += 1
            continue
        gone = ""
        come = ""
        while k < len(ops):
            op, t = ops[k]
            if op == "=":
                e = k
                while e < len(ops) and ops[e][0] == "=" and not ops[e][1].strip():
                    e += 1
                if e == k or e == len(ops) or ops[e][0] == "=":
                    break
                for x in range(k, e):
                    gone += ops[x][1]
                    come += ops[x][1]
                k = e
                continue
            if op == "-":
                gone += t
            else:
                come += t
            k += 1
        b += _mark(gone, come, marks)
    return b


def _mark(gone: str, come: str, marks: list) -> str:
    """The mark replacing *gone* by *come*, with the change items of the
    round marks it overlaps."""

    def words(s: str) -> set[str]:
        return {t for t in _tokens(s) if t.strip()}

    def overlap(a: str, b: str) -> bool:
        x = words(a)
        y = words(b)
        return bool(x) and bool(y) and (x <= y or y <= x)

    items: list[str] = []
    for m in marks:
        if overlap(m.removed, gone) or overlap(m.added, come):
            for i in m.change_items:
                if i not in items:
                    items.append(i)
    if not gone:
        mark = f"{{++{come}++}}"
    elif not come:
        mark = f"{{--{gone}--}}"
    else:
        mark = f"{{~~{gone}~>{come}~~}}"
    return mark if not items else f"{mark}{format_change_token(items)}"
