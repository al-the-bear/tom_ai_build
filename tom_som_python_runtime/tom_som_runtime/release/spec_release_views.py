"""Release views and traces; a port of
``tom_som_dart_runtime/lib/src/release/spec_release_views.dart`` (by way of
the TypeScript runtime's ``release/spec_release_views.ts``): what a release's
documents say for that release (:func:`release_view_features`,
:func:`release_view`), its notes (:func:`release_notes`), and the trace from a
change item to its sections (the heading change ids,
``tom_specs_release_cycles.md`` §RCY-MRK-HDG), CodeSpecs areas, code and
tests (:func:`spec_trace`).

All are pure: reading the folders, routing the sections and writing the files
are the caller's (``tomspecs :spec-release-view``, ``:spec-release-notes``,
``:spec-trace``).
"""

from __future__ import annotations

import functools
import re
from typing import Any, Optional

from ..spec_document import SpecDocument
from .spec_change_items import SpecChangeItemRef
from .spec_impact_set import SpecImpactTestMapping, code_specs_ir_document  # noqa: F401
from .spec_major_baseline import spec_item_id_of, test_mappings_of_backlinks

#: The change kinds of the semantic diff (``SpecDiffChangeKind``), in their
#: declared order: the counts of the notes' diff summary.
_DIFF_CHANGE_KINDS = ("added", "removed", "moved", "changed")


def _at_or_below(path: str, at: str) -> bool:
    """Whether *path* is *at* or below it; below a list are its items
    (``<list>-<n>``)."""
    if path == at or path.startswith(f"{at}/"):
        return True
    if not path.startswith(f"{at}-"):
        return False
    return re.match(r"[0-9]+(/|$)", path[len(at) + 1 :]) is not None


#: The change item statuses whose features a release does not deliver.
K_RELEASE_VIEW_EXCLUDED_STATUSES: tuple[str, ...] = ("dropped", "moved")


def _split(v: Optional[str]) -> list[str]:
    return [s.strip() for s in (v or "").split(",") if s.strip()]


def _by_order(a: str, b: str) -> int:
    x = a.split("/")
    y = b.split("/")
    for i in range(min(len(x), len(y))):
        if x[i] == y[i]:
            continue
        mx = re.fullmatch(r"(.*)-([0-9]+)", x[i])
        my = re.fullmatch(r"(.*)-([0-9]+)", y[i])
        if mx is not None and my is not None and mx.group(1) == my.group(1):
            d = int(mx.group(2)) - int(my.group(2))
            return (d > 0) - (d < 0)
        return -1 if x[i] < y[i] else (1 if x[i] > y[i] else 0)
    d = len(x) - len(y)
    return (d > 0) - (d < 0)


_ORDER = functools.cmp_to_key(_by_order)


def _items(doc: SpecDocument) -> list[tuple[str, str]]:
    out: list[tuple[str, str]] = []
    for lst in sorted(doc.list_paths, key=_ORDER):
        for item in doc.list_items(lst):
            out.append((item, spec_item_id_of(doc, item)))
    out.sort(key=lambda x: _ORDER(x[0]))
    return out


# ---------------------------------------------------------------------------
# The release view
# ---------------------------------------------------------------------------


class SpecReleaseViewLater:
    """What the view does with an item of a feature the release does not
    deliver."""

    MARKED = "marked"
    OMITTED = "omitted"

    VALUES = ("marked", "omitted")


class SpecReleaseViewState:
    """How an item stands in the release view."""

    RELEASE = "release"
    LATER = "later"
    DEFERRED = "deferred"

    VALUES = ("release", "later", "deferred")


class SpecReleaseViewItem:
    """One item the view judged."""

    def __init__(self, document: str, path: str, id: str, features: list[str], state: str) -> None:
        self.document = document
        self.path = path
        self.id = id
        self.features = features
        self.state = state

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "document": self.document,
            "path": self.path,
            "id": self.id,
            "features": self.features,
            "state": self.state,
        }


class SpecReleaseView:
    """What :func:`release_view` answers."""

    def __init__(
        self,
        features: list[str],
        deferred: list[str],
        later: str,
        path: Optional[str],
        items: list[SpecReleaseViewItem],
        documents: dict[str, SpecDocument],
    ) -> None:
        self.features = features
        self.deferred = deferred
        self.later = later
        self.path = path
        self.items = items
        self.documents = documents

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form (the documents' values are not part of
        it)."""
        return {
            "features": self.features,
            "deferred": self.deferred,
            "later": self.later,
            "path": self.path,
            "items": [i.to_json() for i in self.items],
        }


def release_view_features(release: Any) -> list[str]:
    """The features *release* (a :class:`SpecRelease`) delivers."""
    out: set[str] = set()
    stages: set[str] = set()
    for i in release.change_items:
        if i.status is not None and i.status in K_RELEASE_VIEW_EXCLUDED_STATUSES:
            continue
        out.update(i.features)
        stages.update(i.stages)
    blueprint = release.blueprint
    if release.release.kind == "initial" and blueprint is not None:
        for item, id_ in _items(blueprint):
            if id_ not in stages:
                continue
            for form in blueprint.form_paths:
                if not _at_or_below(form, item):
                    continue
                out.update(_split(blueprint.form_field(form, "includedFeatures")))
    return sorted(out)


def _is_feature_item(item: str) -> bool:
    return item.split("/")[-1].startswith("FPE-")


def _features_of(doc: SpecDocument, item: str, id_: str) -> list[str]:
    if _is_feature_item(item):
        return [id_]
    return _split(doc.form_field(f"{item}/content", "featureId"))


def _deferred_features(documents: dict[str, SpecDocument]) -> set[str]:
    out: set[str] = set()
    for doc in documents.values():
        for item, id_ in _items(doc):
            if not _is_feature_item(item):
                continue
            for form in doc.form_paths:
                if (
                    _at_or_below(form, item)
                    and (doc.form_field(form, "prioritizationStatus") or "").strip() == "Deferred"
                ):
                    out.add(id_)
    return out


def _restrict(doc: SpecDocument, path: str) -> SpecDocument:
    data = doc.to_json()

    def keep(k: str) -> bool:
        return _at_or_below(k, path)

    out: dict[str, Any] = {}
    for key, value in data.items():
        if key == "lists":
            lists: dict[str, Any] = {}
            for k, spec in (value or {}).items():
                if keep(k):
                    lists[k] = spec
                elif path.startswith(f"{k}-"):
                    items = [i for i in spec["items"] if _at_or_below(path, i)]
                    if not items:
                        continue
                    entry = dict(spec)
                    entry["items"] = items
                    ids = spec.get("ids")
                    if ids is not None:
                        entry["ids"] = {p: id_ for p, id_ in ids.items() if p in items}
                    lists[k] = entry
            out[key] = lists
        elif isinstance(value, dict):
            out[key] = {k: v for k, v in value.items() if keep(k)}
        else:
            out[key] = value
    d = SpecDocument()
    d.load_json(out)
    return d


def release_view(
    documents: dict[str, SpecDocument],
    *,
    features: list[str],
    later: str = SpecReleaseViewLater.MARKED,
    path: Optional[str] = None,
) -> SpecReleaseView:
    """The view of *documents* for a release delivering *features*: each item
    of a feature judged ``release``, ``later`` or ``deferred``; an item not of
    the release marked after its headline (``marked``) or left out
    (``omitted``); *path* restricts the view to a subtree."""
    delivered = set(features)
    deferred = _deferred_features(documents)
    items: list[SpecReleaseViewItem] = []
    out: dict[str, SpecDocument] = {}
    for name in sorted(documents):
        doc = SpecDocument()
        doc.load_json(documents[name].to_json())
        if path is not None:
            if not doc.has_values_under(path):
                continue
            doc = _restrict(doc, path)
        judged: list[tuple[str, str]] = []
        for item, id_ in _items(doc):
            fs = _features_of(doc, item, id_)
            if not fs:
                continue
            if any(f in delivered for f in fs):
                state = SpecReleaseViewState.RELEASE
            elif all(f in deferred for f in fs):
                state = SpecReleaseViewState.DEFERRED
            else:
                state = SpecReleaseViewState.LATER
            items.append(SpecReleaseViewItem(name, item, id_, fs, state))
            judged.append((item, state))
        for item, state in reversed(judged):
            if state == SpecReleaseViewState.RELEASE:
                continue
            if later == SpecReleaseViewLater.OMITTED:
                if item in doc.list_items(re.sub(r"-[0-9]+$", "", item, count=1)):
                    doc.remove_list_item(item)
            else:
                h = doc.headline(item)
                doc.set_headline(item, f"{spec_item_id_of(doc, item) if not h else h} ({state})")
        out[name] = doc
    return SpecReleaseView(sorted(delivered), sorted(deferred), later, path, items, out)


# ---------------------------------------------------------------------------
# The release notes
# ---------------------------------------------------------------------------


class SpecReleaseNoteItem:
    """One change item of the notes."""

    def __init__(
        self,
        id: str,
        title: Optional[str],
        category: Optional[str],
        status: Optional[str],
        delivered: Optional[bool],
    ) -> None:
        self.id = id
        self.title = title
        self.category = category
        self.status = status
        self.delivered = delivered

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "id": self.id,
            "title": self.title,
            "category": self.category,
            "status": self.status,
            "delivered": self.delivered,
        }


class SpecReleaseNoteDocument:
    """One document of the diff summary."""

    def __init__(self, document: str, root: str, counts: dict[str, int], sections: list[str]) -> None:
        self.document = document
        self.root = root
        self.counts = counts
        self.sections = sections

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "document": self.document,
            "root": self.root,
            "counts": self.counts,
            "sections": self.sections,
        }


class SpecReleaseNotes:
    """What :func:`release_notes` answers."""

    def __init__(
        self,
        product: Optional[str],
        version: Optional[str],
        kind: Optional[str],
        status: Optional[str],
        base: Optional[str],
        items: list[SpecReleaseNoteItem],
        released: bool,
        diff: Optional[list[SpecReleaseNoteDocument]],
    ) -> None:
        self.product = product
        self.version = version
        self.kind = kind
        self.status = status
        self.base = base
        self.items = items
        self.released = released
        self.diff = diff

    @property
    def delivered(self) -> list[SpecReleaseNoteItem]:
        """The items delivered."""
        return [i for i in self.items if i.delivered is True]

    @property
    def not_delivered(self) -> list[SpecReleaseNoteItem]:
        """The items not delivered (released only)."""
        return [i for i in self.items if self.released and i.delivered is not True]

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "product": self.product,
            "version": self.version,
            "kind": self.kind,
            "status": self.status,
            "base": self.base,
            "released": self.released,
            "items": [i.to_json() for i in self.items],
            "delivered": [i.id for i in self.delivered],
            "notDelivered": [i.id for i in self.not_delivered],
            "diff": None if self.diff is None else [d.to_json() for d in self.diff],
        }


def release_notes(release: Any, *, diff: Any = None) -> SpecReleaseNotes:
    """The notes of *release* (a :class:`SpecRelease`): its change items with
    their delivery, and — with *diff* (a ``SpecDiff`` against the base), not
    for an initial development — the diff summary per document."""
    part = release.release
    released = part.status == "released"
    record: dict[str, Optional[bool]] = {}
    for d in release.delivery_record.items:
        if d.change_item is not None:
            record[d.change_item] = d.delivered
    summary: Optional[list[SpecReleaseNoteDocument]] = None
    if diff is not None and part.kind != "initial":
        summary = []
        for d in diff.documents:
            counts = {k: sum(1 for c in d.changes if c.kind == k) for k in _DIFF_CHANGE_KINDS}
            sections: list[str] = []
            for c in d.changes:
                if c.section not in sections:
                    sections.append(c.section)
            summary.append(SpecReleaseNoteDocument(d.document, d.root, counts, sections))

    def delivered(i: Any) -> Optional[bool]:
        if not released:
            return None
        v = record.get(i.id)
        return False if v is None else v

    return SpecReleaseNotes(
        part.product,
        part.version,
        part.kind,
        part.status,
        part.base,
        [SpecReleaseNoteItem(i.id, i.title, i.category, i.status, delivered(i)) for i in release.change_items],
        released,
        summary,
    )


# ---------------------------------------------------------------------------
# The trace
# ---------------------------------------------------------------------------


class SpecTraceState:
    """A state of the trace strip."""

    YES = "yes"
    NO = "no"
    NOT_APPLICABLE = "notApplicable"
    NOT_AVAILABLE = "notAvailable"

    VALUES = ("yes", "no", "notApplicable", "notAvailable")


class SpecTraceRoute:
    """One section's routing to a CodeSpecs area."""

    def __init__(self, path: str, area: str, ir_document: str) -> None:
        self.path = path
        self.area = area
        self.ir_document = ir_document

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"path": self.path, "area": self.area, "irDocument": self.ir_document}


class SpecTraceExtractEntry:
    """One extract entry as the trace reads it."""

    def __init__(self, area: str, path: str, section_id: str) -> None:
        self.area = area
        self.path = path
        self.section_id = section_id


class SpecTraceRun:
    """One test of the release's last recorded run and its result."""

    def __init__(self, test: str, result: str) -> None:
        self.test = test
        self.result = result


class SpecTraceSection:
    """One section the trace reached."""

    def __init__(
        self,
        document: str,
        path: str,
        section_id: str,
        headline: Optional[str],
        change_items: list[str],
    ) -> None:
        self.document = document
        self.path = path
        self.section_id = section_id
        self.headline = headline
        self.change_items = change_items

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "document": self.document,
            "path": self.path,
            "sectionId": self.section_id,
            "headline": self.headline,
            "changeItems": self.change_items,
            "history": {"section": self.path, "document": self.document},
        }


#: The columns of the trace strip, in order.
K_TRACE_STRIP_COLUMNS: tuple[str, ...] = ("specified", "codeSpecs", "test", "implemented", "verified")


class SpecTrace:
    """What :func:`spec_trace` answers."""

    def __init__(
        self,
        item: Optional[str],
        section: Optional[str],
        sections: list[SpecTraceSection],
        items: list[str],
        areas: Optional[list[SpecTraceRoute]],
        extract_areas: Optional[list[str]],
        code: Optional[list[str]],
        tests: Optional[list[str]],
        strip: dict[str, str],
    ) -> None:
        self.item = item
        self.section = section
        self.sections = sections
        self.items = items
        self.areas = areas
        self.extract_areas = extract_areas
        self.code = code
        self.tests = tests
        self.strip = strip

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        na = SpecTraceState.NOT_AVAILABLE
        return {
            "item": self.item,
            "section": self.section,
            "sections": [s.to_json() for s in self.sections],
            "items": self.items,
            "areas": na if self.areas is None else [a.to_json() for a in self.areas],
            "extractAreas": na if self.extract_areas is None else self.extract_areas,
            "code": na if self.code is None else self.code,
            "tests": na if self.tests is None else self.tests,
            "strip": dict(self.strip),
        }


def _section(doc: SpecDocument, name: str, path: str, ids: list[str]) -> SpecTraceSection:
    return SpecTraceSection(
        name,
        path,
        spec_item_id_of(doc, path) if re.search(r"-[0-9]+$", path) else path.split("/")[-1],
        doc.headline(path),
        ids,
    )


def spec_trace(
    documents: dict[str, SpecDocument],
    *,
    item: Optional[str] = None,
    section: Optional[str] = None,
    change_items: Optional[list[Any]] = None,
    routes: Optional[list[SpecTraceRoute]] = None,
    extracts: Optional[list[SpecTraceExtractEntry]] = None,
    backlinks: Optional[dict[str, Any]] = None,
    tests: Optional[list[SpecImpactTestMapping]] = None,
    runs: Optional[list[SpecTraceRun]] = None,
    phase: Optional[int] = None,
) -> SpecTrace:
    """The trace of *item* (a change item, by the heading change ids) or
    *section* (a document path) over *documents*: the sections reached, the
    change items, the CodeSpecs areas, the extract areas, the code, the
    tests and the trace strip. Give exactly one of *item* and *section*."""
    if (item is None) == (section is None):
        raise ValueError("give either item or section")
    sections: list[SpecTraceSection] = []
    items: set[str] = set()
    for name in sorted(documents):
        doc = documents[name]
        paths = sorted(doc.changes_paths, key=_ORDER)
        if item is not None:
            for p in paths:
                ids_ = doc.changes(p) or []
                if item not in ids_:
                    continue
                sections.append(_section(doc, name, p, ids_))
                items.add(item)
        elif doc.has_values_under(section) or any(_at_or_below(p, section) for p in paths):
            sections.append(_section(doc, name, section, doc.changes(section) or []))
            for p in paths:
                if _at_or_below(p, section):
                    items.update(doc.changes(p) or [])
    at = [s.path for s in sections]

    def reached(p: str) -> bool:
        return any(_at_or_below(p, a) for a in at)

    ids: set[str] = {s.section_id for s in sections}
    for s in sections:
        for p, id_ in _items(documents[s.document]):
            if _at_or_below(p, s.path):
                ids.add(id_)
    entries = None if extracts is None else [e for e in extracts if reached(e.path)]
    if entries is not None:
        ids.update(e.section_id for e in entries)

    areas: Optional[list[SpecTraceRoute]] = None
    if routes is not None:
        seen: set[str] = set()
        areas = []
        for r in routes:
            if not reached(r.path):
                continue
            k = f"{r.area} {r.ir_document}"
            if k in seen:
                continue
            seen.add(k)
            areas.append(r)
        areas.sort(key=lambda a: a.area)
    extract_areas = None if entries is None else sorted({e.area for e in entries})
    code = (
        None
        if backlinks is None
        else [
            m.test
            for m in test_mappings_of_backlinks(backlinks)
            if any(s in ids for s in m.sections)
        ]
    )
    mapped = (
        None
        if tests is None
        else [t.test for t in tests if any(s in ids or reached(s) for s in t.sections)]
    )

    def yes_no(b: bool) -> str:
        return SpecTraceState.YES if b else SpecTraceState.NO

    def gated(frm: int, inp: Any, holds: Any) -> str:
        if phase is not None and phase < frm:
            return SpecTraceState.NOT_APPLICABLE
        if inp is None:
            return SpecTraceState.NOT_AVAILABLE
        return yes_no(holds())

    own = None if item is None else SpecChangeItemRef.parse(item)
    change_item = None
    if own is not None and not own.qualified:
        change_item = next((i for i in change_items or [] if i.id == own.id), None)
    defect = change_item is not None and change_item.category == "fDefect"
    evidence = (
        change_item.defect.evidence
        if change_item is not None and change_item.defect is not None
        else []
    )
    red_green = (
        defect
        and any(e.side == "base" and e.result == "fail" for e in evidence)
        and any(e.side == "release" and e.result == "pass" for e in evidence)
    )

    def verified() -> str:
        if phase is not None and phase < 6:
            return SpecTraceState.NOT_APPLICABLE
        if red_green:
            return SpecTraceState.YES
        if runs is None or mapped is None:
            return SpecTraceState.NO if defect else SpecTraceState.NOT_AVAILABLE
        if not mapped:
            return SpecTraceState.NO
        result = {r.test: r.result for r in runs}
        return yes_no(all(result.get(t) == "pass" for t in mapped))

    return SpecTrace(
        item,
        section,
        sections,
        sorted(items),
        areas,
        extract_areas,
        code,
        mapped,
        {
            "specified": yes_no(len(sections) > 0),
            "codeSpecs": gated(4, entries, lambda: len(entries) > 0),
            "test": gated(5, mapped, lambda: len(mapped) > 0),
            "implemented": gated(6, code, lambda: len(code) > 0),
            "verified": verified(),
        },
    )
