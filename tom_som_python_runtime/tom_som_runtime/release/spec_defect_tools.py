"""The document side of the defect tools (``tom_specs_release_cycles.md``
§RCY-DEF-CLA, §RCY-DEF-RED); a port of
``tom_som_dart_runtime/lib/src/release/spec_defect_tools.dart`` (by way of
the TypeScript runtime's ``release/spec_defect_tools.ts``): every criterion
and example of a document set, with its section id, the item it belongs to
and its ``origin`` — a criterion or example with an origin is a
clarification. Joining them with the tests (``tomspecs
:spec-derivation-check``, ``:spec-suite-check``) is the caller's.
"""

from __future__ import annotations

import functools
import re
from typing import Any, Optional

from .spec_major_baseline import spec_item_id_of

#: The lists whose items are criteria or examples, with the kind each item
#: is.
K_CRITERION_LISTS: dict[str, str] = {
    "FACRIT-CRIT-LST": "criterion",
    "FAEXM-EXAM-LST": "example",
    "ACE-CRIT-LST": "criterion",
    "RQTSC-TEST-LST": "testCase",
    "RULEXM-EXAM-LST": "example",
    "INTESC-TEST-LST": "scenario",
}


class SpecCriterion:
    """One criterion or example."""

    def __init__(
        self,
        document: str,
        path: str,
        section_id: str,
        kind: str,
        item: str,
        item_id: str,
        origin: Optional[str],
    ) -> None:
        self.document = document
        self.path = path
        self.section_id = section_id
        self.kind = kind
        self.item = item
        self.item_id = item_id
        self.origin = origin

    @property
    def is_clarification(self) -> bool:
        """Whether it is a clarification: it carries an origin."""
        return self.origin is not None

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "document": self.document,
            "path": self.path,
            "sectionId": self.section_id,
            "kind": self.kind,
            "item": self.item,
            "itemId": self.item_id,
            "origin": self.origin,
        }


def _by_order(a: str, b: str) -> int:
    x = a.split("/")
    y = b.split("/")
    for i in range(min(len(x), len(y))):
        if x[i] == y[i]:
            continue
        mx = re.fullmatch(r"(.*)-([0-9]+)", x[i])
        my = re.fullmatch(r"(.*)-([0-9]+)", y[i])
        if mx is not None and my is not None and mx.group(1) == my.group(1):
            d = int(mx.group(2)) - int(my.group(2))
            return (d > 0) - (d < 0)
        return -1 if x[i] < y[i] else (1 if x[i] > y[i] else 0)
    d = len(x) - len(y)
    return (d > 0) - (d < 0)


def spec_criteria(documents: dict[str, Any]) -> list[SpecCriterion]:
    """Every criterion and example of *documents* (by name)."""
    out: list[SpecCriterion] = []
    for name in sorted(documents):
        doc = documents[name]
        lists = sorted(
            (lst for lst in doc.list_paths if lst.split("/")[-1] in K_CRITERION_LISTS),
            key=functools.cmp_to_key(_by_order),
        )
        for lst in lists:
            kind = K_CRITERION_LISTS[lst.split("/")[-1]]
            segments = lst.split("/")
            item = segments[0]
            for i in range(len(segments) - 2, 0, -1):
                if re.search(r"-[0-9]+$", segments[i]):
                    item = "/".join(segments[: i + 1])
                    break
            for entry in doc.list_items(lst):
                origin = (doc.form_field(f"{entry}/content", "origin") or "").strip()
                out.append(
                    SpecCriterion(
                        name,
                        entry,
                        spec_item_id_of(doc, entry),
                        kind,
                        item,
                        spec_item_id_of(doc, item) if "/" in item else item,
                        origin or None,
                    )
                )
    return out
