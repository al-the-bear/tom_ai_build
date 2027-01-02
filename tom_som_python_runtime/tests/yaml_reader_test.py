#!/usr/bin/env python3
"""The document codec's YAML reader refuses text it cannot read instead of
reading a shorter document (``read_yaml_text``, the load ``decode`` uses) — the
YR-1..5 cases of the TypeScript runtime's ``tests/yaml_test.ts``.

A line of a mapping without a key, or text left after the top-level node (a
dedent back past it), made some hand-written readers skip it and stop: the
form field after it read empty and a save dropped the rest. PyYAML refuses
such text; the reader names the 1-based line (PyYAML's ``context_mark`` when
set, else its ``problem_mark``) as ``line <n> cannot be read: <why>: <text>``.

  YR-1 a line of a mapping without a key is refused, naming its line
  YR-2 text left after the top-level node is refused, naming the line
  YR-3 a block scalar ended by an unindented line: refused, not truncated
  YR-4 the document decoder refuses a document holding such a line
  YR-5 well-formed YAML reads as before; an empty text reads as ``{}``

Run with ``python3 tests/yaml_reader_test.py``. Exit code 0 == green.
"""

from __future__ import annotations

import os
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(_HERE))

from tom_som_runtime import (  # noqa: E402
    SpecYamlFormatException,
    SpecYamlSyntaxError,
    read_yaml_text,
    yaml_decode,
)

_passed = 0
_failed: list[str] = []


def _check(name: str, condition: bool, detail: str = "") -> None:
    global _passed
    if condition:
        _passed += 1
    else:
        _failed.append(f"{name}: {detail}" if detail else name)


def _syntax_error(fn) -> "SpecYamlSyntaxError | None":
    """The SpecYamlSyntaxError *fn* raises, or None when it raises none."""
    try:
        fn()
    except SpecYamlSyntaxError as e:
        return e
    return None


def test_keyless_line() -> None:
    e = _syntax_error(lambda: read_yaml_text("a: 1\nno key here\nb: 2\n"))
    _check("YR-1 refused", e is not None)
    _check("YR-1 line", e is not None and e.line == 2, str(e and e.line))
    _check("YR-1 message", e is not None
           and e.message.startswith("line 2 cannot be read: ")
           and e.message.endswith(": no key here"), str(e))


def test_text_left_over() -> None:
    e = _syntax_error(lambda: read_yaml_text("  a: 1\nb: 2\n"))
    _check("YR-2 refused", e is not None)
    _check("YR-2 line", e is not None and e.line == 2, str(e and e.line))
    _check("YR-2 message", e is not None
           and e.message.startswith("line 2 cannot be read: ")
           and e.message.endswith(": b: 2"), str(e))


def test_the_finding() -> None:
    text = "\n".join([
        "a:",
        "  b:",
        "    source: |2-",
        "      first",
        "      BQ-421{++;",
        "DQ-219 (a) — x++}",
        "    rationale: |2-",
        "      r",
        "  c: |2-",
        "    Proposed",
        "",
    ])
    e = _syntax_error(lambda: read_yaml_text(text))
    _check("YR-3 refused, not truncated", e is not None)
    _check("YR-3 the unindented line", e is not None and e.line == 6,
           str(e and e.line))
    _check("YR-3 message names the text", e is not None
           and e.message.endswith(": DQ-219 (a) — x++}"), str(e))


def test_decode() -> None:
    # The text is read before the tree is used: a tree of no document does.
    text = "\n".join(
        ["version: 2", "document:", "  X x:", "    a: |2-", "      one", "stray", ""]
    )
    try:
        yaml_decode(text, None)  # type: ignore[arg-type]
        raised = None
    except SpecYamlFormatException as e:
        raised = e
    _check("YR-4 decode refuses", raised is not None)
    _check("YR-4 a syntax error naming the line",
           isinstance(raised, SpecYamlSyntaxError) and raised.line == 6,
           repr(raised))


def test_well_formed() -> None:
    text = "\n".join([
        "# a comment",
        "a:",
        "  b: |2-",
        "    one",
        "",
        "    two",
        "  # inside",
        "  c: plain",
        "list:",
        "  - x: 1",
        "    y: 2",
        "  - z",
        "d: |2-",
        "  last",
        "",
    ])
    try:
        v = read_yaml_text(text)
    except Exception as e:  # noqa: BLE001 - reported as the check's detail
        v = e
    want = {"a": {"b": "one\n\ntwo", "c": "plain"},
            "list": [{"x": 1, "y": 2}, "z"], "d": "last"}
    _check("YR-5 reads", v == want, repr(v))
    _check("YR-5 empty text", read_yaml_text("") == {})


def main() -> int:
    test_keyless_line()
    test_text_left_over()
    test_the_finding()
    test_decode()
    test_well_formed()
    total = _passed + len(_failed)
    if _failed:
        print(f"FAIL: {len(_failed)}/{total} checks failed")
        for f in _failed:
            print(f"  - {f}")
        return 1
    print(f"OK: {total} checks passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
