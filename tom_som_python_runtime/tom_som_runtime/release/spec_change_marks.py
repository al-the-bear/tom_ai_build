"""The write path of a release in work (SOM §11.9.3, *Release change marks*;
SOM §11.2, the heading change ids ``changes``) — a port of
``tom_som_dart_runtime/lib/src/release/spec_change_marks.dart`` (by way of the
TypeScript runtime's ``release/spec_change_marks.ts``): once a release is in
work, every change a writer makes to its documents is a release change mark
naming its change items, and the section a changed value belongs to
accumulates the items in its heading change ids.

:class:`SpecChangeWriter` is the one API every writer goes through: the editor
(``SpecEditor`` with ``changes``), the review operations' marked writes
(``SpecReviewAnnotations`` with ``change_writer``), and the document-set
operations (``backfill``, ``prefill``, ``derive_fields``, ``rename_id``) and
the strip merge, which run plain on the release's view of a document
(:meth:`SpecChangeWriter.release_view`) and hand the result to
:meth:`SpecChangeWriter.adopt`. :func:`spec_change_mode` says, from the
release document ``PRM``, whether a write is marked at all.
"""

from __future__ import annotations

import re
from enum import Enum
from typing import Any, Callable, Optional, Sequence

from ..spec_document import SpecDocument
from ..spec_embedded import (
    embedded_canonical_text,
    embedded_schema_view,
    is_embedded_rendition_text,
    parse_embedded_yaml,
    spec_embedded_content_at,
    to_embedded_json,
    write_embedded_yaml,
)
from ..spec_json_schema import SpecSchemaResolver
from ..spec_list_order import spec_renamed_path
from ..spec_reflection import SpecReflection
from ..spec_review_annotations import (
    K_SPEC_HEADLINE_FIELD,
    SpecChangeMarkedText,
    accept_release_changes_text,
    change_mark_text,
    has_release_change_marks,
    is_review_member_id,
    normalize_review_time,
    release_clean_text,
    system_review_time,
)
from .spec_change_items import changes_problem
from .spec_release import SpecRelease


class SpecChangeRefusalCode(Enum):
    """Why a write of a release is refused."""

    #: The release is ``released`` or ``withdrawn``: its folder is closed to
    #: writes unless the caller passes ``allow_released``.
    RELEASED_FOLDER = "releasedFolder"
    #: The release is in work and marks its changes, but the write names no
    #: change item: an unattributed change is never written.
    NO_ACTIVE_CHANGE_ITEMS = "noActiveChangeItems"
    #: A change item of the write is neither ``CHI-ITEM-<n>`` nor
    #: ``<version>:CHI-ITEM-<n>``, or is named twice.
    CHANGE_ITEM_INVALID = "changeItemInvalid"
    #: The write would change a passage a reviewer's proposal holds, so the
    #: proposal could not stay a mark of its own (SOM §11.9.3).
    REVIEW_MARK_IN_THE_WAY = "reviewMarkInTheWay"


class SpecChangeRefusal(Exception):
    """A write of a release refused; nothing was written."""

    def __init__(
        self,
        code: SpecChangeRefusalCode,
        message: str,
        *,
        path: Optional[str] = None,
        field: Optional[str] = None,
    ) -> None:
        super().__init__(message)
        self.code = code
        self.message = message
        self.path = path
        self.field = field

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "code": self.code.value,
            "path": self.path,
            "field": self.field,
            "message": self.message,
        }

    def __str__(self) -> str:
        return f"SpecChangeRefusal({self.code.value}): {self.message}"


class SpecChangeMode(Enum):
    """Whether the writes of a release are marked (:func:`spec_change_mode`)."""

    #: Values are written as given.
    PLAIN = "plain"
    #: Values are written as release change marks naming the context's change
    #: items, and the sections changed accumulate them in their heading change
    #: ids.
    MARKED = "marked"


def spec_change_mode(
    release: Optional[SpecRelease], *, allow_released: bool = False
) -> SpecChangeMode:
    """Whether the writes in the release *release* are marked (SOM §11.9.3,
    *Where release change marks are written*): no release → ``plain``;
    ``released`` or ``withdrawn`` → refused (``releasedFolder``) unless
    *allow_released*, then ``plain``; ``inWork``, kind not ``initial``, and a
    change set with an item → ``marked``; anything else → ``plain``."""
    if release is None:
        return SpecChangeMode.PLAIN
    status = release.release.status
    if status in ("released", "withdrawn"):
        if allow_released:
            return SpecChangeMode.PLAIN
        raise SpecChangeRefusal(
            SpecChangeRefusalCode.RELEASED_FOLDER,
            f"the release {release.label} is {status}: its documents are not "
            "written (pass allowReleased to write them anyway)",
        )
    if status == "inWork" and release.release.kind != "initial" and release.change_items:
        return SpecChangeMode.MARKED
    return SpecChangeMode.PLAIN


def spec_release_of_prm(model: Any, prm: SpecDocument) -> Optional[SpecRelease]:
    """The release the release document *prm* of *model* records, read on its
    own; ``None`` when *prm* is no ``PRM``."""
    from ..spec_document_set import SpecDocumentSet

    return SpecRelease.read(SpecDocumentSet(model, [("prm.tomspecs.yaml", prm)]))


class SpecChangeContext:
    """What a release write is attributed to: the active change items, and
    the author and time of its attribution tokens."""

    def __init__(
        self,
        change_items: Sequence[str],
        *,
        author: Optional[str] = None,
        at: Optional[str] = None,
    ) -> None:
        self.change_items = list(change_items)
        self.author = author
        self.at = at

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"changeItems": list(self.change_items), "author": self.author, "at": self.at}


def spec_change_section_of(value_path: str) -> str:
    """The section the value at *value_path* belongs to (SOM §11.2): a body
    (``…/content``, text or form) belongs to its parent; any other value is a
    section of its own."""
    slash = value_path.rfind("/")
    if slash > 0 and value_path[slash + 1:] == "content":
        return value_path[:slash]
    return value_path


_ITEM_PATH = re.compile(r"^(.*)-([0-9]+)\Z", re.S)


def _list_of(item_path: str) -> Optional[str]:
    """The list an item path ``<list>-<n>`` belongs to, or ``None``."""
    m = _ITEM_PATH.match(item_path)
    return None if m is None else m.group(1)


def _is_under(path: str, prefix: str) -> bool:
    return path == prefix or path.startswith(f"{prefix}/")


def _copy(doc: SpecDocument) -> SpecDocument:
    """A copy of *doc*'s stores."""
    out = SpecDocument()
    out.load_json(doc.to_json())
    return out


def _text(v: Any) -> str:
    """A value of an embedded data model as Dart's string interpolation
    writes it."""
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "true" if v else "false"
    return str(v)


class SpecChangeWriter:
    """The one write path of a release in work: every value it writes is
    marked against the value's round original with the context's change
    items (:func:`change_mark_text`), and every section it changes
    accumulates the items in its heading change ids, the section a value
    belongs to and no parent (:func:`spec_change_section_of`).

    Structural writes: a new list item gets the items in its own heading's
    change ids and its values are written plain; a removed list item puts
    them on the heading of its list; a moved or renamed item keeps its ids
    and gets the items."""

    def __init__(
        self,
        document: SpecDocument,
        context: SpecChangeContext,
        *,
        model: Any = None,
        schemas: Optional[SpecSchemaResolver] = None,
        clock: Optional[Callable[[], str]] = None,
    ) -> None:
        """A writer for *document* attributing its writes to *context*.
        Refused (:class:`SpecChangeRefusal`) when the context names no change
        item (``noActiveChangeItems``) or an item that is not one or twice
        (``changeItemInvalid``); an author that is not a member id is a
        :class:`ValueError`."""
        self.document = document
        self.context = context
        self.model = model
        self.schemas = schemas
        self._added: list[str] = []
        self._reflection_cache: Optional[SpecReflection] = None
        if context.at is not None:
            self.changed_at = normalize_review_time(context.at)
        elif clock is not None:
            self.changed_at = clock()
        else:
            self.changed_at = system_review_time()
        if not context.change_items:
            raise SpecChangeRefusal(
                SpecChangeRefusalCode.NO_ACTIVE_CHANGE_ITEMS,
                "the release marks its changes, and the write names no change item",
            )
        problem = changes_problem(context.change_items)
        if problem is not None:
            raise SpecChangeRefusal(
                SpecChangeRefusalCode.CHANGE_ITEM_INVALID,
                "the change items of the write are not a list of change items: "
                f"{problem}",
            )
        if context.author is not None and not is_review_member_id(context.author):
            raise ValueError("is not a member id")

    @staticmethod
    def for_release(
        document: SpecDocument,
        release: Optional[SpecRelease],
        context: Optional[SpecChangeContext],
        *,
        model: Any = None,
        schemas: Optional[SpecSchemaResolver] = None,
        allow_released: bool = False,
    ) -> Optional["SpecChangeWriter"]:
        """The writer for *document* in *release*: ``None`` when its writes
        are plain (:func:`spec_change_mode`), else a writer for *context*.
        Refused like :func:`spec_change_mode`, and with
        ``noActiveChangeItems`` when the release marks its writes and
        *context* is ``None``."""
        if spec_change_mode(release, allow_released=allow_released) is SpecChangeMode.PLAIN:
            return None
        if context is None:
            assert release is not None
            raise SpecChangeRefusal(
                SpecChangeRefusalCode.NO_ACTIVE_CHANGE_ITEMS,
                f"the release {release.label} is in work and marks its changes; "
                "name the change items the write serves",
            )
        return SpecChangeWriter(document, context, model=model, schemas=schemas)

    # --- the heading change ids ------------------------------------------

    def record_change(self, section_path: str) -> None:
        """Adds the context's change items to the heading change ids of the
        section *section_path* (SOM §11.2): first-written order, no item
        twice."""
        ids = list(self.document.changes(section_path) or [])
        grew = False
        for item in self.context.change_items:
            if item not in ids:
                ids.append(item)
                grew = True
        if grew:
            self.document.set_changes(section_path, ids)

    def _is_new(self, path: str) -> bool:
        return any(_is_under(path, a) for a in self._added)

    def _is_embedded(self, path: str, field: Optional[str]) -> bool:
        return (
            field is None
            and self.model is not None
            and spec_embedded_content_at(self.model, path) is not None
        )

    # --- values -----------------------------------------------------------

    def _get(self, path: str, field: Optional[str]) -> str:
        if field == K_SPEC_HEADLINE_FIELD:
            v = self.document.headline(path)
        elif field is None:
            v = self.document.content(path)
        else:
            v = self.document.form_field(path, field)
        return v or ""

    def _set(self, path: str, field: Optional[str], value: str) -> None:
        if field == K_SPEC_HEADLINE_FIELD:
            self.document.set_headline(path, value)
        elif field is None:
            self.document.set_content(path, value)
        else:
            self.document.set_form_field(path, field, value)

    @staticmethod
    def section_of(path: str, field: Optional[str]) -> str:
        """The section a value at *path* / *field* belongs to: a headline's
        is its own section."""
        return path if field == K_SPEC_HEADLINE_FIELD else spec_change_section_of(path)

    def _is_markdown(self, path: str, field: Optional[str]) -> bool:
        """Whether the value at *path* / *field* is Markdown whose canonical
        form is compared; never without a model."""
        if self.model is None:
            return False
        from ..spec_value_markdown import spec_value_is_markdown

        if self._reflection_cache is None:
            self._reflection_cache = SpecReflection(self.model)
        return spec_value_is_markdown(self._reflection_cache, path, field)

    def _mark(
        self, path: str, field: Optional[str], current: str, text: str
    ) -> SpecChangeMarkedText:
        r = change_mark_text(
            current,
            text,
            change_items=self.context.change_items,
            author=self.context.author,
            changed_at=self.changed_at,
            canonical=self._is_markdown(path, field),
        )
        if r.refused:
            where = "" if field is None else f" / {field}"
            raise SpecChangeRefusal(
                SpecChangeRefusalCode.REVIEW_MARK_IN_THE_WAY,
                f"the change at {path}{where} touches the proposal {r.refused_mark}; "
                "decide it first, or change the text beside it",
                path=path,
                field=field,
            )
        return r

    def set_value(self, path: str, field: Optional[str], text: str) -> SpecChangeMarkedText:
        """Writes *text* at *path* / *field* (``None``: content;
        ``@headline``: the headline) as release change marks against the
        value's round original, and adds the items to its section's heading
        change ids when it changed. A value under a list item this writer
        added is written plain. An embedded member (with the model) is read as
        YAML and written through :meth:`set_embedded`."""
        current = self._get(path, field)
        if self._is_new(path):
            self._set(path, field, text)
            return SpecChangeMarkedText(self._get(path, field), True, current != text)
        if self._is_embedded(path, field) and len(text) > 0:
            parsed = parse_embedded_yaml(text)
            if parsed.ok:
                self.set_embedded(path, parsed.value)
                now = self._get(path, field)
                return SpecChangeMarkedText(now, True, now != current)
        r = self._mark(path, field, current, text)
        if r.changed:
            self._set(path, field, r.text)
            self.record_change(SpecChangeWriter.section_of(path, field))
        return r

    def set_content(self, path: str, text: str) -> SpecChangeMarkedText:
        """:meth:`set_value` for the content at *path*."""
        return self.set_value(path, None, text)

    def set_form_field(self, path: str, field: str, text: str) -> SpecChangeMarkedText:
        """:meth:`set_value` for the form field *field* of the form at
        *path*."""
        return self.set_value(path, field, text)

    def set_headline(self, path: str, text: str) -> SpecChangeMarkedText:
        """:meth:`set_value` for the headline of the section at *path*."""
        return self.set_value(path, K_SPEC_HEADLINE_FIELD, text)

    def mark_against(
        self, path: str, field: Optional[str], earlier: str
    ) -> SpecChangeMarkedText:
        """Marks the value at *path* / *field*, already written, as a change
        against *earlier* (its round original): the value is read clean and
        marked against *earlier* like :meth:`set_value`."""
        current = self._get(path, field)
        clean = release_clean_text(current)
        r = self._mark(path, field, earlier, clean)
        # No change: the value is its clean text.
        text = r.text if r.changed else clean
        if text != current:
            self._set(path, field, text)
            self.record_change(SpecChangeWriter.section_of(path, field))
        return SpecChangeMarkedText(text, r.exact, text != current)

    # --- embedded members -------------------------------------------------

    def set_embedded(self, path: str, value: Any) -> None:
        """Writes *value* (the JSON data model) at the embedded member *path*
        (SOM §11.3 rule 7) as ``set_embedded`` does, with the changes to its
        prose strings — a string whose schema declares ``contentMediaType:
        text/markdown`` — written as release change marks inside the string;
        every other changed key is written as given and recorded only through
        the heading change ids of the embedded member's section. Entries of
        the list are matched by the member's item key (else by position), keys
        by name; a new entry is written plain. Needs the model."""
        m = self.model
        if m is None:
            raise ValueError(f"the change writer needs the model for {path}")
        definition = spec_embedded_content_at(m, path)
        current = self.document.content(path) or ""
        json_value = to_embedded_json(value)
        if self._is_new(path) or definition is None:
            self.document.set_embedded(path, json_value, model=m, schemas=self.schemas)
            return
        old = None
        if len(current) > 0 and not is_embedded_rendition_text(current):
            parsed = parse_embedded_yaml(current)
            if parsed.ok:
                old = parsed.value
        view = embedded_schema_view(
            definition, self.schemas if self.schemas is not None else SpecSchemaResolver()
        )
        merged = (
            json_value
            if old is None
            else self._merge_embedded(path, old, json_value, view, definition.item_key)
        )
        self.document.set_embedded(path, merged, model=m, schemas=self.schemas)
        if (self.document.content(path) or "") != current:
            self.record_change(spec_change_section_of(path))

    def _merge_embedded(
        self, path: str, old: Any, neu: Any, view: Any, item_key: Optional[str] = None
    ) -> Any:
        if isinstance(neu, str):
            if view is not None and view.is_prose and (old is None or isinstance(old, str)):
                return self._mark(path, None, old or "", neu).text
            return neu
        if isinstance(neu, dict):
            if not isinstance(old, dict):
                return neu
            return {
                str(key): self._merge_embedded(
                    path,
                    old.get(str(key)),
                    value,
                    view.child(str(key)) if view is not None else None,
                )
                for key, value in neu.items()
            }
        if isinstance(neu, list):
            if not isinstance(old, list):
                return neu
            items = view.items if view is not None else None
            out = []
            for i, item in enumerate(neu):
                match = None
                if item_key is not None and isinstance(item, dict) and item_key in item:
                    for o in old:
                        if isinstance(o, dict) and _text(o.get(item_key)) == _text(
                            item[item_key]
                        ):
                            match = o
                            break
                elif item_key is None and i < len(old):
                    match = old[i]
                out.append(
                    item if match is None else self._merge_embedded(path, match, item, items)
                )
            return out
        return neu

    # --- structure --------------------------------------------------------

    def add_list_item(self, list_path: str, *, section_id: Optional[str] = None) -> str:
        """Adds an item to the list at *list_path*: the item gets the change
        items in its own heading's change ids, and the values written under it
        afterwards are plain."""
        item = self.document.add_list_item(list_path, section_id)
        if item not in self._added:
            self._added.append(item)
        self.record_change(item)
        return item

    def remove_list_item(self, item_path: str) -> bool:
        """Removes the list item at *item_path*: its list's heading gets the
        change items, unless the list itself lies under an item this writer
        added."""
        lst = _list_of(item_path)
        ok = self.document.remove_list_item(item_path)
        if not ok:
            return False
        self._added = [a for a in self._added if not _is_under(a, item_path)]
        if lst is not None and not self._is_new(lst):
            self.record_change(lst)
        return True

    def move_list_item(
        self, model: Any, item_path: str, to_index: int, *, to_list: Optional[str] = None
    ) -> Any:
        """Moves the list item at *item_path*: it keeps its heading change
        ids and gets the change items."""
        move = self.document.move_list_item(model, item_path, to_index, to_list)
        added = list(self._added)
        self._added = []
        for a in added:
            p = spec_renamed_path(move.renamed, a)
            if p not in self._added:
                self._added.append(p)
        if not self._is_new(move.path):
            self.record_change(move.path)
        return move

    def set_item_section_id(self, item_path: str, section_id: str) -> None:
        """Renames the list item at *item_path* to *section_id*: it keeps its
        heading change ids and gets the change items."""
        before = self.document.item_section_id(item_path)
        self.document.set_item_section_id(item_path, section_id)
        if before != section_id and not self._is_new(item_path):
            self.record_change(item_path)

    def clear_section(self, path: str) -> None:
        """Clears the section at *path*: every list item beneath it removed,
        every value beneath it written empty as a deletion, its ``codeSpec``
        and ``units`` cleared with the change items on their sections. The
        heading change ids stay. All or nothing: refused
        (:class:`SpecChangeRefusal`), nothing is cleared."""
        before = self.document.to_json()
        added = list(self._added)
        try:
            self._clear_section(path)
        except SpecChangeRefusal:
            binding = self.document.embedded_binding
            self.document.embedded_binding = None
            try:
                self.document.load_json(before)
            finally:
                self.document.embedded_binding = binding
            self._added = added
            raise

    def _clear_section(self, path: str) -> None:
        d = self.document
        lists = sorted((l for l in d.list_paths if _is_under(l, path)), key=len)
        for lst in lists:
            for item in list(d.list_items(lst)):
                self.remove_list_item(item)
        for p in sorted(d.content_paths):
            if _is_under(p, path):
                self.set_value(p, None, "")
        for p in sorted(d.form_paths):
            if not _is_under(p, path):
                continue
            for f in sorted(d.form_field_names(p)):
                self.set_value(p, f, "")
        for p in sorted(d.headline_paths):
            if _is_under(p, path):
                self.set_value(p, K_SPEC_HEADLINE_FIELD, "")
        for p in sorted(d.code_spec_paths):
            if not _is_under(p, path):
                continue
            d.set_code_spec(p, "")
            if not self._is_new(p):
                self.record_change(p)
        for p in sorted(d.units_paths):
            if not _is_under(p, path):
                continue
            d.set_units(p, "")
            if not self._is_new(p):
                self.record_change(p)

    # --- whole documents --------------------------------------------------

    @staticmethod
    def release_view(
        document: SpecDocument,
        *,
        model: Any = None,
        schemas: Optional[SpecSchemaResolver] = None,
    ) -> SpecDocument:
        """A copy of *document* as the release has it so far: every release
        change mark accepted, in content, form fields and headlines; the
        review marks left as written. An embedded member of *model* is
        written canonically again (:func:`embedded_canonical_text`)."""
        view = _copy(document)
        for p in list(view.content_paths):
            v = view.content(p) or ""
            if not has_release_change_marks(v):
                continue
            t = accept_release_changes_text(v)
            if model is not None:
                c = embedded_canonical_text(model, p, t, schemas=schemas)
                if c is not None:
                    t = c
            view.set_content(p, t)
        for p in list(view.form_paths):
            for f in list(view.form_field_names(p)):
                v = view.form_field(p, f) or ""
                if has_release_change_marks(v):
                    view.set_form_field(p, f, accept_release_changes_text(v))
        for p in list(view.headline_paths):
            v = view.headline(p) or ""
            if has_release_change_marks(v):
                view.set_headline(p, accept_release_changes_text(v))
        return view

    def adopt(
        self,
        after: SpecDocument,
        *,
        view: SpecDocument,
        renamed: Optional[dict[str, str]] = None,
    ) -> None:
        """Writes *after* — what an operation made of *view*, this document's
        :meth:`release_view` as it was before the operation — into the
        document as release change marks. *renamed* maps the item paths the
        operation renumbered, old → new.

        The document takes *after*'s structure. A value *after* holds as
        *view* did keeps the document's text, marks included; a changed one is
        marked against the document's; a value cleared under a surviving
        section is marked deleted. An item *after* adds gets the items in its
        own heading change ids and its values plain; an item it removes puts
        them on its list's heading; an item whose stored section id changed,
        and a section whose ``codeSpec`` or ``units`` changed, get them too. A
        *view* holding nothing (a new document) is written plain, its roots
        getting the items. All or nothing."""
        renamed = dict(renamed or {})
        document = self.document
        original = _copy(document)
        inverse = {v: k for k, v in renamed.items()}
        forward = dict(renamed)

        def old_of(p: str) -> str:
            return spec_renamed_path(inverse, p)

        def new_of(p: str) -> str:
            return spec_renamed_path(forward, p)

        fresh = view.is_empty

        kept: set[str] = set()
        added: list[str] = []
        renamed_ids: list[str] = []
        lists = sorted(after.list_paths, key=lambda a: (a.count("/"), a))
        for lst in lists:
            old_items = view.list_items(old_of(lst))
            by_id: dict[str, str] = {}
            for o in old_items:
                id_ = view.item_section_id(o)
                if id_ is not None:
                    by_id[id_] = o
            items = after.list_items(lst)
            match: dict[str, str] = {}
            claimed: set[str] = set()
            for item in items:
                id_ = after.item_section_id(item)
                o = None if id_ is None else by_id.get(id_)
                if o is not None and o not in claimed:
                    claimed.add(o)
                    match[item] = o
            for item in items:
                if item in match:
                    continue
                o = old_of(item)
                if o in old_items and o not in claimed:
                    claimed.add(o)
                    match[item] = o
            for item in items:
                o = match.get(item)
                if o is None:
                    added.append(item)
                    continue
                kept.add(o)
                if o != old_of(item):
                    inverse[item] = o
                    forward[o] = item
                if after.item_section_id(item) != view.item_section_id(o):
                    renamed_ids.append(item)

        def is_new_here(p: str) -> bool:
            return fresh or any(_is_under(p, a) for a in added)

        def live_old(old: str) -> bool:
            prefix = ""
            for s in old.split("/"):
                prefix = s if len(prefix) == 0 else f"{prefix}/{s}"
                lst = _list_of(prefix)
                if lst is not None and prefix in view.list_items(lst) and prefix not in kept:
                    return False
            return True

        binding = document.embedded_binding
        document.embedded_binding = None
        document.load_json(after.to_json())
        changed_sections: list[str] = []
        try:

            def value(p: str, field: Optional[str], a: str, v: str, o: str) -> None:
                if is_new_here(p):
                    return
                if a == v:
                    self._set(p, field, o)
                    return
                if field is None and self._is_embedded(p, field) and len(a) > 0:
                    old_parsed = None if len(o) == 0 else parse_embedded_yaml(o)
                    new_parsed = parse_embedded_yaml(a)
                    definition = spec_embedded_content_at(self.model, p)
                    if new_parsed.ok and (old_parsed is None or old_parsed.ok):
                        schema = embedded_schema_view(
                            definition,
                            self.schemas if self.schemas is not None else SpecSchemaResolver(),
                        )
                        merged = (
                            new_parsed.value
                            if old_parsed is None
                            else self._merge_embedded(
                                p,
                                old_parsed.value,
                                new_parsed.value,
                                schema,
                                None if definition is None else definition.item_key,
                            )
                        )
                        self._set(p, None, write_embedded_yaml(merged, schema))
                        changed_sections.append(spec_change_section_of(p))
                        return
                r = self._mark(p, field, o, a)
                self._set(p, field, r.text)
                if r.changed:
                    changed_sections.append(SpecChangeWriter.section_of(p, field))

            # Content, forms and headlines after holds.
            for p in sorted(after.content_paths):
                old = old_of(p)
                value(
                    p, None, after.content(p) or "", view.content(old) or "",
                    original.content(old) or "",
                )
            for p in sorted(after.form_paths):
                old = old_of(p)
                for f in sorted(after.form_field_names(p)):
                    value(
                        p,
                        f,
                        after.form_field(p, f) or "",
                        view.form_field(old, f) or "",
                        original.form_field(old, f) or "",
                    )
            for p in sorted(after.headline_paths):
                old = old_of(p)
                value(
                    p,
                    K_SPEC_HEADLINE_FIELD,
                    after.headline(p) or "",
                    view.headline(old) or "",
                    original.headline(old) or "",
                )
            # Values after cleared under a section it keeps.
            for old in sorted(view.content_paths):
                p = new_of(old)
                if not live_old(old) or after.content(p) is not None:
                    continue
                value(p, None, "", view.content(old) or "", original.content(old) or "")
            for old in sorted(view.form_paths):
                p = new_of(old)
                if not live_old(old):
                    continue
                for f in sorted(view.form_field_names(old)):
                    if after.form_field(p, f) is not None:
                        continue
                    value(
                        p, f, "", view.form_field(old, f) or "",
                        original.form_field(old, f) or "",
                    )
            for old in sorted(view.headline_paths):
                p = new_of(old)
                if not live_old(old) or after.headline(p) is not None:
                    continue
                value(
                    p,
                    K_SPEC_HEADLINE_FIELD,
                    "",
                    view.headline(old) or "",
                    original.headline(old) or "",
                )
        except SpecChangeRefusal:
            # All or nothing: the document as it was.
            document.load_json(original.to_json())
            raise
        finally:
            document.embedded_binding = binding

        # The heading change ids.
        if fresh:
            roots: set[str] = set()
            for p in [
                *after.content_paths,
                *after.form_paths,
                *after.list_paths,
                *after.headline_paths,
            ]:
                roots.add(p.split("/")[0])
            for r in sorted(roots):
                self.record_change(r)
            return
        for s in changed_sections:
            self.record_change(s)
        for item in added:
            lst = _list_of(item)
            if lst is not None and is_new_here(lst):
                continue
            self.record_change(item)
        for lst in sorted(view.list_paths):
            if not live_old(lst):
                continue
            removed = any(i not in kept for i in view.list_items(lst))
            if removed:
                self.record_change(new_of(lst))
        for item in renamed_ids:
            self.record_change(item)
        places: set[str] = set(after.code_spec_paths) | set(after.units_paths)
        for old in list(view.code_spec_paths):
            if live_old(old):
                places.add(new_of(old))
        for old in list(view.units_paths):
            if live_old(old):
                places.add(new_of(old))
        for p in sorted(places):
            if is_new_here(p):
                continue
            old = old_of(p)
            if after.code_spec(p) != view.code_spec(old) or after.units(p) != view.units(old):
                self.record_change(p)


def spec_release_views(doc_set: Any) -> tuple[dict[str, SpecDocument], Any]:
    """The release's view of every document of *doc_set*
    (:meth:`SpecChangeWriter.release_view`), as it is before an operation
    runs, and a set of copies of them the operation runs on."""
    from ..spec_document_set import SpecDocumentSet

    befores: dict[str, SpecDocument] = {}
    for n in doc_set.names:
        befores[n] = SpecChangeWriter.release_view(doc_set.get(n), model=doc_set.model)
    copies = [(k, _copy(v)) for k, v in befores.items()]
    return befores, SpecDocumentSet(doc_set.model, copies)
