#!/usr/bin/env python3
"""Tests for the DocSpecs-conform Markdown codec (``spec_document_markdown.py``,
SOM §11) — a port of the Dart reference suite
``tom_som_dart_runtime/test/spec_document_markdown_test.dart``.

The generated ``*.md`` is a genuine DocSpecs document: line 1 is the
``<!-- docspec: <schema-id>/<version> -->`` declaration, every populated
section is a heading of the form
``## <!--[SECTION-ID]--> <a id="SECTION-ID"></a> Title``, content sections are
normal markdown text (no fences), ``@Form`` sections are written as
``| TomSpecField | Value |`` tables (a value no cell holds as a ``Field:``
paragraph), and a list emits its ``-LST`` container heading with the numbered
items one level deeper.

Run with: ``python3 tests/spec_document_markdown_test.py``. Exit code 0 == green.
"""

from __future__ import annotations

import os
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
_PKG_ROOT = os.path.dirname(_HERE)

sys.path.insert(0, _PKG_ROOT)

from tom_som_runtime import (  # noqa: E402
    SpecDocument,
    SpecDocumentMarkdown,
    SpecMarkdownRejectReason,
    SpecModel,
)

_passed = 0
_failed: list[str] = []


def _check(name: str, condition: bool, detail: str = "") -> None:
    global _passed
    if condition:
        _passed += 1
    else:
        _failed.append(f"{name}{(': ' + detail) if detail else ''}")


def _sample_json() -> dict:
    """A class graph covering content, enum, ``@Form``, a complex sub-section
    and a list of complex items, so the round-trip exercises every store."""
    return {
        "roots": [
            {
                "type": "DemoDoc",
                "title": "Demo Document",
                "sectionId": "D00",
                "description": "A demo document.",
            },
        ],
        "classes": {
            "DemoDoc": {
                "name": "DemoDoc",
                "sectionId": "D00",
                "fields": [
                    {"name": "overview", "kind": "content", "sectionId": "D00-OVR"},
                    {
                        "name": "status",
                        "kind": "enum",
                        "sectionId": "D00-ST",
                        "enumValues": ["draft", "final"],
                    },
                    {
                        "name": "header",
                        "kind": "form",
                        "sectionId": "D00-HDR",
                        "formFields": [
                            {"name": "author", "label": "Author", "type": "String"},
                            {"name": "reviewer", "label": "Reviewer", "type": "String"},
                        ],
                    },
                    {
                        "name": "meta",
                        "kind": "complex",
                        "type": "DemoMeta",
                        "sectionId": "D00-MET",
                    },
                    {
                        "name": "items",
                        "kind": "list",
                        "elementType": "DemoItem",
                        "elementIsComplex": True,
                        "sectionId": "D00-ITM",
                    },
                ],
            },
            "DemoMeta": {
                "name": "DemoMeta",
                "sectionId": "D00-MET",
                "fields": [
                    {"name": "note", "kind": "content", "sectionId": "D00-MET-NOTE"},
                ],
            },
            "DemoItem": {
                "name": "DemoItem",
                "fields": [
                    {"name": "label", "kind": "content", "sectionId": "D01-LBL"},
                    {"name": "body", "kind": "content", "sectionId": "D01-BODY"},
                ],
            },
        },
    }


# A d4rt-flutter body that is multi-line and embeds a run of three backticks
# mid-line — must pass through the plain-text body verbatim.
_D4RT_BODY = (
    "Column(\n"
    "  children: [\n"
    '    Text("hi"),\n'
    "  ],\n"
    ") // not a fence: ``` still inside the body"
)

# Content that exercises embedded markdown formatting: emphasis, a bullet
# list, a fenced code block containing heading-like lines, and a leading `#`
# line at column 0 (which the emitter escapes as `\#`).
_RICH_MARKDOWN = (
    "Intro with **bold** and *italic*.\n"
    "\n"
    "- first bullet\n"
    "- second bullet\n"
    "\n"
    "```dart\n"
    "# not a heading — shielded by the fence\n"
    "## also shielded\n"
    "void main() {}\n"
    "```\n"
    "\n"
    "# looks like a heading at column 0\n"
    "trailing paragraph"
)


def _model() -> SpecModel:
    return SpecModel.from_json(_sample_json())


def _populated() -> SpecDocument:
    doc = SpecDocument()
    doc.set_content("D00/D00-OVR", "An overview paragraph.\nWith two lines.")
    doc.set_content("D00/D00-ST", "final")
    doc.set_form_field("D00/D00-HDR", "author", "Ada Lovelace")
    doc.set_content("D00/D00-MET/D00-MET-NOTE", "A note.")
    item = doc.add_list_item("D00/D00-ITM")
    doc.set_content(f"{item}/D01-LBL", "First item")
    doc.set_content(f"{item}/D01-BODY", _D4RT_BODY)
    item2 = doc.add_list_item("D00/D00-ITM")
    doc.set_content(f"{item2}/D01-LBL", "Second item")
    return doc


def _export(doc: SpecDocument) -> str:
    model = _model()
    return SpecDocumentMarkdown(model, doc).export_root(model.roots[0])


def _reload(md: str):
    """Parses *md* into a fresh document via the staged-values report."""
    target = SpecDocument()
    report = SpecDocumentMarkdown(_model(), target).parse(md)
    target.load_json({
        "content": report.content,
        "forms": report.forms,
        "lists": report.lists,
    })
    return target, report


def _parse(md: str):
    return SpecDocumentMarkdown(_model(), SpecDocument()).parse(md)


def _raises(fn, exc_type, contains: str = "") -> bool:
    try:
        fn()
        return False
    except exc_type as e:
        return contains in str(e)
    except Exception:
        return False


# --- export — DocSpecs format (SOM §11) -------------------------------------


def test_export_format() -> None:
    md = _export(_populated())
    first = md.split("\n")[0]
    _check("export.docspec.prefix",
           first.startswith("<!-- docspec: demo-document/"), first)
    _check("export.docspec.suffix", first.endswith("-->"), first)

    _check("export.heading.root", '# <!--[D00]--> <a id="D00"></a> Demo Document' in md)
    _check("export.heading.overview", '## <!--[D00-OVR]--> <a id="D00-OVR"></a> Overview' in md)
    _check("export.heading.status", '## <!--[D00-ST]--> <a id="D00-ST"></a> Status' in md)
    _check("export.heading.header", '## <!--[D00-HDR]--> <a id="D00-HDR"></a> Header' in md)
    _check("export.heading.meta", '## <!--[D00-MET]--> <a id="D00-MET"></a> Meta' in md)
    _check("export.heading.note", '### <!--[D00-MET-NOTE]--> <a id="D00-MET-NOTE"></a> Note' in md)

    _check("export.content.plain",
           "An overview paragraph.\nWith two lines." in md)
    _check("export.content.noFence",
           not any(l.startswith("```") for l in md.split("\n")))
    _check("export.content.noFieldAnchor", "<!-- field:" not in md)
    _check("export.content.noPathHeading", "D00/D00-OVR" not in md)

    _check("export.form.sparse.author", "| Author | Ada Lovelace |" in md)
    _check("export.form.sparse.noReviewer", "Reviewer" not in md)

    # The list container heads (SOM §11.2): `D00-ITM` at the owner's child
    # level, its numbered items one level below it, item fields one deeper.
    _check("export.item.container", '## <!--[D00-ITM]--> <a id="D00-ITM"></a> Items' in md)
    _check("export.item.1", '### <!--[items-1]--> <a id="items-1"></a> Demo Item 1' in md)
    _check("export.item.2", '### <!--[items-2]--> <a id="items-2"></a> Demo Item 2' in md)
    # Below a list item the anchor is qualified (SOM §11.2).
    _check("export.item.label",
           '#### <!--[D01-LBL]--> <a id="items-1/D01-LBL"></a> Label' in md)
    _check("export.item2.label",
           '#### <!--[D01-LBL]--> <a id="items-2/D01-LBL"></a> Label' in md)

    _check("export.noSchemaDescription", "A demo document." not in md)

    # A rendition declares its lint scope after the header, and parse skips
    # it (SOM §11.1).
    _check("export.lintScope.line2",
           md.split("\n")[1] == SpecDocumentMarkdown.lint_scope_comment,
           md.split("\n")[1])
    _check("export.lintScope.parseSkips", _parse(md).rejections == [],
           repr(_parse(md).rejections))

    # A rendition ends in one newline (MD012).
    _check("export.endsInOneNewline",
           md.endswith("\n") and not md.endswith("\n\n"))


def test_export_stored_item_id() -> None:
    doc = SpecDocument()
    item = doc.add_list_item("D00/D00-ITM", section_id="D01-CUSTOM")
    doc.set_content(f"{item}/D01-LBL", "Custom-id item")
    md = _export(doc)
    # som_multiplatform_spec_model.md §11.5: the stored id
    # (`D01-CUSTOM` — an override, or equally an AA1 generated id) is the md
    # heading id; the anonymous positional id is only the fallback for items
    # WITHOUT a stored id.
    _check("export.storedId.container", '## <!--[D00-ITM]--> <a id="D00-ITM"></a> Items' in md, md)
    _check("export.storedId.stored",
           '### <!--[D01-CUSTOM]--> <a id="D01-CUSTOM"></a> Demo Item 1' in md, md)
    _check("export.storedId.noPositional", "items-1" not in md, md)


def test_export_unterminated_fence_throws() -> None:
    doc = SpecDocument()
    doc.set_content("D00/D00-OVR", "before\n```dart\nnever closed")
    _check("export.untermFence.raises",
           _raises(lambda: _export(doc), ValueError, "unterminated"))


def test_export_undeclared_form_field_throws() -> None:
    """SOM §9, "Form-field order": md refuses an undeclared stored field, as
    yaml does (SOM §12.8). Omitting it would lose a stored value in a file that
    looks complete — the silent drop the codecs must never do."""
    doc = _populated()
    doc.set_form_field("D00/D00-HDR", "stale", "x")
    _check("export.undeclaredField.raises",
           _raises(lambda: _export(doc), ValueError, "stale"))
    _check("export.undeclaredField.namesPath",
           _raises(lambda: _export(doc), ValueError, "D00/D00-HDR"))

    # The check has to run even when the form has nothing else, or the whole
    # section is skipped before the check is reached and the drop is silent
    # again.
    only = SpecDocument()
    only.set_content("D00/D00-OVR", "An overview paragraph.")
    only.set_form_field("D00/D00-HDR", "stale", "x")
    _check("export.undeclaredFieldOnly.raises",
           _raises(lambda: _export(only), ValueError, "stale"))

    # Sorted, so the reported name is the same in all nine runtimes.
    two = _populated()
    two.set_form_field("D00/D00-HDR", "zulu", "z")
    two.set_form_field("D00/D00-HDR", "alpha", "a")
    _check("export.undeclaredField.sortedFirst",
           _raises(lambda: _export(two), ValueError, "alpha"))


# --- SpecDocument.to_markdown (one-line export, SOM §21) --------------------


def test_to_markdown() -> None:
    model = _model()
    doc = _populated()
    one_liner = doc.to_markdown(model, root_type="DemoDoc")
    explicit = SpecDocumentMarkdown(model, doc).export_root(
        model.root_by_type("DemoDoc")
    )
    _check("toMarkdown.explicitRoot", one_liner == explicit)
    _check("toMarkdown.defaultRoot",
           doc.to_markdown(model) == doc.to_markdown(model, root_type="DemoDoc"))
    _check("toMarkdown.emptyThrows",
           _raises(lambda: SpecDocument().to_markdown(model), RuntimeError,
                   "no populated root"))

    two_model = SpecModel.from_json({
        "roots": [
            {"type": "Alpha", "title": "Alpha Doc", "sectionId": "A00"},
            {"type": "Beta", "title": "Beta Doc", "sectionId": "B00"},
        ],
        "classes": {
            "Alpha": {
                "name": "Alpha",
                "sectionId": "A00",
                "fields": [
                    {"name": "overview", "kind": "content", "sectionId": "A00-OVR"},
                ],
            },
            "Beta": {
                "name": "Beta",
                "sectionId": "B00",
                "fields": [
                    {"name": "overview", "kind": "content", "sectionId": "B00-OVR"},
                ],
            },
        },
    })
    doc2 = SpecDocument()
    doc2.set_content("A00/A00-OVR", "a")
    doc2.set_content("B00/B00-OVR", "b")
    _check("toMarkdown.twoRootsThrows.alpha",
           _raises(lambda: doc2.to_markdown(two_model), RuntimeError, "Alpha"))
    _check("toMarkdown.twoRootsThrows.beta",
           _raises(lambda: doc2.to_markdown(two_model), RuntimeError, "Beta"))


# --- round-trip ---------------------------------------------------------------


def test_round_trip_values() -> None:
    md = _export(_populated())
    target, report = _reload(md)
    _check("roundTrip.clean", report.is_clean,
           "; ".join(str(r) for r in report.rejections))
    _check("roundTrip.overview",
           target.content("D00/D00-OVR")
           == "An overview paragraph.\nWith two lines.")
    _check("roundTrip.status", target.content("D00/D00-ST") == "final")
    _check("roundTrip.author",
           target.form_field("D00/D00-HDR", "author") == "Ada Lovelace")
    _check("roundTrip.note",
           target.content("D00/D00-MET/D00-MET-NOTE") == "A note.")
    items = target.list_items("D00/D00-ITM")
    _check("roundTrip.itemCount", len(items) == 2, str(items))
    if len(items) == 2:
        _check("roundTrip.item1.label",
               target.content(f"{items[0]}/D01-LBL") == "First item")
        # The embedded d4rt body survives verbatim, backticks and all.
        _check("roundTrip.item1.body",
               target.content(f"{items[0]}/D01-BODY") == _D4RT_BODY,
               repr(target.content(f"{items[0]}/D01-BODY")))
        _check("roundTrip.item2.label",
               target.content(f"{items[1]}/D01-LBL") == "Second item")


def test_round_trip_byte_stable() -> None:
    md1 = _export(_populated())
    reloaded, _ = _reload(md1)
    md2 = _export(reloaded)
    _check("roundTrip.byteStable", md2 == md1)


def test_round_trip_rich_markdown() -> None:
    doc = SpecDocument()
    doc.set_content("D00/D00-OVR", _RICH_MARKDOWN)
    md1 = _export(doc)
    # Fence-shielded heading-like lines are NOT escaped; the column-0 `#`
    # line outside the fence IS.
    _check("richMd.fenceShielded",
           "\n# not a heading — shielded by the fence\n" in md1)
    _check("richMd.escapedHeading",
           "\n\\# looks like a heading at column 0\n" in md1)

    reloaded, report = _reload(md1)
    _check("richMd.clean", report.is_clean,
           "; ".join(str(r) for r in report.rejections))
    _check("richMd.value", reloaded.content("D00/D00-OVR") == _RICH_MARKDOWN,
           repr(reloaded.content("D00/D00-OVR")))
    _check("richMd.byteStable", _export(reloaded) == md1)


def test_round_trip_stored_item_id() -> None:
    doc = SpecDocument()
    item = doc.add_list_item("D00/D00-ITM", section_id="D01-CUSTOM")
    doc.set_content(f"{item}/D01-LBL", "Custom-id item")
    md1 = _export(doc)
    # YRD3 (SOM §11.6): the stored id IS surfaced
    # in the item heading and round-trips through md.
    _check("storedId.surfaced", "<!--[D01-CUSTOM]-->" in md1, md1)
    reloaded, report = _reload(md1)
    _check("storedId.clean", report.is_clean,
           "; ".join(str(r) for r in report.rejections))
    items = reloaded.list_items("D00/D00-ITM")
    _check("storedId.itemCount", len(items) == 1, str(items))
    if len(items) == 1:
        # YRD3: the stored id is recovered from the heading.
        _check("storedId.sectionId",
               reloaded.item_section_id(items[0]) == "D01-CUSTOM",
               str(reloaded.item_section_id(items[0])))
        _check("storedId.label",
               reloaded.content(f"{items[0]}/D01-LBL") == "Custom-id item")
    _check("storedId.byteStable", _export(reloaded) == md1)


def test_round_trip_label_shaped_continuation() -> None:
    doc = SpecDocument()
    # A hard break keeps it a paragraph (a wrapped paragraph would be one
    # table cell, SOM §11.4).
    doc.set_form_field(
        "D00/D00-HDR", "author",
        "Ada Lovelace  \nNote: also a mathematician\nplain line",
    )
    md1 = _export(doc)
    # The label-shaped continuation is space-escaped on emit.
    _check("formCont.escaped", "\n Note: also a mathematician\n" in md1, md1)

    reloaded, report = _reload(md1)
    _check("formCont.clean", report.is_clean,
           "; ".join(str(r) for r in report.rejections))
    _check("formCont.value",
           reloaded.form_field("D00/D00-HDR", "author")
           == "Ada Lovelace  \nNote: also a mathematician\nplain line",
           repr(reloaded.form_field("D00/D00-HDR", "author")))
    _check("formCont.byteStable", _export(reloaded) == md1)


# --- the reading view's table layout (SOM §11.4, §11.5) -----------------------


def test_table_header_shaped_line_escaped() -> None:
    # A value line shaped like a layout table header gains one space on emit
    # and loses it on parse: a value is never read as a table.
    value = "Before\n| TomSpecField | Value |\nafter"
    doc = SpecDocument()
    doc.set_content("D00/D00-OVR", value)
    md1 = _export(doc)
    _check("tableHdr.escaped", "\n | TomSpecField | Value |\n" in md1, md1)
    reloaded, report = _reload(md1)
    _check("tableHdr.clean", report.is_clean,
           "; ".join(str(r) for r in report.rejections))
    _check("tableHdr.value", reloaded.content("D00/D00-OVR") == value,
           repr(reloaded.content("D00/D00-OVR")))
    _check("tableHdr.byteStable", _export(reloaded) == md1)


def test_wrapped_paragraph_is_one_cell() -> None:
    # SOM §11.4 rule 13: one paragraph wrapped over lines is one cell, its
    # soft breaks spaces; a block, a hard break or a blank line is no
    # wrapped paragraph.
    j = SpecDocumentMarkdown.wrapped_paragraph_joined
    _check("wrapped.joined", j("one\ntwo\nthree") == "one two three")
    _check("wrapped.oneLine", j("one line") is None)
    _check("wrapped.blankLine", j("one\n\ntwo") is None)
    _check("wrapped.hardBreak", j("one  \ntwo") is None)
    _check("wrapped.backslash", j("one\\\ntwo") is None)
    _check("wrapped.listItem", j("one\n- two") is None)
    _check("wrapped.heading", j("one\n## two") is None)
    _check("wrapped.setext", j("one\n===") is None)
    _check("wrapped.tableRow", j("one\n| two |") is None)
    doc = SpecDocument()
    doc.set_form_field("D00/D00-HDR", "author", "Ada\nLovelace")
    md = _export(doc)
    _check("wrapped.cell", "| Author | Ada Lovelace |\n" in md, md)
    reloaded, report = _reload(md)
    _check("wrapped.clean", report.is_clean,
           "; ".join(str(r) for r in report.rejections))
    _check("wrapped.value",
           reloaded.form_field("D00/D00-HDR", "author") == "Ada Lovelace",
           repr(reloaded.form_field("D00/D00-HDR", "author")))


def test_form_table_parses() -> None:
    md = (
        "<!-- docspec: d00/1 -->\n"
        "# <!--[D00]--> Demo Document\n\n"
        "## <!--[D00-HDR]--> Header\n\n"
        "| TomSpecField | Value |\n"
        "| --- | --- |\n"
        "| Author | Ada Lovelace |\n"
        "| Reviewer | Charles \\| Babbage |\n"
    )
    reloaded, report = _reload(md)
    _check("formTable.clean", report.is_clean,
           "; ".join(str(r) for r in report.rejections))
    _check("formTable.author",
           reloaded.form_field("D00/D00-HDR", "author") == "Ada Lovelace")
    _check("formTable.reviewer",
           reloaded.form_field("D00/D00-HDR", "reviewer") == "Charles | Babbage",
           repr(reloaded.form_field("D00/D00-HDR", "reviewer")))


def test_form_table_rejections() -> None:
    md = (
        "<!-- docspec: d00/1 -->\n"
        "# <!--[D00]--> Demo Document\n\n"
        "## <!--[D00-HDR]--> Header\n\n"
        "| TomSpecField | Value |\n"
        "| --- | --- |\n"
        "| Editor | Nobody |\n"
        "| Author | Ada |\n"
        "| Author | Again |\n"
    )
    report = _parse(md)
    reasons = [r.reason for r in report.rejections]
    _check("formTableRej.reasons",
           reasons == [SpecMarkdownRejectReason.UNKNOWN_FIELD,
                       SpecMarkdownRejectReason.MALFORMED_BLOCK],
           str(reasons))
    _check("formTableRej.firstKept",
           report.forms.get("D00/D00-HDR") == {"author": "Ada"},
           str(report.forms))


# --- a form section's preamble (SOM §11.4 rule 7) -----------------------------


def test_form_preamble_parses() -> None:
    md = (
        "# <!--[D00]--> Demo Document\n\n"
        "## <!--[D00-HDR]--> Header\n\n"
        "prose before any field label\n"
        "Author: Ada Lovelace\n"
    )
    report = _parse(md)
    _check("formPre.clean", report.is_clean,
           "; ".join(str(r) for r in report.rejections))
    _check("formPre.content",
           report.content.get("D00/D00-HDR") == "prose before any field label",
           repr(report.content.get("D00/D00-HDR")))
    _check("formPre.fieldParsed",
           report.forms.get("D00/D00-HDR") == {"author": "Ada Lovelace"},
           str(report.forms))


def test_form_preamble_emits() -> None:
    doc = SpecDocument()
    doc.set_content("D00/D00-HDR", "why this header exists")
    doc.set_form_field("D00/D00-HDR", "author", "Ada Lovelace")
    md = _export(doc)
    _check("formPre.emitOrder",
           "why this header exists\n\n| TomSpecField | Value |\n"
           "| --- | --- |\n| Author | Ada Lovelace |\n" in md, md)


def test_form_preamble_only() -> None:
    doc = SpecDocument()
    doc.set_content("D00/D00-HDR", "nothing filled in yet")
    md1 = _export(doc)
    _check("formPreOnly.heading", "<!--[D00-HDR]-->" in md1, md1)
    _check("formPreOnly.emitted", "nothing filled in yet" in md1, md1)

    reloaded, report = _reload(md1)
    _check("formPreOnly.clean", report.is_clean,
           "; ".join(str(r) for r in report.rejections))
    _check("formPreOnly.value",
           reloaded.content("D00/D00-HDR") == "nothing filled in yet",
           repr(reloaded.content("D00/D00-HDR")))
    _check("formPreOnly.byteStable", _export(reloaded) == md1)


def test_form_preamble_round_trip() -> None:
    doc = SpecDocument()
    doc.set_content("D00/D00-HDR", "first paragraph\n\nsecond paragraph")
    doc.set_form_field("D00/D00-HDR", "author", "Ada Lovelace")
    md1 = _export(doc)
    reloaded, report = _reload(md1)
    _check("formPreRT.clean", report.is_clean,
           "; ".join(str(r) for r in report.rejections))
    _check("formPreRT.content",
           reloaded.content("D00/D00-HDR")
           == "first paragraph\n\nsecond paragraph",
           repr(reloaded.content("D00/D00-HDR")))
    _check("formPreRT.field",
           reloaded.form_field("D00/D00-HDR", "author") == "Ada Lovelace")
    _check("formPreRT.byteStable", _export(reloaded) == md1)


def test_form_preamble_label_shaped() -> None:
    # Without the escape the parser would read `Author: ...` as the first field
    # label and the line would leave the preamble.
    doc = SpecDocument()
    doc.set_content("D00/D00-HDR", "Author: is a field of this form")
    doc.set_form_field("D00/D00-HDR", "author", "Ada Lovelace")
    md1 = _export(doc)
    _check("formPreLbl.escaped",
           "\n Author: is a field of this form\n" in md1, md1)

    reloaded, report = _reload(md1)
    _check("formPreLbl.clean", report.is_clean,
           "; ".join(str(r) for r in report.rejections))
    _check("formPreLbl.content",
           reloaded.content("D00/D00-HDR") == "Author: is a field of this form",
           repr(reloaded.content("D00/D00-HDR")))
    _check("formPreLbl.field",
           reloaded.form_field("D00/D00-HDR", "author") == "Ada Lovelace")
    _check("formPreLbl.byteStable", _export(reloaded) == md1)


# --- parse-rejection protocol (SOM §11.7) -------------------------------------


def test_reject_unknown_section() -> None:
    # The bogus heading is nested under `meta` (which has no list children);
    # directly under the root any unresolved id would be absorbed by the
    # single-list-child fallback as a stored-id item.
    md = (
        "<!-- docspec: demo-document/1.0 -->\n"
        "# <!--[D00]--> Demo Document\n\n"
        "## <!--[D00-OVR]--> Overview\n\n"
        "kept\n\n"
        "## <!--[D00-MET]--> Meta\n\n"
        "### <!--[D00-NOPE]--> Bogus\n\n"
        "dropped\n"
    )
    report = _parse(md)
    _check("reject.unknown.dirty", not report.is_clean)
    _check("reject.unknown.reason",
           any(r.anchor == "D00-NOPE"
               and r.reason == SpecMarkdownRejectReason.UNKNOWN_SECTION
               for r in report.rejections),
           "; ".join(str(r) for r in report.rejections))
    _check("reject.unknown.siblingsKept",
           report.content.get("D00/D00-OVR") == "kept")


def test_reject_malformed_heading() -> None:
    md = (
        "<!-- docspec: demo-document/1.0 -->\n"
        "# <!--[D00]--> Demo Document\n\n"
        "## Overview without an id comment\n\n"
        "lost\n"
    )
    report = _parse(md)
    _check("reject.malformed.reason",
           any(r.reason == SpecMarkdownRejectReason.MALFORMED_HEADING
               for r in report.rejections),
           "; ".join(str(r) for r in report.rejections))
    _check("reject.malformed.noContent", not report.content,
           str(report.content))


def test_reject_orphan_preamble() -> None:
    md = (
        "stray preamble text\n"
        "# <!--[D00]--> Demo Document\n\n"
        "## <!--[D00-OVR]--> Overview\n\n"
        "kept\n"
    )
    report = _parse(md)
    _check("reject.orphanPreamble.reason",
           any(r.reason == SpecMarkdownRejectReason.ORPHAN_CONTENT
               for r in report.rejections),
           "; ".join(str(r) for r in report.rejections))
    _check("reject.orphanPreamble.kept",
           report.content.get("D00/D00-OVR") == "kept")


def test_reject_kind_mismatch() -> None:
    md = (
        "# <!--[D00]--> Demo Document\n\n"
        "## <!--[D00-OVR]--> Overview\n\n"
        "kept\n\n"
        "### <!--[D00-MET-NOTE]--> Note\n\n"
        "misplaced\n"
    )
    report = _parse(md)
    _check("reject.kindMismatch.reason",
           any(r.reason == SpecMarkdownRejectReason.KIND_MISMATCH
               for r in report.rejections),
           "; ".join(str(r) for r in report.rejections))
    _check("reject.kindMismatch.kept",
           report.content.get("D00/D00-OVR") == "kept")


def test_reject_missing_value() -> None:
    md = (
        "# <!--[D00]--> Demo Document\n\n"
        "## <!--[D00-OVR]--> Overview\n\n"
        "## <!--[D00-ST]--> Status\n\n"
        "final\n"
    )
    report = _parse(md)
    _check("reject.missingValue.reason",
           any(r.reason == SpecMarkdownRejectReason.MISSING_VALUE
               and r.anchor == "D00/D00-OVR"
               for r in report.rejections),
           "; ".join(str(r) for r in report.rejections))
    _check("reject.missingValue.statusKept",
           report.content.get("D00/D00-ST") == "final")


def test_case_insensitive_labels() -> None:
    md = (
        "# <!--[D00]--> Demo Document\n\n"
        "## <!--[D00-HDR]--> Header\n\n"
        "author: lower-case label\n"
    )
    report = _parse(md)
    _check("labels.caseInsensitive.clean", report.is_clean,
           "; ".join(str(r) for r in report.rejections))
    _check("labels.caseInsensitive.value",
           report.forms.get("D00/D00-HDR") == {"author": "lower-case label"},
           str(report.forms))


def test_fence_shielded_headings_stay_body() -> None:
    md = (
        "# <!--[D00]--> Demo Document\n\n"
        "## <!--[D00-OVR]--> Overview\n\n"
        "```\n"
        "## <!--[D00-ST]--> not a real heading\n"
        "```\n"
    )
    report = _parse(md)
    _check("fenceShield.clean", report.is_clean,
           "; ".join(str(r) for r in report.rejections))
    _check("fenceShield.body",
           report.content.get("D00/D00-OVR")
           == "```\n## <!--[D00-ST]--> not a real heading\n```",
           repr(report.content.get("D00/D00-OVR")))
    _check("fenceShield.noStatus", "D00/D00-ST" not in report.content)


# --- csmc8: stored codeSpec rides in the headline comment (codespecs_mapping.md
# §9.2) -------------


def test_code_spec_rides_in_headline_comment() -> None:
    doc = _populated()
    doc.set_code_spec("D00/D00-OVR", "CsOrder,CsOrder.total,CsOrderRepository")
    md = _export(doc)
    _check(
        "codeSpec.md.attribute",
        '## <!--[D00-OVR] codeSpec="CsOrder,CsOrder.total,'
        'CsOrderRepository"--> <a id="D00-OVR"></a> Overview' in md,
        md,
    )
    # Untouched sections stay byte-stable (no empty codeSpec attribute).
    _check("codeSpec.md.untouched",
           '## <!--[D00-ST]--> <a id="D00-ST"></a> Status' in md)


def test_code_spec_parsed_back_out() -> None:
    doc = _populated()
    doc.set_code_spec("D00/D00-OVR", "CsOrder,CsOrder.total")
    md = _export(doc)
    report = _parse(md)
    _check(
        "codeSpec.md.parsed",
        report.code_specs.get("D00/D00-OVR") == "CsOrder,CsOrder.total",
        str(report.code_specs),
    )


def test_code_spec_and_headline_round_trip_byte_stable() -> None:
    doc = _populated()
    doc.set_headline("D00/D00-OVR", "Custom Overview")
    doc.set_code_spec("D00/D00-OVR", "CsOrder,CsOrder.total,CsOrderRepository")
    md = _export(doc)
    target = SpecDocument()
    report = SpecDocumentMarkdown(_model(), target).parse(md)
    target.load_json({
        "content": report.content,
        "forms": report.forms,
        "lists": report.lists,
        "headlines": report.headlines,
        "codeSpecs": report.code_specs,
    })
    _check("codeSpec.md.byteStable", _export(target) == md)
    _check(
        "codeSpec.md.stored",
        target.code_spec("D00/D00-OVR")
        == "CsOrder,CsOrder.total,CsOrderRepository",
        str(target.code_spec("D00/D00-OVR")),
    )


def main() -> int:
    test_export_format()
    test_export_stored_item_id()
    test_export_unterminated_fence_throws()
    test_export_undeclared_form_field_throws()
    test_to_markdown()
    test_round_trip_values()
    test_round_trip_byte_stable()
    test_round_trip_rich_markdown()
    test_round_trip_stored_item_id()
    test_round_trip_label_shaped_continuation()
    test_table_header_shaped_line_escaped()
    test_wrapped_paragraph_is_one_cell()
    test_form_table_parses()
    test_form_table_rejections()
    test_form_preamble_parses()
    test_form_preamble_emits()
    test_form_preamble_only()
    test_form_preamble_round_trip()
    test_form_preamble_label_shaped()
    test_reject_unknown_section()
    test_reject_malformed_heading()
    test_reject_orphan_preamble()
    test_reject_kind_mismatch()
    test_reject_missing_value()
    test_case_insensitive_labels()
    test_fence_shielded_headings_stay_body()
    test_code_spec_rides_in_headline_comment()
    test_code_spec_parsed_back_out()
    test_code_spec_and_headline_round_trip_byte_stable()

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
