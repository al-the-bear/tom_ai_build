"""A take-in: another line's released release merged into a release in
work, as marked changes, up to the end of its Phase 3
(``tom_specs_release_cycles.md`` §RCY-PAR-TAK): :func:`take_in`. A port of
``tom_som_dart_runtime/lib/src/release/spec_take_in.dart`` (by way of the
TypeScript runtime's ``release/spec_take_in.ts``).

It is built on the three-way merge (``spec_three_way_merge.py``) and finds a
value's section in the released folder through the same paths canonical by
section id the team review merge uses.
"""

from __future__ import annotations

import re
from typing import Any, Optional, Sequence

from ..spec_document import SpecDocument
from ..spec_document_set import SpecDocumentSet, SpecDocumentSetError, sync_report
from ..spec_json_schema import json_text
from ..spec_model import SpecFieldKind
from ..spec_paths import spec_parent_path
from ..spec_reflection import SpecReflection
from ..spec_review_annotations import K_SPEC_HEADLINE_FIELD, release_clean_text
from ..spec_review_merge import _CanonicalPaths, _class_field, _is_text, _under
from .spec_change_marks import SpecChangeContext, SpecChangeWriter, spec_release_of_prm
from .spec_release import K_PRM_ROOT_SECTION_ID
from .spec_release_folder import compare_release_versions
from .spec_three_way_merge import SpecThreeWayReport, _Side, _under_any, merge_three_way


class SpecTakeInRefusalCode:
    """Why :func:`take_in` refuses."""

    #: The release is the initial development: it has no base.
    NO_BASE = "noBase"
    #: The release is past Phase 3: its results are replayed, not taken in.
    PAST_PHASE3 = "pastPhase3"
    #: The release taken in is not released.
    NOT_RELEASED = "notReleased"
    #: Results flow forward only.
    WRONG_DIRECTION = "wrongDirection"
    #: The base given is not in the base chains of both releases.
    BASE_MISMATCH = "baseMismatch"
    #: A document does not hold a release, or the documents form no set.
    PRM_INVALID = "prmInvalid"

    VALUES = ("noBase", "pastPhase3", "notReleased", "wrongDirection", "baseMismatch", "prmInvalid")


class SpecTakeInRefusal(Exception):
    """A refused take-in: nothing is written."""

    def __init__(self, code: str, message: str) -> None:
        super().__init__(message)
        #: Why.
        self.code = code
        #: The message.
        self.message = message

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"code": self.code, "message": self.message}

    def __str__(self) -> str:
        return f"{self.code}: {self.message}"


class SpecTakeInSide:
    """One side of a take-in: its documents (one per root) and its release
    document."""

    def __init__(self, documents: dict[str, SpecDocument], prm: SpecDocument) -> None:
        #: The documents, by name: one per root, the ``PRM`` aside.
        self.documents = documents
        #: The release document (``PRM``).
        self.prm = prm


class SpecTakeInMark:
    """A taken-in change written as release change marks."""

    def __init__(
        self,
        *,
        document: str,
        path: str,
        kind: str,
        items: Sequence[str],
        field: Optional[str] = None,
    ) -> None:
        #: The document's name.
        self.document = document
        #: The value's path (an item: its path).
        self.path = path
        #: The form field, ``headline``, ``codeSpec`` or ``units``; ``None``
        #: for content or an item.
        self.field = field
        #: ``added``, ``removed``, ``changed`` or ``moved``.
        self.kind = kind
        #: The qualified items it is attributed to (``1.0.2:CHI-ITEM-1``).
        self.items = list(items)

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "document": self.document,
            "path": self.path,
            "field": self.field,
            "kind": self.kind,
            "items": list(self.items),
        }


class SpecTakeInOverlap:
    """A taken-in change that meets a section of the release's impact set."""

    def __init__(self, path: str, root: str, overlap: str, section: str) -> None:
        self.path = path
        self.root = root
        #: ``written`` or ``reliedOn``.
        self.overlap = overlap
        self.section = section

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"path": self.path, "root": self.root, "overlap": self.overlap, "section": self.section}


class SpecTakeInResult:
    """What :func:`take_in` answers."""

    def __init__(
        self,
        *,
        version: str,
        already_taken_in: bool,
        documents: Optional[dict[str, SpecDocument]] = None,
        prm: Optional[SpecDocument] = None,
        changed: Sequence[str] = (),
        merges: Optional[dict[str, SpecThreeWayReport]] = None,
        marks: Sequence[SpecTakeInMark] = (),
        checks: Optional[dict[str, Any]] = None,
        impact_checked: bool = False,
        changed_paths: Sequence[tuple[str, str]] = (),
        overlaps: Sequence[SpecTakeInOverlap] = (),
    ) -> None:
        self.version = version
        self.already_taken_in = already_taken_in
        self.documents = documents if documents is not None else {}
        self.prm = prm
        self.changed = list(changed)
        self.merges = merges if merges is not None else {}
        self.marks = list(marks)
        self.checks = checks
        self.impact_checked = impact_checked
        self.changed_paths = list(changed_paths)
        self.overlaps = list(overlaps)

    @property
    def conflict_count(self) -> int:
        """The conflicts the take-in left, over every document."""
        return sum(len(r.conflicts) for r in self.merges.values())

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "version": self.version,
            "alreadyTakenIn": self.already_taken_in,
            "changed": list(self.changed),
            "merges": {k: v.to_json() for k, v in self.merges.items()},
            "marks": [m.to_json() for m in self.marks],
            "conflicts": self.conflict_count,
            "checks": self.checks,
            "overlap": {
                "impactChecked": self.impact_checked,
                "changedPaths": [{"document": d, "path": p} for d, p in self.changed_paths],
                "overlaps": [o.to_json() for o in self.overlaps],
            },
        }


def _release_of_prm(model: Any, prm: SpecDocument, what: str) -> Any:
    """The release a ``PRM`` records, or a :class:`SpecTakeInRefusal`."""
    try:
        r = spec_release_of_prm(model, prm)
    except SpecDocumentSetError:
        r = None
    if r is None:
        raise SpecTakeInRefusal(SpecTakeInRefusalCode.PRM_INVALID, f"{what} holds no release (PRM)")
    return r.release


_MAJOR_MINOR = re.compile(r"([0-9]+)\.([0-9]+)\.")


def _major_minor(v: Optional[str]) -> Optional[tuple[int, int]]:
    m = _MAJOR_MINOR.match(v or "")
    return None if m is None else (int(m.group(1)), int(m.group(2)))


def take_in_flows_forward(frm: Any, into: Any) -> bool:
    """Whether results may flow from release *frm* into release *into*
    (``tom_specs_release_cycles.md`` §RCY-PAR-FWD): forward only."""
    f = _major_minor(frm.version)
    i = _major_minor(into.version)
    if f is None or i is None:
        return False
    if compare_release_versions(frm.version, into.version) >= 0:
        return False
    if into.kind == "minor":
        return f[0] == i[0] and frm.kind in ("patch", "emergency")
    if into.kind == "patch":
        return f[0] == i[0] and f[1] == i[1] and frm.kind == "emergency"
    if into.kind == "major":
        return f[0] < i[0]
    return False


def _get(m: Any, key: str) -> Any:
    return m.get(key) if isinstance(m, dict) else None


_ITEM_SUFFIX = re.compile(r"-[0-9]+$")
_TAIL_ID = re.compile(r"#([^/#]+)(/.*)?$")


def take_in(
    model: Any,
    *,
    release: SpecTakeInSide,
    from_: SpecTakeInSide,
    base: SpecTakeInSide,
    date: str,
    others: Sequence[SpecDocument] = (),
    impact: Any = None,
    phase: Optional[int] = None,
    author: Optional[str] = None,
    at: Optional[str] = None,
    schemas: Any = None,
) -> SpecTakeInResult:
    """Takes the released release *from_* into the release in work
    *release*, against their common *base* (``tom_specs_release_cycles.md``
    §RCY-PAR-TAK): every document merged three-way, every change taken
    written as release change marks naming the qualified items of its
    section, the ``PRM``'s ``takenIn`` entry, the document-set checks over the
    merged set and the overlap with *impact*. Refused
    (:class:`SpecTakeInRefusal`): ``noBase``, ``pastPhase3``,
    ``notReleased``, ``wrongDirection``, ``baseMismatch``."""
    rel = _release_of_prm(model, release.prm, "the release")
    frm = _release_of_prm(model, from_.prm, "the release taken in")
    bas = _release_of_prm(model, base.prm, "the base")
    version = frm.version or ""

    if rel.kind == "initial":
        raise SpecTakeInRefusal(
            SpecTakeInRefusalCode.NO_BASE,
            "the initial development has no base release to take in against",
        )
    if phase is not None and phase > 3:
        raise SpecTakeInRefusal(
            SpecTakeInRefusalCode.PAST_PHASE3,
            f"the release is in Phase {phase}, past Phase 3: replay {version} with tomspecs :spec-replay instead",
        )
    if frm.status != "released":
        raise SpecTakeInRefusal(
            SpecTakeInRefusalCode.NOT_RELEASED,
            f"{version} is {frm.status if frm.status is not None else 'without a status'}, not released",
        )
    if not take_in_flows_forward(frm, rel):
        raise SpecTakeInRefusal(
            SpecTakeInRefusalCode.WRONG_DIRECTION,
            f"results flow forward only: {frm.kind} {version} does not flow into "
            f"the {rel.kind} {rel.version} (a patch or emergency into the minor "
            "of its major, the production line into the major)",
        )
    by_version: dict[str, Any] = {}
    for p in [*[_release_of_prm(model, d, "a release") for d in others], bas, frm, rel]:
        if p.version is not None:
            by_version[p.version] = p

    def in_chain(p: Any) -> bool:
        seen: set[str] = set()
        b = p.base
        while b is not None and len(b) > 0 and b not in seen:
            seen.add(b)
            if b == bas.version:
                return True
            nxt = by_version.get(b)
            b = None if nxt is None else nxt.base
        return False

    if not in_chain(rel) or not in_chain(frm):
        what = f"the release {rel.version}" if not in_chain(rel) else version
        raise SpecTakeInRefusal(
            SpecTakeInRefusalCode.BASE_MISMATCH,
            f"the base {bas.version} is not in the base chain of {what}",
        )
    if any(t.version == version for t in rel.taken_in):
        return SpecTakeInResult(version=version, already_taken_in=True)

    refl = SpecReflection(model)

    def root_of(d: SpecDocument) -> str:
        r = next((r for r in model.roots if d.has_values_under(refl.root_segment(r))), None)
        return (r if r is not None else model.roots[0]).type

    def by_root(m: dict[str, SpecDocument]) -> dict[str, tuple[str, SpecDocument]]:
        return {root_of(v): (k, v) for k, v in m.items()}

    rb = by_root(release.documents)
    fb = by_root(from_.documents)
    bb = by_root(base.documents)

    def qualify(item: str) -> str:
        return item if ":" in item else f"{version}:{item}"

    out: dict[str, SpecDocument] = dict(release.documents)
    changed: list[str] = []
    merges: dict[str, SpecThreeWayReport] = {}
    marks: list[SpecTakeInMark] = []
    paths: list[tuple[str, str]] = []
    roots = sorted(set(rb) | set(fb))
    for root in roots:
        name = rb[root][0] if root in rb else fb[root][0]
        ours = rb[root][1] if root in rb else SpecDocument()
        theirs = fb[root][1] if root in fb else SpecDocument()
        r = merge_three_way(
            bb[root][1] if root in bb else SpecDocument(),
            ours,
            theirs,
            model=model,
            ours_label="release",
            theirs_label="take_in",
            view=release_clean_text,
            conflict_keeps_ours=True,
            merge_change_ids=False,
        )
        merged = r.merged
        their_canon = _CanonicalPaths(theirs, refl)
        their_ids = _Side(theirs, refl).by_id
        ours_canon = _CanonicalPaths(ours, refl)
        ours_ids = _Side(ours, refl).by_id
        state = {"merged_canon": _CanonicalPaths(merged, refl)}

        def path_in(path: str, canon: _CanonicalPaths, ids: dict[str, str]) -> Optional[str]:
            c = state["merged_canon"].of(path)
            direct = canon.path_of(c)
            if direct is not None:
                return direct
            m = _TAIL_ID.search(c)
            if m is None:
                return None
            at_id = ids.get(m.group(1))
            if at_id is None:
                return None
            item = canon.path_of(at_id)
            return None if item is None else f"{item}{m.group(2) or ''}"

        def items_at(section: Optional[str]) -> list[str]:
            s = section
            while s is not None and len(s) > 0:
                ids = theirs.changes(s)
                if ids:
                    return [qualify(x) for x in ids]
                parent = _list_of_item(s) if _ITEM_SUFFIX.search(s) else spec_parent_path(s)
                if parent == s:
                    break
                s = parent
            return []

        def writer(items: list[str]) -> Optional[SpecChangeWriter]:
            if not items:
                return None
            return SpecChangeWriter(
                merged, SpecChangeContext(items, author=author, at=at), model=model, schemas=schemas
            )

        for a in [x for x in r.report.added if x.from_ == "theirs"]:
            for p in list(merged.changes_paths):
                if _under(p, a.path):
                    merged.set_changes(p, [qualify(x) for x in merged.changes(p)])
            items = items_at(path_in(a.path, their_canon, their_ids))
            w = writer(items)
            if w is not None:
                w.record_change(a.path)
            marks.append(SpecTakeInMark(document=name, path=a.path, kind="added", items=items))
            paths.append((name, a.path))
        for x in [y for y in r.report.removed if y.from_ == "theirs"]:
            lst = _list_of_item(x.path)
            pi = path_in(lst, their_canon, their_ids)
            items = items_at(pi if pi is not None else lst)
            ap = path_in(lst, state["merged_canon"], _Side(merged, refl).by_id)
            w = writer(items)
            if w is not None:
                w.record_change(ap if ap is not None else lst)
            marks.append(SpecTakeInMark(document=name, path=x.path, kind="removed", items=items))
            paths.append((name, x.path))
        for x in [y for y in r.report.moved if y.from_ == "theirs"]:
            items = items_at(path_in(x.path, their_canon, their_ids))
            w = writer(items)
            if w is not None:
                w.record_change(x.path)
            marks.append(SpecTakeInMark(document=name, path=x.path, kind="moved", items=items))
            paths.append((name, x.path))
        state["merged_canon"] = _CanonicalPaths(merged, refl)
        added = [a.path for a in r.report.added if a.from_ == "theirs"]
        for v in [x for x in r.report.merged if x.from_ == "theirs"]:
            if _under_any(v.path, added):
                continue
            field = K_SPEC_HEADLINE_FIELD if v.field == "headline" else v.field
            section = SpecChangeWriter.section_of(v.path, field)
            items = items_at(path_in(section, their_canon, their_ids))
            marks.append(
                SpecTakeInMark(document=name, path=v.path, field=v.field, kind=v.kind, items=items)
            )
            paths.append((name, v.path))
            w = writer(items)
            if w is None:
                continue
            if field in ("codeSpec", "units", "changes"):
                w.record_change(section)
                continue
            textual = field == K_SPEC_HEADLINE_FIELD or _is_text(refl, v.path, field)
            if not textual:
                w.record_change(section)
                continue

            def read(d: SpecDocument, p: Optional[str]) -> str:
                if p is None:
                    return ""
                if field == K_SPEC_HEADLINE_FIELD:
                    val = d.headline(p)
                elif field is None:
                    val = d.content(p)
                else:
                    val = d.form_field(p, field)
                return val or ""

            taken = read(merged, v.path)
            earlier = read(ours, path_in(v.path, ours_canon, ours_ids))
            if field == K_SPEC_HEADLINE_FIELD:
                merged.set_headline(v.path, earlier)
            elif field is None:
                merged.set_content(v.path, earlier)
            else:
                merged.set_form_field(v.path, field, earlier)
            w.set_value(v.path, field, taken)
        merges[name] = r.report
        if json_text(merged.to_json()) != json_text(ours.to_json()):
            out[name] = merged
            changed.append(name)

    prm = SpecDocument()
    prm.load_json(release.prm.to_json())
    kind_name = frm.kind if frm.kind is not None else "release"
    _add_release_entry(
        model,
        prm,
        "takenIn",
        f"{kind_name[0].upper()}{kind_name[1:]} {version} taken in",
        {
            "version": version,
            "date": date,
            "changeItems": _items_of(marks),
            "how": "tomspecs :spec-take-in",
        },
    )

    try:
        s = dict(out)
        s["prm.tomspecs.yaml"] = prm
        checks = sync_report(SpecDocumentSet(model, s)).to_json()
    except SpecDocumentSetError as e:
        raise SpecTakeInRefusal(
            SpecTakeInRefusalCode.PRM_INVALID,
            f"the merged documents do not form a set: {e}",
        )

    overlaps: list[SpecTakeInOverlap] = []
    if impact is not None:
        for key in ("written", "reliedOn"):
            rows = _get(impact, key)
            for row in rows if isinstance(rows, list) else []:
                section = _get(row, "path")
                if not isinstance(section, str):
                    continue
                for _, p in paths:
                    if _meets(p, section):
                        overlaps.append(SpecTakeInOverlap(p, p.split("/")[0], key, section))
    return SpecTakeInResult(
        version=version,
        already_taken_in=False,
        documents=out,
        prm=prm,
        changed=changed,
        merges=merges,
        marks=marks,
        checks=checks,
        impact_checked=impact is not None,
        changed_paths=paths,
        overlaps=overlaps,
    )


def _prm_root(model: Any) -> Any:
    root = next((r for r in model.roots if r.section_id == K_PRM_ROOT_SECTION_ID), None)
    if root is None:
        raise ValueError("the model has no PRM root")
    return root


def release_list_path(model: Any, member: str) -> str:
    """The path of the ``PRM``'s release part list *member* (``takenIn``,
    ``replays``, ``owedReplays``)."""
    refl = SpecReflection(model)
    root = _prm_root(model)
    cls = refl.class_named(root.type)
    rel = None if cls is None else cls.field_named("release")
    rel_class = refl.class_named(None if rel is None else rel.type)
    lst = None if rel_class is None else rel_class.field_named(member)
    return "/".join(
        [
            refl.root_segment(root),
            "release" if rel is None else refl.field_segment(rel),
            member if lst is None else refl.field_segment(lst),
        ]
    )


def release_entry_form(model: Any, member: str) -> str:
    """The form segment of an entry of the release part's list *member*."""
    refl = SpecReflection(model)
    root = _prm_root(model)
    cls = refl.class_named(root.type)
    rel = None if cls is None else cls.field_named("release")
    rel_class = refl.class_named(None if rel is None else rel.type)
    lf = None if rel_class is None else rel_class.field_named(member)
    entry = refl.class_named(None if lf is None else lf.element_type)
    form = _class_field(entry, "content", SpecFieldKind.FORM)
    return "content" if form is None else refl.field_segment(form)


def add_release_entry(
    model: Any,
    prm: SpecDocument,
    member: str,
    headline: str,
    values: dict[str, Optional[str]],
) -> str:
    """Adds an entry to the release part's list *member* of *prm*: its id the
    next number of the list's pattern, its *headline*, its form *values* (a
    ``None`` value left out). Answers the entry's path."""
    list_path = release_list_path(model, member)
    res = SpecReflection(model).resolve(list_path)
    pattern = None if res is None or res.field is None else res.field.section_id_pattern
    if pattern is None:
        stem = re.sub(r"-LST$", "", list_path.split("/")[-1])
    else:
        stem = re.sub(r"-?x+$", "", pattern)
    nxt = 1
    id_re = re.compile(f"{re.escape(stem)}-([0-9]+)")
    for id_ in [prm.item_section_id(i) for i in prm.list_items(list_path)]:
        m = id_re.fullmatch(id_ or "")
        if m is not None and int(m.group(1)) >= nxt:
            nxt = int(m.group(1)) + 1
    count = len(prm.list_items(list_path)) + 1
    if count > nxt:
        nxt = count
    item = prm.add_list_item(list_path, f"{stem}-{nxt}")
    prm.set_headline(item, headline)
    form = f"{item}/{release_entry_form(model, member)}"
    for key, value in values.items():
        if value is not None:
            prm.set_form_field(form, key, value)
    return item


# The TypeScript port's internal names.
_release_list = release_list_path
_release_entry_form = release_entry_form
_add_release_entry = add_release_entry


def _items_of(marks: list[SpecTakeInMark]) -> Optional[str]:
    items: dict[str, None] = {}
    for m in marks:
        for x in m.items:
            items.setdefault(x, None)
    return None if not items else ", ".join(items)


def _list_of_item(item: str) -> str:
    return _ITEM_SUFFIX.sub("", item)


def _meets(a: str, b: str) -> bool:
    """Whether *a* and *b* meet: one is the other, or lies under it."""

    def under(x: str, y: str) -> bool:
        return (
            x == y
            or x.startswith(f"{y}/")
            or re.match(f"{re.escape(y)}-[0-9]+(/|$)", x) is not None
        )

    return under(a, b) or under(b, a)
