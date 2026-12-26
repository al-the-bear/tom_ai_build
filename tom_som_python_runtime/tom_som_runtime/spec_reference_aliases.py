"""The other names a reference may give an entry (``tom_specs_model_rules.md``
§6.2, rule 8): a reference to a ``<X>.@sectionId`` registry resolves to an
entry named by its section id, by the number its headline starts with
(``UC-01`` for the entry headed ``UC-01 — Create a tenant``), or by its whole
headline (``Platform administrator``), when exactly one entry of the field's
registries carries that name.

Internal to the runtime; not part of the package's public surface.
"""

from __future__ import annotations

import re
from typing import Optional

_HEADLINE_NUMBER = re.compile(r"^\s*([A-Za-z][A-Za-z0-9]*-[0-9]+)(?=\s|$)")


def spec_headline_number(headline: str) -> Optional[str]:
    """The number an entry's headline starts with — letters, a hyphen and
    digits, then a space or the end (``FR-74 — Item sharing`` → ``FR-74``) —
    or None."""
    m = _HEADLINE_NUMBER.match(headline)
    return m.group(1) if m else None


def spec_reference_aliases(headlines: dict[str, str]) -> dict[str, str]:
    """The aliases of the entries *headlines* (entry id → its headline): each
    headline number and each whole headline (trimmed) that exactly one entry
    carries, mapped to that entry's id. A name that is itself an entry's id,
    or that two entries carry, names no entry by alias."""
    owners: dict[str, set[str]] = {}
    for id_, headline in headlines.items():
        text = headline.strip()
        if not text:
            continue
        owners.setdefault(text, set()).add(id_)
        number = spec_headline_number(text)
        if number is not None and number != text:
            owners.setdefault(number, set()).add(id_)
    return {
        name: next(iter(ids))
        for name, ids in owners.items()
        if len(ids) == 1 and name not in headlines
    }
