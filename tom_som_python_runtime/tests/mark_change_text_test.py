"""``mark_change_text`` for a stretch inside a line (SOM §11.9.3), the line's
text around it given — a port of the stretch group of the Dart reference's
``test/mark_change_text_test.dart``. Its marks are checked in the line, and it
is never marked with whole-line marks (track changes mark the reviewer's
stretch after another author's mark).

Run with ``python3 tests/mark_change_text_test.py``. Exit code 0 == green.
"""

from __future__ import annotations

import os
import re
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(_HERE))

from tom_som_runtime import apply_inline_marks_text, mark_change_text  # noqa: E402

_passed = 0
_failed: list[str] = []


def _check(name: str, condition: bool, detail: str = "") -> None:
    global _passed
    if condition:
        _passed += 1
    else:
        _failed.append(f"{name}: {detail}" if detail else name)


def _eq(name: str, got: object, want: object) -> None:
    _check(name, got == want, f"got {got!r}, want {want!r}")


def _show(v: str) -> str:
    return "'" + v.replace("\t", "\\t").replace("\n", "\\n") + "'"


_ALICE = "{++ on kiosks ++}{@alice 2026-12-17T10:00+01:00}"


def test_after_another_authors_mark() -> None:
    r = mark_change_text("…", " only…", before=f"Shown {_ALICE}")
    _check("after a mark: exact", r.exact)
    _check("after a mark: one line", "\n" not in r.text, r.text)
    line = f"Shown {_ALICE}{r.text}"
    _eq("after a mark: accepted", apply_inline_marks_text(line, accept=True),
        "Shown on kiosks only…")
    _eq("after a mark: rejected", apply_inline_marks_text(line, accept=False),
        "Shown …")


def test_whole_value() -> None:
    _eq("a whole value keeps its whole-line marks",
        mark_change_text("…", " only…").text, "{-- … --}\n {++ only… ++}")


_PUNCT_AFTER_SPACE = re.compile(r" [.,;:!?)\]]")
_GLUED = re.compile(r'(only|more)[A-Za-z"]|[A-Za-z"](only|and)')


def test_every_embedded_stretch() -> None:
    """Lines as an edit leaves them: single spaces, none at a line's ends or
    before closing punctuation, words not glued together. A stretch at the
    start of a line (nothing before it) that gains white space in front is
    left out: no mark inside a line can hold white space a line starts
    with."""
    befores = ["X ", "X", f"Shown {_ALICE}", "A {-- gone --} b ", ""]
    afters = ["", " next.", ".", " {++ more ++} end"]
    olds = ["…", "foo bar", "— so", '"quoted"', ". Next", "x", ""]

    def odd(x: str) -> bool:
        return (
            "  " in x
            or x != x.strip()
            or _PUNCT_AFTER_SPACE.search(x) is not None
            or _GLUED.search(x) is not None
        )

    count = 0
    for before in befores:
        for after in afters:
            if not before and not after:
                continue  # a whole line
            for old in olds:
                news = dict.fromkeys([
                    f" only{old}",
                    f"only {old}",
                    f"{old} only",
                    f"{old} and more",
                    "only",
                    f" and more{old}",
                ])
                for new in news:
                    if new == old:
                        continue
                    if not before and new.startswith(" "):
                        continue
                    old_line = f"{before}{old}{after}"
                    new_line = f"{before}{new}{after}"
                    plain_old = apply_inline_marks_text(old_line, accept=False)
                    plain_new = apply_inline_marks_text(new_line, accept=True)
                    if any(odd(x) for x in (old_line, new_line, plain_old, plain_new)):
                        continue
                    r = mark_change_text(old, new, before=before, after=after)
                    what = (f"{_show(before)} + {_show(old)} -> {_show(new)} + "
                            f"{_show(after)}: {_show(r.text)}")
                    line = f"{before}{r.text}{after}"
                    _check(
                        what,
                        r.exact
                        and "\n" not in r.text
                        and apply_inline_marks_text(line, accept=True) == plain_new
                        and apply_inline_marks_text(line, accept=False) == plain_old,
                    )
                    count += 1
    _eq("the stretch cases counted", count, 438)


def main() -> int:
    test_after_another_authors_mark()
    test_whole_value()
    test_every_embedded_stretch()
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
