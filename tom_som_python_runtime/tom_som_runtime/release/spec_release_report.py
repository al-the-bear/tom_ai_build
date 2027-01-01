"""A release's change report (BP-9, ``tom_specs_release_cycles.md``
§RCY-MRK-REP): the round reports of the release in order, the
base-to-release report, the check that every change from the base is
covered by some round report, and the index naming the files — a port of
``tom_som_dart_runtime/lib/src/release/spec_release_report.dart`` (by way of
the TypeScript runtime's ``release/spec_release_report.ts``).

:func:`release_report` is pure: the round reports (as texts, in the order
the caller found them), the base's and the release's documents and what
part two — the generated artefacts, which need git — covers are given to
it. Finding and ordering the reports, reading the base, writing the folder
and part two itself are the caller's (``tomspecs :spec-release-report``).
"""

from __future__ import annotations

import re
from typing import Any, Optional, Sequence

from ..spec_document import SpecDocument
from ..spec_embedded import _dart_string
from ..spec_json_schema import SpecSchemaResolver
from .spec_diff import SpecDiff, spec_diff
from .spec_round_end import (
    K_CHANGE_REPORT_PLANNING_DOC_SPEC,
    SpecRoundChange,
    SpecRoundEnd,
    base_to_release_report,
)
from .spec_section_history import (
    SpecChangeReport,
    SpecSectionHistoryRefusal,
    SpecSectionHistoryRefusalCode,
)

#: The DocSpecs schema of a release report's index: ``change-report/1.1``,
#: which adds the release's index (``Kind: release``) to
#: ``change-report/1.0``.
K_RELEASE_REPORT_INDEX_DOC_SPEC = "change-report/1.1"


def _is_release_fact(path: str) -> bool:
    """Whether *path* lies in the release document's own facts
    (``PRM/release``), which the release tools write and no round covers."""
    return path == "PRM/release" or path.startswith("PRM/release/")


class SpecEscapedChange:
    """One change from the base that no round report covers
    (``escapedChange``)."""

    def __init__(self, change: SpecRoundChange) -> None:
        #: The change, as the base-to-release report lists it.
        self.change = change

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        c = self.change.change
        field = "" if c.field is None else f" ({c.field})"
        return {
            "code": "escapedChange",
            "document": self.change.document,
            "path": c.path,
            "field": c.field,
            "kind": c.kind,
            "what": c.what,
            "message": (
                f"the {c.kind} {c.what} at {c.path}{field} "
                f"in {self.change.document} is in no round report"
            ),
        }


class SpecReleaseArtefactPart:
    """One part of the generated artefacts (part two) as the caller rendered
    it: ``extracts``, ``ir``, ``code``, ``tests``."""

    def __init__(self, part: str, given: bool, summary: str) -> None:
        #: Which part.
        self.part = part
        #: Whether its folder was given; a part not given is listed as such.
        self.given = given
        #: One line on what it holds (files, changes), or why it was not
        #: given.
        self.summary = summary

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"part": self.part, "given": self.given, "summary": self.summary}


class SpecReleaseReport:
    """What :func:`release_report` answers."""

    def __init__(
        self,
        *,
        rounds: list[tuple[str, str]],
        base_to_release: SpecRoundEnd,
        diff: SpecDiff,
        escaped: list[SpecEscapedChange],
        checked: bool,
        artefacts: Sequence[SpecReleaseArtefactPart],
        index: str,
        not_covered: Optional[Sequence[str]] = None,
    ) -> None:
        #: The round reports, in order, as ``(file name, text)``: the file
        #: ``rounds/<nn>_<round>.change-report.md``, the text as the round
        #: wrote it.
        self.rounds = rounds
        #: The base-to-release report.
        self.base_to_release = base_to_release
        #: The semantic diff from the base to the release (its counts go into
        #: the index).
        self.diff = diff
        #: The changes from the base that no round report covers; empty for
        #: an initial development.
        self.escaped = escaped
        #: Whether the completeness check ran (not in an initial development).
        self.checked = checked
        #: Part two's coverage, as given.
        self.artefacts = list(artefacts)
        #: The index (``index.md``, DocSpecs ``change-report/1.1``,
        #: ``Kind: release``).
        self.index = index
        #: The documents the report does not cover, as given (a rendition
        #: without its YAML of record), in order.
        self.not_covered = list(not_covered or [])

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form (without the texts)."""
        b2r = self.base_to_release
        btr: dict[str, Any] = {
            "changes": len(b2r.changes),
            "sections": len(b2r.sections),
            "unattributed": b2r.unattributed_count,
        }
        if b2r.planning_writes:
            btr["planningWrites"] = len(b2r.planning_writes)
        out: dict[str, Any] = {
            "release": dict(b2r.release),
            "rounds": [f for f, _ in self.rounds],
            "baseToRelease": btr,
            "diff": self.diff.counts,
            "completeness": {
                "checked": self.checked,
                "escaped": [e.to_json() for e in self.escaped],
            },
            "artefacts": [a.to_json() for a in self.artefacts],
        }
        if self.not_covered:
            out["notCovered"] = list(self.not_covered)
        return out


def release_report(
    model: Any,
    *,
    rounds: Sequence[tuple[str, str]],
    base: Optional[dict[str, SpecDocument]],
    release: dict[str, SpecDocument],
    product: str,
    version: str,
    kind: Optional[str] = None,
    base_version: Optional[str] = None,
    artefacts: Optional[Sequence[SpecReleaseArtefactPart]] = None,
    schemas: Optional[SpecSchemaResolver] = None,
    not_covered: Optional[Sequence[str]] = None,
) -> SpecReleaseReport:
    """The change report of a release:

    1. the round reports *rounds* (``(name, text)``, in the order the caller
       found them), each read as a change report
       (:meth:`SpecChangeReport.read`, ``reportInvalid``; a report of another
       kind ``notRound``), named ``rounds/<nn>_<round>.change-report.md``
       from ``01``;
    2. the base-to-release report (:func:`base_to_release_report`) from
       *base* to *release*; *base* ``None`` is an initial development,
       compared against nothing;
    3. the completeness check: every change of the base-to-release report is
       covered by a change of some round report of the same document, path
       (the round's path or the path it came from) and field, or by its
       section-id chain; one that is not is a :class:`SpecEscapedChange`. An
       initial development is not checked;
    4. the index: the release, its base, the files in order, the
       completeness result and part two's coverage (*artefacts*).

    Raises a :class:`SpecSectionHistoryRefusal` for a round report and a
    ``SpecRoundEndRefusal`` for documents that do not form a set."""
    artefacts = list(artefacts or [])
    not_covered = list(not_covered or [])

    # 1. The round reports.
    read: list[SpecChangeReport] = []
    files: list[tuple[str, str]] = []
    for name, text in rounds:
        r = SpecChangeReport.read(text, name, schemas=schemas)
        if r.kind != "round":
            raise SpecSectionHistoryRefusal(
                SpecSectionHistoryRefusalCode.NOT_ROUND,
                f"{name} is a {r.kind} report, not a round report",
                concerns=name,
            )
        read.append(r)
        files.append((f"rounds/{len(read):02d}_{r.round}.change-report.md", text))

    # 2. Base to release.
    initial = base is None
    empty: dict[str, SpecDocument] = {}
    written = base_to_release_report(
        model,
        base=empty if base is None else base,
        release=release,
        product=product,
        version=version,
        kind=kind,
        base_version=base_version,
        schemas=schemas,
    )
    stamp = (
        K_RELEASE_REPORT_INDEX_DOC_SPEC
        if not written.planning_writes
        else K_CHANGE_REPORT_PLANNING_DOC_SPEC
    )
    b2r = _stamped(written, stamp)
    diff = spec_diff(
        model,
        from_=empty if base is None else base,
        to=release,
        from_label="(empty)" if base_version is None else base_version,
        to_label=version,
        schemas=schemas,
    )

    # 3. Completeness.
    escaped: list[SpecEscapedChange] = []
    if not initial:
        covered: set[str] = set()
        for r in read:
            for c in r.changes:
                for p in dict.fromkeys([c.get("path"), c.get("fromPath")]):
                    if isinstance(p, str):
                        covered.add(f"{_s(c.get('document'))}\x00{p}\x00{_s(c.get('field'))}")
                by_id = _id_key(
                    c.get("document"), c.get("chain"), c.get("section"), c.get("path"), c.get("field")
                )
                if by_id is not None:
                    covered.add(by_id)
        for c in b2r.changes:
            if _is_release_fact(c.change.path):
                continue
            paths = [c.change.path]
            if c.change.from_path is not None:
                paths.append(c.change.from_path)
            by_id = _id_key(c.document, c.chain, c.change.section, c.change.path, c.change.field)
            hit = any(
                f"{c.document}\x00{p}\x00{_s(c.change.field)}" in covered for p in paths
            ) or (by_id is not None and by_id in covered)
            if not hit:
                escaped.append(SpecEscapedChange(c))

    # 4. The index.
    b: list[str] = []

    def w(line: str = "") -> None:
        b.append(line)
        b.append("\n")

    w(f"<!-- docspec: {stamp} -->")
    w(f"# <!--[CHANGE-REPORT]--> Change Report release: {product} {version}")
    w()
    w("## <!--[REPORT]--> Report")
    w()
    w("Kind: release")
    w(f"Product: {product}")
    w(f"Version: {version}")
    w(f"Base: {base_version if base_version is not None else ('-' if initial else '?')}")
    w(f"Documents: {'-' if not b2r.documents else ', '.join(b2r.documents)}")
    checked_text = (
        "not checked (initial development)" if initial else f"{len(escaped)} escaped"
    )
    not_covered_text = (
        "" if not not_covered else f"; not covered, no YAML of record: {', '.join(not_covered)}"
    )
    w(
        f"Summary: {len(files)} round report(s), {len(b2r.changes)} "
        f"change(s) from the base in {len(b2r.sections)} section(s), "
        f"{checked_text}{not_covered_text}"
    )
    w()
    w("## <!--[FILES]--> Files")
    w()
    w("The files of the report, in order.")
    w()
    for k, r in enumerate(read):
        step = "" if r.step is None else f", step {r.step}"
        w(
            f"- [{files[k][0]}]({files[k][0]}): {r.round}"
            f"{step}, {r.from_commit} → "
            f"{r.to_commit}, {len(r.changes)} change(s)"
            + _planning(len(r.planning_writes))
        )
    counts = diff.counts
    w(
        "- [base-to-release.change-report.md](base-to-release.change-report.md):"
        f" {base_version if base_version is not None else 'nothing'} → {version}, "
        f"{len(b2r.changes)} change(s) ({counts['added']} added, {counts['removed']} removed, "
        f"{counts['moved']} moved, {counts['changed']} changed)"
        + _planning(len(b2r.planning_writes))
    )
    w("- [generated-artefacts.md](generated-artefacts.md): the generated artefacts")
    w()
    w("## <!--[COMPLETENESS]--> Completeness")
    w()
    if initial:
        w(
            "Not checked: an initial development has no base, and its documents "
            "were written before its first round."
        )
    elif not escaped:
        w(
            "Every change from the base is covered by a round report "
            f"({len(b2r.changes)} change(s))."
        )
    else:
        w(
            f"{len(escaped)} of {len(b2r.changes)} change(s) from the base "
            "are in no round report (escapedChange):"
        )
        w()
        for e in escaped:
            w(f"- {e.to_json()['message']}")
    w()
    w("## <!--[ARTEFACTS]--> Generated Artefacts")
    w()
    if not artefacts:
        w("No part of the generated artefacts was given.")
    else:
        w("What `generated-artefacts.md` covers:")
        w()
        for a in artefacts:
            w(f"- {a.part}: {a.summary if a.given else f'not given — {a.summary}'}")

    return SpecReleaseReport(
        rounds=files,
        base_to_release=b2r,
        diff=diff,
        escaped=escaped,
        checked=not initial,
        artefacts=artefacts,
        index="".join(b),
        not_covered=not_covered,
    )


def _s(v: Any) -> str:
    """A value as Dart's string interpolation writes it (``null`` for
    ``None``)."""
    return _dart_string(v)


def _planning(n: int) -> str:
    """The planning writes of a report in the index's file list: nothing when
    it lists none."""
    return "" if n == 0 else f", {n} planning write(s)"


def _id_key(document: Any, chain: Any, section: Any, path: Any, field: Any) -> Optional[str]:
    """The section-id key of a change: its document, its section's
    section-id chain, its path below the section and its field; ``None`` when
    the change names no chain or its path is not below its section."""
    if not isinstance(chain, str) or not chain:
        return None
    if not isinstance(section, str) or not isinstance(path, str):
        return None
    if path != section and not path.startswith(f"{section}/"):
        return None
    return f"{_s(document)}\x01{chain}\x01{path[len(section):]}\x01{_s(field)}"


_DOCSPEC_HEADER = re.compile(r"^<!-- docspec: change-report/[0-9.]+ -->")


def _stamped(r: SpecRoundEnd, doc_spec: str) -> SpecRoundEnd:
    """*r* with its report declaring *doc_spec* (``change-report/<version>``)."""
    return SpecRoundEnd(
        release=dict(r.release),
        round=r.round,
        step=r.step,
        from_commit=r.from_commit,
        to_commit=r.to_commit,
        documents=list(r.documents),
        changes=list(r.changes),
        sections=list(r.sections),
        planning_writes=list(r.planning_writes),
        data=dict(r.data),
        report=_DOCSPEC_HEADER.sub(f"<!-- docspec: {doc_spec} -->", r.report, count=1),
        cleaned=dict(r.cleaned),
        removed={k: list(v) for k, v in r.removed.items()},
    )
