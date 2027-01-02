"""Two versions of one TomSpecs document compared value by value
(``tom_specs_release_cycles.md`` §RCY-MRK-RND; the change report format,
``tom_specs_change_report.md``) — a port of
``tom_som_dart_runtime/lib/src/release/spec_version_compare.dart`` (by way of
the TypeScript runtime's ``release/spec_version_compare.ts``).

:func:`compare_spec_versions` works per document and per section, never on
the whole document's text: content values, form fields by name, headlines,
``codeSpec`` and ``units``, list items matched by their section id, and
embedded values (SOM §11.3 rule 7) by their entries' item key. Every change
is ``added``, ``removed`` or ``changed``. The round end
(``spec_round_end.py``) and the semantic diff build on its result.
"""

from __future__ import annotations

import re
from typing import Any, Callable, Iterable, Optional

from ..spec_embedded import (
    _dart_string,
    is_embedded_rendition_text,
    parse_embedded_yaml,
    spec_embedded_content_at,
)
from ..spec_json_schema import is_json_number
from ..spec_meta_bridge import build_som_meta_tree
from ..spec_reflection import SpecReflection
from ..spec_review_annotations import (
    K_SPEC_HEADLINE_FIELD,
    apply_inline_marks_text,
    release_clean_text,
    remove_annotation_blocks_text,
)
from ..spec_section_id import effective_list_item_section_id
from ..spec_value_markdown import spec_normalize_value_markdown, spec_value_is_markdown
from .spec_change_marks import spec_change_section_of


class SpecCompareView:
    """How :func:`compare_spec_versions` reads a value before it compares
    it."""

    #: As the release has it: every release change mark accepted, every
    #: review mark rejected, the comment, question and conflict blocks removed
    #: (SOM §11.9.3, §11.9.5) — an annotation is review state, not a change of
    #: the specification.
    RELEASE = "release"
    #: As written: marks and annotation blocks are part of the text.
    RAW = "raw"


class SpecVersionChangeKind:
    """What happened to a value, an item or a list."""

    #: It is in the later version only.
    ADDED = "added"
    #: It is in the earlier version only.
    REMOVED = "removed"
    #: It is in both, different.
    CHANGED = "changed"

    VALUES = ("added", "removed", "changed")


class SpecVersionValueKind:
    """What a :class:`SpecVersionChange` is about, in the order changes sort
    by."""

    #: A content or scalar leaf; an embedded value too.
    CONTENT = "content"
    #: A form field, by its name (:attr:`SpecVersionChange.field`).
    FORM_FIELD = "formField"
    #: A stored headline.
    HEADLINE = "headline"
    #: A section's ``codeSpec`` routing marker.
    CODE_SPEC = "codeSpec"
    #: A section's generation units.
    UNITS = "units"
    #: A list item, added or removed with everything under it.
    ITEM = "item"
    #: A list item kept whose section id changed (a rename).
    ITEM_ID = "itemId"
    #: A list whose items kept in both versions stand in another order.
    ORDER = "order"

    VALUES = ("content", "formField", "headline", "codeSpec", "units", "item", "itemId", "order")


_WHAT_ORDER = SpecVersionValueKind.VALUES


def _cmp(a: str, b: str) -> int:
    return -1 if a < b else (1 if a > b else 0)


class SpecEmbeddedChange:
    """One change of an embedded value (SOM §11.3 rule 7), by the item key of
    its entry: a whole entry added or removed, or one place in an entry (or
    in a value that is no keyed list) changed, added or removed."""

    def __init__(
        self,
        *,
        kind: str,
        key: Optional[str],
        pointer: str,
        old_value: Any = None,
        new_value: Any = None,
    ) -> None:
        #: What happened.
        self.kind = kind
        #: The entry's item-key value (``DEP-2``), or ``None`` when the value
        #: is no list keyed by an item key.
        self.key = key
        #: The JSON Pointer of the place inside the entry (or the value):
        #: ``''`` for the whole entry, ``/spec/form``.
        self.pointer = pointer
        #: The value before (the JSON data model), ``None`` when added.
        self.old_value = old_value
        #: The value after, ``None`` when removed.
        self.new_value = new_value

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "kind": self.kind,
            "key": self.key,
            "pointer": self.pointer,
            "old": self.old_value,
            "new": self.new_value,
        }


class SpecVersionChange:
    """One change between two versions of a document."""

    def __init__(
        self,
        *,
        kind: str,
        what: str,
        path: str,
        section: str,
        from_path: Optional[str] = None,
        field: Optional[str] = None,
        section_id: Optional[str] = None,
        old_value: Optional[str] = None,
        new_value: Optional[str] = None,
        embedded: Optional[list[SpecEmbeddedChange]] = None,
    ) -> None:
        #: What happened.
        self.kind = kind
        #: What it is about.
        self.what = what
        #: The value's path in the later version (an item's path; a list's
        #: path for ``order``); in the earlier version for a removal.
        self.path = path
        #: The section the change belongs to — the section whose heading
        #: change ids record it (SOM §11.2).
        self.section = section
        #: The same place's path in the earlier version, ``None`` when added.
        self.from_path = from_path
        #: A form field's name; ``@headline``, ``@codeSpec``, ``@units`` for
        #: those values; ``None`` otherwise.
        self.field = field
        #: For ``item`` and ``itemId``: the item's section id.
        self.section_id = section_id
        #: The text before as written (``None`` when added).
        self.old_value = old_value
        #: The text after as written (``None`` when removed).
        self.new_value = new_value
        #: For an embedded value: its changes by entry, in order.
        self.embedded = embedded

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "kind": self.kind,
            "what": self.what,
            "path": self.path,
            "fromPath": self.from_path,
            "field": self.field,
            "section": self.section,
            "sectionId": self.section_id,
            "old": self.old_value,
            "new": self.new_value,
            "embedded": None if self.embedded is None else [e.to_json() for e in self.embedded],
        }


class SpecVersionComparison:
    """What :func:`compare_spec_versions` answers."""

    def __init__(self, changes: list[SpecVersionChange], renamed: dict[str, str]) -> None:
        #: Every change, ordered by path, then the kind of value, then the
        #: field.
        self.changes = changes
        #: The items matched in both versions whose path differs: earlier
        #: path → later path.
        self.renamed = renamed

    @property
    def is_empty(self) -> bool:
        """Whether the two versions are equal (as the view reads them)."""
        return len(self.changes) == 0

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"changes": [c.to_json() for c in self.changes], "renamed": dict(self.renamed)}


def spec_compare_view_text(value: str, view: str) -> str:
    """*value* read as *view* reads it (:class:`SpecCompareView`)."""
    if view == SpecCompareView.RAW:
        return value
    if "{" in value or ">" in value:
        return release_clean_text(remove_annotation_blocks_text(value))
    return value


def spec_round_original_text(value: str) -> str:
    """*value* as the round began: every inline mark rejected — the release's
    change marks and the reviewers' proposals alike — and every comment,
    question and conflict block removed."""
    if "{" in value or ">" in value:
        return apply_inline_marks_text(remove_annotation_blocks_text(value), False)
    return value


#: The item path of a list item: ``<list>-<n>``.
_ITEM_PATH = re.compile(r"(.*)-([0-9]+)")


def _is_under(path: str, prefix: str) -> bool:
    return path == prefix or path.startswith(f"{prefix}/")


def _by_depth_key(s: str) -> tuple[int, str]:
    return (s.count("/"), s)


def _renamed_path(renamed: dict[str, str], path: str) -> str:
    """*path* carried through *renamed* by its longest renamed prefix."""
    if not renamed:
        return path
    best: Optional[str] = None
    for old in renamed:
        if _is_under(path, old) and (best is None or len(old) > len(best)):
            best = old
    return path if best is None else f"{renamed[best]}{path[len(best):]}"


def compare_spec_versions(
    from_doc: Any,
    to_doc: Any,
    *,
    model: Any = None,
    view: str = SpecCompareView.RELEASE,
    schemas: Any = None,
) -> SpecVersionComparison:
    """*from_doc* and *to_doc*, two versions of one document, compared value
    by value (``tom_specs_release_cycles.md`` §RCY-MRK-RND): list items
    matched by their section id (stored, else positional), then by path; the
    values of every section compared one by one; embedded values (*model*
    given) compared as data by entry. *view* reads each text before it is
    compared (default ``release``)."""
    frm = from_doc
    to = to_doc
    ids = _ItemIds(model)

    inverse: dict[str, str] = {}
    forward: dict[str, str] = {}

    def old_of(p: str) -> str:
        return _renamed_path(inverse, p)

    def new_of(p: str) -> str:
        return _renamed_path(forward, p)

    kept: set[str] = set()
    added: list[str] = []
    changes: list[SpecVersionChange] = []

    def under_added(p: str) -> bool:
        return any(_is_under(p, a) for a in added)

    for lst in sorted(to.list_paths, key=_by_depth_key):
        if under_added(lst):
            continue
        old_list = old_of(lst)
        old_items = frm.list_items(old_list)
        new_items = to.list_items(lst)
        by_id: dict[str, str] = {}
        for i, it in enumerate(old_items):
            id_ = ids.of(frm, old_list, it, i + 1)
            if id_ is not None and id_ not in by_id:
                by_id[id_] = it
        match: dict[str, str] = {}
        claimed: set[str] = set()

        def claim(o: str) -> bool:
            if o in claimed:
                return False
            claimed.add(o)
            return True

        for i, it in enumerate(new_items):
            id_ = ids.of(to, lst, it, i + 1)
            o = None if id_ is None else by_id.get(id_)
            if o is not None and claim(o):
                match[it] = o
        for it in new_items:
            if it in match:
                continue
            o = old_of(it)
            if o in old_items and claim(o):
                match[it] = o
        common: list[str] = []
        for i, it in enumerate(new_items):
            o = match.get(it)
            if o is None:
                added.append(it)
                changes.append(
                    SpecVersionChange(
                        kind=SpecVersionChangeKind.ADDED,
                        what=SpecVersionValueKind.ITEM,
                        path=it,
                        section=it,
                        section_id=ids.of(to, lst, it, i + 1),
                    )
                )
                continue
            kept.add(o)
            common.append(it)
            if o != it:
                inverse[it] = o
                forward[o] = it
            old_id = ids.of(frm, old_list, o, old_items.index(o) + 1)
            new_id = ids.of(to, lst, it, i + 1)
            if old_id != new_id:
                changes.append(
                    SpecVersionChange(
                        kind=SpecVersionChangeKind.CHANGED,
                        what=SpecVersionValueKind.ITEM_ID,
                        path=it,
                        from_path=o,
                        section=it,
                        section_id=new_id,
                        old_value=old_id,
                        new_value=new_id,
                    )
                )
        old_order = [o for o in old_items if o in claimed]
        new_order = [match[n] for n in common]
        if old_order != new_order:

            def _oid(o: str) -> str:
                v = ids.of(frm, old_list, o, old_items.index(o) + 1)
                return o if v is None else v

            def _nid(n: str) -> str:
                v = ids.of(to, lst, n, new_items.index(n) + 1)
                return n if v is None else v

            changes.append(
                SpecVersionChange(
                    kind=SpecVersionChangeKind.CHANGED,
                    what=SpecVersionValueKind.ORDER,
                    path=lst,
                    from_path=old_list,
                    section=lst,
                    old_value=",".join(_oid(o) for o in old_order),
                    new_value=",".join(_nid(n) for n in common),
                )
            )

    old_items_all: set[str] = set()
    for lst in frm.list_paths:
        old_items_all.update(frm.list_items(lst))

    def live_old(old: str) -> bool:
        prefix = ""
        for s in old.split("/"):
            prefix = s if prefix == "" else f"{prefix}/{s}"
            if prefix in old_items_all and prefix not in kept:
                return False
        return True

    removed_items: list[str] = []
    for lst in sorted(frm.list_paths, key=_by_depth_key):
        if not live_old(lst):
            continue
        items = frm.list_items(lst)
        for i, it in enumerate(items):
            if it in kept:
                continue
            if any(_is_under(it, r) for r in removed_items):
                continue
            removed_items.append(it)
            changes.append(
                SpecVersionChange(
                    kind=SpecVersionChangeKind.REMOVED,
                    what=SpecVersionValueKind.ITEM,
                    path=it,
                    from_path=it,
                    section=it,
                    section_id=ids.of(frm, lst, it, i + 1),
                )
            )

    # --- the values -------------------------------------------------------
    reflection = None if model is None else SpecReflection(model)

    def markdown(p: str, field: Optional[str]) -> bool:
        return reflection is not None and spec_value_is_markdown(reflection, p, field)

    embedded_defs: dict[str, Any] = {}

    def embedded_at(p: str) -> Any:
        if model is None:
            return None
        if p not in embedded_defs:
            embedded_defs[p] = spec_embedded_content_at(model, p)
        return embedded_defs[p]

    def value(
        what: str,
        p: str,
        field: Optional[str],
        a: Optional[str],
        b: Optional[str],
        old: str,
    ) -> None:
        na = a or ""
        nb = b or ""
        textual = what in (
            SpecVersionValueKind.CONTENT,
            SpecVersionValueKind.FORM_FIELD,
            SpecVersionValueKind.HEADLINE,
        )
        va = spec_compare_view_text(na, view) if textual else na
        vb = spec_compare_view_text(nb, view) if textual else nb
        defn = embedded_at(p) if what == SpecVersionValueKind.CONTENT else None
        emb: Optional[list[SpecEmbeddedChange]] = None
        if defn is not None and va and vb:
            pa = _read_embedded(va)
            pb = _read_embedded(vb)
            if pa is not None and pb is not None:
                emb = diff_embedded_values(pb[0], pa[0], item_key=defn.item_key)
                if not emb:
                    return
        if emb is None and va == vb:
            return
        if (
            emb is None
            and what != SpecVersionValueKind.HEADLINE
            and textual
            and markdown(p, field)
            and spec_normalize_value_markdown(va) == spec_normalize_value_markdown(vb)
        ):
            return
        if not nb:
            kind = SpecVersionChangeKind.ADDED
        elif not na:
            kind = SpecVersionChangeKind.REMOVED
        else:
            kind = SpecVersionChangeKind.CHANGED
        at = old if kind == SpecVersionChangeKind.REMOVED else p
        changes.append(
            SpecVersionChange(
                kind=kind,
                what=what,
                path=at,
                from_path=None if kind == SpecVersionChangeKind.ADDED else old,
                field=field,
                section=(
                    spec_change_section_of(at)
                    if what in (SpecVersionValueKind.CONTENT, SpecVersionValueKind.FORM_FIELD)
                    else at
                ),
                old_value=nb or None,
                new_value=na or None,
                embedded=emb,
            )
        )

    def store(
        what: str,
        new_paths: Iterable[str],
        old_paths: Iterable[str],
        field: Optional[str],
        read: Callable[[Any, str], Optional[str]],
    ) -> None:
        seen: set[str] = set()
        for p in sorted(new_paths):
            if under_added(p):
                continue
            o = old_of(p)
            seen.add(o)
            value(what, p, field, read(to, p), read(frm, o), o)
        for o in sorted(old_paths):
            if o in seen or not live_old(o):
                continue
            p = new_of(o)
            if read(to, p):
                continue
            value(what, p, field, None, read(frm, o), o)

    store(
        SpecVersionValueKind.CONTENT,
        list(to.content_paths),
        list(frm.content_paths),
        None,
        lambda d, p: d.content(p),
    )
    form_paths: dict[str, None] = dict.fromkeys(to.form_paths)
    for o in frm.form_paths:
        if live_old(o):
            form_paths.setdefault(new_of(o), None)
    form_fields: list[tuple[str, str]] = []
    for p in form_paths:
        if under_added(p):
            continue
        names: dict[str, None] = dict.fromkeys(to.form_field_names(p))
        for n in frm.form_field_names(old_of(p)):
            names.setdefault(n, None)
        for f in names:
            form_fields.append((p, f))
    form_fields.sort()
    for p, f in form_fields:
        o = old_of(p)
        value(SpecVersionValueKind.FORM_FIELD, p, f, to.form_field(p, f), frm.form_field(o, f), o)
    store(
        SpecVersionValueKind.HEADLINE,
        list(to.headline_paths),
        list(frm.headline_paths),
        K_SPEC_HEADLINE_FIELD,
        lambda d, p: d.headline(p),
    )
    store(
        SpecVersionValueKind.CODE_SPEC,
        list(to.code_spec_paths),
        list(frm.code_spec_paths),
        "@codeSpec",
        lambda d, p: d.code_spec(p),
    )
    store(
        SpecVersionValueKind.UNITS,
        list(to.units_paths),
        list(frm.units_paths),
        "@units",
        lambda d, p: d.units(p),
    )

    changes.sort(key=lambda c: (c.path, _WHAT_ORDER.index(c.what), c.field or ""))
    renamed = {k: forward[k] for k in sorted(forward)}
    return SpecVersionComparison(list(changes), renamed)


def diff_embedded_values(
    from_v: Any, to_v: Any, *, item_key: Optional[str] = None
) -> list[SpecEmbeddedChange]:
    """Two embedded values (the JSON data model) compared as data: with
    *item_key*, two lists whose entries are matched by that key — an entry of
    one version only is added or removed whole, a matched entry compared
    place by place — else the two values compared place by place from the
    top."""
    out: list[SpecEmbeddedChange] = []
    if item_key is not None and isinstance(from_v, list) and isinstance(to_v, list):

        def key_of(e: Any) -> Optional[str]:
            return _key_text(e[item_key]) if isinstance(e, dict) and item_key in e else None

        old_by_key: dict[str, int] = {}
        old_keyless: list[int] = []
        for i, e in enumerate(from_v):
            k = key_of(e)
            if k is None or k in old_by_key:
                old_keyless.append(i)
            else:
                old_by_key[k] = i
        matched: set[int] = set()
        keyless = 0
        new_seen: set[str] = set()
        for e in to_v:
            k = key_of(e)
            if k is not None and k not in new_seen:
                new_seen.add(k)
                o = old_by_key.get(k)
            else:
                k = None
                o = old_keyless[keyless] if keyless < len(old_keyless) else None
                keyless += 1
            if o is None:
                out.append(
                    SpecEmbeddedChange(
                        kind=SpecVersionChangeKind.ADDED, key=k, pointer="", new_value=e
                    )
                )
                continue
            matched.add(o)
            _diff_place(from_v[o], e, "", k, out)
        for i, e in enumerate(from_v):
            if i in matched:
                continue
            out.append(
                SpecEmbeddedChange(
                    kind=SpecVersionChangeKind.REMOVED, key=key_of(e), pointer="", old_value=e
                )
            )
        return out
    _diff_place(from_v, to_v, "", None, out)
    return out


def _diff_place(frm: Any, to: Any, pointer: str, key: Optional[str], out: list) -> None:
    if isinstance(frm, dict) and isinstance(to, dict):
        for k in to:
            p = f"{pointer}/{_escape_pointer(str(k))}"
            if k not in frm:
                out.append(
                    SpecEmbeddedChange(
                        kind=SpecVersionChangeKind.ADDED, key=key, pointer=p, new_value=to[k]
                    )
                )
            else:
                _diff_place(frm[k], to[k], p, key, out)
        for k in frm:
            if k in to:
                continue
            out.append(
                SpecEmbeddedChange(
                    kind=SpecVersionChangeKind.REMOVED,
                    key=key,
                    pointer=f"{pointer}/{_escape_pointer(str(k))}",
                    old_value=frm[k],
                )
            )
        return
    if not embedded_values_equal(frm, to):
        out.append(
            SpecEmbeddedChange(
                kind=SpecVersionChangeKind.CHANGED,
                key=key,
                pointer=pointer,
                old_value=frm,
                new_value=to,
            )
        )


def embedded_values_equal(a: Any, b: Any) -> bool:
    """JSON equality of two embedded values: numbers by value, lists item by
    item, mappings by key set and value (key order ignored)."""
    if is_json_number(a) and is_json_number(b):
        return a == b
    if isinstance(a, list) and isinstance(b, list):
        return len(a) == len(b) and all(embedded_values_equal(x, y) for x, y in zip(a, b))
    if isinstance(a, dict) and isinstance(b, dict):
        if len(a) != len(b):
            return False
        return all(k in b and embedded_values_equal(v, b[k]) for k, v in a.items())
    if isinstance(a, bool) or isinstance(b, bool):
        return isinstance(a, bool) and isinstance(b, bool) and a == b
    if is_json_number(a) or is_json_number(b):
        return False
    if isinstance(a, (list, dict)) or isinstance(b, (list, dict)):
        return False
    return a == b


def _key_text(v: Any) -> str:
    """The text of an item-key value: a string as it is, any other scalar as
    Dart's ``'$v'`` writes it (a whole float ``1.0``)."""
    return _dart_string(v)


def _escape_pointer(key: str) -> str:
    return key.replace("~", "~0").replace("/", "~1")


def _read_embedded(text: str) -> Optional[tuple[Any]]:
    """The embedded text *text* read (as a 1-tuple), or ``None`` when it is
    rendition text or does not read."""
    if is_embedded_rendition_text(text):
        return None
    parsed = parse_embedded_yaml(text)
    return (parsed.value,) if not parsed.errors else None


def spec_list_item_section_id(model: Any, doc: Any, item_path: str) -> Optional[str]:
    """The section id of the list item *item_path* of *doc* (a document of
    *model*): its stored id, else the one its list's pattern gives its
    position; ``None`` when the path names no list item of the model."""
    m = _ITEM_PATH.fullmatch(item_path)
    if m is None:
        return None
    return _ItemIds(model).of(doc, m.group(1), item_path, int(m.group(2)))


class _ItemIds:
    """The section ids of list items: stored, else the positional id the
    list's ``@SectionIdPattern`` gives (as the rendition writes it)."""

    def __init__(self, model: Any) -> None:
        self.model = model
        self.refl = None if model is None else SpecReflection(model)
        self._trees: dict[str, Any] = {}
        self._nodes: dict[str, Any] = {}

    def of(self, doc: Any, lst: str, item: str, position: int) -> Optional[str]:
        stored = doc.item_section_id(item)
        if stored is not None:
            return stored
        node = self._node(lst)
        if node is None:
            return None
        pattern = node.section_id_pattern
        if pattern is None and node.element_node is not None:
            pattern = node.element_node.section_id_pattern
        return effective_list_item_section_id(
            None, pattern, position, node.member_name or node.segment
        )

    def _node(self, lst: str) -> Any:
        if lst in self._nodes:
            return self._nodes[lst]
        node = None
        if self.model is not None:
            root = self.refl.root_for_segment(lst.split("/")[0])
            if root is not None:
                tree = self._trees.get(root.type)
                if tree is None:
                    tree = build_som_meta_tree(self.model, root.type)
                    self._trees[root.type] = tree
                node = tree.by_path(lst)
        self._nodes[lst] = node
        return node


def spec_list_of_item(item_path: str) -> Optional[str]:
    """The list an item path ``<list>-<n>`` belongs to, or ``None``."""
    m = _ITEM_PATH.fullmatch(item_path)
    return None if m is None else m.group(1)

