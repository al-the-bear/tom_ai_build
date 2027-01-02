"""Generic YAML codec for the native ``*.tomspecs.yaml`` document format —
**hierarchical format v2** (SOM §12); a faithful port of
`tom_som_dart_runtime/lib/src/spec_document_yaml.dart`.

One nested YAML tree whose indentation mirrors the document structure: every
model node becomes a mapping key (``<section-id> <member-name>``, SOM §12.2),
sections nest their children, list items appear under their container keyed by
their stored section id (or an anonymous positional ``<member>-<n>`` key), a
node's own body text uses the literal key ``content``, a node's **stored
headline** (YRD3) uses the literal key ``headline``, a node's **stored
codeSpec** (codespecs_mapping.md §9.2) uses the literal key ``codeSpec``, a
node's **stored units** (SOM §11.2, the comma-joined generation-unit ids) uses
the literal key ``units`` right after ``codeSpec``, and form fields use
their bare field names. A ``@Form`` node's mapping carries its own preamble
text — the free text before the first field (SOM §11.4 rule 7) — under the
same literal ``content`` key, so a form section stores its body exactly as
every other section does. A scalar-valued node (content/scalar/enum leaf or
scalar list item) that carries a stored headline, codeSpec and/or units is
emitted as a ``{headline: …, codeSpec: …, units: …, content: …}`` mapping instead of a direct scalar. The former
flat two-level path-map format
(``document: {content: {"A/b": …}}``) is **retired**; readers reject
``version: 1`` files with a clear error (no compatibility path).

Text values are written as literal block scalars (``|2-``), with the SOM §12.4
escaping rules: the emitter is **self-verifying** (it re-parses each scalar it
produces and falls back to a double-quoted JSON-escaped flow scalar when the
parse differs). Text is written as stored: runs of empty lines are kept, so
a value round-trips exactly. Non-text values
(``int``/``double``/``bool``, enum member names) are plain scalars when
:func:`is_plain_yaml_scalar` allows it (SOM §12.5) — an explicit rule, not a
re-parse with PyYAML, so every runtime makes the same decision.

Both :func:`encode` and :func:`decode` walk the :class:`SomMetaTree` of the
document root: the file carries **no paths** — the runtime reconstructs them
by matching keys against the metadata tree, and a key that matches nothing at
its position is a structured load error (:class:`SpecYamlFormatException`; no
silent skips). Symmetrically, :func:`encode` raises when the document holds
values the tree cannot place (nothing is silently dropped).

The optional ``review:`` pass is carried by the runtime uninterpreted, read and written back (:func:`decode`
returns it as a raw map for the editor to interpret). Its scalars are typed by
the YAML 1.2 core schema rather than PyYAML's 1.1 resolver (SOM §12.5, review
scalars): see :func:`_core_loader` and :func:`review_scalar`.
"""

from __future__ import annotations

import json
import math
import re
from typing import Any, Optional

from .spec_document import SpecDocument, _rekey_path
from .spec_meta import SomFormMeta, SomMetaKind, SomMetaNode, SomMetaTree
from .spec_paths import spec_path_join

try:  # PyYAML is the decode/self-verify parser, as `package:yaml` is in Dart.
    import yaml as _yaml
except ImportError:  # pragma: no cover - surfaced clearly at call sites.
    _yaml = None  # type: ignore[assignment]


def _require_yaml() -> Any:
    if _yaml is None:  # pragma: no cover
        raise RuntimeError(
            "PyYAML is required for *.tomspecs.yaml decoding/self-verification; "
            "install it with `pip install pyyaml`."
        )
    return _yaml


# --- YAML 1.2 core-schema reader for the review pass (SOM §12.5) ---------

_INT64_MIN = -(2**63)
_INT64_MAX = 2**63 - 1

_CORE_NULL = r"^(?:~|null|Null|NULL|)$"
_CORE_BOOL = r"^(?:true|True|TRUE|false|False|FALSE)$"
_CORE_INT = r"^(?:[-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$"
_CORE_FLOAT = (
    r"^(?:[-+]?(?:\.[0-9]+|[0-9]+(?:\.[0-9]*)?)(?:[eE][-+]?[0-9]+)?"
    r"|[-+]?\.(?:inf|Inf|INF)|\.(?:nan|NaN|NAN))$"
)

_core_loader_class: Any = None


def _core_loader() -> Any:
    """A PyYAML ``SafeLoader`` whose implicit resolvers are the YAML 1.2 core
    schema instead of PyYAML's 1.1 ones (SOM §12.5); :func:`decode` reads the
    whole file with it, the ``document:`` pass and the ``review:`` pass alike.

    Only *plain* scalars are resolved — quoted and block scalars stay strings:
    null ``~``/``null``/``Null``/``NULL`` (and an empty value); bool
    ``true|True|TRUE|false|False|FALSE``; int ``[-+]?[0-9]+``, ``0o[0-7]+``,
    ``0x[0-9a-fA-F]+``; float ``[-+]?(.[0-9]+|[0-9]+(.[0-9]*)?)([eE][-+]?[0-9]+)?``,
    ``[-+]?.inf`` and ``.nan`` (any of the three cases). Everything else —
    including the 1.1-only ``yes``/``on``/sexagesimal forms — is a string. An
    integer outside the signed 64-bit range becomes a ``float``, as it does in
    every port, so Python's arbitrary-precision ``int`` does not leak through.
    Built on first use, as PyYAML is imported lazily."""
    global _core_loader_class
    if _core_loader_class is not None:
        return _core_loader_class
    y = _require_yaml()

    class _CoreLoader(y.SafeLoader):
        yaml_implicit_resolvers: dict = {}

    def _int(loader: Any, node: Any) -> Any:
        text = loader.construct_scalar(node)
        if text.startswith("0o"):
            value = int(text[2:], 8)
        elif text.startswith("0x"):
            value = int(text[2:], 16)
        else:
            value = int(text, 10)
        if _INT64_MIN <= value <= _INT64_MAX:
            return value
        # Out of 64-bit range: a float (parsing the decimal text rounds once).
        return float(value) if text[:2] in ("0o", "0x") else float(text)

    def _float(loader: Any, node: Any) -> float:
        text = loader.construct_scalar(node)
        lower = text.lower()
        if lower == ".nan":
            return math.nan
        if lower.endswith(".inf"):
            return -math.inf if text.startswith("-") else math.inf
        return float(text)

    def _bool(loader: Any, node: Any) -> bool:
        return loader.construct_scalar(node).lower() == "true"

    _CoreLoader.add_implicit_resolver(
        "tag:yaml.org,2002:null", re.compile(_CORE_NULL), ["~", "n", "N", ""]
    )
    _CoreLoader.add_implicit_resolver(
        "tag:yaml.org,2002:bool", re.compile(_CORE_BOOL), list("tTfF")
    )
    _CoreLoader.add_implicit_resolver(
        "tag:yaml.org,2002:int", re.compile(_CORE_INT), list("-+0123456789")
    )
    _CoreLoader.add_implicit_resolver(
        "tag:yaml.org,2002:float", re.compile(_CORE_FLOAT), list("-+0123456789.")
    )
    _CoreLoader.add_constructor("tag:yaml.org,2002:int", _int)
    _CoreLoader.add_constructor("tag:yaml.org,2002:float", _float)
    _CoreLoader.add_constructor("tag:yaml.org,2002:bool", _bool)
    _core_loader_class = _CoreLoader
    return _CoreLoader


#: The on-disk format version (independent of the model-version stamp).
#: Version 2 is the hierarchical tree format; version-1 flat files are
#: rejected on read.
FORMAT_VERSION = 2


class SpecYamlFormatException(Exception):
    """A structural error in a ``*.tomspecs.yaml`` file: wrong/unsupported
    format version, a key that does not match the metadata tree at its
    position, a malformed value shape, or (on encode) document values the tree
    cannot place."""

    def __init__(self, message: str) -> None:
        super().__init__(message)
        #: What went wrong, naming the offending path/key where applicable.
        self.message = message

    def __str__(self) -> str:
        return f"SpecYamlFormatException: {self.message}"


class SpecYamlSyntaxError(SpecYamlFormatException):
    """Text the YAML reader cannot read, naming its 1-based :attr:`line`
    (``line <n> cannot be read: <why>: <text>``). A line of a mapping without
    a key, or text left after the top-level node (a dedent back past it), is
    refused so, never skipped: skipping it would read a shorter document than
    the file holds, and a save would drop the rest (tom_specs yamlstrict1)."""

    def __init__(self, line: Optional[int], why: str, text: str) -> None:
        shown = text if len(text) <= 80 else text[:79] + "\u2026"
        super().__init__(
            f"line {line} cannot be read: {why}: {shown}"
            if line is not None
            else f"the text cannot be read: {why}"
        )
        #: The 1-based line the reader cannot read (``None`` when the YAML
        #: error names none).
        self.line = line
        #: Why, as the YAML reader says it.
        self.why = why


def read_yaml_text(yaml_text: str) -> Any:
    """Reads *yaml_text* as the document decoder does (PyYAML, the YAML 1.2
    core schema of :func:`_core_loader`): an empty (or blank) text is ``{}``;
    text PyYAML refuses raises :class:`SpecYamlSyntaxError` naming the line
    (its ``context_mark`` when set — the line it started to read, e.g. the
    line without a key —, else its ``problem_mark``)."""
    if yaml_text.strip() == "":
        return {}
    y = _require_yaml()
    try:
        return y.load(yaml_text, Loader=_core_loader())
    except y.MarkedYAMLError as e:
        mark = e.context_mark if e.context_mark is not None else e.problem_mark
        line = None if mark is None else mark.line + 1
        why = " ".join(p for p in (e.context, e.problem) if p) or str(e)
        lines = yaml_text.split("\n")
        text = lines[line - 1] if line is not None and line <= len(lines) else ""
        raise SpecYamlSyntaxError(line, why, text) from e
    except y.YAMLError as e:
        raise SpecYamlSyntaxError(None, str(e), "") from e


class SpecYamlContents:
    """The decoded passes of a ``*.tomspecs.yaml`` file: the ``document:``
    pass as a populated :class:`SpecDocument`, the ``review:`` pass as a raw
    map (the runtime carries it uninterpreted and writes it back), and the optional authoring
    model-version stamp."""

    def __init__(
        self,
        document: SpecDocument,
        review: Optional[dict] = None,
        model_version: Optional[str] = None,
    ) -> None:
        """*review* is ``None`` when the file has no ``review:`` key and a
        dict — possibly empty — when it has one, so passing it straight back
        to :func:`encode` reproduces the file either way (SOM §12.1).
        *model_version* is genuinely optional — an unstamped or hand-written
        file has no authoring version (SOM §4.2)."""
        #: The ``document:`` pass, loaded into a live document (its
        #: :attr:`SpecDocument.model_version` is already set from the file
        #: stamp).
        self.document = document
        #: The ``review:`` pass exactly as parsed: ``None`` when the file has
        #: no ``review:`` key, an empty dict for an explicit ``review: {}``.
        #: The runtime does not interpret it; the editor maps it onto its own
        #: review entries.
        self.review = review
        #: The authoring object-model version (``major.minor``) this document
        #: was last written against, or ``None`` for an unstamped/hand-written
        #: file. Distinct from :data:`FORMAT_VERSION` (the on-disk format
        #: version).
        self.model_version = model_version


# --- Shared scalar machinery (public for the review-pass writer) ---------


def node_key(node: SomMetaNode) -> str:
    """The mapping key a metadata node writes (SOM §12.2): its section id, one
    space, then the exact member name (class name on the document root); just
    the name when the node carries no id.

    A section/complex node's key resolves the id as **field id, else the target
    class's id** — mirroring the markdown codec's class fallback — so a
    sub-section whose ``@SectionId`` lives on the target class still heads under
    its id (e.g. ``CTRL control:``). Content/scalar/enum/form/list-item keys use
    only the field-level id. The path :attr:`SomMetaNode.segment` stays
    field-level regardless, so document-store paths are unaffected; encode and
    decode both route through this one function, so they stay symmetric."""
    name = node.member_name if node.member_name is not None else node.class_name
    id = node.section_id
    if id is None and node.kind in (SomMetaKind.SECTION, SomMetaKind.COMPLEX):
        id = node.class_section_id
    return name if id is None else f"{id} {name}"


def yaml_key(key: str) -> str:
    """A safely-quoted mapping key. JSON strings are valid YAML flow scalars,
    so this both quotes and escapes any path/field name unambiguously."""
    return json.dumps(key, ensure_ascii=False)


_PLAIN_KEY_PATTERN = re.compile(
    r"^[A-Za-z0-9_][A-Za-z0-9_. -]*[A-Za-z0-9_.\-]$|^[A-Za-z0-9_]$"
)


def plain_key(key: str) -> str:
    """A plain key when the key is YAML-safe by construction (section ids,
    member names, ``<id> <name>`` pairs), else a JSON-quoted one."""
    return key if _PLAIN_KEY_PATTERN.match(key) else yaml_key(key)


_BLANK_RUNS = re.compile(r"\n{3,}")


def dedup_empty_lines(value: str) -> str:
    """Collapses runs of two or more consecutive empty lines to a single empty
    line. A helper for callers that want that normalisation; the codec itself
    writes text as stored (SOM §12.4), so a value round-trips exactly."""
    return _BLANK_RUNS.sub("\n\n", value)


def _parsed_scalar_str(v: Any) -> str:
    """The Dart-``toString``-compatible string of a parsed YAML scalar
    (``true``/``false`` for booleans, matching the document's string-typed
    stores)."""
    if isinstance(v, bool):
        return "true" if v else "false"
    return str(v)


def _trailing_newlines(value: str) -> int:
    n = 0
    i = len(value)
    while i > 0 and value[i - 1] == "\n":
        n += 1
        i -= 1
    return n


def _literal_block(value: str) -> Optional[str]:
    """Builds a literal block scalar (``|2<chomp>``) with body at relative
    indent 2, or ``None`` when chomping can't reproduce the value's trailing
    newlines (two or more) — those fall back to JSON quoting."""
    trailing = _trailing_newlines(value)
    if trailing == 0:
        chomp = "-"
        core = value
    elif trailing == 1:
        chomp = ""
        core = value[:-1]
    else:
        return None
    parts = [f"|2{chomp}"]
    for line in core.split("\n"):
        parts.append("\n")
        if line:
            parts.append(f"  {line}")
    return "".join(parts)


def _round_trips(block: str, value: str) -> bool:
    """Whether re-parsing ``_v: <block>`` yields exactly *value* (the
    emitter's correctness guard)."""
    try:
        parsed = _require_yaml().safe_load(f"_v: {block}\n")
        return isinstance(parsed, dict) and parsed.get("_v") == value
    except Exception:
        return False


def _scalar(value: str) -> str:
    """The scalar representation of *value*: a literal block at relative
    indent 2 when that round-trips, else a JSON-quoted scalar."""
    block = _literal_block(value)
    if block is not None and _round_trips(block, value):
        return block
    return json.dumps(value, ensure_ascii=False)


def _plain_scalar(value: str) -> Optional[str]:
    """A plain one-line scalar for a non-text value (int/double/bool/enum
    member name, scalar list item; SOM §12.5) when :func:`is_plain_yaml_scalar`
    allows it; ``None`` otherwise. The decision is the rule itself, never a
    re-parse with this port's own reader, so every runtime writes the same
    bytes and every plain scalar it writes is one a strict YAML 1.2 parser reads
    back as exactly *value*."""
    return value if is_plain_yaml_scalar(value) else None


#: The indicators a plain scalar may not start with (``-`` is handled apart).
_PLAIN_INDICATORS = "?:,[]{}#&*!|>'\"%@`"

_YAML11_WORDS = re.compile(r"(y|Y|yes|Yes|YES|n|N|no|No|NO|on|On|ON|off|Off|OFF)")
_YAML11_SEXAGESIMAL_INT_RULE = re.compile(r"[-+]?[1-9][0-9_]*(:[0-5]?[0-9])+")
_YAML11_SEXAGESIMAL_FLOAT_RULE = re.compile(
    r"[-+]?[0-9][0-9_]*(:[0-5]?[0-9])+\.[0-9_]*"
)
_RULE_CORE_NULL = re.compile(r"(~|null|Null|NULL)")
_RULE_CORE_BOOL = re.compile(r"(true|True|TRUE|false|False|FALSE)")
_RULE_CORE_INT = re.compile(r"([-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)")
_RULE_CORE_FLOAT = re.compile(
    r"([-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?"
    r"|[-+]?\.(inf|Inf|INF)|\.(nan|NaN|NAN))"
)
_CANONICAL_INT = re.compile(r"-?(0|[1-9][0-9]{0,14})")
_CANONICAL_FLOAT = re.compile(r"-?(0|[1-9][0-9]*)\.([0-9]+)")


def is_plain_yaml_scalar(value: str) -> bool:
    """Whether *value* may be written as a plain one-line YAML scalar (SOM
    §12.5): a strict YAML 1.2 parser reads ``_v: <value>`` (and ``- <value>``)
    back as exactly *value*, and a YAML 1.1 parser does too. The rule, every
    part needed by some reader:

    - not empty, no line break, no control character (below U+0020, U+007F to
      U+009F, U+FEFF, U+2028, U+2029), no space or tab at either end;
    - not starting with an indicator — ``?`` ``:`` ``,`` ``[`` ``]`` ``{``
      ``}`` ``#`` ``&`` ``*`` ``!`` ``|`` ``>`` ``'`` ``"`` ``%`` ``@`` and the backtick
      — nor with ``-`` followed by a space or alone, nor with ``---`` or
      ``...``;
    - no ``": "``, no ``" #"``, not ending with ``:``;
    - not a YAML 1.1-only boolean word or sexagesimal number;
    - a value the YAML 1.2 core schema reads as null, a bool or a number only
      in a form every runtime prints back the same: ``true``, ``false``, a
      decimal integer of up to 15 digits (not ``-0``), or a decimal fraction
      with up to 15 significant digits, no trailing zero (but ``x.0``), no
      exponent and not below 0.000001 (``-0.0`` excluded).

    Mirrors the Dart reference rule ``isPlainYamlScalar`` exactly."""
    if value == "":
        return False
    for ch in value:  # code points
        c = ord(ch)
        if (
            c < 0x20
            or 0x7F <= c <= 0x9F
            or c == 0xFEFF
            or c == 0x2028
            or c == 0x2029
        ):
            return False
    first = value[0]
    last = value[-1]
    if first == " " or last == " ":
        return False
    if value.startswith("---") or value.startswith("..."):
        return False
    if first == "-":
        if len(value) == 1 or value[1] == " ":
            return False
    elif first in _PLAIN_INDICATORS:
        return False
    if ": " in value or " #" in value or last == ":":
        return False
    if (
        _YAML11_WORDS.fullmatch(value)
        or _YAML11_SEXAGESIMAL_INT_RULE.fullmatch(value)
        or _YAML11_SEXAGESIMAL_FLOAT_RULE.fullmatch(value)
    ):
        return False
    if (
        _RULE_CORE_NULL.fullmatch(value)
        or _RULE_CORE_BOOL.fullmatch(value)
        or _RULE_CORE_INT.fullmatch(value)
        or _RULE_CORE_FLOAT.fullmatch(value)
    ):
        return _is_canonical_core_scalar(value)
    return True


def _is_canonical_core_scalar(value: str) -> bool:
    """Whether a value the YAML 1.2 core schema types (null, bool, number) is
    in a form every runtime prints back identically (see
    :func:`is_plain_yaml_scalar`)."""
    if value in ("true", "false"):
        return True
    if value in ("-0", "-0.0"):
        return False
    if _CANONICAL_INT.fullmatch(value):
        return True
    m = _CANONICAL_FLOAT.fullmatch(value)
    if m is None:
        return False
    whole = m.group(1)
    fraction = m.group(2)
    if len(fraction) > 1 and fraction.endswith("0"):
        return False
    if whole == "0":
        if fraction == "0":
            return True
        significant = fraction.lstrip("0")
        leading_zeros = len(fraction) - len(significant)
        return leading_zeros <= 5 and len(significant) <= 15
    digits = len(whole) + (0 if fraction == "0" else len(fraction))
    return digits <= 15


class _Buffer:
    """A minimal stand-in for Dart's ``StringBuffer`` (writeln semantics)."""

    def __init__(self) -> None:
        self._parts: list[str] = []

    def writeln(self, text: str = "") -> None:
        self._parts.append(text)
        self._parts.append("\n")

    def write(self, text: str) -> None:
        self._parts.append(text)

    def __str__(self) -> str:
        return "".join(self._parts)


def _write_rendered(
    b: _Buffer, key_indent: int, rendered_key: str, repr_: str
) -> None:
    pad = " " * key_indent
    lines = repr_.split("\n")
    b.writeln(f"{pad}{rendered_key}: {lines[0]}")
    for line in lines[1:]:
        if line == "":
            b.writeln("")
        else:
            b.writeln(f"{pad}{line}")


def write_scalar(b: Any, key_indent: int, key: str, value: str) -> None:
    """Writes (to *b*, anything with ``writeln`` / ``write``) ``<indent><key>: <scalar>`` where the scalar is a self-verified
    block scalar (or a JSON-quoted fallback). Block body lines, which the
    builder emits at a relative indent of 2, are re-indented past
    *key_indent*."""
    _write_rendered(b, key_indent, yaml_key(key), _scalar(value))


def write_header(b: Any, model_version: Optional[str] = None) -> None:
    """Writes (to *b*, anything with ``writeln``) the file header comment + ``version:`` line, and the optional
    ``modelVersion:`` stamp when *model_version* is non-empty."""
    b.writeln("# TomSpecs document (*.tomspecs.yaml). Hierarchical format v2.")
    b.writeln(f"version: {FORMAT_VERSION}")
    if model_version:
        b.writeln(f"modelVersion: {json.dumps(model_version, ensure_ascii=False)}")


# --- Encode -------------------------------------------------------------------


def encode(
    document: SpecDocument,
    tree: SomMetaTree,
    model_version: Optional[str] = None,
    review: Optional[dict] = None,
    *,
    schemas: Any = None,
) -> str:
    """Serializes *document* to a header + ``version:`` (+ ``modelVersion:``)
    + hierarchical ``document:`` pass, walking *tree* (the metadata tree of
    the document's root).

    Sibling order is the tree's child order (``@SerializationOrder``), list
    items follow their stored sequence; emission is sparse (only populated
    subtrees appear). Raises :class:`SpecYamlFormatException` when the
    document holds values *tree* cannot place — nothing is silently
    dropped.

    *review* is written back as the ``review:`` pass when given — typically
    the raw map :func:`decode` returned, so that a load followed by a save
    keeps a reviewed document's review state. The runtime does not interpret
    it (:func:`write_review_pass`); without it the file carries no
    ``review:`` pass.

    An embedded member (SOM §12.3 rule 8) is written as the YAML list or
    mapping itself, canonically (``embedded_yaml_lines``, keys in the order
    of the schema *schemas* finds — by default the bundled copies); stored
    text that does not parse as YAML cannot be written as structure and
    raises :class:`SpecYamlFormatException`."""
    b = _Buffer()
    write_header(b, model_version=model_version)
    _Encoder(document, tree, schemas).write_document_pass(b)
    if review is not None:
        write_review_pass(b, review)
    return str(b)


def _review_str(value: Any) -> str:
    """The string form Dart's ``'$value'`` gives a decoded YAML value."""
    if value is None:
        return "null"
    if isinstance(value, (bool, int, float)):
        return review_scalar(value)
    return str(value)


def review_scalar(value: Any) -> str:
    """A decoded bool or number as the review-pass writer prints it (SOM
    §12.5, review scalars): the form that reads back as the same value.

    ``true``/``false``; an ``int`` in decimal; a ``float`` as ``.nan``,
    ``.inf`` or ``-.inf`` when non-finite, otherwise the shortest digit string
    that parses back to the same double, laid out like JavaScript's
    ``Number.prototype.toString`` — fixed notation when ``x == 0`` or
    ``1e-6 <= |x| < 1e21``, exponent notation otherwise with an explicit
    exponent sign and no padding (``1e+300``, ``1e-7``) — with ``.0`` appended
    to a fixed-notation value that has no fraction (``3.0``, ``-0.0``), so a
    float always stays a float. Python's ``repr`` supplies the shortest
    digits; its own layout (exponent from ``1e16``, ``1e-07``) is not used."""
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, int):
        return str(value)
    x = float(value)
    if math.isnan(x):
        return ".nan"
    if math.isinf(x):
        return ".inf" if x > 0 else "-.inf"
    if x == 0:
        return "-0.0" if math.copysign(1.0, x) < 0 else "0.0"
    sign = "-" if x < 0 else ""
    mantissa, _, exp = repr(abs(x)).partition("e")
    int_part, _, frac_part = mantissa.partition(".")
    digits = int_part + frac_part
    # value = 0.<digits> * 10**n
    n = len(int_part) + (int(exp) if exp else 0)
    stripped = digits.lstrip("0")
    n -= len(digits) - len(stripped)
    digits = stripped.rstrip("0")
    k = len(digits)
    if k <= n <= 21:
        return f"{sign}{digits}{'0' * (n - k)}.0"
    if 0 < n <= 21:
        return f"{sign}{digits[:n]}.{digits[n:]}"
    if -6 < n <= 0:
        return f"{sign}0.{'0' * -n}{digits}"
    e = n - 1
    e_text = f"e{'+' if e >= 0 else '-'}{abs(e)}"
    if k == 1:
        return f"{sign}{digits}{e_text}"
    return f"{sign}{digits[0]}.{digits[1:]}{e_text}"


def write_review_pass(b: _Buffer, review: dict) -> None:
    """Writes *review* as the ``review:`` pass, passed through without
    interpretation: entries sorted by path (JSON-quoted keys), each entry's
    fields sorted by name. Sorting, rather than keeping the map's order, is
    what makes the output the same in every port, and it keeps decode
    followed by encode byte-identical. Booleans and numbers are written plain
    in their canonical form (:func:`review_scalar`, SOM §12.5), so an ``int``
    and a whole ``float`` stay apart (``3`` vs ``3.0``); identifier-like
    strings that are not YAML words are written plain; any other string as a
    self-verified block scalar; a nested map one level deeper; a list as a JSON
    flow sequence. An empty map writes ``review: {}``."""
    if not review:
        b.writeln("review: {}")
        return
    b.writeln("review:")
    by_key = {_review_str(k): v for k, v in review.items()}
    for key in sorted(by_key):
        _write_review_value(b, 2, yaml_key(key), by_key[key])


_REVIEW_TOKEN_PATTERN = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")

#: Words a YAML parser (1.1 or 1.2) reads as something other than a string.
_YAML_WORDS = frozenset(
    {"true", "false", "null", "yes", "no", "on", "off", "y", "n"}
)


def _write_review_value(
    b: _Buffer, indent: int, rendered_key: str, value: Any
) -> None:
    pad = " " * indent
    if isinstance(value, dict):
        if not value:
            b.writeln(f"{pad}{rendered_key}: {{}}")
            return
        b.writeln(f"{pad}{rendered_key}:")
        by_field = {_review_str(k): v for k, v in value.items()}
        for field in sorted(by_field):
            _write_review_value(b, indent + 2, plain_key(field), by_field[field])
    elif value is None:
        b.writeln(f"{pad}{rendered_key}: null")
    elif isinstance(value, (bool, int, float)):
        b.writeln(f"{pad}{rendered_key}: {review_scalar(value)}")
    elif isinstance(value, list):
        b.writeln(
            f"{pad}{rendered_key}: "
            f"{json.dumps(value, ensure_ascii=False, separators=(',', ':'))}"
        )
    else:
        text = _review_str(value)
        if _REVIEW_TOKEN_PATTERN.match(text) and text.lower() not in _YAML_WORDS:
            b.writeln(f"{pad}{rendered_key}: {text}")
        else:
            _write_rendered(b, indent, rendered_key, _scalar(text))


def stale_review_paths(model: Any, document: SpecDocument, review: dict) -> list[str]:
    """The review paths in *review* that no longer resolve against
    *document*: paths the model cannot resolve, and paths running through a
    list item the document does not hold (an item that was removed). Sorted.
    Reports only — it never edits *review* — so a consumer that removed a
    list item can tell its user which review entries it left behind."""
    from .spec_reflection import SpecNodeKind, SpecReflection

    refl = SpecReflection(model)

    def is_stale(path: str) -> bool:
        segments = path.split("/")
        for i in range(1, len(segments) + 1):
            prefix = "/".join(segments[:i])
            res = refl.resolve(prefix)
            if res is None:
                return True
            if res.kind in (
                SpecNodeKind.LIST_ITEM_COMPLEX,
                SpecNodeKind.LIST_ITEM_SCALAR,
            ):
                list_path = prefix[: prefix.rfind("-")]
                if prefix not in document.list_items(list_path):
                    return True
        return False

    return sorted(k for k in (_review_str(k) for k in review) if is_stale(k))



def rekey_review(review: dict, renamed: dict[str, str]) -> dict[str, Any]:
    """*review* with every path *renamed* (old item path → new, as
    :meth:`SpecDocument.move_list_item` returns it) re-keyed — the entry for an
    item and every entry under it. Entries under no renamed path are kept as
    they are. A new dict; *review* is not changed."""
    return {_rekey_path(_review_str(k), renamed): v for k, v in review.items()}


class SpecDocumentYaml:
    """The YAML codec's review helpers as a class, as TS and Dart name them
    (``SpecDocumentYaml.staleReviewPaths`` / ``rekeyReview``). The static
    methods delegate to the module functions :func:`stale_review_paths` and
    :func:`rekey_review`, which stay the Python form."""

    @staticmethod
    def stale_review_paths(model: Any, document: SpecDocument, review: dict) -> list[str]:
        """See :func:`stale_review_paths`."""
        return stale_review_paths(model, document, review)

    @staticmethod
    def rekey_review(review: dict, renamed: dict[str, str]) -> dict[str, Any]:
        """See :func:`rekey_review`."""
        return rekey_review(review, renamed)


class _Encoder:
    """One encode run: walks the metadata tree, consuming values from
    snapshots of the document's stores so anything left unconsumed at the end
    is a structured error (nothing is silently dropped)."""

    def __init__(
        self, doc: SpecDocument, tree: SomMetaTree, schemas: Any = None
    ) -> None:
        self.doc = doc
        self.tree = tree
        self._schemas_given = schemas
        self._schemas_made: Any = None
        self._content: dict[str, str] = {
            p: doc.content(p) or "" for p in doc.content_paths
        }
        self._forms: dict[str, dict[str, str]] = {
            p: {f: doc.form_field(p, f) or "" for f in doc.form_field_names(p)}
            for p in doc.form_paths
        }
        self._lists: set[str] = set(doc.list_paths)
        self._headlines: dict[str, str] = {
            p: doc.headline(p) or "" for p in doc.headline_paths
        }
        self._code_specs: dict[str, str] = {
            p: doc.code_spec(p) or "" for p in doc.code_spec_paths
        }
        self._units: dict[str, str] = {
            p: doc.units(p) or "" for p in doc.units_paths
        }
        self._changes: dict[str, list[str]] = {
            p: doc.changes(p) or [] for p in doc.changes_paths
        }

    def _take_changes(self, path: str) -> Optional[list[str]]:
        """The heading change ids at *path*, consumed; ``None`` when none."""
        return self._changes.pop(path, None)

    @property
    def _schemas(self) -> Any:
        if self._schemas_made is None:
            if self._schemas_given is not None:
                self._schemas_made = self._schemas_given
            else:
                from .spec_json_schema import SpecSchemaResolver

                self._schemas_made = SpecSchemaResolver()
        return self._schemas_made

    def write_document_pass(self, b: _Buffer) -> None:
        root = self.tree.root
        body = self._mapping_body(root, root.segment, 4)
        self._assert_nothing_left()
        if body == "":
            # The root key is the only record of which document root the file
            # is, so an empty document keeps it, with an empty body (SOM §12.3
            # rule 4).
            b.writeln("document:")
            b.writeln(f"  {plain_key(node_key(root))}: {{}}")
            return
        b.writeln("document:")
        b.writeln(f"  {plain_key(node_key(root))}:")
        b.write(body)

    def _mapping_body(self, node: SomMetaNode, path: str, indent: int) -> str:
        """Renders the mapping body of *node* at *path* (root, a collapsed
        section/complex field, or a list item's element), one line per
        populated entry at *indent*. Empty when nothing under the node is
        populated."""
        b = _Buffer()

        # The node's own stored headline — the literal `headline` key (YRD3).
        own_headline = self._headlines.pop(path, None)
        if own_headline is not None:
            if any(node_key(c) == "headline" for c in node.children):
                raise SpecYamlFormatException(
                    f"cannot emit the stored headline at `{path}`: a child of "
                    f"{node.debug_name} also serializes as key `headline`"
                )
            self._write_text(b, indent, "headline", own_headline)

        # The node's own codeSpec mapping — the literal `codeSpec` key
        # (codespecs_mapping.md §9.2).
        own_code_spec = self._code_specs.pop(path, None)
        if own_code_spec is not None:
            if any(node_key(c) == "codeSpec" for c in node.children):
                raise SpecYamlFormatException(
                    f"cannot emit the stored codeSpec at `{path}`: a child of "
                    f"{node.debug_name} also serializes as key `codeSpec`"
                )
            self._write_text(b, indent, "codeSpec", own_code_spec)

        # The node's own generation units — the literal `units` key, right
        # after `codeSpec` (SOM §12.3 rule 6).
        own_units = self._units.pop(path, None)
        if own_units is not None:
            if any(node_key(c) == "units" for c in node.children):
                raise SpecYamlFormatException(
                    f"cannot emit the stored units at `{path}`: a child of "
                    f"{node.debug_name} also serializes as key `units`"
                )
            self._write_text(b, indent, "units", own_units)

        # The node's own heading change ids — the literal `changes` key, a
        # YAML list right after `units` (SOM §12.3 rule 6).
        own_changes = self._take_changes(path)
        if own_changes is not None:
            if any(node_key(c) == "changes" for c in node.children):
                raise SpecYamlFormatException(
                    f"cannot emit the stored changes at `{path}`: a child of "
                    f"{node.debug_name} also serializes as key `changes`"
                )
            self._write_changes(b, indent, own_changes)

        # The node's own body text — the literal `content` key (SOM §12.2).
        own = self._content.pop(path, None)
        if own is not None:
            if any(node_key(c) == "content" for c in node.children):
                raise SpecYamlFormatException(
                    f"cannot emit body text at `{path}`: a child of "
                    f"{node.debug_name} also serializes as key `content`"
                )
            self._write_text(b, indent, "content", own)

        for child in node.children:
            child_path = spec_path_join(path, child.segment)
            key = node_key(child)
            if child.kind is SomMetaKind.CONTENT:
                v = self._content.pop(child_path, None)
                h = self._headlines.pop(child_path, None)
                cs = self._code_specs.pop(child_path, None)
                u = self._units.pop(child_path, None)
                ch = self._take_changes(child_path)
                embedded = _embedded_of_meta(child.content_type)
                if embedded is not None:
                    self._write_embedded_node(
                        b, indent, key, h, cs, u, ch, v, embedded, child_path
                    )
                elif h is not None or cs is not None or u is not None or ch is not None:
                    self._write_scalar_with_meta(
                        b, indent, key, h, cs, u, ch, v, text=True
                    )
                elif v is not None:
                    self._write_text(b, indent, key, v)
            elif child.kind in (SomMetaKind.SCALAR, SomMetaKind.ENUM_VALUE):
                v = self._content.pop(child_path, None)
                h = self._headlines.pop(child_path, None)
                cs = self._code_specs.pop(child_path, None)
                u = self._units.pop(child_path, None)
                ch = self._take_changes(child_path)
                if h is not None or cs is not None or u is not None or ch is not None:
                    self._write_scalar_with_meta(
                        b, indent, key, h, cs, u, ch, v, text=False
                    )
                elif v is not None:
                    self._write_value(b, indent, key, v)
            elif child.kind is SomMetaKind.FORM:
                self._write_form(b, indent, key, child, child_path)
            elif child.kind in (SomMetaKind.SECTION, SomMetaKind.COMPLEX):
                sub = self._mapping_body(child, child_path, indent + 2)
                if sub != "":
                    b.writeln(f"{' ' * indent}{plain_key(key)}:")
                    b.write(sub)
            elif child.kind is SomMetaKind.LIST:
                self._write_list(b, indent, key, child, child_path)
        return str(b)

    def _write_embedded_node(
        self,
        b: _Buffer,
        indent: int,
        key: str,
        headline: Optional[str],
        code_spec: Optional[str],
        units: Optional[str],
        changes: Optional[list[str]],
        value: Optional[str],
        content: Any,
        path: str,
    ) -> None:
        """Emits an embedded member (SOM §12.3 rule 8): its value as YAML
        structure under *key*, or — with a stored headline, codeSpec, units
        and/or change ids — under the literal ``content`` key of the extended
        mapping."""
        if headline is None and code_spec is None and units is None and changes is None:
            if value is not None:
                self._write_embedded(b, indent, key, value, content, path)
            return
        b.writeln(f"{' ' * indent}{plain_key(key)}:")
        if headline is not None:
            self._write_text(b, indent + 2, "headline", headline)
        if code_spec is not None:
            self._write_text(b, indent + 2, "codeSpec", code_spec)
        if units is not None:
            self._write_text(b, indent + 2, "units", units)
        if changes is not None:
            self._write_changes(b, indent + 2, changes)
        if value is not None:
            self._write_embedded(b, indent + 2, "content", value, content, path)

    def _write_embedded(
        self, b: _Buffer, indent: int, key: str, text: str, content: Any, path: str
    ) -> None:
        from .spec_embedded import (
            embedded_schema_view,
            embedded_yaml_lines,
            is_embedded_rendition_text,
            parse_embedded_yaml,
        )

        parsed = None if is_embedded_rendition_text(text) else parse_embedded_yaml(text)
        if parsed is None or not parsed.ok:
            detail = (
                " (it is a section body, not one fenced yaml block)"
                if parsed is None
                else f": {parsed.errors[0][0]}"
            )
            raise SpecYamlFormatException(
                f"the embedded value at `{path}` does not parse as YAML{detail}"
                "; it cannot be written as YAML structure"
            )
        value = parsed.value
        lines = embedded_yaml_lines(value, embedded_schema_view(content, self._schemas))
        pad = " " * indent
        rendered = plain_key(key)

        def indented(line: str) -> str:
            return "" if line == "" else f"{pad}  {line}"

        if isinstance(value, (list, dict)) and len(value) > 0:
            b.writeln(f"{pad}{rendered}:")
            for line in lines:
                b.writeln(indented(line))
        else:
            b.writeln(f"{pad}{rendered}: {lines[0]}")
            for line in lines[1:]:
                b.writeln(indented(line))

    def _write_scalar_with_meta(
        self,
        b: _Buffer,
        indent: int,
        key: str,
        headline: Optional[str],
        code_spec: Optional[str],
        units: Optional[str],
        changes: Optional[list[str]],
        value: Optional[str],
        *,
        text: bool,
    ) -> None:
        """Emits a scalar-valued node (content/scalar/enum leaf) that carries a
        stored headline, a codeSpec mapping and/or units as a
        ``{headline?: …, codeSpec?: …, units?: …, content?: …}`` mapping (YRD3
        + codespecs_mapping.md §9.2 + SOM §12.3 rule 6). At least one of
        *headline*/*code_spec*/*units* is non-``None`` at every call site."""
        b.writeln(f"{' ' * indent}{plain_key(key)}:")
        if headline is not None:
            self._write_text(b, indent + 2, "headline", headline)
        if code_spec is not None:
            self._write_text(b, indent + 2, "codeSpec", code_spec)
        if units is not None:
            self._write_text(b, indent + 2, "units", units)
        if changes is not None:
            self._write_changes(b, indent + 2, changes)
        if value is not None:
            if text:
                self._write_text(b, indent + 2, "content", value)
            else:
                self._write_value(b, indent + 2, "content", value)

    def _write_form(
        self, b: _Buffer, indent: int, key: str, node: SomMetaNode, path: str
    ) -> None:
        fields = self._forms.pop(path, None) or {}
        headline = self._headlines.pop(path, None)
        code_spec = self._code_specs.pop(path, None)
        units = self._units.pop(path, None)
        changes = self._take_changes(path)
        # The form's preamble — the free text before its first field (SOM §11.4
        # rule 7, the DocSpecs `${text[]}` region) — rides in the same mapping
        # under the literal `content` key, exactly as a section's body does.
        content = self._content.pop(path, None)
        if (
            not fields
            and headline is None
            and code_spec is None
            and units is None
            and changes is None
            and content is None
        ):
            return
        meta = node.form if node.form is not None else SomFormMeta(fields=[])
        for name in fields:
            field = meta.field_named(name)
            if field is None:
                raise SpecYamlFormatException(
                    f"form `{path}` holds a field `{name}` unknown to the "
                    "model"
                )
        if headline is not None and meta.field_named("headline") is not None:
            raise SpecYamlFormatException(
                f"cannot emit the stored headline at `{path}`: the form "
                "declares a field literally named `headline`"
            )
        if code_spec is not None and meta.field_named("codeSpec") is not None:
            raise SpecYamlFormatException(
                f"cannot emit the stored codeSpec at `{path}`: the form "
                "declares a field literally named `codeSpec`"
            )
        if units is not None and meta.field_named("units") is not None:
            raise SpecYamlFormatException(
                f"cannot emit the stored units at `{path}`: the form "
                "declares a field literally named `units`"
            )
        if changes is not None and meta.field_named("changes") is not None:
            raise SpecYamlFormatException(
                f"cannot emit the stored changes at `{path}`: the form "
                "declares a field literally named `changes`"
            )
        if content is not None and meta.field_named("content") is not None:
            raise SpecYamlFormatException(
                f"cannot emit the preamble content at `{path}`: the form "
                "declares a field literally named `content`"
            )
        b.writeln(f"{' ' * indent}{plain_key(key)}:")
        if headline is not None:
            self._write_text(b, indent + 2, "headline", headline)
        if code_spec is not None:
            self._write_text(b, indent + 2, "codeSpec", code_spec)
        if units is not None:
            self._write_text(b, indent + 2, "units", units)
        if changes is not None:
            self._write_changes(b, indent + 2, changes)
        if content is not None:
            self._write_text(b, indent + 2, "content", content)
        for f in meta.fields:
            v = fields.get(f.name)
            if v is None:
                continue
            if _is_numeric_or_bool(f.type_name):
                self._write_value(b, indent + 2, f.name, v)
            else:
                self._write_text(b, indent + 2, f.name, v)

    def _write_list(
        self, b: _Buffer, indent: int, key: str, node: SomMetaNode, path: str
    ) -> None:
        self._lists.discard(path)
        headline = self._headlines.pop(path, None)
        code_spec = self._code_specs.pop(path, None)
        units = self._units.pop(path, None)
        changes = self._take_changes(path)
        items = self.doc.list_items(path)
        if (
            not items
            and headline is None
            and code_spec is None
            and units is None
            and changes is None
        ):
            return
        b.writeln(f"{' ' * indent}{plain_key(key)}:")
        if headline is not None:
            self._write_text(b, indent + 2, "headline", headline)
        if code_spec is not None:
            self._write_text(b, indent + 2, "codeSpec", code_spec)
        if units is not None:
            self._write_text(b, indent + 2, "units", units)
        if changes is not None:
            self._write_changes(b, indent + 2, changes)
        used: set[str] = {"headline", "codeSpec", "units", "changes"}
        pos = 0
        for item_path in items:
            pos += 1
            stored_id = self.doc.item_section_id(item_path)
            item_key = (
                stored_id if stored_id is not None
                else f"{node.member_name}-{pos}"
            )
            if stored_id is not None:
                if item_key in used:
                    raise SpecYamlFormatException(
                        f"duplicate list item key `{item_key}` at `{path}`"
                    )
                used.add(item_key)
            else:
                bump = pos
                while item_key in used:
                    bump += 1
                    item_key = f"{node.member_name}-{bump}"
                used.add(item_key)
            element = node.element_node
            if element is None:
                # Scalar list: the item is a direct value — unless it carries
                # a stored headline, codeSpec and/or units, in which case it
                # becomes a `{headline?: …, codeSpec?: …, units?: …, content: …}`
                # mapping (YRD3 + codespecs_mapping.md §9.2 + SOM §12.3 rule 6).
                v = self._content.pop(item_path, None)
                ih = self._headlines.pop(item_path, None)
                ics = self._code_specs.pop(item_path, None)
                iu = self._units.pop(item_path, None)
                ich = self._take_changes(item_path)
                if ih is not None or ics is not None or iu is not None or ich is not None:
                    self._write_scalar_with_meta(
                        b, indent + 2, item_key, ih, ics, iu, ich, v, text=False
                    )
                else:
                    self._write_value(b, indent + 2, item_key, v or "")
            else:
                sub = self._mapping_body(element, item_path, indent + 4)
                if sub == "":
                    b.writeln(f"{' ' * (indent + 2)}{plain_key(item_key)}: {{}}")
                else:
                    b.writeln(f"{' ' * (indent + 2)}{plain_key(item_key)}:")
                    b.write(sub)

    def _write_changes(self, b: _Buffer, indent: int, items: list[str]) -> None:
        """The heading change ids as the literal ``changes`` key: a block YAML
        list, one item per line, each a plain scalar when it self-verifies,
        else JSON-quoted (SOM §12.3 rule 6)."""
        b.writeln(f"{' ' * indent}changes:")
        for item in items:
            plain = _plain_scalar(item)
            rendered = plain if plain is not None else json.dumps(item, ensure_ascii=False)
            b.writeln(f"{' ' * (indent + 2)}- {rendered}")

    def _write_text(
        self, b: _Buffer, indent: int, key: str, value: str
    ) -> None:
        """Text value as stored: a self-verified block scalar (or the
        JSON-quoted fallback)."""
        _write_rendered(b, indent, plain_key(key), _scalar(value))

    def _write_value(
        self, b: _Buffer, indent: int, key: str, value: str
    ) -> None:
        """Non-text value (SOM §12.5): plain when :func:`is_plain_yaml_scalar`
        allows it, else the text path."""
        plain = _plain_scalar(value)
        if plain is not None:
            b.writeln(f"{' ' * indent}{plain_key(key)}: {plain}")
        else:
            self._write_text(b, indent, key, value)

    def _assert_nothing_left(self) -> None:
        leftovers = sorted(
            [f"content at `{p}`" for p in self._content]
            + [f"form values at `{p}`" for p in self._forms]
            + [f"list items at `{p}`" for p in self._lists]
            + [f"headline at `{p}`" for p in self._headlines]
            + [f"codeSpec at `{p}`" for p in self._code_specs]
            + [f"units at `{p}`" for p in self._units]
            + [f"changes at `{p}`" for p in self._changes]
        )
        if leftovers:
            raise SpecYamlFormatException(
                "document holds values the metadata tree cannot place: "
                + "; ".join(leftovers)
            )


def _embedded_of_meta(meta: Any) -> Any:
    from .spec_embedded import SpecEmbeddedContent

    return SpecEmbeddedContent.of_meta(meta)


def _is_numeric_or_bool(type_name: str) -> bool:
    return type_name in ("int", "double", "num", "bool")


# --- Decode -------------------------------------------------------------------


def decode(
    yaml_text: str, tree: SomMetaTree, *, schemas: Any = None
) -> SpecYamlContents:
    """Parses a ``*.tomspecs.yaml`` file into its passes, matching every
    ``document:`` key against *tree*.

    Raises :class:`SpecYamlFormatException` for a missing/unsupported
    ``version:`` (version 1 is rejected explicitly — the flat format has no
    compatibility path), for any key the metadata tree cannot place, and for
    malformed value shapes. A missing/empty ``document:`` pass decodes as an
    empty document.

    An embedded member's node (SOM §12.3 rule 8) is read as its value and
    stored as its canonical YAML text, keys in the order of the schema
    *schemas* finds (by default the bundled copies)."""
    # The whole file is read with the YAML 1.2 core schema (SOM §12.5), as
    # every other port reads it: PyYAML's 1.1 resolver would read a plain `no`
    # or `on` as a bool, `1:30` as a sexagesimal int and `1e+300` or `0o17` as
    # strings, so a document value would come back changed.
    # Text the reader cannot read is refused naming its line
    # (SpecYamlSyntaxError), never read as a shorter document.
    root = None if yaml_text.strip() == "" else read_yaml_text(yaml_text)
    if not isinstance(root, dict):
        raise SpecYamlFormatException(
            "not a *.tomspecs.yaml mapping (expected version/document keys)"
        )
    version = root.get("version")
    if _parsed_scalar_str(version) != str(FORMAT_VERSION):
        if version is None:
            raise SpecYamlFormatException(
                f"missing `version:` (expected version: {FORMAT_VERSION})"
            )
        if _parsed_scalar_str(version) == "1":
            raise SpecYamlFormatException(
                "format version 1 (flat path-map) is no longer supported; "
                "re-save the document in the hierarchical v2 format"
            )
        raise SpecYamlFormatException(
            f"unsupported format version `{version}` "
            f"(expected {FORMAT_VERSION})"
        )

    stamp_raw = root.get("modelVersion")
    stamp = (
        _parsed_scalar_str(stamp_raw)
        if stamp_raw is not None and _parsed_scalar_str(stamp_raw) != ""
        else None
    )
    rev = root.get("review")

    document = SpecDocument()
    document.model_version = stamp
    doc_pass = root.get("document")
    if doc_pass is not None and not isinstance(doc_pass, dict):
        raise SpecYamlFormatException("`document:` must be a mapping")
    if isinstance(doc_pass, dict) and doc_pass:
        root_key = node_key(tree.root)
        keys = list(doc_pass.keys())
        if len(keys) != 1 or str(keys[0]) != root_key:
            found = ", ".join(f"`{k}`" for k in keys)
            raise SpecYamlFormatException(
                f"expected the single document root key `{root_key}`, "
                f"found: {found}"
            )
        body = doc_pass[keys[0]]
        if body is not None:
            if not isinstance(body, dict):
                raise SpecYamlFormatException(
                    f"root `{root_key}` must hold a mapping, not a scalar"
                )
            # An embedded member's node is read as the embedded reader reads
            # a value (aliases, tags, the YAML 1.2 core schema): a document
            # whose tree has one is also composed by that reader, walked
            # beside the first.
            decoder = _Decoder(document, tree, schemas)
            full = None
            if _has_embedded(tree.root, set()):
                from .spec_embedded import (
                    compose_embedded_yaml,
                    embedded_yaml_node_child,
                )

                try:
                    whole = compose_embedded_yaml(yaml_text)
                    full = embedded_yaml_node_child(
                        embedded_yaml_node_child(whole, "document"), str(keys[0])
                    )
                except Exception as e:  # noqa: BLE001 - reported on use
                    decoder.full_error = str(e)
            decoder.load_mapping(tree.root, tree.root.segment, body, full)

    return SpecYamlContents(
        document=document,
        # An absent key stays None so encode writes no pass; a present one —
        # `review: {}`, or a bare `review:` — is a pass, and is written back.
        review=(
            rev
            if isinstance(rev, dict)
            else ({} if "review" in root else None)
        ),
        model_version=stamp,
    )


def _has_embedded(node: SomMetaNode, seen: set) -> bool:
    """Whether the metadata tree under *node* holds an embedded member."""
    if id(node) in seen:
        return False
    seen.add(id(node))
    if node.content_type is not None and node.content_type.is_embedded:
        return True
    for c in node.children:
        if _has_embedded(c, seen):
            return True
    element = node.element_node
    return element is not None and _has_embedded(element, seen)


def _full_child(full: Any, key: str) -> Any:
    if full is None:
        return None
    from .spec_embedded import embedded_yaml_node_child

    return embedded_yaml_node_child(full, key)


class _Decoder:
    """One decode run: walks a parsed YAML mapping alongside the metadata tree
    and populates *doc*. Any key that matches nothing at its position
    raises."""

    def __init__(
        self, doc: SpecDocument, tree: SomMetaTree, schemas: Any = None
    ) -> None:
        self.doc = doc
        self.tree = tree
        #: Why the full reader did not read the document, when it did not.
        self.full_error: Optional[str] = None
        self._schemas_given = schemas
        self._schemas_made: Any = None

    @property
    def _schemas(self) -> Any:
        if self._schemas_made is None:
            if self._schemas_given is not None:
                self._schemas_made = self._schemas_given
            else:
                from .spec_json_schema import SpecSchemaResolver

                self._schemas_made = SpecSchemaResolver()
        return self._schemas_made

    def load_mapping(
        self, node: SomMetaNode, path: str, body: dict, full: Any = None
    ) -> None:
        for raw_key, value in body.items():
            key = str(raw_key)
            child = self._child_by_key(node, key)
            if child is not None:
                self._load_child(
                    child,
                    spec_path_join(path, child.segment),
                    key,
                    value,
                    _full_child(full, key),
                )
                continue
            if key == "content":
                self.doc.set_content(
                    path, self._scalar_of(value, f"{path}/content")
                )
                continue
            if key == "headline":
                self.doc.set_headline(
                    path, self._scalar_of(value, f"{path} (headline)")
                )
                continue
            if key == "codeSpec":
                self.doc.set_code_spec(
                    path, self._scalar_of(value, f"{path} (codeSpec)")
                )
                continue
            if key == "units":
                self.doc.set_units(
                    path, self._scalar_of(value, f"{path} (units)")
                )
                continue
            if key == "changes":
                self.doc.set_changes(path, self._changes_of(value, path))
                continue
            expected = ", ".join(self._expected_keys(node))
            raise SpecYamlFormatException(
                f"key `{key}` under `{path}` matches no member of "
                f"{node.debug_name} (expected one of: {expected})"
            )

    @staticmethod
    def _child_by_key(node: SomMetaNode, key: str) -> Optional[SomMetaNode]:
        for c in node.children:
            if node_key(c) == key:
                return c
        return None

    @staticmethod
    def _expected_keys(node: SomMetaNode) -> list[str]:
        return [f"`{node_key(c)}`" for c in node.children] + [
            "`content`",
            "`headline`",
            "`codeSpec`",
            "`units`",
            "`changes`",
        ]

    def _load_child(
        self, child: SomMetaNode, path: str, key: str, value: Any, full: Any = None
    ) -> None:
        embedded = (
            _embedded_of_meta(child.content_type)
            if child.kind is SomMetaKind.CONTENT
            else None
        )
        if embedded is not None:
            self._load_embedded(embedded, path, key, value, full)
        elif child.kind in (
            SomMetaKind.CONTENT,
            SomMetaKind.SCALAR,
            SomMetaKind.ENUM_VALUE,
        ):
            if isinstance(value, dict):
                # Headline-/codeSpec-/units-extended scalar node (YRD3 +
                # codespecs_mapping.md §9.2 + SOM §12.3 rule 6):
                # `{headline?: …, codeSpec?: …, units?: …, content: …}`.
                self._load_scalar_with_meta(path, key, value)
            else:
                self.doc.set_content(path, self._scalar_of(value, path))
        elif child.kind is SomMetaKind.FORM:
            if not isinstance(value, dict):
                raise SpecYamlFormatException(
                    f"form `{key}` at `{path}` must hold a field mapping"
                )
            meta = child.form if child.form is not None else SomFormMeta(
                fields=[]
            )
            for f, v in value.items():
                name = str(f)
                field = meta.field_named(name)
                if field is None:
                    if name == "headline":
                        self.doc.set_headline(
                            path, self._scalar_of(v, f"{path} (headline)")
                        )
                        continue
                    if name == "codeSpec":
                        self.doc.set_code_spec(
                            path, self._scalar_of(v, f"{path} (codeSpec)")
                        )
                        continue
                    if name == "units":
                        self.doc.set_units(
                            path, self._scalar_of(v, f"{path} (units)")
                        )
                        continue
                    if name == "changes":
                        self.doc.set_changes(path, self._changes_of(v, path))
                        continue
                    if name == "content":
                        # The form's preamble (SOM §11.4 rule 7 / §12.2).
                        self.doc.set_content(
                            path, self._scalar_of(v, f"{path}/content")
                        )
                        continue
                    raise SpecYamlFormatException(
                        f"form `{path}` has no field `{name}` in the model"
                    )
                self.doc.set_form_field(
                    path, name, self._scalar_of(v, f"{path}.{name}")
                )
        elif child.kind in (SomMetaKind.SECTION, SomMetaKind.COMPLEX):
            if value is None:
                return
            if not isinstance(value, dict):
                raise SpecYamlFormatException(
                    f"section `{key}` at `{path}` must hold a mapping, "
                    "not a scalar"
                )
            self.load_mapping(child, path, value, full)
        elif child.kind is SomMetaKind.LIST:
            if value is None:
                return
            if not isinstance(value, dict):
                raise SpecYamlFormatException(
                    f"list `{key}` at `{path}` must hold an item mapping"
                )
            self._load_list(child, path, value, full)

    def _load_embedded(
        self, content: Any, path: str, key: str, value: Any, full: Any
    ) -> None:
        """Loads an embedded member (SOM §12.3 rule 8): the node is the
        value. A mapping holding ``content`` and at least one of
        ``headline``, ``codeSpec``, ``units``, ``changes``, and no other key,
        is the extended form of a member that carries them; its ``content`` is
        the value. The value is stored as its canonical YAML text
        (``write_embedded_yaml``, keys in its schema's order)."""
        from yaml.nodes import MappingNode

        from .spec_embedded import (
            embedded_schema_view,
            embedded_value_of_yaml_node,
            embedded_yaml_node_key,
            write_embedded_yaml,
        )

        if self.full_error is not None:
            raise SpecYamlFormatException(
                f"embedded value `{key}` at `{path}`: the document does not read "
                f"as YAML: {self.full_error}"
            )
        if full is None:
            raise SpecYamlFormatException(
                f"embedded value `{key}` at `{path}`: its node was not found"
            )
        reserved = {"headline", "codeSpec", "units", "changes", "content"}
        node = full
        if isinstance(full, MappingNode):
            keys = [embedded_yaml_node_key(k) for k, _ in full.value]
            if (
                all(k is not None and k in reserved for k in keys)
                and any(k == "content" for k in keys)
                and any(k is not None and k != "content" for k in keys)
            ):
                for (_, n), k in zip(full.value, keys):
                    v = value.get(k) if isinstance(value, dict) else None
                    if k == "headline":
                        self.doc.set_headline(
                            path, self._scalar_of(v, f"{path} (headline)")
                        )
                    elif k == "codeSpec":
                        self.doc.set_code_spec(
                            path, self._scalar_of(v, f"{path} (codeSpec)")
                        )
                    elif k == "units":
                        self.doc.set_units(path, self._scalar_of(v, f"{path} (units)"))
                    elif k == "changes":
                        self.doc.set_changes(path, self._changes_of(v, path))
                    else:
                        node = n
        try:
            json_value = embedded_value_of_yaml_node(node)
        except TypeError as e:
            raise SpecYamlFormatException(
                f"embedded value `{key}` at `{path}`: {e}"
            ) from e
        self.doc.set_content(
            path,
            write_embedded_yaml(json_value, embedded_schema_view(content, self._schemas)),
        )

    def _load_list(
        self, node: SomMetaNode, path: str, items: dict, full: Any = None
    ) -> None:
        anonymous = re.compile(
            "^" + re.escape(node.member_name or "") + "-[0-9]+$"
        )
        for raw_key, value in items.items():
            key = str(raw_key)
            if key == "headline":
                # The list container's own stored headline (YRD3), not an
                # item.
                self.doc.set_headline(
                    path, self._scalar_of(value, f"{path} (headline)")
                )
                continue
            if key == "codeSpec":
                # The list container's own codeSpec mapping
                # (codespecs_mapping.md §9.2), not an item.
                self.doc.set_code_spec(
                    path, self._scalar_of(value, f"{path} (codeSpec)")
                )
                continue
            if key == "units":
                # The list container's own generation units (SOM §11.2), not
                # an item.
                self.doc.set_units(
                    path, self._scalar_of(value, f"{path} (units)")
                )
                continue
            if key == "changes":
                # The list container's own heading change ids (SOM §11.2).
                self.doc.set_changes(path, self._changes_of(value, path))
                continue
            item_path = self.doc.add_list_item(
                path, section_id=None if anonymous.match(key) else key
            )
            element = node.element_node
            if element is None:
                # Scalar list item: the value is the item itself — or a
                # `{headline?: …, codeSpec?: …, content: …}` mapping when it
                # carries a stored headline and/or codeSpec (YRD3 +
                # codespecs_mapping.md §9.2).
                if isinstance(value, dict):
                    self._load_scalar_with_meta(item_path, key, value)
                    continue
                if isinstance(value, list):
                    raise SpecYamlFormatException(
                        f"scalar list item `{key}` at `{path}` must hold a "
                        "scalar"
                    )
                if value is not None:
                    self.doc.set_content(item_path, _parsed_scalar_str(value))
                continue
            if value is None:
                continue
            if not isinstance(value, dict):
                raise SpecYamlFormatException(
                    f"list item `{key}` at `{path}` must hold a mapping "
                    "(use `{}` for an empty item)"
                )
            self.load_mapping(element, item_path, value, _full_child(full, key))

    def _load_scalar_with_meta(
        self, path: str, key: str, value: dict
    ) -> None:
        """Loads a headline-/codeSpec-/units-extended scalar node (YRD3 +
        codespecs_mapping.md §9.2 + SOM §12.3 rule 6): a mapping holding only
        the literal keys ``headline``, ``codeSpec``, ``units`` and
        ``content``."""
        for k, v in value.items():
            name = str(k)
            if name == "headline":
                self.doc.set_headline(
                    path, self._scalar_of(v, f"{path} (headline)")
                )
            elif name == "codeSpec":
                self.doc.set_code_spec(
                    path, self._scalar_of(v, f"{path} (codeSpec)")
                )
            elif name == "units":
                self.doc.set_units(
                    path, self._scalar_of(v, f"{path} (units)")
                )
            elif name == "changes":
                self.doc.set_changes(path, self._changes_of(v, path))
            elif name == "content":
                self.doc.set_content(
                    path, self._scalar_of(v, f"{path}/content")
                )
            else:
                raise SpecYamlFormatException(
                    f"scalar node `{key}` at `{path}` may only hold "
                    f"`headline`/`codeSpec`/`units`/`changes`/`content` keys "
                    f"when written as a mapping, found `{name}`"
                )

    @staticmethod
    def _changes_of(value: Any, path: str) -> list[str]:
        """The heading change ids of a ``changes:`` key (SOM §12.3 rule 6): a
        YAML list of scalars, each kept as written; a scalar is read as the
        text of a heading's ``changes`` value (the validator reports what is
        not a list of change items, ``changesMalformed``). A mapping, or a
        list item that is not a scalar, does not read."""
        if value is None:
            return []
        if isinstance(value, list):
            return [_Decoder._scalar_of(item, f"{path} (changes)") for item in value]
        text = _Decoder._scalar_of(value, f"{path} (changes)")
        return [] if text == "" else text.split(",")

    @staticmethod
    def _scalar_of(value: Any, where: str) -> str:
        if value is None:
            return ""
        if isinstance(value, (dict, list)):
            raise SpecYamlFormatException(
                f"expected a scalar value at `{where}`"
            )
        return _parsed_scalar_str(value)
