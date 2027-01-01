"""The change items of a release as the documents name them: ``CHI-ITEM-<n>``,
an item of the release's change set, or ``<version>:CHI-ITEM-<n>``, an item of
a release taken in (SOM §11.2 ``changes``, SOM §11.9.3 *Release change marks*;
``tom_specs_release_cycles.md`` §RCY-MRK-HDG). A port of
``tom_som_dart_runtime/lib/src/release/spec_change_items.dart`` (by way of the
TypeScript runtime's ``release/spec_change_items.ts``)."""

from __future__ import annotations

import re
from typing import Optional, Sequence

#: A semantic version as a release is numbered: ``major.minor.patch``, with an
#: optional pre-release and build part (``1.4.1``, ``2.0.0-rc.1``).
K_RELEASE_VERSION_SOURCE = (
    r"(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)"
    r"(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?"
)

#: A release version (:data:`K_RELEASE_VERSION_SOURCE`), whole.
K_RELEASE_VERSION_PATTERN = re.compile(f"^{K_RELEASE_VERSION_SOURCE}\\Z")

#: An item of the change set, ``CHI-ITEM-<n>`` (``n`` from 1, no leading zero).
K_CHANGE_ITEM_ID_PATTERN = re.compile(r"^CHI-ITEM-[1-9][0-9]*\Z")

#: A change item as a heading's change ids or an ``origin`` name it:
#: ``CHI-ITEM-<n>``, or the qualified ``<version>:CHI-ITEM-<n>``.
K_CHANGE_ITEM_PATTERN = re.compile(
    f"^(?:({K_RELEASE_VERSION_SOURCE}):)?(CHI-ITEM-[1-9][0-9]*)\\Z"
)


class SpecChangeItemRef:
    """A change item read: its release version when qualified, and its id."""

    def __init__(self, version: Optional[str], id: str) -> None:
        self.version = version
        self.id = id

    @staticmethod
    def parse(text: str) -> Optional["SpecChangeItemRef"]:
        """*text* read as a change item, or ``None`` when it is neither
        form."""
        m = K_CHANGE_ITEM_PATTERN.match(text)
        if m is None:
            return None
        return SpecChangeItemRef(m.group(1), m.group(2))

    @property
    def qualified(self) -> bool:
        """Whether it names an item of another release."""
        return self.version is not None

    def __str__(self) -> str:
        return self.id if self.version is None else f"{self.version}:{self.id}"


def changes_problem(items: Sequence[str]) -> Optional[str]:
    """Why *items* — a heading's change ids, as written — are not a list of
    distinct change items (SOM §11.9.5 ``changesMalformed``), or ``None``
    when they are. The first problem in item order is named: an empty item,
    an item holding a space, an item of neither form, an item named twice."""
    seen: set[str] = set()
    for i, item in enumerate(items):
        n = i + 1
        if item == "":
            return f"item {n} is empty"
        if " " in item or "\t" in item:
            return f'item {n} ("{item}") holds a space'
        if K_CHANGE_ITEM_PATTERN.match(item) is None:
            return (
                f'item {n} ("{item}") is neither CHI-ITEM-<n> nor '
                "<version>:CHI-ITEM-<n>"
            )
        if item in seen:
            return f'item {n} ("{item}") is named twice'
        seen.add(item)
    return None
