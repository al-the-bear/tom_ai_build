"""Embedded sections (SOM §11.3 rule 7, SOM §12.3 rule 8; DocSpecs
specification, *Embedded YAML*): a member annotated ``@ContentType('Embedded',
…)`` — or a DocSpecs section type with ``format: yaml`` and a ``content:``
block — holds a YAML value checked against a JSON Schema; the release
document's dependency changes (``DEPCH``, a list of todos keyed by ``id``) are
one. A port of ``tom_som_dart_runtime/lib/src/spec_embedded.dart`` (by way of
the TypeScript runtime's ``spec_embedded.ts``); the conformance corpus
``embedded_cases.json`` holds the runtimes to the same bytes.

- **Stored as text.** A :class:`~tom_som_runtime.spec_document.SpecDocument`
  keeps the value as its YAML text in the content store, so ``content(path)``
  answers the text and every text-level tool (review marks, diffs) keeps
  working; :func:`embedded` answers the parsed value.
- **Written canonically.** :func:`set_embedded` writes a value as canonical
  YAML (:func:`write_embedded_yaml`): the keys of a mapping in the order its
  schema declares them, two-space indent, block style only, strings quoted
  only where YAML needs it — so rewriting an unchanged value changes no byte.
  It refuses a value its schema does not accept and a stored block it cannot
  read. :class:`SpecEmbeddedBinding` puts every write of an embedded member
  through the same writing.
- **Checked** as DocSpecs checks it (:func:`check_embedded_yaml`).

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
    SpecSchemaView,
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
    def of_field(field: Any) -> Optional["SpecEmbeddedContent"]:
        """The definition of a model member annotated
        ``@ContentType('Embedded', …)``; ``None`` for any other member."""
        if field is None:
            return None
        annotation = field.annotation("ContentType")
        type_ = field.content_type
        if type_ is None and annotation is not None:
            type_ = annotation.argument("type")
        if type_ != "Embedded":
            return None

        def arg(name: str) -> Optional[str]:
            v = annotation.argument(name) if annotation is not None else None
            return v if isinstance(v, str) and v != "" else None

        return SpecEmbeddedContent(
            media_type=arg("mediaType"),
            schema=arg("schema"),
            shape=arg("shape") or "value",
            item_key=arg("itemKey"),
        )

    @staticmethod
    def of_meta(meta: Any) -> Optional["SpecEmbeddedContent"]:
        """The definition carried by a metadata node's content type; ``None``
        unless it is embedded."""
        if meta is None or not meta.is_embedded:
            return None
        return SpecEmbeddedContent(
            media_type=meta.media_type,
            schema=meta.schema,
            shape=meta.shape or "value",
            item_key=meta.item_key,
        )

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


def spec_embedded_content_at(model: Any, path: str) -> Optional[SpecEmbeddedContent]:
    """The definition of the embedded member at *path* of a document of
    *model*; ``None`` when *path* is no embedded content leaf."""
    from .spec_reflection import SpecNodeKind, SpecReflection

    res = SpecReflection(model).resolve(path)
    if res is None or res.kind != SpecNodeKind.CONTENT:
        return None
    return SpecEmbeddedContent.of_field(res.field)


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


_FENCE_AT_COLUMN_0 = re.compile(r"^(```|~~~)", re.M)
_LEADING_TICKS = re.compile(r"^`+")


def is_embedded_rendition_text(text: str) -> bool:
    """Whether a stored embedded value is rendition text rather than YAML: it
    holds a line opening a fence at column 0 (```` ``` ```` or ``~~~``),
    which no YAML text of a value holds. Such text comes from a Markdown
    section whose content was not one fenced ``yaml`` block; it is kept as
    written."""
    return _FENCE_AT_COLUMN_0.search(text) is not None


def embedded_yaml_fence(text: str) -> str:
    """The fenced block the Markdown rendition writes for the stored YAML
    *text*: a ``yaml`` fence of backticks one longer than the longest run of
    backticks starting any line of *text* (at least three), so no line of the
    value can close it. Rendition text (:func:`is_embedded_rendition_text`)
    is written as it is."""
    if is_embedded_rendition_text(text):
        return text
    longest = 0
    for line in text.split("\n"):
        m = _LEADING_TICKS.match(line.lstrip())
        if m is not None and len(m.group(0)) > longest:
            longest = len(m.group(0))
    fence = "`" * (3 if longest + 1 < 3 else longest + 1)
    return f"{fence}yaml\n{text}\n{fence}"


def embedded_text_of_rendition(value: str) -> str:
    """The stored text of a Markdown section's body *value* for an embedded
    member: the inner text of its one fenced ``yaml`` block, else *value* as
    written (reported by the validators as ``embeddedMissing``)."""
    block = find_embedded_yaml_block(value.split("\n"))
    return block.content if block.problem is None else value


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


def to_embedded_json(value: Any) -> Any:
    """*value* in the data model, checked: ``None``, a ``bool``, a ``str``, a
    finite ``int`` or ``float``, a ``list`` of such values, or a ``dict`` with
    string keys (a new ``dict`` in the given key order). Raises
    :class:`TypeError` for anything else."""
    if value is None or isinstance(value, (bool, str)):
        return value
    if isinstance(value, int):
        return value
    if isinstance(value, float):
        if not math.isfinite(value):
            raise TypeError(f"{_dart_string(value)}: not a finite number")
        return value
    if isinstance(value, (list, tuple)):
        return [to_embedded_json(v) for v in value]
    if isinstance(value, dict):
        out: dict[str, Any] = {}
        for k, v in value.items():
            if not isinstance(k, str):
                raise TypeError(f"{_dart_string(k)}: a map key is not a string")
            out[k] = to_embedded_json(v)
        return out
    raise TypeError(
        f"{value!s}: not a JSON value (list, map, string, number, boolean or null)"
    )


def check_embedded_stored(
    text: str,
    content: SpecEmbeddedContent,
    *,
    resolver: SpecSchemaResolver,
    section_id: str,
) -> list[SpecEmbeddedFinding]:
    """The findings of a stored embedded value *text* of the member *content*
    in section *section_id* (the instance tier, SOM §9 phase 11):
    ``embeddedMissing`` for an empty value, and for rendition text
    (:func:`is_embedded_rendition_text`) whose content is not one fenced
    ``yaml`` block (else its block is checked, lines counted in *text*);
    otherwise :func:`check_embedded_yaml`, lines counted in the YAML text."""
    if text.strip() == "":
        return [SpecEmbeddedFinding(EMBEDDED_MISSING, "the member holds no value")]
    if is_embedded_rendition_text(text):
        block = find_embedded_yaml_block(text.split("\n"))
        if block.problem is not None:
            return [SpecEmbeddedFinding(EMBEDDED_MISSING, block.problem)]
        return check_embedded_yaml(
            block.content,
            content,
            resolver=resolver,
            section_id=section_id,
            first_line=block.content_line,
        )
    return check_embedded_yaml(text, content, resolver=resolver, section_id=section_id)


# ---------------------------------------------------------------------------
# Canonical writing
# ---------------------------------------------------------------------------


def embedded_schema_view(
    content: Optional[SpecEmbeddedContent], resolver: SpecSchemaResolver
) -> Optional[SpecSchemaView]:
    """The view of *content*'s schema the canonical writing orders keys by;
    ``None`` when the content names no schema or it is not found (keys then
    keep their given order)."""
    name = content.schema if content is not None else None
    if name is None:
        return None
    found = resolver.resolve(name)
    return None if found is None else SpecSchemaView.of(resolver, found, name)


def write_embedded_yaml(value: Any, schema: Optional[SpecSchemaView] = None) -> str:
    """*value* (the data model) as canonical YAML text, without a final line
    break (SOM §11.3 rule 7):

    - the keys of a mapping in the order *schema* declares its ``properties``
      (:attr:`SpecSchemaView.property_order`; a ``$ref``'d schema's first),
      then the keys it does not name in their given order;
    - block style, two-space indent; an empty list ``[]``, an empty mapping
      ``{}`` — the only flow style written;
    - ``null``, ``true`` / ``false``, an integer in decimal, a float as the
      review pass prints it (``review_scalar``);
    - a string plain when ``is_plain_yaml_scalar`` allows it and the YAML 1.2
      core schema reads it as a string; a string with line breaks as a ``|-``
      block when :func:`is_embedded_block_string` allows it (verified by
      reading it back); every other string double-quoted
      (:func:`embedded_double_quoted`). A mapping key is written the same
      way, never as a block."""
    lines = embedded_yaml_lines(value, schema)
    if isinstance(value, (list, dict)):
        return "\n".join(lines)
    return "\n".join([lines[0]] + [_indent(l) for l in lines[1:]])


def embedded_yaml_lines(value: Any, schema: Optional[SpecSchemaView] = None) -> list[str]:
    """The canonical lines of *value* as a mapping value or list item lays
    them out: the first line follows ``key: `` or ``- ``; every further line
    is indented by two by the caller (a block scalar's text lines come
    unindented). A non-empty list or mapping starts on its own line under its
    key."""
    if isinstance(value, list):
        if not value:
            return ["[]"]
        items = schema.items if schema is not None else None
        out: list[str] = []
        for item in value:
            lines = embedded_yaml_lines(item, items)
            out.append(f"- {lines[0]}")
            out.extend(_indent(l) for l in lines[1:])
        return out
    if isinstance(value, dict):
        if not value:
            return ["{}"]
        order = schema.property_order if schema is not None else []
        keys = [k for k in order if k in value] + [k for k in value if k not in order]
        out = []
        for key in keys:
            child = value[key]
            lines = embedded_yaml_lines(
                child, schema.child(key) if schema is not None else None
            )
            rendered = _key_text(key)
            non_empty = isinstance(child, (list, dict)) and len(child) > 0
            if non_empty:
                out.append(f"{rendered}:")
                out.extend(_indent(l) for l in lines)
            else:
                out.append(f"{rendered}: {lines[0]}")
                out.extend(_indent(l) for l in lines[1:])
        return out
    return _scalar_lines(value)


def _indent(line: str) -> str:
    return "" if line == "" else f"  {line}"


def _key_text(key: str) -> str:
    return key if _is_plain_string(key) else embedded_double_quoted(key)


def _scalar_lines(value: Any) -> list[str]:
    from .spec_document_yaml import review_scalar

    if value is None:
        return ["null"]
    if isinstance(value, bool) or is_json_number(value):
        return [review_scalar(value)]
    if isinstance(value, str):
        if _is_plain_string(value):
            return [value]
        if is_embedded_block_string(value):
            lines = value.split("\n")
            if _block_reads_back(lines, value):
                return ["|-"] + lines
        return [embedded_double_quoted(value)]
    raise TypeError(f"{value!s}: not a JSON value")


_W_CORE_NULL = re.compile(r"^(~|null|Null|NULL)\Z")
_W_CORE_BOOL = re.compile(r"^(true|True|TRUE|false|False|FALSE)\Z")
_W_CORE_INT = re.compile(r"^([-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)\Z")
_W_CORE_FLOAT = re.compile(
    r"^([-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?"
    r"|[-+]?\.(inf|Inf|INF)|\.(nan|NaN|NAN))\Z"
)


def _is_plain_string(s: str) -> bool:
    """Whether *s* is written plain: ``is_plain_yaml_scalar`` allows it and
    the YAML 1.2 core schema reads it as a string (not ``true``, ``42``,
    ``null``, …)."""
    from .spec_document_yaml import is_plain_yaml_scalar

    return (
        is_plain_yaml_scalar(s)
        and _W_CORE_NULL.match(s) is None
        and _W_CORE_BOOL.match(s) is None
        and _W_CORE_INT.match(s) is None
        and _W_CORE_FLOAT.match(s) is None
    )


def _is_control(c: int) -> bool:
    return c < 0x20 or 0x7F <= c <= 0x9F or c in (0xFEFF, 0x2028, 0x2029)


def is_embedded_block_string(s: str) -> bool:
    """Whether the string *s* may be written as a ``|-`` block: it holds a
    line break and does not end with one; it holds no control character but
    the line break and tab; its first non-empty line does not start with a
    space; and no line is made of spaces and tabs alone."""
    if "\n" not in s or s.endswith("\n"):
        return False
    for ch in s:
        c = ord(ch)
        if c in (0x0A, 0x09):
            continue
        if _is_control(c):
            return False
    lines = s.split("\n")
    for line in lines:
        if line != "" and _js_trim(line) == "":
            return False
    first = next((l for l in lines if l != ""), "")
    return not first.startswith(" ")


def _js_trim(s: str) -> str:
    """*s* trimmed as JavaScript's ``String.prototype.trim`` trims it."""
    return s.strip(" \t\n\r\v\f        "
                   "         　﻿")


def _block_reads_back(lines: list[str], value: str) -> bool:
    text = "_v: |-\n" + "\n".join(_indent(l) for l in lines) + "\n"
    parsed = parse_embedded_yaml(text)
    return (
        parsed.ok
        and isinstance(parsed.value, dict)
        and isinstance(parsed.value.get("_v"), str)
        and parsed.value["_v"] == value
    )


def _hex(c: int) -> str:
    return f"\\u{c:04x}"


_ESCAPES = {0x22: '\\"', 0x5C: "\\\\", 0x0A: "\\n", 0x09: "\\t", 0x0D: "\\r",
            0x08: "\\b", 0x0C: "\\f"}


def embedded_double_quoted(s: str) -> str:
    """*s* as a double-quoted YAML scalar: ``"`` and ``\\`` escaped with a
    backslash; line feed, tab, carriage return, backspace and form feed as
    ``\\n``, ``\\t``, ``\\r``, ``\\b``, ``\\f``; every other control
    character, U+FEFF, U+2028, U+2029 and an unpaired surrogate as ``\\u``
    and four lower-case hex digits; everything else as it is."""
    b = ['"']
    for ch in s:
        c = ord(ch)
        if 0xD800 <= c <= 0xDFFF:
            b.append(_hex(c))
            continue
        esc = _ESCAPES.get(c)
        if esc is not None:
            b.append(esc)
        elif _is_control(c):
            b.append(_hex(c))
        else:
            b.append(ch)
    b.append('"')
    return "".join(b)


# ---------------------------------------------------------------------------
# The API on SpecDocument
# ---------------------------------------------------------------------------


class SpecEmbeddedException(Exception):
    """An embedded value that was not read or not written; nothing was
    changed."""

    def __init__(
        self,
        code: str,
        path: str,
        message: str,
        findings: Optional[list[SpecEmbeddedFinding]] = None,
    ) -> None:
        super().__init__(message)
        #: Why: ``embeddedParse`` (the stored text does not read),
        #: ``embeddedMissing`` (rendition text), ``embeddedSchema``,
        #: ``embeddedDuplicateKey`` or ``embeddedSchemaNotFound`` (the value
        #: was not written).
        self.code = code
        #: The document path.
        self.path = path
        #: What is wrong.
        self.message = message
        #: The findings behind it, in order.
        self.findings = list(findings or [])

    def __str__(self) -> str:
        return f"SpecEmbeddedException({self.code}) {self.path}: {self.message}"


def _parse_findings(parsed: SpecEmbeddedParse) -> list[SpecEmbeddedFinding]:
    return [SpecEmbeddedFinding(EMBEDDED_PARSE, m, l) for m, l in parsed.errors]


def spec_embedded_section_id(model: Any, doc: Any, path: str) -> str:
    """The section id an embedded value at *path* reports its entries under
    (``DEPCH`` in ``DEPCH#DEP-3``): the stored id of the item it belongs to,
    else the owner's section id, else the owner's path segment."""
    from .spec_reflection import SpecReflection

    slash = path.rfind("/")
    if slash <= 0:
        return path
    owner = path[:slash]
    stored = doc.item_section_id(owner)
    if stored is not None:
        return stored
    res = SpecReflection(model).resolve(owner)
    if res is not None:
        if res.field is not None and res.field.section_id is not None:
            return res.field.section_id
        if res.target_class is not None and res.target_class.section_id is not None:
            return res.target_class.section_id
        if res.field is None and res.root.section_id is not None:
            return res.root.section_id
    return owner[owner.rfind("/") + 1:]


def embedded(doc: Any, path: str) -> Any:
    """The parsed value at *path* (lists, dicts, strings, numbers, booleans,
    ``None``); ``None`` when the path holds nothing. Raises a
    :class:`SpecEmbeddedException` — ``embeddedParse``, or
    ``embeddedMissing`` for rendition text — when the stored text does not
    read."""
    text = doc.content(path)
    if text is None or text == "":
        return None
    if is_embedded_rendition_text(text):
        raise SpecEmbeddedException(
            EMBEDDED_MISSING,
            path,
            "the stored text is not YAML but a section body that is not one "
            "fenced yaml block",
        )
    parsed = parse_embedded_yaml(text)
    if not parsed.ok:
        raise SpecEmbeddedException(
            EMBEDDED_PARSE, path, parsed.errors[0][0], _parse_findings(parsed)
        )
    return parsed.value


def set_embedded(
    doc: Any,
    path: str,
    value: Any,
    *,
    model: Any,
    schemas: Optional[SpecSchemaResolver] = None,
) -> None:
    """Writes *value* (the data model, :func:`to_embedded_json`) at the
    embedded member *path* of a document of *model* as canonical YAML
    (:func:`write_embedded_yaml`, keys in its schema's order). Every runtime
    writer of an embedded value goes through here.

    Refused with a :class:`SpecEmbeddedException`, nothing written:
    ``embeddedParse`` when the text stored there does not read (it is never
    rewritten unread); ``embeddedSchema``, ``embeddedDuplicateKey`` or
    ``embeddedSchemaNotFound`` when *value* does not pass
    :func:`check_embedded_value` (an unsupported keyword alone does not refuse
    it). Raises :class:`ValueError` when *path* is no embedded member and
    :class:`TypeError` when *value* is no JSON value. *schemas* finds the
    schema (default: the bundled copies)."""
    definition = spec_embedded_content_at(model, path)
    if definition is None:
        raise ValueError(f"{path}: is no embedded member")
    existing = doc.content(path)
    if existing is not None and existing != "":
        parsed = None if is_embedded_rendition_text(existing) else parse_embedded_yaml(existing)
        if parsed is None or not parsed.ok:
            raise SpecEmbeddedException(
                EMBEDDED_PARSE,
                path,
                "the stored block does not parse; it is not overwritten",
                [] if parsed is None else _parse_findings(parsed),
            )
    json_value = to_embedded_json(value)
    resolver = schemas if schemas is not None else SpecSchemaResolver()
    refusing = [
        f
        for f in check_embedded_value(
            json_value,
            definition,
            resolver=resolver,
            section_id=spec_embedded_section_id(model, doc, path),
        )
        if f.code != EMBEDDED_SCHEMA_UNSUPPORTED
    ]
    if refusing:
        raise SpecEmbeddedException(refusing[0].code, path, refusing[0].message, refusing)
    doc.set_content(
        path, write_embedded_yaml(json_value, embedded_schema_view(definition, resolver))
    )


def embedded_entry(doc: Any, path: str, key: str, *, model: Any) -> Any:
    """The entry of the list at the embedded member *path* whose item key
    value is *key* (the ``DEPCH#DEP-3`` address); ``None`` when none has it.
    Raises :class:`ValueError` when the member has no item key, and what
    :func:`embedded` raises."""
    definition = spec_embedded_content_at(model, path)
    item_key = definition.item_key if definition is not None else None
    if item_key is None:
        raise ValueError(f"{path}: is no embedded list with a key")
    value = embedded(doc, path)
    if not isinstance(value, list):
        return None
    for entry in value:
        if (
            isinstance(entry, dict)
            and item_key in entry
            and _dart_string(entry[item_key]) == key
        ):
            return entry
    return None


# ---------------------------------------------------------------------------
# Every writer through the canonical writing
# ---------------------------------------------------------------------------


class SpecEmbeddedBinding:
    """The embedded members of a document's model, bound to the document
    (``SpecDocument.embedded_binding``) so that every write of one goes
    through the canonical writing: ``doc.embedded_binding =
    SpecEmbeddedBinding(model)``."""

    def __init__(
        self, model: Any, *, schemas: Optional[SpecSchemaResolver] = None
    ) -> None:
        self.model = model
        self.tree: Any = None
        self.schemas = schemas if schemas is not None else SpecSchemaResolver()
        self._defs: dict[str, Optional[SpecEmbeddedContent]] = {}

    @staticmethod
    def of_tree(
        tree: Any, *, schemas: Optional[SpecSchemaResolver] = None
    ) -> "SpecEmbeddedBinding":
        """Binds the embedded members of the root *tree* describes — what a
        typed facade holds. ``SpecDocument.from_yaml`` binds a document this
        way when its tree has an embedded member."""
        b = SpecEmbeddedBinding.__new__(SpecEmbeddedBinding)
        b.model = None
        b.tree = tree
        b.schemas = schemas if schemas is not None else SpecSchemaResolver()
        b._defs = {}
        return b

    @staticmethod
    def tree_has_embedded(tree: Any) -> bool:
        """Whether *tree* holds an embedded member anywhere."""

        def walk(n: Any) -> bool:
            if n.content_type is not None and n.content_type.is_embedded:
                return True
            for c in n.children:
                if not c.recursive and walk(c):
                    return True
            e = n.element_node
            return e is not None and walk(e)

        return walk(tree.root)

    def content_at(self, path: str) -> Optional[SpecEmbeddedContent]:
        """The definition of the embedded member at *path*; ``None`` for any
        other path."""
        if path in self._defs:
            return self._defs[path]
        if self.model is not None:
            definition = spec_embedded_content_at(self.model, path)
        else:
            from .spec_meta import SomMetaKind

            node = self.tree.by_path(path)
            definition = (
                None
                if node is None or node.kind != SomMetaKind.CONTENT
                else SpecEmbeddedContent.of_meta(node.content_type)
            )
        self._defs[path] = definition
        return definition

    def section_id_at(self, doc: Any, path: str) -> str:
        """The section id the entries of the member at *path* are addressed
        under (:func:`spec_embedded_section_id`)."""
        if self.model is not None:
            return spec_embedded_section_id(self.model, doc, path)
        slash = path.rfind("/")
        if slash <= 0:
            return path
        owner = path[:slash]
        node = self.tree.by_path(owner)
        stored = doc.item_section_id(owner)
        if stored is not None:
            return stored
        if node is not None and node.section_id is not None:
            return node.section_id
        if node is not None and node.class_section_id is not None:
            return node.class_section_id
        return owner[owner.rfind("/") + 1:]

    def canonical(self, doc: Any, path: str, text: str) -> str:
        """The canonical text of *text* written at the embedded member *path*
        of *doc*, checked as :func:`set_embedded` checks a value. Raises a
        :class:`SpecEmbeddedException`: ``embeddedParse`` when *text* is not
        YAML (rendition text, a parse error) or a review mark in it stands
        outside a text value (:func:`embedded_canonical_text`);
        ``embeddedSchema``, ``embeddedDuplicateKey`` or
        ``embeddedSchemaNotFound`` when the value does not pass."""
        definition = self.content_at(path)
        if definition is None:
            return text
        parsed = _read_or_raise(path, text)
        refusing = [
            f
            for f in check_embedded_value(
                parsed.value,
                definition,
                resolver=self.schemas,
                section_id=self.section_id_at(doc, path),
                line_of=parsed.line_of,
            )
            if f.code != EMBEDDED_SCHEMA_UNSUPPORTED
        ]
        if refusing:
            raise SpecEmbeddedException(
                refusing[0].code, path, refusing[0].message, refusing
            )
        out = write_embedded_yaml(parsed.value, embedded_schema_view(definition, self.schemas))
        if not _same_marks(text, out):
            raise SpecEmbeddedException(
                EMBEDDED_PARSE,
                path,
                "a review mark stands outside a text value of the YAML; the value "
                "cannot be written canonically",
            )
        return out


def _read_or_raise(path: str, text: str) -> SpecEmbeddedParse:
    if is_embedded_rendition_text(text):
        raise SpecEmbeddedException(
            EMBEDDED_PARSE, path, "the value is a section body, not YAML"
        )
    parsed = parse_embedded_yaml(text)
    if not parsed.ok:
        raise SpecEmbeddedException(
            EMBEDDED_PARSE, path, parsed.errors[0][0], _parse_findings(parsed)
        )
    return parsed


def _same_marks(a: str, b: str) -> bool:
    """Whether *a* and *b* hold the same review marks, markup for markup."""
    if "{" not in a and "{" not in b:
        return True
    from .spec_review_annotations import review_marks

    ma = [m.markup for m in review_marks(a)]
    mb = [m.markup for m in review_marks(b)]
    return ma == mb


def embedded_canonical_text(
    model: Any, path: str, text: str, *, schemas: Optional[SpecSchemaResolver] = None
) -> Optional[str]:
    """The canonical text of *text* at *path* of a document of *model*, for
    the writers that carry a value over as it is (a rename of an id, a merge
    of review copies, a strip of the notation): the canonical writing
    (:func:`write_embedded_yaml`, keys in the schema's order) when *path* is
    an embedded member, *text* reads as YAML and every review mark in it stays
    as written; ``None`` otherwise — the text is then kept as written and the
    validators report it. The schema is not checked here."""
    definition = spec_embedded_content_at(model, path)
    if definition is None or text == "" or is_embedded_rendition_text(text):
        return None
    parsed = parse_embedded_yaml(text)
    if not parsed.ok:
        return None
    out = write_embedded_yaml(
        parsed.value,
        embedded_schema_view(
            definition, schemas if schemas is not None else SpecSchemaResolver()
        ),
    )
    return out if _same_marks(text, out) else None


def compose_embedded_yaml(text: str) -> Optional[Node]:
    """The node tree of the whole YAML *text*, read as an embedded value is
    read (YAML 1.2 core schema, an alias the node it names); raises
    :class:`yaml.YAMLError` when it does not read. The YAML codec reads a
    document with an embedded member this way, beside its own reading."""
    return yaml.compose(text, Loader=_ComposeLoader)


def embedded_yaml_node_child(node: Optional[Node], key: str) -> Optional[Node]:
    """The value node under *key* of the mapping node *node*; ``None`` when
    *node* is no mapping or holds no such key."""
    if not isinstance(node, MappingNode):
        return None
    for k, v in node.value:
        if isinstance(k, ScalarNode):
            kv = _scalar_value(k)
            text = ("true" if kv else "false") if isinstance(kv, bool) else str(kv)
            if text == key:
                return v
    return None


def embedded_yaml_node_key(node: Node) -> Optional[str]:
    """The string of a mapping key node, as :func:`str` prints its value;
    ``None`` for a key that is not a scalar."""
    if not isinstance(node, ScalarNode):
        return None
    kv = _scalar_value(node)
    if isinstance(kv, bool):
        return "true" if kv else "false"
    return "null" if kv is None else str(kv)


def embedded_value_of_yaml_node(node: Node) -> Any:
    """The data-model value of a node of the full YAML reader (an alias is
    its anchored node). Raises :class:`TypeError` for a map key that is not a
    string, as :func:`to_embedded_json` does."""
    if isinstance(node, MappingNode):
        out: dict[str, Any] = {}
        for k, v in node.value:
            key = _scalar_value(k) if isinstance(k, ScalarNode) else None
            if not isinstance(key, str):
                raise TypeError("a map key is not a string")
            out[key] = embedded_value_of_yaml_node(v)
        return out
    if isinstance(node, SequenceNode):
        return [embedded_value_of_yaml_node(i) for i in node.value]
    return _scalar_value(node)
