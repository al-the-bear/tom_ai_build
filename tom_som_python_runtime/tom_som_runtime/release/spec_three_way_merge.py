"""The three-way merge of two versions of a specification document against
their common base (``tom_specs_release_cycles.md`` §RCY-PAR-TAK, a take-in
and a merge of lines): :func:`merge_three_way`. A port of
``tom_som_dart_runtime/lib/src/release/spec_three_way_merge.dart`` (by way of
the TypeScript runtime's ``release/spec_three_way_merge.ts``).

It works on the team review merge's engine pieces (``spec_review_merge.py``)
— paths canonical by section id, the homes of blocks, text and typed values,
items copied whole and compared whole, moves found by the longest common
subsequence and the conflict block of SOM §11.9.8 — where the review merge
writes each copy's change as an attributed mark, the three-way merge takes a
change as written: it merges specifications, not reviews.
"""

from __future__ import annotations

import re
from typing import Any, Callable, Iterable, Optional

from ..spec_document import SpecDocument
from ..spec_embedded import (
    _dart_string,
    embedded_canonical_text,
    is_embedded_rendition_text,
    parse_embedded_yaml,
    spec_embedded_content_at,
    write_embedded_yaml,
)
from ..spec_json_schema import json_text
from ..spec_model import SpecFieldKind
from ..spec_paths import spec_parent_path
from ..spec_reflection import SpecReflection
from ..spec_review_annotations import (
    SpecConflictAlternative,
    format_conflict_block,
    review_pieces,
)
from ..spec_review_merge import (
    _block_home,
    _CanonicalPaths,
    _class_field,
    _copy_document,
    _copy_item,
    _is_text,
    _item_signature,
    _moved,
    _root_of,
    _under,
)


class SpecThreeWayConflict:
    """One conflict of a three-way merge, written as the conflict block
    :attr:`id`."""

    def __init__(
        self,
        *,
        id: str,
        topic: str,
        path: str,
        base: str,
        ours: str,
        theirs: str,
        field: Optional[str] = None,
        paragraph: Optional[int] = None,
    ) -> None:
        #: The block's id, ``X-<n>``.
        self.id = id
        #: The block's topic.
        self.topic = topic
        #: The value's path (a structural conflict: the item's).
        self.path = path
        #: The form field, ``codeSpec`` or ``units``, or ``None``.
        self.field = field
        #: The unit's index among the value's paragraphs; ``None`` for a
        #: whole value.
        self.paragraph = paragraph
        #: The base's text, as the block names it.
        self.base = base
        #: Our text.
        self.ours = ours
        #: Their text.
        self.theirs = theirs

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "id": self.id,
            "topic": self.topic,
            "path": self.path,
            "field": self.field,
            "paragraph": self.paragraph,
            "base": self.base,
            "ours": self.ours,
            "theirs": self.theirs,
        }


class SpecThreeWayChange:
    """A value or item a three-way merge took: from which side (``ours``,
    ``theirs``, or ``both`` alike) and how (``added``, ``removed``,
    ``changed``, ``moved``)."""

    def __init__(self, path: str, field: Optional[str], from_: str, kind: str) -> None:
        #: Its path in the merged document (a removed item: in the base).
        self.path = path
        #: The form field, ``headline``, ``codeSpec``, ``units`` or
        #: ``changes``, or ``None``.
        self.field = field
        #: ``ours``, ``theirs`` or ``both``.
        self.from_ = from_
        #: ``added``, ``removed``, ``changed`` or ``moved``.
        self.kind = kind

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"path": self.path, "field": self.field, "from": self.from_, "kind": self.kind}


class SpecThreeWayRename:
    """Their item taken under a new id (:attr:`SpecThreeWayReport.renamed`)."""

    def __init__(self, from_: str, to: str, path: str) -> None:
        #: The id both sides gave their (different) items.
        self.from_ = from_
        #: The id their item has in the merged document.
        self.to = to
        #: Its path in the merged document.
        self.path = path

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"from": self.from_, "to": self.to, "path": self.path}


class SpecThreeWayReport:
    """What :func:`merge_three_way` did."""

    def __init__(self) -> None:
        #: The values changed on one side, or alike on both, and taken.
        self.merged: list[SpecThreeWayChange] = []
        #: The conflicts, in the order their blocks were written.
        self.conflicts: list[SpecThreeWayConflict] = []
        #: The items added (and taken).
        self.added: list[SpecThreeWayChange] = []
        #: The items removed (and taken).
        self.removed: list[SpecThreeWayChange] = []
        #: The items moved (and taken).
        self.moved: list[SpecThreeWayChange] = []
        #: Their items taken under a new id.
        self.renamed: list[SpecThreeWayRename] = []

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        out: dict[str, Any] = {
            "merged": [x.to_json() for x in self.merged],
            "conflicts": [x.to_json() for x in self.conflicts],
            "added": [x.to_json() for x in self.added],
            "removed": [x.to_json() for x in self.removed],
            "moved": [x.to_json() for x in self.moved],
        }
        if self.renamed:
            out["renamed"] = [x.to_json() for x in self.renamed]
        return out


class SpecThreeWayResult:
    """What :func:`merge_three_way` answers."""

    def __init__(self, merged: SpecDocument, report: SpecThreeWayReport) -> None:
        #: The merged document: ours with their changes taken and the
        #: conflicts written as blocks.
        self.merged = merged
        #: What the merge did.
        self.report = report

    @property
    def clean(self) -> bool:
        """Whether the merge left no conflict."""
        return len(self.report.conflicts) == 0


class SpecThreeWayOptions:
    """The options of :func:`merge_three_way`."""

    def __init__(
        self,
        *,
        model: Any,
        ours_label: Optional[str] = None,
        theirs_label: Optional[str] = None,
        path: Optional[str] = None,
        view: Optional[Callable[[str], str]] = None,
        conflict_keeps_ours: bool = False,
        merge_change_ids: bool = True,
    ) -> None:
        #: The model both sides are read with.
        self.model = model
        #: The name the conflict blocks give our side. Default ``ours``.
        self.ours_label = ours_label
        #: The name the conflict blocks give their side. Default ``theirs``.
        self.theirs_label = theirs_label
        #: Only their changes at or below this document path are taken.
        self.path = path
        #: How a text is read when the three are compared.
        self.view = view
        #: What a value both sides changed differently keeps beside its
        #: block: the base's (``False``) or ours (``True``).
        self.conflict_keeps_ours = conflict_keeps_ours
        #: Whether heading change ids are merged as sets.
        self.merge_change_ids = merge_change_ids


def merge_three_way(
    base: SpecDocument,
    ours: SpecDocument,
    theirs: SpecDocument,
    *,
    model: Any,
    ours_label: Optional[str] = None,
    theirs_label: Optional[str] = None,
    path: Optional[str] = None,
    view: Optional[Callable[[str], str]] = None,
    conflict_keeps_ours: bool = False,
    merge_change_ids: bool = True,
) -> SpecThreeWayResult:
    """Merges two versions of one document, *ours* and *theirs*, against
    their common *base* (``tom_specs_release_cycles.md`` §RCY-PAR-TAK), per
    section and per value — never as one text. None of the three is written;
    the result is ours with their changes taken and every conflict written as
    a conflict block (SOM §11.9.8), numbered after the highest ``X-<n>`` of
    ours."""
    o = SpecThreeWayOptions(
        model=model,
        ours_label=ours_label,
        theirs_label=theirs_label,
        path=path,
        view=view,
        conflict_keeps_ours=conflict_keeps_ours,
        merge_change_ids=merge_change_ids,
    )
    return _ThreeWay(base, ours, theirs, o).run()


def split_into_fragments(model: Any, merged: SpecDocument, fragments: dict[str, SpecDocument]) -> dict[str, SpecDocument]:
    """*merged* (a document assembled from *fragments*, each holding part of
    it) cut back into its fragments: every value goes to the fragment that
    holds it, or its nearest ancestor — by section id, so an item a merge
    added or moved goes with its list — and to the first fragment when none
    does."""
    refl = SpecReflection(model)
    names = list(fragments.keys())
    owner: dict[str, str] = {}
    for name, doc in fragments.items():
        canon = _CanonicalPaths(doc, refl)
        for p in _all_paths(doc):
            c = canon.of(p)
            owner.setdefault(c, name)
    mcanon = _CanonicalPaths(merged, refl)

    def owner_of(path: str) -> str:
        segs = mcanon.of(path).split("/")
        for k in range(len(segs), 0, -1):
            o = owner.get("/".join(segs[:k]))
            if o is not None:
                return o
        return names[0]

    j = merged.to_json()
    out: dict[str, dict[str, Any]] = {n: {"version": j.get("version")} for n in names}

    def store(name: str, key: str) -> dict[str, Any]:
        o = out[name]
        if o.get(key) is None:
            o[key] = {}
        return o[key]

    for key, entries in j.items():
        if not isinstance(entries, dict):
            continue
        for p, value in entries.items():
            if key == "forms" and isinstance(value, dict):
                for f, v in value.items():
                    fragment = owner.get(f"{mcanon.of(p)}\u0000{f}") or owner_of(p)
                    s = store(fragment, key)
                    if s.get(p) is None:
                        s[p] = {}
                    s[p][f] = v
            else:
                store(owner_of(p), key)[p] = value
    result: dict[str, SpecDocument] = {}
    for n in names:
        d = SpecDocument()
        d.load_json(out[n])
        result[n] = d
    return result


def _all_paths(d: SpecDocument) -> dict[str, None]:
    """Every path a document holds a value or a list at, in order."""
    out: dict[str, None] = {}
    for src in (d.content_paths, d.form_paths, d.headline_paths, d.code_spec_paths, d.units_paths, d.changes_paths):
        for p in src:
            out.setdefault(p, None)
    for lst in d.list_paths:
        out.setdefault(lst, None)
        for i in d.list_items(lst):
            out.setdefault(i, None)
    return out


def _under_any(path: str, items: Iterable[str]) -> bool:
    """Whether *path* lies at or under any of *items*."""
    return any(_under(path, a) for a in items)


class _Side:
    """One document of a three-way merge, with its paths canonical and an
    item's identity: its section id when the document holds it once."""

    def __init__(self, doc: SpecDocument, refl: SpecReflection) -> None:
        self.doc = doc
        self.canon = _CanonicalPaths(doc, refl)
        #: Section id → canonical item path, for ids the document holds once.
        self.by_id: dict[str, str] = {}
        seen: dict[str, int] = {}
        for lst in doc.list_paths:
            for item in doc.list_items(lst):
                id_ = self.canon.id_of(item)
                seen[id_] = seen.get(id_, 0) + 1
                self.by_id[id_] = self.canon.of(item)
        for id_ in list(self.by_id):
            if seen[id_] > 1:
                del self.by_id[id_]

    def items(self, lst: str) -> Optional[list[str]]:
        """The canonical item paths of the list at canonical *lst*, in order;
        ``None`` when the document lacks the list's parent."""
        p = self.canon.path_of(lst)
        if p is None:
            return None
        return [self.canon.of(i) for i in self.doc.list_items(p)]


def _id_of_canonical(item: str) -> str:
    return item[item.rfind("#") + 1:]


def _list_of_canonical(item: str) -> str:
    return item[: item.rfind("#")]


def _depth(x: str) -> int:
    return len(x.split("#"))


_HASH = re.compile(r"#([^/]+)")
_LAST_HASH = re.compile(r"#([^/#]+)$")


class _ThreeWay:
    def __init__(self, base: SpecDocument, ours: SpecDocument, theirs: SpecDocument, o: SpecThreeWayOptions) -> None:
        self.o = o
        self.refl = SpecReflection(o.model)
        self.merged = _copy_document(ours)
        self.ours_label = o.ours_label if o.ours_label is not None else "ours"
        self.theirs_label = o.theirs_label if o.theirs_label is not None else "theirs"
        self.b = _Side(base, self.refl)
        self.us = _Side(ours, self.refl)
        self.th = _Side(theirs, self.refl)
        self.report = SpecThreeWayReport()
        self._next_conflict: Optional[int] = None
        self.appends: dict[str, list[str]] = {}
        self.colliding: set[str] = set()
        self.renames: dict[str, str] = {}
        self.from_theirs: list[str] = []
        self._scope_read = False
        self._scope_value: Optional[str] = None
        self.kept_removed_by_us: set[str] = set()
        self.kept_removed_by_them: set[str] = set()

    def identity(self, side: _Side, path: str) -> str:
        """The canonical form of *path* in *side*: an item the base holds
        once is named by the base's canonical path wherever the side holds
        it."""
        c = side.canon.of(path)
        for m in reversed(list(_HASH.finditer(c))):
            id_ = m.group(1)
            there = self.b.by_id.get(id_)
            own = side.by_id.get(id_)
            if there is None or own is None:
                continue
            end = m.end()
            if c[:end] != own:
                continue
            return f"{there}{c[end:]}"
        return c

    @property
    def _scope(self) -> Optional[str]:
        if not self._scope_read:
            self._scope_value = None if self.o.path is None else self.identity(self.us, self.o.path)
            self._scope_read = True
        return self._scope_value

    def in_scope(self, node: str) -> bool:
        s = self._scope
        return s is None or _under(node, s) or _under(s, node)

    def merged_path(self, node: str) -> Optional[str]:
        """The merged document's path for an identity, or ``None`` when the
        merged document lacks one of its items."""
        merged_side = _Side(self.merged, self.refl)
        segs = node.split("/")
        for k in range(len(segs), 0, -1):
            m = _LAST_HASH.search(segs[k - 1])
            if m is None:
                continue
            prefix = "/".join(segs[:k])
            here = merged_side.by_id.get(m.group(1))
            item = merged_side.canon.path_of(here if here is not None else prefix)
            if item is None:
                continue
            rest = "/".join(segs[k:])
            if "#" in rest:
                return None
            return item if rest == "" else f"{item}/{rest}"
        return None if "#" in node else node

    def conflict(
        self,
        *,
        topic: str,
        text: str,
        base: str,
        ours: str,
        theirs: str,
        path: str,
        field: Optional[str] = None,
        paragraph: Optional[int] = None,
    ) -> str:
        if self._next_conflict is None:
            self._next_conflict = _highest_conflict_id(self.merged)
        self._next_conflict += 1
        id_ = f"X-{self._next_conflict}"
        self.report.conflicts.append(
            SpecThreeWayConflict(
                id=id_, topic=topic, path=path, field=field, paragraph=paragraph,
                base=base, ours=ours, theirs=theirs,
            )
        )
        return "\n".join(
            format_conflict_block(
                id_,
                topic,
                text,
                base,
                [
                    SpecConflictAlternative("a", (self.ours_label,), ours),
                    SpecConflictAlternative("b", (self.theirs_label,), theirs),
                ],
            )
        )

    def append(self, home: str, block: str) -> None:
        self.appends.setdefault(home, []).append(block)

    def home_of(self, path: str) -> str:
        h = _block_home(self.merged, self.refl, path, True)
        return h if h is not None else self._root_content()

    def outside_of(self, path: str) -> str:
        h = _block_home(self.merged, self.refl, spec_parent_path(path), False)
        return h if h is not None else self._root_content()

    def _root_content(self) -> str:
        root = _root_of(self.merged, self.refl)
        r = self.refl.root_for_segment(root)
        cls = self.refl.class_named(None if r is None else r.type)
        content = _class_field(cls, "content", SpecFieldKind.CONTENT)
        return f"{root}/{'content' if content is None else self.refl.field_segment(content)}"

    def run(self) -> SpecThreeWayResult:
        self.structure()
        self.values()
        self.apply_renames()
        for path, blocks in self.appends.items():
            value = self.merged.content(path) or ""
            self.merged.set_content(path, "\n\n".join([*([value] if value else []), *blocks]))
        return SpecThreeWayResult(self.merged, self.report)

    # -- Structure ---------------------------------------------------------

    def where_in(self, side: _Side, item: str) -> Optional[str]:
        id_ = _id_of_canonical(item)
        if self.b.by_id.get(id_) == item:
            return side.by_id.get(id_)
        return None if side.canon.path_of(item) is None else item

    def list_identity(self, side: _Side, at: str) -> str:
        return self.identity(side, side.canon.path_of(_list_of_canonical(at)))

    def structure(self) -> None:
        b, us, th = self.b, self.us, self.th
        base_items: list[str] = []
        for lst in b.doc.list_paths:
            for i in b.doc.list_items(lst):
                base_items.append(b.canon.of(i))
        base_items.sort(key=_depth)
        gone: set[str] = set()
        for item in base_items:
            if _under_any(item, gone):
                continue
            base_list = _list_of_canonical(item)
            in_ours = self.where_in(us, item)
            in_theirs = self.where_in(th, item) if self.in_scope(item) else in_ours
            their_side = th if self.in_scope(item) else us
            base_sig = _item_signature(b.doc, b.canon.path_of(item))

            def changed(s: _Side, at: Optional[str]) -> bool:
                return at is not None and _item_signature(s.doc, s.canon.path_of(at)) != base_sig

            list_o = None if in_ours is None else self.list_identity(us, in_ours)
            list_t = None if in_theirs is None else self.list_identity(their_side, in_theirs)
            base_path = b.canon.path_of(item)
            if in_ours is None and in_theirs is None:
                self.report.removed.append(SpecThreeWayChange(base_path, None, "both", "removed"))
                gone.add(item)
            elif in_theirs is None:
                at = self.merged_path(item)
                if changed(us, in_ours) or list_o != base_list:
                    self.kept_removed_by_them.add(item)
                    self.append(
                        self.home_of(at),
                        self.conflict(
                            topic="Item removed",
                            text=at,
                            base="kept",
                            ours="moved" if list_o != base_list else "changed",
                            theirs="removed",
                            path=at,
                        ),
                    )
                else:
                    self.merged.remove_list_item(at)
                    self.report.removed.append(SpecThreeWayChange(base_path, None, "theirs", "removed"))
                    gone.add(item)
            elif in_ours is None:
                if changed(th, in_theirs) or list_t != base_list:
                    added = self.insert_from_theirs(in_theirs, th.doc)
                    if added is not None:
                        self.kept_removed_by_us.add(item)
                        self.append(
                            self.home_of(added),
                            self.conflict(
                                topic="Item removed",
                                text=added,
                                base="kept",
                                ours="removed",
                                theirs="moved" if list_t != base_list else "changed",
                                path=added,
                            ),
                        )
                else:
                    self.report.removed.append(SpecThreeWayChange(base_path, None, "ours", "removed"))
                    gone.add(item)
            elif list_o != list_t:
                if list_o == base_list:
                    self.move_to_list(item, in_theirs)
                elif list_t != base_list:
                    at = self.merged_path(item)
                    self.append(
                        self.home_of(at),
                        self.conflict(
                            topic="Item moved",
                            text=at,
                            base=f"in {base_list}",
                            ours=f"moved to {list_o}",
                            theirs=f"moved to {list_t}",
                            path=at,
                        ),
                    )
                else:
                    self.report.moved.append(SpecThreeWayChange(self.merged_path(item), None, "ours", "moved"))
            elif list_o != base_list:
                self.report.moved.append(SpecThreeWayChange(self.merged_path(item), None, "both", "moved"))

        lists = list(dict.fromkeys(th.canon.of(lst) for lst in th.doc.list_paths))
        lists.sort(key=_depth)
        for lst in lists:
            self.added_items(lst)
        for lst in list(b.doc.list_paths):
            self.order(b.canon.of(lst))
        their_ids: set[str] = set()
        for lst in th.doc.list_paths:
            for i in th.doc.list_items(lst):
                their_ids.add(self.identity(th, i))
        for lst in us.doc.list_paths:
            for i in us.doc.list_items(lst):
                id_ = us.canon.id_of(i)
                if id_ in b.by_id or b.canon.path_of(us.canon.of(i)) is not None:
                    continue
                if _under_any(us.canon.of(i), {us.canon.of(a.path) for a in self.report.added}):
                    continue
                at = self.merged_path(self.identity(us, i))
                if at is None:
                    continue
                self.report.added.append(
                    SpecThreeWayChange(at, None, "both" if self.identity(us, i) in their_ids else "ours", "added")
                )

    def insert_from_theirs(
        self,
        item: str,
        src: SpecDocument,
        src_path: Optional[str] = None,
        section_id: Optional[str] = None,
    ) -> Optional[str]:
        th = self.th
        lst = _list_of_canonical(item)
        list_path = self.merged_path(self.identity(th, th.canon.path_of(lst)))
        if list_path is None:
            return None
        theirs_items = th.items(lst)
        k = theirs_items.index(item)
        ids = list(self.merged.list_items(list_path))
        anchor: Optional[str] = None
        for p in reversed(theirs_items[:k]):
            at = self.merged_path(self.identity(th, th.canon.path_of(p)))
            if at is not None and at in ids:
                anchor = at
                break
        at_i = 0 if anchor is None else ids.index(anchor) + 1
        path = self.merged.add_list_item(list_path, section_id if section_id is not None else _id_of_canonical(item))
        if at_i < len(ids):
            path = self.merged.move_list_item(self.o.model, path, at_i).path
        _copy_item(
            src,
            src_path if src_path is not None else th.canon.path_of(item),
            self.merged,
            path,
            None,
            self.refl,
        )
        self.from_theirs.append(path)
        return path

    def move_to_list(self, item: str, theirs_item: str) -> None:
        frm = self.merged_path(item)
        snapshot = _copy_document(self.merged)
        self.merged.remove_list_item(frm)
        to = self.insert_from_theirs(theirs_item, snapshot, frm)
        if to is None:
            self.merged.load_json(snapshot.to_json())
            return
        self.report.moved.append(SpecThreeWayChange(to, None, "theirs", "moved"))

    def added_items(self, lst: str) -> None:
        if not self.in_scope(lst):
            return
        theirs = self.th.items(lst)
        if theirs is None:
            return
        ours = self.us.items(lst)
        for item in theirs:
            id_ = _id_of_canonical(item)
            if id_ in self.b.by_id or self.b.canon.path_of(item) is not None:
                continue
            their_sig = _item_signature(self.th.doc, self.th.canon.path_of(item))
            if ours is not None and item in ours:
                if _item_signature(self.us.doc, self.us.canon.path_of(item)) == their_sig:
                    continue
                fresh = self._fresh_id(id_)
                at = self.insert_from_theirs(item, self.th.doc, None, fresh)
                if at is not None:
                    self.colliding.add(item)
                    self.renames[id_] = fresh
                    self.report.added.append(SpecThreeWayChange(at, None, "theirs", "added"))
                    self.report.renamed.append(SpecThreeWayRename(id_, fresh, at))
                continue
            elsewhere = self.us.by_id.get(id_)
            if (
                elsewhere is not None
                and _item_signature(self.us.doc, self.us.canon.path_of(elsewhere)) == their_sig
            ):
                continue
            at = self.insert_from_theirs(item, self.th.doc)
            if at is not None:
                self.report.added.append(SpecThreeWayChange(at, None, "theirs", "added"))

    def order(self, lst: str) -> None:
        if not self.in_scope(lst):
            return
        list_path = self.merged_path(lst)
        base_ids = self.b.items(lst)
        if list_path is None or base_ids is None:
            return

        def kept(s: _Side) -> list[str]:
            return [i for i in (s.items(lst) or []) if i in base_ids]

        ok = kept(self.us)
        tk = kept(self.th)
        kept_base = [i for i in base_ids if i in ok and i in tk]
        ok2 = [i for i in ok if i in kept_base]
        tk2 = [i for i in tk if i in kept_base]
        moved_o = set(_moved(kept_base, ok2))
        moved_o_list = _moved(kept_base, ok2)
        moved_t = set(_moved(kept_base, tk2))
        for id_ in moved_o_list:
            if id_ not in moved_t:
                self.report.moved.append(SpecThreeWayChange(self.merged_path(id_), None, "ours", "moved"))
        for id_ in tk2:
            if id_ not in moved_t:
                continue
            at = self.merged_path(id_)
            if id_ in moved_o:

                def before(l: list[str]) -> Optional[str]:
                    k = l.index(id_)
                    return None if k == 0 else l[k - 1]

                if before(ok2) == before(tk2):
                    self.report.moved.append(SpecThreeWayChange(at, None, "both", "moved"))
                    continue
                self.append(
                    self.home_of(at),
                    self.conflict(
                        topic="Item moved",
                        text=at,
                        base=f"position {kept_base.index(id_) + 1}",
                        ours=f"moved to position {ok2.index(id_) + 1}",
                        theirs=f"moved to position {tk2.index(id_) + 1}",
                        path=at,
                    ),
                )
                continue
            k = tk2.index(id_)
            items = self.merged.list_items(list_path)
            to = 0
            for p in reversed(tk2[:k]):
                pp = self.merged_path(p)
                if pp is not None and pp != at and pp in items:
                    without = list(items)
                    if at in without:
                        without.remove(at)
                    to = without.index(pp) + 1
                    break
            self.merged.move_list_item(self.o.model, at, to)
            self.report.moved.append(SpecThreeWayChange(self.merged_path(id_), None, "theirs", "moved"))

    # -- Values ------------------------------------------------------------

    def values(self) -> None:
        def read(s: _Side) -> dict[str, str]:
            d = s.doc
            out: dict[str, str] = {}

            def key(kind: str, path: str, field: Optional[str] = None) -> str:
                return f"{kind}\u0000{self.identity(s, path)}\u0000{field or ''}"

            for p in d.content_paths:
                out[key("c", p)] = d.content(p)
            for p in d.form_paths:
                for f in d.form_field_names(p):
                    out[key("f", p, f)] = d.form_field(p, f)
            for p in d.headline_paths:
                out[key("h", p)] = d.headline(p)
            for p in d.code_spec_paths:
                out[key("s", p)] = d.code_spec(p)
            for p in d.units_paths:
                out[key("u", p)] = d.units(p)
            for p in d.changes_paths:
                out[key("x", p)] = ",".join(d.changes(p))
            return out

        bv = read(self.b)
        ov = read(self.us)
        tv = read(self.th)
        keys = sorted(set(bv) | set(ov) | set(tv))

        def kind_of(frm: Optional[str], to: Optional[str]) -> str:
            return "added" if frm is None else ("removed" if to is None else "changed")

        view = self.o.view
        for k in keys:
            kind, node, field_s = k.split("\u0000")
            field = None if field_s == "" else field_s
            raw_base = bv.get(k)
            raw_ours = ov.get(k)
            raw_theirs = tv.get(k) if self.in_scope(node) else raw_ours
            if _under_any(node, self.kept_removed_by_them):
                raw_theirs = raw_ours
            if _under_any(node, self.kept_removed_by_us):
                raw_ours = raw_theirs
            if _under_any(node, self.colliding):
                raw_theirs = raw_ours
            if kind == "x" and self.o.merge_change_ids is False:
                continue

            def seen(v: Optional[str]) -> Optional[str]:
                return v if v is None or kind == "x" or view is None else view(v)

            base = seen(raw_base)
            ours = seen(raw_ours)
            theirs = seen(raw_theirs)
            label = {"h": "headline", "s": "codeSpec", "u": "units", "x": "changes"}.get(kind, field)
            path = self.merged_path(node)
            if path is None:
                continue
            if ours == theirs:
                if ours != base:
                    if _under_any(node, self.kept_removed_by_them) or _under_any(node, self.colliding):
                        frm = "ours"
                    elif _under_any(node, self.kept_removed_by_us):
                        frm = "theirs"
                    else:
                        frm = "both"
                    self.report.merged.append(SpecThreeWayChange(path, label, frm, kind_of(base, ours)))
                continue
            if theirs == base:
                self.report.merged.append(SpecThreeWayChange(path, label, "ours", kind_of(base, ours)))
                continue
            if kind == "x":
                self.merge_changes(path, base, ours, theirs)
                continue
            if kind == "f" and ours != base and self._is_derived(path, field):
                self.report.merged.append(SpecThreeWayChange(path, label, "ours", kind_of(base, ours)))
                continue
            if ours == base:
                self.put(kind, path, field, raw_theirs)
                self.report.merged.append(SpecThreeWayChange(path, label, "theirs", kind_of(base, theirs)))
                continue
            self.put(kind, path, field, raw_ours if self.o.conflict_keeps_ours else raw_base)
            if kind == "c":
                self.merge_content(path, raw_base or "", raw_ours or "", raw_theirs or "")
            elif kind == "f":
                self.append(
                    path,
                    self.conflict(
                        topic="Conflicting changes" if _is_text(self.refl, path, field) else "Value changed",
                        text=f"{path} {field}",
                        base=base or "",
                        ours=ours or "",
                        theirs=theirs or "",
                        path=path,
                        field=field,
                    ),
                )
            elif kind == "h":
                self.append(
                    self.home_of(path),
                    self.conflict(
                        topic="Headline changed",
                        text=path,
                        base=base or "",
                        ours=ours or "",
                        theirs=theirs or "",
                        path=path,
                        field="headline",
                    ),
                )
            else:
                self.append(
                    self.home_of(path),
                    self.conflict(
                        topic="Value changed",
                        text=f"{path} {label}",
                        base=base or "",
                        ours=ours or "",
                        theirs=theirs or "",
                        path=path,
                        field=label,
                    ),
                )

    def _is_derived(self, path: str, field: str) -> bool:
        res = self.refl.resolve(path)
        spec = None if res is None or res.field is None else res.field.form_fields
        if spec is None:
            return False
        for f in spec:
            if f.name == field:
                return f.derived_from is not None
        return False

    def _fresh_id(self, id_: str) -> str:
        stem = re.match(r"(.*?)(\d*)$", id_, re.S).group(1)
        pattern = re.compile(f"{re.escape(stem)}(\\d+)")
        top = 0
        for d in (self.merged, self.th.doc, self.b.doc):
            side = _Side(d, self.refl)
            for lst in d.list_paths:
                for i in d.list_items(lst):
                    m = pattern.fullmatch(side.canon.id_of(i))
                    if m is not None:
                        top = max(top, int(m.group(1)))
        for used in self.renames.values():
            m = pattern.fullmatch(used)
            if m is not None:
                top = max(top, int(m.group(1)))
        return f"{stem}{top + 1}"

    def apply_renames(self) -> None:
        if not self.renames:
            return
        ids = sorted(self.renames, key=lambda a: -len(a))
        token = re.compile(
            r"(?<![A-Za-z0-9_-])(" + "|".join(re.escape(i) for i in ids) + r")(?![A-Za-z0-9_-])"
        )

        def rename(v: str) -> str:
            return token.sub(lambda m: self.renames[m.group(1)], v)

        def taken(p: str) -> bool:
            return any(_under(p, t) for t in self.from_theirs)

        for p in list(self.merged.content_paths):
            if not taken(p):
                continue
            v = self.merged.content(p)
            r = rename(v)
            if r != v:
                self.merged.set_content(p, r)
        for p in list(self.merged.form_paths):
            if not taken(p):
                continue
            for f in list(self.merged.form_field_names(p)):
                v = self.merged.form_field(p, f)
                r = rename(v)
                if r != v:
                    self.merged.set_form_field(p, f, r)

    def put(self, kind: str, path: str, field: Optional[str], value: Optional[str]) -> None:
        v = value or ""
        if kind == "c":
            self.merged.set_content(path, v)
        elif kind == "f":
            self.merged.set_form_field(path, field, v)
        elif kind == "h":
            self.merged.set_headline(path, v)
        elif kind == "s":
            self.merged.set_code_spec(path, v)
        elif kind == "u":
            self.merged.set_units(path, v)

    def merge_changes(self, path: str, base: Optional[str], ours: Optional[str], theirs: Optional[str]) -> None:
        def split(v: Optional[str]) -> list[str]:
            return [] if not v else v.split(",")

        b0, o0, t0 = split(base), split(ours), split(theirs)
        out = [x for x in o0 if x not in b0 or x in t0] + [x for x in t0 if x not in b0 and x not in o0]
        self.merged.set_changes(path, out)
        self.report.merged.append(SpecThreeWayChange(path, "changes", "both", "changed"))

    def merge_content(self, path: str, base: str, ours: str, theirs: str) -> None:
        defn = spec_embedded_content_at(self.o.model, path)
        if defn is not None and self.merge_embedded(path, defn, base, ours, theirs):
            return
        if not _is_text(self.refl, path, None):
            self.append(
                self.outside_of(path),
                self.conflict(topic="Value changed", text=path, base=base, ours=ours, theirs=theirs, path=path),
            )
            return
        view = self.o.view

        def seen(v: str) -> str:
            return v if view is None else view(v)

        def units(v: str) -> list[str]:
            return [p.text for p in review_pieces(v)]

        bu, ou, tu = units(seen(base)), units(seen(ours)), units(seen(theirs))
        rb, ro, rt = units(base), units(ours), units(theirs)
        aligned = len(rb) == len(bu) and len(ro) == len(ou) and len(rt) == len(tu)
        if not aligned or len(bu) != len(ou) or len(bu) != len(tu):
            kept = ours if self.o.conflict_keeps_ours else base
            self.merged.set_content(
                path,
                "\n\n".join(
                    [
                        *([kept] if kept else []),
                        self.conflict(
                            topic="Conflicting changes", text=path, base=base, ours=ours, theirs=theirs, path=path
                        ),
                    ]
                ),
            )
            return
        out: list[str] = []
        for u in range(len(bu)):
            if ou[u] == tu[u] or tu[u] == bu[u]:
                out.append(ro[u])
            elif ou[u] == bu[u]:
                out.append(rt[u])
            else:
                out.append(ro[u] if self.o.conflict_keeps_ours else rb[u])
                out.append(
                    self.conflict(
                        topic="Conflicting changes",
                        text=f"{path}, paragraph {u}",
                        base=rb[u],
                        ours=ro[u],
                        theirs=rt[u],
                        path=path,
                        paragraph=u,
                    )
                )
        self.merged.set_content(path, "\n\n".join(out))
        self.report.merged.append(SpecThreeWayChange(path, None, "both", "changed"))

    def merge_embedded(self, path: str, defn: Any, base: str, ours: str, theirs: str) -> bool:
        view = self.o.view

        def data(raw: str) -> Any:
            v = raw if view is None else view(raw)
            if len(v) == 0:
                return None
            if is_embedded_rendition_text(v):
                return _UNREAD
            p = parse_embedded_yaml(v)
            return p.value if p.ok else _UNREAD

        bd, od, td = data(base), data(ours), data(theirs)
        if bd is _UNREAD or od is _UNREAD or td is _UNREAD:
            return False
        places: list[str] = []
        with_base = _merge_data(bd, od, td, defn.item_key, "", places, "base")

        def text(v: Any) -> str:
            if v is None:
                return ""
            yaml = write_embedded_yaml(v).rstrip()
            c = embedded_canonical_text(self.o.model, path, yaml)
            return yaml if c is None else c

        if not places:
            self.merged.set_content(path, text(with_base))
            self.report.merged.append(SpecThreeWayChange(path, None, "both", "changed"))
            return True
        with_ours = _merge_data(bd, od, td, defn.item_key, "", [], "ours")
        with_theirs = _merge_data(bd, od, td, defn.item_key, "", [], "theirs")
        self.merged.set_content(path, ours if self.o.conflict_keeps_ours else text(with_base))
        self.append(
            self.outside_of(path),
            self.conflict(
                topic="Conflicting changes",
                text=path,
                base=text(with_base),
                ours=text(with_ours),
                theirs=text(with_theirs),
                path=path,
            ),
        )
        return True


_UNREAD = object()


def _at(m: dict, key: Any) -> Any:
    return m.get(key)


def _merge_data(
    base: Any,
    ours: Any,
    theirs: Any,
    item_key: Optional[str],
    at: str,
    places: list[str],
    prefer: str,
) -> Any:
    """*ours* and *theirs* (data) merged against *base*: a keyed list's
    entries by *item_key*, a mapping's entries by key, any other value
    whole. A place both changed differently takes *prefer*'s value and is
    added to *places* as its pointer."""
    j = json_text
    if j(ours) == j(theirs) or j(theirs) == j(base):
        return ours
    if j(ours) == j(base):
        return theirs

    def pick(b: Any, o: Any, t: Any) -> Any:
        return o if prefer == "ours" else (t if prefer == "theirs" else b)

    if isinstance(ours, dict) and isinstance(theirs, dict) and (base is None or isinstance(base, dict)):
        b = base if base is not None else {}
        out: dict[str, Any] = {}
        keys = list(dict.fromkeys([*ours.keys(), *theirs.keys()]))
        for k in keys:
            in_o = k in ours
            in_t = k in theirs
            v = _merge_data(
                _at(b, k),
                _at(ours, k) if in_o else None,
                _at(theirs, k) if in_t else None,
                None,
                f"{at}/{_dart_string(k)}",
                places,
                prefer,
            )
            removed = (not in_o and k in b and j(_at(theirs, k)) == j(_at(b, k))) or (
                not in_t and k in b and j(_at(ours, k)) == j(_at(b, k))
            )
            if not removed and v is not None:
                out[_dart_string(k)] = v
        return out
    if (
        item_key is not None
        and isinstance(ours, list)
        and isinstance(theirs, list)
        and (base is None or isinstance(base, list))
    ):

        def key_of(e: Any) -> Optional[str]:
            return _dart_string(e[item_key]) if isinstance(e, dict) and item_key in e else None

        def by_key(l: list) -> dict[str, Any]:
            m: dict[str, Any] = {}
            for e in l:
                kk = key_of(e)
                if kk is not None:
                    m[kk] = e
            return m

        lists = [ours, theirs, *([base] if isinstance(base, list) else [])]
        if any(key_of(e) is None for l in lists for e in l):
            places.append(at)
            return pick(base, ours, theirs)
        bm = by_key(base if base is not None else [])
        om = by_key(ours)
        tm = by_key(theirs)
        res: list[Any] = []
        order = [*om.keys(), *[k for k in tm.keys() if k not in om]]
        for k in order:
            in_o, in_t, in_b = k in om, k in tm, k in bm
            if in_b and not in_o and j(_at(tm, k)) == j(_at(bm, k)):
                continue
            if in_b and not in_t and j(_at(om, k)) == j(_at(bm, k)):
                continue
            if in_b and (not in_o or not in_t):
                places.append(f"{at}/{k}")
                v = pick(_at(bm, k), _at(om, k), _at(tm, k))
                if v is not None:
                    res.append(v)
                continue
            res.append(_merge_data(_at(bm, k), _at(om, k), _at(tm, k), None, f"{at}/{k}", places, prefer))
        return res
    places.append(at)
    return pick(base, ours, theirs)


_CONFLICT_ID = re.compile(r"\*\*X-([0-9]+)")


def _highest_conflict_id(doc: SpecDocument) -> int:
    """The highest ``X-<n>`` of the conflict blocks *doc* holds already."""
    n = 0
    for p in doc.content_paths:
        for m in _CONFLICT_ID.finditer(doc.content(p) or ""):
            n = max(n, int(m.group(1)))
    return n
