"""The checks of a release's ``PRM`` together with its set
(``tom_specs_model_rules.md`` §2.7, *the seven checks*;
``tom_specs_release_cycles.md`` §RCY-PRM-CHK). A port of
``tom_som_dart_runtime/lib/src/release/spec_release_checks.dart`` (by way of
the TypeScript runtime's ``release/spec_release_checks.ts``).

:func:`release_checks` runs the checks one release can decide alone:
references, categories, blocked features, heading change ids, defect details
and delivery. :func:`release_line_findings` runs the one that needs a
product's other releases: version, base and the releases in work per line.
"""

from __future__ import annotations

import re
from enum import Enum
from typing import Any, Iterable, Optional, Sequence

from ..spec_reflection import SpecReflection
from ..spec_section_id import effective_list_item_section_id
from .spec_change_items import K_RELEASE_VERSION_PATTERN, SpecChangeItemRef
from .spec_release import SpecRelease


class SpecReleaseFindingCode(Enum):
    """The code of a release finding: which check found it."""

    #: A reference of the ``PRM`` does not resolve.
    PRM_REFERENCE = "prmReference"
    #: A change item's category is not one the release's kind accepts; as
    #: info, a category the kind accepts only on a person's judgement.
    PRM_CATEGORY = "prmCategory"
    #: A category C item names a feature a dependency change of the ``PRM``
    #: needs while that change is still unavailable for the release.
    PRM_BLOCKED_FEATURE = "prmBlockedFeature"
    #: A heading change id names no item of the change set, or a qualified
    #: item of a release that is not taken in.
    PRM_UNNAMED_CHANGE = "prmUnnamedChange"
    #: An item ``specified`` or later appears in no heading's change ids.
    PRM_UNCHANGED_ITEM = "prmUnchangedItem"
    #: A category F item lacks part of its defect detail.
    PRM_DEFECT_DETAIL = "prmDefectDetail"
    #: A clarification's ``origin`` names this release, but no category F
    #: item of its change set.
    PRM_CLARIFICATION_ORIGIN = "prmClarificationOrigin"
    #: An item is ``delivered`` without a complete delivery record entry, or
    #: a ``released`` release lacks its delivery record or change report.
    PRM_DELIVERY = "prmDelivery"
    #: Two releases of one product have one version.
    PRM_VERSION = "prmVersion"
    #: A release's base is no release of the product, or not a released one.
    PRM_BASE = "prmBase"
    #: A second release that is not an emergency is in work on one line.
    PRM_LINE_IN_WORK = "prmLineInWork"


_CODE_ORDER = list(SpecReleaseFindingCode)


class SpecReleaseSeverity(Enum):
    """How much a release finding weighs."""

    #: The ``PRM`` is invalid.
    FINDING = "finding"
    #: Reported for a person; it does not make the ``PRM`` invalid.
    INFO = "info"


class SpecReleaseFinding:
    """One finding of the release checks."""

    def __init__(
        self,
        *,
        code: SpecReleaseFindingCode,
        document: str,
        path: str,
        message: str,
        severity: SpecReleaseSeverity = SpecReleaseSeverity.FINDING,
        field: Optional[str] = None,
        concerns: Optional[str] = None,
    ) -> None:
        self.code = code
        self.document = document
        self.path = path
        self.message = message
        self.severity = severity
        self.field = field
        self.concerns = concerns

    @property
    def is_info(self) -> bool:
        """Whether it is an info entry."""
        return self.severity is SpecReleaseSeverity.INFO

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form the corpus compares."""
        return {
            "code": self.code.value,
            "severity": self.severity.value,
            "document": self.document,
            "path": self.path,
            "field": self.field,
            "concerns": self.concerns,
            "message": self.message,
        }

    def __str__(self) -> str:
        info = " info" if self.is_info else ""
        field = "" if self.field is None else f" {self.field}"
        concerns = "" if self.concerns is None else f" ({self.concerns})"
        return f"[{self.code.value}{info}] {self.path}{field}{concerns}: {self.message}"


#: The release kinds, in the model's order (``ReleaseKind``).
K_RELEASE_KINDS: tuple[str, ...] = ("initial", "emergency", "patch", "minor", "major")

#: The change categories A to F, in the model's order (``ChangeCategory``).
K_CHANGE_CATEGORIES: tuple[str, ...] = (
    "aRequest", "bInternal", "cFeature", "dFix", "eCoreIdea", "fDefect",
)

#: Which categories each release kind takes (``tom_specs_release_cycles.md``
#: §RCY-MOD-KND): kind → category → the condition it is taken on, in the
#: model's order (``yes``, ``urgent``, ``fixSized``, ``notBlocked``). A
#: category a kind does not list is not accepted; the initial development
#: accepts none.
K_RELEASE_CATEGORY_TABLE: dict[str, dict[str, str]] = {
    "initial": {},
    "emergency": {"dFix": "urgent", "fDefect": "urgent"},
    "patch": {"aRequest": "fixSized", "dFix": "yes", "fDefect": "yes"},
    "minor": {
        "aRequest": "yes",
        "bInternal": "yes",
        "cFeature": "notBlocked",
        "dFix": "yes",
        "fDefect": "yes",
    },
    "major": {
        "aRequest": "yes",
        "bInternal": "yes",
        "cFeature": "yes",
        "dFix": "yes",
        "eCoreIdea": "yes",
        "fDefect": "yes",
    },
}


def release_category_condition(kind: str, category: str) -> Optional[str]:
    """The condition on which a release of *kind* takes an item of
    *category* (:data:`K_RELEASE_CATEGORY_TABLE`), or ``None`` when it does
    not take it."""
    return K_RELEASE_CATEGORY_TABLE.get(kind, {}).get(category)


#: The item statuses from ``specified`` on: the item has changed sections.
K_CHANGED_ITEM_STATUSES: tuple[str, ...] = ("specified", "realized", "delivered")

#: The item statuses of an item no longer taken by the release.
K_LEFT_ITEM_STATUSES: tuple[str, ...] = ("dropped", "moved")

#: The root causes whose defect may change only code.
K_CODE_ONLY_ROOT_CAUSES: tuple[str, ...] = ("f1TestNotDerived", "f2TestWrong")

#: The feature registry, by the section id of its entries' class.
K_FEATURE_REGISTRY: tuple[str, ...] = ("FPE",)

#: The requirement registries a change item's ``requirements`` name.
K_REQUIREMENT_REGISTRIES: tuple[str, ...] = ("FRE", "TERQ", "SECRQ", "ORRQ")

#: The stage registry.
K_STAGE_REGISTRY: tuple[str, ...] = ("STAGE",)

#: The deferred scope register of the Blueprint.
K_DEFERRED_REGISTRY: tuple[str, ...] = ("DFSCP",)

#: The shared sections register.
K_SHARED_SECTION_REGISTRY: tuple[str, ...] = ("SHSEC",)


def _js(v: Any) -> str:
    """*v* as JavaScript's template interpolation writes it (``None`` as
    ``null``)."""
    return "null" if v is None else str(v)


def release_registry_ids(model: Any, documents: Iterable[Any]) -> dict[str, dict[str, None]]:
    """The ids the list entries of *documents* declare, by the section id of
    their element class (``FPE``, ``FRE``, ``STAGE``, …): each entry's stored
    id, else its positional one, in list order (lists sorted by path). Each
    group is an insertion-ordered set (the keys of a ``dict``), as the
    reference's ``Set`` iterates."""
    refl = SpecReflection(model)
    ids: dict[str, dict[str, None]] = {}
    for d in documents:
        for list_path in sorted(d.list_paths):
            list_res = refl.resolve(list_path)
            field = list_res.field if list_res is not None else None
            pattern = field.section_id_pattern if field is not None else None
            stem = field.name if field is not None else list_path.split("/")[-1]
            items = d.list_items(list_path)
            for i, item in enumerate(items):
                res = refl.resolve(item)
                section_id = (
                    res.target_class.section_id
                    if res is not None and res.target_class is not None
                    else None
                )
                if section_id is None or section_id == "":
                    continue
                ids.setdefault(section_id, {}).setdefault(
                    effective_list_item_section_id(
                        d.item_section_id(item), pattern, i + 1, stem
                    ),
                    None,
                )
    return ids


def release_checks(doc_set: Any, *, at_gate: bool = False) -> list[SpecReleaseFinding]:
    """The checks of the release of *doc_set* (``tom_specs_model_rules.md``
    §2.7, checks 1 to 5 and 7; check 6 is :func:`release_line_findings`). A
    set without a ``PRM`` answers no finding. *at_gate*: the defect details
    are complete at a gate, so a missing part is a finding; before it, an
    info entry.

    The findings are sorted by code (in :class:`SpecReleaseFindingCode`
    order), then path, field, concerns and message."""
    release = SpecRelease.read(doc_set)
    if release is None:
        return []
    return release_findings(release, at_gate=at_gate)


def release_findings(release: SpecRelease, *, at_gate: bool = False) -> list[SpecReleaseFinding]:
    """:func:`release_checks` of a release already read."""
    c = _Checks(release, at_gate)
    c.references()
    c.categories()
    c.blocked_features()
    c.change_ids()
    c.defects()
    c.delivery()
    return sort_release_findings(c.out)


def sort_release_findings(findings: Iterable[SpecReleaseFinding]) -> list[SpecReleaseFinding]:
    """*findings* in the order :func:`release_checks` answers them."""
    return sorted(
        findings,
        key=lambda f: (
            _CODE_ORDER.index(f.code),
            f.path,
            f.field or "",
            f.concerns or "",
            f.message,
        ),
    )


def release_line_findings(releases: Sequence[SpecRelease]) -> list[SpecReleaseFinding]:
    """Check 6 of ``tom_specs_model_rules.md`` §2.7 over a product's
    releases: every version is unique in its product (``prmVersion``), every
    base is a release of the product that is released (``prmBase``), and at
    most one release that is not an emergency is in work per line
    (``prmLineInWork``). The releases are taken in the order given; so are
    the findings."""
    out: list[SpecReleaseFinding] = []
    seen: dict[str, SpecRelease] = {}
    in_work: dict[str, SpecRelease] = {}
    for r in releases:
        rel = r.release
        product = rel.product if rel.product is not None else ""
        version = rel.version
        if version is not None and version != "":
            key = f"{product}@{version}"
            earlier = seen.get(key)
            if earlier is not None:
                out.append(
                    SpecReleaseFinding(
                        code=SpecReleaseFindingCode.PRM_VERSION,
                        document=r.prm_name,
                        path=rel.path,
                        field="version",
                        concerns=earlier.prm_name,
                        message=(
                            f"version {version} of {product} is the version of "
                            f"{earlier.prm_name} too"
                        ),
                    )
                )
            else:
                seen[key] = r
        base = rel.base
        if base is not None and base != "" and rel.kind != "initial":
            found = None
            for o in releases:
                if o.release.product == rel.product and o.release.version == base:
                    found = o
                    break
            if found is None:
                out.append(
                    SpecReleaseFinding(
                        code=SpecReleaseFindingCode.PRM_BASE,
                        document=r.prm_name,
                        path=rel.path,
                        field="base",
                        concerns=base,
                        message=f"the base {base} is no release of {product}",
                    )
                )
            elif found.release.status != "released":
                status = (
                    found.release.status
                    if found.release.status is not None
                    else "without a status"
                )
                out.append(
                    SpecReleaseFinding(
                        code=SpecReleaseFindingCode.PRM_BASE,
                        document=r.prm_name,
                        path=rel.path,
                        field="base",
                        concerns=found.prm_name,
                        message=f"the base {base} is {status}, not released",
                    )
                )
        if rel.status == "inWork" and rel.kind != "emergency":
            line = release_line_of(rel)
            key = f"{product}@{line}"
            first = in_work.get(key)
            if first is not None:
                out.append(
                    SpecReleaseFinding(
                        code=SpecReleaseFindingCode.PRM_LINE_IN_WORK,
                        document=r.prm_name,
                        path=rel.path,
                        field="status",
                        concerns=first.prm_name,
                        message=(
                            f"line {line} of {product} has {first.prm_name} in work "
                            "already; one release that is not an emergency is in "
                            "work per line"
                        ),
                    )
                )
            else:
                in_work[key] = r
    return out


def release_line_of(release: Any) -> str:
    """The line of a release: its ``line``, else ``<major>.x`` of its
    version, else the empty string."""
    line = release.line
    if line is not None and line != "":
        return line
    version = release.version if release.version is not None else ""
    dot = version.find(".")
    return f"{version[:dot]}.x" if dot > 0 else ""


_ISO_DATE = re.compile(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}")


def _date(v: Optional[str]) -> Optional[str]:
    """The ``YYYY-MM-DD`` an ISO 8601 date or date-time starts with, or
    ``None``."""
    if v is None:
        return None
    m = _ISO_DATE.match(v)
    return None if m is None else m.group(0)


def dependency_change_available(d: Any, planned_release: Optional[str]) -> bool:
    """Whether the dependency change *d* is available for a release planned
    for *planned_release*: every todo it filed (at least one) is
    ``completed``, or its planned availability (else the entry's own
    ``due``) is not later than the planned release date."""
    if d.generated and all(g.status == "completed" for g in d.generated):
        return True
    due = _date(d.planned_availability if d.planned_availability is not None else d.due)
    planned = _date(planned_release)
    return due is not None and planned is not None and due <= planned


class _Checks:
    def __init__(self, r: SpecRelease, at_gate: bool) -> None:
        self.r = r
        self.at_gate = at_gate
        self.out: list[SpecReleaseFinding] = []
        self._declared: Optional[dict[str, dict[str, None]]] = None

    @property
    def doc(self) -> str:
        return self.r.prm_name

    def add(
        self,
        code: SpecReleaseFindingCode,
        path: str,
        message: str,
        *,
        field: Optional[str] = None,
        concerns: Optional[str] = None,
        info: bool = False,
    ) -> None:
        self.out.append(
            SpecReleaseFinding(
                code=code,
                document=self.doc,
                path=path,
                field=field,
                concerns=concerns,
                message=message,
                severity=SpecReleaseSeverity.INFO if info else SpecReleaseSeverity.FINDING,
            )
        )

    @property
    def taken(self) -> list[Any]:
        """The items still taken by the release."""
        return [i for i in self.r.change_items if i.status not in K_LEFT_ITEM_STATUSES]

    @property
    def item_ids(self) -> set[str]:
        return {i.id for i in self.r.change_items}

    @property
    def spec_documents(self) -> list[tuple[str, Any]]:
        """The documents of the set other than the ``PRM``, by name, in set
        order."""
        return [(n, self.r.set.get(n)) for n in self.r.set.names if n != self.r.prm_name]

    @property
    def declared(self) -> dict[str, dict[str, None]]:
        if self._declared is None:
            self._declared = release_registry_ids(
                self.r.set.model, [d for _, d in self.spec_documents]
            )
        return self._declared

    # 1. References

    def references(self) -> None:
        r = self.r
        rel = r.release
        P = SpecReleaseFindingCode.PRM_REFERENCE
        if rel.kind == "initial":
            if (rel.base or "") != "":
                self.add(
                    P,
                    rel.path,
                    f"the initial development has no base release, but names {rel.base}",
                    field="base",
                    concerns=rel.base,
                )
        elif (rel.base or "") == "":
            self.add(
                P,
                rel.path,
                "a release that is not the initial development names its base release",
                field="base",
            )
        else:
            self._version(rel.path, "base", rel.base, "the base release")
        for t in rel.taken_in:
            self._version(f"{t.path}/content", "version", t.version, "a release taken in")
        for p in rel.replays:
            self._version(f"{p.path}/content", "version", p.version, "a replayed release")

        blueprint_checked = r.blueprint_name is not None
        if not blueprint_checked:
            self.add(
                P,
                r.change_set_path.split("/")[0],
                "the set holds no Solution Blueprint: the references into it "
                "(features, requirements, stages, shared sections) are not checked",
                info=True,
            )

        def registry(
            path: str, field: str, ids: Iterable[str], registries: Sequence[str], what: str
        ) -> None:
            if not blueprint_checked:
                return
            for id in ids:
                if any(id in self.declared.get(g, ()) for g in registries):
                    continue
                self.add(
                    P,
                    path,
                    f"{what} {id} is declared by no entry of {', '.join(registries)} "
                    "in the set",
                    field=field,
                    concerns=id,
                )

        ids = self.item_ids

        def item(path: str, field: str, id: Optional[str], what: str) -> None:
            if id is None or id == "" or id in ids:
                return
            self.add(
                P, path, f"{what} {id} is no item of the change set", field=field, concerns=id
            )

        replayed = {p.version for p in rel.replays if p.version is not None}
        for i in r.change_items:
            registry(i.form_path, "features", i.features, K_FEATURE_REGISTRY, "feature")
            registry(
                i.form_path, "requirements", i.requirements, K_REQUIREMENT_REGISTRIES,
                "requirement",
            )
            registry(i.form_path, "stages", i.stages, K_STAGE_REGISTRY, "stage")
            replaces = i.replaces
            if replaces is not None and replaces != "":
                ref = SpecChangeItemRef.parse(replaces)
                if ref is None or not ref.qualified:
                    self.add(
                        P,
                        i.form_path,
                        f'replaces "{replaces}" is no item of a replayed release, '
                        "<version>:CHI-ITEM-<n>",
                        field="replaces",
                        concerns=replaces,
                    )
                elif ref.version not in replayed:
                    self.add(
                        P,
                        i.form_path,
                        f"replaces {replaces}, but {ref.version} is no release this "
                        "release replays",
                        field="replaces",
                        concerns=replaces,
                    )
            for g in (i.defect.same_gap_elsewhere if i.defect is not None else []):
                item(f"{g.path}/content", "closedBy", g.closed_by, "the closing item")

        provider_ids = {p.id for p in r.providers}

        def provider(path: str, field: str, id: Optional[str]) -> None:
            if id is None or id == "" or id in provider_ids:
                return
            self.add(
                P, path, f"provider {id} is no provider of the release", field=field, concerns=id
            )

        for s in r.sync_points:
            provider(f"{s.path}/content", "partnerProduct", s.partner_product)
            if s.shared_sections_path is not None:
                registry(
                    s.shared_sections_path,
                    "refs",
                    s.shared_sections,
                    K_SHARED_SECTION_REGISTRY,
                    "shared section",
                )

        for d in r.dependency_changes:
            at = d.address
            provider(at, "spec.provider", d.provider)
            self._interface(at, d.interface)
            later = d.needed_by_other_release(rel.version)
            if d.needed_by_release is not None:
                self._needed_by_release(at, d, rel.product)
            # A later release's change items are that release's.
            if not later:
                for id in d.needed_by_change_items:
                    item(at, "spec.neededBy.changeItems", id, "the change item")
            registry(
                at, "spec.neededBy.features", d.needed_by_features, K_FEATURE_REGISTRY, "feature"
            )
            registry(at, "spec.neededBy.stages", d.needed_by_stages, K_STAGE_REGISTRY, "stage")
            registry(
                at,
                "spec.neededBy.deferred",
                d.needed_by_deferred,
                K_DEFERRED_REGISTRY,
                "deferred item",
            )
            # As Dart interpolates it: a missing product or version reads
            # `null`.
            own = f"{_js(rel.product)}@{_js(rel.version)}#"
            for q in d.change_items:
                if not q.startswith(own):
                    continue
                item(at, "spec.changeItems", q[len(own):], "the change item")

        dlr = r.delivery_record
        registry(dlr.form_path, "stagesDelivered", dlr.stages_delivered, K_STAGE_REGISTRY, "stage")
        for e in dlr.items:
            item(f"{e.path}/content", "changeItem", e.change_item, "the change item")
        for s in dlr.switched_off:
            registry(
                f"{s.path}/content",
                "feature",
                [s.feature] if (s.feature or "") != "" else [],
                K_FEATURE_REGISTRY,
                "feature",
            )
        for f in dlr.feature_status:
            registry(
                f"{f.path}/content",
                "feature",
                [f.feature] if (f.feature or "") != "" else [],
                K_FEATURE_REGISTRY,
                "feature",
            )

    def _version(self, path: str, field: str, version: Optional[str], what: str) -> None:
        if version is None or version == "":
            return
        if K_RELEASE_VERSION_PATTERN.match(version):
            return
        self.add(
            SpecReleaseFindingCode.PRM_REFERENCE,
            path,
            f'{what} "{version}" is no release version (major.minor.patch)',
            field=field,
            concerns=version,
        )

    def _needed_by_release(self, at: str, d: Any, product: Optional[str]) -> None:
        field = "spec.neededBy.release"
        named = d.needed_by_product
        if named is not None and product is not None and named != product:
            self.add(
                SpecReleaseFindingCode.PRM_REFERENCE,
                at,
                f"the release {d.needed_by_release} that needs the dependency change "
                f"is one of {named}, not of {product}",
                field=field,
                concerns=d.needed_by_release,
            )
        self._version(at, field, d.needed_by_version, "the release that needs it")

    def _interface(self, at: str, path: Optional[str]) -> None:
        if path is None or path == "":
            return
        doc_set = self.r.set
        root = path.split("/")[0]
        known = any(x.section_id == root for x in doc_set.model.roots)
        name = doc_set.name_of(root) if known else None
        if known and name is None:
            self.add(
                SpecReleaseFindingCode.PRM_REFERENCE,
                at,
                f"the interface {path} is in a {root} document the set does not hold; "
                "it is not checked",
                field="spec.interface",
                concerns=path,
                info=True,
            )
            return
        if known and doc_set.get(name).has_values_under(path):
            return
        self.add(
            SpecReleaseFindingCode.PRM_REFERENCE,
            at,
            f"the interface {path} holds nothing in {name}"
            if known
            else f"the interface {path} names no document root of the model",
            field="spec.interface",
            concerns=path,
        )

    # 2. Categories

    def categories(self) -> None:
        kind = self.r.release.kind
        C = SpecReleaseFindingCode.PRM_CATEGORY
        if kind is None or kind not in K_RELEASE_CATEGORY_TABLE:
            self.add(
                C,
                self.r.release.path,
                "the release has no kind, so no category can be checked"
                if kind is None
                else f'the kind "{kind}" is no release kind ({", ".join(K_RELEASE_KINDS)})',
                field="kind",
                concerns=kind,
            )
            return
        for i in self.taken:
            category = i.category
            if category is None or category not in K_CHANGE_CATEGORIES:
                self.add(
                    C,
                    i.form_path,
                    f"{i.id} has no category"
                    if category is None
                    else f'{i.id} has the category "{category}", which is none of '
                    + ", ".join(K_CHANGE_CATEGORIES),
                    field="category",
                    concerns=category,
                )
                continue
            condition = release_category_condition(kind, category)
            if condition is None:
                if kind == "initial":
                    message = (
                        f"the initial development has no change set; {i.id} "
                        f"({category}) is not taken"
                    )
                else:
                    article = "an" if kind == "emergency" else "a"
                    message = f"{article} {kind} release takes no {category} item ({i.id})"
                self.add(C, i.form_path, message, field="category", concerns=category)
            elif condition == "urgent":
                self.add(
                    C,
                    i.form_path,
                    f"an emergency takes {i.id} ({category}) only when it is urgent: "
                    "confirmed by a person in the planning review",
                    field="category",
                    concerns=category,
                    info=True,
                )
            elif condition == "fixSized":
                self.add(
                    C,
                    i.form_path,
                    f"a patch takes {i.id} ({category}) only when it is fix-sized: "
                    "confirmed by a person in the planning review",
                    field="category",
                    concerns=category,
                    info=True,
                )

    # 3. Blocked features

    def blocked_features(self) -> None:
        planned = self.r.release.planned_release
        for i in self.taken:
            if i.category != "cFeature":
                continue
            for f in i.features:
                for d in self.r.dependency_changes:
                    if f not in d.needed_by_features:
                        continue
                    if dependency_change_available(d, planned):
                        continue
                    self.add(
                        SpecReleaseFindingCode.PRM_BLOCKED_FEATURE,
                        i.form_path,
                        f"feature {f} of {i.id} needs {d.id}, which is still "
                        "unavailable for this release",
                        field="features",
                        concerns=d.address,
                    )

    # 4. Heading change ids

    def change_ids(self) -> None:
        r = self.r
        ids = self.item_ids
        taken_in = {t.version for t in r.release.taken_in if t.version is not None}
        named: set[str] = set()
        for name in r.set.names:
            d = r.set.get(name)
            for path in sorted(d.changes_paths):
                for text in d.changes(path) or []:
                    ref = SpecChangeItemRef.parse(text)
                    if ref is None:
                        continue  # changesMalformed, the instance tier's
                    if not ref.qualified:
                        named.add(ref.id)
                        if ref.id in ids:
                            continue
                        self.add(
                            SpecReleaseFindingCode.PRM_UNNAMED_CHANGE,
                            r.change_set_path,
                            f"the heading change id {ref.id} names no item of the "
                            "change set",
                            concerns=path,
                        )
                    elif ref.version not in taken_in:
                        self.add(
                            SpecReleaseFindingCode.PRM_UNNAMED_CHANGE,
                            r.release.path,
                            f"the heading change id {ref} names release {ref.version}, "
                            "which is not taken in",
                            field="takenIn",
                            concerns=path,
                        )
        for i in r.change_items:
            if i.status not in K_CHANGED_ITEM_STATUSES:
                continue
            if i.id in named:
                continue
            if (
                i.category == "fDefect"
                and i.defect is not None
                and i.defect.root_cause in K_CODE_ONLY_ROOT_CAUSES
            ):
                continue
            self.add(
                SpecReleaseFindingCode.PRM_UNCHANGED_ITEM,
                i.path,
                f"{i.id} is {i.status} but no heading names it among its change ids",
            )

    # 5. Defect details

    def defects(self) -> None:
        r = self.r
        for i in self.taken:
            if i.category != "fDefect":
                continue
            d = i.defect
            at = d.path if d is not None else f"{i.path}/defectDetail"

            def missing(field: str, what: str, i: Any = i, at: str = at) -> None:
                self.add(
                    SpecReleaseFindingCode.PRM_DEFECT_DETAIL,
                    at,
                    f"{i.id} has no {what}"
                    + ("" if self.at_gate else " yet (a gate requires it)"),
                    field=field,
                    info=not self.at_gate,
                )

            if (d.root_cause if d is not None else None) in (None, ""):
                missing("rootCause", "root cause")
            if d is None or not d.clarifications:
                missing("clarifications", "clarification")
            if d is None or not d.regression_tests:
                missing("regressionTests", "regression test")
            runs = d.evidence if d is not None else []
            if not any(e.side == "base" and e.result == "fail" for e in runs):
                missing("evidence", "red run on the base (a base run that fails)")
            if not any(e.side == "release" and e.result == "pass" for e in runs):
                missing("evidence", "green run on the release (a release run that passes)")
            if (d.escape_note if d is not None else None) in (None, ""):
                missing("escapeNote", "escape note")

        version = r.release.version
        if version is None or version == "":
            return
        for _, d in self.spec_documents:
            for path in sorted(d.form_paths):
                raw = d.form_field(path, "origin")
                origin = None if raw is None else raw.strip()
                if origin is None or origin == "":
                    continue
                ref = SpecChangeItemRef.parse(origin)
                if ref is None or ref.version != version:
                    continue
                it = r.item(ref.id)
                if it is not None and it.category == "fDefect":
                    continue
                self.add(
                    SpecReleaseFindingCode.PRM_CLARIFICATION_ORIGIN,
                    r.change_set_path,
                    f"the clarification origin {origin} names no item of the change set"
                    if it is None
                    else f"the clarification origin {origin} names {ref.id}, which is "
                    "no category F item",
                    field="origin",
                    concerns=path,
                )

    # 7. Delivery

    def delivery(self) -> None:
        r = self.r
        dlr = r.delivery_record
        D = SpecReleaseFindingCode.PRM_DELIVERY
        for e in dlr.items:
            if e.delivered is not True:
                continue
            for field, v in e.conditions.items():
                if v is True:
                    continue
                who = e.change_item if e.change_item is not None else e.id
                self.add(
                    D,
                    f"{e.path}/content",
                    f"{who} is recorded delivered, but {field} "
                    + ("is false" if v is False else "is not recorded"),
                    field=field,
                    concerns=e.change_item,
                )
        for i in r.change_items:
            if i.status != "delivered":
                continue
            entry = next((e for e in dlr.items if e.change_item == i.id), None)
            if entry is None:
                self.add(
                    D,
                    i.form_path,
                    f"{i.id} is delivered, but the delivery record holds no entry for it",
                    field="status",
                )
            elif entry.delivered is not True:
                self.add(
                    D,
                    i.form_path,
                    f"{i.id} is delivered, but its delivery record entry says it is not",
                    field="status",
                    concerns=entry.path,
                )
        if r.release.status == "released":
            if not dlr.present:
                self.add(D, dlr.path, "the release is released, but has no delivery record")
            if (dlr.change_report or "") == "":
                self.add(
                    D,
                    dlr.form_path,
                    "the release is released, but its delivery record names no release "
                    "change report",
                    field="changeReport",
                )
