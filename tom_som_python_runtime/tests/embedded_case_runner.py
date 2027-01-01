#!/usr/bin/env python3
"""The embedded-sections tier of the conformance corpus (SOM §11.3 rule 7,
SOM §12.3 rule 8): ``tom_som_conformance/corpus/embedded_cases.json``, its
model ``embedded.meta.json``, its schemas (``embedded_schemas/``, the override
folder of every case, and ``embedded_override/``, one case's), replayed as the
Dart reference (``tom_som_dart_runtime/test/embedded_case_runner.dart``)
replays them: every case's outcome against its ``expect`` (key order aside),
and the log of the outcomes — ``golden/embedded/python.log`` — against the
committed file and byte for byte against ``golden/embedded/dart.log``.

``UPDATE_EMBEDDED=1`` rewrites ``python.log`` from the outcomes.

The case file is read with :func:`json.loads`, every JSON object a ``dict``
in its written order: a value's key order is part of what the canonical
writing is checked against.

Run alone with ``python3 tests/embedded_case_runner.py``; the conformance
runner runs it as one of its tiers (:func:`run_embedded_tier`).
"""

from __future__ import annotations

import json
import os
import sys
from typing import Any, Callable

_HERE = os.path.dirname(os.path.abspath(__file__))
_PKG_ROOT = os.path.dirname(_HERE)  # tom_som_python_runtime
_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN_DIR = os.path.join(_CONFORMANCE, "golden", "embedded")

if _PKG_ROOT not in sys.path:
    sys.path.insert(0, _PKG_ROOT)

from tom_som_runtime import (  # noqa: E402
    DocSpecsSchema,
    DocSpecsValidator,
    SpecDocument,
    SpecDocumentMarkdown,
    SpecEmbeddedBinding,
    SpecEmbeddedContent,
    SpecEmbeddedException,
    SpecModel,
    SpecReviewAnnotations,
    SpecSchemaResolver,
    build_som_meta_tree,
    check_embedded_yaml,
    embedded,
    embedded_entry,
    embedded_schema_view,
    parse_embedded_yaml,
    set_embedded,
    validate_document,
    write_embedded_yaml,
    yaml_decode,
    yaml_encode,
)
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402

#: The log format version.
_LOG_FORMAT = 1

_PARSER_PREFIX = "the YAML does not parse: "

Check = Callable[..., None]


def _resolver(c: dict, ctx: dict) -> SpecSchemaResolver:
    own = c.get("overrideDirs")
    dirs = own if isinstance(own, list) else ctx["overrideDirs"]
    return SpecSchemaResolver(
        override_dirs=[f"{ctx['corpusDir']}/{d}" for d in dirs],
        base_dir=ctx["corpusDir"],
    )


def _content(j: dict) -> SpecEmbeddedContent:
    return SpecEmbeddedContent(
        media_type=j.get("mediaType"),
        schema=j.get("schema"),
        shape=j.get("shape") or "value",
        item_key=j.get("itemKey"),
    )


def _message(m: str) -> Any:
    return None if m.startswith(_PARSER_PREFIX) else m


def _finding(f: Any) -> dict:
    return {"code": f.code, "line": f.line, "message": _message(f.message)}


def _content_of(doc: SpecDocument) -> dict:
    return {p: doc.content(p) for p in sorted(doc.content_paths)}


def _relative(file: str, directory: str) -> str:
    base = os.path.abspath(directory) + os.sep
    absolute = os.path.abspath(file)
    if absolute.startswith(base):
        return absolute[len(base):].replace(os.sep, "/")
    return absolute


def run_embedded_case(c: dict, ctx: dict) -> dict:
    """The outcome of case *c*, in the shape of its ``expect``."""
    resolver = _resolver(c, ctx)

    def stored() -> SpecDocument:
        doc = SpecDocument()
        text = c.get("stored")
        if isinstance(text, str):
            doc.set_content(c["path"], text)
        return doc

    kind = c["kind"]
    if kind == "parse":
        p = parse_embedded_yaml(c["text"])
        out: dict = {"ok": p.ok}
        if p.ok:
            out["value"] = p.value
        if not p.ok:
            out["errors"] = [line for _, line in p.errors]
        out["commentLine"] = p.comment_line
        if c.get("lines") is True and p.ok:
            out["lines"] = dict(p.lines)
        return out
    if kind == "write":
        content_json = c.get("content")
        content = None if content_json is None else _content(content_json)
        value = c.get("value")
        text = write_embedded_yaml(value, embedded_schema_view(content, resolver))
        back = parse_embedded_yaml(text)
        if not back.ok or not _same_json(back.value, value):
            raise ValueError(f"{c['name']}: the written text does not read back")
        return {"text": text}
    if kind == "rewrite":
        content_json = c.get("content")
        content = None if content_json is None else _content(content_json)
        text = c["text"]
        out_text = write_embedded_yaml(
            parse_embedded_yaml(text).value, embedded_schema_view(content, resolver)
        )
        return {"text": out_text, "unchanged": out_text == text}
    if kind == "check":
        first_line = c.get("firstLine")
        return {
            "findings": [
                _finding(f)
                for f in check_embedded_yaml(
                    c["text"],
                    _content(c["content"]),
                    resolver=resolver,
                    section_id=c["sectionId"],
                    first_line=first_line if isinstance(first_line, int) else 1,
                )
            ]
        }
    if kind == "setEmbedded":
        doc = stored()
        p = c["path"]
        try:
            set_embedded(doc, p, c.get("value"), model=ctx["model"], schemas=resolver)
            return {"text": doc.content(p)}
        except SpecEmbeddedException as e:
            return {
                "refused": e.code,
                "findings": [_finding(f) for f in e.findings],
                "stored": doc.content(p),
            }
    if kind == "embedded":
        try:
            return {"value": embedded(stored(), c["path"])}
        except SpecEmbeddedException as e:
            return {"error": e.code}
    if kind == "entry":
        return {"entry": embedded_entry(stored(), c["path"], c["key"], model=ctx["model"])}
    if kind == "validate":
        doc = SpecDocument()
        for p, t in c["content"].items():
            doc.set_content(p, str(t))
        return {
            "errors": [
                {
                    "path": e.path,
                    "code": e.code.value,
                    "line": e.line,
                    "message": _message(e.message),
                    "warning": e.is_warning,
                }
                for e in validate_document(ctx["model"], doc, schemas=resolver)
            ]
        }
    if kind == "yaml":
        tree = build_som_meta_tree(ctx["model"])
        decoded = yaml_decode(c["yaml"], tree, schemas=resolver)
        encoded = yaml_encode(decoded.document, tree, None, None, schemas=resolver)
        return {"content": _content_of(decoded.document), "encoded": encoded}
    if kind == "markdown":
        doc = SpecDocument()
        result = SpecDocumentMarkdown(ctx["model"], doc).parse(c["markdown"])
        doc.apply_markdown_result(result, True)
        return {
            "content": _content_of(doc),
            "exported": SpecDocumentMarkdown(ctx["model"], doc).export_root(
                ctx["model"].roots[0]
            ),
        }
    if kind == "yamlMarkdown":
        tree = build_som_meta_tree(ctx["model"])
        y = c["yaml"]
        first = yaml_decode(y, tree, schemas=resolver)
        markdown = SpecDocumentMarkdown(ctx["model"], first.document).export_root(
            ctx["model"].roots[0]
        )
        back = SpecDocument()
        back.apply_markdown_result(SpecDocumentMarkdown(ctx["model"], back).parse(markdown))
        again = yaml_encode(back, tree, first.model_version, None, schemas=resolver)
        return {"markdown": markdown, "yaml": again, "unchanged": again == y}
    if kind == "docspecs":
        schema = DocSpecsSchema.from_yaml_text(ctx["docSpecsSchema"])
        return {
            "violations": [
                {
                    "rule": v.rule.value,
                    "sectionId": v.section_id,
                    "line": v.line,
                    "message": _message(v.message),
                    "warning": v.is_warning,
                }
                for v in DocSpecsValidator(schema, schemas=resolver).validate_markdown(
                    c["markdown"]
                )
                if v.rule.value.startswith("embedded")
            ]
        }
    if kind == "docspecsSchema":
        try:
            DocSpecsSchema.from_yaml_text(c["schema"])
            return {"error": None}
        except Exception as e:  # noqa: BLE001 - the refusal is the outcome
            return {"error": str(e)}
    if kind == "boundWrite":
        doc = SpecDocument()
        for p, t in c["content"].items():
            doc.set_content(p, str(t))
        doc.embedded_binding = SpecEmbeddedBinding(ctx["model"], schemas=resolver)
        results = []
        for w in c["writes"]:
            p = w["path"]
            try:
                doc.set_content(p, w["text"])
                results.append({"text": doc.content(p)})
            except SpecEmbeddedException as e:
                results.append({"refused": e.code, "message": _message(e.message)})
        return {"results": results}
    if kind == "review":
        doc = SpecDocument()
        for p, t in c["content"].items():
            doc.set_content(p, str(t))
        doc.embedded_binding = SpecEmbeddedBinding(ctx["model"], schemas=resolver)
        review = SpecReviewAnnotations(doc)
        op = c["op"]
        if op == "acceptAll":
            report = review.accept_all_marks()
        elif op == "rejectAll":
            report = review.reject_all_marks()
        else:
            report = review.remove_all_annotations()
        return {
            "applied": [a.path for a in report.applied],
            "refused": [
                {"path": r.path, "code": r.code, "message": r.message}
                for r in report.refused
            ],
            "content": _content_of(doc),
        }
    if kind == "resolve":
        found = resolver.resolve(c["schema"])
        if found is None:
            return {"found": False}
        out = {"found": True, "source": found.source}
        if found.uri.startswith("file:"):
            out["file"] = _relative(found.file, ctx["corpusDir"])
        else:
            out["uri"] = found.uri
        if found.source == "override":
            out["file"] = _relative(found.file, ctx["corpusDir"])
        return out
    raise ValueError(f"unknown case kind {kind}")


def _same_json(a: Any, b: Any) -> bool:
    """JSON equality, key order aside (a number by value, never a bool)."""
    if isinstance(a, bool) or isinstance(b, bool):
        return isinstance(a, bool) and isinstance(b, bool) and a == b
    if isinstance(a, (int, float)) or isinstance(b, (int, float)):
        return isinstance(a, (int, float)) and isinstance(b, (int, float)) and a == b
    if isinstance(a, list) and isinstance(b, list):
        return len(a) == len(b) and all(_same_json(x, y) for x, y in zip(a, b))
    if isinstance(a, dict) and isinstance(b, dict):
        return a.keys() == b.keys() and all(_same_json(a[k], b[k]) for k in a)
    return a == b


# ---------------------------------------------------------------------------
# The log
# ---------------------------------------------------------------------------


def _esc(s: str) -> str:
    """*s* with ``\\``, line feed, carriage return and tab escaped."""
    return (
        s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")
    )


def _dart(v: Any) -> str:
    if isinstance(v, str):
        return v
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, float):
        return json_text(v)
    if v is None:
        return "null"
    return str(v)


def _opt(v: Any) -> str:
    return "-" if v is None else _esc(_dart(v))


def embedded_log(cases: list, outcomes: list) -> str:
    """The log of every case (its kind and name from *cases*, its outcome
    from *outcomes*), as ``embeddedLog`` of the Dart runner writes it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM embedded sections — corpus/embedded_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")
    for i, c in enumerate(cases):
        e = outcomes[i]
        kind = c["kind"]
        w(f"CASE\t{i}\t{kind}\t{c['name']}")

        def findings(tag: str, lst: Any) -> None:
            for f in lst or []:
                code = f.get("code") if f.get("code") is not None else f.get("rule")
                w(f"{tag}\t{_dart(code)}\t{_opt(f.get('line'))}\t{_opt(f.get('message'))}")

        if kind == "parse":
            w(f"OK\t{_dart(e.get('ok'))}")
            if e.get("ok") is True:
                w(f"VALUE\t{json_text(e.get('value'))}")
            for line in e.get("errors") or []:
                w(f"ERROR\t{_opt(line)}")
            w(f"COMMENT\t{_opt(e.get('commentLine'))}")
            if isinstance(e.get("lines"), dict):
                for k, v in e["lines"].items():
                    w(f"LINE\t{'/' if k == '' else k}\t{_dart(v)}")
        elif kind == "write":
            w(f"TEXT\t{_esc(e['text'])}")
        elif kind == "rewrite":
            w(f"TEXT\t{_esc(e['text'])}")
            w(f"UNCHANGED\t{_dart(e['unchanged'])}")
        elif kind == "check":
            findings("F", e.get("findings"))
        elif kind == "setEmbedded":
            if "refused" in e:
                w(f"REFUSED\t{e['refused']}")
                findings("F", e.get("findings"))
                w(f"STORED\t{_opt(e.get('stored'))}")
            else:
                w(f"TEXT\t{_opt(e.get('text'))}")
        elif kind == "embedded":
            if "error" in e:
                w(f"ERROR\t{e['error']}")
            else:
                w(f"VALUE\t{json_text(e.get('value'))}")
        elif kind == "entry":
            w(f"ENTRY\t{json_text(e.get('entry'))}")
        elif kind == "validate":
            for f in e["errors"]:
                w(
                    f"E\t{f['path']}\t{f['code']}\t{_opt(f['line'])}\t"
                    f"{_dart(f['warning'])}\t{_opt(f['message'])}"
                )
        elif kind in ("yaml", "markdown"):
            for k, v in e["content"].items():
                w(f"C\t{k}\t{_esc(_dart(v))}")
            if kind == "yaml":
                w(f"ENCODED\t{_esc(e['encoded'])}")
            else:
                w(f"EXPORTED\t{_esc(e['exported'])}")
        elif kind == "yamlMarkdown":
            w(f"MARKDOWN\t{_esc(e['markdown'])}")
            w(f"YAML\t{_esc(e['yaml'])}")
            w(f"UNCHANGED\t{_dart(e['unchanged'])}")
        elif kind == "docspecs":
            for f in e["violations"]:
                w(
                    f"V\t{f['rule']}\t{_opt(f['sectionId'])}\t{_dart(f['line'])}\t"
                    f"{_dart(f['warning'])}\t{_opt(f['message'])}"
                )
        elif kind == "docspecsSchema":
            w(f"ERROR\t{_opt(e.get('error'))}")
        elif kind == "boundWrite":
            for k, r in enumerate(e["results"]):
                if "refused" in r:
                    w(f"W\t{k}\tREFUSED\t{r['refused']}\t{_opt(r.get('message'))}")
                else:
                    w(f"W\t{k}\tTEXT\t{_opt(r.get('text'))}")
        elif kind == "review":
            for p in e["applied"]:
                w(f"APPLIED\t{p}")
            for r in e["refused"]:
                w(f"REFUSED\t{r['path']}\t{r['code']}\t{_opt(r.get('message'))}")
            for k, v in e["content"].items():
                w(f"C\t{k}\t{_esc(_dart(v))}")
        elif kind == "resolve":
            w(
                f"FOUND\t{_dart(e.get('found'))}\t{_opt(e.get('source'))}\t"
                f"{_opt(e.get('uri'))}\t{_opt(e.get('file'))}"
            )
    return "".join(b)


# ---------------------------------------------------------------------------
# The tier
# ---------------------------------------------------------------------------


def first_diff(actual: str, expected: str) -> str:
    """Where two logs first differ, for the failure message."""
    a = actual.split("\n")
    e = expected.split("\n")
    for i in range(max(len(a), len(e))):
        x = a[i] if i < len(a) else "<EOF>"
        y = e[i] if i < len(e) else "<EOF>"
        if x != y:
            return f"first diff at line {i + 1}: got {json.dumps(x)} want {json.dumps(y)}"
    return ""


def check_log(check: Check, tier: str, golden_dir: str, log: str, env: str) -> None:
    """Writes ``python.log`` when *env* is ``1``, then checks *log* against
    the committed ``python.log`` and, byte for byte, against ``dart.log``."""
    own_path = os.path.join(golden_dir, "python.log")
    if os.environ.get(env) == "1":
        os.makedirs(golden_dir, exist_ok=True)
        with open(own_path, "w", encoding="utf-8", newline="") as fh:
            fh.write(log)
    own = None
    if os.path.exists(own_path):
        with open(own_path, encoding="utf-8", newline="") as fh:
            own = fh.read()
    check(
        f"{tier}.log == golden/{tier}/python.log",
        own == log,
        f"python.log is missing ({env}=1 writes it)" if own is None else first_diff(log, own),
    )
    with open(os.path.join(golden_dir, "dart.log"), encoding="utf-8", newline="") as fh:
        dart = fh.read()
    check(f"{tier}.log == golden/{tier}/dart.log", log == dart, first_diff(log, dart))


def run_embedded_tier(check: Check) -> None:
    """Replays ``embedded_cases.json``: each case against its ``expect``, the
    log against ``golden/embedded/python.log`` (rewritten with
    ``UPDATE_EMBEDDED=1``) and against ``golden/embedded/dart.log``. *check*
    records each verdict."""
    with open(os.path.join(_CORPUS, "embedded_cases.json"), encoding="utf-8") as fh:
        file = json.load(fh)
    with open(os.path.join(_CORPUS, file["model"]), encoding="utf-8") as fh:
        meta = json.load(fh)
    ctx = {
        "corpusDir": _CORPUS,
        "model": SpecModel.from_json(meta),
        "overrideDirs": file["overrideDirs"],
        "docSpecsSchema": file["docspecsSchema"],
    }
    cases = file["cases"]
    outcomes: list = []
    for c in cases:
        name = f"embedded.{c['name']}"
        try:
            outcome = run_embedded_case(c, ctx)
        except Exception as e:  # noqa: BLE001 - reported as a failure
            import traceback

            check(name, False, f"threw {type(e).__name__}: {e}\n{traceback.format_exc()}")
            outcome = {}
        outcomes.append(outcome)
        if outcome:
            check(
                name,
                _same_json(outcome, c["expect"]),
                f"got {json_text(outcome)} want {json_text(c['expect'])}",
            )
    check_log(check, "embedded", _GOLDEN_DIR, embedded_log(cases, outcomes), "UPDATE_EMBEDDED")


def run_standalone(tier: Callable[[Check], None], what: str) -> int:
    """Runs *tier* alone, printing the verdict; 0 when every check passed."""
    passed = 0
    failed: list[str] = []

    def check(name: str, ok: bool, detail: str = "") -> None:
        nonlocal passed
        if ok:
            passed += 1
        else:
            failed.append(f"{name}: {detail}" if detail else name)

    tier(check)
    if failed:
        print(f"FAIL: {len(failed)}/{passed + len(failed)} checks failed")
        for f in failed:
            print(f"  - {f}")
        return 1
    print(f"OK: {passed} {what} checks passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_embedded_tier, "embedded"))
