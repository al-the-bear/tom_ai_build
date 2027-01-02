"""The end of a review round of a release (``tom_specs_release_cycles.md``
§RCY-MRK-RND; the change report format, ``tom_specs_change_report.md``): the
round change report, then every release change mark removed — a port of
``tom_som_dart_runtime/lib/src/release/spec_round_end.dart`` (by way of the
TypeScript runtime's ``release/spec_round_end.ts``).

:func:`round_end` is pure: it takes the release document ``PRM``, the
release's documents as they were at the round start and as they are now
(each a map of file name to document; the files of one root are fragments),
and answers the round's changes with their change items and attribution, the
changed sections as they stood and stand, the report (a DocSpecs Markdown
document ``change-report/1.0`` with its embedded YAML section) and the
documents with their release change marks removed. Reading the documents at
the round start (``git show``), validating the report and writing the files
are the caller's (``tomspecs :spec-round-end``).
"""

from __future__ import annotations

import re
from typing import Any, Optional

from ..spec_document import SpecDocument
from ..spec_document_markdown import SpecDocumentMarkdown
from ..spec_document_set import SpecDocumentSet, SpecDocumentSetError
from ..spec_embedded import (
    SpecEmbeddedContent,
    embedded_schema_view,
    embedded_yaml_fence,
    parse_embedded_yaml,
    spec_embedded_content_at,
    spec_embedded_section_id,
    write_embedded_yaml,
)
from ..spec_json_schema import SpecSchemaResolver, json_text
from ..spec_reflection import SpecReflection
from ..spec_review_annotations import (
    K_SPEC_HEADLINE_FIELD,
    has_release_change_marks,
    review_marks,
)
from .spec_change_marks import SpecChangeWriter, spec_change_section_of, spec_release_of_prm
from .spec_version_compare import (
    SpecEmbeddedChange,
    SpecVersionChange,
    SpecVersionChangeKind,
    SpecVersionComparison,
    SpecVersionValueKind,
    compare_spec_versions,
    diff_embedded_values,
    spec_list_item_section_id,
    spec_list_of_item,
    spec_round_original_text,
)

#: The DocSpecs schema of a change report (``<!-- docspec: … -->``).
K_CHANGE_REPORT_DOC_SPEC = "change-report/1.0"

#: The DocSpecs schema of a change report that lists the dependency update's
#: planning writes (its section ``PLANNING``).
K_CHANGE_REPORT_PLANNING_DOC_SPEC = "change-report/1.2"

#: The ``$id`` of the JSON Schema of a change report's embedded section.
K_CHANGE_REPORT_SCHEMA_ID = (
    "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/"
    "change-report/1.1/change-report.schema.json"
)

#: The media type of a change report's embedded section.
K_CHANGE_REPORT_MEDIA_TYPE = "application/vnd.tom.tomspecs.change-report+yaml"

# ---------------------------------------------------------------------------
# The dependency update's planning writes (a port of the two definitions of
# ``spec_dep_update.ts`` the round end needs).
# ---------------------------------------------------------------------------

#: The media type of the dependency changes (``DEPCH``).
_K_DEP_CHANGES_MEDIA_TYPE = "application/vnd.tom.tomspecs.dependency-changes+yaml"

#: The places of a dependency change entry the dependency update writes on
#: its own (planning state), as JSON Pointers into the entry.
_K_DEP_PLANNING_PLACES = (
    "/spec/generated",
    "/spec/state",
    "/spec/plannedAvailability",
    "/spec/providerRelease",
    "/spec/providerReleaseStatus",
)


def _spec_planning_writes(
    defn: Optional[SpecEmbeddedContent], changes: list[SpecEmbeddedChange]
) -> set[int]:
    """The planning writes among *changes*, the changes of an embedded value
    of the content *defn*: by index, the changes of every entry of the
    dependency changes whose changes are all at or below a planning place."""
    out: set[int] = set()
    if defn is None or defn.media_type != _K_DEP_CHANGES_MEDIA_TYPE:
        return out

    def at_place(pointer: str) -> bool:
        return any(pointer == p or pointer.startswith(f"{p}/") for p in _K_DEP_PLANNING_PLACES)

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


class SpecRoundEndRefusalCode:
    """Why a round is not ended."""

    #: The release document holds no release (``PRM``).
    PRM_INVALID = "prmInvalid"
    #: The release is not in work.
    NOT_IN_WORK = "notInWork"
    #: The documents at the round start do not form a document set.
    FROM_DOCUMENTS = "fromDocuments"
    #: The documents as they are now do not form a document set.
    TO_DOCUMENTS = "toDocuments"

    VALUES = ("prmInvalid", "notInWork", "fromDocuments", "toDocuments")


class SpecRoundEndRefusal(Exception):
    """A round :func:`round_end` does not end; nothing is answered."""

    def __init__(
        self,
        code: str,
        message: str,
        *,
        concerns: Optional[str] = None,
        set: Optional[dict[str, Any]] = None,  # noqa: A002 - the TS name
    ) -> None:
        super().__init__(message)
        #: Why.
        self.code = code
        #: The message.
        self.message = message
        #: What it concerns, when one thing (a release's label).
        self.concerns = concerns
        #: The refusal of a document set, for ``fromDocuments`` and
        #: ``toDocuments``.
        self.set = set

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "code": self.code,
            "concerns": self.concerns,
            "set": self.set,
            "message": self.message,
        }

    def __str__(self) -> str:
        return f"SpecRoundEndRefusal({self.code}): {self.message}"


def spec_round_end_release(model: Any, prm: SpecDocument) -> Any:
    """The release a round of *prm* ends in: read and in work. Raises a
    :class:`SpecRoundEndRefusal` (``prmInvalid``, ``notInWork``, in that
    order)."""
    try:
        release = spec_release_of_prm(model, prm)
    except SpecDocumentSetError:
        release = None
    if release is None:
        raise SpecRoundEndRefusal(
            SpecRoundEndRefusalCode.PRM_INVALID,
            "the release document holds no release (PRM)",
        )
    rel = release.release
    if rel.status != "inWork":
        status = rel.status if rel.status is not None else "without a status"
        raise SpecRoundEndRefusal(
            SpecRoundEndRefusalCode.NOT_IN_WORK,
            f"{release.label} is {status}, not in work: "
            "only a release in work ends review rounds",
            concerns=release.label,
        )
    return release


class SpecRoundChange:
    """One change of the round: a :class:`SpecVersionChange` of a document
    with its attribution."""

    def __init__(
        self,
        *,
        document: str,
        change: SpecVersionChange,
        chain: str,
        change_items: list[str],
        unattributed: bool,
        embedded_section: Optional[str] = None,
        planning: Optional[set[int]] = None,
    ) -> None:
        #: The document (its set name).
        self.document = document
        #: The change.
        self.change = change
        #: The section-id chain of the change's section.
        self.chain = chain
        #: The change items it serves.
        self.change_items = change_items
        #: Whether it was made without a mark.
        self.unattributed = unattributed
        #: The section-id address of the embedded member, or ``None``.
        self.embedded_section = embedded_section
        #: The dependency update's planning writes among the embedded
        #: changes, by index.
        self.planning = planning if planning is not None else set()

    def to_report_entry(self) -> dict[str, Any]:
        """The entry of the report's embedded section: every key, ``None``
        where it has no value."""
        c = self.change
        out: dict[str, Any] = {
            "document": self.document,
            "path": c.path,
            "fromPath": c.from_path,
            "section": c.section,
            "chain": self.chain,
            "kind": c.kind,
            "what": c.what,
            "field": c.field,
            "sectionId": c.section_id,
            "changeItems": list(self.change_items),
            "unattributed": self.unattributed,
            "old": c.old_value,
            "new": c.new_value,
        }
        if c.embedded is not None:
            section = self.embedded_section
            entries = []
            for i, e in enumerate(c.embedded):
                entry: dict[str, Any] = {
                    "kind": e.kind,
                    "key": e.key,
                    "address": (
                        None
                        if e.key is None or section is None
                        else SpecEmbeddedContent.entry_address(section, e.key)
                    ),
                    "pointer": e.pointer,
                    "old": e.old_value,
                    "new": e.new_value,
                }
                if i in self.planning:
                    entry["planning"] = True
                entries.append(entry)
            out["embedded"] = entries
        return out

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return self.to_report_entry()


class SpecRoundSection:
    """A section the round changed, as it stood and as it stands."""

    def __init__(
        self,
        *,
        number: int,
        document: str,
        path: str,
        chain: str,
        start: Optional[str],
        now: Optional[str],
        changes: list[int],
    ) -> None:
        #: Its number in the report (``CS-<n>``), from 1.
        self.number = number
        #: The document.
        self.document = document
        #: The section's path.
        self.path = path
        #: Its section-id chain.
        self.chain = chain
        #: The section's own part of the rendition at the round start.
        self.start = start
        #: The same, as the section stands now.
        self.now = now
        #: The changes of the section, by their index.
        self.changes = changes

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "number": self.number,
            "document": self.document,
            "path": self.path,
            "chain": self.chain,
            "start": self.start,
            "now": self.now,
            "changes": list(self.changes),
        }


class SpecRemovedMarks:
    """A value whose release change marks :func:`round_end` removed."""

    def __init__(self, path: str, field: Optional[str]) -> None:
        #: The value's path.
        self.path = path
        #: A form field's name, ``@headline`` for a headline, ``None`` for
        #: content.
        self.field = field

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"path": self.path, "field": self.field}


class SpecPlanningWrite:
    """One planning write of the dependency update: one planning place of a
    dependency change entry, listed apart from the specification's changes
    and never unattributed."""

    def __init__(
        self, document: str, path: str, section: Optional[str], change: SpecEmbeddedChange
    ) -> None:
        #: The document.
        self.document = document
        #: The path of the embedded member.
        self.path = path
        #: The member's section id (``DEPCH``), or ``None``.
        self.section = section
        #: The embedded change.
        self.change = change

    @property
    def address(self) -> Optional[str]:
        """The entry's address (``DEPCH#DEP-2``), or ``None``."""
        if self.section is None or self.change.key is None:
            return None
        return SpecEmbeddedContent.entry_address(self.section, self.change.key)

    def to_json(self) -> dict[str, Any]:
        """The entry of the report's ``planningWrites``."""
        return {
            "document": self.document,
            "path": self.path,
            "section": self.section,
            "key": self.change.key,
            "address": self.address,
            "pointer": self.change.pointer,
            "kind": self.change.kind,
            "old": self.change.old_value,
            "new": self.change.new_value,
        }


class SpecRoundEnd:
    """What :func:`round_end` answers."""

    def __init__(
        self,
        *,
        release: dict[str, Optional[str]],
        round: str,  # noqa: A002 - the TS name
        step: Optional[str],
        from_commit: str,
        to_commit: str,
        documents: list[str],
        changes: list[SpecRoundChange],
        sections: list[SpecRoundSection],
        planning_writes: Optional[list[SpecPlanningWrite]] = None,
        data: dict[str, Any],
        report: str,
        cleaned: dict[str, SpecDocument],
        removed: dict[str, list[SpecRemovedMarks]],
    ) -> None:
        #: The release part the report names: ``product``, ``version``,
        #: ``kind``.
        self.release = release
        #: The round's name (``round-2``).
        self.round = round
        #: The review's step, or ``None``.
        self.step = step
        #: The commit the round started at.
        self.from_commit = from_commit
        #: The commit the round ends at.
        self.to_commit = to_commit
        #: The documents compared, by name.
        self.documents = documents
        #: Every change, document by document.
        self.changes = changes
        #: The changed sections, in the order of their first change.
        self.sections = sections
        #: The dependency update's planning writes.
        self.planning_writes = planning_writes if planning_writes is not None else []
        #: The report's embedded value.
        self.data = data
        #: The report: a DocSpecs Markdown document, ending with a line break.
        self.report = report
        #: The files whose release change marks were removed, by file name.
        self.cleaned = cleaned
        #: Per file of :attr:`cleaned`, the values whose marks were removed.
        self.removed = removed

    @property
    def unattributed_count(self) -> int:
        """How many changes were made without a mark."""
        return sum(1 for c in self.changes if c.unattributed)

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form (without the report's text and the
        documents)."""
        out: dict[str, Any] = {
            "release": dict(self.release),
            "round": self.round,
            "step": self.step,
            "fromCommit": self.from_commit,
            "toCommit": self.to_commit,
            "documents": list(self.documents),
            "changes": [c.to_json() for c in self.changes],
            "sections": [s.to_json() for s in self.sections],
        }
        if self.planning_writes:
            out["planningWrites"] = [w.to_json() for w in self.planning_writes]
        out["unattributed"] = self.unattributed_count
        out["removed"] = {k: [r.to_json() for r in v] for k, v in self.removed.items()}
        return out


def _assemble(model: Any, docs: dict[str, SpecDocument], code: str, text: str) -> SpecDocumentSet:
    try:
        return SpecDocumentSet.from_fragments(model, docs)
    except SpecDocumentSetError as e:
        raise SpecRoundEndRefusal(
            code,
            f"the documents {text} do not form a document set: {e.message}",
            set=e.to_json(),
        ) from None


def round_end(
    model: Any,
    *,
    prm: SpecDocument,
    from_docs: dict[str, SpecDocument],
    to_docs: dict[str, SpecDocument],
    round: str,  # noqa: A002 - the TS name
    from_commit: str,
    to_commit: str,
    step: Optional[str] = None,
    report_only: bool = False,
    schemas: Optional[SpecSchemaResolver] = None,
) -> SpecRoundEnd:
    """Ends the round *round* of the release *prm*
    (``tom_specs_release_cycles.md`` §RCY-MRK-RND): the release checked, the
    documents at the round start (*from_docs*) and now (*to_docs*) assembled
    per root and compared, each change attributed, the report written and,
    unless *report_only*, every release change mark of *to_docs*' files
    accepted. Raises a :class:`SpecRoundEndRefusal`."""
    release = spec_round_end_release(model, prm)
    from_set = _assemble(
        model, from_docs, SpecRoundEndRefusalCode.FROM_DOCUMENTS, "at the round start"
    )
    to_set = _assemble(model, to_docs, SpecRoundEndRefusalCode.TO_DOCUMENTS, "now")
    resolver = schemas if schemas is not None else SpecSchemaResolver()
    compared = _compare_sets(
        model, resolver, from_set, to_set, attributing=release.release.kind != "initial"
    )
    changes = compared["changes"]
    sections = compared["sections"]
    planning = compared["planningWrites"]

    cleaned: dict[str, SpecDocument] = {}
    removed: dict[str, list[SpecRemovedMarks]] = {}
    if not report_only:
        for file, doc in to_docs.items():
            values = _marked_values(doc)
            if not values:
                continue
            view = SpecChangeWriter.release_view(doc, model=model, schemas=resolver)
            view.embedded_binding = doc.embedded_binding
            cleaned[file] = view
            removed[file] = values

    rel = release.release
    release_part: dict[str, Optional[str]] = {
        "product": rel.product,
        "version": rel.version,
        "kind": rel.kind,
    }
    documents = compared["documents"]
    data: dict[str, Any] = {
        "kind": "round",
        "product": rel.product or "",
        "version": rel.version or "",
        "round": round,
        "step": step,
        "fromCommit": from_commit,
        "toCommit": to_commit,
        "documents": list(documents),
        "summary": _summary(changes, len(sections), len(planning)),
        "changes": [c.to_report_entry() for c in changes],
    }
    if planning:
        data["planningWrites"] = [w.to_json() for w in planning]
    report = _report(
        release_part,
        round=round,
        step=step,
        from_commit=from_commit,
        to_commit=to_commit,
        documents=documents,
        changes=changes,
        sections=sections,
        planning_writes=planning,
        data=data,
    )
    return SpecRoundEnd(
        release=release_part,
        round=round,
        step=step,
        from_commit=from_commit,
        to_commit=to_commit,
        documents=documents,
        changes=changes,
        sections=sections,
        planning_writes=planning,
        data=data,
        report=report,
        cleaned=cleaned,
        removed=removed,
    )


def base_to_release_report(
    model: Any,
    *,
    base: dict[str, SpecDocument],
    release: dict[str, SpecDocument],
    product: str,
    version: str,
    kind: Optional[str] = None,
    base_version: Optional[str] = None,
    schemas: Optional[SpecSchemaResolver] = None,
) -> SpecRoundEnd:
    """The base-to-release report of a release
    (``tom_specs_release_cycles.md`` §RCY-MRK-REP; ``kind: base-to-release``):
    the release's documents *release* compared with its base release's
    *base*, value by value, each change with the change items its section's
    heading change ids name. Raises a :class:`SpecRoundEndRefusal`
    (``fromDocuments`` for the base, ``toDocuments`` for the release)."""
    compared = _compare_sets(
        model,
        schemas if schemas is not None else SpecSchemaResolver(),
        _assemble(model, base, SpecRoundEndRefusalCode.FROM_DOCUMENTS, "of the base"),
        _assemble(model, release, SpecRoundEndRefusalCode.TO_DOCUMENTS, "of the release"),
        attributing=kind != "initial",
        by_heading_ids=True,
    )
    release_part: dict[str, Optional[str]] = {"product": product, "version": version, "kind": kind}
    data: dict[str, Any] = {"kind": "base-to-release", "product": product, "version": version}
    if base_version is not None:
        data["base"] = base_version
    data["documents"] = list(compared["documents"])
    data["summary"] = _summary(
        compared["changes"], len(compared["sections"]), len(compared["planningWrites"])
    )
    data["changes"] = [c.to_report_entry() for c in compared["changes"]]
    if compared["planningWrites"]:
        data["planningWrites"] = [w.to_json() for w in compared["planningWrites"]]
    return SpecRoundEnd(
        release=release_part,
        round="base-to-release",
        step=None,
        from_commit="",
        to_commit="",
        documents=compared["documents"],
        changes=compared["changes"],
        sections=compared["sections"],
        planning_writes=compared["planningWrites"],
        data=data,
        report=_report(
            release_part,
            kind="base-to-release",
            base=base_version,
            documents=compared["documents"],
            changes=compared["changes"],
            sections=compared["sections"],
            planning_writes=compared["planningWrites"],
            data=data,
        ),
        cleaned={},
        removed={},
    )


def _summary(changes: list[SpecRoundChange], sections: int, planning_writes: int) -> dict[str, Any]:
    """A report's summary: its counts, the planning writes' only when it lists
    some."""
    out: dict[str, Any] = {
        "changes": len(changes),
        "sections": sections,
        "unattributed": sum(1 for c in changes if c.unattributed),
    }
    if planning_writes > 0:
        out["planningWrites"] = planning_writes
    return out


def _compare_sets(
    model: Any,
    resolver: SpecSchemaResolver,
    from_set: SpecDocumentSet,
    to_set: SpecDocumentSet,
    *,
    attributing: bool,
    by_heading_ids: bool = False,
) -> dict[str, Any]:
    """The changes and changed sections of *to_set* against *from_set*,
    documents matched by root, each change with its change items and
    attribution, and the dependency update's planning writes."""
    refl = SpecReflection(model)
    pairs: list[tuple[str, str, SpecDocument, SpecDocument]] = []
    for name in to_set.names:
        root = to_set.root_of(name)
        old = from_set.name_of(root)
        pairs.append(
            (name, root, SpecDocument() if old is None else from_set.get(old), to_set.get(name))
        )
    for name in from_set.names:
        root = from_set.root_of(name)
        if to_set.name_of(root) is not None:
            continue
        pairs.append((name, root, from_set.get(name), SpecDocument()))

    changes: list[SpecRoundChange] = []
    sections: list[SpecRoundSection] = []
    planning_writes: list[SpecPlanningWrite] = []
    for name, root_type, before, after in pairs:
        comparison = compare_spec_versions(before, after, model=model, schemas=resolver)
        if comparison.is_empty:
            continue
        root = model.root_by_type(root_type)
        from_view = (
            None if before.is_empty else SpecDocumentMarkdown(model, before).export_root_with_map(root)
        )
        to_view = (
            None if after.is_empty else SpecDocumentMarkdown(model, after).export_root_with_map(root)
        )
        from_chunks = _Chunks(from_view, refl.root_segment(root))
        to_chunks = _Chunks(to_view, refl.root_segment(root))

        by_section: dict[str, int] = {}
        for c in comparison.changes:
            removed = c.kind == SpecVersionChangeKind.REMOVED
            embedded = c.embedded
            planning = (
                set()
                if embedded is None
                else _spec_planning_writes(spec_embedded_content_at(model, c.path), embedded)
            )
            if embedded is not None and planning:
                section = spec_embedded_section_id(model, before if removed else after, c.path)
                for i in sorted(planning):
                    planning_writes.append(SpecPlanningWrite(name, c.path, section, embedded[i]))
                if len(planning) == len(embedded):
                    continue
            if by_heading_ids and _is_value(c):
                items, unattributed = _attribute_by_heading(c, before if removed else after)
            else:
                items, unattributed = _attribute(model, resolver, c, after, comparison.renamed)
            chunks = from_chunks if removed else to_chunks
            chain = chunks.chain(c.section, c.section_id)
            index = len(changes)
            changes.append(
                SpecRoundChange(
                    document=name,
                    change=c,
                    chain=chain,
                    change_items=items,
                    unattributed=attributing and unattributed,
                    embedded_section=(
                        None
                        if c.embedded is None
                        else spec_embedded_section_id(model, before if removed else after, c.path)
                    ),
                    planning=planning,
                )
            )
            key = c.section
            at = by_section.get(key)
            if at is not None:
                sections[at].changes.append(index)
                continue
            by_section[key] = len(sections)
            from_section = _from_section_of(c)
            is_item = c.what == SpecVersionValueKind.ITEM
            now_path = _new_path(comparison, key) if removed else key
            existed_before = (
                not (is_item and c.kind == SpecVersionChangeKind.ADDED)
                and from_section is not None
                and before.has_values_under(from_section)
            )
            exists_now = not (is_item and removed) and after.has_values_under(now_path)
            sections.append(
                SpecRoundSection(
                    number=len(sections) + 1,
                    document=name,
                    path=key,
                    chain=chain,
                    start=from_chunks.chunk(from_section) if existed_before else None,
                    now=to_chunks.chunk(now_path) if exists_now else None,
                    changes=[index],
                )
            )
    return {
        "documents": [p[0] for p in pairs],
        "changes": changes,
        "sections": sections,
        "planningWrites": planning_writes,
    }


def _renamed(renamed: dict[str, str], path: str) -> str:
    """*path* carried through *renamed* by its longest renamed prefix."""
    best: Optional[str] = None
    for old in renamed:
        if (path == old or path.startswith(f"{old}/")) and (best is None or len(old) > len(best)):
            best = old
    return path if best is None else f"{renamed[best]}{path[len(best):]}"


def _new_path(comparison: SpecVersionComparison, path: str) -> str:
    return _renamed(comparison.renamed, path)


def _from_section_of(c: SpecVersionChange) -> Optional[str]:
    """The section of *c* in the earlier version; ``None`` when it has none
    there."""
    frm = c.from_path
    if frm is None:
        return None
    if c.what in (SpecVersionValueKind.CONTENT, SpecVersionValueKind.FORM_FIELD):
        return spec_change_section_of(frm)
    return frm


def _marked_values(doc: SpecDocument) -> list[SpecRemovedMarks]:
    """The values of *doc* holding a release change mark, in path order."""
    out: list[SpecRemovedMarks] = []
    for p in sorted(doc.content_paths):
        if has_release_change_marks(doc.content(p) or ""):
            out.append(SpecRemovedMarks(p, None))
    for p in sorted(doc.form_paths):
        for f in sorted(doc.form_field_names(p)):
            if has_release_change_marks(doc.form_field(p, f) or ""):
                out.append(SpecRemovedMarks(p, f))
    for p in sorted(doc.headline_paths):
        if has_release_change_marks(doc.headline(p) or ""):
            out.append(SpecRemovedMarks(p, K_SPEC_HEADLINE_FIELD))
    out.sort(key=lambda m: (m.path, m.field or ""))
    return out


def _tokens(text: Optional[str]) -> list[str]:
    """The change items of *text*'s release change marks, in order, each
    once."""
    if text is None or "{#" not in text:
        return []
    out: list[str] = []
    for m in review_marks(text):
        if not m.release_change:
            continue
        for i in m.change_items:
            if i not in out:
                out.append(i)
    return out


def _is_value(c: SpecVersionChange) -> bool:
    return c.what in (
        SpecVersionValueKind.CONTENT,
        SpecVersionValueKind.FORM_FIELD,
        SpecVersionValueKind.HEADLINE,
    )


def _attribute_by_heading(c: SpecVersionChange, holder: SpecDocument) -> tuple[list[str], bool]:
    """A value change of a base-to-release report: its release change marks
    and the heading change ids of its section in *holder*."""
    items = _tokens(c.new_value)
    for i in holder.changes(c.section) or []:
        if i not in items:
            items.append(i)
    return items, len(items) == 0


def _attribute(
    model: Any,
    resolver: SpecSchemaResolver,
    c: SpecVersionChange,
    after: SpecDocument,
    renamed: dict[str, str],
) -> tuple[list[str], bool]:
    """The change items and the attribution of *c*."""

    def ids(path: str) -> list[str]:
        return list(after.changes(path) or [])

    def merged(a: list[str], b: list[str]) -> list[str]:
        return a + [x for x in b if x not in a]

    what = c.what
    if what in (
        SpecVersionValueKind.CONTENT,
        SpecVersionValueKind.FORM_FIELD,
        SpecVersionValueKind.HEADLINE,
    ):
        tokens = _tokens(c.new_value)
        defn = spec_embedded_content_at(model, c.path) if what == SpecVersionValueKind.CONTENT else None
        orig_new = spec_round_original_text(c.new_value or "")
        orig_old = spec_round_original_text(c.old_value or "")
        if defn is not None and orig_new and orig_old:
            pn = parse_embedded_yaml(orig_new)
            po = parse_embedded_yaml(orig_old)
            if pn.ok and po.ok:
                all_ = diff_embedded_values(po.value, pn.value, item_key=defn.item_key)
                planning = _spec_planning_writes(defn, all_)
                rest = [x for i, x in enumerate(all_) if i not in planning]
                heading = ids(c.section)
                items = merged(tokens, heading)
                if not rest:
                    return items, False
                view = embedded_schema_view(defn, resolver)
                unmarked_prose = False
                recorded_only = False
                for r in rest:
                    if (
                        r.kind == SpecVersionChangeKind.CHANGED
                        and isinstance(r.old_value, str)
                        and isinstance(r.new_value, str)
                        and _is_prose_at(view, r.pointer, defn.item_key is not None)
                    ):
                        unmarked_prose = True
                    else:
                        recorded_only = True
                return items, unmarked_prose or (recorded_only and not heading)
        return tokens, orig_new != orig_old
    if what in (
        SpecVersionValueKind.CODE_SPEC,
        SpecVersionValueKind.UNITS,
        SpecVersionValueKind.ITEM_ID,
    ):
        items = ids(c.section)
        return items, not items
    if what == SpecVersionValueKind.ITEM:
        if c.kind == SpecVersionChangeKind.ADDED:
            items = ids(c.path)
            return items, not items
        lst = spec_list_of_item(c.path)
        items = [] if lst is None else ids(_renamed(renamed, lst))
        return items, not items
    if what == SpecVersionValueKind.ORDER:
        items = ids(c.path)
        for i in after.list_items(c.path):
            items = merged(items, ids(i))
        return items, not items
    raise ValueError(f"unknown value kind {what}")


def _is_prose_at(view: Any, pointer: str, keyed: bool) -> bool:
    """Whether the place *pointer* of an embedded value (inside one entry when
    *keyed*) is prose by its schema."""
    v = (view.items if view is not None else None) if keyed else view
    if not pointer:
        return False
    for raw in pointer[1:].split("/"):
        key = raw.replace("~1", "/").replace("~0", "~")
        v = None if v is None else v.child(key)
        if v is None:
            return False
    return v.is_prose if v is not None else False


_HEADING_ID = re.compile(r"<!--\[([^\]]+)\]")
_HASHES = re.compile(r"(#+) ")
_DIV = re.compile(r'<div class="heading([0-9]+)"')


def spec_section_chain(model: Any, document: SpecDocument, section: str) -> Optional[str]:
    """The section-id chain of the section *section* of *document* as a round
    report names a changed section: the ids of the headings of the
    document's rendition above it and its own, an item without a heading of
    its own adding its section id. ``None`` when no root of *model* has
    *section*'s first segment."""
    refl = SpecReflection(model)
    root = refl.root_for_segment(section.split("/")[0])
    if root is None:
        return None
    view = None if document.is_empty else SpecDocumentMarkdown(model, document).export_root_with_map(root)
    return _Chunks(view, refl.root_segment(root)).chain(
        section, spec_list_item_section_id(model, document, section)
    )


def _heading_id(line: str) -> str:
    m = _HEADING_ID.search(line)
    return "" if m is None else m.group(1)


class _Chunks:
    """A document's rendition cut into its sections' parts."""

    def __init__(self, rendition: Any, root_segment: str) -> None:
        self.rendition = rendition
        self.root_segment = root_segment
        self.lines: list[str] = [] if rendition is None else rendition.markdown.split("\n")
        self._heading_lines: Optional[list[int]] = None

    @property
    def heading_lines(self) -> list[int]:
        if self._heading_lines is None:
            self._heading_lines = (
                [] if self.rendition is None else sorted(self.rendition.heading_paths.keys())
            )
        return self._heading_lines

    def line_of(self, path: str) -> int:
        """The heading line of the heading whose path is the longest prefix
        of *path* (the first on equal length); 0 when none."""
        r = self.rendition
        if r is None:
            return 0
        best = 0
        best_len = -1
        for ln in self.heading_lines:
            hp = r.heading_paths[ln]
            if _Chunks._covers(hp, path) and len(hp) > best_len:
                best = ln
                best_len = len(hp)
        return best

    @staticmethod
    def _covers(heading: str, path: str) -> bool:
        if path == heading or path.startswith(f"{heading}/"):
            return True
        if not path.startswith(f"{heading}-"):
            return False
        k = len(heading) + 1
        start = k
        while k < len(path) and "0" <= path[k] <= "9":
            k += 1
        return k > start and (k == len(path) or path[k] == "/")

    @staticmethod
    def _level(line: str) -> int:
        h = _HASHES.match(line)
        if h is not None:
            return len(h.group(1))
        d = _DIV.match(line)
        return 0 if d is None else int(d.group(1))

    def chain(self, path: str, section_id: Optional[str]) -> str:
        """The section-id chain of *path*."""
        line = self.line_of(path)
        if line == 0:
            return section_id if section_id is not None else self.root_segment
        r = self.rendition
        ids: list[str] = []
        level = self._level(self.lines[line - 1])
        ids.append(_heading_id(self.lines[line - 1]))
        ln = line - 1
        while ln >= 1 and level > 1:
            if ln in r.heading_paths:
                lv = self._level(self.lines[ln - 1])
                if 0 < lv < level:
                    ids.insert(0, _heading_id(self.lines[ln - 1]))
                    level = lv
            ln -= 1
        own = r.heading_paths[line]
        if own != path and section_id is not None:
            ids.append(section_id)
        return " > ".join(ids)

    def chunk(self, path: str) -> Optional[str]:
        """The section's own part: its heading line and the lines up to the
        next heading, trailing blank lines dropped."""
        line = self.line_of(path)
        if line == 0:
            return None
        nxt = next((ln for ln in self.heading_lines if ln > line), 0)
        end = len(self.lines) if nxt == 0 else nxt - 1
        part = self.lines[line - 1 : end]
        while part and not part[-1].strip():
            part.pop()
        return "\n".join(part)


# ---------------------------------------------------------------------------
# The report
# ---------------------------------------------------------------------------

_BACKTICKS = re.compile(r"`+")


def _fenced(language: str, text: str) -> str:
    """A fenced block of *language* around *text*: backticks one longer than
    the longest run starting any line of *text*, at least three."""
    longest = 0
    for line in text.split("\n"):
        m = _BACKTICKS.match(line.lstrip())
        if m is not None and len(m.group(0)) > longest:
            longest = len(m.group(0))
    fence = "`" * (3 if longest + 1 < 3 else longest + 1)
    return f"{fence}{language}\n{text}\n{fence}"


def _describe(rc: SpecRoundChange) -> str:
    """How a change reads in a section's ``Changes:`` field."""
    c = rc.change
    w = c.what
    if w == SpecVersionValueKind.CONTENT:
        what = "content"
    elif w == SpecVersionValueKind.FORM_FIELD:
        what = f"form field {c.field}"
    elif w == SpecVersionValueKind.HEADLINE:
        what = "headline"
    elif w == SpecVersionValueKind.CODE_SPEC:
        what = "codeSpec"
    elif w == SpecVersionValueKind.UNITS:
        what = "units"
    elif w == SpecVersionValueKind.ITEM:
        what = f"item {c.section_id if c.section_id is not None else c.path}"
    elif w == SpecVersionValueKind.ITEM_ID:
        what = "section id"
    else:
        what = "order"
    items = "" if not rc.change_items else f" ({', '.join(rc.change_items)})"
    return f"{c.kind} {what}{items}{', unattributed' if rc.unattributed else ''}"


def _report(
    release: dict[str, Optional[str]],
    *,
    documents: list[str],
    changes: list[SpecRoundChange],
    sections: list[SpecRoundSection],
    data: dict[str, Any],
    kind: str = "round",
    base: Optional[str] = None,
    round: Optional[str] = None,  # noqa: A002 - the TS name
    step: Optional[str] = None,
    from_commit: Optional[str] = None,
    to_commit: Optional[str] = None,
    planning_writes: Optional[list[SpecPlanningWrite]] = None,
) -> str:
    planning_writes = planning_writes or []
    planning = len(planning_writes) > 0
    is_round = kind == "round"
    unattributed = sum(1 for c in changes if c.unattributed)
    b: list[str] = []

    def w(line: str = "") -> None:
        b.append(line)
        b.append("\n")

    product = release.get("product") or ""
    version = release.get("version") or ""
    w(f"<!-- docspec: {K_CHANGE_REPORT_PLANNING_DOC_SPEC if planning else K_CHANGE_REPORT_DOC_SPEC} -->")
    w(f"# <!--[CHANGE-REPORT]--> Change Report {round if is_round else kind}: {product} {version}")
    w()
    w("## <!--[REPORT]--> Report")
    w()
    w(f"Kind: {kind}")
    w(f"Product: {product}")
    w(f"Version: {version}")
    if not is_round:
        w(f"Base: {base if base is not None else '-'}")
    if round is not None:
        w(f"Round: {round}")
    if step is not None:
        w(f"Step: {step}")
    if from_commit is not None:
        w(f"FromCommit: {from_commit}")
    if to_commit is not None:
        w(f"ToCommit: {to_commit}")
    w(f"Documents: {'-' if not documents else ', '.join(documents)}")
    w(
        f"Summary: {len(changes)} change(s) in {len(sections)} section(s), {unattributed} unattributed"
        + (f", {len(planning_writes)} planning write(s)" if planning else "")
    )
    w()
    w("## <!--[SECTIONS]--> Changed Sections")
    w()
    if not sections:
        w("The round changed no section." if is_round else "The release changed no section of its base.")
    elif is_round:
        w(
            "Every section the round changed, as it stood at the round start "
            "and as it stands now, with all its markers."
        )
    else:
        w(
            "Every section the release changed, as it stood in the base and "
            "as it stands in the release, with its heading change ids."
        )
    for s in sections:
        own = [changes[i] for i in s.changes]
        items: list[str] = []
        for c in own:
            for i in c.change_items:
                if i not in items:
                    items.append(i)
        w()
        w(f"### <!--[CS-{s.number}]--> {s.document}: {s.chain}")
        w()
        w(f"Document: {s.document}")
        w(f"Path: {s.path}")
        w(f"ChangeItems: {'-' if not items else ', '.join(items)}")
        w(f"Unattributed: {sum(1 for c in own if c.unattributed)}")
        w(f"Changes: {'; '.join(_describe(c) for c in own)}")
        if s.start is not None:
            w()
            w(f"#### <!--[START-{s.number}]--> {'At the Round Start' if is_round else 'In the Base'}")
            w()
            w(_fenced("markdown", s.start))
        if s.now is not None:
            w()
            w(f"#### <!--[NOW-{s.number}]--> {'Now' if is_round else 'In the Release'}")
            w()
            w(_fenced("markdown", s.now))
    if planning:
        w()
        w("## <!--[PLANNING]--> Planning Writes")
        w()
        w(
            "The dependency update's planning writes, apart from the "
            "specification's changes: never change marks, never unattributed."
        )
        w()
        for pw in planning_writes:
            c = pw.change
            addr = pw.address if pw.address is not None else (c.key if c.key is not None else "null")
            w(
                f"- {pw.document}: {addr} `{c.pointer}` "
                f"{c.kind}: {json_text(c.old_value)} → {json_text(c.new_value)}"
            )
    w()
    w("## <!--[CHANGES]--> Changes")
    w()
    w(embedded_yaml_fence(write_embedded_yaml(data)))
    return "".join(b)
