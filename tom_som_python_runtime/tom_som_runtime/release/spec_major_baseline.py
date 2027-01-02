"""The history reset at a major (``tom_specs_release_cycles.md`` §RCY-MAJ) and
the clarification merge that follows it (``tom_specs_release_cycles.md``
§RCY-DEF-MRG); a port of
``tom_som_dart_runtime/lib/src/release/spec_major_baseline.dart`` (by way of
the TypeScript runtime's ``release/spec_major_baseline.ts``).

- :func:`major_baseline` writes the **baseline entry** into each document's
  revision history (``RVENT``) and **drops the previous major's revision
  entries**, each only after its revision (``changeId``, a commit) is
  confirmed reachable at the previous major's tag. It never writes change
  marks: the reset is not a change of the release.
- :func:`clarification_worklist` lists, per item that holds clarifications (a
  criterion or example with an ``origin``), the item's main text, each
  clarification with its mapped tests, and the clarifications that overlap;
  :func:`check_clarifications` checks the documents after the merge against
  it.

All three are pure: the git check is the caller's (``reachable``), and so are
reading and writing the files (``tomspecs :spec-major-baseline``).
"""

from __future__ import annotations

import functools
import re
from typing import Any, Callable, Optional

from ..spec_derive_fields import derive_fields
from ..spec_document import SpecDocument
from ..spec_list_order import spec_renamed_path, spec_renumber_lists
from ..spec_model import SpecFieldKind
from ..spec_place import spec_section_positions
from ..spec_reflection import SpecReflection
from ..spec_section_id import effective_list_item_section_id
from .spec_impact_set import SpecImpactTestMapping

#: The stem of a baseline entry's section id: ``RVENT-REVS-BASELINE-<major>``.
K_BASELINE_ENTRY_STEM = "RVENT-REVS-BASELINE-"


def baseline_entry_id(major: int) -> str:
    """The section id of the baseline entry of *major*."""
    return f"{K_BASELINE_ENTRY_STEM}{major}"


class SpecMajorBaselineRefusalCode:
    """Why :func:`major_baseline` refuses."""

    #: The new major's release is released already: its history is final.
    RELEASE_RELEASED = "releaseReleased"
    #: The new release is not of kind ``major``.
    NOT_MAJOR = "notMajor"
    #: The previous major's last release is not released.
    PREVIOUS_NOT_RELEASED = "previousNotReleased"
    #: The previous major's last release has no tag.
    PREVIOUS_NO_TAG = "previousNoTag"
    #: A revision entry to be dropped is not reachable at the previous
    #: major's tag (or names no revision): the whole write is refused.
    UNREACHABLE_REVISION = "unreachableRevision"

    VALUES = (
        "releaseReleased",
        "notMajor",
        "previousNotReleased",
        "previousNoTag",
        "unreachableRevision",
    )


class SpecDroppedRevision:
    """A revision entry the baseline drops."""

    def __init__(
        self,
        *,
        document: str,
        path: str,
        id: str,
        version: Optional[str],
        date: Optional[str],
        change_id: Optional[str],
        reachable: bool,
    ) -> None:
        self.document = document
        self.path = path
        self.id = id
        self.version = version
        self.date = date
        self.change_id = change_id
        #: Whether its revision is reachable at the previous major's tag.
        self.reachable = reachable

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "document": self.document,
            "path": self.path,
            "id": self.id,
            "version": self.version,
            "date": self.date,
            "changeId": self.change_id,
            "reachable": self.reachable,
        }


class SpecMajorBaselineRefusal(Exception):
    """A refused baseline: nothing is written."""

    def __init__(
        self,
        code: str,
        message: str,
        concerns: Optional[str] = None,
        entries: Optional[list[SpecDroppedRevision]] = None,
    ) -> None:
        super().__init__(message)
        self.code = code
        self.message = message
        self.concerns = concerns
        #: With ``unreachableRevision``: every entry that is not reachable.
        self.entries = entries or []

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "code": self.code,
            "concerns": self.concerns,
            "message": self.message,
            "entries": [e.to_json() for e in self.entries],
        }


class SpecBaselineStatus:
    """What :func:`major_baseline` does to one document."""

    #: The baseline entry written, the previous entries dropped.
    WRITTEN = "written"
    #: The document has the baseline entry of this major already.
    UNCHANGED = "unchanged"
    #: The document's root has no revision history.
    NO_REVISION_HISTORY = "noRevisionHistory"

    VALUES = ("written", "unchanged", "noRevisionHistory")


class SpecBaselineDocument:
    """The baseline of one document."""

    def __init__(
        self,
        *,
        name: str,
        status: str,
        list: Optional[str] = None,
        entry: Optional[str] = None,
        author: Optional[str] = None,
        dropped: Optional[list[SpecDroppedRevision]] = None,
    ) -> None:
        self.name = name
        self.status = status
        self.list = list
        self.entry = entry
        self.author = author
        self.dropped = dropped or []

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "name": self.name,
            "status": self.status,
            "list": self.list,
            "entry": self.entry,
            "author": self.author,
            "dropped": [d.to_json() for d in self.dropped],
        }


class SpecMajorBaseline:
    """What :func:`major_baseline` answers."""

    def __init__(
        self,
        *,
        major: int,
        release: str,
        previous: str,
        tag: str,
        delivery_record: str,
        entry_id: str,
        version: str,
        date: str,
        summary: str,
        change_id: str,
        documents: list[SpecBaselineDocument],
        written: dict[str, SpecDocument],
    ) -> None:
        self.major = major
        self.release = release
        self.previous = previous
        self.tag = tag
        self.delivery_record = delivery_record
        self.entry_id = entry_id
        self.version = version
        self.date = date
        self.summary = summary
        self.change_id = change_id
        #: Per document, in name order.
        self.documents = documents
        #: The documents written, by name (only those with status
        #: ``written``).
        self.written = written

    @property
    def dropped_count(self) -> int:
        """The entries dropped, over every document."""
        return sum(len(d.dropped) for d in self.documents)

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form (the documents' values are not part of
        it)."""
        return {
            "major": self.major,
            "release": self.release,
            "previous": self.previous,
            "tag": self.tag,
            "deliveryRecord": self.delivery_record,
            "entry": {
                "id": self.entry_id,
                "version": self.version,
                "date": self.date,
                "summary": self.summary,
                "changeId": self.change_id,
            },
            "documents": [d.to_json() for d in self.documents],
        }


def release_major_of(version: Optional[str]) -> Optional[int]:
    """The major of *version* (its first number), ``None`` when it has
    none."""
    m = re.match(r"\s*([0-9]+)", version or "")
    return None if m is None else int(m.group(1))


def _root_of(model: Any, doc: SpecDocument) -> Any:
    try:
        return doc.root_to_export(model)
    except Exception:  # noqa: BLE001 - no single populated root
        return None


def revision_list_path(model: Any, doc: SpecDocument) -> Optional[str]:
    """The path of the revision list (``RVENT`` entries) of *doc*'s root,
    ``None`` when the root has none."""
    root = _root_of(model, doc)
    if root is None:
        return None
    refl = SpecReflection(model)
    for p in spec_section_positions(refl, root.type):
        if not p.is_member or p.member is None or p.member.kind != SpecFieldKind.LIST:
            continue
        if "-*" in p.path:
            continue
        cls = refl.class_named(p.member.element_type)
        if cls is None or cls.section_id != "RVENT":
            continue
        return p.path
    return None


def _header_path(model: Any, root: Any) -> Optional[str]:
    refl = SpecReflection(model)
    for p in spec_section_positions(refl, root.type):
        if p.is_member or "-*" in p.path:
            continue
        cls = refl.class_named(p.class_name)
        if cls is not None and cls.section_id == "DOCHD":
            return p.path
    return None


def spec_item_id_of(doc: SpecDocument, item_path: str) -> str:
    """The id a list item is identified by: its stored id, else the
    positional id its list's pattern gives (``<stem>-LST-<n>`` →
    ``<stem>-<n>``)."""
    stored = doc.item_section_id(item_path)
    if stored is not None:
        return stored
    last = item_path.split("/")[-1]
    m = re.fullmatch(r"(.*)-([0-9]+)", last)
    if m is None:
        return last
    lst = m.group(1)
    return effective_list_item_section_id(
        None,
        f"{lst[:-3]}xxx" if lst.endswith("-LST") else None,
        int(m.group(2)),
        lst,
    )


def major_baseline(
    model: Any,
    *,
    documents: dict[str, SpecDocument],
    release: Any,
    previous: Any,
    reachable: Callable[[str], bool],
    delivery_record: str,
    date: str,
    author: Optional[str] = None,
) -> SpecMajorBaseline:
    """The baseline the major *release* starts with
    (``tom_specs_release_cycles.md`` §RCY-MAJ) over *documents* (by name, the
    release document included), *previous* being the last release of the
    previous major."""
    version = release.version or ""
    if release.status == "released":
        raise SpecMajorBaselineRefusal(
            SpecMajorBaselineRefusalCode.RELEASE_RELEASED,
            f"the release {version} is released; its history is final",
            version,
        )
    major = release_major_of(version)
    if release.kind != "major" or major is None:
        raise SpecMajorBaselineRefusal(
            SpecMajorBaselineRefusalCode.NOT_MAJOR,
            f"the release {version} is of kind {release.kind or '(none)'}, not "
            "major: only a major starts clean",
            version,
        )
    prev = previous.version or ""
    if previous.status != "released":
        status = previous.status if previous.status is not None else "without a status"
        raise SpecMajorBaselineRefusal(
            SpecMajorBaselineRefusalCode.PREVIOUS_NOT_RELEASED,
            f"the previous release {prev} is {status}, not released",
            prev,
        )
    tag = (previous.tag or "").strip()
    if not tag:
        raise SpecMajorBaselineRefusal(
            SpecMajorBaselineRefusalCode.PREVIOUS_NO_TAG,
            f"the previous release {prev} has no tag: the dropped entries are "
            "confirmed at it",
            prev,
        )

    entry_id = baseline_entry_id(major)
    previous_major = release_major_of(prev)
    pm = "?" if previous_major is None else str(previous_major)
    summary = (
        f"Baseline of major {major}: it starts from {prev} (tag {tag}). The "
        f"delivery record of major {pm}: {delivery_record}. The "
        f"revision entries of major {pm} are kept in git at "
        f"{tag}."
    )

    plans: dict[str, tuple[Optional[str], list[SpecDroppedRevision], bool]] = {}
    names = sorted(documents)
    unreachable: list[SpecDroppedRevision] = []
    reached: dict[str, bool] = {}
    for name in names:
        doc = documents[name]
        lst = revision_list_path(model, doc)
        if lst is None:
            plans[name] = (None, [], False)
            continue
        items = doc.list_items(lst)
        if any(spec_item_id_of(doc, i) == entry_id for i in items):
            plans[name] = (lst, [], True)
            continue
        dropped: list[SpecDroppedRevision] = []
        for item in items:

            def field(f: str, item: str = item) -> Optional[str]:
                v = doc.form_field(f"{item}/content", f)
                return None if not v else v

            raw = field("changeId")
            change = None if raw is None else raw.strip()
            ok = False
            if change:
                if change not in reached:
                    reached[change] = reachable(change)
                ok = reached[change]
            d = SpecDroppedRevision(
                document=name,
                path=item,
                id=spec_item_id_of(doc, item),
                version=field("version"),
                date=field("date"),
                change_id=change,
                reachable=ok,
            )
            dropped.append(d)
            if not ok:
                unreachable.append(d)
        plans[name] = (lst, dropped, False)
    if unreachable:
        n = len(unreachable)
        listed = ", ".join(
            f"{u.document} {u.id} ({u.change_id if u.change_id is not None else 'no revision'})"
            for u in unreachable
        )
        raise SpecMajorBaselineRefusal(
            SpecMajorBaselineRefusalCode.UNREACHABLE_REVISION,
            f"{n} revision entr{'y is' if n == 1 else 'ies are'} not reachable at {tag}: {listed}",
            tag,
            unreachable,
        )

    results: list[SpecBaselineDocument] = []
    written: dict[str, SpecDocument] = {}
    for name in names:
        lst, dropped, done = plans[name]
        doc = documents[name]
        if lst is None:
            results.append(SpecBaselineDocument(name=name, status=SpecBaselineStatus.NO_REVISION_HISTORY))
            continue
        if done:
            entry = next(i for i in doc.list_items(lst) if spec_item_id_of(doc, i) == entry_id)
            results.append(
                SpecBaselineDocument(
                    name=name,
                    status=SpecBaselineStatus.UNCHANGED,
                    list=lst,
                    entry=entry,
                    author=doc.form_field(f"{entry}/content", "author"),
                )
            )
            continue
        copy = SpecDocument()
        copy.load_json(doc.to_json())
        newest = (
            None if not dropped else copy.form_field(f"{dropped[-1].path}/content", "author")
        )
        given = (author or "").strip()
        if given:
            by = given
        elif (newest or "").strip():
            by = newest.strip()
        else:
            by = "release_master"
        for d in dropped:
            copy.remove_list_item(d.path)
        entry = copy.add_list_item(lst, entry_id)
        for f, v in (
            ("version", version),
            ("date", date),
            ("author", by),
            ("summary", summary),
            ("changeId", tag),
        ):
            copy.set_form_field(f"{entry}/content", f, v)
        entry = spec_renamed_path(spec_renumber_lists(model, copy), entry)
        root = _root_of(model, copy)
        header = None if root is None else _header_path(model, root)
        if header is not None:
            derive_fields(model, copy, marked=False, scope=[header])
        written[name] = copy
        results.append(
            SpecBaselineDocument(
                name=name,
                status=SpecBaselineStatus.WRITTEN,
                list=lst,
                entry=entry,
                author=by,
                dropped=dropped,
            )
        )
    return SpecMajorBaseline(
        major=major,
        release=version,
        previous=prev,
        tag=tag,
        delivery_record=delivery_record,
        entry_id=entry_id,
        version=version,
        date=date,
        summary=summary,
        change_id=tag,
        documents=results,
        written=written,
    )


# ---------------------------------------------------------------------------
# The clarification merge
# ---------------------------------------------------------------------------

#: The ``format`` of a clarification worklist's data.
K_CLARIFICATION_WORKLIST_FORMAT = "clarification-worklist"

#: Its ``formatVersion``.
K_CLARIFICATION_WORKLIST_FORMAT_VERSION = 1


class SpecClarification:
    """One clarification: a criterion or example with an ``origin``."""

    def __init__(
        self,
        *,
        path: str,
        section_id: str,
        kind: str,
        origin: str,
        fields: dict[str, str],
        tests: list[str],
    ) -> None:
        self.path = path
        self.section_id = section_id
        #: ``criterion``, ``example``, else its list's stem.
        self.kind = kind
        self.origin = origin
        #: Its form's values, by field (origin included).
        self.fields = fields
        #: The tests mapped to it.
        self.tests = tests

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form, as the worklist holds it."""
        return {
            "sectionId": self.section_id,
            "path": self.path,
            "kind": self.kind,
            "origin": self.origin,
            "fields": self.fields,
            "tests": self.tests,
            "decision": "fold",
            "reason": "",
        }


class SpecClarificationItem:
    """An item that holds clarifications."""

    def __init__(
        self,
        *,
        document: str,
        path: str,
        section_id: str,
        headline: Optional[str],
        main_text: dict[str, str],
        clarifications: list[SpecClarification],
        overlaps: list[list[str]],
    ) -> None:
        self.document = document
        self.path = path
        self.section_id = section_id
        self.headline = headline
        #: Its own form's values, or ``content`` for a text.
        self.main_text = main_text
        self.clarifications = clarifications
        #: The clarifications that overlap (same item, same ``when``).
        self.overlaps = overlaps

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "document": self.document,
            "path": self.path,
            "sectionId": self.section_id,
            "headline": self.headline,
            "mainText": self.main_text,
            "clarifications": [c.to_json() for c in self.clarifications],
            "overlaps": self.overlaps,
        }


class SpecClarificationWorklist:
    """The worklist of the clarification merge."""

    def __init__(self, items: list[SpecClarificationItem], change_item: Optional[str] = None) -> None:
        self.items = items
        self.change_item = change_item

    @property
    def clarification_count(self) -> int:
        """The clarifications over every item."""
        return sum(len(i.clarifications) for i in self.items)

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form: the worklist's data."""
        return {
            "format": K_CLARIFICATION_WORKLIST_FORMAT,
            "formatVersion": K_CLARIFICATION_WORKLIST_FORMAT_VERSION,
            "changeItem": self.change_item,
            "items": [i.to_json() for i in self.items],
        }


def test_mappings_of_backlinks(backlinks: dict[str, Any]) -> list[SpecImpactTestMapping]:
    """The test mapping a back-link index (``codespecs-backlinks``) gives:
    one mapping per declaration citing section ids, named
    ``<package>/<file>#<name>``."""
    out: list[SpecImpactTestMapping] = []
    decls = backlinks.get("declarations")
    for d in decls if isinstance(decls, list) else []:
        if not isinstance(d, dict):
            continue
        sections: list[str] = []
        doc_spec = d.get("docSpec")
        for x in doc_spec if isinstance(doc_spec, list) else []:
            if isinstance(x, dict) and isinstance(x.get("token"), str):
                sections.append(x["token"])
        tokens = d.get("tokens")
        for t in tokens if isinstance(tokens, list) else []:
            if isinstance(t, str) and t not in sections:
                sections.append(t)
        if not sections:
            continue

        def s(k: str, d: dict = d) -> str:
            v = d.get(k)
            return "" if v is None else _js_string(v)

        out.append(SpecImpactTestMapping(f"{s('package')}/{s('file')}#{s('name')}", sections))
    return out


def _js_string(v: Any) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    return str(v)


def _maps(t: SpecImpactTestMapping, path: str, section_id: str) -> bool:
    return any(s == section_id or s == path or s.startswith(f"{path}/") for s in t.sections)


def _owner_of(item_path: str) -> str:
    segments = item_path.split("/")
    for i in range(len(segments) - 2, 0, -1):
        if re.search(r"-LST-[0-9]+$", segments[i]):
            return "/".join(segments[: i + 1])
    return segments[0]


def _form_of(doc: SpecDocument, form_path: str) -> dict[str, str]:
    out: dict[str, str] = {}
    for f in sorted(doc.form_field_names(form_path)):
        v = doc.form_field(form_path, f) or ""
        if v:
            out[f] = v
    return out


def _main_text_of(doc: SpecDocument, item: str) -> dict[str, str]:
    form = _form_of(doc, f"{item}/content")
    if form:
        return form
    text = doc.content(f"{item}/content") or ""
    return {} if not text else {"content": text}


def _kind_of(clarification_path: str) -> str:
    lst = re.sub(r"-LST-[0-9]+$", "", clarification_path.split("/")[-1], count=1)
    stem = lst.split("-")[0]
    if stem in ("FACRIT", "ACCRI"):
        return "criterion"
    if stem in ("FAEXM", "RULEX"):
        return "example"
    return stem


def _by_document_order(a: str, b: str) -> int:
    """Paths compared segment by segment, a list item's number
    numerically."""
    x = a.split("/")
    y = b.split("/")
    for i in range(min(len(x), len(y))):
        if x[i] == y[i]:
            continue
        mx = re.fullmatch(r"(.*)-([0-9]+)", x[i])
        my = re.fullmatch(r"(.*)-([0-9]+)", y[i])
        if mx is not None and my is not None and mx.group(1) == my.group(1):
            return int(mx.group(2)) - int(my.group(2))
        return -1 if x[i] < y[i] else (1 if x[i] > y[i] else 0)
    return len(x) - len(y)


_DOC_ORDER = functools.cmp_to_key(_by_document_order)


def _clarifications_of(
    doc: SpecDocument, tests: list[SpecImpactTestMapping]
) -> dict[str, list[SpecClarification]]:
    out: dict[str, list[SpecClarification]] = {}
    for form in sorted(doc.form_paths, key=_DOC_ORDER):
        if not form.endswith("/content"):
            continue
        origin = (doc.form_field(form, "origin") or "").strip()
        if not origin:
            continue
        item = form[: -len("/content")]
        if not re.search(r"-[0-9]+$", item):
            continue
        id_ = spec_item_id_of(doc, item)
        owner = _owner_of(item)
        out.setdefault(owner, []).append(
            SpecClarification(
                path=item,
                section_id=id_,
                kind=_kind_of(item),
                origin=origin,
                fields=_form_of(doc, form),
                tests=[t.test for t in tests if _maps(t, item, id_)],
            )
        )
    return out


def clarification_worklist(
    documents: dict[str, SpecDocument],
    *,
    tests: Optional[list[SpecImpactTestMapping]] = None,
    change_item: Optional[str] = None,
) -> SpecClarificationWorklist:
    """The worklist of the clarification merge over *documents* (by
    name)."""
    tests = tests or []
    items: list[SpecClarificationItem] = []
    for name in sorted(documents):
        doc = documents[name]
        by_item = _clarifications_of(doc, tests)
        for owner in sorted(by_item, key=_DOC_ORDER):
            cs = by_item[owner]
            by_when: dict[str, list[str]] = {}
            for c in cs:
                when = (c.fields.get("when") or "").strip()
                if not when:
                    continue
                by_when.setdefault(when, []).append(c.section_id)
            is_root = "/" not in owner
            items.append(
                SpecClarificationItem(
                    document=name,
                    path=owner,
                    section_id=owner if is_root else spec_item_id_of(doc, owner),
                    headline=doc.headline(owner),
                    main_text={} if is_root else _main_text_of(doc, owner),
                    clarifications=cs,
                    overlaps=[g for g in by_when.values() if len(g) > 1],
                )
            )
    return SpecClarificationWorklist(items, change_item)


class SpecClarificationFindingCode:
    """What :func:`check_clarifications` finds."""

    #: A test mapped to a clarification is mapped to no existing section id
    #: any more.
    CLARIFICATION_TEST_UNMAPPED = "clarificationTestUnmapped"
    #: A clarification is neither folded, combined nor kept with a reason.
    CLARIFICATION_NOT_FOLDED = "clarificationNotFolded"

    VALUES = ("clarificationTestUnmapped", "clarificationNotFolded")


class SpecClarificationFinding:
    """One finding of :func:`check_clarifications`."""

    def __init__(
        self, code: str, document: str, section_id: str, message: str, test: Optional[str] = None
    ) -> None:
        self.code = code
        self.document = document
        self.section_id = section_id
        self.message = message
        self.test = test

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "code": self.code,
            "document": self.document,
            "sectionId": self.section_id,
            "test": self.test,
            "message": self.message,
        }


class SpecClarificationOutcome:
    """How one clarification of the worklist stands after the merge."""

    FOLDED = "folded"
    COMBINED = "combined"
    KEPT = "kept"
    NOT_FOLDED = "notFolded"

    VALUES = ("folded", "combined", "kept", "notFolded")


class SpecClarificationCheck:
    """What :func:`check_clarifications` answers."""

    def __init__(
        self, outcomes: list[tuple[str, str, str]], findings: list[SpecClarificationFinding]
    ) -> None:
        #: Per clarification of the worklist: document, section id, outcome.
        self.outcomes = outcomes
        self.findings = findings

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "clarifications": [
                {"document": d, "sectionId": id_, "outcome": o} for d, id_, o in self.outcomes
            ],
            "findings": [f.to_json() for f in self.findings],
        }


def _items_by_id(doc: SpecDocument) -> dict[str, str]:
    out: dict[str, str] = {}
    for lst in sorted(doc.list_paths, key=_DOC_ORDER):
        for item in doc.list_items(lst):
            id_ = spec_item_id_of(doc, item)
            if id_ not in out:
                out[id_] = item
    return out


def _str(v: Any, fallback: str = "") -> str:
    return fallback if v is None else _js_string(v)


def _obj(v: Any) -> Optional[dict[str, Any]]:
    return v if isinstance(v, dict) else None


def _arr(v: Any) -> list:
    return v if isinstance(v, list) else []


def check_clarifications(
    documents: dict[str, SpecDocument],
    worklist: dict[str, Any],
    *,
    tests: Optional[list[SpecImpactTestMapping]] = None,
) -> SpecClarificationCheck:
    """The documents after the clarification merge against *worklist* (its
    data, as :meth:`SpecClarificationWorklist.to_json` wrote it and the
    author edited it)."""
    tests = tests or []
    outcomes: list[tuple[str, str, str]] = []
    findings: list[SpecClarificationFinding] = []
    index = {k: _items_by_id(v) for k, v in documents.items()}
    all_ids: set[str] = set()
    all_paths: list[str] = []
    for m in index.values():
        for id_, p in m.items():
            all_ids.add(id_)
            all_paths.append(p)

    def resolves(s: str) -> bool:
        return (
            s in all_ids
            or any(p == s or s.startswith(f"{p}/") for p in all_paths)
            or any(d.has_values_under(s) for d in documents.values())
        )

    for raw in _arr((_obj(worklist) or {}).get("items")):
        it = _obj(raw)
        if it is None:
            continue
        name = _str(it.get("document"))
        doc = documents.get(name)
        ids = index.get(name, {})
        item_id = _str(it.get("sectionId"))
        item_path = ids.get(item_id) if "-" in item_id else item_id
        before = {k: _str(v) for k, v in (_obj(it.get("mainText")) or {}).items()}
        if doc is None or item_path is None:
            after = None
        else:
            after = _main_text_of(doc, item_path) if "/" in item_path else {}
        rewritten = after is not None and (
            len(after) != len(before) or any(before.get(k) != v for k, v in after.items())
        )
        groups = [[_str(x) for x in g] for g in _arr(it.get("overlaps")) if isinstance(g, list)]

        def present(id_: str, ids: dict = ids, doc: Any = doc) -> bool:
            p = ids.get(id_)
            return (
                doc is not None
                and p is not None
                and bool((doc.form_field(f"{p}/content", "origin") or "").strip())
            )

        for rc in _arr(it.get("clarifications")):
            c = _obj(rc)
            if c is None:
                continue
            id_ = _str(c.get("sectionId"))
            origin = _str(c.get("origin")).strip()
            decision = _str(c.get("decision"), "fold").strip()
            reason = _str(c.get("reason")).strip()

            for t in _arr(c.get("tests")):
                test = _str(t)
                mapping = next((m for m in tests if m.test == test), None)
                if mapping is None or not any(resolves(s) for s in mapping.sections):
                    findings.append(
                        SpecClarificationFinding(
                            SpecClarificationFindingCode.CLARIFICATION_TEST_UNMAPPED,
                            name,
                            id_,
                            f"the test {test} of {id_} is mapped to nothing any more"
                            if mapping is None
                            else f"the test {test} of {id_} is mapped to "
                            f"{', '.join(mapping.sections)}, none of which the "
                            "documents hold",
                            test,
                        )
                    )

            why: Optional[str] = None
            at = ids.get(id_)
            if decision == "kept":
                if not reason:
                    outcome = SpecClarificationOutcome.NOT_FOLDED
                    why = f"{id_} is listed as kept without a reason"
                else:
                    outcome = SpecClarificationOutcome.KEPT
            elif doc is not None and at is not None:
                now = (doc.form_field(f"{at}/content", "origin") or "").strip()
                if now != origin:
                    outcome = SpecClarificationOutcome.NOT_FOLDED
                    why = f"{id_} lost its origin {origin} (now {'none' if not now else now})"
                elif not rewritten:
                    outcome = SpecClarificationOutcome.NOT_FOLDED
                    why = (
                        f"the main text of {item_id} is not rewritten around {id_}; fold it, "
                        "or list it as kept with a reason"
                    )
                else:
                    outcome = SpecClarificationOutcome.FOLDED
            elif any(id_ in g and any(present(x) for x in g) for g in groups):
                outcome = SpecClarificationOutcome.COMBINED
            else:
                outcome = SpecClarificationOutcome.NOT_FOLDED
                why = (
                    f"{id_} is gone, and no overlapping clarification it was combined "
                    "into is kept"
                )
            outcomes.append((name, id_, outcome))
            if why is not None:
                findings.append(
                    SpecClarificationFinding(
                        SpecClarificationFindingCode.CLARIFICATION_NOT_FOLDED, name, id_, why
                    )
                )
    return SpecClarificationCheck(outcomes, findings)
