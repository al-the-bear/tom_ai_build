"""The semantic diff of two specification versions (RC-T1,
``tom_specs_release_cycles.md``): two document sets compared document by
document and section by section, built on
:func:`~tom_som_runtime.release.spec_version_compare.compare_spec_versions` —
a port of ``tom_som_dart_runtime/lib/src/release/spec_diff.dart`` (by way of
the TypeScript runtime's ``release/spec_diff.ts``).

:func:`spec_diff` is pure: it takes both sides as documents (each a mapping of
file name to document; the files of one root are fragments of one document)
and answers every change by document path — ``added``, ``removed``, ``moved``
(list items matched by section id; an item moved to another list keeping its
stored section id), ``changed`` — with the old and new value, a word diff for
text, embedded values by entry and the heading change ids of the changed
section beside it. :func:`spec_diff_markdown` writes the report. Reading
files, folders and git versions is the caller's (``tomspecs :spec-diff``).
"""

from __future__ import annotations

import re
from typing import Any, Callable, Optional

from ..spec_document import SpecDocument
from ..spec_document_set import SpecDocumentSet, SpecDocumentSetError
from ..spec_embedded import write_embedded_yaml
from ..spec_reflection import SpecReflection
from ..spec_review_annotations import (
    apply_inline_marks_text,
    mark_change_text,
    remove_annotation_blocks_text,
)
from .spec_change_marks import spec_change_section_of
from .spec_version_compare import (
    SpecCompareView,
    SpecVersionChange,
    SpecVersionChangeKind,
    SpecVersionValueKind,
    compare_spec_versions,
)


class SpecDiffMarks:
    """How the inline marks of both sides are read before they are
    compared."""

    #: Every mark accepted and every comment, question and conflict block
    #: removed: the clean new state of each side.
    ACCEPT = "accept"
    #: Every mark rejected and every block removed: the state before the
    #: marked changes.
    REJECT = "reject"
    #: As written: marks and blocks are part of the text.
    KEEP = "keep"

    VALUES = ("accept", "reject", "keep")


class SpecDiffChangeKind:
    """What happened at a place."""

    #: Only the later side holds it.
    ADDED = "added"
    #: Only the earlier side holds it.
    REMOVED = "removed"
    #: A list item standing at another path (matched by its section id).
    MOVED = "moved"
    #: Both hold it, different.
    CHANGED = "changed"

    VALUES = ("added", "removed", "moved", "changed")


class SpecDiffRefusalCode:
    """Why two sides are not compared."""

    #: The earlier side's documents do not form a document set.
    FROM_DOCUMENTS = "fromDocuments"
    #: The later side's documents do not form a document set.
    TO_DOCUMENTS = "toDocuments"

    VALUES = ("fromDocuments", "toDocuments")


class SpecDiffRefusal(Exception):
    """Two sides :func:`spec_diff` does not compare."""

    def __init__(self, code: str, message: str, *, set: Optional[dict[str, Any]] = None) -> None:
        super().__init__(message)
        #: Why.
        self.code = code
        #: The message.
        self.message = message
        #: The refusal of the document set.
        self.set = set

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"code": self.code, "set": self.set, "message": self.message}

    def __str__(self) -> str:
        return f"SpecDiffRefusal({self.code}): {self.message}"


class SpecDiffChange:
    """One change of the diff."""

    def __init__(
        self,
        *,
        path: str,
        kind: str,
        section: str,
        field: Optional[str] = None,
        from_: Optional[str] = None,
        to: Optional[str] = None,
        old_value: Any = None,
        new_value: Any = None,
        text_diff: Optional[str] = None,
        change_ids: Optional[list[str]] = None,
    ) -> None:
        #: The place: a value's path, an item's path (its later one for a
        #: move).
        self.path = path
        #: What happened.
        self.kind = kind
        #: The section the change belongs to (its group in the report).
        self.section = section
        #: A form field's name; ``@headline``, ``@codeSpec``, ``@units``,
        #: ``@sectionId``; for an embedded value ``#<key><pointer>`` or the
        #: pointer alone; ``None`` otherwise.
        self.field = field
        #: For a move: the earlier path.
        self.from_ = from_
        #: For a move: the later path.
        self.to = to
        #: The value before (``None`` when added).
        self.old_value = old_value
        #: The value after (``None`` when removed).
        self.new_value = new_value
        #: For a changed text: the later text with its differences marked.
        self.text_diff = text_diff
        #: The heading change ids of the section the change belongs to.
        self.change_ids = change_ids

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form: ``path`` and ``kind``, then each other key
        that has a value."""
        out: dict[str, Any] = {"path": self.path, "kind": self.kind}
        if self.field is not None:
            out["field"] = self.field
        if self.from_ is not None:
            out["from"] = self.from_
        if self.to is not None:
            out["to"] = self.to
        if self.old_value is not None:
            out["old"] = self.old_value
        if self.new_value is not None:
            out["new"] = self.new_value
        if self.text_diff is not None:
            out["textDiff"] = self.text_diff
        if self.change_ids is not None:
            out["changeIds"] = list(self.change_ids)
        return out


class SpecDiffDocument:
    """One document of the diff."""

    def __init__(self, document: str, root: str, changes: list[SpecDiffChange]) -> None:
        #: Its name: the first fragment's file name (the later side's).
        self.document = document
        #: Its root's section id (``SBP``).
        self.root = root
        #: Its changes, by path.
        self.changes = changes

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "document": self.document,
            "root": self.root,
            "changes": [c.to_json() for c in self.changes],
        }


class SpecDiff:
    """What :func:`spec_diff` answers."""

    def __init__(self, from_: str, to: str, documents: list[SpecDiffDocument]) -> None:
        #: The earlier side, as named.
        self.from_ = from_
        #: The later side, as named.
        self.to = to
        #: Every document either side holds, the later side's first.
        self.documents = documents

    @property
    def counts(self) -> dict[str, int]:
        """How many changes of each kind, and in all."""
        c = {k: 0 for k in SpecDiffChangeKind.VALUES}
        total = 0
        for d in self.documents:
            for ch in d.changes:
                c[ch.kind] = c[ch.kind] + 1
                total += 1
        c["total"] = total
        return c

    @property
    def is_empty(self) -> bool:
        """Whether the two sides are equal."""
        return all(not d.changes for d in self.documents)

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "from": self.from_,
            "to": self.to,
            "documents": [d.to_json() for d in self.documents],
            "counts": self.counts,
        }


def spec_diff(
    model: Any,
    *,
    from_: Any,
    to: Any,
    from_label: str = "from",
    to_label: str = "to",
    marks: str = SpecDiffMarks.ACCEPT,
    path: Optional[str] = None,
    schemas: Any = None,
) -> SpecDiff:
    """The semantic diff of *from_* and *to* (each a mapping of file name to
    document; the files of one root are fragments of one document, assembled
    first — refused ``fromDocuments`` / ``toDocuments``), named *from_label*
    and *to_label*: documents matched by their root, each side's inline marks
    read as *marks* says, each pair compared value by value, *path* keeping
    the changes at or below a document path (a move by either of its paths),
    beside each change the heading change ids of its section. Raises
    :class:`SpecDiffRefusal`."""

    def assemble(docs: Any, code: str) -> SpecDocumentSet:
        try:
            return SpecDocumentSet.from_fragments(model, docs)
        except SpecDocumentSetError as e:
            label = from_label if code == SpecDiffRefusalCode.FROM_DOCUMENTS else to_label
            raise SpecDiffRefusal(
                code,
                f"the {label} documents do not form a set: {e.message}",
                set=e.to_json(),
            ) from e

    from_set = assemble(from_, SpecDiffRefusalCode.FROM_DOCUMENTS)
    to_set = assemble(to, SpecDiffRefusalCode.TO_DOCUMENTS)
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

    documents: list[SpecDiffDocument] = []
    for name, root_type, before, after in pairs:
        a = _resolved(before, marks)
        b = _resolved(after, marks)
        changes = _diff_document(model, a, b, schemas)
        if path is None:
            kept = changes
        else:
            kept = [
                c
                for c in changes
                if _under(c.path, path) or (c.from_ is not None and _under(c.from_, path))
            ]
        documents.append(
            SpecDiffDocument(name, refl.root_segment(model.root_by_type(root_type)), kept)
        )
    return SpecDiff(from_label, to_label, documents)


def _under(p: str, prefix: str) -> bool:
    return p == prefix or p.startswith(f"{prefix}/")


def _resolved(doc: SpecDocument, marks: str) -> SpecDocument:
    """A copy of *doc* with every text read as *marks* says."""
    if marks == SpecDiffMarks.KEEP:
        return doc
    accept = marks == SpecDiffMarks.ACCEPT

    def read(v: str) -> str:
        if "{" in v or ">" in v:
            return apply_inline_marks_text(remove_annotation_blocks_text(v), accept)
        return v

    copy = SpecDocument()
    copy.load_json(doc.to_json())
    for p in list(copy.content_paths):
        copy.set_content(p, read(copy.content(p)))
    for p in list(copy.form_paths):
        for f in list(copy.form_field_names(p)):
            copy.set_form_field(p, f, read(copy.form_field(p, f)))
    for p in list(copy.headline_paths):
        copy.set_headline(p, read(copy.headline(p)))
    return copy


def _diff_document(
    model: Any, a: SpecDocument, b: SpecDocument, schemas: Any
) -> list[SpecDiffChange]:
    """The changes of *b* against *a*, one document's two versions."""
    cmp = compare_spec_versions(a, b, model=model, view=SpecCompareView.RAW, schemas=schemas)

    def ids(d: SpecDocument, section: str) -> Optional[list[str]]:
        v = d.changes(section)
        return None if not v else v

    out: list[SpecDiffChange] = []

    def value(
        c: SpecVersionChange, at: Optional[str] = None, section: Optional[str] = None
    ) -> None:
        p = c.path if at is None else at
        s = c.section if section is None else section
        removed = c.kind == SpecVersionChangeKind.REMOVED
        change_ids = ids(a if removed else b, s)
        entries = c.embedded
        if entries:
            for e in entries:
                out.append(
                    SpecDiffChange(
                        path=p,
                        kind=e.kind,
                        section=s,
                        field=e.pointer if e.key is None else f"#{e.key}{e.pointer}",
                        old_value=e.old_value,
                        new_value=e.new_value,
                        change_ids=change_ids,
                    )
                )
            return
        text = c.what in (
            SpecVersionValueKind.CONTENT,
            SpecVersionValueKind.FORM_FIELD,
            SpecVersionValueKind.HEADLINE,
        )
        out.append(
            SpecDiffChange(
                path=p,
                kind=c.kind,
                section=s,
                field=c.field,
                old_value=c.old_value,
                new_value=c.new_value,
                text_diff=(
                    mark_change_text(c.old_value, c.new_value).text
                    if text
                    and c.kind == SpecVersionChangeKind.CHANGED
                    and c.old_value is not None
                    and c.new_value is not None
                    else None
                ),
                change_ids=change_ids,
            )
        )

    added: dict[str, SpecVersionChange] = {}
    removed: dict[str, SpecVersionChange] = {}
    added_twice: set[str] = set()
    removed_twice: set[str] = set()
    for c in cmp.changes:
        if c.what != SpecVersionValueKind.ITEM:
            continue
        is_added = c.kind == SpecVersionChangeKind.ADDED
        id_ = b.item_section_id(c.path) if is_added else a.item_section_id(c.path)
        if id_ is None:
            continue
        m = added if is_added else removed
        twice = added_twice if is_added else removed_twice
        if id_ in m:
            twice.add(id_)
        m[id_] = c
    cross_moved: set[str] = set()
    for id_ in added:
        if id_ in removed and id_ not in added_twice and id_ not in removed_twice:
            cross_moved.add(id_)

    for c in cmp.changes:
        if c.what == SpecVersionValueKind.ORDER:
            continue
        if c.what == SpecVersionValueKind.ITEM:
            id_ = (
                b.item_section_id(c.path)
                if c.kind == SpecVersionChangeKind.ADDED
                else a.item_section_id(c.path)
            )
            if id_ is not None and id_ in cross_moved:
                if c.kind == SpecVersionChangeKind.REMOVED:
                    continue
                old = removed[id_].path
                out.append(
                    SpecDiffChange(
                        path=c.path,
                        kind=SpecDiffChangeKind.MOVED,
                        section=c.path,
                        from_=old,
                        to=c.path,
                        change_ids=ids(b, c.path),
                    )
                )
                _subtree(a, old, b, c.path, value)
                continue
            out.append(
                SpecDiffChange(
                    path=c.path,
                    kind=c.kind,
                    section=c.section,
                    change_ids=ids(a if c.kind == SpecVersionChangeKind.REMOVED else b, c.section),
                )
            )
        elif c.what == SpecVersionValueKind.ITEM_ID:
            out.append(
                SpecDiffChange(
                    path=c.path,
                    kind=SpecDiffChangeKind.CHANGED,
                    section=c.section,
                    field="@sectionId",
                    old_value=c.old_value,
                    new_value=c.new_value,
                    change_ids=ids(b, c.section),
                )
            )
        else:
            value(c)

    renamed = cmp.renamed
    for o, n in renamed.items():
        if o == n:
            continue
        parent: Optional[str] = None
        for k in renamed:
            if k != o and o.startswith(f"{k}/") and (parent is None or len(k) > len(parent)):
                parent = k
        if parent is not None and f"{renamed[parent]}{o[len(parent):]}" == n:
            continue
        out.append(
            SpecDiffChange(
                path=n,
                kind=SpecDiffChangeKind.MOVED,
                section=n,
                from_=o,
                to=n,
                change_ids=ids(b, n),
            )
        )

    # By path; on the same path in the order they were found (a stable sort).
    return sorted(out, key=lambda c: c.path)


def _subtree(
    a: SpecDocument,
    old_item: str,
    b: SpecDocument,
    new_item: str,
    emit: Callable[[SpecVersionChange, str, str], None],
) -> None:
    """The values under *old_item* of *a* compared with those under
    *new_item* of *b* by their place inside the item, each change given to
    *emit* at its later path (the earlier one for a removal) with its
    section."""

    def values(d: SpecDocument, item: str) -> dict[str, tuple[str, str, Optional[str], str]]:
        m: dict[str, tuple[str, str, Optional[str], str]] = {}

        def rel(p: str) -> str:
            return p[len(item):]

        for p in d.content_paths:
            if not _under(p, item):
                continue
            v = d.content(p)
            if not v:
                continue
            m[f"c{rel(p)}"] = (SpecVersionValueKind.CONTENT, p, None, v)
        for p in d.form_paths:
            if not _under(p, item):
                continue
            for f in d.form_field_names(p):
                v = d.form_field(p, f)
                if not v:
                    continue
                m[f"f{rel(p)}\u0000{f}"] = (SpecVersionValueKind.FORM_FIELD, p, f, v)
        for p in d.headline_paths:
            if not _under(p, item):
                continue
            v = d.headline(p)
            if not v:
                continue
            m[f"h{rel(p)}"] = (SpecVersionValueKind.HEADLINE, p, "@headline", v)
        for p in d.code_spec_paths:
            if not _under(p, item):
                continue
            v = d.code_spec(p)
            if not v:
                continue
            m[f"s{rel(p)}"] = (SpecVersionValueKind.CODE_SPEC, p, "@codeSpec", v)
        for p in d.units_paths:
            if not _under(p, item):
                continue
            v = d.units(p)
            if not v:
                continue
            m[f"u{rel(p)}"] = (SpecVersionValueKind.UNITS, p, "@units", v)
        return m

    before = values(a, old_item)
    after = values(b, new_item)
    for k in sorted(set(before) | set(after)):
        x = before.get(k)
        y = after.get(k)
        if x is not None and y is not None and x[3] == y[3]:
            continue
        if x is None:
            kind = SpecVersionChangeKind.ADDED
        elif y is None:
            kind = SpecVersionChangeKind.REMOVED
        else:
            kind = SpecVersionChangeKind.CHANGED
        v = y if y is not None else x
        at = v[1]
        section = spec_change_section_of(at)
        emit(
            SpecVersionChange(
                kind=kind,
                what=v[0],
                path=at,
                from_path=None if x is None else x[1],
                field=v[2],
                section=section,
                old_value=None if x is None else x[3],
                new_value=None if y is None else y[3],
            ),
            at,
            at
            if v[0]
            in (
                SpecVersionValueKind.HEADLINE,
                SpecVersionValueKind.CODE_SPEC,
                SpecVersionValueKind.UNITS,
            )
            else section,
        )


# ---------------------------------------------------------------------------
# The report
# ---------------------------------------------------------------------------


def spec_diff_markdown(diff: SpecDiff) -> str:
    """*diff* as a Markdown report: a header with the two sides and the
    counts, then per document and per section its changes, each with its old
    and new value and its text diff."""
    counts = diff.counts
    b: list[str] = []

    def w(line: str = "") -> None:
        b.append(line)
        b.append("\n")

    w("# Specification Diff")
    w()
    w(f"From: {diff.from_}")
    w(f"To: {diff.to}")
    w(
        f"Summary: {counts['total']} change(s): {counts['added']} added, "
        f"{counts['removed']} removed, {counts['moved']} moved, "
        f"{counts['changed']} changed"
    )
    for d in diff.documents:
        w()
        w(f"## {d.document} ({d.root})")
        w()
        if not d.changes:
            w("No change.")
            continue
        sections: dict[str, list[SpecDiffChange]] = {}
        for c in d.changes:
            sections.setdefault(c.section, []).append(c)
        first = True
        for section, changes in sections.items():
            if not first:
                w()
            first = False
            w(f"### `{section}`")
            change_ids = changes[0].change_ids
            if change_ids is not None:
                w()
                w(f"Change ids: {', '.join(change_ids)}")
            for c in changes:
                w()
                w(f"- {_describe(c)}")
                if c.old_value is not None:
                    w(_value("Old", c.old_value))
                if c.new_value is not None:
                    w(_value("New", c.new_value))
                if c.text_diff is not None:
                    w(_value("Diff", c.text_diff))
    return "".join(b)


def _describe(c: SpecDiffChange) -> str:
    where = f"`{c.path}`" if c.field is None else f"`{c.path}` `{c.field}`"
    if c.kind == SpecDiffChangeKind.MOVED:
        return f"**moved** `{c.from_}` → `{c.to}`"
    return f"**{c.kind}** {where}"


_BACKTICKS = re.compile(r"`+")


def _value(label: str, value: Any) -> str:
    """A value under a change: one line inline, several lines fenced."""
    text = value if isinstance(value, str) else write_embedded_yaml(value).rstrip()
    if "\n" not in text:
        return f"  - {label}: {text}"
    longest = 0
    for line in text.split("\n"):
        m = _BACKTICKS.match(line.lstrip())
        if m is not None and len(m.group(0)) > longest:
            longest = len(m.group(0))
    fence = "`" * (3 if longest + 1 < 3 else longest + 1)
    body = ["" if not ln else f"    {ln}" for ln in text.split("\n")]
    joined = "\n".join(body)
    return f"  - {label}:\n\n    {fence}text\n{joined}\n    {fence}"
