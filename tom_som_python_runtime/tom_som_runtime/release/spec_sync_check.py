"""The cross-product check over shared sections (``tom_specs_model_rules.md``
§9.7.1, ``tom_specs_release_cycles.md`` §RCY-SYN-CHK): two products that
share an interface each hold it in their own specification, declared one
interface by an entry of each side's shared sections register (``SHSEC``). A
port of ``tom_som_dart_runtime/lib/src/release/spec_sync_check.dart`` (by way
of the TypeScript runtime's ``release/spec_sync_check.ts``).

:func:`sync_check` is pure: it takes both sides' document sets and the agreed
versions as data and answers one verdict per shared section. Reading the
release folders and the agreed extracts, and writing the agreed versions, are
the caller's (``tomspecs :spec-sync-check``, ``:spec-sync-agree``).
"""

from __future__ import annotations

import re
from typing import Any, Optional, Sequence

from ..spec_document import SpecDocument
from ..spec_paths import spec_path_segments, split_list_item_segment
from ..spec_reflection import SpecReflection
from ..spec_section_id import effective_list_item_section_id
from .spec_version_compare import SpecCompareView, spec_compare_view_text


class SpecSyncVerdict:
    """The verdict on one shared section."""

    #: Both copies agree with the agreed version (under ``subset``: our copy
    #: is contained in the partner's).
    EQUAL = "equal"
    #: Only our copy differs from the agreed version: the partner follows.
    CHANGED_HERE = "changedHere"
    #: Only the partner's copy differs from the agreed version: we follow.
    CHANGED_THERE = "changedThere"
    #: Both copies differ from the agreed version, and differently; without
    #: an agreed version, the two copies differ.
    CONFLICT = "conflict"
    #: Declared on one side only, not paired, or a path that does not
    #: resolve.
    ONE_SIDED = "oneSided"
    #: The comparable values agree, but a place exists in one side's model
    #: version only.
    NOT_COMPARABLE = "notComparable"
    #: The partner's document set was not given or not readable.
    PARTNER_UNAVAILABLE = "partnerUnavailable"

    VALUES = (
        "equal",
        "changedHere",
        "changedThere",
        "conflict",
        "oneSided",
        "notComparable",
        "partnerUnavailable",
    )


#: The verdicts that are no difference: :attr:`SpecSyncResult.clean` holds
#: when every section has one of them.
K_SYNC_CLEAN_VERDICTS = (SpecSyncVerdict.EQUAL, SpecSyncVerdict.NOT_COMPARABLE)

#: The section id of the Solution Blueprint's root, which holds the register.
K_BLUEPRINT_SECTION_ID = "SBP"

#: The section id of the shared sections register's list.
K_SHARED_SECTIONS_LIST_ID = "SHSEC-SHAR-LST"


class SpecSharedSection:
    """One entry of a shared sections register (``SHSEC``)."""

    def __init__(
        self,
        *,
        path: str,
        id: str,
        name: Optional[str] = None,
        local_section: Optional[str] = None,
        partner_product: Optional[str] = None,
        partner_section: Optional[str] = None,
        role: Optional[str] = None,
        relation: str = "equal",
        agreed_version: Optional[str] = None,
    ) -> None:
        #: The entry's path.
        self.path = path
        #: Its id (``SHSEC-SHAR-<n>``).
        self.id = id
        #: The share's name: the entry's headline.
        self.name = name
        self.local_section = local_section
        self.partner_product = partner_product
        self.partner_section = partner_section
        self.role = role
        #: ``equal`` (the default when empty) or ``subset``.
        self.relation = relation
        #: The release whose agreed extract holds the last agreed state.
        self.agreed_version = agreed_version

    @property
    def form_path(self) -> str:
        """The path of the entry's form."""
        return f"{self.path}/content"

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "path": self.path,
            "id": self.id,
            "name": self.name,
            "localSection": self.local_section,
            "partnerProduct": self.partner_product,
            "partnerSection": self.partner_section,
            "relation": self.relation,
            "role": self.role,
            "agreedVersion": self.agreed_version,
        }


def _last(xs: Sequence[Any]) -> Any:
    return xs[-1]


def shared_sections_of(doc_set: Any) -> list[SpecSharedSection]:
    """The shared sections register of *doc_set*: every entry of every
    ``SHSEC-SHAR-LST`` list of its documents (the Blueprint first), each id
    once, in list order."""
    out: list[SpecSharedSection] = []
    seen: set[str] = set()
    blueprint = doc_set.name_of(K_BLUEPRINT_SECTION_ID)
    names = ([] if blueprint is None else [blueprint]) + [n for n in doc_set.names if n != blueprint]
    for name in names:
        doc = doc_set.get(name)
        lists = sorted(
            l
            for l in doc.list_paths
            if _last(spec_path_segments(l)) == K_SHARED_SECTIONS_LIST_ID
        )
        for lst in lists:
            items = doc.list_items(lst)
            for i, item in enumerate(items):
                id_ = effective_list_item_section_id(
                    doc.item_section_id(item), "SHSEC-SHAR-xxx", i + 1, "sharedSections"
                )
                if id_ in seen:
                    continue
                seen.add(id_)

                def f(field: str, item: str = item) -> Optional[str]:
                    v = doc.form_field(f"{item}/content", field)
                    v = None if v is None else v.strip()
                    return None if not v else v

                relation = f("relation")
                out.append(
                    SpecSharedSection(
                        path=item,
                        id=id_,
                        name=doc.headline(item),
                        local_section=f("localSection"),
                        partner_product=f("partnerProduct"),
                        partner_section=f("partnerSection"),
                        role=f("role"),
                        relation="equal" if relation is None else relation,
                        agreed_version=f("agreedVersion"),
                    )
                )
    return out


class SpecSyncSide:
    """One side of a check: a product and its document set, read with its
    own model (its model version stamp)."""

    def __init__(self, product: str, doc_set: Any, *, model_version: Optional[str] = None) -> None:
        #: The product's id, as the other side's register names it.
        self.product = product
        #: The product's documents.
        self.set = doc_set
        #: The model version stamp its documents were read with.
        self.model_version = model_version

    @property
    def model(self) -> Any:
        """The side's model."""
        return self.set.model


class SpecSyncAgreed:
    """The agreed version of one shared section: a fragment holding the
    section at *path*, read with *model* (default: our side's)."""

    def __init__(self, document: SpecDocument, path: str, *, model: Any = None) -> None:
        #: The fragment's document.
        self.document = document
        #: The section's path in it.
        self.path = path
        #: The model it was read with; ``None``: our side's.
        self.model = model


class SpecSyncDiffEntry:
    """One difference of a shared section: a value at *path* (relative to the
    section), *old* and *new_value* (``None``: absent on that side)."""

    def __init__(self, path: str, old: Optional[str], new_value: Optional[str]) -> None:
        self.path = path
        self.old = old
        self.new_value = new_value

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"path": self.path, "old": self.old, "new": self.new_value}


class SpecSyncSectionResult:
    """The verdict on one shared section."""

    def __init__(
        self,
        *,
        section: str,
        side: str,
        verdict: str,
        our_path: Optional[str] = None,
        partner_path: Optional[str] = None,
        relation: str = "equal",
        role: Optional[str] = None,
        reason: Optional[str] = None,
        entries: Optional[list[SpecSyncDiffEntry]] = None,
        not_comparable: Optional[list[str]] = None,
        our_change_items: Optional[list[str]] = None,
        partner_change_items: Optional[list[str]] = None,
        agreed: bool = False,
    ) -> None:
        #: The register entry's id on the side that declares it.
        self.section = section
        #: ``ours`` or ``partner``.
        self.side = side
        #: The verdict.
        self.verdict = verdict
        self.our_path = our_path
        self.partner_path = partner_path
        self.relation = relation
        self.role = role
        #: Why, for ``oneSided``, ``notComparable`` and ``partnerUnavailable``.
        self.reason = reason
        #: The differences.
        self.entries = entries or []
        #: The places only one side's model version has.
        self.not_comparable = not_comparable or []
        #: The change items the section's headings name, on each side.
        self.our_change_items = our_change_items or []
        self.partner_change_items = partner_change_items or []
        #: Whether an agreed version was compared with.
        self.agreed = agreed

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "section": self.section,
            "side": self.side,
            "ourPath": self.our_path,
            "partnerPath": self.partner_path,
            "relation": self.relation,
            "role": self.role,
            "verdict": self.verdict,
            "reason": self.reason,
            "agreed": self.agreed,
            "entries": [e.to_json() for e in self.entries],
            "notComparable": list(self.not_comparable),
            "ourChangeItems": list(self.our_change_items),
            "partnerChangeItems": list(self.partner_change_items),
        }


class SpecSyncResult:
    """What :func:`sync_check` answers."""

    def __init__(
        self,
        *,
        product: str,
        partner_product: str,
        partner_available: bool,
        sections: list[SpecSyncSectionResult],
    ) -> None:
        self.product = product
        self.partner_product = partner_product
        self.partner_available = partner_available
        #: One result per shared section: ours in register order, then the
        #: ones only the partner declares.
        self.sections = sections

    @property
    def clean(self) -> bool:
        """Whether every section is ``equal`` or ``notComparable``."""
        return all(s.verdict in K_SYNC_CLEAN_VERDICTS for s in self.sections)

    @property
    def counts(self) -> dict[str, int]:
        """The number of sections per verdict, every verdict named."""
        return {v: sum(1 for s in self.sections if s.verdict == v) for v in SpecSyncVerdict.VALUES}

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "product": self.product,
            "partnerProduct": self.partner_product,
            "partnerAvailable": self.partner_available,
            "clean": self.clean,
            "counts": self.counts,
            "sections": [s.to_json() for s in self.sections],
        }


def sync_check(
    ours: SpecSyncSide,
    partner: Optional[SpecSyncSide],
    *,
    partner_product: str,
    agreed: Optional[dict[str, SpecSyncAgreed]] = None,
    only: Optional[Sequence[str]] = None,
) -> SpecSyncResult:
    """Checks the shared sections *ours* declares with *partner_product*
    against the partner's copies (*partner*; ``None``: not given or not
    readable) and the agreed versions (*agreed*, by our register entry's id)
    (``tom_specs_release_cycles.md`` §RCY-SYN-CHK). *only* (a
    synchronization point's sections) keeps only those of our entries, and
    leaves out the partner's unpaired ones."""
    agreed = {} if agreed is None else agreed
    mine = [
        e
        for e in shared_sections_of(ours.set)
        if e.partner_product == partner_product and (only is None or e.id in only)
    ]
    sections: list[SpecSyncSectionResult] = []
    if partner is None:
        for e in mine:
            sections.append(
                SpecSyncSectionResult(
                    section=e.id,
                    side="ours",
                    our_path=e.local_section,
                    partner_path=e.partner_section,
                    relation=e.relation,
                    role=e.role,
                    verdict=SpecSyncVerdict.PARTNER_UNAVAILABLE,
                    reason=f"the documents of {partner_product} were not given or are not readable",
                    agreed=e.id in agreed,
                )
            )
        return SpecSyncResult(
            product=ours.product,
            partner_product=partner_product,
            partner_available=False,
            sections=sections,
        )

    theirs = [e for e in shared_sections_of(partner.set) if e.partner_product == ours.product]
    paired: set[str] = set()
    for e in mine:
        match = None
        for t in theirs:
            if (
                t.id not in paired
                and _same_place(partner.set, t.local_section, e.partner_section)
                and _same_place(ours.set, t.partner_section, e.local_section)
            ):
                match = t
                break
        if match is not None:
            paired.add(match.id)
        sections.append(_check(ours, partner, e, match, agreed.get(e.id)))
    if only is None:
        for t in theirs:
            if t.id in paired:
                continue
            sections.append(
                SpecSyncSectionResult(
                    section=t.id,
                    side="partner",
                    our_path=t.partner_section,
                    partner_path=t.local_section,
                    relation=t.relation,
                    role=_other_role(t.role),
                    verdict=SpecSyncVerdict.ONE_SIDED,
                    reason=(
                        f"{partner_product} declares {t.id}; {ours.product} "
                        f"declares no share of {t.partner_section or '(no path)'} "
                        "with it"
                    ),
                )
            )
    return SpecSyncResult(
        product=ours.product,
        partner_product=partner_product,
        partner_available=True,
        sections=sections,
    )


def _other_role(role: Optional[str]) -> Optional[str]:
    if role == "provider":
        return "consumer"
    if role == "consumer":
        return "provider"
    return None


def _or_dash(v: Optional[str], dash: str) -> str:
    return dash if v is None else v


def _check(
    ours: SpecSyncSide,
    partner: SpecSyncSide,
    e: SpecSharedSection,
    match: Optional[SpecSharedSection],
    agreed: Optional[SpecSyncAgreed],
) -> SpecSyncSectionResult:
    def result(
        verdict: str,
        *,
        reason: Optional[str] = None,
        entries: Optional[list[SpecSyncDiffEntry]] = None,
        not_comparable: Optional[list[str]] = None,
        our_items: Optional[list[str]] = None,
        partner_items: Optional[list[str]] = None,
    ) -> SpecSyncSectionResult:
        return SpecSyncSectionResult(
            section=e.id,
            side="ours",
            our_path=e.local_section,
            partner_path=e.partner_section,
            relation=e.relation,
            role=e.role,
            verdict=verdict,
            reason=reason,
            entries=entries,
            not_comparable=not_comparable,
            our_change_items=our_items,
            partner_change_items=partner_items,
            agreed=agreed is not None,
        )

    if match is None:
        return result(
            SpecSyncVerdict.ONE_SIDED,
            reason=(
                f"{partner.product} declares no share of "
                f"{_or_dash(e.partner_section, '(no path)')} with {ours.product}"
            ),
        )
    roles = {e.role, match.role}
    if len(roles) != 2 or "provider" not in roles or "consumer" not in roles:
        return result(
            SpecSyncVerdict.ONE_SIDED,
            reason=(
                "the two declarations do not pair a provider with a consumer "
                f"({_or_dash(e.role, '-')}, {_or_dash(match.role, '-')}): each consumer is "
                "checked against the provider only"
            ),
        )
    our_at = resolve_shared_section(ours.set, e.local_section)
    their_at = resolve_shared_section(partner.set, e.partner_section)
    if our_at is None:
        return result(
            SpecSyncVerdict.ONE_SIDED,
            reason=f"{_or_dash(e.local_section, '(no path)')} holds nothing in {ours.product}",
        )
    if their_at is None:
        return result(
            SpecSyncVerdict.ONE_SIDED,
            reason=f"{_or_dash(e.partner_section, '(no path)')} holds nothing in {partner.product}",
        )
    our_doc = ours.set.get(our_at.document)
    their_doc = partner.set.get(their_at.document)
    local_section = our_at.path
    partner_section = their_at.path
    o = shared_section_values(ours.model, our_doc, local_section)
    t = shared_section_values(partner.model, their_doc, partner_section)
    our_items = _change_items(our_doc, local_section)
    partner_items = _change_items(their_doc, partner_section)
    subset = e.relation == "subset"

    not_comparable: set[str] = set()

    def comparable_only(side: dict[str, str], other: Any, other_section: str) -> None:
        for key in list(side):
            if not _place_exists(other, other_section, key):
                not_comparable.add(key)
                del side[key]

    comparable_only(o, partner.model, partner_section)
    comparable_only(t, ours.model, local_section)
    a: Optional[dict[str, str]] = None
    if agreed is not None:
        a = shared_section_values(
            ours.model if agreed.model is None else agreed.model, agreed.document, agreed.path
        )
        for key in list(a):
            if not _place_exists(ours.model, local_section, key) or not _place_exists(
                partner.model, partner_section, key
            ):
                not_comparable.add(key)
                del a[key]
    nc = sorted(not_comparable)

    def settled(between: list[SpecSyncDiffEntry]) -> str:
        if between:
            return SpecSyncVerdict.CONFLICT
        return SpecSyncVerdict.EQUAL if not nc else SpecSyncVerdict.NOT_COMPARABLE

    if a is None:
        entries = _diff(o, t, subset)
        verdict = settled(entries)
    else:
        here = _diff(a, o)
        there = _diff(a, t, subset)
        if not here and not there:
            entries = []
            verdict = SpecSyncVerdict.EQUAL if not nc else SpecSyncVerdict.NOT_COMPARABLE
        elif not there:
            entries = here
            verdict = SpecSyncVerdict.CHANGED_HERE
        elif not here:
            entries = there
            verdict = SpecSyncVerdict.CHANGED_THERE
        else:
            entries = _diff(o, t, subset)
            verdict = settled(entries)
    return result(
        verdict,
        reason=(
            f"places one model version has only: {', '.join(nc)}"
            if verdict == SpecSyncVerdict.NOT_COMPARABLE
            else None
        ),
        entries=entries,
        not_comparable=nc,
        our_items=our_items,
        partner_items=partner_items,
    )


def _diff(frm: dict[str, str], to: dict[str, str], subset: bool = False) -> list[SpecSyncDiffEntry]:
    """The differences of *to* from *frm*, sorted by place. Under *subset*
    only the places *frm* holds count."""
    keys = set(frm)
    if not subset:
        keys |= set(to)
    out: list[SpecSyncDiffEntry] = []
    for k in sorted(keys):
        x = frm.get(k)
        y = to.get(k)
        if x != y:
            out.append(SpecSyncDiffEntry(k, x, y))
    return out


def _same_place(doc_set: Any, a: Optional[str], b: Optional[str]) -> bool:
    """Whether *a* and *b* name one place of *doc_set*."""
    if a is None or b is None:
        return False
    if a == b:
        return True
    x = resolve_shared_section(doc_set, a)
    y = resolve_shared_section(doc_set, b)
    return x is not None and y is not None and x.document == y.document and x.path == y.path


class SpecResolvedSection:
    """A section of a document set: the document's name and the section's
    storage path."""

    def __init__(self, document: str, path: str) -> None:
        #: The name of the document holding it.
        self.document = document
        #: Its path as the document stores it (list items by position).
        self.path = path


def _pattern_of(refl: SpecReflection, path: str) -> Optional[str]:
    res = refl.resolve(path)
    if res is None or res.field is None:
        return None
    return res.field.section_id_pattern


def resolve_shared_section(doc_set: Any, path: Optional[str]) -> Optional[SpecResolvedSection]:
    """The section *path* names in *doc_set*, or ``None`` when no document holds
    values under it. A segment may name a list item by its position or by its
    section id (stored or positional)."""
    if not path:
        return None
    refl = SpecReflection(doc_set.model)
    for n in doc_set.names:
        doc = doc_set.get(n)
        segs = spec_path_segments(path)
        cur = segs[0]
        if not doc.has_values_under(cur):
            continue
        ok = True
        for seg in segs[1:]:
            cand = f"{cur}/{seg}"
            if refl.resolve(cand) is not None and doc.has_values_under(cand):
                cur = cand
                continue
            found: Optional[str] = None
            for l in doc.list_paths:
                if not l.startswith(f"{cur}/") or "/" in l[len(cur) + 1:]:
                    continue
                items = doc.list_items(l)
                pattern = _pattern_of(refl, l)
                for i, it in enumerate(items):
                    id_ = effective_list_item_section_id(
                        doc.item_section_id(it), pattern, i + 1, _last(spec_path_segments(l))
                    )
                    if id_ == seg:
                        found = it
                        break
                if found is not None:
                    break
            if found is None:
                ok = False
                break
            cur = found
        if ok and doc.has_values_under(cur):
            return SpecResolvedSection(n, cur)
    return None


def _change_items(doc: SpecDocument, path: str) -> list[str]:
    """The heading change ids at and below *path*, sorted, each once."""
    out: set[str] = set()
    for p in doc.changes_paths:
        if p == path or p.startswith(f"{path}/") or _item_of(p, path):
            out.update(doc.changes(p) or [])
    return sorted(s for s in out if s)


def _item_of(p: str, path: str) -> bool:
    return re.match(f"{re.escape(path)}-[0-9]+(/|$)", p) is not None


def _place_exists(model: Any, section: str, key: str) -> bool:
    """Whether the relative place *key* of a section at *section* exists in
    *model*: its path resolves, list items read at any position."""
    refl = SpecReflection(model)
    res = refl.resolve(_place_path(section, key))
    if res is None:
        return False
    hash_ = key.find("#")
    if hash_ < 0:
        return True
    name = key[hash_ + 1:]
    if res.field is None:
        return False
    return any(f.name == name for f in res.field.form_fields)


_ITEM_KEY = re.compile(r"\[[^\]]*\]$")


def _place_path(section: str, key: str) -> str:
    """The document path of *key* under *section*."""
    k = key
    hash_ = k.find("#")
    if hash_ >= 0:
        k = k[:hash_]
    if k.endswith("@headline"):
        k = k[: len(k) - 9]
    if k.endswith("/"):
        k = k[:-1]
    raw = [s for s in k.split("/") if s]
    segs = [_ITEM_KEY.sub("-1", s, count=1) for s in raw]
    own = spec_path_segments(section)
    if raw and raw[0].startswith(f"{_last(own)}["):
        return "/".join(own[:-1] + segs)
    return "/".join([section] + segs)


def shared_section_values(model: Any, doc: SpecDocument, path: str) -> dict[str, str]:
    """Every value of the section at *path* of *doc*, keyed relative to it: a
    content leaf by its relative path, a form field ``<form path>#<field>``, a
    headline ``<path>@headline``; a list item's segment written
    ``<list>[<stored section id>]``. Derived places are left out; empty
    values are absent; texts are read as the release has them."""
    refl = SpecReflection(model)
    out: dict[str, str] = {}

    def under(p: str) -> bool:
        return p == path or p.startswith(f"{path}/") or _item_of(p, path)

    def text(v: str) -> str:
        return spec_compare_view_text(v, SpecCompareView.RELEASE).strip()

    key_cache: dict[str, str] = {}

    def key(p: str) -> str:
        k = key_cache.get(p)
        if k is None:
            k = _relative_key(doc, model, path, p)
            key_cache[p] = k
        return k

    def field_of(p: str) -> Any:
        res = refl.resolve(p)
        return None if res is None else res.field

    for p in doc.content_paths:
        if not under(p):
            continue
        f = field_of(p)
        if f is not None and (f.derived_from is not None or f.summary_of is not None):
            continue
        v = text(doc.content(p) or "")
        if v:
            out[key(p)] = v
    for p in doc.form_paths:
        if not under(p):
            continue
        f = field_of(p)
        if f is not None and (f.derived_from is not None or f.summary_of is not None):
            continue
        for name in doc.form_field_names(p):
            spec = None
            if f is not None:
                for x in f.form_fields:
                    if x.name == name:
                        spec = x
                        break
            if spec is not None and (
                spec.derived_from is not None
                or spec.inverse_of is not None
                or spec.summary_of is not None
            ):
                continue
            v = text(doc.form_field(p, name) or "")
            if v:
                out[f"{key(p)}#{name}"] = v
    for p in doc.headline_paths:
        if not under(p):
            continue
        v = (doc.headline(p) or "").strip()
        if not v:
            continue
        k = key(p)
        out["@headline" if not k else f"{k}@headline"] = v
    return out


def _relative_key(doc: SpecDocument, model: Any, section: str, p: str) -> str:
    """The key of *p* relative to *section*."""
    full = spec_path_segments(p)
    own = spec_path_segments(section)
    anchor = len(own)
    if len(full) >= anchor and full[anchor - 1] != _last(own):
        anchor -= 1
    out: list[str] = []
    prefix = "/".join(full[:anchor])
    for i in range(anchor, len(full)):
        seg = full[i]
        split = split_list_item_segment(seg)
        list_path = None if split is None else f"{prefix}/{split.base}"
        item_path = f"{prefix}/{seg}"
        if split is not None and item_path in doc.list_items(list_path):
            items = doc.list_items(list_path)
            pattern = _pattern_of(SpecReflection(model), list_path)
            id_ = effective_list_item_section_id(
                doc.item_section_id(item_path), pattern, items.index(item_path) + 1, split.base
            )
            out.append(f"{split.base}[{id_}]")
        else:
            out.append(seg)
        prefix = item_path
    return "/".join(out)


class SpecSectionExtract:
    """An extract: *document* holding the section at *path* and the
    *referenced* entries of its own document, *fragments* the entries of the
    other documents of the set, *external* the ids named but found in no
    document."""

    def __init__(
        self,
        document: SpecDocument,
        path: str,
        referenced: list[str],
        external: list[str],
        fragments: Optional[list["SpecExtractFragment"]] = None,
    ) -> None:
        #: The extract's document.
        self.document = document
        #: The section's path.
        self.path = path
        #: The paths of the referenced entries of the section's own document.
        self.referenced = referenced
        #: The ids referenced that no document holds an entry of.
        self.external = external
        #: A fragment per other document of the set holding referenced
        #: entries, in the set's order.
        self.fragments: list[SpecExtractFragment] = list(fragments or [])


class SpecExtractFragment:
    """A fragment of an extract (SOM §12.9): the document *name* of the set
    (its root *root_type*) with only the *referenced* entries kept, in their
    own model places."""

    def __init__(
        self,
        name: str,
        root_type: Optional[str],
        document: SpecDocument,
        referenced: list[str],
    ) -> None:
        #: The document's name in the set.
        self.name = name
        #: The root type the document populates.
        self.root_type = root_type
        #: The document with only the referenced entries kept.
        self.document = document
        #: The paths of the referenced entries.
        self.referenced = referenced


def extract_body_documents(text: str) -> list[str]:
    """The documents of an extract's text (SOM §12.9), in order: the text
    split at each line that is ``---`` alone (a YAML document separator), each
    part as written; a text without one is one document. The first is the
    fragment of the section's own document, each later one a fragment of
    another document of the set holding its referenced entries."""
    parts = re.split(r"^---$\n?", text, flags=re.M)
    return [parts[0]] + [p for p in parts[1:] if p.strip() != ""]


def section_extract(
    model: Any,
    doc: SpecDocument,
    path: str,
    set: Optional[Any] = None,  # noqa: A002 - the Dart runtime's name
) -> SpecSectionExtract:
    """The extract of the section at *path* of *doc*
    (``tom_specs_model_rules.md`` §9.7.1; SOM §12.9): a document holding the
    section's subtree and, one level deep, the list entries its reference
    fields name.

    An id *doc* holds no entry of is looked up in the other documents of
    *set* (a :class:`SpecDocumentSet`, the release's documents; *doc* itself,
    when the set holds it, is passed over): the first document that holds it
    gives the entry, the Blueprint looked in last, since a Phase 3 document
    holds the full entry of an id the Blueprint summarises. Each document
    that gives an entry becomes a fragment of its own
    (:attr:`SpecSectionExtract.fragments`, in the set's order): the document
    with only those entries kept, in their own model places. The ids no
    document holds are answered in :attr:`SpecSectionExtract.external`."""
    refl = SpecReflection(model)

    # The ids the section's reference fields name.
    ids: list[str] = []
    for p in doc.form_paths:
        if not (p == path or p.startswith(f"{path}/") or _item_of(p, path)):
            continue
        res = refl.resolve(p)
        f = None if res is None else res.field
        specs = [] if f is None else f.form_fields
        for spec in specs:
            if not spec.refers_to:
                continue
            v = doc.form_field(p, spec.name) or ""
            for id_ in v.split(","):
                t = id_.strip()
                if t and t not in ids:
                    ids.append(t)
    referenced: list[str] = []
    missing: list[str] = []
    for id_ in ids:
        at = _item_with_id(doc, model, id_)
        if at is None:
            missing.append(id_)
        elif not (at == path or at.startswith(f"{path}/") or _item_of(at, path)):
            referenced.append(at)

    # The ids the section's own document does not hold, from the other
    # documents of the set.
    blueprint = (
        None if set is None or set.blueprint_root is None else set.name_of(set.blueprint_root)
    )
    others: list[str] = []
    if set is not None:
        others = [n for n in set.names if n != blueprint and set[n] is not doc]
        if blueprint is not None and set[blueprint] is not doc:
            others.append(blueprint)
    found: dict[str, list[str]] = {}
    external: list[str] = []
    for id_ in missing:
        holder: Optional[str] = None
        for n in others:
            at = _item_with_id(set[n], model, id_)
            if at is None:
                continue
            found.setdefault(n, []).append(at)
            holder = n
            break
        if holder is None:
            external.append(id_)
    fragments: list[SpecExtractFragment] = []
    if set is not None:
        for n in set.names:
            paths = found.get(n)
            if paths is not None:
                fragments.append(
                    SpecExtractFragment(n, set.root_of(n), _keep_only(set[n], paths), paths)
                )
    return SpecSectionExtract(
        _keep_only(doc, [path] + referenced),
        path,
        referenced,
        external,
        fragments,
    )


def _keep_only(doc: SpecDocument, roots: list[str]) -> SpecDocument:
    """A copy of *doc* holding only the subtrees at *roots* and the list
    structure that holds them."""
    roots = list(dict.fromkeys(roots))
    out = SpecDocument()
    out.model_version = doc.model_version
    out.load_json(doc.to_json())

    def keep(p: str) -> bool:
        for r in roots:
            if (
                p == r
                or p.startswith(f"{r}/")
                or _item_of(p, r)
                or r.startswith(f"{p}/")
                or _item_of(r, p)
            ):
                return True
        return False

    # Keep the subtrees and the list structure that holds them; drop
    # everything else.
    for p in list(out.content_paths):
        if not keep(p):
            out.set_content(p, "")
    for p in list(out.form_paths):
        if keep(p):
            continue
        for n in list(out.form_field_names(p)):
            out.set_form_field(p, n, "")
    for p in list(out.headline_paths):
        if not keep(p):
            out.set_headline(p, "")
    for p in list(out.code_spec_paths):
        if not keep(p):
            out.set_code_spec(p, "")
    for p in list(out.units_paths):
        if not keep(p):
            out.set_units(p, "")
    for p in list(out.changes_paths):
        if not keep(p):
            out.set_changes(p, [])
    for l in list(out.list_paths):
        for item in list(reversed(out.list_items(l))):
            if keep(item) or out.has_values_under(item):
                break
            out.remove_list_item(item)
    return out


def align_extract(model: Any, fragment: SpecDocument, reference: SpecDocument, path: str) -> SpecDocument:
    """*fragment*, an extract of the section at *path*, with each list item
    along *path* at the position *path* names. Changes *fragment* and
    returns it."""
    prefix = ""
    for seg in spec_path_segments(path):
        target = seg if prefix == "" else f"{prefix}/{seg}"
        split = split_list_item_segment(seg)
        if split is not None and prefix != "":
            list_path = f"{prefix}/{split.base}"
            id_ = reference.item_section_id(target)
            items = fragment.list_items(list_path)
            if id_ is not None and not (
                target in items and fragment.item_section_id(target) == id_
            ):
                at = [i for i in items if fragment.item_section_id(i) == id_]
                if len(at) == 1 and items.index(at[0]) < split.seq - 1:
                    while len(fragment.list_items(list_path)) < split.seq:
                        fragment.add_list_item(list_path)
                    fragment.move_list_item(model, at[0], split.seq - 1)
        prefix = target
    return fragment


def _item_with_id(doc: SpecDocument, model: Any, id_: str) -> Optional[str]:
    """The path of the list item of *doc* whose effective section id is
    *id_*."""
    refl = SpecReflection(model)
    for l in doc.list_paths:
        items = doc.list_items(l)
        pattern: Optional[str] = None
        for i, it in enumerate(items):
            stored = doc.item_section_id(it)
            if stored == id_:
                return it
            if stored is not None:
                continue
            if pattern is None:
                pattern = _pattern_of(refl, l) or ""
            eff = effective_list_item_section_id(
                None, pattern or None, i + 1, _last(spec_path_segments(l))
            )
            if eff == id_:
                return it
    return None
