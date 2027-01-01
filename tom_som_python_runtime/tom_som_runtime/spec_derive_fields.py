"""``derive_fields``: the derived places of one document, written
(`tom_specs_model_rules.md` §9.7). A port of
`tom_som_dart_runtime/lib/src/spec_derive_fields.dart`.
"""

from __future__ import annotations

from dataclasses import dataclass, field as _dc_field, replace
from typing import Any, Iterable, Optional

from .spec_document import SpecDocument
from .spec_links_validator import SpecLinkFix, SpecLinkValidator
from .spec_list_order import spec_item_id, spec_renamed_path, spec_renumber_lists
from .spec_model import SpecModel
from .spec_reflection import SpecReflection
from .spec_section_id import generate_list_item_section_id
from .spec_review_annotations import (
    K_SPEC_HEADLINE_FIELD,
    SpecReviewAnnotations,
    apply_inline_marks_text,
    mark_change_text,
)
from .spec_validator import (
    SpecValidationCode,
    SpecValidationError,
    spec_derived_numbers,
)


@dataclass(frozen=True)
class SpecDeriveChange:
    """One place :func:`derive_fields` wrote."""

    #: The step that wrote it: 1 (link ends and rows), 2 (derived values,
    #: repeats, ``@SameAs`` copies), 3 (counts, products, ranks).
    step: int
    #: ``value`` (a value written), ``rowAdded``, ``rowRemoved``.
    kind: str
    #: The value's path, or the row's.
    path: str
    #: The form field (:data:`K_SPEC_HEADLINE_FIELD` for a headline), or
    #: ``None``.
    field: Optional[str] = None
    #: The value before (for a row, empty).
    old_value: str = ""
    #: The value after (for a row, empty).
    new_value: str = ""

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        out: dict[str, Any] = {"step": self.step, "kind": self.kind, "path": self.path}
        if self.field is not None:
            out["field"] = self.field
        out["old"] = self.old_value
        out["new"] = self.new_value
        return out


@dataclass(frozen=True)
class SpecDeriveResult:
    """What :func:`derive_fields` did."""

    #: The document written: the one given, or its copy on a dry run.
    document: SpecDocument
    #: Every place written, in the order written.
    changes: list[SpecDeriveChange]
    #: What it could not write, with the code: ``unmarkable`` (a change it
    #: cannot mark exactly in a document under review, left as it was),
    #: ``derivedLookupMiss`` (a lookup without exactly one row).
    unresolved: list[SpecValidationError]
    #: The list items it renumbered, old path → new: the document ends with
    #: every list numbered ``<list>-1 … <list>-n`` (as its YAML reads back),
    #: so an item that moved up after a removal, or a row it added, has a new
    #: path. :attr:`changes` and :attr:`unresolved` name the new paths
    #: already; a caller holding paths of its own carries them through this
    #: map. Not part of :meth:`to_json`.
    renamed: dict[str, str] = _dc_field(default_factory=dict)

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form (the document as its stores)."""
        return {
            "changes": [c.to_json() for c in self.changes],
            "unresolved": [
                {"path": e.path, "code": e.code.value, "message": e.message}
                for e in self.unresolved
            ],
            "document": self.document.to_json(),
        }


def derive_fields(
    model: SpecModel,
    doc: SpecDocument,
    marked: bool = True,
    author: Optional[str] = None,
    at: Optional[str] = None,
    dry_run: bool = False,
    propose_unbacked_rows: bool = True,
    baseline: Optional[SpecDocument] = None,
    scope: Optional[Iterable[str]] = None,
    read_proposed: Optional[bool] = None,
    changes: Any = None,
) -> SpecDeriveResult:
    """Recomputes the derived places of *doc* (`tom_specs_model_rules.md`
    §9.7) in three steps, each reading the result of the one before:

    1. the missing ``inverseOf`` ends inside the document, the missing
       ``@ExtractsLinks`` rows in ``generate`` mode, and the stale generated
       rows removed (a link row left with no value at all goes too);
    2. ``@DerivedFrom`` values and lists, ``@SummaryOf`` ``repeats``, and every
       ``@SameAs`` copy from its holder;
    3. ``countOf``, ``productOf`` and ``rankOf``.

    Then each ``@SameAs`` copy's lists take their holder's order, and the
    document's lists are numbered ``<list>-1 … <list>-n``, so the result is
    the document its YAML reads back as (SOM §12); the paths it reports are
    the new ones, and :attr:`SpecDeriveResult.renamed` maps the old.

    *marked* (default true; a document under review) writes every change as
    inline marks (SOM §11.9.3) attributed to *author* at *at*, and reads
    values as proposed (pending marks accepted). Without it values are written
    plain. A change it cannot mark exactly is left as it was and listed as
    ``unmarkable``. It never writes another document. A second run right
    after the first writes nothing. *dry_run* works on a copy.
    *propose_unbacked_rows* (default true): a stored reference list naming ids
    no source row gives keeps its value and gets the missing rows proposed;
    without it no row is proposed, the value is left as it is and the ids are
    listed in :attr:`SpecDeriveResult.unresolved` (``derivedValueUnbacked``) —
    except an id a row of *baseline* gave: the caller removed that row, and
    the value follows the rows (as after ``backfill`` has levelled them from
    the document that holds them).

    *scope* (paths): only places at or below one of them are written, the
    derived numbers included; a derivation outside stays as it is.

    *read_proposed* (default *marked*): values holding pending review marks
    are read with the marks accepted, as proposed, else with them rejected.

    *changes* (a ``SpecChangeContext``, a release in work, SOM §11.9.3
    *Release change marks*): the derivation runs plain on the release's view
    of the document (``SpecChangeWriter.release_view``), reading the review
    marks still pending as proposed, and every change is written as release
    change marks of the context's items (``SpecChangeWriter.adopt``);
    *marked*, *author* and *at* then do not apply to the marks (*at* still
    dates generated ids). A place that follows the revision history — derived
    by a lookup with ``newest`` — is written plain instead."""
    target = doc
    if dry_run:
        target = SpecDocument()
        target.load_json(doc.to_json())
    if changes is not None:
        from .release.spec_change_marks import SpecChangeWriter

        writer = SpecChangeWriter(target, changes, model=model)
        before = SpecChangeWriter.release_view(target, model=model)
        view = SpecDocument()
        view.load_json(before.to_json())
        r = derive_fields(
            model,
            view,
            marked=False,
            read_proposed=True,
            at=at,
            propose_unbacked_rows=propose_unbacked_rows,
            baseline=baseline,
            scope=scope,
        )
        # A place that follows the revision history is written plain: the
        # revision entry it follows is the change of record.
        history = SpecLinkValidator(model, view, read_proposed=True).run().history_places
        for c in r.changes:
            if c.field is None or f"{c.path}#{c.field}" not in history:
                continue
            value = view.form_field(c.path, c.field) or ""
            target.set_form_field(c.path, c.field, value)
            before.set_form_field(c.path, c.field, value)
        if r.changes or r.renamed:
            writer.adopt(view, view=before, renamed=r.renamed)
        return SpecDeriveResult(
            document=target, changes=r.changes, unresolved=r.unresolved, renamed=r.renamed
        )
    d = _Deriver(model, target, marked, author, at)
    d.read_proposed = marked if read_proposed is None else read_proposed
    d.propose_unbacked_rows = propose_unbacked_rows
    d.scope = None if scope is None else list(scope)
    if baseline is not None and not propose_unbacked_rows:
        d.baseline_values = (
            SpecLinkValidator(model, baseline, read_proposed=d.read_proposed)
            .run()
            .derived_values
        )
    d.run()
    renamed = d.renumber()
    changes = d.changes
    unresolved = d.unresolved
    if len(renamed) > 0:
        changes = [replace(c, path=spec_renamed_path(renamed, c.path)) for c in changes]
        unresolved = [
            SpecValidationError(
                path=spec_renamed_path(renamed, e.path), code=e.code, message=e.message
            )
            for e in unresolved
        ]
    return SpecDeriveResult(
        document=target, changes=changes, unresolved=unresolved, renamed=renamed
    )


class _Deriver:
    def __init__(
        self,
        model: SpecModel,
        doc: SpecDocument,
        marked: bool,
        author: Optional[str],
        at: Optional[str],
    ) -> None:
        self.model = model
        self.doc = doc
        self.marked = marked
        #: Whether values holding pending marks are read as proposed.
        self.read_proposed = marked
        self.author = author
        self.at = at
        self.changes: list[SpecDeriveChange] = []
        self.unresolved: list[SpecValidationError] = []
        self._unresolved_keys: set[str] = set()
        #: See :func:`derive_fields`' *propose_unbacked_rows*.
        self.propose_unbacked_rows = True
        #: The derived values of :func:`derive_fields`' *baseline*, by
        #: ``<path>#<field>``.
        self.baseline_values: Optional[dict[str, str]] = None
        #: See :func:`derive_fields`' *scope*; ``None``: everywhere.
        self.scope: Optional[list[str]] = None
        fixed = at
        self.api = SpecReviewAnnotations(
            doc, clock=None if fixed is None else (lambda: fixed)
        )

    def _in_scope(self, path: str) -> bool:
        return self.scope is None or any(
            path == s or path.startswith(f"{s}/") for s in self.scope
        )

    def _check(self) -> SpecLinkValidator:
        return SpecLinkValidator(
            self.model,
            self.doc,
            read_proposed=self.read_proposed,
            propose_unbacked_rows=self.propose_unbacked_rows,
            baseline_values=self.baseline_values,
        ).run()

    def run(self) -> None:
        # Step 1: link ends and rows. Removals first, so a row removed and a
        # row added for the same id do not cancel out.
        v = self._check()
        step1 = [f for f in v.fixes if f.step == 1]
        for f in step1:
            if f.kind == "removeRow":
                if not self._in_scope(f.path):
                    continue
                self._remove_row(1, f.path, f.empty)
        for f in step1:
            if f.kind != "removeRow":
                self._apply(f, v)
        # A row step 1 added may need rows of its own — the other end of a
        # symmetric row proposed for an unbacked derived id: the additions
        # again until nothing moves. Removals are not repeated: a row whose
        # values are proposed for deletion reads as empty and must stay for the
        # review.
        for _ in range(4):
            before = len(self.changes)
            v = self._check()
            for f in [f for f in v.fixes if f.step == 1 and f.kind != "removeRow"]:
                self._apply(f, v)
            if len(self.changes) == before:
                break

        # Step 2: derived values and lists, then (reading them) the repeats
        # and the copies; again until nothing moves, which DERIVE-ACYCLIC
        # bounds.
        for _ in range(4):
            v = self._check()
            before = len(self.changes)
            for f in [f for f in v.fixes if f.step == 2 and f.kind != "copy"]:
                self._apply(f, v)
            v = self._check()
            for f in [f for f in v.fixes if f.kind == "copy"]:
                self._apply(f, v)
            if len(self.changes) == before:
                break
        for e in v.errors:
            if e.code == SpecValidationCode.DERIVED_LOOKUP_MISS or (
                not self.propose_unbacked_rows
                and e.code == SpecValidationCode.DERIVED_VALUE_UNBACKED
                and self._in_scope(e.path)
            ):
                self._add_unresolved(e)

        # Step 3: counts, products, ranks.
        for n in spec_derived_numbers(self.model, self.doc, read_proposed=self.read_proposed):
            if not self._in_scope(n.path):
                continue
            self._write(3, n.path, n.field, n.value)

    def renumber(self) -> dict[str, str]:
        """Puts each ``@SameAs`` copy's lists in its holder's order and
        numbers the document's lists positionally, when it changed anything or
        a copy's order differs; answers the item paths renamed."""
        doc = self.doc
        refl = SpecReflection(self.model)
        orders: dict[str, list[str]] = {}

        def is_item(path: str) -> bool:
            dash = path.rfind("-")
            return dash > 0 and path in doc.list_items(path[:dash])

        for copy, holder in self._check().same_as_pairs():
            # A copy's list → its holder's list, matching items by id on the
            # way.
            def holder_of(copy_list: str) -> Optional[str]:
                c = copy
                h = holder
                for seg in copy_list[len(copy) + 1:].split("/"):
                    c = f"{c}/{seg}"
                    if not is_item(c):
                        h = f"{h}/{seg}"
                        continue
                    id_ = spec_item_id(refl, doc, c)
                    lst = f"{h}/{seg[: seg.rfind('-')]}"
                    match = next(
                        (i for i in doc.list_items(lst) if spec_item_id(refl, doc, i) == id_),
                        None,
                    )
                    if match is None:
                        return None
                    h = match
                return h

            for lst in list(doc.list_paths):
                if not lst.startswith(f"{copy}/"):
                    continue
                theirs = holder_of(lst)
                if theirs is None:
                    continue
                rank: dict[str, int] = {}
                for i, item in enumerate(doc.list_items(theirs)):
                    rank[spec_item_id(refl, doc, item)] = i
                items = list(doc.list_items(lst))
                order = [
                    x
                    for _, _, x in sorted(
                        (rank.get(spec_item_id(refl, doc, it), len(rank)), n, it)
                        for n, it in enumerate(items)
                    )
                ]
                if order != items:
                    orders[lst] = order
        if len(self.changes) == 0 and len(orders) == 0:
            return {}
        return spec_renumber_lists(self.model, doc, orders)

    def _add_unresolved(self, e: SpecValidationError) -> None:
        key = f"{e.code.value} {e.path} {e.message}"
        if key not in self._unresolved_keys:
            self._unresolved_keys.add(key)
            self.unresolved.append(e)

    # --- the writes ---------------------------------------------------------

    def _get(self, path: str, field: Optional[str]) -> str:
        if field == K_SPEC_HEADLINE_FIELD:
            v = self.doc.headline(path)
        elif field is None:
            v = self.doc.content(path)
        else:
            v = self.doc.form_field(path, field)
        return v if v is not None else ""

    def _set_plain(self, path: str, field: Optional[str], value: str) -> None:
        if field == K_SPEC_HEADLINE_FIELD:
            self.doc.set_headline(path, value)
        elif field is None:
            self.doc.set_content(path, value)
        else:
            self.doc.set_form_field(path, field, value)

    def _write(self, step: int, path: str, field: Optional[str], value: str) -> None:
        """Writes *value* at *path* / *field*: plainly, or marked against the
        value there (compared from its original, so a change already proposed
        is not proposed again)."""
        current = self._get(path, field)
        if not self.marked:
            reading = (
                apply_inline_marks_text(current, accept=True)
                if self.read_proposed
                else current
            )
            if reading.strip() == value.strip():
                return
            self._set_plain(path, field, value)
        else:
            if apply_inline_marks_text(current, accept=True).strip() == value.strip():
                return
            original = apply_inline_marks_text(current, accept=False)
            if not mark_change_text(original, value).exact:
                what = "the content" if field is None else f'form field "{field}"'
                self._add_unresolved(
                    SpecValidationError(
                        path=path,
                        code=SpecValidationCode.UNMARKABLE,
                        message=f'{what} would become "{value}", a change that cannot '
                        "be marked exactly; it is left for the agent",
                    )
                )
                return
            self.api.set_marked(path, value, field=field, author=self.author, at=self.at)
        now = self._get(path, field)
        if now != current:
            self.changes.append(
                SpecDeriveChange(
                    step=step, kind="value", path=path, field=field,
                    old_value=current, new_value=now,
                )
            )

    def _add_row(
        self,
        step: int,
        lst: str,
        values: dict[str, str],
        section_id: Optional[str] = None,
    ) -> None:
        item = self.doc.add_list_item(
            lst, section_id if section_id is not None else self._new_id(lst)
        )
        self.changes.append(SpecDeriveChange(step=step, kind="rowAdded", path=item))
        for k, value in values.items():
            hash_ = k.find("#")
            rel = k if hash_ < 0 else k[:hash_]
            field = None if hash_ < 0 else k[hash_ + 1:]
            self._write(step, f"{item}/{rel}", field, value)
        self._report_required_gaps(item)

    def _report_required_gaps(self, item: str) -> None:
        """The required fields of a row it added that no source gives: listed
        in :attr:`unresolved` (``missingRequiredField``), so the agent fills
        them rather than the row failing the required-fields check
        unexplained."""
        refl = SpecReflection(self.model)
        for form in sorted(self.doc.form_paths):
            if not form.startswith(f"{item}/"):
                continue
            res = refl.resolve(form)
            field = res.field if res is not None else None
            if field is None:
                continue
            for ff in field.form_fields:
                if not ff.required:
                    continue
                if (self.doc.form_field(form, ff.name) or "").strip() != "":
                    continue
                self._add_unresolved(
                    SpecValidationError(
                        path=form,
                        code=SpecValidationCode.MISSING_REQUIRED_FIELD,
                        message=f'form field "{ff.name}" is required, but no source '
                        "gives it for the row deriveFields added: fill it",
                    )
                )

    def _new_id(self, lst: str) -> Optional[str]:
        """The id a row added to *lst* stores: the list's generated id
        (``<prefix><two-letter date><n>``, dated :attr:`at`, else today),
        which no position can mean — an anonymous item would take the
        positional id ``<prefix><position>``, which a sibling may store
        already and which a later insert moves; ``None`` for a list without a
        section-id pattern."""
        import datetime as _dt

        refl = SpecReflection(self.model)
        res = refl.resolve(lst)
        pattern = res.field.section_id_pattern if res is not None and res.field is not None else None
        if pattern is None:
            return None
        date: Optional[_dt.date] = None
        if self.at is not None and len(self.at) >= 10:
            try:
                date = _dt.date.fromisoformat(self.at[:10])
            except ValueError:
                date = None
        if date is None:
            date = _dt.date.today()
        return generate_list_item_section_id(
            pattern,
            date.month,
            date.day,
            [spec_item_id(refl, self.doc, i) for i in self.doc.list_items(lst)],
        )

    def _remove_row(self, step: int, row: str, empty: bool = False) -> None:
        if not self.marked or empty:
            if not self.doc.remove_list_item(row):
                return
            self.changes.append(SpecDeriveChange(step=step, kind="rowRemoved", path=row))
            return
        # Under review: every value of the row is proposed for deletion; once
        # accepted, the empty row goes with the next run.
        before = len(self.changes)

        def under(p: str) -> bool:
            return p == row or p.startswith(f"{row}/")

        for p in sorted(self.doc.content_paths):
            if under(p):
                self._write(step, p, None, "")
        for p in sorted(self.doc.form_paths):
            if not under(p):
                continue
            for f in sorted(self.doc.form_field_names(p)):
                self._write(step, p, f, "")
        if len(self.changes) > before:
            self.changes.insert(before, SpecDeriveChange(step=step, kind="rowRemoved", path=row))

    def _apply(self, f: SpecLinkFix, v: SpecLinkValidator) -> None:
        if not self._in_scope(f.path):
            return
        if f.kind == "set":
            self._write(f.step, f.path, f.field, f.value or "")
        elif f.kind == "append":
            ids = SpecLinkValidator.ids(v.form_value(f.path, f.field or ""))
            if f.value in ids:
                return
            self._write(f.step, f.path, f.field, ", ".join(ids + [f.value or ""]))
        elif f.kind == "addRow":
            self._add_row(f.step, f.path, f.values or {})
        elif f.kind == "removeRow":
            self._remove_row(f.step, f.path, f.empty)
        elif f.kind == "list":
            self._apply_list(f, v)
        elif f.kind == "copy":
            self._apply_copy(f.path, f.holder or "", v)

    def _apply_list(self, f: SpecLinkFix, v: SpecLinkValidator) -> None:
        """Makes the list hold one element per wanted tuple: elements matching
        no tuple removed, tuples matching no element added."""
        tuples = list(f.tuples or [])
        places = [] if len(tuples) == 0 else list(tuples[0].keys())

        def key(t: dict[str, str]) -> str:
            return " | ".join(t.get(p, "") for p in places)

        wanted = [key(t) for t in tuples]
        keep: list[str] = []
        for el in list(self.doc.list_items(f.path)):
            t = {p: v.place_value(p, el) for p in places}
            k = key(t)
            if k in wanted:
                wanted.remove(k)
                keep.append(k)
            else:
                self._remove_row(2, el)
        for t in tuples:
            k = key(t)
            if k in keep:
                keep.remove(k)
                continue
            values: dict[str, str] = {}
            probe = f"{f.path}-0"
            for p in places:
                r = v.at(p, probe)
                if r is None:
                    continue
                rel = r.path[len(probe) + 1:]
                values[rel if r.field is None else f"{rel}#{r.field}"] = t[p]
            self._add_row(2, f.path, values)

    def _apply_copy(self, copy: str, holder: str, v: SpecLinkValidator) -> None:
        """Fills the copy at *copy* from its *holder*: every value and element
        the holder has and the copy lacks. A value the copy holds already, and
        an element only the copy holds, stay as they are."""
        theirs = v.subtree(holder)
        mine = v.subtree(copy)
        doc = self.doc

        def path_in(rel: str, create: bool) -> Optional[str]:
            cur = copy
            if rel == "":
                return cur
            for seg in rel.split("/"):
                bracket = seg.find("[")
                if bracket < 0:
                    cur = f"{cur}/{seg}"
                    continue
                lst = f"{cur}/{seg[:bracket]}"
                id_ = seg[bracket + 1: len(seg) - 1]
                found = next((i for i in doc.list_items(lst) if v.item_id(i) == id_), None)
                if found is not None:
                    cur = found
                elif not create:
                    return None
                else:
                    cur = doc.add_list_item(lst, id_)
                    v.item_ids[cur] = id_
                    self.changes.append(SpecDeriveChange(step=2, kind="rowAdded", path=cur))
            return cur

        def split(key: str) -> Optional[tuple[str, Optional[str]]]:
            kind = key[0]
            body = key[2:]
            if kind == "f":
                return body[: body.find("#")], body[body.find("#") + 1:]
            if kind == "c":
                return body, None
            if kind == "h":
                return body, K_SPEC_HEADLINE_FIELD
            return None

        # The copy is filled, never overwritten: a place it holds a value at,
        # or an element only it holds, may be the newer side (the Blueprint
        # ahead of its holder); the validator reports it (`sameAsMismatch`).
        for k in sorted(theirs.keys()):
            if k.startswith("i:"):
                path_in(k[2:], True)
                continue
            if k in mine:
                continue
            s = split(k)
            if s is None:
                continue
            path = path_in(s[0], True)
            if path is None:
                continue
            self._write(2, path, s[1], theirs[k][1])


__all__ = ["SpecDeriveChange", "SpecDeriveResult", "derive_fields"]
