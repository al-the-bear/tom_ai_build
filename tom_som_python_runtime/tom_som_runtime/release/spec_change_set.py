"""The change set of a release written: change items added, taken, removed,
dropped and moved in its ``PRM`` (``tom_specs_release_cycles.md`` §RCY-MOD,
the planning of a release). A port of
``tom_som_dart_runtime/lib/src/release/spec_change_set.dart`` (by way of the
TypeScript runtime's ``release/spec_change_set.ts``).

:func:`apply_change_set_ops` is the ``PRM`` half of a change item: the
extension's planning tool writes the todo half (``change_item`` on the todo).
It is planning state, not a specification change: no change marks and no
heading change ids are written.
"""

from __future__ import annotations

import re
from typing import Any, Optional, Sequence

from ..spec_document import SpecDocument
from ..spec_document_set import SpecDocumentSet, SpecDocumentSetError
from .spec_change_items import K_RELEASE_VERSION_PATTERN
from .spec_release import SpecRelease, split_release_list
from .spec_release_checks import (
    K_CHANGE_CATEGORIES,
    K_CHANGED_ITEM_STATUSES,
    K_FEATURE_REGISTRY,
    K_REQUIREMENT_REGISTRIES,
    K_STAGE_REGISTRY,
    dependency_change_available,
    release_category_condition,
    release_registry_ids,
)


class SpecChangeSetRefusalCode:
    """Why an operation of :func:`apply_change_set_ops` is refused."""

    #: The operation does not read: an unknown ``op``, a missing or
    #: malformed field, a ``drop`` or ``move`` without a reason.
    INVALID_OP = "invalidOp"
    #: The release is ``released`` or ``withdrawn``.
    RELEASE_CLOSED = "releaseClosed"
    #: The release is the initial development, which has no change set.
    INITIAL_DEVELOPMENT = "initialDevelopment"
    #: The release's kind does not take the category.
    KIND_REFUSES_CATEGORY = "kindRefusesCategory"
    #: A category C item links a feature a dependency change of the ``PRM``
    #: needs while that change is still unavailable for the release.
    FEATURE_BLOCKED = "featureBlocked"
    #: The todo is named by an item of the change set already.
    TODO_IN_SET = "todoInSet"
    #: The item's status does not allow the operation.
    WRONG_STATUS = "wrongStatus"
    #: No item of the change set has the id.
    UNKNOWN_ITEM = "unknownItem"
    #: A link is no feature, requirement or stage; with the Blueprint, one no
    #: entry declares.
    UNKNOWN_LINK = "unknownLink"

    VALUES = (
        "invalidOp",
        "releaseClosed",
        "initialDevelopment",
        "kindRefusesCategory",
        "featureBlocked",
        "todoInSet",
        "wrongStatus",
        "unknownItem",
        "unknownLink",
    )


class SpecChangeSetError(Exception):
    """A whole call refused: the document holds no release
    (``prmInvalid``)."""

    #: The code of the refusal, always ``prmInvalid``.
    code = "prmInvalid"

    def __init__(self, message: str) -> None:
        super().__init__(message)
        self.message = message

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"code": self.code, "message": self.message}

    def __str__(self) -> str:
        return f"prmInvalid: {self.message}"


#: The categories as the operations write them, A to F, and the model's names
#: they stand for.
K_CHANGE_CATEGORY_LETTERS: dict[str, str] = {
    "A": "aRequest",
    "B": "bInternal",
    "C": "cFeature",
    "D": "dFix",
    "E": "eCoreIdea",
    "F": "fDefect",
}

#: The sources a change item comes from (``ChangeSource``).
K_CHANGE_SOURCES: tuple[str, ...] = ("request", "issue", "feature", "stage", "team")

#: The link prefixes and the form field each goes to.
K_CHANGE_LINK_FIELDS: dict[str, str] = {
    "FPE-": "features",
    "FRE-": "requirements",
    "TERQ-": "requirements",
    "SECRQ-": "requirements",
    "ORRQ-": "requirements",
    "STAGE-": "stages",
}

#: The statuses an item may be ``remove``d in.
K_REMOVABLE_ITEM_STATUSES: tuple[str, ...] = ("proposed", "taken")


def _js(v: Any) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    return str(v)


class SpecChangeSetOp:
    """One operation on a change set, as read from its JSON or YAML form
    (``{op: add, todo: …}``): ``add``, ``take``, ``remove``, ``drop`` or
    ``move``, with the fields the operation reads."""

    def __init__(
        self,
        op: str,
        *,
        item: Optional[str] = None,
        todo: Optional[str] = None,
        category: Optional[str] = None,
        title: Optional[str] = None,
        source: Optional[str] = None,
        links: Optional[Sequence[str]] = None,
        status: Optional[str] = None,
        reason: Optional[str] = None,
        to: Optional[str] = None,
    ) -> None:
        self.op = op
        self.item = item
        self.todo = todo
        self.category = category
        self.title = title
        self.source = source
        self.links = list(links or [])
        self.status = status
        self.reason = reason
        self.to = to

    @staticmethod
    def from_json(json: dict[str, Any]) -> "SpecChangeSetOp":
        """*json* read as an operation. Values are taken as written; what
        does not fit is refused when the operation is applied
        (``invalidOp``)."""

        def s(k: str) -> Optional[str]:
            v = json.get(k)
            return None if v is None else _js(v)

        links = json.get("links")
        return SpecChangeSetOp(
            s("op") or "",
            item=s("item"),
            todo=s("todo"),
            category=s("category"),
            title=s("title"),
            source=s("source"),
            links=(
                [_js(x) for x in links]
                if isinstance(links, list)
                else split_release_list(None if links is None else _js(links))
            ),
            status=s("status"),
            reason=s("reason"),
            to=s("to"),
        )

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        out: dict[str, Any] = {"op": self.op}
        for key in ("item", "todo", "category", "title", "source"):
            if getattr(self, key) is not None:
                out[key] = getattr(self, key)
        if self.links:
            out["links"] = self.links
        for key in ("status", "reason", "to"):
            if getattr(self, key) is not None:
                out[key] = getattr(self, key)
        return out


class SpecChangeSetOpResult:
    """What one operation did, or why it was refused."""

    def __init__(
        self,
        *,
        index: int,
        op: str,
        item: Optional[str] = None,
        status: Optional[str] = None,
        confirm: Optional[list[str]] = None,
        refused: Optional[str] = None,
        message: Optional[str] = None,
    ) -> None:
        self.index = index
        self.op = op
        self.item = item
        #: The item's status after the operation; ``None`` when refused.
        self.status = status
        #: What the planning review confirms: ``fixSized``, ``urgent``.
        self.confirm = confirm or []
        self.refused = refused
        self.message = message

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "index": self.index,
            "op": self.op,
            "item": self.item,
            "status": self.status,
            "confirm": self.confirm,
            "refused": None if self.refused is None else {"code": self.refused, "message": self.message},
        }


class SpecChangeSetResult:
    """What :func:`apply_change_set_ops` answers."""

    def __init__(
        self,
        *,
        ops: list[SpecChangeSetOpResult],
        prm: Optional[SpecDocument],
        feature_check: str,
    ) -> None:
        #: Every operation's result, in order.
        self.ops = ops
        #: The new ``PRM`` when every operation was applied; ``None`` when one
        #: was refused (nothing is written then).
        self.prm = prm
        #: ``run`` with a Blueprint, else ``notRun``.
        self.feature_check = feature_check

    @property
    def applied(self) -> bool:
        """Whether every operation was applied."""
        return self.prm is not None

    @property
    def refusals(self) -> list[SpecChangeSetOpResult]:
        """The refused operations."""
        return [o for o in self.ops if o.refused is not None]

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "applied": self.applied,
            "featureCheck": self.feature_check,
            "ops": [o.to_json() for o in self.ops],
        }


class _Refuse(Exception):
    def __init__(self, code: str, message: str, item: Optional[str] = None) -> None:
        super().__init__(message)
        self.code = code
        self.message = message
        self.item = item


def apply_change_set_ops(
    model: Any,
    prm: SpecDocument,
    ops: Sequence[SpecChangeSetOp],
    *,
    blueprint: Optional[SpecDocument] = None,
) -> SpecChangeSetResult:
    """Applies *ops* to the change set of the release document *prm*, in
    order and all or nothing: every operation is checked against the change
    set as the operations before it left it; when one is refused, the others
    are still checked and no document is answered. *prm* itself is never
    changed. With *blueprint*, links are resolved against its registries and
    a C item's features against the ``PRM``'s dependency changes
    (``featureBlocked``). Raises a :class:`SpecChangeSetError` when *prm*
    holds no release."""
    work = SpecDocument()
    work.load_json(prm.to_json())

    def read() -> SpecRelease:
        try:
            docs: list[tuple[str, SpecDocument]] = [("prm.tomspecs.yaml", work)]
            if blueprint is not None:
                docs.append(("sbp.tomspecs.yaml", blueprint))
            r = SpecRelease.read(SpecDocumentSet(model, docs))
        except SpecDocumentSetError as e:
            raise SpecChangeSetError(f"the documents do not form a set: {e}") from e
        if r is None:
            raise SpecChangeSetError("the release document holds no release (PRM)")
        return r

    declared: dict[str, set[str]] = {} if blueprint is None else release_registry_ids(model, [blueprint])
    registries: dict[str, tuple[str, ...]] = {
        "features": K_FEATURE_REGISTRY,
        "requirements": K_REQUIREMENT_REGISTRIES,
        "stages": K_STAGE_REGISTRY,
    }

    # A document without a release is refused whole, operations or not.
    read()
    results: list[SpecChangeSetOpResult] = []
    refused = False
    for index, o in enumerate(ops):
        try:
            release = read()
            rel = release.release
            if rel.status in ("released", "withdrawn"):
                raise _Refuse(
                    SpecChangeSetRefusalCode.RELEASE_CLOSED,
                    f"the release {'' if rel.version is None else rel.version} is {rel.status}: its change set is closed",
                )
            if rel.kind == "initial":
                raise _Refuse(
                    SpecChangeSetRefusalCode.INITIAL_DEVELOPMENT,
                    "the initial development has no change set",
                )

            def item() -> Any:
                id_ = o.item
                if not id_:
                    raise _Refuse(SpecChangeSetRefusalCode.INVALID_OP, f"{o.op} names no item")
                for i in release.change_items:
                    if i.id == id_:
                        return i
                raise _Refuse(
                    SpecChangeSetRefusalCode.UNKNOWN_ITEM, f"no item of the change set is {id_}", id_
                )

            if o.op == "add":
                results.append(_add(o, index, release, work, declared, registries, blueprint is not None))
            elif o.op == "take":
                i = item()
                if i.status != "proposed":
                    raise _Refuse(
                        SpecChangeSetRefusalCode.WRONG_STATUS,
                        f"{i.id} is {_status_text(i.status)}; only a proposed item is taken",
                        i.id,
                    )
                work.set_form_field(i.form_path, "status", "taken")
                results.append(
                    SpecChangeSetOpResult(
                        index=index,
                        op=o.op,
                        item=i.id,
                        status="taken",
                        confirm=_confirm(rel.kind, i.category),
                    )
                )
            elif o.op == "remove":
                i = item()
                if i.status not in K_REMOVABLE_ITEM_STATUSES:
                    raise _Refuse(
                        SpecChangeSetRefusalCode.WRONG_STATUS,
                        f"{i.id} is {_status_text(i.status)}; only a proposed "
                        "or taken item is removed (drop or move it instead)",
                        i.id,
                    )
                work.remove_list_item(i.path)
                results.append(SpecChangeSetOpResult(index=index, op=o.op, item=i.id, status="removed"))
            elif o.op in ("drop", "move"):
                i = item()
                reason = (o.reason or "").strip()
                if not reason:
                    raise _Refuse(
                        SpecChangeSetRefusalCode.INVALID_OP, f"{o.op} of {i.id} gives no reason", i.id
                    )
                to = (o.to or "").strip()
                if o.op == "move" and K_RELEASE_VERSION_PATTERN.match(to) is None:
                    shown = "none" if to == "" else f'"{to}"'
                    raise _Refuse(
                        SpecChangeSetRefusalCode.INVALID_OP,
                        f"move of {i.id} names no release version to move to ({shown})",
                        i.id,
                    )
                if i.status not in K_CHANGED_ITEM_STATUSES:
                    removable = i.status in K_REMOVABLE_ITEM_STATUSES
                    raise _Refuse(
                        SpecChangeSetRefusalCode.WRONG_STATUS,
                        f"{i.id} is {_status_text(i.status)}; only an item "
                        f"from specified on is {'dropped' if o.op == 'drop' else 'moved'}"
                        f"{' (remove it instead)' if removable else ''}",
                        i.id,
                    )
                status = "dropped" if o.op == "drop" else "moved"
                work.set_form_field(i.form_path, "status", status)
                work.set_form_field(
                    i.form_path, "statusReason", f"to {to}: {reason}" if o.op == "move" else reason
                )
                results.append(SpecChangeSetOpResult(index=index, op=o.op, item=i.id, status=status))
            else:
                raise _Refuse(
                    SpecChangeSetRefusalCode.INVALID_OP,
                    f'"{o.op}" is no operation (add, take, remove, drop, move)',
                    o.item,
                )
        except _Refuse as e:
            refused = True
            results.append(
                SpecChangeSetOpResult(
                    index=index,
                    op=o.op,
                    item=e.item if e.item is not None else o.item,
                    refused=e.code,
                    message=e.message,
                )
            )
    return SpecChangeSetResult(
        ops=list(results),
        prm=None if refused else work,
        feature_check="notRun" if blueprint is None else "run",
    )


def _status_text(status: Optional[str]) -> str:
    return "without a status" if status is None else status


def _confirm(kind: Optional[str], category: Optional[str]) -> list[str]:
    """What the planning review confirms for an item of *category* in a
    release of *kind*."""
    out: list[str] = []
    if kind == "patch" and category == "aRequest":
        out.append("fixSized")
    if kind == "emergency":
        out.append("urgent")
    return out


_TODO_REF = re.compile(r"[^/\s]+/[^/\s]+")
_ITEM_NUMBER = re.compile(r"CHI-ITEM-([1-9][0-9]*)")


def _add(
    o: SpecChangeSetOp,
    index: int,
    release: SpecRelease,
    work: SpecDocument,
    declared: dict[str, set[str]],
    registries: dict[str, tuple[str, ...]],
    check_features: bool,
) -> SpecChangeSetOpResult:
    todo = (o.todo or "").strip()
    if _TODO_REF.fullmatch(todo) is None:
        shown = "none" if todo == "" else f'"{todo}"'
        raise _Refuse(
            SpecChangeSetRefusalCode.INVALID_OP, f"add names no todo as <quest>/<id> ({shown})"
        )
    title = (o.title or "").strip()
    if title == "" or "\n" in title:
        raise _Refuse(SpecChangeSetRefusalCode.INVALID_OP, f"add of {todo} gives no title on one line")
    written = (o.category or "").strip()
    category = K_CHANGE_CATEGORY_LETTERS.get(written)
    if category is None and written in K_CHANGE_CATEGORIES:
        category = written
    if category is None:
        shown = "none" if written == "" else f'"{written}"'
        raise _Refuse(
            SpecChangeSetRefusalCode.INVALID_OP, f"add of {todo} gives no category A to F ({shown})"
        )
    source = None if o.source is None else o.source.strip()
    if source is not None and source not in K_CHANGE_SOURCES:
        raise _Refuse(
            SpecChangeSetRefusalCode.INVALID_OP,
            f'the source "{source}" is none of {", ".join(K_CHANGE_SOURCES)}',
        )
    status = "proposed" if o.status is None else o.status.strip()
    if status not in ("proposed", "taken"):
        raise _Refuse(
            SpecChangeSetRefusalCode.INVALID_OP, f'an item is added proposed or taken, not "{status}"'
        )

    kind = "" if release.release.kind is None else release.release.kind
    if release_category_condition(kind, category) is None:
        raise _Refuse(
            SpecChangeSetRefusalCode.KIND_REFUSES_CATEGORY,
            f"{'an' if kind == 'emergency' else 'a'} {kind} release takes no {category} item",
        )
    for i in release.change_items:
        if i.todo == todo:
            raise _Refuse(
                SpecChangeSetRefusalCode.TODO_IN_SET,
                f"the todo {todo} is {i.id} of the change set already",
                i.id,
            )

    by_field: dict[str, list[str]] = {"features": [], "requirements": [], "stages": []}
    for raw in o.links:
        link = raw.strip()
        field = next((f for p, f in K_CHANGE_LINK_FIELDS.items() if link.startswith(p)), None)
        if field is None:
            raise _Refuse(
                SpecChangeSetRefusalCode.UNKNOWN_LINK,
                f'the link "{link}" is no feature (FPE-), requirement (FRE-, TERQ-, '
                "SECRQ-, ORRQ-) or stage (STAGE-)",
            )
        groups = registries[field]
        if check_features and not any(link in declared.get(g, set()) for g in groups):
            raise _Refuse(
                SpecChangeSetRefusalCode.UNKNOWN_LINK,
                f"the link {link} is declared by no entry of {', '.join(groups)} in the Blueprint",
            )
        lst = by_field[field]
        if link not in lst:
            lst.append(link)
    if check_features and category == "cFeature":
        planned = release.release.planned_release
        for f in by_field["features"]:
            for d in release.dependency_changes:
                if f not in d.needed_by_features:
                    continue
                if dependency_change_available(d, planned):
                    continue
                raise _Refuse(
                    SpecChangeSetRefusalCode.FEATURE_BLOCKED,
                    f"feature {f} needs {d.id}, which is still unavailable for this release",
                )

    highest = 0
    for i in release.change_items:
        m = _ITEM_NUMBER.fullmatch(i.id or "")
        if m is not None:
            highest = max(highest, int(m.group(1)))
    id_ = f"CHI-ITEM-{highest + 1}"
    path = work.add_list_item(release.change_set_path, id_)
    form = f"{path}/content"
    work.set_headline(path, title)
    work.set_form_field(form, "category", category)
    work.set_form_field(form, "todo", todo)
    if source is not None:
        work.set_form_field(form, "source", source)
    for key, value in by_field.items():
        if value:
            work.set_form_field(form, key, ", ".join(value))
    work.set_form_field(form, "status", status)
    return SpecChangeSetOpResult(
        index=index, op=o.op, item=id_, status=status, confirm=_confirm(kind, category)
    )
