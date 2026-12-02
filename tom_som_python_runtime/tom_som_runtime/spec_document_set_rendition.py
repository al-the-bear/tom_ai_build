"""Renditions of a document set (SOM §11.11): every document rendered with the
file names of the others and, where a link would point into another document,
only when that document holds the target.

A port of `tom_som_dart_runtime/lib/src/spec_document_set_rendition.dart`.
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Iterable, Optional

from .spec_document import SpecDocument
from .spec_document_markdown import SpecDocumentMarkdown
from .spec_model import SpecModel, SpecRoot


@dataclass(frozen=True)
class SpecSetRenditionMember:
    """One document of a set to render: the file name of its rendition (no
    path: the documents of a set lie in one folder, e.g.
    ``tom_uam.rsp.tomspecs.md``), the document, and the root it populates."""

    file: str
    document: SpecDocument
    root: SpecRoot


_ANCHOR = re.compile(r'<a id="([^"]+)"></a>')


def spec_rendition_anchors(markdown: str) -> set[str]:
    """Every ``<a id="…"></a>`` anchor of a rendition."""
    return {m.group(1) for m in _ANCHOR.finditer(markdown)}


def render_spec_document_set(
    model: SpecModel,
    members: Iterable[SpecSetRenditionMember],
    *,
    render: Optional[set[str]] = None,
    linked_markers: bool = True,
    generated_parts: bool = True,
    heading_divs: bool = False,
) -> dict[str, str]:
    """The renditions of *members*, keyed by their file names.

    Each document is rendered with the others' file names
    (:attr:`SpecDocumentMarkdown.document_files`) and with every document's
    anchors (:attr:`SpecDocumentMarkdown.link_targets`), so a link into
    another document is written only when the set holds that document and its
    rendition has the anchor: a document alone links to nothing outside
    itself. Two passes: the first collects the anchors each rendition writes,
    the second writes the links against them. *render* (file names) limits the
    second pass, and the answer, to those documents; the others are rendered
    once, for their anchors. The other arguments are the renderer's."""
    members = list(members)

    def key(r: SpecRoot) -> str:
        return r.section_id if r.section_id is not None else r.type

    files = {key(m.root): m.file for m in members}
    targets: dict[str, set[str]] = {}
    for m in members:
        first = SpecDocumentMarkdown(
            model,
            m.document,
            document_files=files,
            linked_markers=linked_markers,
            generated_parts=generated_parts,
            heading_divs=heading_divs,
        ).export_root(m.root)
        targets[key(m.root)] = spec_rendition_anchors(first)
    return {
        m.file: SpecDocumentMarkdown(
            model,
            m.document,
            document_files=files,
            link_targets=targets,
            linked_markers=linked_markers,
            generated_parts=generated_parts,
            heading_divs=heading_divs,
        ).export_root(m.root)
        for m in members
        if render is None or m.file in render
    }
