"""The dependency double check (``tom_specs_release_cycles.md``, the
dependency changes; ``tomspecs :spec-dep-check``): the two records of every
dependency change and every change item — the release document ``PRM`` and
the todo files — compared, read-only. A port of
``tom_som_dart_runtime/lib/src/release/spec_dep_check.dart`` (by way of the
TypeScript runtime's ``release/spec_dep_check.ts``); the conformance tier
``dep_check_cases.json`` holds the ports to one outcome.

The ``PRM`` side is a :class:`~tom_som_runtime.release.spec_release.SpecRelease`;
the todo side is a neutral snapshot, :class:`SpecDepTodo`, which the caller
reads from the todo files, so the check itself reads no file.
"""

from __future__ import annotations

import re
from typing import Any, Iterable, Mapping, Optional

from ..spec_document import SpecDocument
from ..spec_document_yaml import decode
from ..spec_meta_bridge import build_som_meta_tree
from .spec_consolidate import K_TAKEN_ITEM_STATUSES
from .spec_diff import SpecDiffRefusal, spec_diff
from .spec_release import SpecDependencyChange, SpecGeneratedTodo, SpecRelease
from .spec_release_checks import (
    K_LEFT_ITEM_STATUSES,
    dependency_change_available,
    release_registry_ids,
)
from .spec_sync_check import align_extract, extract_body_documents


class SpecDepCheckCode:
    """The code of a double-check finding."""

    DEP_NOT_FILED = "depNotFiled"
    DEP_ORPHAN_TODO = "depOrphanTodo"
    DEP_STATE_MISMATCH = "depStateMismatch"
    DEP_BODY_DRIFT = "depBodyDrift"
    DEP_ADDED_TODO = "depAddedTodo"
    DEP_NOT_AVAILABLE = "depNotAvailable"
    DEP_UNNEEDED = "depUnneeded"
    DEP_MISSING = "depMissing"
    DEP_REF_DELETED = "depRefDeleted"
    CI_NO_TODO = "ciNoTodo"
    CI_TODO_NOT_IN_SET = "ciTodoNotInSet"
    CI_STATE_MISMATCH = "ciStateMismatch"
    CI_TWO_TODOS = "ciTwoTodos"
    TODO_FILE_UNREADABLE = "todoFileUnreadable"

    #: Every code, in declaration order.
    VALUES: tuple[str, ...] = (
        DEP_NOT_FILED,
        DEP_ORPHAN_TODO,
        DEP_STATE_MISMATCH,
        DEP_BODY_DRIFT,
        DEP_ADDED_TODO,
        DEP_NOT_AVAILABLE,
        DEP_UNNEEDED,
        DEP_MISSING,
        DEP_REF_DELETED,
        CI_NO_TODO,
        CI_TODO_NOT_IN_SET,
        CI_STATE_MISMATCH,
        CI_TWO_TODOS,
        TODO_FILE_UNREADABLE,
    )


def _get(json: Any, key: str) -> Any:
    return json.get(key) if isinstance(json, Mapping) else None


def _str_or_none(v: Any) -> Optional[str]:
    return None if v is None else str(v)


class SpecDepTodoProcess:
    """The process entry of a todo as the check reads it."""

    def __init__(
        self, process: str, owner: Optional[str] = None, status: Optional[str] = None
    ) -> None:
        #: The process id.
        self.process = process
        #: The entry's owner, as written (``None``: the todo's own quest).
        self.owner = owner
        #: The process's status, as written.
        self.status = status

    @staticmethod
    def from_json(json: Mapping[str, Any]) -> "SpecDepTodoProcess":
        """Reads one ``processes`` entry as the todo file holds it."""
        return SpecDepTodoProcess(
            str(_get(json, "process")),
            _str_or_none(_get(json, "owner")),
            _str_or_none(_get(json, "status")),
        )


class SpecDepTodo:
    """One todo as the double check reads it."""

    def __init__(
        self,
        ref: str,
        *,
        status: Optional[str] = None,
        source: Optional[str] = None,
        change_item: Optional[str] = None,
        body: Optional[str] = None,
        body_type: Optional[str] = None,
        due: Optional[str] = None,
        file: Optional[str] = None,
        deleted: bool = False,
        processes: Iterable[SpecDepTodoProcess] = (),
        members: Iterable[str] = (),
        title: Optional[str] = None,
        description: Optional[str] = None,
        group_kind: Optional[str] = None,
        product: Optional[str] = None,
        blocked_by: Iterable[str] = (),
        dependencies: Iterable[str] = (),
        filed_by_todo: Optional[str] = None,
    ) -> None:
        #: ``<quest>/<id>``.
        self.ref = ref
        #: Its status, as written.
        self.status = status
        #: Its ``source`` (``tomspecs:<prm file>#DEP-<n>``), as written.
        self.source = source
        #: Its ``change_item`` (``<product>@<version>#CHI-ITEM-<n>``), as written.
        self.change_item = change_item
        #: Its ``body`` (an interface extract), as written.
        self.body = body
        #: The media type of its body, as written.
        self.body_type = body_type
        #: Its ``due`` date, as written (the provider's expected availability).
        self.due = due
        #: The todo file that holds it.
        self.file = file
        #: Whether its record is deleted.
        self.deleted = deleted
        #: Its ``processes`` entries.
        self.processes: tuple[SpecDepTodoProcess, ...] = tuple(processes)
        #: The members of a group todo (``comprised_of``), as written.
        self.members: tuple[str, ...] = tuple(members)
        #: Its title, as written (the candidates sync compares it).
        self.title = title
        #: Its description, as written (the candidates sync compares it).
        self.description = description
        #: Its group kind (``candidates``), as written.
        self.group_kind = group_kind
        #: The product it belongs to, as written.
        self.product = product
        #: The todos blocking it (``blocked_by``), as written.
        self.blocked_by: tuple[str, ...] = tuple(blocked_by)
        #: The todos it depends on inside its group (``dependencies``), as written.
        self.dependencies: tuple[str, ...] = tuple(dependencies)
        #: The todo whose work filed it (``filed_by.todo``), as written.
        self.filed_by_todo = filed_by_todo

    @property
    def quest(self) -> str:
        """The quest part of :attr:`ref`."""
        return self.ref.split("/")[0] if "/" in self.ref else ""

    @staticmethod
    def from_json(json: Mapping[str, Any]) -> "SpecDepTodo":
        """Reads the snapshot form the conformance cases use."""

        def lst(v: Any) -> list:
            return v if isinstance(v, list) else []

        filed_by = _get(json, "filed_by")
        filed_by_todo = _get(filed_by, "todo")
        return SpecDepTodo(
            str(_get(json, "ref")),
            status=_str_or_none(_get(json, "status")),
            source=_str_or_none(_get(json, "source")),
            change_item=_str_or_none(_get(json, "change_item")),
            body=_str_or_none(_get(json, "body")),
            body_type=_str_or_none(_get(json, "body_type")),
            due=_str_or_none(_get(json, "due")),
            file=_str_or_none(_get(json, "file")),
            deleted=_get(json, "deleted") is True,
            processes=[SpecDepTodoProcess.from_json(p) for p in lst(_get(json, "processes"))],
            members=[str(m) for m in lst(_get(json, "members"))],
            title=_str_or_none(_get(json, "title")),
            description=_str_or_none(_get(json, "description")),
            group_kind=_str_or_none(_get(json, "group_kind")),
            product=_str_or_none(_get(json, "product")),
            blocked_by=[str(b) for b in lst(_get(json, "blocked_by"))],
            dependencies=[str(b) for b in lst(_get(json, "dependencies"))],
            filed_by_todo=_str_or_none(filed_by_todo),
        )


class SpecDepCheckFinding:
    """One finding of the double check."""

    def __init__(
        self,
        code: str,
        detail: str,
        entry: Optional[str] = None,
        item: Optional[str] = None,
        todo: Optional[str] = None,
        side: Optional[str] = None,
    ) -> None:
        #: A :class:`SpecDepCheckCode` value.
        self.code = code
        #: What is wrong, in a sentence.
        self.detail = detail
        #: The dependency change (``DEP-<n>``) or interface it is about.
        self.entry = entry
        #: The change item (``CHI-ITEM-<n>``) it is about.
        self.item = item
        #: The todo (``<quest>/<id>``) or todo file it is about.
        self.todo = todo
        #: For a body drift: ``ours``, ``theirs``, ``both`` or ``unknown``.
        self.side = side

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form (absent parts left out)."""
        out: dict[str, Any] = {"code": self.code}
        if self.entry is not None:
            out["entry"] = self.entry
        if self.item is not None:
            out["item"] = self.item
        if self.todo is not None:
            out["todo"] = self.todo
        if self.side is not None:
            out["side"] = self.side
        out["detail"] = self.detail
        return out


class SpecDepCheckResult:
    """The result: the findings in check order."""

    def __init__(self, findings: Iterable[SpecDepCheckFinding]) -> None:
        #: The findings, in check order.
        self.findings: tuple[SpecDepCheckFinding, ...] = tuple(findings)

    @property
    def outcome(self) -> str:
        """``clean`` or ``findings``."""
        return "clean" if not self.findings else "findings"

    def to_json(self) -> dict[str, Any]:
        """``{outcome, findings}``."""
        return {"outcome": self.outcome, "findings": [f.to_json() for f in self.findings]}


#: The media type of an interface extract (SOM §12.9).
K_DEP_FRAGMENT_MEDIA_TYPE = "application/vnd.tom.tomspecs.fragment+yaml"

#: The flow statuses of a filed todo at which the interface is agreed.
K_DEP_AGREED_FLOW_STATUSES: tuple[str, ...] = ("agreed", "accepted")

#: The todo statuses of an open todo.
K_OPEN_TODO_STATUSES: tuple[str, ...] = (
    "not-started",
    "in-progress",
    "blocked",
    "decision-needed",
    "failed",
    "waiting-for-repeat",
    "group",
)

_GATE = re.compile(r"^G([0-8])(?:\.([12]))?$")
_PHASE_DIGIT = re.compile(r"[1-8]")


def phase_after_gate(gate: str) -> Optional[int]:
    """The phase number a gate is followed by: ``G<n>.1`` stays in phase
    ``n``, ``G<n>`` and ``G<n>.2`` lead to ``n + 1``; ``GS``, ``GE``, ``GR``
    lead past every phase (9). ``None`` for anything else."""
    g = gate.strip().upper()
    if g in ("GS", "GE", "GR"):
        return 9
    m = _GATE.match(g)
    if m is None:
        return None
    n = int(m.group(1))
    return n if m.group(2) == "1" else n + 1


def _phase_number(phase: Optional[str], fallback: int) -> int:
    m = None if phase is None else _PHASE_DIGIT.search(phase)
    return fallback if m is None else int(m.group(0))


def _local(c: str) -> str:
    return c.split("#")[-1] if "#" in c else c


def check_dependencies(
    release: SpecRelease,
    *,
    todos: Iterable[SpecDepTodo],
    unreadable: Iterable[str] = (),
    other_releases: Iterable[SpecRelease] = (),
    excused_entries: Iterable[str] = (),
    gate: Optional[str] = None,
    prm_file: Optional[str] = None,
    integration_at: Optional[Mapping[str, SpecDocument]] = None,
) -> SpecDepCheckResult:
    """Runs the double check of *release* against *todos*: *unreadable* the
    todo files that do not parse, *other_releases* the product's other
    releases (a todo one of them filed for the same interface is shared),
    *excused_entries* the entries whose missing todo is excused, *gate* the
    gate the check runs at (``None``: against the planned release date),
    *prm_file* the ``PRM``'s file name, *integration_at* the integration
    specification at the commits the extracts were taken at."""
    return _DepCheck(
        release,
        list(todos),
        list(other_releases),
        set(excused_entries),
        gate,
        prm_file,
        dict(integration_at or {}),
    ).run(list(unreadable))


class _DepCheck:
    def __init__(
        self,
        r: SpecRelease,
        todos: list[SpecDepTodo],
        others: list[SpecRelease],
        excused: set[str],
        gate: Optional[str],
        prm_file: Optional[str],
        integration_at: dict[str, SpecDocument],
    ) -> None:
        self.r = r
        self.by_ref: dict[str, SpecDepTodo] = {}
        for t in todos:
            had = self.by_ref.get(t.ref)
            if had is None or (had.deleted and not t.deleted):
                self.by_ref[t.ref] = t
        self.others = others
        self.excused = excused
        self.gate = gate
        self.prm_file = prm_file
        self.integration_at = integration_at
        self.out: list[SpecDepCheckFinding] = []
        self.iis: Optional[SpecDocument] = None
        self.tree: Any = None
        iis_name = r.set.name_of("IIS")
        if iis_name is not None:
            self.iis = r.set.get(iis_name)
            self.tree = build_som_meta_tree(self.model, r.set.root_of(iis_name))

    @property
    def model(self) -> Any:
        return self.r.set.model

    def add(
        self,
        code: str,
        detail: str,
        *,
        entry: Optional[str] = None,
        item: Optional[str] = None,
        todo: Optional[str] = None,
        side: Optional[str] = None,
    ) -> None:
        self.out.append(SpecDepCheckFinding(code, detail, entry, item, todo, side))

    @staticmethod
    def live(t: Optional[SpecDepTodo]) -> bool:
        return t is not None and not t.deleted

    def run(self, unreadable: list[str]) -> SpecDepCheckResult:
        for f in unreadable:
            self.add(
                SpecDepCheckCode.TODO_FILE_UNREADABLE,
                f"the todo file {f} does not parse; its todos are not checked",
                todo=f,
            )
        self.entries()
        self.orphans()
        self.added_members()
        self.missing()
        self.change_items()
        return SpecDepCheckResult(self.out)

    # --- Dependency changes -------------------------------------------------

    def entry_of_source(
        self, source: Optional[str], of: Optional[SpecRelease] = None
    ) -> Optional[str]:
        rel = self.r if of is None else of
        if source is None or not source.startswith("tomspecs:"):
            return None
        hash_ = source.rfind("#")
        if hash_ < 0:
            return None
        file = source[len("tomspecs:"):hash_]
        version = rel.release.version or ""
        name = self.prm_file if rel is self.r else None
        in_release = f"/releases/{version}/" in file or file.startswith(f"releases/{version}/")
        last = file.split("/")[-1]
        named = file.endswith(".prm.tomspecs.yaml") if name is None else last == name
        return source[hash_ + 1:] if in_release and named else None

    def entries(self) -> None:
        for d in self.r.dependency_changes:
            if d.status == "cancelled":
                continue
            resolving = [g for g in d.generated if self.live(self.by_ref.get(g.todo or ""))]
            for g in d.generated:
                t = self.by_ref.get(g.todo or "")
                if t is not None and t.deleted:
                    self.add(
                        SpecDepCheckCode.DEP_REF_DELETED,
                        f"the generated todo {g.todo} resolves to a deleted record",
                        entry=d.id,
                        todo=g.todo,
                    )
            if not resolving and d.id not in self.excused:
                filed = ", ".join(_js(g.todo) for g in d.generated)
                self.add(
                    SpecDepCheckCode.DEP_NOT_FILED,
                    "no todo was filed for the dependency change"
                    if not d.generated
                    else f"none of its generated todos ({filed}) resolves to a live record",
                    entry=d.id,
                )
            for g in resolving:
                t = self.by_ref[g.todo or ""]
                self.state(d, g, t)
                self.drift(d, t)
            # An entry a later release needs is filed now and checked like the
            # others, but neither needed by nor counted for this release's gate.
            if d.needed_by_other_release(self.r.release.version):
                continue
            self.needed(d)
            self.available(d)

    def state(self, d: SpecDependencyChange, g: SpecGeneratedTodo, t: SpecDepTodo) -> None:
        own = self.entry_of_source(t.source)
        if own != d.id and not self.shared_accepted(d, t):
            self.add(
                SpecDepCheckCode.DEP_STATE_MISMATCH,
                "the todo carries no source back to the entry"
                if t.source is None
                else f"the todo's source {t.source} names another entry, and no release of the "
                "product has that entry for the same interface",
                entry=d.id,
                todo=t.ref,
            )
        if g.status is not None and g.status != t.status:
            self.add(
                SpecDepCheckCode.DEP_STATE_MISMATCH,
                f"the entry records the status {g.status}, the todo is {_or_none(t.status)}",
                entry=d.id,
                todo=t.ref,
            )
        if g.flow is not None:
            at = g.flow.find("@")
            process = g.flow if at < 0 else g.flow[:at]
            owner = None if at < 0 else g.flow[at + 1:]
            entry: Optional[SpecDepTodoProcess] = None
            for p in t.processes:
                p_owner = t.quest if p.owner is None else p.owner
                if p.process == process and (owner is None or p_owner == owner):
                    entry = p
            if entry is None:
                self.add(
                    SpecDepCheckCode.DEP_STATE_MISMATCH,
                    f"the entry records the flow {g.flow}, the todo does not run it",
                    entry=d.id,
                    todo=t.ref,
                )
            elif g.flow_status is not None and g.flow_status != entry.status:
                self.add(
                    SpecDepCheckCode.DEP_STATE_MISMATCH,
                    f"the entry records the flow status {g.flow_status}, the todo's {g.flow} is "
                    f"{_or_none(entry.status)}",
                    entry=d.id,
                    todo=t.ref,
                )

    def shared_accepted(self, d: SpecDependencyChange, t: SpecDepTodo) -> bool:
        for o in self.others:
            id_ = self.entry_of_source(t.source, o)
            if id_ is None:
                continue
            for od in o.dependency_changes:
                if od.id == id_ and od.interface == d.interface:
                    return self.drift_of(d, t) is None
        return False

    def differs(self, a: SpecDocument, b: SpecDocument, path: str) -> bool:
        """Whether the section at *path* differs between *a* and *b*: the
        semantic diff (inline marks read accepted) restricted to *path*. Two
        documents that do not form a set differ."""
        try:
            return not spec_diff(
                self.model, from_={"integration": a}, to={"integration": b}, path=path
            ).is_empty
        except SpecDiffRefusal:
            return True

    def drift_of(self, d: SpecDependencyChange, t: SpecDepTodo) -> Optional[tuple[str, str]]:
        if self.iis is None or t.body is None or t.body_type != K_DEP_FRAGMENT_MEDIA_TYPE:
            return None
        # The interface's own fragment: the first document of the body; the
        # fragments of other documents after it hold referenced entries only.
        own = extract_body_documents(t.body)[0]
        try:
            body = decode(own, self.tree).document
            header = _header(own)
        except Exception as e:  # noqa: BLE001 - any failure to read is the finding
            return ("unknown", f"the body is no interface extract that reads: {e}")
        path = header.get("path")
        if path is None:
            path = d.interface or ""
        # A body taken before extracts kept the items ahead of a kept one holds
        # the interface's item at an earlier position: placed back by its id.
        align_extract(self.model, body, self.iis, path)
        if not self.differs(body, self.iis, path):
            return None
        commit = header.get("commit")
        at = None if commit is None else self.integration_at.get(commit)
        if at is None:
            return (
                "unknown",
                f"the body differs from {_js(d.interface)}; the section at the extract's commit "
                f"{_or_none(commit)} was not given, so the side is unknown",
            )
        ours = self.differs(at, self.iis, path)
        theirs = self.differs(at, body, path)
        side = "both" if ours and theirs else ("ours" if ours else "theirs")
        if side == "ours":
            detail = (
                f"{_js(d.interface)} changed since the extract was taken; the body is to be "
                "refreshed (sent to the provider as a proposal)"
            )
        elif side == "theirs":
            detail = "the provider edited the body: a proposal for our interface"
        else:
            detail = f"both {_js(d.interface)} and the body changed since the extract was taken"
        return (side, detail)

    def drift(self, d: SpecDependencyChange, t: SpecDepTodo) -> None:
        drift = self.drift_of(d, t)
        if drift is None:
            return
        self.add(SpecDepCheckCode.DEP_BODY_DRIFT, drift[1], entry=d.id, todo=t.ref, side=drift[0])

    def needed(self, d: SpecDependencyChange) -> None:
        def item_needs(ref: str) -> bool:
            i = self.r.item(_local(ref))
            return i is not None and i.status not in K_LEFT_ITEM_STATUSES

        features: set[str] = set()
        for i in self.r.change_items:
            if i.status not in K_LEFT_ITEM_STATUSES:
                features.update(i.features)
        bp = self.r.blueprint
        bp_ids = None if bp is None else release_registry_ids(self.model, [bp])

        def feature_needs(f: str) -> bool:
            return f in features or (bp_ids is not None and f in bp_ids.get("FPE", {}))

        def stage_needs(s: str) -> bool:
            return bp_ids is None or s in bp_ids.get("STAGE", {})

        def deferred_needs(x: str) -> bool:
            return bp_ids is None or x in bp_ids.get("DFSCP", {})

        needed = (
            any(item_needs(c) for c in d.needed_by_change_items)
            or any(feature_needs(f) for f in d.needed_by_features)
            or any(stage_needs(s) for s in d.needed_by_stages)
            or any(deferred_needs(x) for x in d.needed_by_deferred)
        )
        if not needed:
            self.add(
                SpecDepCheckCode.DEP_UNNEEDED,
                "no change item, feature, stage or deferred item needs the dependency "
                "change any more",
                entry=d.id,
            )

    @staticmethod
    def is_available(d: SpecDependencyChange) -> bool:
        return dependency_change_available(d, None)

    def is_agreed(self, d: SpecDependencyChange) -> bool:
        if self.is_available(d):
            return True
        for g in d.generated:
            t = self.by_ref.get(g.todo or "")
            if not self.live(t):
                continue
            assert t is not None
            if any(p.status in K_DEP_AGREED_FLOW_STATUSES for p in t.processes):
                return True
        return False

    @staticmethod
    def needs(takers: list[str]) -> str:
        return f"{', '.join(takers)} {'needs' if len(takers) == 1 else 'need'}"

    def available(self, d: SpecDependencyChange) -> None:
        takers = [
            i.id
            for i in self.r.change_items
            if i.status in K_TAKEN_ITEM_STATUSES
            and (
                any(_local(c) == i.id for c in d.needed_by_change_items)
                or any(f in d.needed_by_features for f in i.features)
            )
        ]
        if not takers:
            return
        g = self.gate
        if g is None:
            planned = self.r.release.planned_release
            if dependency_change_available(d, planned):
                return
            self.add(
                SpecDepCheckCode.DEP_NOT_AVAILABLE,
                f"{self.needs(takers)} it; it is neither available nor planned available by the "
                f"release ({'no planned release date' if planned is None else planned})",
                entry=d.id,
            )
            return
        nxt = phase_after_gate(g)
        if nxt is None:
            return
        by_contract = _phase_number(d.by_contract, 4)
        by_implementation = _phase_number(d.by_implementation, 7)
        if by_implementation <= nxt and not self.is_available(d):
            self.add(
                SpecDepCheckCode.DEP_NOT_AVAILABLE,
                f"{self.needs(takers)} it available before phase {by_implementation}; at {g} not "
                "every todo it filed is completed",
                entry=d.id,
            )
        elif by_contract <= nxt and not self.is_agreed(d):
            self.add(
                SpecDepCheckCode.DEP_NOT_AVAILABLE,
                f"{self.needs(takers)} it agreed before phase {by_contract}; at {g} no todo it "
                "filed is agreed or accepted",
                entry=d.id,
            )

    def orphans(self) -> None:
        ids = {d.id for d in self.r.dependency_changes}
        for t in self.by_ref.values():
            if t.deleted:
                continue
            id_ = self.entry_of_source(t.source)
            if id_ is not None and id_ not in ids:
                self.add(
                    SpecDepCheckCode.DEP_ORPHAN_TODO,
                    f"its source {t.source} names {id_}, which the PRM does not have",
                    entry=id_,
                    todo=t.ref,
                )

    def added_members(self) -> None:
        listed: set[str] = set()
        for d in self.r.dependency_changes:
            for g in d.generated:
                if g.todo is not None:
                    listed.add(g.todo)
        for d in self.r.dependency_changes:
            for g in d.generated:
                group = self.by_ref.get(g.todo or "")
                if group is None or group.deleted:
                    continue
                for m in group.members:
                    ref = m if "/" in m else f"{group.quest}/{m}"
                    if ref in listed:
                        continue
                    self.add(
                        SpecDepCheckCode.DEP_ADDED_TODO,
                        f"a member of the generated group {group.ref} that no entry lists",
                        entry=d.id,
                        todo=ref,
                    )

    def missing(self) -> None:
        doc = self.iis
        if doc is None:
            return
        providers = {p.id for p in self.r.providers}
        for item in doc.list_items("IIS/externalInterfaces/EIE-INTE-LST"):
            form = f"{item}/EIE-IDEN"
            provider = (doc.form_field(form, "provider") or "").strip()
            if provider == "":
                continue
            if (doc.form_field(form, "providerOffersAsIs") or "") == "true":
                continue
            covered = any(
                d.status != "cancelled"
                and d.interface is not None
                and (d.interface == item or d.interface.startswith(f"{item}/"))
                for d in self.r.dependency_changes
            )
            if covered:
                continue
            self.add(
                SpecDepCheckCode.DEP_MISSING,
                f"the interface uses {provider} and has no dependency change; file one, or record "
                "that the provider offers it as is"
                if provider in providers
                else f"the interface names the provider {provider}, which the PRM's providers do "
                "not have",
                entry=item,
            )

    # --- Change items -------------------------------------------------------

    def change_items(self) -> None:
        label = self.r.label
        naming: dict[str, list[SpecDepTodo]] = {}
        for t in self.by_ref.values():
            if t.deleted or t.change_item is None:
                continue
            ci = t.change_item
            hash_ = ci.find("#")
            if hash_ < 0 or ci[:hash_] != label:
                continue
            id_ = ci[hash_ + 1:]
            i = self.r.item(id_)
            if i is None or i.status in K_LEFT_ITEM_STATUSES:
                self.add(
                    SpecDepCheckCode.CI_TODO_NOT_IN_SET,
                    f"its change_item names {id_}, which the change set does not have"
                    if i is None
                    else f"its change_item names {id_}, which is {_js(i.status)}",
                    item=id_,
                    todo=t.ref,
                )
                continue
            naming.setdefault(id_, []).append(t)
        for id_, named in naming.items():
            if len(named) < 2:
                continue
            self.add(
                SpecDepCheckCode.CI_TWO_TODOS,
                f"named by {', '.join(t.ref for t in named)}",
                item=id_,
            )
        for i in self.r.change_items:
            if i.status in K_LEFT_ITEM_STATUSES:
                continue
            ref = (i.todo or "").strip()
            t = self.by_ref.get(ref)
            if ref == "" or not self.live(t):
                self.add(
                    SpecDepCheckCode.CI_NO_TODO,
                    "the item names no todo"
                    if ref == ""
                    else f"its todo {ref} does not resolve to a live record",
                    item=i.id,
                    todo=None if ref == "" else ref,
                )
                continue
            assert t is not None
            if i.status in K_TAKEN_ITEM_STATUSES and t.status == "cancelled":
                self.add(
                    SpecDepCheckCode.CI_STATE_MISMATCH,
                    f"the item is {i.status}, its todo is cancelled",
                    item=i.id,
                    todo=ref,
                )
            elif i.status == "delivered" and t.status in K_OPEN_TODO_STATUSES:
                self.add(
                    SpecDepCheckCode.CI_STATE_MISMATCH,
                    f"the item is delivered, its todo is {t.status}",
                    item=i.id,
                    todo=ref,
                )


def _js(v: Any) -> str:
    """*v* as the reference's string interpolation writes it (``None`` as
    ``null``)."""
    return "null" if v is None else str(v)


def _or_none(v: Optional[str]) -> str:
    """*v*, or ``(none)`` when absent."""
    return "(none)" if v is None else v


def _header(text: str) -> dict[str, str]:
    """The ``fragment:`` header of an extract text, its scalar keys."""
    at = text.find("\nfragment:")
    start = 0 if text.startswith("fragment:") else at + 1
    out: dict[str, str] = {}
    if at < 0 and start != 0:
        return out
    for line in text[start:].split("\n")[1:]:
        if not line.startswith("  "):
            break
        l = line.strip()
        c = l.find(":")
        if c < 0:
            continue
        v = l[c + 1:].strip()
        if v == "null":
            continue
        if len(v) >= 2 and v.startswith('"') and v.endswith('"'):
            v = v[1:-1]
        out[l[:c]] = v
    return out
