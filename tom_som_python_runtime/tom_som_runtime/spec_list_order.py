"""The positional numbering of a document's lists, shared by the operations
that remove, add or reorder list items (``derive_fields``, ``backfill``).

A document of record is stored positionally: in its YAML a list item is keyed
by its section id, and reading it back numbers the items ``<list>-1 …
<list>-n`` in their order (SOM §12). In memory an item keeps the path it was
created at, so after items are removed or added the document holds gaps
(``…-LST-7`` after ``-4``), fresh paths (``…-LST-12``) and a sequence counter
above the item count, and its YAML no longer reads back as itself. An
operation whose result is written ends with :func:`spec_renumber_lists`, so
the result is the document the file holds.

A port of `tom_som_dart_runtime/lib/src/spec_list_order.dart`. Internal: not
exported from the package; the operations use it and report its renames.
"""

from __future__ import annotations

from typing import Any, Optional

from .spec_document import SpecDocument
from .spec_model import SpecModel
from .spec_reflection import SpecReflection
from .spec_section_id import effective_list_item_section_id


def spec_item_id(refl: SpecReflection, doc: SpecDocument, item: str) -> str:
    """The section id of the list item at *item*: its stored id, else the id
    its position gives it under its list's ``@SectionIdPattern``."""
    stored = doc.item_section_id(item)
    if stored is not None:
        return stored
    lst = item[: item.rfind("-")]
    res = refl.resolve(lst)
    f = res.field if res is not None else None
    items = doc.list_items(lst)
    return effective_list_item_section_id(
        None,
        f.section_id_pattern if f is not None else None,
        (items.index(item) if item in items else -1) + 1,
        f.name if f is not None else lst.split("/")[-1],
    )


def spec_renamed_path(renamed: dict[str, str], path: str) -> str:
    """*path* after *renamed* (old item path → new item path): the longest
    old item path it equals or lies beneath is replaced."""
    best: Optional[str] = None
    for old in renamed:
        if path == old or path.startswith(f"{old}/"):
            if best is None or len(old) > len(best):
                best = old
    return path if best is None else f"{renamed[best]}{path[len(best):]}"


def _rename(key: str, mapping: dict[str, str]) -> str:
    if len(mapping) == 0:
        return key
    hit = mapping.get(key)
    if hit is not None:
        return hit
    # The item a key lies beneath is one of its prefixes ending at a '/'.
    at = key.find("/")
    while at > 0:
        to = mapping.get(key[:at])
        if to is not None:
            return f"{to}{key[at:]}"
        at = key.find("/", at + 1)
    return key


def spec_renumber_lists(
    model: SpecModel,
    doc: SpecDocument,
    orders: Optional[dict[str, list[str]]] = None,
) -> dict[str, str]:
    """Numbers every list of *doc* positionally — ``<list>-1 … <list>-n``,
    its sequence counter ``n`` — in one pass over the document's stores, every
    value beneath an item travelling with it. A list named in *orders* (by its
    path as *doc* holds it now) takes the order given, which must name each of
    its items once; an anonymous item whose position changes keeps the id its
    old position gave it, stored (as ``move_list_item`` does). Inner lists go
    first, so an outer rename carries their new paths.

    Answers every item path that changed, old → new, composed over the
    nesting; :func:`spec_renamed_path` carries any path through it. Empty when
    *doc* was positional already, and then *doc* is left as it is."""
    orders = orders or {}
    json = doc.to_json()
    lists: Optional[dict[str, Any]] = json.get("lists")
    if not lists:
        return {}

    # Lists already positional, in their order, with an exact counter: nothing.
    def positional(lst: str, spec: dict[str, Any]) -> bool:
        items: list[str] = spec["items"]
        order = orders.get(lst)
        if order is not None:
            for i, o in enumerate(order):
                if i >= len(items) or o != items[i]:
                    return False
        for i, it in enumerate(items):
            if it != f"{lst}-{i + 1}":
                return False
        return spec.get("seq") == len(items)

    keys = [k for k, v in lists.items() if not positional(k, v)]
    if len(keys) == 0:
        return {}

    # The ids an anonymous item must keep when its position changes, read
    # before anything moves.
    refl = SpecReflection(model)
    pins: dict[str, str] = {}
    for lst, order in orders.items():
        items = doc.list_items(lst)
        for i, item in enumerate(order):
            if doc.item_section_id(item) is not None:
                continue
            pos = items.index(item) if item in items else -1
            if pos != i:
                pins[item] = spec_item_id(refl, doc, item)

    # Inner lists first (deepest path first; the key breaks ties, so the pass
    # is the same in every runtime).
    keys.sort(key=lambda k: (-len(k.split("/")), k))
    steps: list[dict[str, str]] = []
    current: dict[str, Any] = json
    for lst in keys:
        spec = current["lists"][lst]
        items = spec["items"]
        order = orders.get(lst, items)
        mapping: dict[str, str] = {}
        for i, it in enumerate(order):
            to = f"{lst}-{i + 1}"
            if it != to:
                mapping[it] = to
        stored_ids: dict[str, Any] = dict(spec.get("ids") or {})
        for item in order:
            pin = pins.get(item)
            if pin is not None and stored_ids.get(item) is None:
                stored_ids[item] = pin
        nxt: dict[str, Any] = dict(current)
        for store in ("content", "forms", "headlines", "codeSpecs", "units", "changes"):
            m = current.get(store)
            if m is None or len(mapping) == 0:
                continue
            nxt[store] = {_rename(k, mapping): v for k, v in m.items()}
        new_lists: dict[str, Any] = {}
        for key, value in current["lists"].items():
            other = dict(value)
            if key == lst:
                other["seq"] = len(order)
                other["items"] = [_rename(i, mapping) for i in order]
                if len(stored_ids) > 0:
                    other["ids"] = {
                        _rename(i, mapping): stored_ids[i]
                        for i in order
                        if stored_ids.get(i) is not None
                    }
            elif len(mapping) > 0:
                other["items"] = [_rename(i, mapping) for i in other["items"]]
                if isinstance(other.get("ids"), dict):
                    other["ids"] = {_rename(k, mapping): v for k, v in other["ids"].items()}
            new_lists[key if len(mapping) == 0 else _rename(key, mapping)] = other
        nxt["lists"] = new_lists
        current = nxt
        if len(mapping) > 0:
            steps.append(mapping)
    doc.load_json(current)

    # Every item path that moved, composed over the steps.
    renamed: dict[str, str] = {}
    for spec in lists.values():
        for item in spec["items"]:
            now = item
            for step in steps:
                now = _rename(now, step)
            if now != item:
                renamed[item] = now
    return renamed
