"""A release folder created from its base release's folder
(``tom_specs_release_cycles.md`` §RCY-FLD-CRE, §RCY-FLD-INI; the release
document ``PRM``, ``tom_specs_model_rules.md`` §2.7) — a port of
``tom_som_dart_runtime/lib/src/release/spec_release_folder.dart`` (by way of
the TypeScript runtime's ``release/spec_release_folder.ts``).

:func:`create_release_folder` is pure: it takes the base folder's documents
and its ``PRM`` as data and answers what the new folder holds — every base
document with its heading change ids stripped, and a new ``PRM`` with its
release part filled in and the base's open state carried over. Reading and
writing the files is the caller's (``tomspecs :spec-release-create``).
"""

from __future__ import annotations

import re
from typing import Any, Optional, Sequence

from ..spec_document import SpecDocument
from ..spec_document_set import SpecDocumentSet, SpecDocumentSetError
from ..spec_embedded import SpecEmbeddedBinding, set_embedded
from ..spec_meta_bridge import build_som_meta_tree
from .spec_change_items import K_RELEASE_VERSION_PATTERN
from .spec_release import K_PRM_ROOT_SECTION_ID, SpecRelease
from .spec_release_checks import K_RELEASE_KINDS, SpecReleaseFindingCode, release_line_findings


class SpecReleaseFolderRefusalCode:
    """Why a release folder is not created; the checks run in this order,
    the first that fails refuses."""

    KIND_INVALID = "kindInvalid"
    PRODUCT_MISSING = "productMissing"
    VERSION_INVALID = "versionInvalid"
    INITIAL_WITH_BASE = "initialWithBase"
    BASE_MISSING = "baseMissing"
    BASE_PRM_INVALID = "basePrmInvalid"
    PRODUCT_MISMATCH = "productMismatch"
    BASE_NOT_RELEASED = "baseNotReleased"
    BASE_VERSION_INVALID = "baseVersionInvalid"
    VERSION_NOT_ABOVE = "versionNotAbove"
    VERSION_BUMP = "versionBump"
    VERSION_USED = "versionUsed"
    LINE_IN_WORK = "lineInWork"
    BASE_DOCUMENTS = "baseDocuments"
    BASE_DEPENDENCY_CHANGES = "baseDependencyChanges"

    VALUES = (
        "kindInvalid", "productMissing", "versionInvalid", "initialWithBase",
        "baseMissing", "basePrmInvalid", "productMismatch", "baseNotReleased",
        "baseVersionInvalid", "versionNotAbove", "versionBump", "versionUsed",
        "lineInWork", "baseDocuments", "baseDependencyChanges",
    )


class SpecReleaseFolderRefusal(Exception):
    """A release folder :func:`create_release_folder` does not create."""

    def __init__(
        self,
        code: str,
        message: str,
        *,
        concerns: Optional[str] = None,
        set: Optional[dict[str, Any]] = None,
    ) -> None:
        super().__init__(message)
        #: Why.
        self.code = code
        #: The message.
        self.message = message
        #: What it concerns, when one thing.
        self.concerns = concerns
        #: The refusal of the base's document set, for ``baseDocuments``.
        self.set = set

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"code": self.code, "concerns": self.concerns, "set": self.set, "message": self.message}

    def __str__(self) -> str:
        return f"SpecReleaseFolderRefusal({self.code}): {self.message}"


class SpecReleaseFolderBase:
    """The base release of a new release folder: its documents and its
    ``PRM``."""

    def __init__(self, *, documents: dict[str, Any], prm_name: str, prm: Any) -> None:
        #: The base's documents by file name, in the order read.
        self.documents = documents
        #: The file name of the base's release document.
        self.prm_name = prm_name
        #: The base's release document.
        self.prm = prm


class SpecReleaseFolder:
    """What a new release folder holds, as :func:`create_release_folder`
    answers it."""

    def __init__(
        self,
        *,
        prm_name: str,
        prm: Any,
        documents: dict[str, Any],
        stripped: dict[str, list[str]],
        release: dict[str, Optional[str]],
        carried_dependency_changes: Sequence[str] = (),
        left_dependency_changes: Sequence[str] = (),
        carried_sync_points: Sequence[str] = (),
        left_sync_points: Sequence[str] = (),
        carried_providers: Sequence[str] = (),
    ) -> None:
        self.prm_name = prm_name
        self.prm = prm
        self.documents = documents
        self.stripped = stripped
        self.release = release
        self.carried_dependency_changes = list(carried_dependency_changes)
        self.left_dependency_changes = list(left_dependency_changes)
        self.carried_sync_points = list(carried_sync_points)
        self.left_sync_points = list(left_sync_points)
        self.carried_providers = list(carried_providers)

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form (without the documents)."""
        return {
            "prm": self.prm_name,
            "release": dict(self.release),
            "documents": list(self.documents.keys()),
            "stripped": {k: list(v) for k, v in self.stripped.items()},
            "carried": {
                "dependencyChanges": list(self.carried_dependency_changes),
                "synchronizationPoints": list(self.carried_sync_points),
                "providers": list(self.carried_providers),
            },
            "left": {
                "dependencyChanges": list(self.left_dependency_changes),
                "synchronizationPoints": list(self.left_sync_points),
            },
        }


#: The dependency change statuses of a finished change: it is not carried
#: over.
K_FINISHED_DEPENDENCY_CHANGE_STATUSES: tuple[str, ...] = ("completed", "cancelled")

#: The synchronization point states of a point not yet reached: it is carried
#: over.
K_OPEN_SYNC_POINT_STATES: tuple[str, ...] = ("open", "differences")

#: The author a new ``PRM``'s first revision entry names when the caller
#: names none.
K_RELEASE_FOLDER_AUTHOR = "tomspecs :spec-release-create"

#: The status a new release folder's ``PRM`` is written with.
K_NEW_RELEASE_STATUS = "planned"


def create_release_folder(
    model: Any,
    *,
    product: str,
    version: str,
    kind: str,
    line: Optional[str] = None,
    base: Optional[SpecReleaseFolderBase] = None,
    releases: Sequence[SpecRelease] = (),
    prm_name: Optional[str] = None,
    schemas: Any = None,
    date: Optional[str] = None,
    author: Optional[str] = None,
) -> SpecReleaseFolder:
    """The release folder of a release of *product* at *version* of *kind*
    created from *base* (``tom_specs_release_cycles.md`` §RCY-FLD-CRE): every
    base document with every heading change id stripped, a new ``PRM`` with
    its release part and the base's providers, unfinished dependency changes
    and open synchronization points, and with a *date* its first revision
    entry. Raises a :class:`SpecReleaseFolderRefusal`; the checks run in the
    order of :class:`SpecReleaseFolderRefusalCode`."""
    C = SpecReleaseFolderRefusalCode

    def refuse(code: str, message: str, *, concerns: Optional[str] = None, set: Any = None) -> None:
        raise SpecReleaseFolderRefusal(code, message, concerns=concerns, set=set)

    if kind not in K_RELEASE_KINDS:
        refuse(C.KIND_INVALID, f"the kind {kind} is none of {', '.join(K_RELEASE_KINDS)}", concerns=kind)
    if len(product) == 0:
        refuse(C.PRODUCT_MISSING, "the release names no product")
    if not K_RELEASE_VERSION_PATTERN.match(version):
        refuse(C.VERSION_INVALID, f"the version {version} is not semantic (major.minor.patch)", concerns=version)
    if kind == "initial" and base is not None:
        refuse(C.INITIAL_WITH_BASE, "the initial development is created without a base", concerns=base.prm_name)
    if kind != "initial" and base is None:
        refuse(C.BASE_MISSING, f"{_a(kind)} {kind} release is created from its base release")

    base_release: Optional[SpecRelease] = None
    if base is not None:
        try:
            base_release = SpecRelease.read(SpecDocumentSet(model, [(base.prm_name, base.prm)]))
        except SpecDocumentSetError:
            base_release = None
        if base_release is None:
            refuse(C.BASE_PRM_INVALID, f"{base.prm_name} is no release document (PRM)", concerns=base.prm_name)
        rel = base_release.release
        if rel.product != product:
            refuse(
                C.PRODUCT_MISMATCH,
                f"the base {base_release.label} is a release of "
                f"{rel.product if rel.product is not None else 'no product'}, not of {product}",
                concerns=base.prm_name,
            )
        if rel.status != "released":
            refuse(
                C.BASE_NOT_RELEASED,
                f"the base {base_release.label} is "
                f"{rel.status if rel.status is not None else 'without a status'}, not released"
                f"{'; a withdrawn release is never a base' if rel.status == 'withdrawn' else ''}",
                concerns=base.prm_name,
            )
        base_version = rel.version or ""
        if not K_RELEASE_VERSION_PATTERN.match(base_version):
            refuse(
                C.BASE_VERSION_INVALID,
                f"the base's version {'(none)' if len(base_version) == 0 else base_version} is not semantic",
                concerns=base.prm_name,
            )
        if compare_release_versions(version, base_version) <= 0:
            refuse(
                C.VERSION_NOT_ABOVE,
                f"the version {version} is not above the base {base_version}",
                concerns=base_version,
            )
        bump = release_version_bump(base_version, version)
        wanted = "major" if kind == "major" else ("minor" if kind == "minor" else "patch")
        if bump != wanted:
            step = "no major, minor or patch step" if bump is None else f"a {bump} step"
            tail = " of the production release" if kind == "emergency" else ""
            refuse(
                C.VERSION_BUMP,
                f"from {base_version}, {version} is {step}; "
                f"{_a(kind)} {kind} release is a {wanted} step{tail}",
                concerns=base_version,
            )

    name = prm_name if prm_name is not None else f"{product}.prm.tomspecs.yaml"
    release: dict[str, Optional[str]] = {
        "product": product,
        "version": version,
        "kind": kind,
        "line": line if line is not None else _line_of(version),
        "status": K_NEW_RELEASE_STATUS,
        "base": None if base_release is None else base_release.release.version,
    }
    builder = _PrmBuilder(model, schemas)
    builder.release(release)

    mine = [r for r in releases if r.release.product == product]
    if mine:
        probe_name = "\u0000new"
        probe = SpecDocument()
        probe.load_json(builder.doc.to_json())
        probe.set_form_field(builder.release_form, "status", "inWork")
        probe_release = SpecRelease.read(SpecDocumentSet(model, [(probe_name, probe)]))
        findings = [f for f in release_line_findings([*mine, probe_release]) if f.document == probe_name]
        for f in findings:
            if f.code == SpecReleaseFindingCode.PRM_VERSION:
                refuse(
                    C.VERSION_USED,
                    f"the version {version} of {product} is the version of {f.concerns} already",
                    concerns=f.concerns,
                )
        for f in findings:
            if f.code == SpecReleaseFindingCode.PRM_LINE_IN_WORK:
                refuse(
                    C.LINE_IN_WORK,
                    f"line {release['line']} of {product} has {f.concerns} in work "
                    "already; one release that is not an emergency is in work per line",
                    concerns=f.concerns,
                )

    documents: dict[str, Any] = {}
    stripped: dict[str, list[str]] = {}
    if base is not None:
        if base.documents:
            try:
                SpecDocumentSet.from_fragments(model, base.documents)
            except SpecDocumentSetError as e:
                refuse(
                    C.BASE_DOCUMENTS,
                    f"the base's documents do not form a document set: {e.message}",
                    set=e.to_json(),
                )
        for n, d in base.documents.items():
            copy = SpecDocument()
            copy.load_json(d.to_json())
            copy.embedded_binding = d.embedded_binding
            paths = sorted(copy.changes_paths)
            for p in paths:
                copy.set_changes(p, [])
            if paths:
                stripped[n] = paths
            documents[n] = copy

    carried_deps: list[str] = []
    left_deps: list[str] = []
    carried_sync: list[str] = []
    left_sync: list[str] = []
    providers: list[str] = []
    if base_release is not None and base is not None:
        if base_release.dependency_changes_error is not None:
            refuse(
                C.BASE_DEPENDENCY_CHANGES,
                "the base's dependency changes do not read "
                f"({base_release.dependency_changes_error})",
                concerns=base_release.dependency_changes_path,
            )
        for p in base_release.providers:
            builder.copy_item(base.prm, p.path, "providers", p.id)
            providers.append(p.id)
        for s in base_release.sync_points:
            if s.state is not None and s.state in K_OPEN_SYNC_POINT_STATES:
                builder.copy_item(base.prm, s.path, "synchronizationPoints", s.id)
                carried_sync.append(s.id)
            else:
                left_sync.append(s.id)
        entries: list[Any] = []
        for d in base_release.dependency_changes:
            if d.status is not None and d.status in K_FINISHED_DEPENDENCY_CHANGE_STATUSES:
                left_deps.append(d.id)
            else:
                entries.append(_owned_by(d, version))
                carried_deps.append(d.id)
        if entries:
            builder.dependency_changes(entries)

    if date is not None and len(date) > 0:
        frm = release.get("base")
        builder.revision(
            version=version,
            date=date,
            author=K_RELEASE_FOLDER_AUTHOR if author is None or len(author) == 0 else author,
            summary=f"The release document of {product}@{version} ({kind}) created"
            f"{'' if frm is None else f' from its base {frm}'}.",
        )

    return SpecReleaseFolder(
        prm_name=name,
        prm=builder.doc,
        documents=documents,
        stripped=stripped,
        release=release,
        carried_dependency_changes=carried_deps,
        left_dependency_changes=left_deps,
        carried_sync_points=carried_sync,
        left_sync_points=left_sync,
        carried_providers=providers,
    )


def _owned_by(d: Any, version: str) -> Any:
    """*d*'s entry as the release *version* carries it over: an entry this
    release needs becomes its own, the key dropped; any other unchanged."""
    if d.needed_by_version != version:
        return d.entry
    spec = d.entry.get("spec")
    needed_by = spec.get("neededBy") if isinstance(spec, dict) else None
    if not isinstance(spec, dict) or not isinstance(needed_by, dict):
        return d.entry
    kept = {k: v for k, v in needed_by.items() if k != "release"}
    new_spec = {k: (kept if k == "neededBy" else v) for k, v in spec.items()}
    return {k: (new_spec if k == "spec" else v) for k, v in d.entry.items()}


_NUMERIC = re.compile(r"[0-9]+")


def compare_release_versions(a: str, b: str) -> int:
    """Compares two semantic versions by precedence (Semantic Versioning,
    item 11). Negative when *a* is below *b*, 0 when equal, positive when
    above."""
    ca, pa = _split(a)
    cb, pb = _split(b)
    for i in range(3):
        c = _compare_numbers(ca[i] if i < len(ca) else "", cb[i] if i < len(cb) else "")
        if c != 0:
            return c
    if pa is None and pb is None:
        return 0
    if pa is None:
        return 1
    if pb is None:
        return -1
    xa = pa.split(".")
    xb = pb.split(".")
    for i in range(min(len(xa), len(xb))):
        na = _NUMERIC.fullmatch(xa[i]) is not None
        nb = _NUMERIC.fullmatch(xb[i]) is not None
        if na and nb:
            c = _compare_numbers(xa[i], xb[i])
        elif na:
            c = -1
        elif nb:
            c = 1
        else:
            c = _compare_code_units(xa[i], xb[i])
        if c != 0:
            return -1 if c < 0 else 1
    return -1 if len(xa) < len(xb) else (1 if len(xa) > len(xb) else 0)


def release_version_bump(base: str, version: str) -> Optional[str]:
    """Which part of *base*'s ``major.minor.patch`` rises to *version*:
    ``major``, ``minor``, ``patch``, or ``None``."""
    b, _ = _split(base)
    v, _ = _split(version)

    def at(x: list[str], i: int) -> str:
        return x[i] if i < len(x) else ""

    major = _compare_numbers(at(v, 0), at(b, 0))
    minor = _compare_numbers(at(v, 1), at(b, 1))
    patch = _compare_numbers(at(v, 2), at(b, 2))
    if major > 0:
        return "major" if at(v, 1) == "0" and at(v, 2) == "0" else None
    if major < 0:
        return None
    if minor > 0:
        return "minor" if at(v, 2) == "0" else None
    if minor < 0:
        return None
    return "patch" if patch > 0 else None


def _split(version: str) -> tuple[list[str], Optional[str]]:
    v = version
    plus = v.find("+")
    if plus >= 0:
        v = v[:plus]
    dash = v.find("-")
    pre = v[dash + 1:] if dash >= 0 else None
    core = (v[:dash] if dash >= 0 else v).split(".")
    return core, pre


def _compare_code_units(a: str, b: str) -> int:
    return -1 if a < b else (1 if a > b else 0)


def _compare_numbers(a: str, b: str) -> int:
    if len(a) != len(b):
        return -1 if len(a) < len(b) else 1
    return _compare_code_units(a, b)


def _a(word: str) -> str:
    """The article before *word*: ``an`` before a vowel, else ``a``."""
    return "an" if (word[0] if word else "x") in "aeiou" else "a"


def _line_of(version: str) -> str:
    dot = version.find(".")
    return f"{version[:max(dot, 0)]}.x"


class _PrmBuilder:
    """Writes a new ``PRM`` along the model's member names."""

    def __init__(self, model: Any, schemas: Any) -> None:
        self.model = model
        self.schemas = schemas
        root = next((r for r in model.roots if r.section_id == K_PRM_ROOT_SECTION_ID), None)
        if root is None:
            raise ValueError("the model has no release document root (PRM)")
        self.tree = build_som_meta_tree(model, root.type)
        self.doc = SpecDocument()
        self.doc.embedded_binding = SpecEmbeddedBinding(model)

    @property
    def _root(self) -> str:
        return self.tree.root.segment

    def _member(self, member: str) -> str:
        node = self.tree.root.child_by_member(member)
        return f"{self._root}/{member}" if node is None else f"{self._root}/{node.segment}"

    @property
    def release_form(self) -> str:
        """The release part's form path."""
        rel = self.tree.root.child_by_member("release")
        form = None if rel is None else rel.child_by_member("content")
        return f"{self._member('release')}/{'content' if form is None else form.segment}"

    def release(self, fields: dict[str, Optional[str]]) -> None:
        for key, value in fields.items():
            if value is not None and len(value) > 0:
                self.doc.set_form_field(self.release_form, key, value)

    def copy_item(self, frm: Any, item_path: str, member: str, id: str) -> None:
        """Appends a copy of the list item *item_path* of *frm* to the list
        member *member* of the root, with the section id *id*: every value
        under the item but its heading change ids."""
        new_path = self.doc.add_list_item(self._member(member), id)
        src = frm.to_json()
        dst = self.doc.to_json()

        def under(k: str) -> bool:
            return k == item_path or k.startswith(f"{item_path}/") or k.startswith(f"{item_path}-")

        def re_(k: str) -> str:
            return f"{new_path}{k[len(item_path):]}"

        for store in ("content", "forms", "headlines", "codeSpecs", "units"):
            values = src.get(store)
            if not isinstance(values, dict):
                continue
            for key, value in values.items():
                if not under(key):
                    continue
                dst.setdefault(store, {})[re_(key)] = value
        lists = src.get("lists")
        if isinstance(lists, dict):
            for key, value in lists.items():
                if not under(key) or not isinstance(value, dict):
                    continue
                ids = value.get("ids")
                entry: dict[str, Any] = {
                    "seq": value.get("seq"),
                    "items": [re_(str(i)) for i in value.get("items", [])],
                }
                if isinstance(ids, dict):
                    entry["ids"] = {re_(p): x for p, x in ids.items()}
                dst.setdefault("lists", {})[re_(key)] = entry
        self.doc.load_json(dst)

    def revision(self, *, version: str, date: str, author: str, summary: str) -> None:
        """The first entry of the revision history, when the model's release
        document has one."""
        if self.tree.root.child_by_member("revisionHistory") is None:
            return
        item = self.doc.add_list_item(self._member("revisionHistory"), "RVENT-REVS-1")
        self.doc.set_headline(item, version)
        form = f"{item}/content"
        self.doc.set_form_field(form, "version", version)
        self.doc.set_form_field(form, "date", date)
        self.doc.set_form_field(form, "author", author)
        self.doc.set_form_field(form, "summary", summary)

    def dependency_changes(self, entries: list[Any]) -> None:
        node = self.tree.root.child_by_member("dependencyChanges")
        content = None if node is None else node.child_by_member("content")
        set_embedded(
            self.doc,
            f"{self._member('dependencyChanges')}/{'content' if content is None else content.segment}",
            entries,
            model=self.model,
            schemas=self.schemas,
        )
