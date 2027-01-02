"""The specification's open scope in the candidates group
(``tom_specs_release_cycles.md`` §RCY-CAN-PRO; ``tomspecs
:spec-candidates-sync``): the plan that keeps a product's candidates group
level with the Solution Blueprint's deferred features and the features of its
stage plan that are not delivered yet. A port of
``tom_som_dart_runtime/lib/src/release/spec_candidates_sync.dart`` (by way of
the TypeScript runtime's ``release/spec_candidates_sync.ts``); the
conformance tier ``candidates_sync_cases.json`` holds the two to one outcome.

The sync computes; it writes nothing. The plan (format
``candidates-sync-plan/1.0``) is applied by the extension through its todo
writers (``tomAi_syncSpecTodos``).

- **What becomes a candidate:** every deferred feature (``DFSCP``), and every
  feature of the stage plan (``FPE`` with a target stage) whose target stage
  no released ``PRM`` delivered, that no released ``PRM`` delivered and that
  no release in work has in its scope: its delivery record lists the feature
  with another status than ``Not in this release``.
- **A deferred feature that is a feature of the register** (its ``feature``
  names it) is no candidate of its own while the feature is one: the
  feature's candidate carries the deferred item's text; delivered or in a
  release in work, it follows the feature. Linked to a feature outside the
  stage plan, it stays a candidate.
- **Groups:** one group per stage holding its features, one group for all
  deferred features, both inside the product's candidates group.
- **One way for the content:** a changed feature updates its candidate's
  title and description. A candidate with ``change_item``, or inside a group
  with one, is taken and never touched.
- **Removed or delivered:** the candidate is cancelled with a note, never
  deleted.
- **Blocked:** the dependency changes of the product's releases (the
  PRMs' ``DEPCH`` entries, a withdrawn release's left out) that name a
  feature in ``neededBy.features``, its target stage in ``neededBy.stages``
  or a deferred item in ``neededBy.deferred`` block its candidate: the
  entry's generated todos (``generated``) that are still open go into
  ``blocked_by``; an entry that names it but has no generated todo yet is
  the finding ``unfiledDependency``.
"""

from __future__ import annotations

import re
from typing import Any, Iterable, Optional

from ..spec_reflection import SpecReflection
from ..spec_section_id import effective_list_item_section_id
from .spec_dep_check import SpecDepTodo
from .spec_release import K_BLUEPRINT_ROOT_SECTION_ID, SpecRelease, split_release_list

#: The plan's format id.
K_CANDIDATES_SYNC_PLAN_FORMAT = "candidates-sync-plan"

#: The plan's format version.
K_CANDIDATES_SYNC_PLAN_VERSION = "1.0"

#: The ``$id`` of the plan's JSON Schema (bundled with ``tomspecs``).
K_CANDIDATES_SYNC_PLAN_SCHEMA_ID = (
    "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/"
    "candidates-sync-plan/1.0/candidates-sync-plan.schema.json"
)

#: The candidate flow every synced candidate runs, ``candidate@<product>``.
K_CANDIDATE_FLOW = "candidate"

#: The candidate flow's status a synced candidate is written at.
K_CANDIDATE_FLOW_ACCEPTED = "accepted"

#: The category of a synced candidate: a planned or deferred feature.
K_CANDIDATE_CATEGORY_FEATURE = "C"

#: The todo statuses at which a candidate is no longer the sync's to manage.
K_CANDIDATE_CLOSED_STATUSES: tuple[str, ...] = ("cancelled", "completed")

_FEATURE = "FPE"
_STAGE = "STAGE"
_DEFERRED = "DFSCP"
_LIST_ITEM_SEGMENT = re.compile(r"-LST-[0-9]+$")
_DEP_ENTRY = re.compile(r"^DEP-[1-9][0-9]*$")
_NOT_LOWER_ALNUM = re.compile(r"[^a-z0-9]")
_NOT_LOWER_ALPHA = re.compile(r"[^a-z]")

Json = dict[str, Any]


class SpecCandidatesSyncPlan:
    """The plan: the groups to make sure of, the candidates to create, update,
    move and cancel, and what the sync could not resolve. Every list holds
    JSON objects in the shape of the schema ``candidates-sync-plan/1.0``."""

    def __init__(
        self,
        *,
        quest: str,
        product: str,
        blueprint: str,
        id_stem: str,
        candidates_group: Optional[str],
        releases: Iterable[str],
        ensure_groups: Iterable[Json],
        create: Iterable[Json],
        update: Iterable[Json],
        move: Iterable[Json],
        cancel: Iterable[Json],
        findings: Iterable[Json],
    ) -> None:
        #: The product's quest; every candidate is created there.
        self.quest = quest
        #: The product.
        self.product = product
        #: The Blueprint as a candidate's ``source`` names it.
        self.blueprint = blueprint
        #: The id stem of the candidates (:func:`candidates_sync_id_stem`).
        self.id_stem = id_stem
        #: The product's open candidates group (``<quest>/<id>``), or ``None``.
        self.candidates_group = candidates_group
        #: The released releases read (``<product>@<version>``).
        self.releases: tuple[str, ...] = tuple(releases)
        self.ensure_groups: tuple[Json, ...] = tuple(ensure_groups)
        self.create: tuple[Json, ...] = tuple(create)
        self.update: tuple[Json, ...] = tuple(update)
        self.move: tuple[Json, ...] = tuple(move)
        self.cancel: tuple[Json, ...] = tuple(cancel)
        self.findings: tuple[Json, ...] = tuple(findings)

    @property
    def is_empty(self) -> bool:
        """Whether the plan changes nothing: the candidates group is level."""
        return not (self.ensure_groups or self.create or self.update or self.move or self.cancel)

    def to_json(self) -> Json:
        """The plan file's JSON (``candidates-sync-plan/1.0``)."""
        return {
            "format": K_CANDIDATES_SYNC_PLAN_FORMAT,
            "formatVersion": K_CANDIDATES_SYNC_PLAN_VERSION,
            "quest": self.quest,
            "product": self.product,
            "blueprint": self.blueprint,
            "idStem": self.id_stem,
            "candidatesGroup": self.candidates_group,
            "releases": list(self.releases),
            "ensureGroups": list(self.ensure_groups),
            "create": list(self.create),
            "update": list(self.update),
            "move": list(self.move),
            "cancel": list(self.cancel),
            "findings": list(self.findings),
        }


def candidates_sync_id_stem(product: str) -> str:
    """The id stem of the candidates the sync files for *product*: the product
    without a leading ``tom_`` and without other characters than letters and
    digits, then ``cand`` (``tom_uam`` → ``uamcand``)."""
    p = product[4:] if product.startswith("tom_") else product
    return f"{_NOT_LOWER_ALNUM.sub('', p)}cand"


def candidates_file_of(quest: str) -> str:
    """The file synced candidates and their groups are created in."""
    return f"candidates.{quest}.todo.yaml"


def plan_candidates_sync(
    blueprint: Any,
    model: Any,
    *,
    quest: str,
    product: str,
    blueprint_source: str,
    releases: Iterable[SpecRelease] = (),
    todos: Iterable[SpecDepTodo] = (),
) -> SpecCandidatesSyncPlan:
    """Plans the sync of the product's candidates group with *blueprint* (a
    ``SpecDocument`` of *model*).

    - *quest*: the product's quest; every candidate is created there.
    - *product*: the product.
    - *blueprint_source*: the Blueprint as a candidate's ``source`` names it.
    - *releases*: the product's releases: those with status ``released``
      count for the stages and features they delivered, those in work for
      their scope, and every one not withdrawn for its dependency changes.
    - *todos*: the snapshot of the quests' todos.
    """
    return _Sync(blueprint, model, quest, product, blueprint_source, releases, todos).run()


class _Item:
    __slots__ = ("kind", "id", "path", "list_id")

    def __init__(self, kind: str, id: str, path: str, list_id: str) -> None:
        self.kind = kind
        self.id = id
        self.path = path
        self.list_id = list_id


class _Wanted:
    __slots__ = ("kind", "id", "title", "description", "group", "dependencies")

    def __init__(
        self,
        kind: str,
        id: str,
        title: str,
        description: Optional[str],
        group: str,
        dependencies: list[_Need],
    ) -> None:
        self.kind = kind
        self.id = id
        self.title = title
        self.description = description
        self.group = group
        #: The dependency changes that need it, in the order found.
        self.dependencies = dependencies


class _Need:
    """A dependency change that needs a candidate: the entry as the findings
    name it (``<product>@<version>#DEP-<n>``) and the todos filed for it."""

    __slots__ = ("label", "todos")

    def __init__(self, label: str, todos: list[str]) -> None:
        self.label = label
        self.todos = todos


def _merged(a: Iterable[_Need], b: Iterable[_Need]) -> list[_Need]:
    out: list[_Need] = []
    for n in [*a, *b]:
        if not any(o.label == n.label for o in out):
            out.append(n)
    return out


def _first(*values: Optional[str]) -> Optional[str]:
    for v in values:
        if v is not None:
            return v
    return None


class _Sync:
    def __init__(
        self,
        doc: Any,
        model: Any,
        quest: str,
        product: str,
        bp: str,
        releases: Iterable[SpecRelease],
        todos: Iterable[SpecDepTodo],
    ) -> None:
        self.doc = doc
        self.model = model
        self.quest = quest
        self.product = product
        self.bp = bp
        self.releases = tuple(releases)
        self.todos = tuple(todos)
        self.file = candidates_file_of(quest)
        self.stem = candidates_sync_id_stem(product)
        self.by_ref: dict[str, SpecDepTodo] = {}
        self.parent_of: dict[str, str] = {}
        self.ensure_groups: list[Json] = []
        self.create: list[Json] = []
        self.update: list[Json] = []
        self.move: list[Json] = []
        self.cancel: list[Json] = []
        self.findings: list[Json] = []

    def source(self, id: str) -> str:
        return f"tomspecs:{self.bp}#{id}"

    def run(self) -> SpecCandidatesSyncPlan:
        doc = self.doc
        for t in self.todos:
            self.by_ref[t.ref] = t
        for t in self.todos:
            if t.deleted:
                continue
            for member in t.members:
                self.parent_of.setdefault(_member_ref(t, member), t.ref)

        # --- The Blueprint.
        items = self.items()
        stages = [i for i in items if i.kind == _STAGE]
        stage_ids = {s.id for s in stages}
        features = [i for i in items if i.kind == _FEATURE]
        deferred = [i for i in items if i.kind == _DEFERRED]

        # --- What the released releases delivered.
        used: list[str] = []
        delivered_stages: dict[str, str] = {}
        delivered_features: dict[str, str] = {}
        for r in self.releases:
            if r.release.status != "released" or r.release.product != self.product:
                continue
            label = r.label
            used.append(label)
            for s in r.delivery_record.stages_delivered:
                delivered_stages.setdefault(s, label)
            for f in r.delivery_record.feature_status:
                if f.feature is not None and f.status is not None and f.status.lower() == "delivered":
                    delivered_features.setdefault(f.feature, label)
            delivered_items = {
                i.change_item
                for i in r.delivery_record.items
                if i.delivered is True and i.change_item is not None
            }
            for ci in r.change_items:
                if ci.status != "delivered" and ci.id not in delivered_items:
                    continue
                for f in ci.features:
                    delivered_features.setdefault(f, label)
        # What a release in work has in its scope: every feature its delivery
        # record lists with another status than `Not in this release`.
        in_work_features: dict[str, str] = {}
        for r in self.releases:
            if r.release.status != "inWork" or r.release.product != self.product:
                continue
            for f in r.delivery_record.feature_status:
                status = _NOT_LOWER_ALPHA.sub("", (f.status or "").lower())
                if f.feature is not None and status != "" and status != "notinthisrelease":
                    in_work_features.setdefault(f.feature, r.label)

        # --- The dependency changes of the product's releases, by what they
        # name in `neededBy`.
        needs_feature: dict[str, list[_Need]] = {}
        needs_stage: dict[str, list[_Need]] = {}
        needs_deferred: dict[str, list[_Need]] = {}
        for r in self.releases:
            if r.release.status == "withdrawn" or r.release.product != self.product:
                continue
            for dc in r.dependency_changes:
                n = _Need(
                    f"{r.label}#{dc.id}",
                    [g.todo for g in dc.generated if g.todo is not None],
                )
                for x in dc.needed_by_features:
                    needs_feature.setdefault(x, []).append(n)
                for x in dc.needed_by_stages:
                    needs_stage.setdefault(x, []).append(n)
                for x in dc.needed_by_deferred:
                    needs_deferred.setdefault(x, []).append(n)

        # --- The candidates the specification asks for, and why the others
        # are not.
        wanted: list[_Wanted] = []
        not_wanted: dict[str, str] = {}
        stage_titles: dict[str, str] = {}
        included_in: dict[str, str] = {}
        for s in stages:
            stage_titles[s.id] = _first(doc.headline(s.path), self.field(s.path, "name"), s.id)
            for f in split_release_list(self.field(s.path, "includedFeatures")):
                included_in.setdefault(f, s.id)
        for f in features:
            target = _first(self.field(f.path, "targetStage"), included_in.get(f.id))
            if target is None:
                not_wanted[f.id] = "it is no longer in the stage plan"
                continue
            stage_delivered = delivered_stages.get(target)
            feature_delivered = delivered_features.get(f.id)
            if feature_delivered is not None or stage_delivered is not None:
                not_wanted[f.id] = f"it was delivered by {_first(feature_delivered, stage_delivered)}"
                continue
            in_work = in_work_features.get(f.id)
            if in_work is not None:
                not_wanted[f.id] = f"it is in the scope of {in_work}, in work"
                continue
            if target not in stage_ids:
                self.finding(
                    "unknownStage", f"the target stage {target} names no stage of the stage plan", f.id
                )
            wanted.append(
                _Wanted(
                    "feature",
                    f.id,
                    _first(doc.headline(f.path), self.field(f.path, "name"), f.id),
                    self.field(f.path, "featureDescription"),
                    f"stage/{target}",
                    _merged(needs_feature.get(f.id, ()), needs_stage.get(target, ())),
                )
            )
        feature_ids = {f.id for f in features}
        for d in deferred:
            delivered = delivered_features.get(d.id)
            if delivered is not None:
                not_wanted[d.id] = f"it was delivered by {delivered}"
                continue
            text = self.field(d.path, "itemDescription")
            linked = self.field(d.path, "feature")
            if linked is not None and linked not in feature_ids:
                self.finding(
                    "unknownFeature", f"the deferred item names {linked}, no feature of the register", d.id
                )
            elif linked is not None:
                i = next((k for k, w in enumerate(wanted) if w.id == linked), -1)
                if i >= 0:
                    # One candidate: the feature's, carrying the deferred item.
                    w = wanted[i]
                    deferred_text = self.deferred_description(d.path, text)
                    parts: list[str] = []
                    if w.description is not None:
                        parts.append(w.description)
                    if deferred_text is not None:
                        parts.append(f"Deferred item {d.id}: {deferred_text}")
                    wanted[i] = _Wanted(
                        w.kind,
                        w.id,
                        w.title,
                        "\n\n".join(parts),
                        w.group,
                        _merged(w.dependencies, needs_deferred.get(d.id, ())),
                    )
                    not_wanted[d.id] = f"it is the feature {linked}, whose candidate it is"
                    continue
                why = not_wanted.get(linked)
                if why is not None and not why.startswith("it is no longer"):
                    not_wanted[d.id] = f"it is the feature {linked}: {why}"
                    continue
            wanted.append(
                _Wanted(
                    "deferred",
                    d.id,
                    _first(
                        doc.headline(d.path),
                        None if text is None else text.split("\n")[0].strip(),
                        d.id,
                    ),
                    self.deferred_description(d.path, text),
                    "deferred",
                    list(needs_deferred.get(d.id, ())),
                )
            )
        deferred_list_id = deferred[0].list_id if deferred else None

        # --- The todos the sync owns: this product's, filed from a Blueprint.
        owned: dict[str, list[SpecDepTodo]] = {}
        for t in self.todos:
            if t.deleted or t.quest != self.quest or t.product != self.product:
                continue
            id = self.fragment_of(t.source)
            if id is None:
                continue
            owned.setdefault(id, []).append(t)
        for lst in owned.values():
            lst.sort(key=lambda x: x.ref)

        candidates_group: Optional[str] = None
        for t in sorted(self.todos, key=lambda x: x.ref):
            if t.deleted or t.group_kind != "candidates" or t.product != self.product:
                continue
            if (t.status or "") in K_CANDIDATE_CLOSED_STATUSES:
                continue
            candidates_group = t.ref
            break

        def find(id: str) -> tuple[Optional[SpecDepTodo], bool]:
            live: Optional[SpecDepTodo] = None
            taken = False
            for t in owned.get(id, []):
                if t.status == "cancelled":
                    continue
                if self.is_taken(t) or t.status == "completed":
                    taken = True
                    continue
                if live is None:
                    live = t
                else:
                    self.finding(
                        "duplicateCandidate",
                        f"{t.ref} is a second candidate of {id} beside {live.ref}; "
                        f"only {live.ref} is kept level",
                        id,
                        t.ref,
                    )
            return (None if taken else live), taken

        # --- The groups.
        group_refs: dict[str, str] = {}
        groups_needed: list[str] = []
        managed: list[tuple[_Wanted, Optional[SpecDepTodo]]] = []
        for w in wanted:
            live, taken = find(w.id)
            if taken:
                continue
            managed.append((w, live))
            if w.group not in groups_needed:
                groups_needed.append(w.group)
        candidates_key = candidates_group if candidates_group is not None else "candidates"
        if candidates_group is None and managed:
            self.ensure_groups.append(
                {
                    "key": "candidates",
                    "kind": "candidates",
                    "quest": self.quest,
                    "file": self.file,
                    "stem": self.stem,
                    "title": f"Candidates of {self.product}",
                    "product": self.product,
                }
            )
        ordered_groups: list[str] = (
            [f"stage/{s.id}" for s in stages if f"stage/{s.id}" in groups_needed]
            + [g for g in groups_needed if g.startswith("stage/") and g[6:] not in stage_ids]
            + (["deferred"] if "deferred" in groups_needed else [])
        )
        for key in ordered_groups:
            is_deferred = key == "deferred"
            id = deferred_list_id if is_deferred else key[6:]
            title = "Deferred features" if is_deferred else f"Stage {stage_titles.get(id, id)}"
            description = (
                "The deferred features of the Solution Blueprint."
                if is_deferred
                else f"The open features of stage {id} of the Solution Blueprint."
            )
            live, _ = find(id)
            if live is not None:
                group_refs[key] = live.ref
                self.update_todo(
                    live, {"title": title, "description": description, "source": self.source(id)}, id
                )
                if self.parent_of.get(live.ref) != candidates_group:
                    self.move_todo(live, candidates_key, id)
                continue
            group_refs[key] = key
            self.ensure_groups.append(
                {
                    "key": key,
                    "kind": "deferred" if is_deferred else "stage",
                    "quest": self.quest,
                    "file": self.file,
                    "stem": self.stem,
                    "title": title,
                    "description": description,
                    "source": self.source(id),
                    "product": self.product,
                    "group": candidates_key,
                }
            )

        # --- The candidates.
        for w, live in managed:
            blockers = self.blockers(w)
            group = group_refs[w.group]
            if live is None:
                entry: Json = {
                    "key": f"{w.kind}/{w.id}",
                    "kind": w.kind,
                    "item": w.id,
                    "quest": self.quest,
                    "file": self.file,
                    "stem": self.stem,
                    "title": w.title,
                }
                if w.description is not None:
                    entry["description"] = w.description
                entry.update(
                    {
                        "source": self.source(w.id),
                        "product": self.product,
                        "category": K_CANDIDATE_CATEGORY_FEATURE,
                        "group": group,
                        "status": "not-started" if not blockers else "blocked",
                    }
                )
                if blockers:
                    entry["blocked_by"] = blockers
                entry["processes"] = [
                    {"process": K_CANDIDATE_FLOW, "owner": self.product, "status": K_CANDIDATE_FLOW_ACCEPTED}
                ]
                self.create.append(entry)
                continue
            fields: Json = {"title": w.title, "description": w.description, "source": self.source(w.id)}
            had = sorted(self.local(b) for b in live.blocked_by)
            if had != blockers:
                fields["blocked_by"] = blockers
            if blockers and live.status == "not-started":
                fields["status"] = "blocked"
            elif not blockers and live.status == "blocked":
                fields["status"] = "not-started"
            self.update_todo(live, fields, w.id)
            if self.parent_of.get(live.ref) != group:
                self.move_todo(live, group, w.id)

        # --- What the specification no longer asks for.
        wanted_ids = {w.id for w, _ in managed} | {
            deferred_list_id if g == "deferred" else g[6:] for g in ordered_groups
        }
        cancelled: set[str] = set()
        left_over: list[SpecDepTodo] = []
        for id, lst in owned.items():
            if id in wanted_ids:
                continue
            for t in lst:
                if self.is_taken(t) or (t.status or "") in K_CANDIDATE_CLOSED_STATUSES:
                    continue
                if t.status == "group":
                    left_over.append(t)
                    continue
                cancelled.add(t.ref)
                why = not_wanted.get(id)
                self.cancel.append(
                    {
                        "todo": t.ref,
                        "quest": self.quest,
                        "file": t.file if t.file is not None else self.file,
                        "source": t.source,
                        "kind": "candidate",
                        "item": id,
                        "note": (
                            f"Cancelled by the candidates sync: {why}."
                            if why is not None
                            else "Cancelled by the candidates sync: it was removed from the specification."
                        ),
                    }
                )
        for g in left_over:
            if any(self._open_member(_member_ref(g, m), cancelled) for m in g.members):
                continue
            id = self.fragment_of(g.source)
            self.cancel.append(
                {
                    "todo": g.ref,
                    "quest": self.quest,
                    "file": g.file if g.file is not None else self.file,
                    "source": g.source,
                    "kind": "group",
                    "item": id,
                    "note": f"Cancelled by the candidates sync: no open feature of {id} is left.",
                }
            )

        self.update.sort(key=lambda x: str(x["todo"]))
        self.move.sort(key=lambda x: str(x["todo"]))
        self.cancel.sort(key=lambda x: str(x["todo"]))
        return SpecCandidatesSyncPlan(
            quest=self.quest,
            product=self.product,
            blueprint=self.bp,
            id_stem=self.stem,
            candidates_group=candidates_group,
            releases=used,
            ensure_groups=self.ensure_groups,
            create=self.create,
            update=self.update,
            move=self.move,
            cancel=self.cancel,
            findings=self.findings,
        )

    def _open_member(self, m: str, cancelled: set[str]) -> bool:
        if m in cancelled:
            return False
        if any(x["todo"] == m for x in self.move):
            return False
        t = self.by_ref.get(m)
        return t is not None and not t.deleted and (t.status or "") not in K_CANDIDATE_CLOSED_STATUSES

    def items(self) -> list[_Item]:
        """The feature register, stage plan and deferred list of the
        Blueprint root, in document order."""
        refl = SpecReflection(self.model)
        out: list[_Item] = []
        for list_path in sorted(self.doc.list_paths):
            # The Blueprint's own lists; a file holding another root too (a
            # detail document's copy) never doubles a feature.
            if not list_path.startswith(f"{K_BLUEPRINT_ROOT_SECTION_ID}/"):
                continue
            res = refl.resolve(list_path)
            field = res.field if res is not None else None
            items = self.doc.list_items(list_path)
            list_id = list_path.split("/")[-1]
            for i, item in enumerate(items):
                r = refl.resolve(item)
                kind = r.target_class.section_id if r is not None and r.target_class is not None else None
                if kind not in (_FEATURE, _STAGE, _DEFERRED):
                    continue
                id = effective_list_item_section_id(
                    self.doc.item_section_id(item),
                    field.section_id_pattern if field is not None else None,
                    i + 1,
                    field.name if field is not None else list_id,
                )
                out.append(_Item(kind, id, item, list_id))
        return out

    def field(self, item: str, name: str) -> Optional[str]:
        """The first non-empty value of the form field *name* in a form of
        the item."""
        prefix = f"{item}/"
        forms = sorted(
            f
            for f in self.doc.form_paths
            if f.startswith(prefix)
            and not any(_LIST_ITEM_SEGMENT.search(s) for s in f[len(prefix):].split("/"))
        )
        for f in forms:
            v = self.doc.form_field(f, name)
            if v is not None:
                v = v.strip()
                if v != "":
                    return v
        return None

    def deferred_description(self, path: str, text: Optional[str]) -> Optional[str]:
        lines: list[str] = []
        if text is not None:
            lines.append(text)
        phase = self.field(path, "targetPhase")
        if phase is not None:
            lines.append(f"Target phase: {phase}")
        reason = self.field(path, "deferralReason")
        if reason is not None:
            lines.append(f"Deferral reason: {reason}")
        return "\n\n".join(lines) if lines else None

    def blockers(self, w: _Wanted) -> list[str]:
        """The open generated todos of the dependency changes that need *w*,
        as ``blocked_by`` names them; an entry no todo was filed for yet is a
        finding. A generated todo the snapshot does not hold blocks nothing
        (the dependency check reports it)."""
        out: set[str] = set()
        for dep in w.dependencies:
            if not dep.todos:
                self.finding(
                    "unfiledDependency",
                    f"the dependency change {dep.label} has no generated todo yet",
                    w.id,
                )
                continue
            for ref in dep.todos:
                t = self.by_ref.get(ref)
                if t is None or t.deleted:
                    continue
                if (t.status or "") in K_CANDIDATE_CLOSED_STATUSES:
                    continue
                out.add(self.local(t.ref))
        return sorted(out)

    def local(self, ref: str) -> str:
        prefix = f"{self.quest}/"
        return ref[len(prefix):] if ref.startswith(prefix) else ref

    def is_taken(self, t: SpecDepTodo) -> bool:
        seen: set[str] = set()
        at: Optional[SpecDepTodo] = t
        while at is not None and at.ref not in seen:
            seen.add(at.ref)
            if at.change_item is not None:
                return True
            parent = self.parent_of.get(at.ref)
            at = None if parent is None else self.by_ref.get(parent)
        return False

    def fragment_of(self, source: Optional[str]) -> Optional[str]:
        if source is None or not source.startswith("tomspecs:"):
            return None
        hash_at = source.rfind("#")
        if hash_at < 0:
            return None
        id = source[hash_at + 1:]
        return None if id == "" or _DEP_ENTRY.match(id) else id

    def update_todo(self, t: SpecDepTodo, wanted_fields: Json, id: str) -> None:
        had_of = {"title": t.title, "description": t.description, "source": t.source, "status": t.status}
        changed: Json = {}
        for key, value in wanted_fields.items():
            if key in ("blocked_by", "status") or had_of.get(key) != value:
                changed[key] = value
        if not changed:
            return
        self.update.append(
            {
                "todo": t.ref,
                "quest": self.quest,
                "file": t.file if t.file is not None else self.file,
                "source": self.source(id),
                "item": id,
                "fields": changed,
            }
        )

    def move_todo(self, t: SpecDepTodo, to: str, id: str) -> None:
        self.move.append(
            {
                "todo": t.ref,
                "quest": self.quest,
                "file": t.file if t.file is not None else self.file,
                "source": self.source(id),
                "item": id,
                "from": self.parent_of.get(t.ref),
                "to": to,
            }
        )

    def finding(self, code: str, detail: str, item: Optional[str] = None, todo: Optional[str] = None) -> None:
        f: Json = {"code": code}
        if item is not None:
            f["item"] = item
        if todo is not None:
            f["todo"] = todo
        f["detail"] = detail
        if f in self.findings:
            return
        self.findings.append(f)


def _member_ref(g: SpecDepTodo, m: str) -> str:
    """A member *m* of the group *g* as ``<quest>/<id>``: a todo file names a
    member of the group's own quest by its id alone."""
    return m if "/" in m else f"{g.quest}/{m}"
