"""The release document ``PRM`` (``D14ProductReleaseManagement``) read into one
model with the release's working copy of the Solution Blueprint
(``tom_specs_model_rules.md`` §2.7; ``tom_specs_release_cycles.md``
§RCY-PRM-CHK). A port of
``tom_som_dart_runtime/lib/src/release/spec_release.dart`` (by way of the
TypeScript runtime's ``release/spec_release.ts``).

:meth:`SpecRelease.read` finds the two in a
:class:`~tom_som_runtime.spec_document_set.SpecDocumentSet` and answers typed
views of the ``PRM``'s parts. Every value is read as written — enum values as
their names (``inWork``, ``fDefect``), dates as their text — so a view says
what the document holds and the checks (``release_checks``) say what is wrong
with it. Navigation follows the model's member names, so the views read any
model that declares the ``PRM``'s classes.
"""

from __future__ import annotations

import math
from typing import Any, Optional

from ..spec_embedded import SpecEmbeddedException, embedded
from ..spec_meta_bridge import build_som_meta_tree
from ..spec_section_id import effective_list_item_section_id

#: The section id of the release document's root.
K_PRM_ROOT_SECTION_ID = "PRM"

#: The section id of the Solution Blueprint's root.
K_BLUEPRINT_ROOT_SECTION_ID = "SBP"


class _View:
    """A view of one part of the ``PRM``: its fields set from keyword
    arguments, each absent one ``None`` (a list ``[]``)."""

    _FIELDS: tuple[str, ...] = ()
    _LISTS: tuple[str, ...] = ()

    def __init__(self, **kw: Any) -> None:
        for f in self._FIELDS:
            setattr(self, f, kw.pop(f, [] if f in self._LISTS else None))
        if kw:
            raise TypeError(f"unknown fields {sorted(kw)}")


class SpecReleasePart(_View):
    """The ``REL`` part: the release this document records."""

    _FIELDS = (
        "path", "product", "version", "kind", "line", "release_path", "status",
        "base", "planned_start", "actual_start", "planned_release",
        "actual_release", "tag", "next_review", "taken_in", "replays",
        "owed_replays",
    )
    _LISTS = ("taken_in", "replays", "owed_replays")

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form (every key, ``None`` when absent)."""
        return {
            "path": self.path,
            "product": self.product,
            "version": self.version,
            "kind": self.kind,
            "line": self.line,
            "releasePath": self.release_path,
            "status": self.status,
            "base": self.base,
            "plannedStart": self.planned_start,
            "actualStart": self.actual_start,
            "plannedRelease": self.planned_release,
            "actualRelease": self.actual_release,
            "tag": self.tag,
            "nextReview": self.next_review,
            "takenIn": [t.to_json() for t in self.taken_in],
            "replays": [r.to_json() for r in self.replays],
            "owedReplays": [o.to_json() for o in self.owed_replays],
        }


class SpecTakenInRelease(_View):
    """A release of another line taken in (``TAKREL``)."""

    _FIELDS = ("path", "id", "version", "date")

    def to_json(self) -> dict[str, Any]:
        return {"path": self.path, "id": self.id, "version": self.version, "date": self.date}


class SpecReplayedRelease(_View):
    """A release whose change items this release replays (``REPREL``)."""

    _FIELDS = ("path", "id", "version")

    def to_json(self) -> dict[str, Any]:
        return {"path": self.path, "id": self.id, "version": self.version}


class SpecOwedReplay(_View):
    """A release of another line this release owes a replay of
    (``OWEREP``)."""

    _FIELDS = ("path", "id", "version", "date")

    def to_json(self) -> dict[str, Any]:
        return {"path": self.path, "id": self.id, "version": self.version, "date": self.date}


class SpecChangeItem(_View):
    """One change item of the change set (``CHI``), ``CHI-ITEM-<n>``."""

    _FIELDS = (
        "path", "id", "title", "category", "todo", "source", "status",
        "status_reason", "replaces", "features", "requirements", "stages",
        "intended_effect", "exclusions", "user_visible_outcome", "defect",
    )
    _LISTS = ("features", "requirements", "stages")

    @property
    def form_path(self) -> str:
        """The path of the item's form."""
        return f"{self.path}/content"

    def to_json(self) -> dict[str, Any]:
        return {
            "path": self.path,
            "id": self.id,
            "title": self.title,
            "category": self.category,
            "todo": self.todo,
            "source": self.source,
            "features": self.features,
            "requirements": self.requirements,
            "stages": self.stages,
            "status": self.status,
            "statusReason": self.status_reason,
            "replaces": self.replaces,
            "intendedEffect": self.intended_effect,
            "exclusions": self.exclusions,
            "userVisibleOutcome": self.user_visible_outcome,
            "defect": None if self.defect is None else self.defect.to_json(),
        }


class SpecDefectDetail(_View):
    """The defect detail of a category F item (``DEFDET``)."""

    _FIELDS = (
        "path", "root_cause", "escape_note", "clarifications",
        "regression_tests", "evidence", "same_gap_elsewhere",
    )
    _LISTS = ("clarifications", "regression_tests", "evidence", "same_gap_elsewhere")

    @property
    def form_path(self) -> str:
        """The path of the detail's form."""
        return f"{self.path}/content"

    def to_json(self) -> dict[str, Any]:
        return {
            "path": self.path,
            "rootCause": self.root_cause,
            "clarifications": self.clarifications,
            "regressionTests": self.regression_tests,
            "escapeNote": self.escape_note,
            "evidence": [e.to_json() for e in self.evidence],
            "sameGapElsewhere": [g.to_json() for g in self.same_gap_elsewhere],
        }


class SpecEvidenceRun(_View):
    """One red-green run (``EVIRUN``)."""

    _FIELDS = ("path", "id", "side", "commit", "date", "result", "record")

    def to_json(self) -> dict[str, Any]:
        return {
            "path": self.path,
            "id": self.id,
            "side": self.side,
            "commit": self.commit,
            "date": self.date,
            "result": self.result,
            "record": self.record,
        }


class SpecGapClosure(_View):
    """Another place with the same gap (``GAPCLO``)."""

    _FIELDS = ("path", "id", "place", "closed_by")

    def to_json(self) -> dict[str, Any]:
        return {"path": self.path, "id": self.id, "place": self.place, "closedBy": self.closed_by}


class SpecProvider(_View):
    """A provider of the release (``PRV``), ``PRV-PROV-<n>``."""

    _FIELDS = (
        "path", "id", "name", "kind", "quest", "repository",
        "fork_or_organisation", "spec_root", "flow",
    )

    def to_json(self) -> dict[str, Any]:
        return {
            "path": self.path,
            "id": self.id,
            "name": self.name,
            "kind": self.kind,
            "quest": self.quest,
            "repository": self.repository,
            "forkOrOrganisation": self.fork_or_organisation,
            "specRoot": self.spec_root,
            "flow": self.flow,
        }


class SpecGeneratedTodo(_View):
    """A todo a dependency update filed for a dependency change
    (``spec.generated``)."""

    _FIELDS = ("todo", "flow", "flow_status", "status")

    def to_json(self) -> dict[str, Any]:
        return {
            "todo": self.todo,
            "flow": self.flow,
            "flowStatus": self.flow_status,
            "status": self.status,
        }


class SpecDependencyChange(_View):
    """One dependency change (an entry of ``DEPCH``, ``DEP-<n>``): a todo of
    item type ``dependency-change`` with the specification's fields under
    ``spec``."""

    _FIELDS = (
        "path", "id", "title", "status", "due", "provider", "form", "interface",
        "needed_by_change_items", "needed_by_features", "needed_by_stages",
        "needed_by_deferred", "by_contract", "by_implementation", "needed_by_release", "state",
        "planned_availability", "provider_release", "provider_release_status",
        "change_items", "generated", "entry",
    )
    _LISTS = (
        "needed_by_change_items", "needed_by_features", "needed_by_stages",
        "needed_by_deferred", "change_items", "generated",
    )

    def __init__(self, **kw: Any) -> None:
        super().__init__(**kw)
        if self.entry is None:
            self.entry = {}

    @property
    def address(self) -> str:
        """The entry's address, ``<path>#DEP-<n>``."""
        return f"{self.path}#{self.id}"

    @property
    def needed_by_product(self) -> Optional[str]:
        """The product :attr:`needed_by_release` names, or ``None`` when it
        names a version alone (this product) or nothing."""
        named = self.needed_by_release
        if named is None:
            return None
        at = named.find("@")
        return None if at < 0 else named[:at]

    @property
    def needed_by_version(self) -> Optional[str]:
        """The version :attr:`needed_by_release` names, or ``None`` without
        one."""
        named = self.needed_by_release
        if named is None:
            return None
        return named[named.find("@") + 1:]

    def needed_by_other_release(self, version: Optional[str]) -> bool:
        """Whether the entry is needed by a release other than *version*: it
        names one in :attr:`needed_by_release` and that is not *version*."""
        v = self.needed_by_version
        return v is not None and len(v) > 0 and v != version

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form (without the parsed entry)."""
        return {
            "id": self.id,
            "title": self.title,
            "status": self.status,
            "due": self.due,
            "provider": self.provider,
            "form": self.form,
            "interface": self.interface,
            "neededBy": {
                "changeItems": self.needed_by_change_items,
                "features": self.needed_by_features,
                "stages": self.needed_by_stages,
                "deferred": self.needed_by_deferred,
                "byContract": self.by_contract,
                "byImplementation": self.by_implementation,
                "release": self.needed_by_release,
            },
            "state": self.state,
            "plannedAvailability": self.planned_availability,
            "providerRelease": self.provider_release,
            "providerReleaseStatus": self.provider_release_status,
            "changeItems": self.change_items,
            "generated": [g.to_json() for g in self.generated],
        }


class SpecSyncPoint(_View):
    """A synchronization point (``SYNPOI``), ``SYNPOI-SYNC-<n>``."""

    _FIELDS = (
        "path", "id", "partner_product", "partner_release", "position", "state",
        "agreed_date", "decision", "shared_sections", "shared_sections_path",
    )
    _LISTS = ("shared_sections",)

    def to_json(self) -> dict[str, Any]:
        return {
            "path": self.path,
            "id": self.id,
            "partnerProduct": self.partner_product,
            "partnerRelease": self.partner_release,
            "position": self.position,
            "state": self.state,
            "agreedDate": self.agreed_date,
            "decision": self.decision,
            "sharedSections": self.shared_sections,
        }


class SpecDeliveredItem(_View):
    """One change item's delivery (``DELITE``). The flags are ``None`` when
    not written (or not ``true`` / ``false``)."""

    _FIELDS = (
        "path", "id", "change_item", "delivered", "released",
        "acceptance_passed", "dependencies_in_production", "enabled_for_users",
        "documentation_updated",
    )

    @property
    def conditions(self) -> dict[str, Optional[bool]]:
        """The five conditions by field name, in the model's order."""
        return {
            "released": self.released,
            "acceptancePassed": self.acceptance_passed,
            "dependenciesInProduction": self.dependencies_in_production,
            "enabledForUsers": self.enabled_for_users,
            "documentationUpdated": self.documentation_updated,
        }

    def to_json(self) -> dict[str, Any]:
        out: dict[str, Any] = {
            "path": self.path,
            "id": self.id,
            "changeItem": self.change_item,
            "delivered": self.delivered,
        }
        out.update(self.conditions)
        return out


class SpecSwitchedOffFeature(_View):
    """A feature switched off after a late slip (``SWOFEA``)."""

    _FIELDS = ("path", "id", "feature", "dependency")

    def to_json(self) -> dict[str, Any]:
        return {
            "path": self.path,
            "id": self.id,
            "feature": self.feature,
            "dependency": self.dependency,
        }


class SpecFeatureStatus(_View):
    """A feature's delivery status in the release (``FEDLST``)."""

    _FIELDS = ("path", "id", "feature", "status")

    def to_json(self) -> dict[str, Any]:
        return {"path": self.path, "id": self.id, "feature": self.feature, "status": self.status}


class SpecDeliveryRecord(_View):
    """The delivery record (``DLR``), written at the release."""

    _FIELDS = (
        "path", "present", "stages_delivered", "change_report", "items",
        "switched_off", "feature_status",
    )
    _LISTS = ("stages_delivered", "items", "switched_off", "feature_status")

    def __init__(self, **kw: Any) -> None:
        super().__init__(**kw)
        if self.present is None:
            self.present = False

    @property
    def form_path(self) -> str:
        """The path of the record's form."""
        return f"{self.path}/content"

    def to_json(self) -> dict[str, Any]:
        return {
            "path": self.path,
            "present": self.present,
            "stagesDelivered": self.stages_delivered,
            "changeReport": self.change_report,
            "items": [i.to_json() for i in self.items],
            "switchedOff": [s.to_json() for s in self.switched_off],
            "featureStatus": [f.to_json() for f in self.feature_status],
        }


class SpecRelease:
    """A release's ``PRM`` read with its set: the release, its change set,
    its providers, dependency changes, synchronization points, impact set
    reference and delivery record."""

    def __init__(self, **p: Any) -> None:
        """Builds a release; :meth:`SpecRelease.read` is the way in."""
        self.set = p["set"]
        self.prm_name: str = p["prm_name"]
        self.prm = p["prm"]
        self.blueprint_name: Optional[str] = p["blueprint_name"]
        self.release: SpecReleasePart = p["release"]
        self.change_items: tuple[SpecChangeItem, ...] = p["change_items"]
        self.change_set_path: str = p["change_set_path"]
        self.providers: tuple[SpecProvider, ...] = p["providers"]
        self.dependency_changes: tuple[SpecDependencyChange, ...] = p["dependency_changes"]
        self.dependency_changes_path: str = p["dependency_changes_path"]
        self.dependency_changes_error: Optional[str] = p["dependency_changes_error"]
        self.sync_points: tuple[SpecSyncPoint, ...] = p["sync_points"]
        self.impact_set_path: str = p["impact_set_path"]
        self.impact_set: Optional[str] = p["impact_set"]
        self.delivery_record: SpecDeliveryRecord = p["delivery_record"]

    @property
    def blueprint(self) -> Any:
        """The Blueprint document, or ``None``."""
        return None if self.blueprint_name is None else self.set.get(self.blueprint_name)

    def item(self, id: str) -> Optional[SpecChangeItem]:
        """The change item *id* (``CHI-ITEM-<n>``), or ``None``."""
        for i in self.change_items:
            if i.id == id:
                return i
        return None

    @property
    def label(self) -> str:
        """``<product>@<version>``, the release's name in a product's line."""
        product = "?" if self.release.product is None else self.release.product
        version = "?" if self.release.version is None else self.release.version
        return f"{product}@{version}"

    @staticmethod
    def read(doc_set: Any) -> Optional["SpecRelease"]:
        """Reads the release of *doc_set*: its ``PRM`` document (root section
        id ``PRM``) and its Blueprint (``SBP``, ``None`` when absent). A set
        without a ``PRM`` answers ``None``."""
        prm_name = doc_set.name_of(K_PRM_ROOT_SECTION_ID)
        if prm_name is None:
            return None
        prm = doc_set.get(prm_name)
        root_type = doc_set.root_of(prm_name)
        tree = build_som_meta_tree(doc_set.model, root_type)
        return _Reader(doc_set, prm_name, prm, tree).read()

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form the corpus compares."""
        return {
            "prm": self.prm_name,
            "blueprint": self.blueprint_name,
            "release": self.release.to_json(),
            "changeSet": self.change_set_path,
            "changeItems": [i.to_json() for i in self.change_items],
            "providers": [p.to_json() for p in self.providers],
            "dependencyChanges": [d.to_json() for d in self.dependency_changes],
            "dependencyChangesError": self.dependency_changes_error,
            "syncPoints": [s.to_json() for s in self.sync_points],
            "impactSet": self.impact_set,
            "deliveryRecord": self.delivery_record.to_json(),
        }


def split_release_list(value: Optional[str]) -> list[str]:
    """A comma-separated value as its items, trimmed, empty ones dropped."""
    out: list[str] = []
    for s in (value or "").split(","):
        t = s.strip()
        if t != "":
            out.append(t)
    return out


class _Reader:
    def __init__(self, doc_set: Any, prm_name: str, doc: Any, tree: Any) -> None:
        self.set = doc_set
        self.prm_name = prm_name
        self.doc = doc
        self.tree = tree

    def read(self) -> SpecRelease:
        doc = self.doc
        root = self.tree.root
        root_path = root.segment

        def f(m: dict[str, Optional[str]], k: str) -> Optional[str]:
            return m.get(k)

        rel = root.child_by_member("release")
        rel_path = _join(root_path, rel)
        rel_form = self._form(rel_path, rel)
        release = SpecReleasePart(
            path=f"{rel_path}/content",
            product=f(rel_form, "product"),
            version=f(rel_form, "version"),
            kind=f(rel_form, "kind"),
            line=f(rel_form, "line"),
            release_path=f(rel_form, "path"),
            status=f(rel_form, "status"),
            base=f(rel_form, "base"),
            planned_start=f(rel_form, "plannedStart"),
            actual_start=f(rel_form, "actualStart"),
            planned_release=f(rel_form, "plannedRelease"),
            actual_release=f(rel_form, "actualRelease"),
            tag=f(rel_form, "tag"),
            next_review=f(rel_form, "nextReview"),
            taken_in=[
                SpecTakenInRelease(path=p, id=id, version=f(v, "version"), date=f(v, "date"))
                for p, id, v in self._items(rel_path, rel, "takenIn")
            ],
            replays=[
                SpecReplayedRelease(path=p, id=id, version=f(v, "version"))
                for p, id, v in self._items(rel_path, rel, "replays")
            ],
            owed_replays=[
                SpecOwedReplay(path=p, id=id, version=f(v, "version"), date=f(v, "date"))
                for p, id, v in self._items(rel_path, rel, "owedReplays")
            ],
        )

        change_set = root.child_by_member("changeSet")
        change_items: list[SpecChangeItem] = []
        for p, id, v in self._items(root_path, root, "changeSet"):
            element = change_set.element_node if change_set is not None else None
            defect_node = (
                element.child_by_member("defectDetail") if element is not None else None
            )
            defect_path = _join(p, defect_node)
            defect = None
            if defect_node is not None and doc.has_values_under(defect_path):
                df = self._form(defect_path, defect_node)
                defect = SpecDefectDetail(
                    path=defect_path,
                    root_cause=f(df, "rootCause"),
                    clarifications=split_release_list(f(df, "clarifications")),
                    regression_tests=split_release_list(f(df, "regressionTests")),
                    escape_note=f(df, "escapeNote"),
                    evidence=[
                        SpecEvidenceRun(
                            path=ep,
                            id=eid,
                            side=f(ef, "side"),
                            commit=f(ef, "commit"),
                            date=f(ef, "date"),
                            result=f(ef, "result"),
                            record=f(ef, "path"),
                        )
                        for ep, eid, ef in self._items(defect_path, defect_node, "evidence")
                    ],
                    same_gap_elsewhere=[
                        SpecGapClosure(
                            path=gp, id=gid, place=f(gf, "place"), closed_by=f(gf, "closedBy")
                        )
                        for gp, gid, gf in self._items(
                            defect_path, defect_node, "sameGapElsewhere"
                        )
                    ],
                )
            change_items.append(
                SpecChangeItem(
                    path=p,
                    id=id,
                    title=doc.headline(p),
                    category=f(v, "category"),
                    todo=f(v, "todo"),
                    source=f(v, "source"),
                    features=split_release_list(f(v, "features")),
                    requirements=split_release_list(f(v, "requirements")),
                    stages=split_release_list(f(v, "stages")),
                    status=f(v, "status"),
                    status_reason=f(v, "statusReason"),
                    replaces=f(v, "replaces"),
                    intended_effect=f(v, "intendedEffect"),
                    exclusions=f(v, "exclusions"),
                    user_visible_outcome=f(v, "userVisibleOutcome"),
                    defect=defect,
                )
            )

        providers = [
            SpecProvider(
                path=p,
                id=id,
                name=doc.headline(p),
                kind=f(v, "kind"),
                quest=f(v, "quest"),
                repository=f(v, "repository"),
                fork_or_organisation=f(v, "forkOrOrganisation"),
                spec_root=f(v, "specRoot"),
                flow=f(v, "flow"),
            )
            for p, id, v in self._items(root_path, root, "providers")
        ]

        sync_node = root.child_by_member("synchronizationPoints")
        sync_points: list[SpecSyncPoint] = []
        for p, id, v in self._items(root_path, root, "synchronizationPoints"):
            element = sync_node.element_node if sync_node is not None else None
            shared = element.child_by_member("sharedSections") if element is not None else None
            shared_path = None if shared is None else _join(p, shared)
            sync_points.append(
                SpecSyncPoint(
                    path=p,
                    id=id,
                    partner_product=f(v, "partnerProduct"),
                    partner_release=f(v, "partnerRelease"),
                    position=f(v, "position"),
                    state=f(v, "state"),
                    agreed_date=f(v, "agreedDate"),
                    decision=f(v, "decision"),
                    shared_sections=(
                        []
                        if shared_path is None
                        else split_release_list(doc.form_field(shared_path, "refs"))
                    ),
                    shared_sections_path=shared_path,
                )
            )

        dep_node = root.child_by_member("dependencyChanges")
        dep_path = f"{_join(root_path, dep_node)}/content"
        deps: list[SpecDependencyChange] = []
        dep_error: Optional[str] = None
        try:
            value = embedded(doc, dep_path)
            if isinstance(value, list):
                for e in value:
                    if isinstance(e, dict):
                        deps.append(_dependency_change(dep_path, e))
        except SpecEmbeddedException as e:
            dep_error = e.code

        impact_node = root.child_by_member("impactSet")
        impact_path = f"{_join(root_path, impact_node)}/content"

        dlr_node = root.child_by_member("deliveryRecord")
        dlr_path = _join(root_path, dlr_node)
        dlr_form = self._form(dlr_path, dlr_node)
        delivery_record = SpecDeliveryRecord(
            path=dlr_path,
            present=doc.has_values_under(dlr_path),
            stages_delivered=split_release_list(f(dlr_form, "stagesDelivered")),
            change_report=f(dlr_form, "changeReport"),
            items=[
                SpecDeliveredItem(
                    path=p,
                    id=id,
                    change_item=f(v, "changeItem"),
                    delivered=_bool(f(v, "delivered")),
                    released=_bool(f(v, "released")),
                    acceptance_passed=_bool(f(v, "acceptancePassed")),
                    dependencies_in_production=_bool(f(v, "dependenciesInProduction")),
                    enabled_for_users=_bool(f(v, "enabledForUsers")),
                    documentation_updated=_bool(f(v, "documentationUpdated")),
                )
                for p, id, v in self._items(dlr_path, dlr_node, "items")
            ],
            switched_off=[
                SpecSwitchedOffFeature(
                    path=p, id=id, feature=f(v, "feature"), dependency=f(v, "dependency")
                )
                for p, id, v in self._items(dlr_path, dlr_node, "switchedOff")
            ],
            feature_status=[
                SpecFeatureStatus(path=p, id=id, feature=f(v, "feature"), status=f(v, "status"))
                for p, id, v in self._items(dlr_path, dlr_node, "featureStatus")
            ],
        )

        return SpecRelease(
            set=self.set,
            prm_name=self.prm_name,
            prm=doc,
            blueprint_name=self.set.name_of(K_BLUEPRINT_ROOT_SECTION_ID),
            release=release,
            change_items=tuple(change_items),
            change_set_path=_join(root_path, change_set),
            providers=tuple(providers),
            dependency_changes=tuple(deps),
            dependency_changes_path=dep_path,
            dependency_changes_error=dep_error,
            sync_points=tuple(sync_points),
            impact_set_path=impact_path,
            impact_set=doc.form_field(impact_path, "path"),
            delivery_record=delivery_record,
        )

    def _form(self, path: str, node: Any) -> dict[str, Optional[str]]:
        """The values of the class-level form of the section *node* at *path*
        (its ``content`` form member)."""
        form = node.child_by_member("content") if node is not None else None
        form_path = f"{path}/{form.segment if form is not None else 'content'}"
        out: dict[str, Optional[str]] = {}
        for name in self.doc.form_field_names(form_path):
            out[name] = self.doc.form_field(form_path, name)
        return out

    def _items(
        self, owner_path: str, owner: Any, member: str
    ) -> list[tuple[str, str, dict[str, Optional[str]]]]:
        """The items of the list member *member* of *owner* at *owner_path*:
        (item path, effective id, the values of the item's form)."""
        lst = owner.child_by_member(member) if owner is not None else None
        if lst is None:
            return []
        list_path = _join(owner_path, lst)
        pattern = lst.section_id_pattern
        if pattern is None and lst.element_node is not None:
            pattern = lst.element_node.section_id_pattern
        items = self.doc.list_items(list_path)
        return [
            (
                item,
                effective_list_item_section_id(
                    self.doc.item_section_id(item),
                    pattern,
                    i + 1,
                    lst.member_name or lst.segment,
                ),
                self._form(item, lst.element_node),
            )
            for i, item in enumerate(items)
        ]


def _join(path: str, node: Any) -> str:
    return path if node is None else f"{path}/{node.segment}"


def _bool(v: Optional[str]) -> Optional[bool]:
    return True if v == "true" else False if v == "false" else None


def _scalar_text(v: Any) -> str:
    """A scalar of the parsed YAML as text: a string as it is, a whole number
    without a fraction, ``true`` / ``false`` (Dart's ``_scalarText``)."""
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, float):
        if math.isnan(v):
            return "NaN"
        if math.isinf(v):
            return "Infinity" if v > 0 else "-Infinity"
        if v == math.trunc(v):
            return str(int(v))
        return repr(v)
    return str(v)


def _str(v: Any) -> Optional[str]:
    return None if v is None or isinstance(v, (dict, list)) else _scalar_text(v)


def _strs(v: Any) -> list[str]:
    out: list[str] = []
    if isinstance(v, list):
        for x in v:
            s = _str(x)
            if s is not None:
                out.append(s)
    return out


def _dependency_change(path: str, entry: dict[str, Any]) -> SpecDependencyChange:
    spec_value = entry.get("spec")
    spec = spec_value if isinstance(spec_value, dict) else {}
    needed_value = spec.get("neededBy")
    needed_by = needed_value if isinstance(needed_value, dict) else {}
    generated_value = spec.get("generated")
    generated: list[SpecGeneratedTodo] = []
    if isinstance(generated_value, list):
        for g in generated_value:
            if isinstance(g, dict):
                generated.append(
                    SpecGeneratedTodo(
                        todo=_str(g.get("todo")),
                        flow=_str(g.get("flow")),
                        flow_status=_str(g.get("flowStatus")),
                        status=_str(g.get("status")),
                    )
                )
    return SpecDependencyChange(
        path=path,
        id=_str(entry.get("id")) or "",
        title=_str(entry.get("title")),
        status=_str(entry.get("status")),
        due=_str(entry.get("due")),
        provider=_str(spec.get("provider")),
        form=_str(spec.get("form")),
        interface=_str(spec.get("interface")),
        needed_by_change_items=_strs(needed_by.get("changeItems")),
        needed_by_features=_strs(needed_by.get("features")),
        needed_by_stages=_strs(needed_by.get("stages")),
        needed_by_deferred=_strs(needed_by.get("deferred")),
        by_contract=_str(needed_by.get("byContract")),
        by_implementation=_str(needed_by.get("byImplementation")),
        needed_by_release=_str(needed_by.get("release")),
        state=_str(spec.get("state")),
        planned_availability=_str(spec.get("plannedAvailability")),
        provider_release=_str(spec.get("providerRelease")),
        provider_release_status=_str(spec.get("providerReleaseStatus")),
        change_items=_strs(spec.get("changeItems")),
        generated=generated,
        entry={str(k): v for k, v in entry.items()},
    )
