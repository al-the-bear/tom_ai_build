"""The consolidation of a major (``tom_specs_release_cycles.md``
§RCY-PRM-DLV, §RCY-MAJ): what its released releases delivered, read from
their release documents' delivery records (``DLR``), the one place delivery
is recorded. A port of
``tom_som_dart_runtime/lib/src/release/spec_consolidate.dart`` (by way of the
TypeScript runtime's ``release/spec_consolidate.ts``).

:func:`consolidate` is pure: it takes the releases as read
(:class:`~tom_som_runtime.release.spec_release.SpecRelease`, each with its
release's Blueprint copy) and answers a :class:`SpecConsolidation`. Finding
the folders and writing the report are the caller's
(``tomspecs :spec-consolidate``).
"""

from __future__ import annotations

import functools
import re
from typing import Any, Iterable, Optional, Sequence

from .spec_change_items import SpecChangeItemRef
from .spec_release import SpecRelease
from .spec_release_checks import (
    K_FEATURE_REGISTRY,
    K_REQUIREMENT_REGISTRIES,
    K_STAGE_REGISTRY,
    release_registry_ids,
)
from .spec_release_folder import K_FINISHED_DEPENDENCY_CHANGE_STATUSES, compare_release_versions


class SpecConsolidationFindingCode:
    """Why a consolidation reports a release or an item."""

    #: A delivery record names an item delivered while its release is not
    #: ``released``.
    DELIVERED_WITHOUT_RELEASE = "deliveredWithoutRelease"
    #: One feature or change item delivered by two releases of one line, a
    #: replay excepted.
    DELIVERED_TWICE = "deliveredTwice"
    #: A release given whose ``PRM`` is not ``released``.
    NOT_RELEASED = "notReleased"
    #: A release whose base is neither among the releases given nor the
    #: major's first release.
    BASE_MISSING = "baseMissing"

    VALUES = ("deliveredWithoutRelease", "deliveredTwice", "notReleased", "baseMissing")


_CODE_ORDER = SpecConsolidationFindingCode.VALUES


class SpecConsolidationFinding:
    """One finding of a consolidation."""

    def __init__(
        self,
        code: str,
        release: str,
        document: str,
        message: str,
        concerns: Optional[str] = None,
    ) -> None:
        self.code = code
        #: The release it concerns (``<product>@<version>``).
        self.release = release
        #: Its release document's name.
        self.document = document
        #: In words.
        self.message = message
        #: What it concerns: an item, a feature, a version.
        self.concerns = concerns

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "code": self.code,
            "release": self.release,
            "document": self.document,
            "concerns": self.concerns,
            "message": self.message,
        }


class SpecConsolidatedEntry:
    """What delivered one feature, requirement or stage."""

    def __init__(
        self,
        *,
        id: str,
        delivered_by: Optional[str] = None,
        delivered_in: Sequence[str] = (),
        switched_off_in: Sequence[str] = (),
        planned: bool = True,
    ) -> None:
        self.id = id
        #: The version of the release that delivered it first, or ``None``.
        self.delivered_by = delivered_by
        #: Every release that delivered it, in version order.
        self.delivered_in = list(delivered_in)
        #: The releases that switched it off (features only).
        self.switched_off_in = list(switched_off_in)
        #: Whether the major plans it.
        self.planned = planned

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "id": self.id,
            "deliveredBy": self.delivered_by,
            "deliveredIn": list(self.delivered_in),
            "switchedOffIn": list(self.switched_off_in),
            "planned": self.planned,
        }


class SpecConsolidatedItem:
    """One change item of the major: ``<version>:CHI-ITEM-<n>``, at its
    original release."""

    def __init__(
        self,
        *,
        item: str,
        release: str,
        title: Optional[str] = None,
        status: Optional[str] = None,
        delivered: bool = False,
        delivered_in: Sequence[str] = (),
        lines: Sequence[str] = (),
        replayed_by: Sequence[str] = (),
        replaces: Optional[str] = None,
    ) -> None:
        self.item = item
        self.release = release
        self.title = title
        self.status = status
        self.delivered = delivered
        self.delivered_in = list(delivered_in)
        self.lines = list(lines)
        self.replayed_by = list(replayed_by)
        self.replaces = replaces

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "item": self.item,
            "release": self.release,
            "title": self.title,
            "status": self.status,
            "replaces": self.replaces,
            "delivered": self.delivered,
            "deliveredIn": list(self.delivered_in),
            "lines": list(self.lines),
            "replayedBy": list(self.replayed_by),
        }


class SpecNotDelivered:
    """What a major planned and did not deliver."""

    def __init__(
        self,
        *,
        items: Sequence[dict[str, Any]] = (),
        switched_off: Sequence[dict[str, Any]] = (),
        stages: Sequence[str] = (),
    ) -> None:
        self.items = list(items)
        self.switched_off = list(switched_off)
        self.stages = list(stages)

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "items": list(self.items),
            "switchedOff": list(self.switched_off),
            "stages": list(self.stages),
        }


class SpecConsolidation:
    """What :func:`consolidate` answers."""

    def __init__(self, **p: Any) -> None:
        self.product: Optional[str] = p["product"]
        self.major: Optional[int] = p["major"]
        self.releases: list[str] = p["releases"]
        self.left_out: list[str] = p["left_out"]
        self.features: list[SpecConsolidatedEntry] = p["features"]
        self.requirements: list[SpecConsolidatedEntry] = p["requirements"]
        self.stages: list[SpecConsolidatedEntry] = p["stages"]
        self.items: list[SpecConsolidatedItem] = p["items"]
        self.not_delivered: SpecNotDelivered = p["not_delivered"]
        self.open_dependency_changes: list[dict[str, Any]] = p["open_dependency_changes"]
        self.findings: list[SpecConsolidationFinding] = p["findings"]

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "product": self.product,
            "major": self.major,
            "releases": list(self.releases),
            "leftOut": list(self.left_out),
            "features": [e.to_json() for e in self.features],
            "requirements": [e.to_json() for e in self.requirements],
            "stages": [e.to_json() for e in self.stages],
            "items": [i.to_json() for i in self.items],
            "notDelivered": self.not_delivered.to_json(),
            "openDependencyChanges": list(self.open_dependency_changes),
            "findings": [f.to_json() for f in self.findings],
        }


#: The change item statuses from ``taken`` on: the item was planned into the
#: release's work.
K_TAKEN_ITEM_STATUSES: tuple[str, ...] = ("taken", "specified", "realized", "delivered")

_MINOR_LINE = re.compile(r"([0-9]+)\.([0-9]+)\.")
_MAJOR = re.compile(r"([0-9]+)\.")
_TRAILING_NUMBER = re.compile(r"([0-9]+)$")


def release_minor_line(version: Optional[str]) -> Optional[str]:
    """The line of *version*: ``<major>.<minor>``, or ``None`` for no
    version."""
    m = _MINOR_LINE.match(version or "")
    return None if m is None else f"{m.group(1)}.{m.group(2)}"


def _major_of(version: Optional[str]) -> Optional[int]:
    m = _MAJOR.match(version or "")
    return None if m is None else int(m.group(1))


def _item_number(key: str) -> int:
    m = _TRAILING_NUMBER.search(key)
    return 0 if m is None else int(m.group(1))


def _first_version(key: str) -> str:
    return key.split(":")[0]


class _Item:
    def __init__(self, key: str, release: str) -> None:
        self.key = key
        self.release = release
        self.title: Optional[str] = None
        self.status: Optional[str] = None
        self.replaces: Optional[str] = None
        self.own: Any = None
        # Insertion-ordered sets.
        self.delivering: dict[str, None] = {}
        self.via_replay: dict[str, None] = {}
        self.replayed_by: dict[str, None] = {}


def consolidate(releases: Sequence[SpecRelease]) -> SpecConsolidation:
    """What the released releases among *releases* — the releases of one
    major, each read with its release's Blueprint copy — delivered
    (``tom_specs_release_cycles.md`` §RCY-PRM-DLV): per feature, requirement
    and stage the releases that delivered it, per change item at its
    original release whether and where it was delivered, what was planned
    and not delivered, the dependency changes open in the newest released
    ``PRM``, and the findings."""
    C = SpecConsolidationFindingCode
    findings: list[SpecConsolidationFinding] = []
    released: list[SpecRelease] = []
    left_out: list[str] = []
    for r in releases:
        if r.release.status == "released":
            released.append(r)
            continue
        left_out.append(r.prm_name)
        status = r.release.status if r.release.status is not None else "without a status"
        findings.append(
            SpecConsolidationFinding(
                C.NOT_RELEASED,
                r.label,
                r.prm_name,
                f"{r.label} is {status}, not released: its content is left out",
                r.release.version,
            )
        )
        for d in r.delivery_record.items:
            if d.delivered is not True:
                continue
            what = d.change_item if d.change_item is not None else d.id
            findings.append(
                SpecConsolidationFinding(
                    C.DELIVERED_WITHOUT_RELEASE,
                    r.label,
                    r.prm_name,
                    f"the delivery record of {r.label} names {what} delivered, but the release is not released",
                    what,
                )
            )
    released.sort(
        key=functools.cmp_to_key(lambda a, b: compare_release_versions(a.release.version, b.release.version))
    )
    versions = [r.release.version for r in released]
    all_versions = {r.release.version for r in releases}

    for r in released[1:]:
        base = r.release.base
        if base is not None and base != "" and base in all_versions:
            continue
        findings.append(
            SpecConsolidationFinding(
                C.BASE_MISSING,
                r.label,
                r.prm_name,
                f"the base {'(none)' if base is None or base == '' else base} of "
                f"{r.label} is not among the releases given, and {r.label} is not "
                "the major's first",
                base,
            )
        )

    items: dict[str, _Item] = {}

    def item(key: str) -> _Item:
        it = items.get(key)
        if it is None:
            it = _Item(key, _first_version(key))
            items[key] = it
        return it

    for r in released:
        v = r.release.version
        for i in r.change_items:
            it = item(f"{v}:{i.id}")
            it.title = i.title
            it.status = i.status
            it.own = i
            rep = SpecChangeItemRef.parse(i.replaces or "")
            if rep is not None and rep.version is not None:
                it.replaces = str(rep)
                item(str(rep)).replayed_by.setdefault(it.key, None)
    deliveries: list[tuple[str, str, bool]] = []
    for r in released:
        v = r.release.version
        for d in r.delivery_record.items:
            if d.delivered is not True:
                continue
            ref = SpecChangeItemRef.parse(d.change_item or "")
            if ref is None:
                continue
            key = f"{v}:{ref.id}" if ref.version is None else str(ref)
            it = item(key)
            if (
                ref.version is not None
                and ref.version in it.delivering
                and release_minor_line(ref.version) != release_minor_line(v)
            ):
                continue
            it.delivering.setdefault(v, None)
            deliveries.append((key, v, it.replaces is not None))
            if it.replaces is not None:
                item(it.replaces).delivering.setdefault(v, None)
                item(it.replaces).via_replay.setdefault(v, None)

    def released_at(version: str) -> SpecRelease:
        return next(x for x in released if x.release.version == version)

    for it in items.values():
        by_line: dict[str, list[str]] = {}
        for v in it.delivering:
            if v in it.via_replay:
                continue
            line = release_minor_line(v) or v
            by_line.setdefault(line, []).append(v)
        for line, vs in by_line.items():
            if len(vs) < 2:
                continue
            r = released_at(vs[1])
            findings.append(
                SpecConsolidationFinding(
                    C.DELIVERED_TWICE,
                    r.label,
                    r.prm_name,
                    f"{it.key} is delivered by {' and '.join(vs)}, two releases of line {line}",
                    it.key,
                )
            )

    newest = released[-1] if released else None
    newest_blueprint = None if newest is None else newest.blueprint
    declared: dict[str, Any] = (
        {}
        if newest is None or newest_blueprint is None
        else release_registry_ids(newest.set.model, [newest_blueprint])
    )

    def declared_of(registries: Iterable[str]) -> list[str]:
        out: list[str] = []
        for g in registries:
            ids = declared.get(g)
            if ids is not None:
                out.extend(ids)
        return out

    feature_ids = list(declared_of(K_FEATURE_REGISTRY))
    requirement_ids = list(declared_of(K_REQUIREMENT_REGISTRIES))
    stage_ids = list(declared_of(K_STAGE_REGISTRY))

    def named(into: list[str], ids: Iterable[str]) -> None:
        for id_ in ids:
            if id_ not in into:
                into.append(id_)

    for r in released:
        for i in r.change_items:
            named(feature_ids, i.features)
            named(requirement_ids, i.requirements)
            named(stage_ids, i.stages)

    feature_by: dict[str, dict[str, bool]] = {}
    requirement_by: dict[str, list[str]] = {}
    stage_by: dict[str, list[str]] = {}
    switched_off: dict[str, list[Any]] = {}

    def add_once(m: dict[str, list[str]], k: str, v: str) -> None:
        lst = m.setdefault(k, [])
        if v not in lst:
            lst.append(v)

    for r in released:
        v = r.release.version
        off = {s.feature for s in r.delivery_record.switched_off}
        for s in r.delivery_record.switched_off:
            if s.feature is not None:
                switched_off.setdefault(s.feature, []).append(s)

        def feature(f: str, replay: bool) -> None:
            if f in off:
                return
            by = feature_by.setdefault(f, {})
            by[v] = by.get(v, True) and replay

        for key, dv, replay in deliveries:
            if dv != v:
                continue
            it = items.get(key)
            own = None if it is None else it.own
            if own is None:
                continue
            for f in own.features:
                feature(f, replay)
            for q in own.requirements:
                add_once(requirement_by, q, v)
        for s in r.delivery_record.feature_status:
            if s.feature is not None and s.status == "Delivered":
                feature(s.feature, False)
        for s in r.delivery_record.stages_delivered:
            add_once(stage_by, s, v)

    for f, by in feature_by.items():
        by_line = {}
        for v in versions:
            if v not in by or by[v] is True:
                continue
            line = release_minor_line(v) or v
            by_line.setdefault(line, []).append(v)
        for line, vs in by_line.items():
            if len(vs) < 2:
                continue
            r = released_at(vs[1])
            findings.append(
                SpecConsolidationFinding(
                    C.DELIVERED_TWICE,
                    r.label,
                    r.prm_name,
                    f"feature {f} is delivered by {' and '.join(vs)}, two releases of line {line}",
                    f,
                )
            )

    def ordered(vs: Iterable[str]) -> list[str]:
        s = set(vs)
        return [v for v in versions if v in s]

    feature_decl = set(declared_of(K_FEATURE_REGISTRY))
    features: list[SpecConsolidatedEntry] = []
    for f in feature_ids:
        ins = ordered(feature_by.get(f, {}).keys())
        features.append(
            SpecConsolidatedEntry(
                id=f,
                delivered_by=ins[0] if ins else None,
                delivered_in=ins,
                switched_off_in=ordered(
                    r.release.version
                    for r in released
                    if any(s.feature == f for s in r.delivery_record.switched_off)
                ),
                planned=f in feature_decl
                or any(f in i.features for r in released for i in r.change_items),
            )
        )
    requirements: list[SpecConsolidatedEntry] = []
    for q in requirement_ids:
        ins = ordered(requirement_by.get(q, []))
        requirements.append(
            SpecConsolidatedEntry(id=q, delivered_by=ins[0] if ins else None, delivered_in=ins)
        )
    for r in released:
        named(stage_ids, r.delivery_record.stages_delivered)
    stage_planned = set(declared_of(K_STAGE_REGISTRY))
    for r in released:
        for i in r.change_items:
            stage_planned.update(i.stages)
    stages: list[SpecConsolidatedEntry] = []
    for s in stage_ids:
        ins = ordered(stage_by.get(s, []))
        stages.append(
            SpecConsolidatedEntry(
                id=s, delivered_by=ins[0] if ins else None, delivered_in=ins, planned=s in stage_planned
            )
        )

    def key_cmp(a: str, b: str) -> int:
        c = compare_release_versions(_first_version(a), _first_version(b))
        if c != 0:
            return c
        return _item_number(a) - _item_number(b)

    item_list: list[SpecConsolidatedItem] = []
    for k in sorted(items, key=functools.cmp_to_key(key_cmp)):
        it = items[k]
        ins = [v for v in versions if v in it.delivering] + [
            v for v in it.delivering if v not in versions
        ]
        lines: list[str] = []
        for v in ins:
            line = release_minor_line(v)
            if line is not None and line not in lines:
                lines.append(line)
        item_list.append(
            SpecConsolidatedItem(
                item=k,
                release=it.release,
                title=it.title,
                status=it.status,
                replaces=it.replaces,
                delivered=len(ins) > 0,
                delivered_in=ins,
                lines=lines,
                replayed_by=sorted(
                    it.replayed_by,
                    key=functools.cmp_to_key(
                        lambda a, b: compare_release_versions(_first_version(a), _first_version(b))
                    ),
                ),
            )
        )

    not_items: list[dict[str, Any]] = []
    for r in released:
        v = r.release.version
        for i in r.change_items:
            if i.status not in K_TAKEN_ITEM_STATUSES:
                continue
            key = f"{v}:{i.id}"
            if v in items[key].delivering:
                continue
            entry = next(
                (d for d in r.delivery_record.items if d.change_item == i.id or d.change_item == key),
                None,
            )
            not_items.append(
                {"item": key, "title": i.title, "status": i.status, "recorded": entry is not None}
            )
    not_switched: list[dict[str, Any]] = []
    for e in features:
        if e.delivered_by is not None:
            continue
        for s in switched_off.get(e.id, []):
            r = next(x for x in released if any(y is s for y in x.delivery_record.switched_off))
            not_switched.append(
                {"feature": e.id, "release": r.release.version, "dependency": s.dependency}
            )
    not_stages = [e.id for e in stages if e.planned and e.delivered_by is None]

    open_: list[dict[str, Any]] = []
    if newest is not None:
        for d in newest.dependency_changes:
            if d.status is not None and d.status in K_FINISHED_DEPENDENCY_CHANGE_STATUSES:
                continue
            open_.append(
                {
                    "release": newest.release.version,
                    "id": d.id,
                    "title": d.title,
                    "status": d.status,
                    "provider": d.provider,
                }
            )

    findings.sort(key=lambda f: (_CODE_ORDER.index(f.code), f.release, f.concerns or ""))
    if released:
        first = released[0]
    else:
        first = releases[0] if releases else None
    return SpecConsolidation(
        product=None if first is None else first.release.product,
        major=_major_of(versions[0] if versions else None),
        releases=versions,
        left_out=left_out,
        features=features,
        requirements=requirements,
        stages=stages,
        items=item_list,
        not_delivered=SpecNotDelivered(items=not_items, switched_off=not_switched, stages=not_stages),
        open_dependency_changes=open_,
        findings=findings,
    )
