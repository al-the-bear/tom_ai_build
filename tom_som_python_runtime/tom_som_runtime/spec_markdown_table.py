"""The table row every Markdown writer of the runtime emits (SOM §11.4)."""

from __future__ import annotations


def spec_markdown_table_row(cells: list[str]) -> str:
    """One table row of *cells* in the compact style the workspace's Markdown
    lint asks for (markdownlint MD060 ``compact``): one space either side of a
    cell, ``| |`` for an empty one.

    >>> spec_markdown_table_row(["Id", "", "Note"])
    '| Id | | Note |'
    """
    return "|" + "|".join(" " if c == "" else f" {c} " for c in cells) + "|"
