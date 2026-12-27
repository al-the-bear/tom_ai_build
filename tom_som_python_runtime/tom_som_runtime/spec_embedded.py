"""Embedded sections (SOM §11.3 rule 7; DocSpecs specification, *Embedded
YAML*): a section type with ``format: yaml`` and a ``content:`` block holds one
fenced ``yaml`` block whose value is checked against a JSON Schema — the
release document's dependency changes (``DEPCH``, a list of todos keyed by
``id``) are one. A port of the DocSpecs side of
``tom_som_dart_runtime/lib/src/spec_embedded.dart``: the definition
(:class:`SpecEmbeddedContent`), the block finder
(:func:`find_embedded_yaml_block`), the reading (:func:`parse_embedded_yaml`)
and the checks (:func:`check_embedded_yaml`, :func:`check_embedded_value`).
The SOM embedded API (``setEmbedded``, the canonical writing, the instance
tier) is not ported yet.

The checks report under the DocSpecs finding names: ``embeddedMissing``,
``embeddedParse``, ``embeddedSchema``, ``embeddedDuplicateKey``,
``embeddedSchemaNotFound``, the runtime's own ``embeddedSchemaUnsupported``,
and the warning ``embeddedComments``.

**The data model.** A value is JSON with ordered mappings: ``None``, a
``bool``, a ``str``, an ``int`` or a ``float``, a ``list``, or a ``dict`` with
string keys in the order written.

The value is read as DocSpecs reads it: YAML 1.2 with the core schema, aliases
expanded, a date kept as the string written, a map key that is not a string a
parse finding. The YAML is read with PyYAML's composer (its own YAML 1.1
resolution is not used); a message from the reader itself is PyYAML's and
differs from the other runtimes', the line is the contract.
"""

from __future__ import annotations

import math
import re
from typing import Any, Callable, Optional

import yaml
from yaml.nodes import MappingNode, Node, ScalarNode, SequenceNode

from .spec_json_schema import (
    SpecJsonSchemaChecker,
    SpecSchemaResolver,
    is_json_number,
)

# The finding codes (the DocSpecs rule names).
EMBEDDED_MISSING = "embeddedMissing"
EMBEDDED_PARSE = "embeddedParse"
EMBEDDED_SCHEMA = "embeddedSchema"
EMBEDDED_DUPLICATE_KEY = "embeddedDuplicateKey"
EMBEDDED_SCHEMA_NOT_FOUND = "embeddedSchemaNotFound"
EMBEDDED_SCHEMA_UNSUPPORTED = "embeddedSchemaUnsupported"
EMBEDDED_COMMENTS = "embeddedComments"

#: The prefix of a parse message whose rest is the YAML reader's own.
EMBEDDED_PARSE_PREFIX = "the YAML does not parse: "

_SHAPES = ("list", "map", "value")
_DOCSPECS_KEYS = ("media-type", "schema", "shape", "item-key")


class SpecEmbeddedContent:
    """What the YAML of an embedded member must be: the ``content:`` block of
    a DocSpecs section type with ``format: yaml``."""

    #: The shapes a value's top level may take.
    shapes = _SHAPES
    #: The keys a DocSpecs ``content:`` block may hold.
    doc_specs_keys = _DOCSPECS_KEYS

    def __init__(
        self,
        *,
        media_type: Optional[str] = None,
        schema: Optional[str] = None,
        shape: Optional[str] = None,
        item_key: Optional[str] = None,
    ) -> None:
        #: The content's media type, e.g.
        #: ``application/vnd.tom.tomspecs.dependency-changes+yaml``.
        self.media_type = media_type
        #: The JSON Schema the value satisfies: a ``$id`` or a path relative
        #: to the DocSpecs schema file; ``None`` when the member names none.
        self.schema = schema
        #: The top level: ``list``, ``map`` or ``value`` (any value, the
        #: default).
        self.shape = shape if shape is not None else "value"
        #: With :attr:`shape` ``list``: the key whose value identifies an
        #: entry.
        self.item_key = item_key

    @staticmethod
    def from_doc_specs(type_name: str, node: Any) -> "SpecEmbeddedContent":
        """Reads the DocSpecs ``content:`` block of section type *type_name*
        (DocSpecs specification, *The ``content:`` block*).

        Raises :class:`ValueError` naming the type for an unknown key, a
        missing ``media-type`` or ``schema``, a ``shape`` other than ``list``,
        ``map`` or ``value``, and an ``item-key`` without ``shape: list``."""

        def fail(message: str):
            raise ValueError(f"Section type '{type_name}': content: {message}")

        entries = [(str(k), v) for k, v in dict(node).items()]
        values = dict(entries)
        unknown = [k for k, _ in entries if k not in _DOCSPECS_KEYS]
        if unknown:
            fail(
                f"unknown key{'' if len(unknown) == 1 else 's'} "
                + ", ".join(f"'{k}'" for k in unknown)
                + f" (known: {', '.join(_DOCSPECS_KEYS)})"
            )

        def required(key: str) -> str:
            value = values.get(key)
            if not isinstance(value, str) or value.strip() == "":
                fail(f"'{key}' is required and must be a string")
            return value.strip()

        media_type = required("media-type")
        schema = required("schema")
        shape = "value"
        shape_value = values.get("shape")
        if shape_value is not None:
            if not isinstance(shape_value, str) or shape_value not in _SHAPES:
                fail(
                    f"shape '{_dart_string(shape_value)}' is not one of "
                    "list, map, value"
                )
            shape = shape_value
        item_key: Optional[str] = None
        item_key_value = values.get("item-key")
        if item_key_value is not None:
            if not isinstance(item_key_value, str) or item_key_value.strip() == "":
                fail("'item-key' must be a string")
            if shape != "list":
                fail("'item-key' is allowed only with 'shape: list'")
            item_key = item_key_value.strip()
        return SpecEmbeddedContent(
            media_type=media_type, schema=schema, shape=shape, item_key=item_key
        )

    @staticmethod
    def entry_address(section_id: str, key_value: Any) -> str:
        """The address of the list entry whose :attr:`item_key` value is
        *key_value* in the section *section_id*: ``<SECTION-ID>#<key value>``
        (``DEPCH#DEP-3``)."""
        return f"{section_id}#{_dart_string(key_value)}"


# ---------------------------------------------------------------------------
# The fenced block
# ---------------------------------------------------------------------------


class SpecEmbeddedBlock:
    """The fenced ``yaml`` block of an embedded section's text: its content
    and the line of its first content line; or why the text holds no single
    block."""

    def __init__(self, content: str, content_line: int, problem: Optional[str]) -> None:
        #: The YAML between the fences.
        self.content = content
        #: The line (1-based, in the numbering the caller gave) of
        #: :attr:`content`'s first line.
        self.content_line = content_line
        #: Why there is no single block; ``None`` when there is one.
        self.problem = problem


_OPENING = re.compile(r"^ {0,3}(`{3,}|~{3,})\s*([^\s`]*)")


def find_embedded_yaml_block(lines: list[str], first_line: int = 1) -> SpecEmbeddedBlock:
    """The one fenced ``yaml`` block of an embedded section's text *lines*
    (exactly one block whose language is ``yaml``, nothing beside it but
    blank lines), or why there is none. *first_line* is the line number of
    ``lines[0]``."""
    blocks: list[tuple[int, int, str]] = []
    i = 0
    outside = False
    while i < len(lines):
        match = _OPENING.match(lines[i])
        if match is None:
            if lines[i].strip() != "":
                outside = True
            i += 1
            continue
        fence = match.group(1)
        language = match.group(2).lower()
        closing = re.compile(
            "^ {0,3}" + re.escape(fence[0]) + "{" + str(len(fence)) + r",}\s*\Z"
        )
        end = i + 1
        while end < len(lines) and closing.match(lines[end]) is None:
            end += 1
        if end >= len(lines):
            return SpecEmbeddedBlock(
                "",
                0,
                f"the fenced block opened on line {first_line + i} is never closed",
            )
        blocks.append((i, end, language))
        i = end + 1
    yaml_blocks = [b for b in blocks if b[2] == "yaml"]
    if not yaml_blocks:
        return SpecEmbeddedBlock("", 0, "the section holds no fenced yaml block")
    if len(yaml_blocks) > 1:
        return SpecEmbeddedBlock(
            "",
            0,
            f"the section holds {len(yaml_blocks)} fenced yaml blocks; it must "
            "hold exactly one",
        )
    if len(blocks) > 1 or outside:
        return SpecEmbeddedBlock(
            "",
            0,
            "the section holds text beside its fenced yaml block; it must hold "
            "the block alone",
        )
    start, end, _ = yaml_blocks[0]
    return SpecEmbeddedBlock(
        "\n".join(lines[start + 1:end]), first_line + start + 1, None
    )


# ---------------------------------------------------------------------------
# Parsing
# ---------------------------------------------------------------------------

_PLAIN_TAG = "!som-plain"

_CORE_NULL = re.compile(r"^(~|null|Null|NULL|)\Z")
_CORE_BOOL = re.compile(r"^(true|True|TRUE|false|False|FALSE)\Z")
_CORE_INT10 = re.compile(r"^[-+]?[0-9]+\Z")
_CORE_INT8 = re.compile(r"^0o[0-7]+\Z")
_CORE_INT16 = re.compile(r"^0x[0-9a-fA-F]+\Z")
_CORE_FLOAT = re.compile(
    r"^[-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?\Z"
)
_CORE_INF = re.compile(r"^([-+]?)\.(inf|Inf|INF)\Z")
_CORE_NAN = re.compile(r"^\.(nan|NaN|NAN)\Z")


class _ComposeLoader(yaml.SafeLoader):
    """PyYAML's composer with its YAML 1.1 implicit resolution switched off: a
    plain scalar without a tag is tagged :data:`_PLAIN_TAG` and resolved by
    the YAML 1.2 core schema here."""

    yaml_implicit_resolvers: dict = {}

    def resolve(self, kind, value, implicit):  # noqa: D401 - PyYAML hook
        if kind is ScalarNode and implicit[0]:
            return _PLAIN_TAG
        return super().resolve(kind, value, implicit)


def _core_value(text: str) -> Any:
    """A plain scalar read by the YAML 1.2 core schema."""
    if _CORE_NULL.match(text):
        return None
    if _CORE_BOOL.match(text):
        return text[0] in "tT"
    if _CORE_INT10.match(text):
        return int(text, 10)
    if _CORE_INT8.match(text):
        return int(text[2:], 8)
    if _CORE_INT16.match(text):
        return int(text[2:], 16)
    if _CORE_FLOAT.match(text):
        return float(text)
    m = _CORE_INF.match(text)
    if m is not None:
        return -math.inf if m.group(1) == "-" else math.inf
    if _CORE_NAN.match(text):
        return math.nan
    return text


def _scalar_value(node: ScalarNode) -> Any:
    tag = node.tag
    if tag == _PLAIN_TAG:
        return _core_value(node.value)
    if tag == "tag:yaml.org,2002:str":
        return node.value
    if tag in (
        "tag:yaml.org,2002:null",
        "tag:yaml.org,2002:bool",
        "tag:yaml.org,2002:int",
        "tag:yaml.org,2002:float",
    ):
        return _core_value(node.value)
    # Any other tag: the value as the core schema reads it, quoted as written.
    return node.value if node.style else _core_value(node.value)


class SpecEmbeddedParse:
    """An embedded YAML text read into the data model."""

    def __init__(
        self,
        value: Any,
        lines: dict[str, int],
        errors: list[tuple[str, Optional[int]]],
        comment_line: Optional[int],
    ) -> None:
        #: The value; ``None`` too when :attr:`errors` is not empty.
        self.value = value
        #: The line (1-based, in the text) of each node, by its JSON Pointer
        #: (``''`` the root, ``/0/provider``), in the order read.
        self.lines = lines
        #: Why the text does not read, in order: the message and its line.
        #: A message from the YAML reader itself is the reader's own; the line
        #: is the contract.
        self.errors = errors
        #: The line (1-based) of the first YAML comment, or ``None``.
        self.comment_line = comment_line

    @property
    def ok(self) -> bool:
        """Whether the text reads."""
        return not self.errors

    def line_of(self, pointer: str) -> Optional[int]:
        """The line of the node at *pointer*, else of its nearest ancestor
        that has one."""
        current = pointer
        while True:
            line = self.lines.get(current)
            if line is not None:
                return line
            if current == "":
                return None
            current = current[: current.rfind("/")]


def _key_value(node: Node) -> Any:
    """A key node's value, for the duplicate check (collections by
    identity)."""
    if isinstance(node, ScalarNode):
        v = _scalar_value(node)
        return (type(v).__name__ if not is_json_number(v) else "num", v)
    return ("node", id(node))


def _duplicate_key(node: Node, seen: set[int]) -> Optional[Node]:
    """The first key node repeating an earlier key of its mapping (the YAML
    reader refuses the text then), in document order."""
    if id(node) in seen:
        return None
    seen.add(id(node))
    if isinstance(node, MappingNode):
        keys: list[Any] = []
        for key, value in node.value:
            k = _key_value(key)
            if k in keys:
                return key
            keys.append(k)
            found = _duplicate_key(key, seen) or _duplicate_key(value, seen)
            if found is not None:
                return found
    elif isinstance(node, SequenceNode):
        for item in node.value:
            found = _duplicate_key(item, seen)
            if found is not None:
                return found
    return None


def parse_embedded_yaml(text: str) -> SpecEmbeddedParse:
    """Reads the YAML *text* of an embedded value (YAML 1.2 core schema,
    aliases expanded, dates kept as the string written). A map key that is
    not a string is an error at its line."""
    try:
        node = yaml.compose(text, Loader=_ComposeLoader)
    except yaml.MarkedYAMLError as e:
        mark = e.problem_mark or e.context_mark
        return SpecEmbeddedParse(
            None,
            {},
            [(f"{EMBEDDED_PARSE_PREFIX}{e}", None if mark is None else mark.line + 1)],
            None,
        )
    except yaml.YAMLError as e:
        return SpecEmbeddedParse(None, {}, [(f"{EMBEDDED_PARSE_PREFIX}{e}", None)], None)
    if node is None:
        return SpecEmbeddedParse(None, {"": 1}, [], None)
    duplicate = _duplicate_key(node, set())
    if duplicate is not None:
        return SpecEmbeddedParse(
            None,
            {},
            [
                (
                    f"{EMBEDDED_PARSE_PREFIX}Duplicate mapping key.",
                    duplicate.start_mark.line + 1,
                )
            ],
            None,
        )
    scalar_spans: list[tuple[int, int]] = []
    errors: list[tuple[str, Optional[int]]] = []
    lines: dict[str, int] = {}

    def convert(n: Node, pointer: str) -> Any:
        lines[pointer] = n.start_mark.line + 1
        if isinstance(n, MappingNode):
            result: dict[str, Any] = {}
            for key_node, value_node in n.value:
                if isinstance(key_node, ScalarNode):
                    scalar_spans.append(
                        (key_node.start_mark.index, key_node.end_mark.index)
                    )
                    key = _scalar_value(key_node)
                else:
                    key = None
                if not isinstance(key, str):
                    source = text[key_node.start_mark.index:key_node.end_mark.index]
                    errors.append(
                        (
                            f"map key {source.strip()} is not a string",
                            key_node.start_mark.line + 1,
                        )
                    )
                    continue
                result[key] = convert(value_node, f"{pointer}/{_escape_pointer(key)}")
            return result
        if isinstance(n, SequenceNode):
            return [convert(item, f"{pointer}/{i}") for i, item in enumerate(n.value)]
        scalar_spans.append((n.start_mark.index, n.end_mark.index))
        return _scalar_value(n)

    value = convert(node, "")
    if errors:
        return SpecEmbeddedParse(None, lines, errors, None)
    return SpecEmbeddedParse(value, lines, [], _first_comment_line(text, scalar_spans))


def _first_comment_line(
    content: str, scalar_spans: list[tuple[int, int]]
) -> Optional[int]:
    """The 1-based line of the first comment in *content*: a ``#`` at the
    start of a line or after a space or tab that lies inside no scalar."""
    offset = 0
    for line_index, text in enumerate(content.split("\n")):
        for c, ch in enumerate(text):
            if ch != "#":
                continue
            if c > 0 and text[c - 1] not in (" ", "\t"):
                continue
            at = offset + c
            if not any(s <= at < e for s, e in scalar_spans):
                return line_index + 1
        offset += len(text) + 1
    return None


def _escape_pointer(key: str) -> str:
    return key.replace("~", "~0").replace("/", "~1")


# ---------------------------------------------------------------------------
# Checking
# ---------------------------------------------------------------------------


class SpecEmbeddedFinding:
    """One finding of an embedded value: its :attr:`code`, its
    :attr:`message` and the :attr:`line` it concerns (in the numbering the
    check was given), when known."""

    def __init__(self, code: str, message: str, line: Optional[int] = None) -> None:
        #: The finding's code: one of the ``embedded…`` rule names.
        self.code = code
        #: What is wrong. For ``embeddedParse`` from the YAML reader the text
        #: after :data:`EMBEDDED_PARSE_PREFIX` is the reader's own.
        self.message = message
        #: The line it concerns, or ``None`` (the section as a whole).
        self.line = line

    @property
    def is_warning(self) -> bool:
        """Whether it is a warning: only ``embeddedComments`` is."""
        return self.code == EMBEDDED_COMMENTS

    def __str__(self) -> str:
        at = "" if self.line is None else f" line {self.line}"
        return f"[{self.code}]{at}: {self.message}"


def check_embedded_yaml(
    text: str,
    content: SpecEmbeddedContent,
    *,
    resolver: SpecSchemaResolver,
    section_id: str,
    first_line: int = 1,
) -> list[SpecEmbeddedFinding]:
    """The findings of an embedded YAML *text* (the content of its fenced
    block, whose first line is line *first_line*) of a member defined by
    *content* in the section *section_id* — the DocSpecs checks, in this
    order: the parse (``embeddedParse``, and nothing else then), the comments
    (``embeddedComments``), then :func:`check_embedded_value`."""

    def doc(yaml_line: Optional[int]) -> Optional[int]:
        return None if yaml_line is None else first_line + yaml_line - 1

    parsed = parse_embedded_yaml(text)
    if not parsed.ok:
        return [
            SpecEmbeddedFinding(EMBEDDED_PARSE, message, doc(line))
            for message, line in parsed.errors
        ]
    out: list[SpecEmbeddedFinding] = []
    if parsed.comment_line is not None:
        out.append(
            SpecEmbeddedFinding(
                EMBEDDED_COMMENTS,
                "the YAML block holds comments, which a canonical write drops; "
                "a remark belongs in a notes field",
                doc(parsed.comment_line),
            )
        )
    out.extend(
        check_embedded_value(
            parsed.value,
            content,
            resolver=resolver,
            section_id=section_id,
            line_of=lambda pointer: doc(parsed.line_of(pointer)),
        )
    )
    return out


def check_embedded_value(
    value: Any,
    content: SpecEmbeddedContent,
    *,
    resolver: SpecSchemaResolver,
    section_id: str,
    line_of: Optional[Callable[[str], Optional[int]]] = None,
) -> list[SpecEmbeddedFinding]:
    """The findings of a parsed embedded *value*, in this order: the shape
    (an ``embeddedSchema`` at ``$``), the item key (``embeddedDuplicateKey``:
    an entry without the key, a key value that repeats — reported at the
    repeat), then the schema — ``embeddedSchemaNotFound`` when it or a schema
    it ``$ref``s is not found, else each unsupported keyword met
    (``embeddedSchemaUnsupported``) and each error (``embeddedSchema``,
    ``<JSON path>: <message>``). *line_of* maps a JSON Pointer to its
    line."""

    def line(pointer: str) -> Optional[int]:
        return line_of(pointer) if line_of is not None else None

    findings: list[SpecEmbeddedFinding] = []
    if content.shape == "list":
        fits = isinstance(value, list)
    elif content.shape == "map":
        fits = isinstance(value, dict)
    else:
        fits = True
    if not fits:
        findings.append(
            SpecEmbeddedFinding(
                EMBEDDED_SCHEMA,
                f"$: the value must be a {content.shape} (shape: {content.shape}), "
                f"not {_json_type_article(value)}",
                line(""),
            )
        )

    item_key = content.item_key
    if item_key is not None and isinstance(value, list):
        seen: dict[str, Optional[int]] = {}
        for i, entry in enumerate(value):
            entry_line = line(f"/{i}")
            if not (isinstance(entry, dict) and item_key in entry):
                findings.append(
                    SpecEmbeddedFinding(
                        EMBEDDED_DUPLICATE_KEY,
                        f"$[{i}]: the entry has no {item_key}",
                        entry_line,
                    )
                )
                continue
            key_value = _dart_string(entry[item_key])
            if key_value in seen:
                findings.append(
                    SpecEmbeddedFinding(
                        EMBEDDED_DUPLICATE_KEY,
                        f"{SpecEmbeddedContent.entry_address(section_id, key_value)}: "
                        f"{item_key} {key_value} repeats"
                        f"{_lines(seen[key_value], entry_line)}",
                        entry_line,
                    )
                )
            else:
                seen[key_value] = entry_line

    name = content.schema
    if name is None:
        findings.append(
            SpecEmbeddedFinding(EMBEDDED_SCHEMA_NOT_FOUND, "the member names no schema")
        )
        return findings
    root = resolver.resolve(name)
    if root is None:
        findings.append(
            SpecEmbeddedFinding(
                EMBEDDED_SCHEMA_NOT_FOUND,
                f"the schema {name} is neither a readable path nor a known $id",
            )
        )
        return findings
    checker = SpecJsonSchemaChecker(resolver)
    missing = checker.missing_reference(root, name)
    if missing is not None:
        findings.append(SpecEmbeddedFinding(EMBEDDED_SCHEMA_NOT_FOUND, missing))
        return findings
    result = checker.check(value, root, name)
    for u in result.unsupported:
        findings.append(SpecEmbeddedFinding(EMBEDDED_SCHEMA_UNSUPPORTED, u.message))
    for e in result.errors:
        findings.append(
            SpecEmbeddedFinding(EMBEDDED_SCHEMA, f"{e.path}: {e.message}", line(e.pointer))
        )
    return findings


def _lines(first: Optional[int], second: Optional[int]) -> str:
    """`` (lines A and B)`` naming the lines of a repeated key, ``?`` for one
    not known; empty when neither is."""
    if first is None and second is None:
        return ""
    a = "?" if first is None else str(first)
    b = "?" if second is None else str(second)
    return f" (lines {a} and {b})"


def _dart_double(n: float) -> str:
    if math.isnan(n):
        return "NaN"
    if math.isinf(n):
        return "Infinity" if n > 0 else "-Infinity"
    if n.is_integer() and abs(n) < 1e21:
        return f"{int(n)}.0"
    return repr(n)


def _dart_string(v: Any) -> str:
    """A value as Dart's string interpolation prints it."""
    if v is None:
        return "null"
    if isinstance(v, str):
        return v
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, float):
        return _dart_double(v)
    if isinstance(v, int):
        return str(v)
    if isinstance(v, list):
        return "[" + ", ".join(_dart_string(x) for x in v) + "]"
    if isinstance(v, dict):
        return "{" + ", ".join(f"{k}: {_dart_string(x)}" for k, x in v.items()) + "}"
    return str(v)


def _json_type_article(value: Any) -> str:
    if value is None:
        return "null"
    if isinstance(value, list):
        return "a list"
    if isinstance(value, dict):
        return "a map"
    if isinstance(value, str):
        return "a string"
    if isinstance(value, bool):
        return "a boolean"
    if is_json_number(value):
        return "a number"
    return "a value"
