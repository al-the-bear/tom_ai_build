"""The generic, meta-model-driven modification API (YRD7) — a faithful port of
``tom_som_dart_runtime/lib/src/spec_editor.dart``.

:class:`SpecEditor` lets a consumer walk any document's meta tree and
create/modify/delete sections, list items, headlines, ids, content and
**typed** form fields *without a generated facade*: every operation resolves
its path against the :class:`SpecModel` first (:meth:`SpecReflection.resolve`)
and converts values at the store boundary through the same
``spec_typed_values`` helpers the generated accessors call — so a typed facade
is provably a thin layer over exactly this API.

Typed contract (mirrored by all nine runtimes):
  * ``int`` / ``float`` / ``num`` / ``bool`` values are native on both sides;
  * enum values travel as validated **constant-name strings** at this generic
    layer (``'high'``), because the generic API has no generated enum types —
    only the facade layer converts to native constants;
  * ``None`` (or ``''``) clears a value (D4);
  * writes are strict (:class:`ValueError` for a wrong type, an out-of-domain
    enum name, or a string the declared type cannot read); typed reads raise
    :class:`ValueError` on stored text the declared type cannot read
    (``lots`` in an ``int``) rather than reading it as unset.
"""

from __future__ import annotations

import datetime as _dt
from typing import Any, Optional

from .spec_document import SpecDocument
from .spec_model import FormFieldSpec, SpecField, SpecModel
from .spec_reflection import SpecNodeKind, SpecReflection, SpecResolution
from .spec_section_id import generate_list_item_section_id
from .spec_value_markdown import (
    spec_canonical_value,
    spec_normalize_value_markdown,
    spec_value_is_markdown,
)
from .spec_typed_values import (
    som_format_bool,
    som_format_double,
    som_format_enum_name,
    som_format_int,
    som_format_num,
    som_parse_bool,
    som_parse_double,
    som_parse_enum_name,
    som_parse_int,
    som_parse_num,
    som_scalar_base,
    som_typed_text_readable,
)


def _scalar_base(type_name: Optional[str]) -> Optional[str]:
    """Strips a trailing ``?`` from a declared type name."""
    if type_name is None:
        return None
    return type_name[:-1] if type_name.endswith("?") else type_name


class SpecEditor:
    """Generic, typed, meta-validated editing over a :class:`SpecDocument`."""

    def __init__(
        self,
        document: SpecDocument,
        reflection: SpecReflection,
        *,
        schemas: Any = None,
        changes: Any = None,
    ) -> None:
        #: The document being edited (the sparse value stores).
        self.document = document
        #: The value-free meta-model queries the editor validates against.
        self.reflection = reflection
        #: Finds the JSON Schemas of embedded members; ``None``: the bundled
        #: copies.
        self.schemas = schemas
        #: The write path of a release in work
        #: (``release.spec_change_marks.SpecChangeWriter``), or ``None``
        #: (values written plainly). Every write goes through it: every value
        #: as release change marks naming its change items, every structural
        #: change recorded in the heading change ids (SOM §11.9.3, SOM §11.2
        #: ``changes``).
        self.changes = changes

    @classmethod
    def for_model(
        cls,
        document: SpecDocument,
        model: SpecModel,
        *,
        schemas: Any = None,
        changes: Any = None,
    ) -> "SpecEditor":
        """Convenience: builds the editor for *document* over *model*."""
        return cls(document, SpecReflection(model), schemas=schemas, changes=changes)

    # --- resolution ---------------------------------------------------------

    def resolve(self, path: str) -> SpecResolution:
        """Resolves *path* against the meta-model, raising :class:`ValueError`
        for a dangling path — the strict companion to
        :meth:`SpecReflection.resolve`."""
        r = self.reflection.resolve(path)
        if r is None:
            raise ValueError(f"path {path!r} does not resolve against the model")
        return r

    # --- value leaves (content / scalar / enum / scalar list item) ----------

    def value(self, path: str) -> Any:
        """The typed value at the value leaf *path*, or ``None`` when unset.

        The returned type follows the model: ``int``/``float``/``num``/``bool``
        scalars return the parsed native value, enum leaves the validated
        constant name, everything else the raw string. Raises
        :class:`ValueError` when *path* is not a value leaf.
        """
        r = self._value_leaf(path)
        raw = self.document.content(path)
        if raw is None or raw == "":
            return None
        if r.kind == SpecNodeKind.ENUM_VALUE:
            return som_parse_enum_name(raw, r.field.enum_values if r.field else [])
        _require_readable(r.field.type if r.field else None, raw, path, path)
        return _parse_scalar(raw, _scalar_base(r.field.type if r.field else None))

    def set_value(self, path: str, v: Any) -> None:
        """Sets the value leaf at *path* to *v*, converting at the store
        boundary.

        ``None`` clears. For typed scalars *v* must be the native type (or a
        string, taken verbatim); for enum leaves *v* must be one of the field's
        constant names. Raises :class:`ValueError` for a non-leaf path, a wrong
        value type, or an out-of-domain enum name.

        An embedded member (SOM §11.3 rule 7) is written through
        ``set_embedded``: *v* is its value (the embedded data model: lists,
        dicts, scalars), or a ``str`` holding its YAML text, which is read
        first (a text that does not parse raises a ``SpecEmbeddedException``
        with ``embeddedParse``). Either way the value is checked against its
        schema (:attr:`schemas`) and written canonically.
        """
        r = self._value_leaf(path)
        from .spec_embedded import SpecEmbeddedContent

        if (
            r.kind == SpecNodeKind.CONTENT
            and SpecEmbeddedContent.of_field(r.field) is not None
            and v is not None
            and v != ""
        ):
            from .spec_embedded import (
                EMBEDDED_PARSE,
                SpecEmbeddedException,
                SpecEmbeddedFinding,
                parse_embedded_yaml,
                set_embedded,
            )

            value = v
            if isinstance(v, str):
                parsed = parse_embedded_yaml(v)
                if not parsed.ok:
                    raise SpecEmbeddedException(
                        EMBEDDED_PARSE,
                        path,
                        parsed.errors[0][0],
                        [SpecEmbeddedFinding(EMBEDDED_PARSE, m, l) for m, l in parsed.errors],
                    )
                value = parsed.value
            if self.changes is not None:
                self.changes.set_embedded(path, value)
                return
            set_embedded(
                self.document, path, value, model=self.reflection.model, schemas=self.schemas
            )
            return
        if isinstance(v, (dict, list)):
            raise ValueError(f"path {path!r}: a {r.kind.value} leaf takes a scalar value")
        text = self._format(v, r.kind, r.field, path)
        # A Markdown value is stored in its canonical form (SOM §11.3,
        # *Markdown inside a value*).
        if isinstance(text, str) and spec_value_is_markdown(self.reflection, path):
            text = spec_normalize_value_markdown(text)
        if self.changes is not None:
            self.changes.set_content(path, text)
        else:
            self.document.set_content(path, text)

    def _value_leaf(self, path: str) -> SpecResolution:
        r = self.resolve(path)
        if not r.is_value_leaf:
            raise ValueError(
                f"path {path!r} is a {r.kind.value} node, not a value leaf"
            )
        return r

    # --- headlines (YRD3) ---------------------------------------------------

    def headline(self, path: str) -> Optional[str]:
        """The stored headline at *path*, or ``None`` when the section renders
        its effective default title."""
        self.resolve(path)
        return self.document.headline(path)

    def set_headline(self, path: str, value: Optional[str]) -> None:
        """Sets the stored headline at *path*; empty/``None`` returns the
        section to its default title."""
        self.resolve(path)
        if self.changes is not None:
            self.changes.set_headline(path, value if value is not None else "")
        else:
            self.document.set_headline(path, value if value is not None else "")

    # --- typed form fields --------------------------------------------------

    def form_value(self, path: str, field: str) -> Any:
        """The typed value of form *field* at the ``@Form`` section *path*, or
        ``None`` when unset.

        Raises :class:`ValueError` for a non-form path, an unknown field, or
        stored text the declared type cannot read (``lots`` in an ``int``
        field) — such a value is reported by ``validate_document`` as
        ``valueTypeMismatch`` and is never silently read as unset.
        """
        ff = self._form_field(path, field)
        raw = self.document.form_field(path, field)
        if raw is None or raw == "":
            return None
        if ff.enum_values:
            return som_parse_enum_name(raw, ff.enum_values)
        _require_readable(ff.type, raw, path, f'form field "{field}"')
        return _parse_scalar(raw, _scalar_base(ff.type))

    def set_form_value(self, path: str, field: str, v: Any) -> None:
        """Sets form *field* at the ``@Form`` section *path* to the typed value
        *v* (``None`` clears), converting through the shared boundary helpers.

        Raises :class:`ValueError` for a wrong value type, an out-of-domain
        enum name, or a string the declared type cannot read, and for a
        non-empty value of a deprecated field (:attr:`FormFieldSpec.deprecated`):
        it is closed to new values, though it may still be cleared.
        """
        ff = self._form_field(path, field)
        if ff.deprecated is not None and v is not None and v != "":
            raise ValueError(
                f'form field "{field}" of {path} is deprecated: {ff.deprecated}'
            )
        if ff.enum_values:
            stored = som_format_enum_name(
                self._string_or_none(v, path, field), ff.enum_values
            )
        else:
            stored = self._format(
                v, SpecNodeKind.SCALAR, None, path, type_name=ff.type, where=field
            )
        if isinstance(stored, str):
            stored = spec_canonical_value(self.reflection, path, field, stored)
        if self.changes is not None:
            self.changes.set_form_field(path, field, stored)
        else:
            self.document.set_form_field(path, field, stored)

    def form_fields(self, path: str) -> list[FormFieldSpec]:
        """The form-field specs of the ``@Form`` section at *path*, in
        declaration order — the meta a generic editor UI renders from."""
        r = self.resolve(path)
        if r.kind != SpecNodeKind.FORM:
            raise ValueError(
                f"path {path!r} is a {r.kind.value} node, not a @Form section"
            )
        return r.field.form_fields if r.field else []

    def _form_field(self, path: str, field: str) -> FormFieldSpec:
        r = self.resolve(path)
        if r.kind != SpecNodeKind.FORM:
            raise ValueError(
                f"path {path!r} is a {r.kind.value} node, not a @Form section"
            )
        for ff in (r.field.form_fields if r.field else []):
            if ff.name == field:
                return ff
        raise ValueError(f"{field!r} is not a form field of {path}")

    # --- structural operations ----------------------------------------------

    def add_list_item(
        self,
        list_path: str,
        section_id: Optional[str] = None,
        month: Optional[int] = None,
        day: Optional[int] = None,
    ) -> str:
        """Appends a new item to the list at *list_path* and returns its stable
        item path.

        When the list field carries a ``@SectionIdPattern`` and no explicit
        *section_id* is given, a fresh id is generated from the pattern
        (:func:`generate_list_item_section_id`, dated *month*/*day* — defaulting
        to today). Raises :class:`ValueError` when *list_path* is not a list.
        """
        r = self.resolve(list_path)
        if r.kind != SpecNodeKind.LIST:
            raise ValueError(
                f"path {list_path!r} is a {r.kind.value} node, not a list"
            )
        id_ = section_id
        pattern = r.field.section_id_pattern if r.field else None
        if id_ is None and pattern is not None:
            today = _dt.date.today()
            id_ = generate_list_item_section_id(
                pattern,
                today.month if month is None else month,
                today.day if day is None else day,
                self.document.list_item_section_ids(list_path),
            )
        if self.changes is not None:
            return self.changes.add_list_item(list_path, section_id=id_)
        return self.document.add_list_item(list_path, id_)

    def remove_list_item(self, item_path: str) -> bool:
        """Removes the list item at *item_path* with every value beneath it.
        Returns ``True`` when an item was found and removed."""
        if self.changes is not None:
            return self.changes.remove_list_item(item_path)
        return self.document.remove_list_item(item_path)

    def move_list_item(
        self, item_path: str, to_index: int, to_list: Optional[str] = None
    ) -> Any:
        """Moves the list item at *item_path* to *to_index* of its list, or of
        *to_list* (:meth:`SpecDocument.move_list_item`)."""
        if self.changes is not None:
            return self.changes.move_list_item(
                self.reflection.model, item_path, to_index, to_list=to_list
            )
        return self.document.move_list_item(
            self.reflection.model, item_path, to_index, to_list
        )

    def clear_section(self, path: str) -> None:
        """Clears every value at *path* and beneath it — content, form entries,
        nested list items, stored headlines and ids — returning the subtree to
        the untouched "empty = no value" state (D4). The node itself remains
        addressable (structure lives in the model, not the document). In a
        release (:attr:`changes`) its values are marked deleted and its heading
        change ids stay (``SpecChangeWriter.clear_section``)."""
        self.resolve(path)
        if self.changes is not None:
            self.changes.clear_section(path)
        else:
            self.document.remove_values_under(path)

    # --- conversion ----------------------------------------------------------

    def _format(
        self,
        v: Any,
        kind: SpecNodeKind,
        field: Optional[SpecField],
        path: str,
        type_name: Optional[str] = None,
        where: Optional[str] = None,
    ) -> str:
        """Formats *v* for the store per the leaf's declared type; a string is
        stored verbatim (the plain-text serialization is authoritative) when the
        type can read it, and refused when it cannot."""
        if v is None:
            return ""
        if kind == SpecNodeKind.ENUM_VALUE:
            return som_format_enum_name(
                self._string_or_none(v, path, where or path),
                field.enum_values if field else [],
            )
        base = _scalar_base(type_name if type_name is not None else
                            (field.type if field else None))
        is_bool = isinstance(v, bool)
        is_int = isinstance(v, int) and not is_bool
        is_float = isinstance(v, float)
        if base == "int":
            if is_int:
                return som_format_int(v)
        elif base == "double":
            if is_float:
                return som_format_double(v)
            if is_int:
                return som_format_double(float(v))
        elif base == "num":
            if is_int or is_float:
                return som_format_num(v)
        elif base == "bool":
            if is_bool:
                return som_format_bool(v)
        if isinstance(v, str):
            if base in ("int", "double", "num", "bool") and not \
                    som_typed_text_readable(base, v):
                raise ValueError(
                    f"{v!r} at {where or path}: cannot be read as {base}"
                )
            return v
        raise ValueError(
            f"{v!r} at {where or path}: wrong value type for a "
            f"{base or 'String'} field"
        )

    def _string_or_none(self, v: Any, path: str, field: str) -> Optional[str]:
        if v is None:
            return None
        if isinstance(v, str):
            return v
        raise ValueError(f"{field}: expected a str for this field of {path}")


def _require_readable(
    type_name: Optional[str], raw: str, path: str, what: str
) -> None:
    """Raises :class:`ValueError` when *raw* is text a *type_name* field cannot
    read — the typed read would otherwise answer ``None``, indistinguishable
    from an unset field."""
    if som_typed_text_readable(type_name, raw):
        return
    raise ValueError(
        f'{path}: {what} holds "{raw}", which is not readable as '
        f"{som_scalar_base(type_name)}"
    )


def _parse_scalar(raw: str, base: Optional[str]) -> Any:
    """Parses stored text per the declared scalar base type."""
    if base == "int":
        return som_parse_int(raw)
    if base == "double":
        return som_parse_double(raw)
    if base == "num":
        return som_parse_num(raw)
    if base == "bool":
        return som_parse_bool(raw)
    return raw
