"""``backfill``: the accepted end state of the Phase 3 documents, carried into
the Blueprint (DP-part-operations-2).

A port of `tom_som_dart_runtime/lib/src/spec_backfill.dart` (a ``part of``
``spec_document_set.dart`` there); it reads the comparison internals
:class:`SpecSetCheck` the set module exposes.
"""

from __future__ import annotations

import datetime as _dt
import functools
import re
from dataclasses import dataclass, field as dc_field
from typing import Any, Iterable, Optional

from .spec_derive_fields import derive_fields
from .spec_document import SpecDocument
from .spec_document_set import (
    SpecDocumentSet,
    SpecSetCheck,
    SpecSetFound,
    SpecSyncCode,
    SpecSyncFinding,
    SpecSyncHolder,
    SpecSyncPlace,
    SpecSyncResolution,
    spec_sync_code_index,
)
from .spec_model import SpecFieldKind
from .spec_place import spec_section_positions
from .spec_review_annotations import K_SPEC_HEADLINE_FIELD, SpecReviewAnnotations
from .spec_list_order import spec_item_id, spec_renamed_path, spec_renumber_lists


class SpecBackfillError(Exception):
    """Why :func:`backfill` refuses a set."""

    def __init__(self, code: str, places: list[SpecSyncPlace], message: str) -> None:
        super().__init__(message)
        #: ``setHasMarks``: a document holds an inline mark or an annotation
        #: block; ``noBlueprint``: the set has no Blueprint.
        self.code = code
        #: The places holding them, in document order.
        self.places = places
        #: The message.
        self.message = message

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form (no message)."""
        return {"code": self.code, "places": [p.to_json() for p in self.places]}

    def __str__(self) -> str:
        return f"SpecBackfillError({self.code}): {self.message}"


@dataclass(frozen=True)
class SpecBackfillChange:
    """One place :func:`backfill` wrote in the Blueprint."""

    #: The pair the change belongs to; empty for the revision entry and the
    #: derived places written after it.
    pair: str
    #: ``value`` (a value written or cleared), ``elementAdded``,
    #: ``elementRemoved``, ``revision`` (the history entry), ``derived`` (a
    #: derived place rewritten).
    kind: str
    #: The value's path, or the element's.
    path: str
    #: The form field (:data:`K_SPEC_HEADLINE_FIELD` for a headline), or
    #: ``None``.
    field: Optional[str] = None
    #: The value before (for an element, its id before).
    old_value: str = ""
    #: The value after (for an element, its id after).
    new_value: str = ""

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        out: dict[str, Any] = {"pair": self.pair, "kind": self.kind, "path": self.path}
        if self.field is not None:
            out["field"] = self.field
        out["old"] = self.old_value
        out["new"] = self.new_value
        return out


@dataclass(frozen=True)
class SpecBackfillLeft:
    """A finding :func:`backfill` left, with the reason."""

    #: The finding.
    finding: SpecSyncFinding
    #: ``heldHere`` (the Blueprint holds the value: the agent corrects the
    #: Phase 3 document), ``mayBeAdded`` (under ``subset``, not carried in),
    #: or the finding's resolution (``agent``, ``info``).
    reason: str

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"finding": self.finding.to_json(), "reason": self.reason}


@dataclass(frozen=True)
class SpecBackfillResult:
    """What :func:`backfill` did."""

    #: The Blueprint written: the set's own, or its copy on a dry run.
    blueprint: SpecDocument
    #: Every place written, in the order written.
    changes: list[SpecBackfillChange]
    #: Every finding in scope it did not resolve, with the reason.
    left: list[SpecBackfillLeft]
    #: The item paths the closing derivation renumbered, old → new.
    renamed: dict[str, str] = dc_field(default_factory=dict)

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form (the Blueprint as its stores)."""
        return {
            "changes": [c.to_json() for c in self.changes],
            "left": [lf.to_json() for lf in self.left],
            "blueprint": self.blueprint.to_json(),
        }


def _cmp(a: Any, b: Any) -> int:
    return -1 if a < b else (1 if a > b else 0)


def backfill(
    doc_set: SpecDocumentSet,
    pairs: Optional[Iterable[str]] = None,
    path: Optional[str] = None,
    dry_run: bool = False,
    author: Optional[str] = None,
    date: Optional[str] = None,
    changes: Any = None,
) -> SpecBackfillResult:
    """Carries the end state of the Phase 3 documents into the Blueprint, as
    plain values (DP-part-operations-2): for every shared place whose holder
    is the Phase 3 document, the holder's value — a differing or missing value
    written, a value the Phase 3 document emptied cleared, an element only in
    the Phase 3 document added (with its stored section id, after its nearest
    preceding neighbour the Blueprint holds, or first), an element only in the
    Blueprint removed (DP-part-operations-3).

    It leaves ``detailOnly`` places, a ``heldHere`` place the documents
    disagree on, an element that under ``subset`` may be added, and every
    finding across two documents: each is listed in
    :attr:`SpecBackfillResult.left` with the reason.

    It refuses a set holding any inline mark or annotation block
    (:class:`SpecBackfillError`, ``setHasMarks``, the places named). It writes
    only the Blueprint; when it changed anything it adds one entry to the
    Blueprint's revision history (the ``RVENT`` list) naming the pairs, by
    *author* on *date*, and rewrites the Blueprint's derived places
    (``derive_fields``, plain). *pairs* and *path* (a Blueprint path) scope
    it; *dry_run* writes a copy. A second run right after the first writes
    nothing.

    The Phase 3 documents are compared as derived: each a copy with its
    derived places derived and its ``inverseOf`` ends completed across the
    set (an end whose other end another Phase 3 document holds gets the id
    that end names), as the Blueprint, which holds both ends in one document,
    derives them after the write. The documents themselves are not changed;
    the links across two documents are still listed as left, read in the
    documents as they are.

    *changes* (a ``SpecChangeContext``, a release in work, SOM §11.9.3): the
    backfill runs on the release's view of the set and the Blueprint's
    changes are written as release change marks of its items
    (``SpecChangeWriter.adopt``)."""
    bp_root = doc_set.blueprint_root
    bp_name = None if bp_root is None else doc_set.name_of(bp_root)
    if bp_name is None:
        raise SpecBackfillError("noBlueprint", [], "the set holds no Blueprint")
    if changes is not None:
        from .release.spec_change_marks import SpecChangeWriter, spec_release_views

        befores, views = spec_release_views(doc_set)
        r = backfill(views, pairs=pairs, path=path, author=author, date=date)
        if dry_run:
            target_doc = SpecDocument()
            target_doc.load_json(doc_set.get(bp_name).to_json())
        else:
            target_doc = doc_set.get(bp_name)
        if r.changes:
            SpecChangeWriter(target_doc, changes, model=doc_set.model).adopt(
                r.blueprint, view=befores[bp_name], renamed=r.renamed
            )
        return SpecBackfillResult(
            blueprint=target_doc, changes=r.changes, left=r.left, renamed=r.renamed
        )
    scope = set(pairs) if pairs is not None else None
    refl = doc_set.refl

    # No review in progress.
    marked: list[SpecSyncPlace] = []
    for name in doc_set.names:
        doc = doc_set.get(name)
        assert doc is not None
        root_type = doc_set.root_of(name)
        root = next(refl.root_segment(r) for r in refl.model.roots if r.type == root_type)
        seen: set[str] = set()
        for a in SpecReviewAnnotations(doc).list():
            k = f"{a.path}#{a.field or ''}"
            if k in seen:
                continue
            seen.add(k)
            marked.append(SpecSyncPlace(document=name, root=root, path=a.path, field=a.field))
    if len(marked) > 0:
        raise SpecBackfillError(
            "setHasMarks",
            marked,
            f"the set holds {len(marked)} value(s) with inline marks or "
            "annotation blocks; backfill carries the end state of an accepted "
            "review, so decide them first",
        )

    bp_doc = doc_set.get(bp_name)
    assert bp_doc is not None
    if dry_run:
        target = SpecDocument()
        target.load_json(bp_doc.to_json())
    else:
        target = bp_doc
    # The Blueprint is compared with the Phase 3 documents as derived: the
    # Blueprint's own derivation, run after the write, would otherwise put back
    # what the comparison removed, and every run would undo the one before.
    # The run's date: the revision entry's day, and the date every derivation
    # of the run writes into the ids it generates.
    day = date if date is not None else _dt.date.today().isoformat()
    derived_set = _derived_phase3(doc_set, bp_name, day)
    c = SpecSetCheck(derived_set)
    index = 0
    for p in derived_set.pairs:
        if scope is None or p.section_id in scope:
            c.compare_pair(p, index)
        index += 1
    c.compare_link_rows(scope, index)
    index += 1
    # The links across two documents are the agent's; they are listed as
    # left, read in the documents as they are.
    cross = SpecSetCheck(doc_set)
    cross.cross_checks(scope, index)
    c.out.extend(cross.out)

    def compare(a: SpecSetFound, b: SpecSetFound) -> int:
        if a.order != b.order:
            return a.order - b.order
        k = _cmp(a.key, b.key)
        if k != 0:
            return k
        return spec_sync_code_index(a.finding.code) - spec_sync_code_index(b.finding.code)

    c.out.sort(key=functools.cmp_to_key(compare))

    def in_scope(f: SpecSyncFinding) -> bool:
        return path is None or f.blueprint.path == path or f.blueprint.path.startswith(f"{path}/")

    # The Blueprint before the run: an id a derived list loses because the run
    # removed its row follows the rows; any other stays and is reported.
    baseline = SpecDocument()
    baseline.load_json(target.to_json())
    w = _Backfill(derived_set, target, bp_name)
    left: list[SpecBackfillLeft] = []
    apply: list[SpecSetFound] = []
    for o in c.out:
        f = o.finding
        if not in_scope(f):
            continue
        if f.resolution == SpecSyncResolution.BACKFILL:
            apply.append(o)
        else:
            if f.holder == SpecSyncHolder.BLUEPRINT:
                reason = "heldHere"
            elif f.code == SpecSyncCode.SHARED_ELEMENT_MAY_BE_ADDED:
                reason = "mayBeAdded"
            else:
                reason = f.resolution
            left.append(SpecBackfillLeft(f, reason))
    w.apply(apply)
    renamed: dict[str, str] = {}
    if len(w.changes) > 0:
        w.revision_entry(author, day)
        # The rows were just levelled from the document that holds them: no
        # row is proposed for a derived reference list, and only the ids whose
        # rows the run removed leave it. The derivation stays inside *pairs* /
        # *path*.
        derived = derive_fields(
            doc_set.model,
            target,
            marked=False,
            at=day,
            propose_unbacked_rows=False,
            baseline=baseline,
            scope=_scope(doc_set, scope, path),
        )
        # derive_fields ends with the lists numbered positionally: the changes
        # made before it name the paths the document holds now.
        w.rename_changes(derived.renamed)
        renamed = dict(derived.renamed)
        for d in derived.changes:
            w.changes.append(
                SpecBackfillChange(
                    pair="",
                    kind="derived",
                    path=d.path,
                    field=d.field,
                    old_value=d.old_value,
                    new_value=d.new_value,
                )
            )
    return SpecBackfillResult(
        blueprint=target, changes=w.changes, left=left, renamed=renamed
    )


def _derived_phase3(
    doc_set: SpecDocumentSet, bp_name: str, day: str
) -> SpecDocumentSet:
    """*doc_set* with each Phase 3 document replaced by a derived copy
    (``derive_fields``, plain) whose ``inverseOf`` ends are also completed
    across the set: an end whose other end is held in another Phase 3
    document gets the id that end names, as the Blueprint, holding both ends
    in one document, derives it. The documents of *doc_set* are not changed;
    the Blueprint is the same object. Derived on *day*, the run's date: a row
    a derivation adds carries a generated id with its date code."""
    copies: dict[str, SpecDocument] = {}
    for n in doc_set.names:
        d = doc_set.get(n)
        assert d is not None
        if n == bp_name:
            copies[n] = d
        else:
            c = SpecDocument()
            c.load_json(d.to_json())
            copies[n] = c
    derived = SpecDocumentSet(doc_set.model, copies)

    def derive() -> None:
        for n in derived.names:
            if n != bp_name:
                derive_fields(doc_set.model, copies[n], marked=False, at=day)

    derive()
    # Each round adds the ids an end names back; a round that adds nothing
    # ends it. An added id can make a derivation inside its document, so each
    # round derives again. The rounds are bounded by the ids the set names.
    while True:
        check = SpecSetCheck(derived)
        check.cross_checks(None, 0)
        added = False
        for o in check.out:
            f = o.finding
            if f.code != SpecSyncCode.CROSS_INVERSE_MISSING:
                continue
            d = f.detail
            doc = None if d.document is None else copies.get(d.document)
            if doc is None or d.document == bp_name or d.field is None:
                continue
            # Written where the end resolves to its form field, as inside one
            # document; an end whose entry holds no such place is the agent's.
            r = derived.refl.resolve(d.path)
            spec = None
            if r is not None and r.field is not None:
                spec = next((x for x in r.field.form_fields if x.name == d.field), None)
            if spec is None:
                continue
            ids = SpecSetCheck.ids(doc.form_field(d.path, d.field) or "")
            if d.value in ids:
                continue
            # A single-reference end already naming another id is not written:
            # a second id would break it.
            if len(ids) > 0 and not spec.multiple:
                continue
            doc.set_form_field(d.path, d.field, ", ".join([*ids, d.value or ""]))
            added = True
        if not added:
            return derived
        derive()


def _scope(
    doc_set: SpecDocumentSet, pairs: Optional[set[str]], path: Optional[str]
) -> Optional[list[str]]:
    """The Blueprint paths a run over *pairs* and *path* may write: the
    selected pairs' Blueprint anchors, cut to *path*; ``None``: everywhere."""
    if pairs is None:
        return None if path is None else [path]

    def under(p: str, of: str) -> bool:
        return p == of or p.startswith(f"{of}/")

    out: list[str] = []
    for p in doc_set.pairs:
        if p.section_id not in pairs:
            continue
        if path is None or under(p.blueprint_anchor, path):
            out.append(p.blueprint_anchor)
        elif under(path, p.blueprint_anchor):
            out.append(path)
    return out


_LAST_NUMBER = re.compile(r"(\d+)(?!.*\d)")


class _Backfill:
    def __init__(self, doc_set: SpecDocumentSet, doc: SpecDocument, name: str) -> None:
        self.set = doc_set
        self.doc = doc
        self.name = name
        self.changes: list[SpecBackfillChange] = []
        self._pairs: set[str] = set()

    @property
    def refl(self) -> Any:
        return self.set.refl

    def _get(self, path: str, field: Optional[str]) -> str:
        if field == K_SPEC_HEADLINE_FIELD:
            v = self.doc.headline(path)
        elif field is None:
            v = self.doc.content(path)
        else:
            v = self.doc.form_field(path, field)
        return v if v is not None else ""

    def _set(self, path: str, field: Optional[str], value: str) -> None:
        if field == K_SPEC_HEADLINE_FIELD:
            self.doc.set_headline(path, value)
        elif field is None:
            self.doc.set_content(path, value)
        else:
            self.doc.set_form_field(path, field, value)

    def _write(self, pair: str, path: str, field: Optional[str], value: str) -> None:
        old = self._get(path, field)
        if old.strip() == value.strip():
            return
        self._set(path, field, value)
        self._pairs.add(pair)
        self.changes.append(
            SpecBackfillChange(
                pair=pair, kind="value", path=path, field=field, old_value=old, new_value=value
            )
        )

    def _id_of(self, item: str) -> str:
        return self._id_in(self.doc, item)

    def _id_in(self, doc: SpecDocument, item: str) -> str:
        return spec_item_id(self.refl, doc, item)

    @staticmethod
    def _rel(key: str) -> str:
        body = key[2:]
        hash_ = body.find("#")
        return body if hash_ < 0 else body[:hash_]

    def _apply_link_rows(self, found: list[SpecSetFound]) -> None:
        """The link rows: a converse the Phase 3 row says at least as much as
        goes, a row held only at the other end comes in with every value the
        Phase 3 row holds, and a row held at both ends takes the Phase 3 type
        and text. A row at neither end, or one saying more here, is the
        agent's and never reaches this."""
        doc = self.doc
        for o in found:
            f = o.finding
            if f.code not in (
                SpecSyncCode.SHARED_LINK_ROW_CONVERSE,
                SpecSyncCode.SHARED_LINK_ROW_ONLY_IN_BLUEPRINT,
            ):
                continue
            if not doc.remove_list_item(f.blueprint.path):
                continue
            self._pairs.add(f.pair)
            self.changes.append(
                SpecBackfillChange(
                    pair=f.pair,
                    kind="elementRemoved",
                    path=f.blueprint.path,
                    old_value=f.blueprint.value or "",
                )
            )
        for o in found:
            f = o.finding
            if f.code != SpecSyncCode.SHARED_LINK_ROW_DIFFERS:
                continue
            self._write(f.pair, f.blueprint.path, f.blueprint.field, f.detail.value or "")
        for o in found:
            f = o.finding
            if f.code != SpecSyncCode.SHARED_LINK_ROW_MISSING:
                continue
            assert f.detail.document is not None
            source = self.set.get(f.detail.document)
            assert source is not None
            row = f.detail.path
            item = doc.add_list_item(f.blueprint.path)
            self._pairs.add(f.pair)
            self.changes.append(
                SpecBackfillChange(
                    pair=f.pair,
                    kind="elementAdded",
                    path=item,
                    new_value=f.detail.value or "",
                )
            )

            def under(p: str, row: str = row) -> bool:
                return p == row or p.startswith(f"{row}/")

            for p in list(source.form_paths):
                if not under(p):
                    continue
                for fname in list(source.form_field_names(p)):
                    v = source.form_field(p, fname) or ""
                    if v != "":
                        doc.set_form_field(f"{item}{p[len(row):]}", fname, v)
            for p in list(source.content_paths):
                if not under(p):
                    continue
                v = source.content(p) or ""
                if v != "":
                    doc.set_content(f"{item}{p[len(row):]}", v)
            for p in list(source.headline_paths):
                if not under(p):
                    continue
                v = source.headline(p) or ""
                if v != "":
                    doc.set_headline(f"{item}{p[len(row):]}", v)

    def apply(self, found: list[SpecSetFound]) -> None:
        self._apply_link_rows(found)

        doc = self.doc
        # Content only the Blueprint holds is the agent's (resolution
        # ``agent``): nothing tells whether the Phase 3 document removed it or
        # the Blueprint gained it later, so no run removes or clears it.

        # 1. Values, and the ids of reference fields.
        ids: dict[str, tuple[str, dict[str, None]]] = {}

        def ids_of(key: str, pair: str) -> tuple[str, dict[str, None]]:
            e = ids.get(key)
            if e is None:
                e = (pair, {})
                ids[key] = e
            return e

        for o in found:
            f = o.finding
            if o.key.startswith("i:"):
                continue
            field = f.blueprint.field
            if f.code in (
                SpecSyncCode.SHARED_VALUE_DIFFERS,
                SpecSyncCode.SHARED_VALUE_DIFFERS_IN_WHITESPACE,
                SpecSyncCode.SHARED_VALUE_DIFFERS_IN_NOTATION,
                SpecSyncCode.SHARED_VALUE_MISSING,
            ):
                assert o.d is not None
                self._write(f.pair, f.blueprint.path, field, o.d.values[o.key].value)
            elif f.code == SpecSyncCode.SHARED_ELEMENT_MISSING:
                ids_of(f"{f.blueprint.path}#{field}", f.pair)[1][f.detail.value or ""] = None
        for key, (pair, add) in ids.items():
            hash_ = key.rfind("#")
            p = key[:hash_]
            field = key[hash_ + 1:]
            now: list[str] = []
            for s in self._get(p, field).split(","):
                if s.strip() != "":
                    now.append(s.strip())
            for x in add:
                if x not in now:
                    now.append(x)
            self._write(pair, p, field, ", ".join(now))

        # 2. Elements only in the Phase 3 document come in, each with every
        # value the pair shares beneath it, then take their place.
        added: list[tuple[str, str, list[str]]] = []
        for o in found:
            if o.finding.code != SpecSyncCode.SHARED_ELEMENT_MISSING or not o.key.startswith("i:"):
                continue
            d = o.d
            assert d is not None
            rel = o.key[2:]
            id_ = rel[rel.rfind("[") + 1: len(rel) - 1]
            lst = o.finding.blueprint.path
            detail_item = d.items[rel]
            item = doc.add_list_item(lst, id_)
            self._pairs.add(o.finding.pair)
            self.changes.append(
                SpecBackfillChange(pair=o.finding.pair, kind="elementAdded", path=item, new_value=id_)
            )
            # Nested elements first (shortest key first), then the values.
            mapped: dict[str, str] = {detail_item: item}
            nested = sorted((k for k in d.items if k.startswith(f"{rel}/")), key=len)
            for k in nested:
                d_path = d.items[k]
                parent: Optional[tuple[str, str]] = None
                for m in mapped.items():
                    if d_path.startswith(f"{m[0]}/") and (
                        parent is None or len(m[0]) > len(parent[0])
                    ):
                        parent = m
                if parent is None:
                    continue
                seg = d_path[len(parent[0]) + 1:]
                nested_id = k[k.rfind("[") + 1: len(k) - 1]
                mapped[d_path] = doc.add_list_item(
                    f"{parent[1]}/{seg[: seg.rfind('-')]}", nested_id
                )

            def into(d_path: str) -> Optional[str]:
                best: Optional[tuple[str, str]] = None
                for m in mapped.items():
                    if (d_path == m[0] or d_path.startswith(f"{m[0]}/")) and (
                        best is None or len(m[0]) > len(best[0])
                    ):
                        best = m
                return None if best is None else f"{best[1]}{d_path[len(best[0]):]}"

            for k, v in d.values.items():
                r = _Backfill._rel(k)
                if r != rel and not r.startswith(f"{rel}/"):
                    continue
                target = into(v.path)
                if target is None or v.value == "":
                    continue
                self._set(target, v.field, v.value)
            # The detail list's order, by id.
            detail_doc = self.set.get(o.finding.detail.document or "")
            assert detail_doc is not None
            detail_list = detail_item[: detail_item.rfind("-")]
            added.append(
                (
                    lst,
                    id_,
                    [self._id_in(detail_doc, it) for it in detail_doc.list_items(detail_list)],
                )
            )
        # Each list takes its new elements in one reorder: an element goes
        # after its nearest preceding neighbour (in the Phase 3 order) the
        # Blueprint holds, or first.
        by_list: dict[str, list[tuple[str, list[str]]]] = {}
        for lst, id_, order in added:
            by_list.setdefault(lst, []).append((id_, order))
        orders: dict[str, list[str]] = {}
        for lst, entries in by_list.items():
            new_ids = {a[0] for a in entries}
            items = doc.list_items(lst)
            order_now = [i for i in items if self._id_of(i) not in new_ids]
            for a_id, a_order in entries:
                item = next(i for i in items if self._id_of(i) == a_id)
                before = a_order[: a_order.index(a_id)] if a_id in a_order else a_order[:-1]
                at = 0
                for j in range(len(before) - 1, -1, -1):
                    k = next(
                        (n for n, x in enumerate(order_now) if self._id_of(x) == before[j]), -1
                    )
                    if k >= 0:
                        at = k + 1
                        break
                order_now.insert(at, item)
            orders[lst] = order_now
        # The lists numbered positionally; each change is reported at the
        # place it took.
        self.rename_changes(spec_renumber_lists(self.set.model, doc, orders))

    def rename_changes(self, renamed: dict[str, str]) -> None:
        """:attr:`changes` carried through *renamed* (old item path → new)."""
        if len(renamed) == 0:
            return
        for i, c in enumerate(self.changes):
            path = spec_renamed_path(renamed, c.path)
            if path == c.path:
                continue
            self.changes[i] = SpecBackfillChange(
                pair=c.pair,
                kind=c.kind,
                path=path,
                field=c.field,
                old_value=c.old_value,
                new_value=c.new_value,
            )

    def revision_entry(self, author: Optional[str], date: str) -> None:
        """One entry in the Blueprint's revision history naming the pairs: the
        history entry of the run, its summary naming the backfill. Its author
        is *author* when the caller names one, else the newest entry's: the
        document's author stays the document's (the header's is derived from
        the history)."""
        doc = self.doc
        refl = self.refl
        root = self.set.blueprint_root
        lst: Optional[str] = None
        for p in spec_section_positions(refl, root):
            if not p.is_member or p.member is None or p.member.kind != SpecFieldKind.LIST:
                continue
            if "-*" in p.path:
                continue
            el = refl.class_named(p.member.element_type)
            if el is None or el.section_id != "RVENT":
                continue
            lst = p.path
            break
        if lst is None:
            return
        items = doc.list_items(lst)
        last = "" if len(items) == 0 else (doc.form_field(f"{items[-1]}/content", "version") or "")
        version = _Backfill._bump(last)
        last_author = (
            ""
            if len(items) == 0
            else (doc.form_field(f"{items[-1]}/content", "author") or "").strip()
        )
        item = doc.add_list_item(lst)
        names = list(
            dict.fromkeys(p.section_id for p in self.set.pairs if p.section_id in self._pairs)
        )
        summary = (
            f"Backfilled from {', '.join(n for n in self.set.names if n != self.name)}: "
            + ", ".join(names)
        )
        for f, v in (("version", version), ("date", date), ("author", author if author is not None else last_author), ("summary", summary)):
            doc.set_form_field(f"{item}/content", f, v)
        self.changes.append(
            SpecBackfillChange(pair="", kind="revision", path=item, new_value=version)
        )

    @staticmethod
    def _bump(v: str) -> str:
        """The version after *v*: its last number raised by one (``1.2`` →
        ``1.3``), ``1`` when it holds none."""
        m = _LAST_NUMBER.search(v)
        if m is None:
            return "1" if v == "" else f"{v}.1"
        n = int(m.group(1)) + 1
        return f"{v[: m.start()]}{n}{v[m.end():]}"


__all__ = [
    "SpecBackfillError",
    "SpecBackfillChange",
    "SpecBackfillLeft",
    "SpecBackfillResult",
    "backfill",
]
