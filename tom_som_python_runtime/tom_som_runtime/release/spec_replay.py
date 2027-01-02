"""A replay: another line's released release run again as a new patch
release, once the release that receives it is past Phase 3
(``tom_specs_release_cycles.md`` §RCY-PAR-REP): :func:`replay`, and the debt
recorded before it (:func:`owe_replay`, :func:`owed_replay_states`). A port
of ``tom_som_dart_runtime/lib/src/release/spec_replay.dart`` (by way of the
TypeScript runtime's ``release/spec_replay.ts``).

It writes the release part's lists through the take-in's helpers.
"""

from __future__ import annotations

import re
from typing import Any, Iterable, Optional, Sequence

from ..spec_document import SpecDocument
from ..spec_document_set import SpecDocumentSetError
from .spec_change_marks import spec_release_of_prm
from .spec_release import SpecOwedReplay, SpecRelease
from .spec_release_checks import K_LEFT_ITEM_STATUSES, release_category_condition
from .spec_release_folder import SpecReleaseFolder, SpecReleaseFolderBase, create_release_folder
from .spec_take_in import add_release_entry, take_in_flows_forward


class SpecReplayRefusalCode:
    """Why :func:`replay` or :func:`owe_replay` refuses."""

    PRM_INVALID = "prmInvalid"
    NOT_RELEASED = "notReleased"
    PRODUCT_MISMATCH = "productMismatch"
    ALREADY_TAKEN_IN = "alreadyTakenIn"
    WRONG_DIRECTION = "wrongDirection"
    UNKNOWN_ITEM = "unknownItem"
    NOTHING_TO_REPLAY = "nothingToReplay"
    KIND_REFUSES_CATEGORY = "kindRefusesCategory"
    NOT_IN_WORK = "notInWork"

    VALUES = (
        "prmInvalid", "notReleased", "productMismatch", "alreadyTakenIn",
        "wrongDirection", "unknownItem", "nothingToReplay",
        "kindRefusesCategory", "notInWork",
    )


class SpecReplayRefusal(Exception):
    """A refused replay: nothing is written."""

    def __init__(self, code: str, message: str, concerns: Optional[str] = None) -> None:
        super().__init__(message)
        #: Why.
        self.code = code
        #: The message.
        self.message = message
        #: What it concerns, when one thing: a version, a change item.
        self.concerns = concerns

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"code": self.code, "concerns": self.concerns, "message": self.message}

    def __str__(self) -> str:
        return f"{self.code}: {self.message}"


class SpecReplayedItem:
    """One item set up by a replay."""

    def __init__(
        self,
        *,
        item: str,
        replaces: str,
        title: Optional[str] = None,
        category: Optional[str] = None,
    ) -> None:
        #: The new item's id in the replay's change set.
        self.item = item
        #: The item it replays, ``<version>:CHI-ITEM-<n>``.
        self.replaces = replaces
        self.title = title
        self.category = category

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"item": self.item, "replaces": self.replaces, "title": self.title, "category": self.category}


class SpecReplayResult:
    """What :func:`replay` sets up: the new patch release folder, its
    ``PRM`` holding the replayed items and the version in its ``replays``."""

    def __init__(self, *, folder: SpecReleaseFolder, replayed: str, items: Sequence[SpecReplayedItem]) -> None:
        self.folder = folder
        #: The version replayed.
        self.replayed = replayed
        #: The items set up, in the replayed release's order.
        self.items = list(items)

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form (without the documents)."""
        return {
            "folder": self.folder.to_json(),
            "replayed": self.replayed,
            "items": [i.to_json() for i in self.items],
        }


class SpecOweReplayResult:
    """What :func:`owe_replay` records."""

    def __init__(self, *, prm: SpecDocument, version: str, entry: str, already_owed: bool) -> None:
        #: The release document with the owed replay recorded.
        self.prm = prm
        #: The version owed a replay.
        self.version = version
        #: The entry's id (``OWEREP-OWED-<n>``).
        self.entry = entry
        #: Whether the debt was recorded already.
        self.already_owed = already_owed

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form (without the document)."""
        return {"version": self.version, "entry": self.entry, "alreadyOwed": self.already_owed}


class SpecOwedReplayState:
    """An owed replay and whether it is settled."""

    def __init__(self, owed: SpecOwedReplay, settled_by: Sequence[str]) -> None:
        #: The entry recording the debt.
        self.owed = owed
        #: The release documents of the product whose ``replays`` name the
        #: version, in the order given; empty while it is open.
        self.settled_by = list(settled_by)

    @property
    def settled(self) -> bool:
        """Whether some release document of the product replays the
        version."""
        return len(self.settled_by) > 0

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"owed": self.owed.to_json(), "settled": self.settled, "settledBy": list(self.settled_by)}


_ITEM_ID = re.compile(r"CHI-ITEM-([1-9][0-9]*)")


def replay(
    model: Any,
    *,
    items: SpecDocument,
    onto: SpecReleaseFolderBase,
    version: str,
    line: Optional[str] = None,
    select: Optional[Sequence[str]] = None,
    releases: Sequence[SpecRelease] = (),
    prm_name: Optional[str] = None,
    schemas: Any = None,
    date: Optional[str] = None,
    author: Optional[str] = None,
) -> SpecReplayResult:
    """Sets up a replay of the released release *items* as a new patch
    release on the released release *onto* (``tom_specs_release_cycles.md``
    §RCY-PAR-REP): the release folder :func:`create_release_folder` creates
    from *onto*, whose change set gets one ``proposed`` item per replayed
    item (``replaces: <version>:<item>``), and the version in its
    ``replays``. Refused (:class:`SpecReplayRefusal`) and the release
    folder's refusals."""
    frm = _release_of(model, items, "the replayed release")
    into = _release_of(model, onto.prm, "the release replayed onto")
    _check_receives(frm, into, "replayed onto")
    if into.release.status != "released":
        raise SpecReplayRefusal(
            SpecReplayRefusalCode.NOT_RELEASED,
            f"the release replayed onto {into.label} is "
            f"{into.release.status if into.release.status is not None else 'without a status'}, "
            "not released; a replay is set up on a released release",
            into.release.version,
        )

    from_version = frm.release.version
    replayable = [i for i in frm.change_items if i.status not in K_LEFT_ITEM_STATUSES]
    if select is None:
        chosen = list(replayable)
    else:
        chosen = []
        for id_ in select:
            item = next((i for i in replayable if i.id == id_), None)
            if item is None:
                dropped = any(i.id == id_ for i in frm.change_items)
                raise SpecReplayRefusal(
                    SpecReplayRefusalCode.UNKNOWN_ITEM,
                    f"{id_} is no item {frm.label} delivered{' (dropped or moved)' if dropped else ''}",
                    id_,
                )
            if item not in chosen:
                chosen.append(item)
    if not chosen:
        raise SpecReplayRefusal(
            SpecReplayRefusalCode.NOTHING_TO_REPLAY,
            f"{frm.label} has no item to replay",
            from_version,
        )
    for i in chosen:
        if release_category_condition("patch", i.category or "") is None:
            raise SpecReplayRefusal(
                SpecReplayRefusalCode.KIND_REFUSES_CATEGORY,
                f"a patch release takes no {i.category if i.category is not None else 'uncategorised'} item: "
                f"{from_version}:{i.id} is planned by hand",
                f"{from_version}:{i.id}",
            )

    folder = create_release_folder(
        model,
        product=into.release.product,
        version=version,
        kind="patch",
        line=line if line is not None else into.release.line,
        base=onto,
        releases=releases,
        prm_name=prm_name,
        schemas=schemas,
        date=date,
        author=author,
    )

    prm = folder.prm
    fresh = _release_of(model, prm, "the new release")
    set_up: list[SpecReplayedItem] = []
    n = 0
    for i in fresh.change_items:
        m = _ITEM_ID.fullmatch(i.id or "")
        if m is not None and int(m.group(1)) > n:
            n = int(m.group(1))
    for i in chosen:
        n += 1
        id_ = f"CHI-ITEM-{n}"
        path = prm.add_list_item(fresh.change_set_path, id_)
        form = f"{path}/content"
        if i.title is not None:
            prm.set_headline(path, i.title)
        for field in ("category", "features", "requirements", "stages"):
            value = items.form_field(i.form_path, field)
            if value is not None and len(value) > 0:
                prm.set_form_field(form, field, value)
        replaces = f"{from_version}:{i.id}"
        prm.set_form_field(form, "status", "proposed")
        prm.set_form_field(form, "replaces", replaces)
        set_up.append(SpecReplayedItem(item=id_, replaces=replaces, title=i.title, category=i.category))
    add_release_entry(
        model,
        prm,
        "replays",
        f"{_capitalised(frm.release.kind)} {from_version} replayed",
        {"version": from_version},
    )
    return SpecReplayResult(folder=folder, replayed=from_version, items=set_up)


def owe_replay(
    model: Any,
    *,
    release: SpecDocument,
    items: SpecDocument,
    date: Optional[str] = None,
) -> SpecOweReplayResult:
    """Records in the release document *release* of a release in work that
    it owes a replay of the released release *items*: an entry ``{version,
    date}`` in its ``owedReplays``. A version owed already answers
    :attr:`SpecOweReplayResult.already_owed` and changes nothing."""
    frm = _release_of(model, items, "the replayed release")
    into = _release_of(model, release, "the release in work")
    status = into.release.status
    if status in ("released", "withdrawn"):
        raise SpecReplayRefusal(
            SpecReplayRefusalCode.NOT_IN_WORK,
            f"{into.label} is {status}; nothing is written into a released folder",
            into.release.version,
        )
    _check_receives(frm, into, "owing the replay")
    version = frm.release.version
    for o in into.release.owed_replays:
        if o.version == version:
            return SpecOweReplayResult(prm=release, version=version, entry=o.id, already_owed=True)
    prm = SpecDocument()
    prm.load_json(release.to_json())
    prm.embedded_binding = release.embedded_binding
    path = add_release_entry(
        model,
        prm,
        "owedReplays",
        f"Replay of {_capitalised(frm.release.kind).lower()} {version} owed",
        {"version": version, "date": date},
    )
    entry = prm.item_section_id(path)
    return SpecOweReplayResult(
        prm=prm,
        version=version,
        entry=entry if entry is not None else path.split("/")[-1],
        already_owed=False,
    )


def owed_replay_states(release: SpecRelease, product: Iterable[SpecRelease]) -> list[SpecOwedReplayState]:
    """The owed replays of *release*, each settled once a release document of
    its product among *product* names the version in its ``replays``."""
    all_ = list(product)
    return [
        SpecOwedReplayState(
            o,
            [
                r.prm_name
                for r in all_
                if r.release.product == release.release.product
                and any(p.version == o.version for p in r.release.replays)
            ],
        )
        for o in release.release.owed_replays
    ]


def _release_of(model: Any, prm: SpecDocument, what: str) -> SpecRelease:
    try:
        r = spec_release_of_prm(model, prm)
    except SpecDocumentSetError:
        r = None
    if r is None or len(r.release.version or "") == 0:
        raise SpecReplayRefusal(
            SpecReplayRefusalCode.PRM_INVALID,
            f"{what} has no release document (PRM) with a version",
        )
    return r


def _check_receives(frm: SpecRelease, into: SpecRelease, what: str) -> None:
    version = frm.release.version
    if frm.release.status != "released":
        raise SpecReplayRefusal(
            SpecReplayRefusalCode.NOT_RELEASED,
            f"the replayed release {frm.label} is "
            f"{frm.release.status if frm.release.status is not None else 'without a status'}, not released",
            version,
        )
    if frm.release.product != into.release.product:
        raise SpecReplayRefusal(
            SpecReplayRefusalCode.PRODUCT_MISMATCH,
            f"{frm.label} and {into.label} are releases of different products",
            frm.release.product,
        )
    if any(t.version == version for t in into.release.taken_in):
        raise SpecReplayRefusal(
            SpecReplayRefusalCode.ALREADY_TAKEN_IN,
            f"{into.label} took {version} in already",
            version,
        )
    if not take_in_flows_forward(frm.release, into.release):
        fk = frm.release.kind if frm.release.kind is not None else "a release"
        ik = into.release.kind if into.release.kind is not None else "release"
        raise SpecReplayRefusal(
            SpecReplayRefusalCode.WRONG_DIRECTION,
            f"results flow forward only: {fk} {version} does not flow into "
            f"{ik} {into.release.version} ({what})",
            version,
        )


def _capitalised(kind: Optional[str]) -> str:
    k = "release" if kind is None or len(kind) == 0 else kind
    return f"{k[0].upper()}{k[1:]}"
