"""The impact set of a release's change set (RC-T4,
``tom_specs_release_cycles.md`` §RCY-PTH-P0): the impact walk's rows with the
change analyst's verdicts, turned into the sections a release **writes** and
**relies on**, the CodeSpecs areas and IR documents they route to, the tests
mapped to them and the code citing them — per change item and in total. A
port of ``tom_som_dart_runtime/lib/src/release/spec_impact_set.dart`` (by way
of the TypeScript runtime's ``release/spec_impact_set.ts``).

The verdicts are given **per subtree** (TD-21): a verdict on a path applies to
everything below it unless a deeper path overrides it, for the change items it
names (all of the file's when it names none). They live in the release
folder's ``impact/verdicts.yaml`` (:meth:`SpecImpactVerdicts.read`);
``impact/evaluation.md`` is generated from them
(:func:`impact_evaluation_markdown`).

:func:`impact_set` is pure: the walk, the verdicts, the area catalogue and —
where the release has reached them — the extracts, the back-link index and
the test mapping are given to it. Reading and writing files is the caller's
(``tomspecs :spec-impact-set``).
"""

from __future__ import annotations

import re
from typing import Any, Callable, Optional

from ..spec_embedded import parse_embedded_yaml
from ..spec_impact_walk import SpecImpactRowKind
from ..spec_markdown_table import spec_markdown_table_row

#: The format of the impact set file.
K_IMPACT_SET_FORMAT = "impact-set"

#: The impact set file's format version.
K_IMPACT_SET_FORMAT_VERSION = 1


class SpecImpactVerdictKind:
    """A verdict of the change analyst."""

    #: The change items write the section.
    AFFECTED = "affected"
    #: The change items read the section without writing it.
    NEEDED = "needed"
    #: The change items do not touch the section.
    UNAFFECTED = "unaffected"

    VALUES = ("affected", "needed", "unaffected")


class SpecImpactSetRefusalCode:
    """Why verdicts or a test mapping are not read."""

    #: The verdicts file does not read as the verdicts shape.
    VERDICTS_INVALID = "verdictsInvalid"
    #: The test mapping does not read as its shape.
    TESTS_MAP_INVALID = "testsMapInvalid"

    VALUES = ("verdictsInvalid", "testsMapInvalid")


class SpecImpactSetRefusal(Exception):
    """Input :meth:`SpecImpactVerdicts.read` or :func:`read_impact_tests_map`
    does not take."""

    def __init__(self, code: str, message: str) -> None:
        super().__init__(message)
        #: Why.
        self.code = code
        #: What, in words.
        self.message = message

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"code": self.code, "message": self.message}

    def __str__(self) -> str:
        return f"SpecImpactSetRefusal({self.code}): {self.message}"


class SpecImpactVerdict:
    """One verdict: a path and everything below it, for some change items."""

    def __init__(
        self,
        path: str,
        verdict: str,
        *,
        change_items: Optional[list[str]] = None,
        reason: Optional[str] = None,
    ) -> None:
        #: The document path the verdict is given on.
        self.path = path
        #: The verdict as written; anything else is ``invalidVerdict``.
        self.verdict = verdict
        #: The change items it is given for; ``None``: every change item.
        self.change_items = change_items
        #: Why, in words (carried into ``evaluation.md``).
        self.reason = reason

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        out: dict[str, Any] = {"path": self.path, "verdict": self.verdict}
        if self.change_items is not None:
            out["changeItems"] = self.change_items
        if self.reason is not None:
            out["reason"] = self.reason
        return out


def _get(m: Any, key: str) -> Any:
    return m.get(key) if isinstance(m, dict) else None


def _parse(text: str, invalid: Callable[[str], None]) -> Any:
    """The value of the YAML *text*; *invalid* raises when it does not
    parse."""
    parsed = parse_embedded_yaml(text)
    if parsed.errors:
        # The parser's message is its own and differs between runtimes; the
        # line is the contract.
        line = parsed.errors[0][1]
        invalid("the YAML does not parse" + ("" if line is None else f" at line {line}"))
    return parsed.value


class SpecImpactVerdicts:
    """The change analyst's verdicts (``impact/verdicts.yaml``)."""

    def __init__(self, change_items: list[str], verdicts: list[SpecImpactVerdict]) -> None:
        #: The change items judged, in order.
        self.change_items = change_items
        #: The verdicts, in the file's order.
        self.verdicts = verdicts

    @staticmethod
    def read(text: str) -> "SpecImpactVerdicts":
        """The verdicts of the YAML *text*. Raises a
        :class:`SpecImpactSetRefusal` (``verdictsInvalid``)."""

        def invalid(why: str) -> None:
            raise SpecImpactSetRefusal(
                SpecImpactSetRefusalCode.VERDICTS_INVALID, f"the verdicts do not read: {why}"
            )

        value = _parse(text, invalid)
        if not isinstance(value, dict):
            invalid("the file is no map")

        def strings(v: Any, where: str) -> list[str]:
            if v is None:
                return []
            if not isinstance(v, list) or any(not isinstance(e, str) for e in v):
                invalid(f"{where} is no list of strings")
            return list(v)

        items = strings(_get(value, "changeItems"), "changeItems")
        lst = _get(value, "verdicts")
        if not isinstance(lst, list):
            invalid("verdicts is no list")
        verdicts: list[SpecImpactVerdict] = []
        for i, e in enumerate(lst):
            if (
                not isinstance(e, dict)
                or not isinstance(_get(e, "path"), str)
                or not isinstance(_get(e, "verdict"), str)
            ):
                invalid(f"verdict {i + 1} has no path or no verdict")
            reason = _get(e, "reason")
            if reason is not None and not isinstance(reason, str):
                invalid(f"verdict {i + 1}: reason is no text")
            verdicts.append(
                SpecImpactVerdict(
                    e["path"],
                    e["verdict"],
                    change_items=(
                        None
                        if _get(e, "changeItems") is None
                        else strings(e["changeItems"], f"verdict {i + 1}: changeItems")
                    ),
                    reason=reason,
                )
            )
        return SpecImpactVerdicts(items, verdicts)

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "changeItems": self.change_items,
            "verdicts": [v.to_json() for v in self.verdicts],
        }


class SpecImpactTestMapping:
    """One test of the Phase 5 test mapping and the sections it tests."""

    def __init__(self, test: str, sections: list[str]) -> None:
        #: The test (its name or file).
        self.test = test
        #: The sections it tests: document paths or section ids.
        self.sections = sections


def read_impact_tests_map(text: str) -> list[SpecImpactTestMapping]:
    """The test mapping of the YAML (or JSON) *text* (``tests:`` a list of
    ``{test, sections}``). Raises a :class:`SpecImpactSetRefusal`
    (``testsMapInvalid``)."""

    def invalid(why: str) -> None:
        raise SpecImpactSetRefusal(
            SpecImpactSetRefusalCode.TESTS_MAP_INVALID, f"the test mapping does not read: {why}"
        )

    value = _parse(text, invalid)
    if not isinstance(value, dict) or not isinstance(_get(value, "tests"), list):
        invalid("it has no tests list")
    out: list[SpecImpactTestMapping] = []
    for e in value["tests"]:
        sections = _get(e, "sections")
        if (
            not isinstance(e, dict)
            or not isinstance(_get(e, "test"), str)
            or not isinstance(sections, list)
            or any(not isinstance(s, str) for s in sections)
        ):
            invalid("a test has no name or no list of sections")
        out.append(SpecImpactTestMapping(e["test"], list(sections)))
    return out


class SpecImpactFindingCode:
    """What is wrong with the verdicts against the walk."""

    #: A section of the walk without a verdict for a change item.
    MISSING_VERDICT = "missingVerdict"
    #: A verdict on a path the walk does not hold.
    UNKNOWN_PATH = "unknownPath"
    #: A verdict that is none of ``affected``, ``needed``, ``unaffected``.
    INVALID_VERDICT = "invalidVerdict"
    #: A verdict naming a change item the file does not judge.
    UNKNOWN_CHANGE_ITEM = "unknownChangeItem"
    #: Two verdicts on one path for one change item.
    DUPLICATE_VERDICT = "duplicateVerdict"
    #: No change item is judged.
    NO_CHANGE_ITEMS = "noChangeItems"

    VALUES = (
        "missingVerdict",
        "unknownPath",
        "invalidVerdict",
        "unknownChangeItem",
        "duplicateVerdict",
        "noChangeItems",
    )


class SpecImpactFinding:
    """One finding of :func:`impact_set`: the set is not written while there
    is one."""

    def __init__(self, code: str, path: Optional[str], change_items: list[str], message: str) -> None:
        self.code = code
        self.path = path
        self.change_items = change_items
        self.message = message

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {
            "code": self.code,
            "path": self.path,
            "changeItems": self.change_items,
            "message": self.message,
        }


class SpecImpactSet:
    """What :func:`impact_set` answers."""

    def __init__(self, findings: list[SpecImpactFinding], data: Optional[dict[str, Any]]) -> None:
        #: The findings; the set is written only without any.
        self.findings = findings
        #: The impact set (the file's value); ``None`` with findings.
        self.data = data

    def to_json(self) -> dict[str, Any]:
        """The canonical JSON form."""
        return {"findings": [f.to_json() for f in self.findings], "set": self.data}


def _covers(section: str, path: str) -> bool:
    """Whether the path *section* holds *path*: the path itself, a path below
    it, or (a list) one of its items and below."""
    if path == section or path.startswith(f"{section}/"):
        return True
    if not path.startswith(f"{section}-"):
        return False
    k = len(section) + 1
    start = k
    while k < len(path) and "0" <= path[k] <= "9":
        k += 1
    return k > start and (k == len(path) or path[k] == "/")


def code_specs_ir_document(area: Any) -> str:
    """The IR document of *area*: ``<CE-CODE>_<canonical id in snake
    case>.ir.yaml`` (``CE-DB_data_access.ir.yaml``)."""
    snake = re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", area.canonical_id).lower()
    return f"{area.code}_{snake}.ir.yaml"


class _Row:
    def __init__(self, row: Any, root: str) -> None:
        self.row = row
        self.root = root
        self.verdicts: dict[str, str] = {}

    @property
    def own_id(self) -> str:
        return self.row.chain.split(" > ")[-1]

    @property
    def identified(self) -> bool:
        return self.row.kind in (SpecImpactRowKind.ITEM, SpecImpactRowKind.ROOT)

    def items_with(self, kind: str, order: list[str]) -> list[str]:
        return [i for i in order if self.verdicts.get(i) == kind]


def _js(v: Any) -> str:
    """*v* as a JavaScript template literal writes it."""
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "true" if v else "false"
    return str(v)


def impact_set(
    *,
    walk: list[Any],
    verdicts: SpecImpactVerdicts,
    catalog: Any,
    extracts: Optional[list[Any]] = None,
    backlinks: Optional[dict[str, Any]] = None,
    tests: Optional[list[SpecImpactTestMapping]] = None,
    product: Optional[str] = None,
    version: Optional[str] = None,
) -> SpecImpactSet:
    """The impact set of *walk* under *verdicts*: the verdicts checked
    against the walk, the sections written and relied on, the CodeSpecs areas,
    the mapped tests, the citing code, per change item the same, and the size
    measure (``measure``). With any finding nothing else is answered."""
    findings: list[SpecImpactFinding] = []
    rows: list[_Row] = []
    for w in walk:
        for r in w.rows:
            rows.append(_Row(r, w.section_id))
    paths = {r.row.path for r in rows}

    # 1. The verdicts.
    items = list(verdicts.change_items)
    if not items:
        for v in verdicts.verdicts:
            for i in v.change_items or []:
                if i not in items:
                    items.append(i)
    if not items:
        findings.append(
            SpecImpactFinding(
                SpecImpactFindingCode.NO_CHANGE_ITEMS, None, [], "the verdicts judge no change item"
            )
        )
    valid: list[tuple[SpecImpactVerdict, str, list[str]]] = []
    seen: dict[str, set[str]] = {}
    for v in verdicts.verdicts:
        kind = v.verdict if v.verdict in SpecImpactVerdictKind.VALUES else None
        its = v.change_items if v.change_items is not None else items
        ok = True
        if v.path not in paths:
            findings.append(
                SpecImpactFinding(
                    SpecImpactFindingCode.UNKNOWN_PATH, v.path, its, f"the walk holds no section {v.path}"
                )
            )
            ok = False
        if kind is None:
            findings.append(
                SpecImpactFinding(
                    SpecImpactFindingCode.INVALID_VERDICT,
                    v.path,
                    its,
                    f'"{v.verdict}" is none of affected, needed, unaffected',
                )
            )
            ok = False
        unknown = [i for i in its if i not in items]
        if unknown:
            findings.append(
                SpecImpactFinding(
                    SpecImpactFindingCode.UNKNOWN_CHANGE_ITEM,
                    v.path,
                    unknown,
                    f"the verdict on {v.path} names {', '.join(unknown)}, which the "
                    "file does not judge",
                )
            )
            ok = False
        before = seen.setdefault(v.path, set())
        twice = [i for i in its if i in before]
        before.update(its)
        if twice:
            findings.append(
                SpecImpactFinding(
                    SpecImpactFindingCode.DUPLICATE_VERDICT,
                    v.path,
                    twice,
                    f"{v.path} has two verdicts for {', '.join(twice)}",
                )
            )
            ok = False
        if ok:
            valid.append((v, kind, its))

    missing: list[str] = []
    for r in rows:
        lacking: list[str] = []
        for i in items:
            best = None
            for e in valid:
                if i not in e[2] or not _covers(e[0].path, r.row.path):
                    continue
                if best is None or len(e[0].path) > len(best[0].path):
                    best = e
            if best is None:
                lacking.append(i)
            else:
                r.verdicts[i] = best[1]
        if not lacking or any(_covers(m, r.row.path) for m in missing):
            continue
        missing.append(r.row.path)
        findings.append(
            SpecImpactFinding(
                SpecImpactFindingCode.MISSING_VERDICT,
                r.row.path,
                lacking,
                f"{r.row.path} and the sections below it have no verdict for {', '.join(lacking)}",
            )
        )
    if findings:
        return SpecImpactSet(findings, None)

    # 2. Written and relied on.
    A = SpecImpactVerdictKind.AFFECTED
    N = SpecImpactVerdictKind.NEEDED
    written = [r for r in rows if r.items_with(A, items)]
    relied = [r for r in rows if not r.items_with(A, items) and r.items_with(N, items)]
    scoped: dict[str, _Row] = {}
    for r in written + relied:
        scoped[r.row.path] = r

    def row_items(r: _Row) -> list[str]:
        w = r.items_with(A, items)
        return w if w else r.items_with(N, items)

    def row_json(r: _Row) -> dict[str, Any]:
        return {
            "path": r.row.path,
            "root": r.root,
            "chain": r.row.chain,
            "kind": r.row.kind,
            "routing": r.row.routing,
            "routingValues": r.row.routing_values,
            "changeItems": row_items(r),
        }

    by_path: dict[str, _Row] = {}
    for r in rows:
        by_path[r.row.path] = r

    def section_of(path: str) -> Optional[_Row]:
        p = path
        while True:
            r = by_path.get(p)
            if r is not None:
                return r
            slash = p.rfind("/")
            if slash <= 0:
                return None
            p = p[:slash]

    # 3. Areas.
    area_rows: dict[str, list[_Row]] = {}

    def area_hit(code: str, r: _Row) -> None:
        lst = area_rows.setdefault(code, [])
        if r not in lst:
            lst.append(r)

    for r in scoped.values():
        if r.row.routing != "feedsCode":
            continue
        for part in r.row.routing_values:
            for a in catalog.areas:
                if a.part == part:
                    area_hit(a.code, r)
    entry_rows: list[tuple[Any, _Row]] = []
    for x in extracts or []:
        for e in x.entries:
            r = section_of(e.path)
            if r is None:
                continue
            entry_rows.append((e, r))
            if r.row.path in scoped:
                area_hit(x.area.code, r)

    def paths_of(hit: list[_Row], among: list[_Row]) -> list[str]:
        return [r.row.path for r in among if r in hit]

    def items_of(hit: list[_Row]) -> list[str]:
        return [i for i in items if any(i in row_items(r) for r in hit)]

    areas: list[dict[str, Any]] = []
    for a in catalog.areas:
        hit = area_rows.get(a.code)
        if hit is None:
            continue
        areas.append(
            {
                "area": a.code,
                "part": a.part,
                "ir": f"irspecs/{code_specs_ir_document(a)}",
                "written": paths_of(hit, written),
                "reliedOn": paths_of(hit, relied),
                "changeItems": items_of(hit),
            }
        )

    # 4. Tests.
    test_list: list[dict[str, Any]] = []
    test_rows: dict[str, list[_Row]] = {}
    for t in tests or []:
        hit = [
            r
            for r in scoped.values()
            if any(_covers(s, r.row.path) or (r.identified and r.own_id == s) for s in t.sections)
        ]
        if not hit:
            continue
        test_rows[t.test] = hit
        test_list.append(
            {
                "test": t.test,
                "written": paths_of(hit, written),
                "reliedOn": paths_of(hit, relied),
                "changeItems": items_of(hit),
            }
        )

    # 5. Code.
    code_list: list[dict[str, Any]] = []
    code_rows: dict[str, list[_Row]] = {}
    declarations = _get(backlinks, "declarations")
    for d in declarations if isinstance(declarations, list) else []:
        raw_tokens = _get(d, "tokens")
        tokens = [_js(t) for t in (raw_tokens if isinstance(raw_tokens, list) else [])]
        hit: list[_Row] = []
        for e, r in entry_rows:
            if r.row.path not in scoped or r in hit:
                continue
            if e.section_id in tokens or (e.instance_id is not None and e.instance_id in tokens):
                hit.append(r)
        for r in scoped.values():
            if r.identified and r.own_id in tokens and r not in hit:
                hit.append(r)
        if not hit:
            continue
        place = f"{_js(_get(d, 'file'))}:{_js(_get(d, 'line'))}"
        code_rows[place] = hit
        code_list.append(
            {
                "locus": _get(d, "locus"),
                "package": _get(d, "package"),
                "name": _get(d, "name"),
                "file": _get(d, "file"),
                "line": _get(d, "line"),
                "written": paths_of(hit, written),
                "reliedOn": paths_of(hit, relied),
                "changeItems": items_of(hit),
            }
        )

    # 6. Per change item.
    by_item: dict[str, Any] = {}
    for i in items:

        def has(r: _Row, k: str, i: str = i) -> bool:
            return r.verdicts.get(i) == k

        def touches(hit: list[_Row], has: Callable[[_Row, str], bool] = has) -> bool:
            return any(has(r, A) or has(r, N) for r in hit)

        by_item[i] = {
            "written": [r.row.path for r in rows if has(r, A)],
            "reliedOn": [r.row.path for r in rows if has(r, N)],
            "areas": [
                a.code
                for a in catalog.areas
                if area_rows.get(a.code) is not None and touches(area_rows[a.code])
            ],
            "tests": [k for k, v in test_rows.items() if touches(v)],
            "code": [k for k, v in code_rows.items() if touches(v)],
        }

    # 7. The size measure.
    subtrees: list[str] = []
    for v, kind, _ in valid:
        if kind == A and v.path not in subtrees:
            subtrees.append(v.path)
    absent = {w.section_id for w in walk if not w.present}
    documents: list[str] = []
    for r in written:
        if r.root not in documents:
            documents.append(r.root)

    notes: list[str] = []
    if extracts is None:
        notes.append("no CodeSpecs extracts: the areas come from the walk's routing only")
    if tests is None:
        notes.append("no test mapping: the tests are left empty")
    if backlinks is None:
        notes.append("no back-link index: the code is left empty")

    return SpecImpactSet(
        [],
        {
            "format": K_IMPACT_SET_FORMAT,
            "formatVersion": K_IMPACT_SET_FORMAT_VERSION,
            "product": product,
            "version": version,
            "changeItems": items,
            "written": [row_json(r) for r in written],
            "reliedOn": [row_json(r) for r in relied],
            "areas": areas,
            "tests": test_list,
            "code": code_list,
            "byChangeItem": by_item,
            "measure": {
                "subtrees": len(subtrees),
                "subtreePaths": subtrees,
                "sections": len(written),
                "documents": documents,
                "newDocuments": [d for d in documents if d in absent],
            },
            "notes": notes,
        },
    )


def impact_evaluation_markdown(
    verdicts: SpecImpactVerdicts,
    set_: SpecImpactSet,
    *,
    product: Optional[str] = None,
    version: Optional[str] = None,
) -> str:
    """``impact/evaluation.md``, generated from the verdicts and the set
    computed from them: the verdicts with their reasons, then per change item
    what it writes and relies on and the size measure, and the findings when
    there are any."""

    def cell(s: str) -> str:
        return s.replace("|", "\\|").replace("\n", " ")

    b: list[str] = []

    def w(line: str = "") -> None:
        b.append(line)
        b.append("\n")

    w("# Impact Evaluation")
    w()
    w(
        "Generated from `impact/verdicts.yaml`; edit the verdicts, not this part. "
        "The evaluation of record follows it."
    )
    w()
    if product is not None or version is not None:
        w(f"Release: {product or ''} {version or ''}".rstrip())
    data = set_.data
    items = verdicts.change_items if data is None else data["changeItems"]
    w(f"Change items: {'-' if not items else ', '.join(items)}")
    w()
    w("## Verdicts")
    w()
    w("| Path | Verdict | Change items | Reason |")
    w("| --- | --- | --- | --- |")
    for v in verdicts.verdicts:
        w(
            spec_markdown_table_row(
                [
                    f"`{cell(v.path)}`",
                    cell(v.verdict),
                    ", ".join(v.change_items if v.change_items is not None else items),
                    cell(v.reason or ""),
                ]
            )
        )
    if data is None:
        w()
        w("## Findings")
        w()
        w("The impact set is not written until these are resolved.")
        w()
        for f in set_.findings:
            w(f"- `{f.code}`: {f.message}")
        return "".join(b)
    by_item = data["byChangeItem"]
    w()
    w("## Per Change Item")
    for i in items:
        e = by_item[i]

        def lst(k: str, e: Any = e) -> str:
            v = e[k]
            return "-" if not v else ", ".join(v)

        w()
        w(f"### {i}")
        w()
        w(f"- Written: {len(e['written'])} section(s)")
        w(f"- Relied on: {len(e['reliedOn'])} section(s)")
        w(f"- CodeSpecs areas: {lst('areas')}")
        w(f"- Tests: {lst('tests')}")
        w(f"- Code: {lst('code')}")
    measure = data["measure"]

    def names(k: str) -> str:
        v = measure[k]
        return "none" if not v else ", ".join(v)

    w()
    w("## Size Measure")
    w()
    w(f"- Subtrees written: {measure['subtrees']} (the `affected` verdicts)")
    w(f"- Sections written: {measure['sections']}")
    w(f"- Documents written: {names('documents')}")
    w(f"- New documents: {names('newDocuments')}")
    notes = data["notes"]
    if notes:
        w()
        w("## Notes")
        w()
        for note in notes:
            w(f"- {note}")
    return "".join(b)
