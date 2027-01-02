"""The dependency update (``tom_specs_release_cycles.md`` §RCY-DEP-UPD;
``tomspecs :spec-dep-update``): what is to be filed for the release document
``PRM``'s dependency changes, the back-sync of the todos already filed, the
double check, the planning state written into the entries, and the proposals
for a person. A port of
``tom_som_dart_runtime/lib/src/release/spec_dep_update.dart`` (by way of the
TypeScript runtime's ``release/spec_dep_update.ts``); the conformance tier
``dep_update_cases.json`` holds the ports to one outcome.

The update computes; it writes nothing but the ``PRM``'s dependency changes,
and those only through :meth:`SpecDepUpdateResult.write_to`. The todo side is
a plan (:class:`SpecDepUpdatePlan`, format ``dependency-update-plan/1.0``) the
extension applies through its todo writers, and its record of what it created
comes back through :func:`apply_dependency_update`.

Like :func:`~tom_som_runtime.release.spec_dep_check.check_dependencies` it
reads no file: the todos are a :class:`SpecDepTodo` snapshot, the interface
extracts and the provider releases' statuses are given by the caller.

The planning places and :func:`spec_planning_writes` live here; the round end
(``spec_round_end.py``) uses them to tell a planning write from a change of
the specification.
"""

from __future__ import annotations

import re
from typing import Any, Iterable, Mapping, Optional

from ..spec_document import SpecDocument
from ..spec_document_set import SpecDocumentSet
from ..spec_embedded import SpecEmbeddedContent
from ..spec_json_schema import SpecSchemaResolver
from .spec_dep_check import (
    K_DEP_FRAGMENT_MEDIA_TYPE,
    SpecDepCheckCode,
    SpecDepCheckResult,
    SpecDepTodo,
    SpecDepTodoProcess,
    check_dependencies,
)
from .spec_release import (
    SpecDependencyChange,
    SpecGeneratedTodo,
    SpecProvider,
    SpecRelease,
    split_release_list,
)
from .spec_release_checks import K_LEFT_ITEM_STATUSES
from .spec_version_compare import SpecEmbeddedChange

#: The plan's format id.
K_DEP_UPDATE_PLAN_FORMAT = "dependency-update-plan"

#: The plan's format version.
K_DEP_UPDATE_PLAN_VERSION = "1.0"

#: The ``$id`` of the plan's JSON Schema (bundled with ``tomspecs``).
K_DEP_UPDATE_PLAN_SCHEMA_ID = (
    "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/"
    "dependency-update-plan/1.0/dependency-update-plan.schema.json"
)

#: The format id of the extension's record of what it created.
K_DEP_UPDATE_APPLIED_FORMAT = "dependency-update-applied"

#: The owner's tracking flow, ``tracking@<owner quest>``, on every filed todo.
K_DEP_TRACKING_FLOW = "tracking"

#: The events every filed todo raises the dependency update on.
K_DEP_UPDATE_ON_EVENT: tuple[dict[str, str], ...] = (
    {"when": "status", "action": "dependency_update"},
    {"when": "flow", "action": "dependency_update"},
    {"when": "member_added", "action": "dependency_update"},
)

#: The media type of the release document's dependency changes (``DEPCH``).
K_DEP_CHANGES_MEDIA_TYPE = "application/vnd.tom.tomspecs.dependency-changes+yaml"

#: The places of a dependency change entry the dependency update writes on
#: its own (planning state, dependency change 1.2), as JSON Pointers into the
#: entry. A change confined to them is a planning write, never a change of the
#: specification (:func:`spec_planning_writes`).
K_DEP_PLANNING_PLACES: tuple[str, ...] = (
    "/spec/generated",
    "/spec/state",
    "/spec/plannedAvailability",
    "/spec/providerRelease",
    "/spec/providerReleaseStatus",
)


def spec_planning_writes(
    defn: Optional[SpecEmbeddedContent], changes: list[SpecEmbeddedChange]
) -> set[int]:
    """The planning writes among *changes*, the changes of an embedded value
    of the content *defn* (``diff_embedded_values``): by index, the changes of
    every entry of the dependency changes (media type
    :data:`K_DEP_CHANGES_MEDIA_TYPE`) whose changes are all at or below a
    :data:`K_DEP_PLANNING_PLACES` place — the entry's other fields unchanged.
    An entry added or removed whole, or one with any other change, contributes
    none. Empty for any other value."""
    out: set[int] = set()
    if defn is None or defn.media_type != K_DEP_CHANGES_MEDIA_TYPE:
        return out

    def at_place(pointer: str) -> bool:
        return any(pointer == p or pointer.startswith(f"{p}/") for p in K_DEP_PLANNING_PLACES)

    by_entry: dict[str, list[int]] = {}
    mixed: set[str] = set()
    for i, c in enumerate(changes):
        if c.key is None:
            continue
        by_entry.setdefault(c.key, []).append(i)
        if not at_place(c.pointer):
            mixed.add(c.key)
    for key, idx in by_entry.items():
        if key not in mixed:
            out.update(idx)
    return out


#: The entry states (``spec.state``, dependency change 1.2), in the order the
#: update derives them.
K_DEP_ENTRY_STATES: tuple[str, ...] = (
    "to-file",
    "filed",
    "accepted",
    "agreed",
    "in-work",
    "available",
    "refused",
    "withdrawn",
)

#: The entry states at which the interface is agreed: a feature needing only
#: such entries is takeable.
K_DEP_AGREED_STATES: tuple[str, ...] = ("agreed", "in-work", "available")

#: The tracking flow's status for an entry state (``tracking.flow.yaml``).
#: ``to-file`` has none: nothing is filed to track.
K_DEP_TRACKING_STATUS_OF_STATE: dict[str, str] = {
    "filed": "filed",
    "accepted": "accepted",
    "agreed": "accepted",
    "in-work": "in-work",
    "available": "delivered",
    "refused": "refused",
    "withdrawn": "withdrawn",
}

#: The flow statuses that refuse a filed todo.
K_DEP_REFUSED_FLOW_STATUSES: tuple[str, ...] = ("refused", "rejected")

#: The negotiation's end statuses whose interface is a proposal.
K_DEP_NEGOTIATION_OUTCOMES: tuple[str, ...] = ("agreed", "modified")


def dep_group_tracking_status(statuses: Iterable[str]) -> Optional[str]:
    """The tracking flow of a group shared by several entries, from the
    tracking statuses of the entries its members serve: ``withdrawn`` when
    every entry is, ``refused`` when every one left is refused, ``delivered``
    when every one left has ended, ``in-work`` while one is in work or
    delivered, ``accepted`` when one is accepted, else ``filed``; ``None`` for
    none (left alone)."""
    all_ = list(statuses)
    if not all_:
        return None
    open_ = [s for s in all_ if s != "withdrawn"]
    if not open_:
        return "withdrawn"
    if all(s == "refused" for s in open_):
        return "refused"
    if all(s in ("delivered", "refused") for s in open_):
        return "delivered"
    if any(s in ("in-work", "delivered") for s in open_):
        return "in-work"
    if "accepted" in open_:
        return "accepted"
    return "filed"


class SpecDepProposalKind:
    """The proposal kinds."""

    #: The provider edited the body (``depBodyDrift`` theirs, both or
    #: unknown): its interface is proposed for our integration specification.
    INTERFACE_CHANGED = "interfaceChanged"
    #: A negotiation ended ``agreed`` or ``modified`` with an interface that
    #: differs from ours: the agreed interface is proposed as ours.
    NEGOTIATION_OUTCOME = "negotiationOutcome"
    #: Our interface section changed since the body was filed
    #: (``depBodyDrift`` ours): the refreshed body is proposed to the provider.
    BODY_REFRESH = "bodyRefresh"
    #: The provider added a member to a filed group (``depAddedTodo``).
    MEMBER_ADDED = "memberAdded"
    #: A filed todo was deleted (``depRefDeleted``): refile it, or mark the
    #: entry refused.
    TODO_DELETED = "todoDeleted"

    #: Every kind, in declaration order.
    VALUES: tuple[str, ...] = (
        INTERFACE_CHANGED,
        NEGOTIATION_OUTCOME,
        BODY_REFRESH,
        MEMBER_ADDED,
        TODO_DELETED,
    )


class SpecDepUpdateRefusal(Exception):
    """The update refused, nothing written: the ``PRM``'s dependency changes
    do not read (``embeddedParse``, ``embeddedMissing``) or are no list
    (``embeddedSchema``), or the applied record does not fit the plan
    (``appliedInvalid``)."""

    def __init__(self, code: str, message: str) -> None:
        super().__init__(f"SpecDepUpdateRefusal({code}): {message}")
        #: The refusal's code.
        self.code = code
        #: Prose for the reader.
        self.message = message


class SpecDepUpdatePlan:
    """The plan: what the extension applies on the todo side, what the update
    derived, and what it wrote into the ``PRM``. Every list holds JSON maps in
    the shape of the schema ``dependency-update-plan/1.0``."""

    def __init__(
        self,
        *,
        release: str,
        prm: str,
        owner_quest: str,
        id_stem: str,
        create: list[dict[str, Any]],
        update: list[dict[str, Any]],
        place: list[dict[str, Any]],
        proposals: list[dict[str, Any]],
        messages: list[dict[str, Any]],
        derived: dict[str, Any],
        prm_writes: list[dict[str, Any]],
        check: SpecDepCheckResult,
    ) -> None:
        #: The release (``<product>@<version>``).
        self.release = release
        #: The ``PRM`` as a ``source`` names it.
        self.prm = prm
        #: The owner's quest.
        self.owner_quest = owner_quest
        #: The id stem of the todos it files.
        self.id_stem = id_stem
        #: Todos to create.
        self.create = create
        #: Fields to set on existing todos.
        self.update = update
        #: Reference todos to place in other quests.
        self.place = place
        #: Proposals for a person.
        self.proposals = proposals
        #: Messages to other quests' quest masters.
        self.messages = messages
        #: The takeable features and ready stages, never written.
        self.derived = derived
        #: What this run wrote into the ``PRM`` (``entry``, ``field``, ``old``,
        #: ``new``).
        self.prm_writes = prm_writes
        #: The double check after the writes.
        self.check = check

    def to_json(self) -> dict[str, Any]:
        """The plan file's JSON (``dependency-update-plan/1.0``)."""
        return {
            "format": K_DEP_UPDATE_PLAN_FORMAT,
            "formatVersion": K_DEP_UPDATE_PLAN_VERSION,
            "release": self.release,
            "prm": self.prm,
            "ownerQuest": self.owner_quest,
            "idStem": self.id_stem,
            "create": self.create,
            "update": self.update,
            "place": self.place,
            "proposals": self.proposals,
            "messages": self.messages,
            "derived": self.derived,
            "prmWrites": self.prm_writes,
            "check": self.check.to_json(),
        }


class SpecDepUpdateResult:
    """What :func:`plan_dependency_update` and :func:`apply_dependency_update`
    answer: the plan and the dependency changes as they are to be written."""

    def __init__(self, plan: SpecDepUpdatePlan, entries: list[dict[str, Any]], path: str) -> None:
        #: The plan.
        self.plan = plan
        #: The ``DEPCH`` value to write: every entry, the planning state
        #: brought in.
        self.entries = entries
        #: The path of the dependency changes' embedded member.
        self.path = path

    @property
    def changes_prm(self) -> bool:
        """Whether the run changes the ``PRM``."""
        return len(self.plan.prm_writes) > 0

    def write_to(
        self, prm: SpecDocument, model: Any, *, schemas: Optional[SpecSchemaResolver] = None
    ) -> None:
        """Writes :attr:`entries` into *prm* (the release's ``PRM``) with
        ``set_embedded``: canonical YAML, no change marks. Nothing is written
        when nothing changed."""
        if not self.changes_prm:
            return
        prm.set_embedded(self.path, self.entries, model=model, schemas=schemas)


def dep_update_id_stem(release: SpecRelease) -> str:
    """The id stem of the todos the update files for *release*: the product
    without a leading ``tom_`` and without underscores, ``dep``, and the
    version's digits (``tom_uam@1.1.0`` → ``uamdep110``)."""
    product = release.release.product if release.release.product is not None else "product"
    if product.startswith("tom_"):
        product = product[4:]
    product = re.sub(r"[^a-z0-9]", "", product)
    version = release.release.version if release.release.version is not None else ""
    digits = re.sub(r"[^0-9]", "", version)
    return f"{product}dep{digits}"


def plan_dependency_update(
    release: SpecRelease,
    *,
    todos: Iterable[SpecDepTodo],
    owner_quest: str,
    prm_source: str,
    interface_bodies: Optional[Mapping[str, str]] = None,
    provider_releases: Optional[Mapping[str, str]] = None,
    phase_dates: Optional[Mapping[str, str]] = None,
    unreadable: Iterable[str] = (),
    other_releases: Iterable[SpecRelease] = (),
    excused_entries: Iterable[str] = (),
    gate: Optional[str] = None,
    integration_at: Optional[Mapping[str, SpecDocument]] = None,
) -> SpecDepUpdateResult:
    """Plans the dependency update of *release* against *todos*
    (``tom_specs_release_cycles.md`` §RCY-DEP-BAC, §RCY-DEP-UPD).

    - *owner_quest*: the owning product's quest; every todo is created there.
    - *prm_source*: the ``PRM`` as a ``source`` names it
      (``<product-folder>/releases/<version>/<file>``); its last segment is
      the check's ``prm_file``.
    - *interface_bodies*: the current interface extract of each entry
      (``DEP-<n>`` → fragment text), the body of what is filed and the
      ``ours`` side of a proposal.
    - *provider_releases*: the status (``ReleaseStatus``) of a TomSpecs
      provider's release in its ``PRM``, by ``<product>@<version>``.
    - *phase_dates*: the date of our phases (``phase4`` → ``YYYY-MM-DD``) a
      filed todo's ``due`` is taken from; a phase without a date files no
      ``due``.
    - The check's options as ``check_dependencies`` takes them.

    Raises a :class:`SpecDepUpdateRefusal` when the dependency changes do not
    read."""
    _refuse_unreadable(release)
    u = _Update(
        release,
        list(todos),
        owner_quest,
        prm_source,
        dict(interface_bodies or {}),
        dict(provider_releases or {}),
        dict(phase_dates or {}),
    )
    entries = u.back_sync()
    u.file_todos()
    return u.finish(
        entries,
        _CheckOptions(
            list(unreadable), list(other_releases), set(excused_entries), gate, dict(integration_at or {})
        ),
    )


def apply_dependency_update(
    release: SpecRelease,
    applied: Mapping[str, Any],
    *,
    todos: Iterable[SpecDepTodo],
    owner_quest: str,
    prm_source: str,
    interface_bodies: Optional[Mapping[str, str]] = None,
    provider_releases: Optional[Mapping[str, str]] = None,
    phase_dates: Optional[Mapping[str, str]] = None,
    unreadable: Iterable[str] = (),
    other_releases: Iterable[SpecRelease] = (),
    excused_entries: Iterable[str] = (),
    gate: Optional[str] = None,
    integration_at: Optional[Mapping[str, SpecDocument]] = None,
) -> SpecDepUpdateResult:
    """Writes the extension's record of what it created (*applied*, format
    ``dependency-update-applied``: ``created``, each ``{key, entry, todo,
    flow?, flowStatus?, status?}``) into the entries' ``generated``, then
    back-syncs and re-checks as :func:`plan_dependency_update` does; the
    plan's ``create`` and ``place`` are then empty for what was applied.

    Raises a :class:`SpecDepUpdateRefusal`: ``appliedInvalid`` for a record of
    another format or naming an entry the ``PRM`` lacks, and what
    :func:`plan_dependency_update` raises."""
    _refuse_unreadable(release)
    if applied.get("format") != K_DEP_UPDATE_APPLIED_FORMAT:
        raise SpecDepUpdateRefusal(
            "appliedInvalid",
            f"the applied record is no {K_DEP_UPDATE_APPLIED_FORMAT} record",
        )
    ids = {d.id for d in release.dependency_changes}
    by_entry: dict[str, list[dict[str, Any]]] = {}
    created = applied.get("created")
    for c in created if isinstance(created, list) else []:
        if (
            not isinstance(c, Mapping)
            or not isinstance(c.get("entry"), str)
            or not isinstance(c.get("todo"), str)
        ):
            raise SpecDepUpdateRefusal(
                "appliedInvalid", "every created todo names its entry and its todo"
            )
        entry = c["entry"]
        if entry not in ids:
            raise SpecDepUpdateRefusal(
                "appliedInvalid",
                f"the applied record names {entry}, which the PRM does not have",
            )
        item: dict[str, Any] = {"todo": c["todo"]}
        for k in ("flow", "flowStatus", "status"):
            if c.get(k) is not None:
                item[k] = c[k]
        by_entry.setdefault(entry, []).append(item)
    u = _Update(
        release,
        list(todos),
        owner_quest,
        prm_source,
        dict(interface_bodies or {}),
        dict(provider_releases or {}),
        dict(phase_dates or {}),
        applied=by_entry,
    )
    entries = u.back_sync()
    u.file_todos()
    return u.finish(
        entries,
        _CheckOptions(
            list(unreadable), list(other_releases), set(excused_entries), gate, dict(integration_at or {})
        ),
    )


def _refuse_unreadable(release: SpecRelease) -> None:
    error = release.dependency_changes_error
    if error is not None:
        raise SpecDepUpdateRefusal(
            error,
            f"the dependency changes ({release.dependency_changes_path}) do not read "
            "as YAML; nothing is written until a person repairs the block",
        )
    # A block that reads, but as no list, holds no entry the update could
    # rewrite without losing what a person wrote there.
    path = release.dependency_changes_path
    text = release.prm.content(path)
    if text is None or text.strip() == "":
        return
    if isinstance(release.prm.embedded(path), list):
        return
    raise SpecDepUpdateRefusal(
        "embeddedSchema",
        f"the dependency changes ({path}) are no list of entries; nothing is "
        "written until a person repairs the block",
    )


class _CheckOptions:
    def __init__(
        self,
        unreadable: list[str],
        other_releases: list[SpecRelease],
        excused: set[str],
        gate: Optional[str],
        integration_at: dict[str, SpecDocument],
    ) -> None:
        self.unreadable = unreadable
        self.other_releases = other_releases
        self.excused = excused
        self.gate = gate
        self.integration_at = integration_at


_PHASE_DIGIT = re.compile(r"[1-9]")
_DATE = re.compile(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}$")
_STAGE_ITEM = re.compile(r"/STAGE-STAG-LST-([0-9]+)(/|$)")


def _phase_number(v: Optional[str]) -> Optional[int]:
    """The phase number in ``phase4``, ``beforePhase4``; ``beforeRelease``
    is 9."""
    if v is None:
        return None
    if v == "beforeRelease":
        return 9
    m = _PHASE_DIGIT.search(v)
    return None if m is None else int(m.group(0))


def _s(v: Any) -> str:
    """*v* as Dart's string interpolation writes it."""
    if v is None:
        return "null"
    if v is True:
        return "true"
    if v is False:
        return "false"
    return str(v)


def _copy(m: Mapping[Any, Any]) -> dict[str, Any]:
    return {_s(k): _copy_value(v) for k, v in m.items()}


def _copy_value(v: Any) -> Any:
    if isinstance(v, Mapping):
        return _copy(v)
    if isinstance(v, list):
        return [_copy_value(x) for x in v]
    return v


def _same(a: Any, b: Any) -> bool:
    if isinstance(a, Mapping) and isinstance(b, Mapping):
        if len(a) != len(b):
            return False
        return all(k in b and _same(a[k], b[k]) for k in a)
    if isinstance(a, list) and isinstance(b, list):
        return len(a) == len(b) and all(_same(x, y) for x, y in zip(a, b))
    if isinstance(a, bool) or isinstance(b, bool):
        return type(a) is type(b) and a == b
    return a == b


def _ref_in(quest: str, id: str) -> str:
    return id if "/" in id else f"{quest}/{id}"


class _Update:
    def __init__(
        self,
        r: SpecRelease,
        todos: list[SpecDepTodo],
        owner_quest: str,
        prm_source: str,
        bodies: dict[str, str],
        provider_releases: dict[str, str],
        phase_dates: dict[str, str],
        *,
        applied: Optional[dict[str, list[dict[str, Any]]]] = None,
    ) -> None:
        self.r = r
        self.owner_quest = owner_quest
        self.prm_source = prm_source
        self.bodies = bodies
        self.provider_releases = provider_releases
        self.phase_dates = phase_dates
        self.applied = applied or {}
        self.by_ref: dict[str, SpecDepTodo] = {}
        for t in todos:
            had = self.by_ref.get(t.ref)
            if had is None or (had.deleted and not t.deleted):
                self.by_ref[t.ref] = t
        self.stem = dep_update_id_stem(r)

        self.create: list[dict[str, Any]] = []
        self.update: list[dict[str, Any]] = []
        self.place: list[dict[str, Any]] = []
        self.messages: list[dict[str, Any]] = []
        self.writes: list[dict[str, Any]] = []
        #: The state each entry was derived to, by id.
        self.states: dict[str, str] = {}
        #: The generated items each entry holds after the back-sync, by id.
        self.generated: dict[str, list[dict[str, Any]]] = {}
        #: The todos an entry gains (place_in) or gives up (place_out)
        #: because each is attributed to its own entry (:meth:`_place`).
        self.place_in: dict[str, list[str]] = {}
        self.place_out: dict[str, set[str]] = {}
        #: The live groups the entries list, each with the first entry
        #: listing it.
        self.groups_listed: dict[str, str] = {}

    @property
    def prm_file(self) -> str:
        return self.prm_source.split("/")[-1]

    @property
    def owner_file(self) -> str:
        return f"todos.{self.owner_quest}.todo.yaml"

    def source_of(self, d: SpecDependencyChange) -> str:
        return f"tomspecs:{self.prm_source}#{d.id}"

    def provider_of(self, d: SpecDependencyChange) -> Optional[SpecProvider]:
        for p in self.r.providers:
            if p.id == d.provider:
                return p
        return None

    @staticmethod
    def live(t: Optional[SpecDepTodo]) -> bool:
        return t is not None and not t.deleted

    # --- Back-sync ---------------------------------------------------------

    def back_sync(self) -> list[dict[str, Any]]:
        """The entries with the planning state brought in, in their order."""
        self._place()
        out: list[dict[str, Any]] = []
        for d in self.r.dependency_changes:
            entry = _copy(d.entry)
            spec = _copy(entry["spec"]) if isinstance(entry.get("spec"), Mapping) else {}
            entry["spec"] = spec

            gone = self.place_out.get(d.id, set())
            items: list[dict[str, Any]] = [_item(g) for g in d.generated if g.todo not in gone]
            for a in self.applied.get(d.id, []):
                if any(i.get("todo") == a.get("todo") for i in items):
                    continue
                items.append(_copy(a))
            for ref in self.place_in.get(d.id, []):
                if any(i.get("todo") == ref for i in items):
                    continue
                items.append({"todo": ref})
            # Each item as its todo holds it now; a deleted todo keeps its item.
            for i in items:
                t = self.by_ref.get(_s(i.get("todo")))
                if not self.live(t):
                    continue
                assert t is not None
                if t.status is not None:
                    i["status"] = t.status
                flow = i.get("flow")
                p = None if flow is None else self._process(t, flow)
                if p is not None and p.status is not None:
                    i["flowStatus"] = p.status
            # The schema's key order: todo, flow, flowStatus, status.
            for n, i in enumerate(items):
                items[n] = {
                    k: i[k] for k in ("todo", "flow", "flowStatus", "status") if i.get(k) is not None
                }
            self.generated[d.id] = items

            provider = self.provider_of(d)
            work = self._work_items(d, items)
            due = self._planned_availability(work)
            provider_release: Optional[str] = None
            provider_status: Optional[str] = None
            candidate_todo = (
                None
                if d.form != "candidate" or not work
                else self.by_ref.get(_s(work[0].get("todo")))
            )
            if self.live(candidate_todo):
                assert candidate_todo is not None
                ci = candidate_todo.change_item
                hash_ = -1 if ci is None else ci.find("#")
                if ci is not None and hash_ > 0:
                    provider_release = ci[:hash_]
                    # A release whose PRM was not read keeps the status recorded.
                    provider_status = self.provider_releases.get(provider_release)
                    if provider_status is None:
                        provider_status = (
                            d.provider_release_status
                            if provider_release == d.provider_release
                            else None
                        )
            state = self._state(d, items, work, provider_status)
            self.states[d.id] = state

            self._set(d, spec, "generated", items if items else None)
            self._set(d, spec, "state", state)
            self._set(d, spec, "plannedAvailability", due if due is not None else d.planned_availability)
            # A deleted candidate keeps what was recorded.
            if self.live(candidate_todo):
                self._set(d, spec, "providerRelease", provider_release)
                self._set(d, spec, "providerReleaseStatus", provider_status)
            out.append(entry)

            self._tracking_updates(d, items, state, provider)
        self._group_tracking()
        return out

    # --- Placing added members ----------------------------------------------

    @staticmethod
    def _is_group(t: Optional[SpecDepTodo], item_status: Optional[str]) -> bool:
        status = t.status if t is not None and t.status is not None else item_status
        return status == "group"

    def _entry_of_own_source(self, source: Optional[str]) -> Optional[str]:
        """The entry whose todo ``source`` is: an entry of this ``PRM``, else
        ``None``."""
        for d in self.r.dependency_changes:
            if source == self.source_of(d):
                return d.id
        return None

    def _attribute(self, t: SpecDepTodo, anchors: Mapping[str, str]) -> Optional[str]:
        """The entry todo *t* serves: its ``source`` (a ``tomspecs:`` source
        names its entry or, naming another document, leaves it alone); the
        todo whose work filed it (``filed_by.todo``) when that is an entry's
        todo (*anchors*); the one entry its ``blocked_by`` / ``dependencies``
        name a todo of. ``None``: it cannot be attributed."""
        source = t.source
        if source is not None and source.startswith("tomspecs:"):
            return self._entry_of_own_source(source)
        by = None if t.filed_by_todo is None else anchors.get(_ref_in(t.quest, t.filed_by_todo))
        if by is not None:
            return by
        linked: dict[str, None] = {}
        for link in [*t.blocked_by, *t.dependencies]:
            e = anchors.get(_ref_in(t.quest, link))
            if e is not None:
                linked[e] = None
        return next(iter(linked)) if len(linked) == 1 else None

    def _place(self) -> None:
        """Attributes every todo the entries hold or their groups comprise to
        its own entry (:meth:`_attribute`): one listed under another entry
        moves there, a group member no entry lists joins its entry's
        ``generated``. A group is never attributed. What cannot be attributed
        stays where it is (an unlisted member is a ``memberAdded``
        proposal)."""
        anchors: dict[str, str] = {}
        listed_in: dict[str, str] = {}
        candidates: list[str] = []

        def candidate(ref: str) -> None:
            if ref not in candidates:
                candidates.append(ref)

        for d in self.r.dependency_changes:
            for g in d.generated:
                ref = g.todo
                if ref is None:
                    continue
                listed_in.setdefault(ref, d.id)
                t = self.by_ref.get(ref)
                if not self.live(t):
                    continue
                assert t is not None
                if self._is_group(t, g.status):
                    self.groups_listed.setdefault(ref, d.id)
                    for m in t.members:
                        candidate(_ref_in(t.quest, m))
                elif t.source == self.source_of(d):
                    anchors[ref] = d.id
                else:
                    candidate(ref)
        # Attributed todos anchor the ones filed by or linked to them.
        attributed: dict[str, str] = {}
        changed = True
        while changed:
            changed = False
            for ref in candidates:
                if ref in attributed or ref in anchors:
                    continue
                t = self.by_ref.get(ref)
                if not self.live(t) or self._is_group(t, None):
                    continue
                assert t is not None
                entry = self._attribute(t, {**anchors, **attributed})
                if entry is None:
                    continue
                attributed[ref] = entry
                changed = True
        for ref in candidates:
            entry = attributed.get(ref)
            listed = listed_in.get(ref)
            if entry is None or listed == entry:
                continue
            if listed is not None:
                self.place_out.setdefault(listed, set()).add(ref)
            self.place_in.setdefault(entry, []).append(ref)

    def _group_tracking(self) -> None:
        """The tracking flow of every group the entries list, derived from the
        entries its members serve (:func:`dep_group_tracking_status`); a group
        whose members serve no entry takes the entry listing it."""
        for ref, listing in self.groups_listed.items():
            g = self.by_ref[ref]
            members = {_ref_in(g.quest, m) for m in g.members}
            entries = [
                id
                for id, items in self.generated.items()
                if any(i.get("todo") != ref and _s(i.get("todo")) in members for i in items)
            ]
            statuses = [
                K_DEP_TRACKING_STATUS_OF_STATE[self.states[e]]
                for e in (entries if entries else [listing])
                if self.states.get(e) in K_DEP_TRACKING_STATUS_OF_STATE
            ]
            status = dep_group_tracking_status(statuses)
            if status is None:
                continue
            p = self._process(g, f"{K_DEP_TRACKING_FLOW}@{self.owner_quest}")
            if p is not None and p.status == status:
                continue
            self.update.append(
                {
                    "entry": listing,
                    "todo": ref,
                    "quest": g.quest,
                    "file": f"todos.{g.quest}.todo.yaml",
                    "fields": {
                        "processes": [
                            {
                                "process": K_DEP_TRACKING_FLOW,
                                "owner": self.owner_quest,
                                "status": status,
                            }
                        ]
                    },
                }
            )

    @staticmethod
    def _process(t: SpecDepTodo, flow: str) -> Optional[SpecDepTodoProcess]:
        at = flow.find("@")
        process = flow if at < 0 else flow[:at]
        owner = None if at < 0 else flow[at + 1:]
        found: Optional[SpecDepTodoProcess] = None
        for p in t.processes:
            p_owner = p.owner if p.owner is not None else t.quest
            if p.process == process and (owner is None or p_owner == owner):
                found = p
        return found

    @staticmethod
    def _work_items(d: SpecDependencyChange, items: list[dict[str, Any]]) -> list[dict[str, Any]]:
        """The items whose todos do the work: every item but a group's for a
        change entry, else the first that is no group."""
        work = [i for i in items if i.get("status") != "group"]
        if d.form == "change" or not work:
            return work
        return [work[0]]

    def _planned_availability(self, work: list[dict[str, Any]]) -> Optional[str]:
        """The latest ``due`` of the live work todos, or ``None``."""
        latest: Optional[str] = None
        for i in work:
            t = self.by_ref.get(_s(i.get("todo")))
            due = t.due if self.live(t) and t is not None else None
            if due is None or not _DATE.match(due):
                continue
            if latest is None or due > latest:
                latest = due
        return latest

    def _state(
        self,
        d: SpecDependencyChange,
        items: list[dict[str, Any]],
        work: list[dict[str, Any]],
        provider_status: Optional[str],
    ) -> str:
        """The entry's state (``tom_specs_release_cycles.md`` §RCY-DEP-BAC),
        the first rule that holds: withdrawn, to-file, the recorded state,
        refused, available, in-work, agreed, accepted, filed."""
        if d.status == "cancelled":
            return "withdrawn"
        if not items:
            return "to-file"
        todos = []
        for i in work:
            t = self.by_ref.get(_s(i.get("todo")))
            if self.live(t):
                todos.append(t)
        if not todos:
            return d.state if d.state is not None else "filed"
        flows = [_s(i["flowStatus"]) for i in work if i.get("flowStatus") is not None]
        if any(t.status in ("failed", "cancelled") for t in todos) or any(
            f in K_DEP_REFUSED_FLOW_STATUSES for f in flows
        ):
            return "refused"
        candidate = d.form == "candidate"
        if (
            provider_status == "released"
            if candidate
            else all(t.status == "completed" for t in todos)
        ):
            return "available"
        # Only a change or our fork's change is worked in the todo itself; a
        # negotiation or a watch in progress is no work on the interface.
        worked = d.form in ("change", "fork")
        if (
            provider_status == "inWork"
            if candidate
            else worked and any(t.status in ("in-progress", "completed") for t in todos)
        ):
            return "in-work"
        if provider_status is not None if candidate else "agreed" in flows:
            return "agreed"
        if "accepted" in flows:
            return "accepted"
        return "filed"

    def _set(self, d: SpecDependencyChange, spec: dict[str, Any], key: str, value: Any) -> None:
        """Sets *key* of *spec* to *value* (``None`` removes it) and records
        the write when the value changed."""
        old = spec.get(key)
        if _same(old, value):
            return
        if value is None:
            spec.pop(key, None)
        else:
            spec[key] = value
        self.writes.append({"entry": d.id, "field": f"spec.{key}", "old": old, "new": value})

    def _tracking_updates(
        self,
        d: SpecDependencyChange,
        items: list[dict[str, Any]],
        state: str,
        provider: Optional[SpecProvider],
    ) -> None:
        """The owner's tracking flow follows the entry's state on every live
        todo it filed but a group (:meth:`_group_tracking` derives a group's);
        a todo whose ``source`` names an earlier ``PRM`` (the entry moved
        here), or none when :meth:`_place` placed it here, is pointed at this
        one. Nothing else of a filed todo is set."""
        told = False
        for i in items:
            ref = _s(i.get("todo"))
            t = self.by_ref.get(ref)
            if not self.live(t) or self._is_group(t, None):
                continue
            assert t is not None
            fields: dict[str, Any] = {}
            tracking = self._process(t, f"{K_DEP_TRACKING_FLOW}@{self.owner_quest}")
            status = K_DEP_TRACKING_STATUS_OF_STATE.get(state)
            if status is not None and (tracking is None or tracking.status != status):
                fields["processes"] = [
                    {"process": K_DEP_TRACKING_FLOW, "owner": self.owner_quest, "status": status}
                ]
            source = self.source_of(d)
            if t.source != source and (
                self._moved_here(t.source, d)
                or (t.source is None and ref in self.place_in.get(d.id, []))
            ):
                fields["source"] = source
            if not fields:
                continue
            self.update.append(
                {
                    "entry": d.id,
                    "todo": ref,
                    "quest": t.quest,
                    "file": f"todos.{t.quest}.todo.yaml",
                    "fields": fields,
                }
            )
            if state == "withdrawn" and not told and provider is not None and provider.quest is not None:
                told = True
                what = d.title if d.title is not None else d.interface
                self.messages.append(
                    {
                        "entry": d.id,
                        "to": "questMaster",
                        "quest": provider.quest,
                        "text": f"{self.r.label} withdrew its dependency change {d.id} "
                        f"({_s(what)}); the todos filed for it "
                        f"are no longer needed by {self.r.label}.",
                    }
                )

    def _moved_here(self, source: Optional[str], d: SpecDependencyChange) -> bool:
        """Whether *source* names entry *d*'s id in another release's ``PRM``
        of the same product folder: the entry moved to this ``PRM``."""
        if source is None or not source.startswith("tomspecs:"):
            return False
        hash_ = source.rfind("#")
        if hash_ < 0:
            return False
        file = source[len("tomspecs:"):hash_]
        here = self.prm_source.split("/releases/")
        there = file.split("/releases/")
        return len(here) == 2 and len(there) == 2 and here[0] == there[0] and file != self.prm_source

    # --- Filing ------------------------------------------------------------

    def file_todos(self) -> None:
        """The plan's ``create`` and ``place`` for every entry nothing was
        filed for."""
        groups: dict[str, str] = {}  # provider → group key or ref
        for d in self.r.dependency_changes:
            if d.status != "cancelled" and d.form == "change" and self.generated.get(d.id):
                for i in self.generated[d.id]:
                    t = self.by_ref.get(_s(i.get("todo")))
                    if i.get("status") == "group" and self.live(t):
                        groups.setdefault(d.provider if d.provider is not None else "", _s(i.get("todo")))
        for d in self.r.dependency_changes:
            if d.status == "cancelled":
                continue
            if self.generated.get(d.id):
                continue
            provider = self.provider_of(d)
            if d.form == "candidate":
                self._candidate(d, provider)
            elif d.form == "change":
                self._change(d, provider, groups)
            elif d.form == "fork":
                self._fork(d, provider)
            elif d.form == "negotiation":
                self._negotiation(d, provider)
            elif d.form == "product":
                self._product(d, provider)

    @staticmethod
    def _name(p: Optional[SpecProvider]) -> str:
        if p is not None and p.name is not None:
            return p.name
        if p is not None and p.id is not None:
            return p.id
        return "the provider"

    def _due_of(self, d: SpecDependencyChange, phase: Optional[str]) -> Optional[str]:
        """The date *phase* of this release's phase plan: ``None`` for an entry
        a later release needs, whose phases are that release's."""
        if d.needed_by_other_release(self.r.release.version):
            return None
        n = _phase_number(phase)
        return None if n is None else self.phase_dates.get(f"phase{n}")

    def _todo(
        self,
        d: SpecDependencyChange,
        role: str,
        title: str,
        *,
        flows: Iterable[dict[str, Any]] = (),
        body: bool = False,
        user_action: bool = False,
        due: Optional[str] = None,
        remind: Optional[dict[str, Any]] = None,
        reminders: Optional[list[dict[str, Any]]] = None,
        group: Optional[str] = None,
        category: Optional[str] = None,
        optional: bool = False,
        primary: bool = False,
    ) -> dict[str, Any]:
        b = self.bodies.get(d.id) if body else None
        out: dict[str, Any] = {
            "key": f"{d.id}/{role}",
            "entry": d.id,
            "role": role,
            "quest": self.owner_quest,
            "file": self.owner_file,
            "stem": self.stem,
            "title": title,
        }
        description = d.entry.get("description")
        if isinstance(description, str):
            out["description"] = description
        if b is not None:
            out["body"] = b
            out["body_type"] = K_DEP_FRAGMENT_MEDIA_TYPE
        out["source"] = self.source_of(d)
        if category is not None:
            out["category"] = category
        if user_action:
            out["user_action"] = True
        if due is not None:
            out["due"] = due
        if remind is not None:
            out["remind"] = remind
        if reminders is not None:
            out["reminders"] = reminders
        if group is not None:
            out["group"] = group
        if optional:
            out["optional"] = True
        if primary:
            out["primary"] = True
        out["processes"] = [{"process": K_DEP_TRACKING_FLOW, "owner": self.owner_quest}, *flows]
        out["on_event"] = [dict(e) for e in K_DEP_UPDATE_ON_EVENT]
        return out

    @staticmethod
    def _flow(process: str, owner: Optional[str]) -> dict[str, Any]:
        out: dict[str, Any] = {"process": process}
        if owner is not None:
            out["owner"] = owner
        return out

    def _title(self, d: SpecDependencyChange) -> str:
        return d.title if d.title is not None else d.id

    def _candidate(self, d: SpecDependencyChange, p: Optional[SpecProvider]) -> None:
        quest = None if p is None else p.quest
        flow = p.flow if p is not None and p.flow is not None else "candidate"
        todo = self._todo(
            d,
            "candidate",
            self._title(d),
            body=True,
            category="A",
            due=self._due_of(d, d.by_contract),
            primary=True,
            flows=[self._flow(flow, quest)],
        )
        self.create.append(todo)
        self.place.append(
            {
                "entry": d.id,
                "kind": "candidatesGroup",
                "target": todo["key"],
                "quest": quest,
                "file": None if quest is None else f"todos.{quest}.todo.yaml",
                "provider": d.provider,
                "detail": "a reference todo to the candidate in the candidates group of "
                f"{self._name(p)}, through its candidates write path",
            }
        )

    def _change(
        self, d: SpecDependencyChange, p: Optional[SpecProvider], groups: dict[str, str]
    ) -> None:
        key = d.provider if d.provider is not None else ""
        group = groups.get(key)
        if group is None:
            group = f"group/{key}"
            groups[key] = group
            # By position, then in written order (a stable sort).
            written = [s for s in self.r.sync_points if s.partner_product == d.provider]
            points = sorted(
                written,
                key=lambda s: _phase_number(s.position) if _phase_number(s.position) is not None else 9,
            )
            quest = None if p is None else p.quest
            self.create.append(
                {
                    "key": group,
                    "entry": d.id,
                    "role": "group",
                    "quest": self.owner_quest,
                    "file": self.owner_file,
                    "stem": self.stem,
                    "title": f"Dependency changes of {self.r.label} at {self._name(p)}",
                    "status": "group",
                    "source": self.source_of(d),
                    "members": [],
                    "phases": [
                        {"moment": s.id, "position": s.position, "members": []} for s in points
                    ],
                    "processes": [{"process": K_DEP_TRACKING_FLOW, "owner": self.owner_quest}],
                    "on_event": [dict(e) for e in K_DEP_UPDATE_ON_EVENT],
                }
            )
            self.place.append(
                {
                    "entry": d.id,
                    "kind": "questMaster",
                    "target": group,
                    "quest": quest,
                    "file": None if quest is None else f"todos.{quest}.todo.yaml",
                    "provider": d.provider,
                    "detail": f"a reference todo to the group in the quest of {self._name(p)}, "
                    "delivered as a request to its quest master, who places it in "
                    "its own lane",
                }
            )
        member = self._todo(
            d,
            "change",
            self._title(d),
            body=True,
            group=group,
            due=self._due_of(d, d.by_implementation),
            primary=True,
            flows=[self._flow(p.flow, p.quest)] if p is not None and p.flow is not None else [],
        )
        self.create.append(member)
        for c in self.create:
            if c.get("key") != group:
                continue
            c["members"].append(_s(member["key"]))
            phases = c["phases"]
            if not phases:
                continue
            contract = _phase_number(d.by_contract)
            if contract is None:
                contract = 4

            def position(ph: dict[str, Any]) -> int:
                n = _phase_number(ph.get("position"))
                return 9 if n is None else n

            at = next((ph for ph in phases if position(ph) >= contract), phases[-1])
            at["members"].append(_s(member["key"]))

    def _fork(self, d: SpecDependencyChange, p: Optional[SpecProvider]) -> None:
        title = self._title(d)
        due = self._due_of(d, d.by_implementation)
        self.create.append(self._todo(d, "change", title, body=True, primary=True, due=due))
        self.create.append(
            self._todo(
                d,
                "pullRequest",
                f"File the pull request upstream: {title}",
                user_action=True,
                flows=[{"process": "pull-request", "owner": self.owner_quest}],
            )
        )
        self.create.append(
            self._todo(
                d,
                "recheck",
                f"Re-check what upstream did: {title}",
                due=due,
                reminders=None if due is None else [{"before": "P7D", "time": "09:00"}],
                remind={"rule": "weekly"} if due is None else None,
            )
        )

    def _negotiation(self, d: SpecDependencyChange, p: Optional[SpecProvider]) -> None:
        self.create.append(
            self._todo(
                d,
                "negotiation",
                f"Negotiate with {self._name(p)}: {self._title(d)}",
                body=True,
                user_action=True,
                primary=True,
                due=self._due_of(d, d.by_contract),
                flows=[{"process": "negotiation", "owner": self.owner_quest}],
            )
        )

    def _product(self, d: SpecDependencyChange, p: Optional[SpecProvider]) -> None:
        self.create.append(
            self._todo(
                d,
                "watch",
                f"Watch the releases of {self._name(p)}: {self._title(d)}",
                primary=True,
                remind={"rule": "monthly"},
            )
        )
        self.create.append(
            self._todo(
                d,
                "request",
                f"Ask {self._name(p)}: {self._title(d)}",
                body=True,
                user_action=True,
                optional=True,
            )
        )

    # --- The check, the proposals, the derived ------------------------------

    def finish(self, entries: list[dict[str, Any]], o: _CheckOptions) -> SpecDepUpdateResult:
        after = self.r if not self.writes else self._reread(entries)
        check = check_dependencies(
            after,
            todos=list(self.by_ref.values()),
            unreadable=o.unreadable,
            other_releases=o.other_releases,
            excused_entries=o.excused,
            gate=o.gate,
            prm_file=self.prm_file,
            integration_at=o.integration_at,
        )
        plan = SpecDepUpdatePlan(
            release=self.r.label,
            prm=self.prm_source,
            owner_quest=self.owner_quest,
            id_stem=self.stem,
            create=self.create,
            update=self.update,
            place=self.place,
            proposals=self._proposals(check),
            messages=self.messages,
            derived=self._derived(),
            prm_writes=self.writes,
            check=check,
        )
        return SpecDepUpdateResult(plan, entries, self.r.dependency_changes_path)

    def _reread(self, entries: list[dict[str, Any]]) -> SpecRelease:
        """The release with *entries* written into a copy of its ``PRM``."""
        prm = SpecDocument()
        prm.load_json(self.r.prm.to_json())
        prm.set_embedded(self.r.dependency_changes_path, entries, model=self.r.set.model)
        docs = {n: (prm if n == self.r.prm_name else self.r.set.get(n)) for n in self.r.set.names}
        read = SpecRelease.read(SpecDocumentSet(self.r.set.model, docs))
        assert read is not None
        return read

    def _group_of(self, todo: Optional[str]) -> Optional[str]:
        """The live group the entries list that comprises *todo*, or
        ``None``."""
        for ref in self.groups_listed:
            g = self.by_ref[ref]
            if any(_ref_in(g.quest, m) == todo for m in g.members):
                return ref
        return None

    def _proposals(self, check: SpecDepCheckResult) -> list[dict[str, Any]]:
        out: list[dict[str, Any]] = []
        for f in check.findings:
            t = None if f.todo is None else self.by_ref.get(f.todo)
            if f.code == SpecDepCheckCode.DEP_BODY_DRIFT:
                ours = self.bodies.get(f.entry) if f.entry is not None else None
                negotiation = t is not None and any(
                    p.process == "negotiation" and p.status in K_DEP_NEGOTIATION_OUTCOMES
                    for p in t.processes
                )
                if f.side == "ours":
                    kind = SpecDepProposalKind.BODY_REFRESH
                elif negotiation:
                    kind = SpecDepProposalKind.NEGOTIATION_OUTCOME
                else:
                    kind = SpecDepProposalKind.INTERFACE_CHANGED
                out.append(
                    {
                        "kind": kind,
                        "entry": f.entry,
                        "todo": f.todo,
                        "concerns": "text",
                        "side": f.side,
                        "ours": ours,
                        "theirs": None if t is None else t.body,
                        "options": ["send", "keep"]
                        if kind == SpecDepProposalKind.BODY_REFRESH
                        else ["adopt", "keep"],
                        "detail": f.detail,
                    }
                )
            elif f.code == SpecDepCheckCode.DEP_ADDED_TODO:
                out.append(
                    {
                        "kind": SpecDepProposalKind.MEMBER_ADDED,
                        "entry": f.entry,
                        "todo": f.todo,
                        "group": self._group_of(f.todo),
                        "concerns": "todo",
                        "ours": None,
                        "theirs": f.todo,
                        "options": ["newEntry", "addToEntry", "ignore"],
                        "detail": f.detail,
                    }
                )
            elif f.code == SpecDepCheckCode.DEP_REF_DELETED:
                out.append(
                    {
                        "kind": SpecDepProposalKind.TODO_DELETED,
                        "entry": f.entry,
                        "todo": f.todo,
                        "concerns": "todo",
                        "ours": f.todo,
                        "theirs": None,
                        "options": ["refile", "markRefused"],
                        "detail": f.detail,
                    }
                )
        return out

    def _derived(self) -> dict[str, Any]:
        """The features the entries are needed by, each takeable when every
        entry it needs is agreed (``agreed``, ``in-work``, ``available``); the
        stages, each ready when every feature of it is takeable and every
        entry it needs directly is agreed. Withdrawn entries need nothing."""
        r = self.r
        active = [d for d in r.dependency_changes if self.states.get(d.id) != "withdrawn"]
        item_features: dict[str, list[str]] = {
            i.id: list(i.features) for i in r.change_items if i.status not in K_LEFT_ITEM_STATUSES
        }
        needs: dict[str, list[str]] = {}

        def need(feature: str, entry: str) -> None:
            lst = needs.setdefault(feature, [])
            if entry not in lst:
                lst.append(entry)

        for d in active:
            for f in d.needed_by_features:
                need(f, d.id)
            for c in d.needed_by_change_items:
                local = c.split("#")[-1] if "#" in c else c
                for f in item_features.get(local, []):
                    need(f, d.id)
        for fs in item_features.values():
            for f in fs:
                needs.setdefault(f, [])

        def agreed(entry: str) -> bool:
            return self.states.get(entry) in K_DEP_AGREED_STATES

        features = [
            {
                "feature": f,
                "takeable": all(agreed(e) for e in needs[f]),
                "entries": needs[f],
                "waitingFor": [e for e in needs[f] if not agreed(e)],
            }
            for f in _sorted(needs.keys())
        ]
        takeable = {f["feature"] for f in features if f["takeable"] is True}

        stage_features: dict[str, list[str]] = {}
        stage_entries: dict[str, list[str]] = {}

        def add(m: dict[str, list[str]], stage: str, v: str) -> None:
            lst = m.setdefault(stage, [])
            if v not in lst:
                lst.append(v)

        for i in r.change_items:
            if i.status in K_LEFT_ITEM_STATUSES:
                continue
            for s in i.stages:
                stage_features.setdefault(s, [])
                for f in i.features:
                    add(stage_features, s, f)
        bp = r.blueprint
        if bp is not None:
            for form in list(bp.form_paths):
                m = _STAGE_ITEM.search(form)
                if m is None:
                    continue
                item = form[: m.end() - (0 if m.group(2) == "" else 1)]
                id = bp.item_section_id(item)
                if id is None:
                    id = f"STAGE-STAG-{m.group(1)}"
                included = bp.form_field(form, "includedFeatures")
                if included is None:
                    continue
                for f in split_release_list(included):
                    add(stage_features, id, f)
        for d in active:
            for s in d.needed_by_stages:
                add(stage_entries, s, d.id)
                stage_features.setdefault(s, [])
        stages = []
        for s in _sorted(stage_features.keys()):
            fs = stage_features[s]
            fs[:] = _sorted(fs)
            es = stage_entries.get(s, [])
            waiting = [f for f in fs if f not in takeable and f in needs]
            entries = [e for e in es if not agreed(e)]
            stages.append(
                {
                    "stage": s,
                    "ready": not waiting and not entries,
                    "features": fs,
                    "waitingFor": [*waiting, *entries],
                }
            )
        return {"features": features, "stages": stages}


def _item(g: SpecGeneratedTodo) -> dict[str, Any]:
    out: dict[str, Any] = {}
    if g.todo is not None:
        out["todo"] = g.todo
    if g.flow is not None:
        out["flow"] = g.flow
    if g.flow_status is not None:
        out["flowStatus"] = g.flow_status
    if g.status is not None:
        out["status"] = g.status
    return out


def _utf16_key(s: str) -> list[int]:
    b = s.encode("utf-16-be")
    return [int.from_bytes(b[i:i + 2], "big") for i in range(0, len(b), 2)]


def _sorted(values: Iterable[str]) -> list[str]:
    """*values* sorted as Dart's ``String.compareTo`` orders them (by UTF-16
    code unit)."""
    return sorted(values, key=_utf16_key)
