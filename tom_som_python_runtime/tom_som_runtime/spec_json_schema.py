"""The JSON Schemas of embedded sections (SOM §11.3 rule 7): where a schema is
found (:class:`SpecSchemaResolver`) and a checker of the keywords the bundled
schemas use (:class:`SpecJsonSchemaChecker`) — a port of
``tom_som_dart_runtime/lib/src/spec_json_schema.dart``, with the view of a
schema the canonical writing reads (:class:`SpecSchemaView`), so the
conformance cases decide both.

No dependency: the checker is hand-written. A schema is read with
:func:`json.loads`, so every JSON object is a ``dict`` in the order written and
the order of its ``properties`` survives.

**The data model.** A value is JSON: ``None``, a ``bool``, a ``str``, an
``int`` or a finite ``float``, a ``list``, or a ``dict`` with string keys in
the order written.

**Versions.** A schema's version is part of its ``$id``
(``…/schemas/<id>/<version>/<id>.schema.json``), so an older or newer version
of a schema is simply another ``$id``: it is resolved like any other, and
found when an override folder or the bundled copies hold it.

**Bundled copies.** The runtime ships copies of the published schemas
(:data:`~tom_som_runtime.spec_bundled_schemas.SPEC_BUNDLED_JSON_SCHEMAS`), the
default of :attr:`SpecSchemaResolver.bundled`; a caller may pass its own map.

**Patterns.** ``pattern`` is an ECMAScript regular expression read in Unicode
mode; this port reads it with :mod:`re` after translating the constructs whose
meaning differs (``$`` is the end of the text, ``\\d`` and ``\\w`` are ASCII).
A pattern :mod:`re` cannot read is reported as unsupported.
"""

from __future__ import annotations

import json
import math
import os
import re
from typing import Any, Optional
from urllib.parse import unquote, urljoin, urlsplit
from urllib.request import pathname2url, url2pathname

from .spec_bundled_schemas import SPEC_BUNDLED_JSON_SCHEMAS


# ---------------------------------------------------------------------------
# The data model
# ---------------------------------------------------------------------------


def is_json_number(v: Any) -> bool:
    """Whether *v* is a number of the data model (``int`` or ``float``; a
    ``bool`` is not)."""
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def json_text(v: Any) -> str:
    """*v* as compact JSON, as Dart's ``jsonEncode`` writes it."""
    return json.dumps(v, ensure_ascii=False, separators=(",", ":"))


def _escape_pointer(key: str) -> str:
    return key.replace("~", "~0").replace("/", "~1")


# ---------------------------------------------------------------------------
# Resolving
# ---------------------------------------------------------------------------


class SpecResolvedSchema:
    """A JSON Schema :class:`SpecSchemaResolver` found."""

    def __init__(
        self, *, schema: Any, uri: str, source: str, file: Optional[str] = None
    ) -> None:
        #: The decoded schema: a JSON object (``dict``) or a boolean schema.
        self.schema = schema
        #: The URI the schema is known by: its ``$id`` (without a fragment),
        #: else the ``file:`` URI of the file it was read from. A ``$ref`` in
        #: it resolves against this URI.
        self.uri = uri
        #: Where it was found: ``override`` (an override folder), ``bundled``
        #: (copies passed to the resolver) or ``path`` (a file named by path).
        self.source = source
        #: The file it was read from; ``None`` for a bundled copy.
        self.file = file


_SCHEME = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]+:")


def _file_uri(path: str) -> str:
    return "file://" + pathname2url(os.path.abspath(path))


def _file_path(uri: str) -> str:
    parts = urlsplit(uri)
    return url2pathname(parts.path)


class SpecSchemaResolver:
    """Finds the JSON Schemas of embedded sections. It never reads from the
    network.

    A ``schema`` value is resolved as follows:

    1. **A ``$id``** (a value with a URI scheme of two or more letters,
       :meth:`is_schema_id`) is looked up, the first match winning:

       1. in each of :attr:`override_dirs`, in order, the published layout
          ``<dir>/<id>/<version>/<id>.schema.json`` — the ``$id``'s last three
          path segments name the file (:meth:`override_relative_path`), and the
          file matches only when its own ``$id`` is the one asked for;
       2. in the bundled copies (:attr:`bundled`, by default
          :data:`SPEC_BUNDLED_JSON_SCHEMAS`), by ``$id``.

       A ``file:`` URI is read from its file.
    2. **A path** is read relative to :attr:`base_dir` (the DocSpecs schema
       file's folder; the current folder when none is given).

    A ``$ref`` to another schema resolves through the same lookup.
    """

    def __init__(
        self,
        *,
        override_dirs: Optional[list[str]] = None,
        base_dir: Optional[str] = None,
        bundled: Optional[dict[str, str]] = None,
    ) -> None:
        #: The folders searched for a ``$id`` before the bundled copies.
        self.override_dirs: list[str] = list(override_dirs or [])
        #: The folder a relative schema path is read from; ``None`` reads it
        #: from the current folder.
        self.base_dir = base_dir
        #: The bundled copies, ``$id`` → JSON text.
        self.bundled: dict[str, str] = (
            SPEC_BUNDLED_JSON_SCHEMAS if bundled is None else dict(bundled)
        )
        self._cache: dict[str, Optional[SpecResolvedSchema]] = {}

    @staticmethod
    def bundled_ids() -> list[str]:
        """The ``$id``\ s of the bundled copies."""
        return list(SPEC_BUNDLED_JSON_SCHEMAS)

    @staticmethod
    def is_schema_id(value: str) -> bool:
        """Whether a ``schema`` value is a ``$id``: a URI with a scheme of two
        or more letters (so a Windows drive letter ``C:`` stays a path)."""
        return _SCHEME.match(value) is not None

    @staticmethod
    def override_relative_path(id: str) -> Optional[str]:
        """The path below an override folder of the schema *id*: its last
        three path segments, ``<id>/<version>/<id>.schema.json``. ``None``
        when the ``$id`` does not end that way."""
        bare = SpecSchemaResolver.without_fragment(id)
        try:
            path_part = urlsplit(bare).path
        except ValueError:
            q = bare.find("?")
            path_part = bare if q < 0 else bare[:q]
            m = _SCHEME.match(path_part)
            if m is not None:
                path_part = path_part[m.end():]
        segments = [unquote(s) for s in path_part.split("/") if s != ""]
        if len(segments) < 3:
            return None
        last = segments[-3:]
        if last[2] != f"{last[0]}.schema.json":
            return None
        return "/".join(last)

    @staticmethod
    def without_fragment(uri: str) -> str:
        """*uri* without its fragment."""
        hash_ = uri.find("#")
        return uri if hash_ < 0 else uri[:hash_]

    def resolve(self, schema_value: str) -> Optional[SpecResolvedSchema]:
        """Resolves a ``schema`` value: a ``$id`` by :meth:`lookup_id`, a path
        by reading the file. ``None`` when it is neither a readable path nor a
        known ``$id``."""
        value = schema_value.strip()
        if SpecSchemaResolver.is_schema_id(value):
            if value.lower().startswith("file:"):
                try:
                    return self.read_file(
                        _file_path(SpecSchemaResolver.without_fragment(value)),
                        "path",
                    )
                except Exception:  # noqa: BLE001 - an unreadable URI
                    return None
            return self.lookup_id(value)
        base = self.base_dir if self.base_dir is not None else os.getcwd()
        return self.read_file(
            value if os.path.isabs(value) else f"{base}/{value}", "path"
        )

    def lookup_id(self, id: str) -> Optional[SpecResolvedSchema]:
        """The schema whose ``$id`` is *id* (a fragment is ignored), from the
        override folders or the bundled copies; ``None`` when none holds
        it."""
        bare = SpecSchemaResolver.without_fragment(id)
        key = f"id:{bare}"
        if key in self._cache:
            return self._cache[key]
        found = self._lookup_id_uncached(bare)
        self._cache[key] = found
        return found

    def _lookup_id_uncached(self, id: str) -> Optional[SpecResolvedSchema]:
        relative = SpecSchemaResolver.override_relative_path(id)
        if relative is not None:
            for d in self.override_dirs:
                found = self.read_file(f"{d}/{relative}", "override")
                schema = found.schema if found is not None else None
                if isinstance(schema, dict) and isinstance(schema.get("$id"), str):
                    if SpecSchemaResolver.without_fragment(schema["$id"]) == id:
                        return found
        if id not in self.bundled:
            return None
        decoded = SpecSchemaResolver._decode(self.bundled[id])
        if decoded is _NOT_A_SCHEMA:
            return None
        return SpecResolvedSchema(schema=decoded, uri=id, source="bundled")

    def read_file(
        self, path: str, source: str = "path"
    ) -> Optional[SpecResolvedSchema]:
        """The schema in the file *path*, known by its ``$id`` when it has
        one, else by the file's URI; ``None`` when the file is missing or no
        JSON object or boolean."""
        absolute = os.path.abspath(path)
        key = f"file:{source}:{absolute}"
        if key in self._cache:
            return self._cache[key]
        result: Optional[SpecResolvedSchema] = None
        try:
            if os.path.isfile(absolute):
                with open(absolute, encoding="utf-8") as fh:
                    decoded = SpecSchemaResolver._decode(fh.read())
                if decoded is not _NOT_A_SCHEMA:
                    id_ = decoded.get("$id") if isinstance(decoded, dict) else None
                    result = SpecResolvedSchema(
                        schema=decoded,
                        uri=(
                            SpecSchemaResolver.without_fragment(id_)
                            if isinstance(id_, str)
                            else _file_uri(absolute)
                        ),
                        source=source,
                        file=absolute,
                    )
        except (OSError, UnicodeDecodeError):
            result = None
        self._cache[key] = result
        return result

    @staticmethod
    def _decode(text: str) -> Any:
        try:
            decoded = json.loads(text)
        except ValueError:
            return _NOT_A_SCHEMA
        if isinstance(decoded, (dict, bool)):
            return decoded
        return _NOT_A_SCHEMA


_NOT_A_SCHEMA = object()


# ---------------------------------------------------------------------------
# Checking
# ---------------------------------------------------------------------------


class SpecJsonSchemaError:
    """One schema error: the instance's JSON Pointer (:attr:`pointer`, ``''``
    the root, ``/0/provider``), its JSON path (:attr:`path`, ``$``,
    ``$[0].provider``) and the message."""

    def __init__(self, pointer: str, path: str, message: str) -> None:
        self.pointer = pointer
        self.path = path
        self.message = message

    def __str__(self) -> str:
        return f"{self.path}: {self.message}"


class SpecJsonSchemaUnsupported:
    """A schema keyword the checker met but does not support. Reported, never
    silently ignored (``embeddedSchemaUnsupported``)."""

    def __init__(self, keyword: str, location: str) -> None:
        #: The keyword (``patternProperties``), or ``format: <name>``, or
        #: ``items`` for the array form of ``items``, or ``pattern`` for a
        #: pattern the regular expression engine cannot read.
        self.keyword = keyword
        #: Where it stands: the schema it was reached by (the value named,
        #: else its ``$id``), ``#``, and the JSON Pointer into that schema.
        self.location = location

    @property
    def message(self) -> str:
        """The finding's message."""
        return (
            f'the schema keyword "{self.keyword}" is not supported '
            f"(at {self.location})"
        )


class SpecJsonSchemaResult:
    """The result of :meth:`SpecJsonSchemaChecker.check`."""

    def __init__(
        self,
        errors: list[SpecJsonSchemaError],
        unsupported: list[SpecJsonSchemaUnsupported],
    ) -> None:
        #: The schema errors, in the checker's order.
        self.errors = errors
        #: The unsupported keywords met, in the order met, each once.
        self.unsupported = unsupported

    @property
    def passed(self) -> bool:
        """Whether the value passed (unsupported keywords aside)."""
        return not self.errors


class _Resource:
    """One schema document: its root, the URI its ``$ref``s resolve against,
    the name it is shown by in a finding, and whether it is draft-07."""

    def __init__(self, root: Any, uri: str, display: str) -> None:
        self.root = root
        self.uri = uri
        self.display = display
        self.draft07 = isinstance(root, dict) and "draft-07" in _dart_string(
            root.get("$schema")
        )


class _Loc:
    """One schema as the checker walks it: the resource and the node at a
    JSON Pointer of it."""

    def __init__(self, res: _Resource, node: Any, pointer: str) -> None:
        self.res = res
        self.node = node
        self.pointer = pointer

    def at(self, key: str, node: Any) -> "_Loc":
        return _Loc(self.res, node, f"{self.pointer}/{_escape_pointer(key)}")


_SUPPORTED_KEYWORDS = frozenset({
    "$ref", "type", "enum", "const", "minLength", "pattern", "format",
    "minimum", "maximum", "minItems", "uniqueItems", "items", "contains",
    "required", "minProperties", "properties", "additionalProperties",
    "propertyNames", "allOf", "anyOf", "oneOf", "if", "then", "else",
})

_ANNOTATION_KEYWORDS = frozenset({
    "$schema", "$id", "title", "description", "$defs", "default", "examples",
    "$comment",
    # The media type of a string's content: `text/markdown` marks a prose
    # field, which takes release change marks (SOM §11.9.3; TD-20).
    "contentMediaType",
})

_SUPPORTED_FORMATS = frozenset({"date", "uri"})

_DATE = re.compile(r"^([0-9]{4})-([0-9]{2})-([0-9]{2})\Z")
_URI = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*:[^\s]*\Z")
_INDEX = re.compile(r"^[+-]?[0-9]+\Z")


def _ecma_pattern(pattern: str) -> re.Pattern:
    """*pattern* (ECMAScript, Unicode mode) compiled with :mod:`re`: ``$``
    outside a class is the end of the text (``\\Z``), ``\\d`` / ``\\w`` (and
    ``\\D`` / ``\\W`` outside a class) are ASCII. Raises :class:`re.error`
    for a pattern :mod:`re` cannot read."""
    out: list[str] = []
    in_class = False
    i = 0
    n = len(pattern)
    while i < n:
        c = pattern[i]
        if c == "\\" and i + 1 < n:
            e = pattern[i + 1]
            if e == "d":
                out.append("0-9" if in_class else "[0-9]")
            elif e == "w":
                out.append("A-Za-z0-9_" if in_class else "[A-Za-z0-9_]")
            elif e == "D" and not in_class:
                out.append("[^0-9]")
            elif e == "W" and not in_class:
                out.append("[^A-Za-z0-9_]")
            else:
                out.append(pattern[i:i + 2])
            i += 2
            continue
        if in_class:
            if c == "]":
                in_class = False
            out.append(c)
        elif c == "[":
            # `[]` matches nothing and `[^]` anything in ECMAScript; re would
            # read the `]` as a member.
            if pattern.startswith("[]", i):
                out.append("(?!)")
                i += 2
                continue
            if pattern.startswith("[^]", i):
                out.append("[\\s\\S]")
                i += 3
                continue
            in_class = True
            out.append(c)
            if pattern.startswith("[^", i):
                out.append("^")
                i += 1
        elif c == "$":
            out.append(r"\Z")
        else:
            out.append(c)
        i += 1
    return re.compile("".join(out))


class SpecJsonSchemaChecker:
    """Checks a JSON value against a JSON Schema, supporting exactly the
    keywords the bundled schemas use:

    - applicators and references: ``$ref`` (within a schema, ``#/…`` JSON
      Pointers, and to another schema by ``$id`` or path, with a fragment),
      ``allOf``, ``anyOf``, ``oneOf``, ``if`` / ``then`` / ``else``,
      ``properties``, ``additionalProperties`` (boolean or schema),
      ``propertyNames``, ``items`` (a schema), ``contains``;
    - assertions: ``type`` (a name or a list; ``integer`` is a number without
      a fraction), ``enum``, ``const``, ``minLength`` (Unicode code points),
      ``pattern`` (ECMAScript, searched anywhere in the string), ``format``
      (``date``: ``YYYY-MM-DD``, a real calendar date; ``uri``: a scheme,
      ``:``, and no whitespace), ``minimum``, ``maximum``, ``minItems``,
      ``uniqueItems``, ``minProperties``, ``required``;
    - annotations, ignored by design: ``$schema``, ``$id``, ``title``,
      ``description``, ``$defs``, ``default``, ``examples``, ``$comment``,
      ``contentMediaType``.

    Every other keyword is reported as unsupported
    (:attr:`SpecJsonSchemaResult.unsupported`) where the check meets it, and
    so is another ``format`` and the array form of ``items``. A schema whose
    ``$schema`` names draft-07 reads a ``$ref`` as replacing its siblings;
    every other schema applies them beside it (2020-12).

    **The order of the errors** is part of the cross-runtime contract (the
    Dart reference documents it): at one schema ``$ref``; ``type``; ``enum``;
    ``const``; string, number, array and object assertions; then ``allOf``,
    ``anyOf``, ``oneOf``, ``if`` / ``then`` / ``else``. ``anyOf`` and
    ``oneOf`` report one error of their own, never their branches' errors.
    """

    #: The keywords the checker evaluates.
    supported_keywords = _SUPPORTED_KEYWORDS
    #: The annotation keywords, ignored by design.
    annotation_keywords = _ANNOTATION_KEYWORDS
    #: The formats ``format`` checks.
    supported_formats = _SUPPORTED_FORMATS

    def __init__(self, resolver: SpecSchemaResolver) -> None:
        #: Where ``$ref``s to other schemas are found.
        self.resolver = resolver
        self._resources: dict[str, Optional[_Resource]] = {}
        self._unsupported: list[SpecJsonSchemaUnsupported] = []
        self._unsupported_seen: set[str] = set()

    def missing_reference(
        self, root: SpecResolvedSchema, name: str
    ) -> Optional[str]:
        """The first ``$ref`` reachable from *root* (transitively, through the
        other schemas it names) that resolves to no schema, as a message
        naming it; ``None`` when every one resolves. *name* is the ``schema``
        value *root* was found by."""
        start = self._resource(root, name)
        pending = [start]
        seen = {start.uri}
        while pending:
            res = pending.pop(0)
            for ref in SpecJsonSchemaChecker._references(res.root):
                target = self._resolve_ref(res, ref)
                if target is None:
                    return (
                        f"the schema {name} refers to {ref}, which is neither "
                        "a readable path nor a known $id"
                    )
                if target.res.uri not in seen:
                    seen.add(target.res.uri)
                    pending.append(target.res)
        return None

    def check(
        self, instance: Any, root: SpecResolvedSchema, name: str
    ) -> SpecJsonSchemaResult:
        """Checks *instance* against *root* (found by the ``schema`` value
        *name*)."""
        self._unsupported = []
        self._unsupported_seen = set()
        res = self._resource(root, name)
        errors: list[SpecJsonSchemaError] = []
        self._validate(_Loc(res, res.root, ""), instance, "", instance, errors)
        return SpecJsonSchemaResult(errors, list(self._unsupported))

    def _resource(self, schema: SpecResolvedSchema, name: str) -> _Resource:
        key = f"root:{schema.uri}"
        res = self._resources.get(key)
        if res is None:
            res = _Resource(schema.schema, schema.uri, name)
            self._resources[key] = res
        return res

    @staticmethod
    def _references(node: Any) -> list[str]:
        """The ``$ref`` strings of *node* (every object at any depth; ``enum``
        and ``const`` hold data and are skipped), in document order."""
        out: list[str] = []

        def walk(n: Any) -> None:
            if isinstance(n, dict):
                ref = n.get("$ref")
                if isinstance(ref, str):
                    out.append(ref)
                for k, v in n.items():
                    if k in ("enum", "const"):
                        continue
                    walk(v)
            elif isinstance(n, list):
                for x in n:
                    walk(x)

        walk(node)
        return out

    def _resolve_ref(self, from_: _Resource, ref: str) -> Optional[_Loc]:
        """The schema a ``$ref`` *ref* in *from_* names, or ``None`` when its
        document or its fragment resolves to nothing."""
        hash_ = ref.find("#")
        doc_part = ref if hash_ < 0 else ref[:hash_]
        fragment = "" if hash_ < 0 else ref[hash_ + 1:]
        res: Optional[_Resource]
        if doc_part == "":
            res = from_
        else:
            try:
                absolute = SpecSchemaResolver.without_fragment(
                    urljoin(from_.uri, doc_part)
                )
            except ValueError:
                return None
            if not _SCHEME.match(absolute):
                return None
            if absolute in self._resources:
                res = self._resources[absolute]
            else:
                if absolute.startswith("file:"):
                    try:
                        found = self.resolver.read_file(_file_path(absolute))
                    except Exception:  # noqa: BLE001 - an unreadable URI
                        found = None
                else:
                    found = self.resolver.lookup_id(absolute)
                res = (
                    None
                    if found is None
                    else _Resource(found.schema, found.uri, absolute)
                )
                self._resources[absolute] = res
            if res is None:
                return None
        if fragment == "":
            return _Loc(res, res.root, "")
        if not fragment.startswith("/"):
            return None
        node: Any = res.root
        pointer = ""
        for raw in fragment[1:].split("/"):
            key = unquote(raw.replace("~1", "/").replace("~0", "~"))
            pointer = f"{pointer}/{_escape_pointer(key)}"
            if isinstance(node, dict) and key in node:
                node = node[key]
            elif isinstance(node, list) and _INDEX.match(key):
                i = int(key)
                if i < 0 or i >= len(node):
                    return None
                node = node[i]
            else:
                return None
        return _Loc(res, node, pointer)

    def _unsupported_at(self, loc: _Loc, keyword: str) -> None:
        location = f"{loc.res.display}#{loc.pointer}"
        key = f"{location} {keyword}"
        if key not in self._unsupported_seen:
            self._unsupported_seen.add(key)
            self._unsupported.append(SpecJsonSchemaUnsupported(keyword, location))

    def _passes(self, loc: _Loc, instance: Any, pointer: str, root: Any) -> bool:
        errors: list[SpecJsonSchemaError] = []
        self._validate(loc, instance, pointer, root, errors)
        return not errors

    def _validate(
        self,
        loc: _Loc,
        instance: Any,
        pointer: str,
        root: Any,
        errors: list[SpecJsonSchemaError],
    ) -> None:
        schema = loc.node

        def error(message: str) -> None:
            errors.append(
                SpecJsonSchemaError(pointer, spec_json_path(pointer, root), message)
            )

        if isinstance(schema, bool):
            if not schema:
                error("No value is allowed by this false schema.")
            return
        if not isinstance(schema, dict):
            return

        ref = schema.get("$ref")
        ref_only = isinstance(ref, str) and loc.res.draft07
        if not ref_only:
            for k in schema.keys():
                if k not in _SUPPORTED_KEYWORDS and k not in _ANNOTATION_KEYWORDS:
                    self._unsupported_at(loc, k)
        if isinstance(ref, str):
            target = self._resolve_ref(loc.res, ref)
            if target is not None:
                self._validate(target, instance, pointer, root, errors)
            if ref_only:
                return

        # type
        type_ = schema.get("type")
        if type_ is not None:
            types = (
                [_dart_string(t) for t in type_]
                if isinstance(type_, list)
                else [_dart_string(type_)]
            )
            if not any(_is_type(instance, t) for t in types):
                error(
                    f"Expected {' or '.join(types)}; "
                    f"received {_type_name(instance)}."
                )
        # enum, const
        enum_values = schema.get("enum")
        if isinstance(enum_values, list) and not any(
            _json_equal(e, instance) for e in enum_values
        ):
            error(f"Value must be one of {json_text(enum_values)}.")
        if "const" in schema and not _json_equal(schema["const"], instance):
            error(f"Value must equal {json_text(schema['const'])}.")
        # strings
        fmt = schema.get("format")
        if isinstance(instance, str):
            min_length = schema.get("minLength")
            if is_json_number(min_length):
                length = len(instance)
                if length < min_length:
                    noun = (
                        "Unicode character"
                        if min_length == 1
                        else "Unicode characters"
                    )
                    error(
                        f"Text must contain at least {_number(min_length)} "
                        f"{noun}; received {length}."
                    )
            pattern = schema.get("pattern")
            if isinstance(pattern, str):
                compiled: Optional[re.Pattern] = None
                try:
                    compiled = _ecma_pattern(pattern)
                except re.error:
                    self._unsupported_at(loc.at("pattern", pattern), "pattern")
                if compiled is not None and compiled.search(instance) is None:
                    error(f"Text must match the pattern {json_text(pattern)}.")
            if isinstance(fmt, str):
                if fmt not in _SUPPORTED_FORMATS:
                    self._unsupported_at(loc, f"format: {fmt}")
                elif not _format_holds(fmt, instance):
                    error(f"Text must be a valid {json_text(fmt)} value.")
        elif isinstance(fmt, str) and fmt not in _SUPPORTED_FORMATS:
            self._unsupported_at(loc, f"format: {fmt}")
        # numbers
        if is_json_number(instance):
            minimum = schema.get("minimum")
            if is_json_number(minimum) and instance < minimum:
                error(
                    f"Number must be at least {_number(minimum)}; "
                    f"received {_number(instance)}."
                )
            maximum = schema.get("maximum")
            if is_json_number(maximum) and instance > maximum:
                error(
                    f"Number must be at most {_number(maximum)}; "
                    f"received {_number(instance)}."
                )
        # arrays
        if isinstance(instance, list):
            min_items = schema.get("minItems")
            if is_json_number(min_items) and len(instance) < min_items:
                noun = "item" if min_items == 1 else "items"
                error(
                    f"Array must contain at least {_number(min_items)} {noun}; "
                    f"received {len(instance)}."
                )
            if schema.get("uniqueItems") is True:
                found = False
                for i in range(len(instance)):
                    for j in range(i + 1, len(instance)):
                        if _json_equal(instance[i], instance[j]):
                            error(
                                "Array items must be unique; indexes "
                                f"{i} and {j} contain equal values."
                            )
                            found = True
                            break
                    if found:
                        break
            items = schema.get("items")
            if isinstance(items, list):
                self._unsupported_at(loc, "items")
            elif isinstance(items, (dict, bool)):
                for i, item in enumerate(instance):
                    self._validate(
                        loc.at("items", items), item, f"{pointer}/{i}", root, errors
                    )
            contains = schema.get("contains")
            if isinstance(contains, (dict, bool)):
                at = loc.at("contains", contains)
                matches = sum(
                    1
                    for i, item in enumerate(instance)
                    if self._passes(at, item, f"{pointer}/{i}", root)
                )
                if matches == 0:
                    error(
                        "Array must contain at least 1 item matching the "
                        '"contains" schema; 0 matched.'
                    )
        # objects
        if isinstance(instance, dict):
            required = schema.get("required")
            if isinstance(required, list):
                for name in required:
                    if name not in instance:
                        error(f"Property {json_text(name)} is required.")
            min_properties = schema.get("minProperties")
            if is_json_number(min_properties) and len(instance) < min_properties:
                noun = "property" if min_properties == 1 else "properties"
                error(
                    f"Object must contain at least {_number(min_properties)} "
                    f"{noun}; received {len(instance)}."
                )
            properties = schema.get("properties")
            additional = schema.get("additionalProperties")
            for raw_key, value in instance.items():
                key = str(raw_key)
                child_pointer = f"{pointer}/{_escape_pointer(key)}"
                if isinstance(properties, dict) and key in properties:
                    self._validate(
                        loc.at("properties", properties).at(key, properties[key]),
                        value,
                        child_pointer,
                        root,
                        errors,
                    )
                elif additional is False:
                    error(f"Additional property {json_text(key)} is not allowed.")
                elif isinstance(additional, dict):
                    self._validate(
                        loc.at("additionalProperties", additional),
                        value,
                        child_pointer,
                        root,
                        errors,
                    )
            property_names = schema.get("propertyNames")
            if isinstance(property_names, (dict, bool)):
                for raw_key in instance.keys():
                    key = str(raw_key)
                    name_errors: list[SpecJsonSchemaError] = []
                    self._validate(
                        loc.at("propertyNames", property_names),
                        key,
                        pointer,
                        root,
                        name_errors,
                    )
                    for e in name_errors:
                        error(f"Property name {json_text(key)}: {e.message}")
        # combinators
        all_of = schema.get("allOf")
        if isinstance(all_of, list):
            at = loc.at("allOf", all_of)
            for i, member in enumerate(all_of):
                self._validate(at.at(str(i), member), instance, pointer, root, errors)
        any_of = schema.get("anyOf")
        if isinstance(any_of, list):
            at = loc.at("anyOf", any_of)
            any_ = False
            for i, member in enumerate(any_of):
                if self._passes(at.at(str(i), member), instance, pointer, root):
                    any_ = True
            if not any_:
                error(
                    f"Value must match at least one of {len(any_of)} schemas; "
                    "none matched."
                )
        one_of = schema.get("oneOf")
        if isinstance(one_of, list):
            at = loc.at("oneOf", one_of)
            matches = 0
            for i, member in enumerate(one_of):
                if self._passes(at.at(str(i), member), instance, pointer, root):
                    matches += 1
            if matches != 1:
                verdict = "none matched" if matches == 0 else "more than one matched"
                error(
                    f"Value must match exactly one of {len(one_of)} schemas; "
                    f"{verdict}."
                )
        if_schema = schema.get("if")
        if isinstance(if_schema, (dict, bool)):
            branch = (
                "then"
                if self._passes(loc.at("if", if_schema), instance, pointer, root)
                else "else"
            )
            next_ = schema.get(branch)
            if isinstance(next_, (dict, bool)):
                self._validate(loc.at(branch, next_), instance, pointer, root, errors)


def _is_integer(v: Any) -> bool:
    if isinstance(v, bool):
        return False
    if isinstance(v, int):
        return True
    return isinstance(v, float) and math.isfinite(v) and v.is_integer()


def _is_type(v: Any, type_: str) -> bool:
    if type_ == "null":
        return v is None
    if type_ == "boolean":
        return isinstance(v, bool)
    if type_ == "string":
        return isinstance(v, str)
    if type_ == "array":
        return isinstance(v, list)
    if type_ == "object":
        return isinstance(v, dict)
    if type_ == "number":
        return is_json_number(v)
    if type_ == "integer":
        return _is_integer(v)
    return False


def _type_name(v: Any) -> str:
    """The JSON type name of *v* (``integer`` for a number without a
    fraction)."""
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "boolean"
    if isinstance(v, str):
        return "string"
    if isinstance(v, list):
        return "array"
    if isinstance(v, dict):
        return "object"
    if is_json_number(v):
        return "integer" if _is_integer(v) else "number"
    return "value"


def _format_holds(fmt: str, value: str) -> bool:
    if fmt == "date":
        m = _DATE.match(value)
        if m is None:
            return False
        year, month, day = int(m.group(1)), int(m.group(2)), int(m.group(3))
        if month < 1 or month > 12 or day < 1:
            return False
        days = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        leap = (year % 4 == 0 and year % 100 != 0) or year % 400 == 0
        return day <= (29 if month == 2 and leap else days[month - 1])
    if fmt == "uri":
        return _URI.match(value) is not None
    return True


def _json_equal(a: Any, b: Any) -> bool:
    """JSON equality: numbers by value, lists by item, objects by key set."""
    if is_json_number(a) and is_json_number(b):
        return a == b
    if isinstance(a, list) and isinstance(b, list):
        return len(a) == len(b) and all(_json_equal(x, y) for x, y in zip(a, b))
    if isinstance(a, dict) and isinstance(b, dict):
        return len(a) == len(b) and all(
            k in b and _json_equal(v, b[k]) for k, v in a.items()
        )
    if isinstance(a, bool) or isinstance(b, bool):
        return isinstance(a, bool) and isinstance(b, bool) and a == b
    if is_json_number(a) or is_json_number(b):
        return False
    return type(a) is type(b) and a == b


def _dart_double(n: float) -> str:
    """A ``double`` as Dart's ``toString`` writes it."""
    if math.isnan(n):
        return "NaN"
    if math.isinf(n):
        return "Infinity" if n > 0 else "-Infinity"
    if n.is_integer() and abs(n) < 1e21:
        return f"{int(n)}.0"
    text = repr(n)
    if "e" in text:
        mantissa, exponent = text.split("e")
        sign = "-" if exponent.startswith("-") else "+"
        return f"{mantissa}e{sign}{exponent.lstrip('+-').lstrip('0') or '0'}"
    return text


def _number(n: Any) -> str:
    """A number as the messages print it: an integral value as a whole
    number."""
    if _is_integer(n) and abs(n) < 1e15:
        return str(int(n))
    if isinstance(n, float):
        return _dart_double(n)
    return str(n)


def _dart_string(v: Any) -> str:
    """A value as Dart's string interpolation prints it (for ``type``
    names)."""
    if isinstance(v, str):
        return v
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, float):
        return _dart_double(v)
    if isinstance(v, int):
        return str(v)
    return json_text(v)


# ---------------------------------------------------------------------------
# The schema view of the canonical writing
# ---------------------------------------------------------------------------

#: The ``contentMediaType`` of a prose string (TD-20): a string field whose
#: schema declares it takes release change marks inside an embedded value
#: (SOM §11.9.3).
K_SPEC_PROSE_MEDIA_TYPE = "text/markdown"


class SpecSchemaView:
    """The view of a schema the canonical writing reads (SOM §11.3 rule 7):
    the order a schema declares its ``properties`` in, and the schema of a key
    or a list item. A view holds every schema that applies at a place — the
    one there, the targets of its ``$ref``\ s and the members of its
    ``allOf`` — so the properties a ``$ref``'d schema declares come first,
    then those of the ``allOf`` members, then the schema's own."""

    def __init__(self, checker: "SpecJsonSchemaChecker", locs: list) -> None:
        self._checker = checker
        self._locs = locs

    @staticmethod
    def of(
        resolver: SpecSchemaResolver, root: SpecResolvedSchema, name: str
    ) -> "SpecSchemaView":
        """The view of the whole of *root* (found by the ``schema`` value
        *name*)."""
        checker = SpecJsonSchemaChecker(resolver)
        res = checker._resource(root, name)
        return SpecSchemaView(checker, [_Loc(res, res.root, "")])

    def _expanded(self) -> list:
        """Every schema applying at this view: each location, then its
        ``$ref`` target (unfolded the same way), then its ``allOf``
        members."""
        out: list = []
        seen: set = set()

        def add(loc: "_Loc", depth: int) -> None:
            if depth > 32:
                return
            node = loc.node
            if not isinstance(node, dict):
                return
            key = f"{loc.res.uri}#{loc.pointer}"
            if key in seen:
                return
            seen.add(key)
            ref = node.get("$ref")
            if isinstance(ref, str):
                target = self._checker._resolve_ref(loc.res, ref)
                if target is not None:
                    add(target, depth + 1)
                if loc.res.draft07:
                    return
            all_of = node.get("allOf")
            if isinstance(all_of, list):
                for i, member in enumerate(all_of):
                    add(loc.at("allOf", all_of).at(str(i), member), depth + 1)
            out.append(loc)

        for loc in self._locs:
            add(loc, 0)
        return out

    @property
    def property_order(self) -> list[str]:
        """The property names the schemas declare, in declaration order: a
        ``$ref``'d schema's first, then the ``allOf`` members', then the
        schema's own; each once."""
        out: list[str] = []
        seen: set = set()
        for loc in self._expanded():
            properties = loc.node.get("properties")
            if not isinstance(properties, dict):
                continue
            for key in properties:
                if key not in seen:
                    seen.add(key)
                    out.append(key)
        return out

    def child(self, key: str) -> Optional["SpecSchemaView"]:
        """The view of the value under *key*; ``None`` when no schema declares
        it."""
        locs = []
        for loc in self._expanded():
            properties = loc.node.get("properties")
            if isinstance(properties, dict) and key in properties:
                locs.append(loc.at("properties", properties).at(key, properties[key]))
        return None if not locs else SpecSchemaView(self._checker, locs)

    @property
    def content_media_type(self) -> Optional[str]:
        """The ``contentMediaType`` the schemas declare here (the first one);
        ``None`` when none does. A string whose schema declares
        ``text/markdown`` is prose: it takes release change marks (SOM
        §11.9.3, *Embedded values*; :data:`K_SPEC_PROSE_MEDIA_TYPE`)."""
        for loc in self._expanded():
            v = loc.node.get("contentMediaType")
            if isinstance(v, str):
                return v
        return None

    @property
    def is_prose(self) -> bool:
        """Whether the schemas declare this place prose."""
        return self.content_media_type == K_SPEC_PROSE_MEDIA_TYPE

    @property
    def items(self) -> Optional["SpecSchemaView"]:
        """The view of a list item; ``None`` when no schema declares
        ``items``."""
        locs = []
        for loc in self._expanded():
            items = loc.node.get("items")
            if isinstance(items, dict):
                locs.append(loc.at("items", items))
        return None if not locs else SpecSchemaView(self._checker, locs)


_PLAIN_SEGMENT = re.compile(r"^[A-Za-z_][A-Za-z0-9_-]*\Z")


def spec_json_path(pointer: str, value: Any) -> str:
    """The DocSpecs JSON path of the JSON Pointer *pointer* into *value*:
    ``$``, ``$[0].provider``, ``$['a key']`` — a list index in brackets, a key
    matching ``[A-Za-z_][A-Za-z0-9_-]*`` after a dot, any other key quoted
    with ``'`` (a ``'`` in it escaped as ``\\'``)."""
    if pointer == "":
        return "$"
    out = "$"
    current: Any = value
    for raw in pointer[1:].split("/"):
        segment = raw.replace("~1", "/").replace("~0", "~")
        if isinstance(current, list):
            out += f"[{segment}]"
            index = int(segment) if _INDEX.match(segment) else None
            current = (
                current[index]
                if index is not None and 0 <= index < len(current)
                else None
            )
        else:
            if _PLAIN_SEGMENT.match(segment):
                out += f".{segment}"
            else:
                escaped = segment.replace("'", "\\'")
                out += f"['{escaped}']"
            current = current.get(segment) if isinstance(current, dict) else None
    return out
