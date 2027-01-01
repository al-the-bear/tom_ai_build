//! `spec_document_markdown` — DocSpecs-conform Markdown codec for a TomSpecs
//! document (SOM §11), a faithful port of the Go `spec_document_markdown.go`
//! (itself a port of `tom_som_dart_runtime/lib/src/spec_document_markdown.dart`
//! and the TypeScript `spec_document_markdown.ts`).
//!
//! The generated/authored `*.md` **is a genuine DocSpecs document**: line 1 is
//! the `<!-- docspec: <schema-id>/<version> -->` declaration, every populated
//! section is one markdown heading whose machine-readable identity is the
//! DocSpecs headline comment `<!--[SECTION-ID]-->` and whose text is the
//! human-readable Title-Case member name. Content values are **normal markdown
//! text** under their heading (no fences); every heading carries its section
//! id as an HTML anchor, qualified below a list item and in a `@SameAs` copy
//! (SOM §11.2). `@Form` sections are written in the reading-view layout (see
//! below); a list emits its `-LST`
//! container heading (id = the list's `@SectionId`, else the member segment)
//! at the owner's child level, wrapping the numbered item headings one level
//! deeper — each item carrying the `@SectionIdPattern` resolved with the
//! 1-based position (`GOAL-ITEM-xxx` → `GOAL-ITEM-1`, else `<member>-<pos>`).
//! The container itself carries no body. Id-less members are **transparent** (mirroring
//! the schema generator , SOM §13): a transparent value member's text or form block
//! is the owner's body region, emitted without a heading and bound at its own
//! path; a transparent section/complex member never heads — its id-bearing
//! descendants hoist to the owner's child level (paths keep the transparent
//! segments). Section/complex headings without a field-level `@SectionId`
//! carry the target class's `@SectionId`.
//!
//! Reading view (SOM §11.4, §11.5): the emitter writes the reading view's
//! table layout — form tables `| TomSpecField | Value |`, record tables in a
//! `::: {.records}` div, reference lines in a `::: {.refs}` div, section
//! tables `| Section | TomSpecField | Value |` and an anchor `<a id="ID">` in
//! every heading; a value no table cell holds (a `multiParagraph` field,
//! several paragraphs, a block) is a `Field:` paragraph, a wrapped
//! one-paragraph value one cell (rule 13). The parser reads that layout and
//! the older layout of `Field:` lines alike, and rejects a block that breaks
//! it as `unknownField` or `malformedBlock`. A value line shaped like a layout
//! table header is written with one escape space, which the parser removes.
//!
//! Escaping (SOM §11.3): a content line starting with `#` at column 0 is
//! emitted as `\#` (and a leading `\#`… run gains one more backslash), except
//! inside fenced code blocks, which shield their lines verbatim. Blank lines
//! inside a value are kept as written; parse trims each value of
//! leading/trailing blank lines only.
//!
//! The codec is free of any UI: it reads from / resolves against a
//! [`SpecModel`] (through the [`build_som_meta_tree`] metadata tree) and a
//! [`SpecDocument`]. Parse does **not** mutate the document — it returns
//! staged values keyed exactly like `SpecDocument::to_json` plus a rejection
//! report; [`SpecDocument::apply_markdown_result`] applies them. Anything that cannot be mapped — an
//! unknown section id, a child heading under a value leaf, orphaned text — is
//! collected into [`SpecMarkdownResult::rejections`] rather than dropped
//! (SOM §11.7); an import accepting rejections keeps each rejected block as a
//! `rejected` div in the text of the section it stood in, else its parent
//! ([`SpecMarkdownResult::kept_content`], DocSpecs RN-11).
//!
//! Navigation and generated parts (SOM §11.11, §11.12): a markable heading is
//! followed by its `linked` marker (`Also in`, `Summary of`, `Summarised in`,
//! `Derived from`, `Extracted from`, `Copy of`, `Copied to`;
//! `spec_document_markdown_linked.rs`), a summary row's `Id` cell links the
//! detail element it names, and the requirement views open their sections
//! with a generated table in a `derived` block
//! (`spec_document_markdown_generated.rs`). The fields
//! [`SpecDocumentMarkdown::linked_markers`] and
//! [`SpecDocumentMarkdown::generated_parts`] turn them off; the parser removes
//! both, and an empty value under a generated block is no missing value. A
//! link to another document names its rendition file
//! `<file_stem>.<root id in lower case>.tomspecs.md`, or the name
//! [`SpecDocumentMarkdown::document_files`] gives it.
//!
//! Rust conventions: where the other ports throw, `export_root` returns
//! `Err(String)` (the unterminated-fence case); the empty string stands in for
//! a null anchor. The Go regexes are hand-rolled here to keep the
//! zero-dependency promise; the message strings are byte-identical to Go.

use std::cell::{OnceCell, RefCell};
use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};
use std::rc::Rc;

use crate::docspecs_validator::DocSpecsDocument;
use crate::spec_document::{DocumentJson, ListJson, SpecDocument};
use crate::spec_document_set::{SpecDocumentSet, SpecSyncPair};
use crate::spec_markdown_table::spec_markdown_table_row;
use crate::spec_meta::{
    SomFormFieldMeta, SomMetaNode, SomMetaTree, SOM_META_KIND_COMPLEX, SOM_META_KIND_CONTENT,
    SOM_META_KIND_ENUM_VALUE, SOM_META_KIND_FORM, SOM_META_KIND_LIST, SOM_META_KIND_SCALAR,
    SOM_META_KIND_SECTION,
};
use crate::spec_meta_bridge::build_som_meta_tree;
use crate::spec_model::{SpecModel, SpecRoot};
use crate::spec_section_id::effective_list_item_section_id;

#[path = "spec_document_markdown_generated.rs"]
mod generated;
#[path = "spec_document_markdown_linked.rs"]
mod linked;

use crate::spec_reflection::SpecReflection;
use crate::spec_value_markdown::{
    spec_link_value_references, spec_normalize_url_value, spec_normalize_value_markdown,
    spec_url_autolink, spec_value_is_markdown,
};
use generated::{
    md_closes_derived, md_is_generated_place, md_opens_derived, md_resolve_derived_placeholders,
    MdGenerated, MD_DERIVED_PLACEHOLDER,
};
use linked::{
    md_is_linked_paragraph, md_reference_placeholder, md_rendition_anchors, md_resolve_anchor,
    md_resolve_linked_placeholders, md_resolve_reference_links, MdNavigation,
    MD_LINKED_PLACEHOLDER,
};

// Why an imported Markdown block was rejected (SOM §11.7 rejection protocol).

/// The heading's section id does not resolve against the schema tree at its
/// nesting position.
pub const SPEC_MARKDOWN_REJECT_UNKNOWN_SECTION: &str = "unknownSection";
/// A structurally impossible combination, e.g. a child heading nested under a
/// value-leaf (content/scalar/enum) section.
pub const SPEC_MARKDOWN_REJECT_KIND_MISMATCH: &str = "kindMismatch";
/// Body text with no owning value slot: text before the document root heading.
pub const SPEC_MARKDOWN_REJECT_ORPHAN_CONTENT: &str = "orphanContent";
/// A value-leaf section heading with an empty body.
pub const SPEC_MARKDOWN_REJECT_MISSING_VALUE: &str = "missingValue";
/// A heading line without a parseable `<!--[id]-->` headline comment.
pub const SPEC_MARKDOWN_REJECT_MALFORMED_HEADING: &str = "malformedHeading";
/// A form-table row, a section-table row or a records column names no field
/// the form declares.
pub const SPEC_MARKDOWN_REJECT_UNKNOWN_FIELD: &str = "unknownField";
/// A block that breaks the layout grammar (SOM §11.4, §11.5): a table without
/// its delimiter row or with a row of another cell count, a field given twice,
/// a `refs` / `records` div beside other text or item headings or not holding
/// what it should, an unclosed `refs` / `records` fence. The message says
/// which.
pub const SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK: &str = "malformedBlock";

/// One rejected block in a Markdown import (SOM §11.7). Reported, never
/// silently dropped: each carries the source `line`, the offending `anchor`
/// (section path or id, `""` when none), the `reason`, and a human-readable
/// `message`.
#[derive(Debug, Clone)]
pub struct SpecMarkdownRejection {
    pub line: usize,
    pub reason: String,
    pub message: String,
    pub anchor: String,
}

impl SpecMarkdownRejection {
    /// Renders the rejection as `line N: reason (anchor) — message`.
    pub fn to_display(&self) -> String {
        let anchor = if self.anchor.is_empty() {
            String::new()
        } else {
            format!(" ({})", self.anchor)
        };
        format!(
            "line {}: {}{} \u{2014} {}",
            self.line, self.reason, anchor, self.message
        )
    }
}

impl std::fmt::Display for SpecMarkdownRejection {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}", self.to_display())
    }
}

/// The outcome of parsing a Markdown document (SOM §11.7): the staged values
/// plus every rejected block. The values are keyed exactly like
/// `SpecDocument::to_json` so a caller can merge them into a live document as
/// a full overwrite of the covered scope.
#[derive(Debug, Clone, Default)]
pub struct SpecMarkdownResult {
    /// Content/scalar/enum leaf values (and section body text): path → value.
    pub content: BTreeMap<String, String>,
    /// Form values: form path → (field name → value).
    pub forms: BTreeMap<String, BTreeMap<String, String>>,
    /// List membership: list path → `{seq, items, ids?}` (the
    /// `SpecDocument::to_json` shape), recovered from the item headings.
    pub lists: BTreeMap<String, ListJson>,
    /// Every rejected block, in source order.
    pub rejections: Vec<SpecMarkdownRejection>,
    /// The root segment(s) the import covers (the first segment of each
    /// accepted path) — the scope a full-overwrite apply purges first.
    pub root_prefixes: BTreeSet<String>,
    /// Stored headlines staged from heading titles (SOM §11.7): path →
    /// headline, populated ONLY when the parsed heading text differs from the
    /// effective default derivation (byte-stability — a default title stages
    /// nothing).
    pub headlines: BTreeMap<String, String>,
    /// Stored codeSpec mappings staged from the `codeSpec="…"` key in the
    /// heading comment (codespecs_mapping.md §9.2): path → comma-joined code
    /// locations, populated whenever present (codeSpec has no effective
    /// default).
    pub code_specs: BTreeMap<String, String>,
    /// Stored generation units (SOM §11.2): path → the comma-joined list of
    /// generation-unit ids parsed from the `units="…"` key in the heading
    /// comment. Staged whenever present (absent means the default).
    pub units: BTreeMap<String, String>,
    /// The heading change ids of a release (SOM §11.2): path → the change
    /// items parsed from the `changes="…"` key in the heading comment, as
    /// written. Staged whenever present.
    pub changes: BTreeMap<String, Vec<String>>,
    /// The rejected blocks kept for review (SOM §11.7, DocSpecs RN-11): for
    /// every path whose text a rejected block stood in, the value with each
    /// such block written as a `rejected` div at its place. An apply that
    /// accepts rejections ([`SpecDocument::apply_markdown_result`] with
    /// `allow_rejections`) writes these over [`content`](Self::content), so
    /// nothing written is lost; an empty value removes the path's text. Empty
    /// for a clean parse.
    pub kept_content: BTreeMap<String, String>,
    /// The readable header line of a stripped rendition (SOM §11.1), when the
    /// text carried one before its root heading; the parse skipped it.
    pub readable_header: Option<String>,
}

impl SpecMarkdownResult {
    /// Reports whether the parse was clean (no rejections).
    pub fn is_clean(&self) -> bool {
        self.rejections.is_empty()
    }

    /// Returns the number of leaf values successfully parsed (content + form
    /// fields).
    pub fn applied_count(&self) -> usize {
        self.content.len() + self.forms.values().map(|m| m.len()).sum::<usize>()
    }

    /// Converts the staged values into a [`DocumentJson`] for loading.
    pub fn to_document_json(&self) -> DocumentJson {
        DocumentJson {
            content: self.content.clone(),
            forms: self.forms.clone(),
            lists: self.lists.clone(),
            headlines: self.headlines.clone(),
            code_specs: self.code_specs.clone(),
            units: self.units.clone(),
            changes: self.changes.clone(),
        }
    }
}

/// The outcome of [`SpecDocument::from_markdown`]: the document holding every
/// value the parse accepted, together with the parse report.
///
/// Each block the parser rejected is kept in [`document`](Self::document) as a
/// `rejected` div in the text of the section it stood in, else its parent (SOM
/// §11.7, DocSpecs RN-11); the report is kept here too, so a caller can show
/// the blocks or refuse to save.
#[derive(Debug, Clone)]
pub struct SpecMarkdownImport {
    /// The document holding every value the parse accepted.
    pub document: SpecDocument,
    /// The parse report, rejections included.
    pub result: SpecMarkdownResult,
}

impl SpecMarkdownImport {
    /// The blocks the parse rejected, in source order; each is kept in
    /// [`document`](Self::document) as a `rejected` div for review (SOM §11.7).
    pub fn rejections(&self) -> &[SpecMarkdownRejection] {
        &self.result.rejections
    }
}

/// A fence state machine (CommonMark-ish): a line whose first non-space run
/// (up to 3 spaces indent) is 3+ backticks or tildes opens a fence; a matching
/// same-character run at least as long closes it.
///
/// Public so other markdown-processing modules (the DocSpecs validator's
/// generic parser) share exactly the same fence semantics as this codec.
#[derive(Debug, Default)]
pub struct MarkdownFenceTracker {
    ch: u8,
    size: usize,
}

impl MarkdownFenceTracker {
    /// Returns a tracker outside any fence.
    pub fn new() -> MarkdownFenceTracker {
        MarkdownFenceTracker::default()
    }

    /// Reports whether the tracker is currently inside a fence.
    pub fn in_fence(&self) -> bool {
        self.ch != 0
    }

    /// Advances the state machine by one line.
    pub fn feed(&mut self, line: &str) {
        let (run_char, run_len) = match md_fence_open_run(line) {
            Some(r) => r,
            None => return,
        };
        if self.ch == 0 {
            self.ch = run_char;
            self.size = run_len;
            return;
        }
        let trimmed = line.trim();
        if run_char == self.ch
            && run_len >= self.size
            && !trimmed.is_empty()
            && trimmed.bytes().all(|b| b == self.ch)
        {
            self.ch = 0;
            self.size = 0;
        }
    }
}

/// `mdFenceOpenRE`: `^ {0,3}(`​`{3,}`​`|~{3,})` — up to 3 spaces indent, then a
/// run of 3+ backticks or tildes. Returns the run's character and length.
fn md_fence_open_run(line: &str) -> Option<(u8, usize)> {
    let b = line.as_bytes();
    let mut i = 0;
    while i < b.len() && i < 3 && b[i] == b' ' {
        i += 1;
    }
    if i >= b.len() || (b[i] != b'`' && b[i] != b'~') {
        return None;
    }
    let ch = b[i];
    let start = i;
    while i < b.len() && b[i] == ch {
        i += 1;
    }
    let len = i - start;
    if len >= 3 {
        Some((ch, len))
    } else {
        None
    }
}

/// mdBuffer — a tiny StringBuffer with Dart-style writeln semantics.
struct MdBuffer {
    out: String,
}

impl MdBuffer {
    fn new() -> MdBuffer {
        MdBuffer { out: String::new() }
    }

    fn writeln(&mut self, text: &str) {
        self.out.push_str(text);
        self.out.push('\n');
    }
}

// --- Hand-rolled line matchers (shared with the DocSpecs validator) -----------

/// Go `\s` character class (`[\t\n\f\r ]`).
fn is_go_space(c: char) -> bool {
    matches!(c, ' ' | '\t' | '\n' | '\x0C' | '\r')
}

/// `mdHeadingLineRE`: `^(#+)\s+(.*)$` — returns (level, rest).
pub(crate) fn md_heading_line(line: &str) -> Option<(usize, &str)> {
    let b = line.as_bytes();
    let mut n = 0;
    while n < b.len() && b[n] == b'#' {
        n += 1;
    }
    if n == 0 {
        return None;
    }
    let rest = &line[n..];
    let stripped = rest.trim_start_matches(is_go_space);
    if stripped.len() == rest.len() {
        return None; // `\s+` needs at least one whitespace character.
    }
    Some((n, stripped))
}

/// `mdHeadlineCommentRE`: `^<!--\[([^\]]+)\]([^>]*)-->\s*(.*)$` — returns g1
/// the id, g2 the raw key=value region between the id bracket and the closing
/// `-->` (codespecs_mapping.md §9.2 `codeSpec`), and g3 the heading title text
/// after the comment (SOM §11.7). `[^>]*` means the region cannot itself
/// contain `>`.
pub(crate) fn md_headline_comment(rest: &str) -> Option<(&str, &str, &str)> {
    let r = rest.strip_prefix("<!--[")?;
    let close = r.find(']')?;
    if close == 0 {
        return None;
    }
    let id = &r[..close];
    let after = &r[close + 1..]; // skip the `]`.
                                 // g2 = `[^>]*` up to the closing `-->`. The region cannot contain `>`.
    let end = after.find("-->")?;
    let region = &after[..end];
    if region.contains('>') {
        return None;
    }
    let title = &after[end + 3..];
    Some((id, region, title.trim_start_matches(is_go_space)))
}

impl SpecDocumentMarkdown<'_> {
    /// The `codeSpec="…"` value of a heading-comment key=value region, trimmed;
    /// the empty string when the region has no `codeSpec` key (TS
    /// `SpecDocumentMarkdown.codeSpecOf`, codespecs_mapping.md §9.2).
    pub fn code_spec_of(region: &str) -> String {
        md_code_spec_of(region)
    }

    /// The `units="…"` value of a heading-comment key=value region, trimmed;
    /// the empty string when the region has no `units` key (TS
    /// `SpecDocumentMarkdown.unitsOf`, SOM §11.2).
    pub fn units_of(region: &str) -> String {
        md_units_of(region)
    }

    /// Whether `line` is the header of a reading-view layout table (SOM §11.4,
    /// §11.5): `Some(false)` for a form table's `| TomSpecField | Value |`,
    /// `Some(true)` for a section table's `| Section | TomSpecField | Value |`
    /// (at column 0, any case), `None` for any other line.
    pub fn layout_table_header(line: &str) -> Option<bool> {
        md_layout_table_header(line)
    }
}

/// Extracts the `codeSpec="…"` value from a heading-comment key=value region
/// (`mdCodeSpecRE`: `codeSpec=(?:"([^"]*)"|'([^']*)'|([^,\s>]+))`), the first
/// matching group trimmed; the empty string when the region carries no
/// `codeSpec` key (codespecs_mapping.md §9.2).
pub(crate) fn md_code_spec_of(region: &str) -> String {
    // Find `codeSpec=` then read a double-quoted, single-quoted, or bare value.
    let mut search = region;
    while let Some(pos) = search.find("codeSpec=") {
        let after = &search[pos + "codeSpec=".len()..];
        for quote in ['"', '\''] {
            if let Some(body) = after.strip_prefix(quote) {
                if let Some(end) = body.find(quote) {
                    return body[..end].trim().to_string();
                }
            }
        }
        // Bare: `[^,\s>]+` — one or more chars that are not comma,
        // whitespace, or `>`. An unclosed quote is read as a bare value too,
        // as the pattern's third alternative reads it.
        let end = after
            .find(|c: char| c == ',' || c == '>' || is_go_space(c))
            .unwrap_or(after.len());
        if end > 0 {
            return after[..end].trim().to_string();
        }
        // No value matched at this occurrence; advance past it.
        search = after;
    }
    String::new()
}

/// Extracts the `units="…"` value from a heading-comment key=value region
/// (SOM §11.2; `(?:^|\s)units=(?:"([^"]*)"|'([^']*)'|([^,\s>]+))`): the same
/// quoting rules as [`md_code_spec_of`] — double-quoted, single-quoted or bare
/// — the first matching group trimmed. The key must start the region or
/// follow whitespace, so a `units=` inside a quoted codeSpec value is not read
/// as the key. The empty string when the region carries no `units` key.
pub(crate) fn md_units_of(region: &str) -> String {
    const KEY: &str = "units=";
    let mut from = 0;
    while let Some(rel) = region[from..].find(KEY) {
        let pos = from + rel;
        from = pos + 1;
        let at_boundary = pos == 0 || region[..pos].chars().next_back().is_some_and(is_go_space);
        if !at_boundary {
            continue;
        }
        let after = &region[pos + KEY.len()..];
        for quote in ['"', '\''] {
            if let Some(body) = after.strip_prefix(quote) {
                if let Some(end) = body.find(quote) {
                    return body[..end].trim().to_string();
                }
            }
        }
        // Bare: `[^,\s>]+` — one or more chars that are not comma,
        // whitespace, or `>` (an unclosed quote is read as a bare value too).
        let end = after
            .find(|c: char| c == ',' || c == '>' || is_go_space(c))
            .unwrap_or(after.len());
        if end > 0 {
            return after[..end].trim().to_string();
        }
    }
    String::new()
}

/// Extracts the `changes="…"` value — the heading change ids of a release
/// (SOM §11.2) — from a heading-comment key=value region, with the quoting of
/// [`md_units_of`]; the empty string when absent. The value is returned as
/// written; whether it is a list of change items is the validator's
/// (`changesMalformed`).
pub(crate) fn md_changes_of(region: &str) -> String {
    const KEY: &str = "changes=";
    let mut from = 0;
    while let Some(rel) = region[from..].find(KEY) {
        let pos = from + rel;
        from = pos + 1;
        let at_boundary = pos == 0 || region[..pos].chars().next_back().is_some_and(is_go_space);
        if !at_boundary {
            continue;
        }
        let after = &region[pos + KEY.len()..];
        for quote in ['"', '\''] {
            if let Some(body) = after.strip_prefix(quote) {
                if let Some(end) = body.find(quote) {
                    return body[..end].trim().to_string();
                }
            }
        }
        let end = after
            .find(|c: char| c == ',' || c == '>' || is_go_space(c))
            .unwrap_or(after.len());
        if end > 0 {
            return after[..end].trim().to_string();
        }
    }
    String::new()
}

/// `mdDocspecCommentRE`: `^<!--\s*docspec:.*-->\s*$` (on a right-trimmed line).
pub(crate) fn md_docspec_comment(line: &str) -> bool {
    let r = match line.strip_prefix("<!--") {
        Some(r) => r,
        None => return false,
    };
    let r = r.trim_start_matches(is_go_space);
    match r.strip_prefix("docspec:") {
        Some(r) => r.ends_with("-->"),
        None => false,
    }
}

/// The line a stripped rendition's appendix begins with (SOM §11.1): after a
/// readable header, the parsers stop reading at it.
pub const SPEC_MARKDOWN_APPENDIX_MARKER: &str = "<!-- readable-appendix -->";

/// The fixed start of a styled-div heading's style, up to its indent.
const MD_HEADING_DIV_STYLE_START: &str = "margin:1em 0 0.5em;padding-left:";

/// Whether `line` (trailing whitespace trimmed) is the readable header of a
/// stripped rendition (SOM §11.1): `^<!--\s*readable:.*-->$`.
pub fn markdown_is_readable_comment(line: &str) -> bool {
    let r = match line.strip_prefix("<!--") {
        Some(r) => r,
        None => return false,
    };
    let r = r.trim_start_matches(is_go_space);
    match r.strip_prefix("readable:") {
        Some(r) => r.ends_with("-->"),
        None => false,
    }
}

/// The lint scope a rendition declares after its header (SOM §11.1): MD024
/// turned off for the file, since items of different sections may share a
/// headline; every other rule holds, the values being canonical Markdown (SOM
/// §11.3).
pub const SPEC_MARKDOWN_LINT_SCOPE_COMMENT: &str = "<!-- markdownlint-disable MD024 -->";

/// Whether `line` (trailing whitespace trimmed) is a markdownlint
/// configuration comment before the root heading (the lint scope, or one a
/// reader added): `^<!--\s*markdownlint-.*-->$`. The parsers skip it.
pub fn markdown_is_lint_comment(line: &str) -> bool {
    let Some(r) = line.strip_prefix("<!--") else {
        return false;
    };
    let r = r.trim_start_matches(is_go_space);
    match r.strip_prefix("markdownlint-") {
        Some(r) => r.ends_with("-->"),
        None => false,
    }
}

/// `line` read as a styled-div heading (DocSpecs *Styled-div headings*,
/// SOM §11.2): `<div class="heading<N>" …>…</div>` with N ≥ 7 — its level
/// and inner text with `&lt;`, `&gt;` and `&amp;` decoded. `None` for
/// anything else, a `heading<N>` div below level 7 included (content).
pub fn markdown_heading_div(line: &str) -> Option<(usize, String)> {
    let r = line.strip_prefix("<div class=\"heading")?;
    let digits = r.bytes().take_while(|b| b.is_ascii_digit()).count();
    if digits == 0 {
        return None;
    }
    let level = r[..digits].parse::<usize>().unwrap_or(usize::MAX);
    let r = r[digits..].strip_prefix('"')?;
    let gt = r.find('>')?;
    let inner = r[gt + 1..].strip_suffix("</div>")?;
    if level < 7 {
        return None;
    }
    Some((
        level,
        inner
            .replace("&lt;", "<")
            .replace("&gt;", ">")
            .replace("&amp;", "&"),
    ))
}

/// Whether `line` would read as a styled-div heading after any run of
/// backslashes (SOM §11.3): such a value line is written escaped, `\<div …`,
/// as a `#` line is.
pub fn markdown_escapable_div(line: &str) -> bool {
    markdown_heading_div(md_trim_trailing_ws(line.trim_start_matches('\\'))).is_some()
}

/// A styled-div heading's indent at `depth`: `(depth − 6) × 0.75`, written
/// without a trailing `.0` (`0.75`, `1.5`, `3`).
pub fn markdown_heading_div_indent(depth: usize) -> String {
    let quarter = depth.saturating_sub(6) * 3;
    let frac = ["", ".25", ".5", ".75"][quarter % 4];
    format!("{}{}", quarter / 4, frac)
}

/// The title of a heading line (`#` or styled div) as a reader sees it: the
/// headline comment's title without the section's own anchor.
pub fn markdown_heading_title(line: &str) -> String {
    let rest = match md_heading_line(line) {
        Some((_, rest)) => rest.to_string(),
        None => match markdown_heading_div(line) {
            Some((_, inner)) => inner,
            None => line.to_string(),
        },
    };
    let trimmed = rest.trim();
    match md_headline_comment(trimmed) {
        Some((id, _, title)) => DocSpecsDocument::strip_own_anchor(title.trim(), id).to_string(),
        None => DocSpecsDocument::strip_own_anchor(trimmed, "").to_string(),
    }
}

/// `mdTrailingWSRE`: strips a trailing `\s+` run.
fn md_trim_trailing_ws(line: &str) -> &str {
    line.trim_end_matches(is_go_space)
}

/// `mdEscapableRE`: `^\\*#` — an optional run of backslashes followed by `#`
/// at column 0.
fn md_escapable(line: &str) -> bool {
    let b = line.as_bytes();
    let mut i = 0;
    while i < b.len() && b[i] == b'\\' {
        i += 1;
    }
    i < b.len() && b[i] == b'#'
}

/// `mdEscapedHeadingRE`: `^\\+#` — one-or-more backslashes then `#`.
fn md_escaped_heading(line: &str) -> bool {
    let b = line.as_bytes();
    let mut i = 0;
    while i < b.len() && b[i] == b'\\' {
        i += 1;
    }
    i > 0 && i < b.len() && b[i] == b'#'
}

/// Matches `[A-Za-z][A-Za-z0-9_]*:` at position `at`; returns the index just
/// past the colon, or `None`.
fn label_end(b: &[u8], at: usize) -> Option<usize> {
    if at >= b.len() || !b[at].is_ascii_alphabetic() {
        return None;
    }
    let mut i = at + 1;
    while i < b.len() && (b[i].is_ascii_alphanumeric() || b[i] == b'_') {
        i += 1;
    }
    if i < b.len() && b[i] == b':' {
        Some(i + 1)
    } else {
        None
    }
}

/// `mdLabelShapedRE`: `^ *[A-Za-z][A-Za-z0-9_]*:` — a line that would parse as
/// a form-field label (optionally already space-prefixed).
fn md_label_shaped(line: &str) -> bool {
    let b = line.as_bytes();
    let mut i = 0;
    while i < b.len() && b[i] == b' ' {
        i += 1;
    }
    label_end(b, i).is_some()
}

/// `mdContinuationLabelRE`: `^ +[A-Za-z][A-Za-z0-9_]*:`.
fn md_continuation_label(line: &str) -> bool {
    let b = line.as_bytes();
    let mut i = 0;
    while i < b.len() && b[i] == b' ' {
        i += 1;
    }
    i > 0 && label_end(b, i).is_some()
}

/// `mdFieldLabelRE`: `^([A-Za-z][A-Za-z0-9_]*): ?(.*)$` — returns
/// (label, first value line).
fn md_field_label(line: &str) -> Option<(&str, &str)> {
    let b = line.as_bytes();
    let colon_end = label_end(b, 0)?;
    let label = &line[..colon_end - 1];
    let mut rest = &line[colon_end..];
    if let Some(r) = rest.strip_prefix(' ') {
        rest = r; // `: ?` — at most one space consumed.
    }
    Some((label, rest))
}

// --- Reading-view layout lines (SOM §11.4, §11.5) ------------------------------

/// Whether `b` holds `word` at `*p`, any ASCII case; advances `*p` past it.
fn md_match_word_ci(b: &[u8], p: &mut usize, word: &str) -> bool {
    let w = word.as_bytes();
    if *p + w.len() > b.len() || !b[*p..*p + w.len()].eq_ignore_ascii_case(w) {
        return false;
    }
    *p += w.len();
    true
}

/// Advances `*p` over a `\s` run.
fn md_skip_ws(b: &[u8], p: &mut usize) {
    while *p < b.len() && is_go_space(b[*p] as char) {
        *p += 1;
    }
}

/// The rest of a layout header after its first `|` at `p`:
/// `\s*(?:(Section)\s*\|\s*)?(?:TomSpecField|DocSpecsField)\s*\|\s*Value\s*\|?\s*$`,
/// any case: `DocSpecsField` is the field column's other name (the DocSpecs
/// specification's *Form Tables*; the writer writes `TomSpecField`).
/// Returns whether it is a section-table header, `None` when it is no header.
fn md_layout_header_rest(b: &[u8], mut p: usize) -> Option<bool> {
    md_skip_ws(b, &mut p);
    let mut section = false;
    let mut q = p;
    if md_match_word_ci(b, &mut q, "Section") {
        md_skip_ws(b, &mut q);
        if q < b.len() && b[q] == b'|' {
            q += 1;
            md_skip_ws(b, &mut q);
            section = true;
            p = q;
        }
    }
    if !md_match_word_ci(b, &mut p, "TomSpecField") && !md_match_word_ci(b, &mut p, "DocSpecsField")
    {
        return None;
    }
    md_skip_ws(b, &mut p);
    if p >= b.len() || b[p] != b'|' {
        return None;
    }
    p += 1;
    md_skip_ws(b, &mut p);
    if !md_match_word_ci(b, &mut p, "Value") {
        return None;
    }
    md_skip_ws(b, &mut p);
    if p < b.len() && b[p] == b'|' {
        p += 1;
    }
    md_skip_ws(b, &mut p);
    if p != b.len() {
        return None;
    }
    Some(section)
}

/// A line that reads as the header of a form table or a section table:
/// `| TomSpecField | Value |` or `| Section | TomSpecField | Value |` at
/// column 0, any case, `DocSpecsField` taken for `TomSpecField`. The header
/// alone makes a table layout. Returns whether
/// it is a section table's, `None` for any other line.
pub(crate) fn md_layout_table_header(line: &str) -> Option<bool> {
    let b = line.as_bytes();
    if b.first() != Some(&b'|') {
        return None;
    }
    md_layout_header_rest(b, 1)
}

/// A value line shaped like a layout header after `min_spaces` or more spaces
/// (0: the emitter escapes it with one space; 1: the parse removes it).
fn md_header_shaped(line: &str, min_spaces: usize) -> bool {
    let b = line.as_bytes();
    let mut i = 0;
    while i < b.len() && b[i] == b' ' {
        i += 1;
    }
    i >= min_spaces && i < b.len() && b[i] == b'|' && md_layout_header_rest(b, i + 1).is_some()
}

/// `^ {0,3}\|`: a line that starts a table row.
pub(crate) fn md_table_line(line: &str) -> bool {
    let b = line.as_bytes();
    let mut i = 0;
    while i < 3 && i < b.len() && b[i] == b' ' {
        i += 1;
    }
    i < b.len() && b[i] == b'|'
}

/// `^:?-+:?$`: a cell of a table's delimiter row.
pub(crate) fn md_delimiter_cell(cell: &str) -> bool {
    let inner = cell.strip_prefix(':').unwrap_or(cell);
    let inner = inner.strip_suffix(':').unwrap_or(inner);
    !inner.is_empty() && inner.bytes().all(|c| c == b'-')
}

/// One `\[([^\]]+)\]\([^)]*\)` at byte `p`: its text and the index after it.
fn md_link_at(s: &str, p: usize) -> Option<(&str, usize)> {
    if s.as_bytes().get(p) != Some(&b'[') {
        return None;
    }
    let close = p + 1 + s[p + 1..].find(']')?;
    if close == p + 1 || s.as_bytes().get(close + 1) != Some(&b'(') {
        return None;
    }
    let paren = close + 2 + s[close + 2..].find(')')?;
    Some((&s[p + 1..close], paren + 1))
}

/// `^\[[^\]]+\]\([^)]*\)(, \[[^\]]+\]\([^)]*\))*$`: a cell of links only;
/// returns their texts.
pub(crate) fn md_link_cell(s: &str) -> Option<Vec<String>> {
    let mut p = 0;
    let mut out = Vec::new();
    loop {
        let (text, end) = md_link_at(s, p)?;
        out.push(text.to_string());
        if end == s.len() {
            return Some(out);
        }
        if !s[end..].starts_with(", ") {
            return None;
        }
        p = end + 2;
    }
}

/// The text of the first `\[([^\]]+)\]\([^)]*\)` anywhere in `s`.
pub(crate) fn md_find_link_text(s: &str) -> Option<&str> {
    s.match_indices('[')
        .find_map(|(p, _)| md_link_at(s, p).map(|(t, _)| t))
}

/// `^:{3,}\s*(?:\{\.(refs|records)\}|(refs|records))\s*$`: the opening fence
/// of a list body's div; returns its kind.
pub(crate) fn md_list_div_open(line: &str) -> Option<&'static str> {
    let b = line.as_bytes();
    let mut p = 0;
    while p < b.len() && b[p] == b':' {
        p += 1;
    }
    if p < 3 {
        return None;
    }
    md_skip_ws(b, &mut p);
    let braces = b.get(p) == Some(&b'{');
    if braces {
        if b.get(p + 1) != Some(&b'.') {
            return None;
        }
        p += 2;
    }
    let kind = if line[p..].starts_with("refs") {
        "refs"
    } else if line[p..].starts_with("records") {
        "records"
    } else {
        return None;
    };
    p += kind.len();
    if braces {
        if b.get(p) != Some(&b'}') {
            return None;
        }
        p += 1;
    }
    md_skip_ws(b, &mut p);
    if p != b.len() {
        return None;
    }
    Some(kind)
}

/// `^:{3,}\s*$`: a closing fence.
pub(crate) fn md_div_close_line(line: &str) -> bool {
    let b = line.as_bytes();
    let mut p = 0;
    while p < b.len() && b[p] == b':' {
        p += 1;
    }
    if p < 3 {
        return false;
    }
    md_skip_ws(b, &mut p);
    p == b.len()
}

/// The cells of a table row: split on every `|` not preceded by a backslash,
/// the outer pipes dropped, each cell trimmed; `\|` stays in the cell.
pub(crate) fn md_row_cells(line: &str) -> Vec<String> {
    let mut t = line.trim();
    if let Some(r) = t.strip_prefix('|') {
        t = r;
    }
    if t.ends_with('|') && !t.ends_with("\\|") {
        t = &t[..t.len() - 1];
    }
    let mut cells = Vec::new();
    let mut cell = String::new();
    let mut chars = t.chars().peekable();
    while let Some(c) = chars.next() {
        if c == '\\' && chars.peek() == Some(&'|') {
            cell.push_str("\\|");
            chars.next();
        } else if c == '|' {
            cells.push(cell.trim().to_string());
            cell.clear();
        } else {
            cell.push(c);
        }
    }
    cells.push(cell.trim().to_string());
    cells
}

/// A cell's value for field `f`: `\|` unescaped, a reference field's links
/// read as their link texts, a `code` field's code span decoded, a `url`
/// field's autolink read as the bare URL (SOM §11.4).
fn md_cell_value(cell: &str, f: &SomFormFieldMeta) -> String {
    let text = cell.replace("\\|", "|");
    if !f.refers_to.is_empty() && !f.code {
        if let Some(texts) = md_link_cell(&text) {
            return texts.join(", ");
        }
    }
    if f.code {
        md_decode_code_span(&text)
    } else if f.url {
        spec_normalize_url_value(&text)
    } else {
        text
    }
}

/// A cell's id with the renderer's anchor (`<a id="X"></a>X`) removed, and a
/// link the cell is read as its text (`[X](<file>#X)`, SOM §11.5).
fn md_cell_id(cell: &str) -> String {
    let mut id = cell;
    if let Some(r) = id.strip_prefix("<a id=\"") {
        if let Some(q) = r.find('"') {
            if let Some(after) = r[q + 1..].strip_prefix("></a>") {
                id = after.trim_start_matches(is_go_space);
            }
        }
    }
    // `^\[([^\]]+)\]\([^)\s]*\)$`
    if id.starts_with('[') && id.ends_with(')') {
        if let Some(close) = id.find(']') {
            if close > 1 && id.as_bytes().get(close + 1) == Some(&b'(') && close + 2 < id.len() {
                let target = &id[close + 2..id.len() - 1];
                if !target.contains(')') && !target.chars().any(is_go_space) {
                    return id[1..close].to_string();
                }
            }
        }
    }
    id.to_string()
}

/// The title with the renderer's anchor removed (DI-3): `<a id="X"></a>` at its
/// start, X the section id or its qualified anchor, then `<br>` as line
/// breaks (SOM §11.2).
fn md_title_without_anchor(raw: &str, id: &str, anchor: &str) -> String {
    let mut t = raw;
    for a in [id, anchor] {
        let tag = format!("<a id=\"{}\"></a>", a);
        if let Some(r) = t.strip_prefix(tag.as_str()) {
            t = r.trim_start_matches(is_go_space);
            break;
        }
    }
    t.replace("<br>", "\n")
}

/// How a heading's anchor is qualified (SOM §11.2).
#[derive(Clone, Copy, PartialEq)]
enum MdAnchorKind {
    Plain,
    Container,
    Item,
    Copy,
}

/// The qualified anchor of a heading `id` (SOM §11.2) and the scope its
/// descendants' anchors are qualified with: below a list item, or in a
/// `@SameAs` copy, an anchor is the ids from the scope's start joined by `/`;
/// elsewhere it is the id itself. `section` is the id of the nearest heading
/// above that is no list container.
fn md_qualify_anchor(
    scope: &Option<Vec<String>>,
    section: &Option<String>,
    id: &str,
    kind: MdAnchorKind,
) -> (String, Option<Vec<String>>) {
    let with_id = |parts: &[String]| -> Vec<String> {
        let mut v = parts.to_vec();
        v.push(id.to_string());
        v
    };
    let joined = match scope {
        Some(s) => with_id(s).join("/"),
        None => id.to_string(),
    };
    match kind {
        MdAnchorKind::Container => (joined, scope.clone()),
        MdAnchorKind::Item => (joined, Some(with_id(scope.as_deref().unwrap_or(&[])))),
        MdAnchorKind::Copy => {
            let base: Vec<String> = match (scope, section) {
                (Some(s), _) => s.clone(),
                (None, Some(sec)) => vec![sec.clone()],
                (None, None) => Vec::new(),
            };
            let sc = with_id(&base);
            (sc.join("/"), Some(sc))
        }
        MdAnchorKind::Plain => (joined, scope.as_ref().map(|s| with_id(s))),
    }
}

// --- Value normalisation helpers ----------------------------------------------

/// `^\n+` / `\n+$` trims; blank lines inside a value are kept as written.
fn md_trim_blank_ends(value: &str) -> &str {
    value.trim_start_matches('\n').trim_end_matches('\n')
}

/// `mdLeadingBlankLnRE`: strips `^([ \t]*\n)+`.
fn md_strip_leading_blank_lines(s: &str) -> &str {
    let b = s.as_bytes();
    let mut start = 0;
    loop {
        let mut i = start;
        while i < b.len() && (b[i] == b' ' || b[i] == b'\t') {
            i += 1;
        }
        if i < b.len() && b[i] == b'\n' {
            start = i + 1;
        } else {
            break;
        }
    }
    &s[start..]
}

/// `mdTrailingBlankLnRE`: strips `(\n[ \t]*)+$`.
fn md_strip_trailing_blank_lines(s: &str) -> &str {
    let b = s.as_bytes();
    let mut end = b.len();
    loop {
        let mut i = end;
        while i > 0 && (b[i - 1] == b' ' || b[i - 1] == b'\t') {
            i -= 1;
        }
        if i > 0 && b[i - 1] == b'\n' {
            end = i - 1;
        } else {
            break;
        }
    }
    &s[..end]
}

/// mdNodeRel — a body slot / effective child: the node plus its relative path.
struct MdNodeRel {
    node: Rc<SomMetaNode>,
    rel: String,
}

/// The body slot unmarked body text binds to on import (SOM §11.6): the first
/// non-form slot; with none, the form on the `content` member, else the first
/// form; with no slot at all the owner itself (`.`).
fn md_default_body_rel(slots: &[MdNodeRel]) -> String {
    if let Some(s) = slots.iter().find(|s| s.node.kind != SOM_META_KIND_FORM) {
        return s.rel.clone();
    }
    if slots.iter().any(|s| s.rel == "content") {
        return "content".to_string();
    }
    slots
        .first()
        .map(|s| s.rel.clone())
        .unwrap_or_else(|| ".".to_string())
}

/// A slot marker line (SOM §11.6): `<!-- slot: <rel> -->`, `<rel>` a body
/// slot's path relative to its owner (no whitespace), or `.` for the owner
/// itself. Returns `<rel>`.
fn md_slot_marker(line: &str) -> Option<&str> {
    let rel = line.strip_prefix("<!-- slot: ")?.strip_suffix(" -->")?;
    if rel.is_empty() || rel.chars().any(char::is_whitespace) {
        return None;
    }
    Some(rel)
}

/// Reports a value member (content/scalar/enum/form) with no `@SectionId`:
/// emitted into the owner's body region instead of under an own heading.
fn md_is_transparent_value(n: &SomMetaNode) -> bool {
    n.section_id.is_empty()
        && (n.kind == SOM_META_KIND_CONTENT
            || n.kind == SOM_META_KIND_SCALAR
            || n.kind == SOM_META_KIND_ENUM_VALUE
            || n.kind == SOM_META_KIND_FORM)
}

/// SpecDocumentMarkdown is the codec binding a [`SpecModel`] and a concrete
/// [`SpecDocument`] to the DocSpecs Markdown import/export format (SOM §11).
pub struct SpecDocumentMarkdown<'a> {
    pub model: &'a SpecModel,
    pub document: &'a SpecDocument,
    /// The stem of the files a reference to another document root links to:
    /// `<file_stem>.<root id in lower case>.tomspecs.md`, without the stem
    /// when empty (the default), unless [`document_files`](Self::document_files)
    /// names the root's file.
    pub file_stem: String,
    /// The rendition file of a document root, keyed by its section id or its
    /// type; a root it does not name takes the name `file_stem` gives.
    pub document_files: HashMap<String, String>,
    /// Writes the `linked` marker after a markable heading (SOM §11.11); true
    /// from [`new`](Self::new). A stripped rendition dropping or unmarking
    /// `linked` turns it off; the parser removes the marker either way.
    pub linked_markers: bool,
    /// Writes the generated parts at their sections (SOM §11.12); true from
    /// [`new`](Self::new). A stripped rendition dropping or unmarking
    /// `derived` turns it off; the parser removes them either way, and an
    /// empty value under a generated block is no missing value.
    pub generated_parts: bool,
    /// The anchors of each document of the set, keyed by its root's section
    /// id (or type), or `None` (the default): with it, a link into another
    /// document is written only when that document is in the set and has the
    /// anchor; otherwise its text stays, plain. Without it every link the
    /// model implies is written. [`render_spec_document_set`] fills it. A link
    /// names the file alone, no path: the documents of a set lie in one
    /// folder.
    pub link_targets: Option<HashMap<String, HashSet<String>>>,
    // Metadata trees per root type, built lazily (the generated facades will
    // hand these in directly; until then the bridge derives them).
    trees: RefCell<HashMap<String, Rc<SomMetaTree>>>,
    // The paths of the headings written by the current export, in emission
    // order (`export_root_with_map`).
    heading_paths: RefCell<Vec<String>>,
    // Whether a path is an embedded member, cached per path.
    embedded_paths: RefCell<HashMap<String, bool>>,
    // The type of the root the current export renders (the target of
    // same-document links) and its metadata tree; `None` outside an export.
    current_root_type: RefCell<Option<String>>,
    // The navigation of the root the current export renders (SOM §11.2,
    // §11.11); `None` outside an export.
    nav: RefCell<Option<Rc<MdNavigation<'a>>>>,
    // The generated parts of the root the current export renders (SOM
    // §11.12); `None` without `generated_parts` and outside an export.
    gen: RefCell<Option<Rc<MdGenerated<'a>>>>,
    // The Blueprint's root and the model's anchor pairs (`sync_pairs`).
    sync: OnceCell<(String, Vec<SpecSyncPair>)>,
    // The document's keys of one kind, sorted, once per export.
    sorted_keys: RefCell<HashMap<&'static str, Rc<Vec<String>>>>,
    // The class names each root reaches, for reference links.
    reach: RefCell<HashMap<String, Rc<HashSet<String>>>>,
    // The options of an export beyond the document (styled-div headings, the
    // readable header); the parser reads both heading forms whatever they say.
    export_options: RefCell<SpecMarkdownExportOptions>,
}

/// The options of an export beyond the document: the reading view's
/// styled-div headings below level six and a stripped rendition's readable
/// header (SOM §11.1, §11.2, §11.10).
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct SpecMarkdownExportOptions {
    /// Every section deeper than level 6 as a styled-div heading,
    /// `<div class="heading<N>" style="…">…</div>`.
    pub heading_divs: bool,
    /// The readable header line, written after the `docspec` line; `None` for
    /// none.
    pub readable_header: Option<String>,
}

impl<'a> SpecDocumentMarkdown<'a> {
    /// Binds model and document to the codec.
    pub fn new(model: &'a SpecModel, document: &'a SpecDocument) -> SpecDocumentMarkdown<'a> {
        SpecDocumentMarkdown {
            model,
            document,
            file_stem: String::new(),
            document_files: HashMap::new(),
            linked_markers: true,
            generated_parts: true,
            link_targets: None,
            trees: RefCell::new(HashMap::new()),
            heading_paths: RefCell::new(Vec::new()),
            embedded_paths: RefCell::new(HashMap::new()),
            current_root_type: RefCell::new(None),
            nav: RefCell::new(None),
            gen: RefCell::new(None),
            sync: OnceCell::new(),
            sorted_keys: RefCell::new(HashMap::new()),
            reach: RefCell::new(HashMap::new()),
            export_options: RefCell::new(SpecMarkdownExportOptions::default()),
        }
    }

    /// The codec with `options` for every export it makes (styled-div
    /// headings, the readable header of a stripped rendition).
    pub fn with_export_options(
        self,
        options: SpecMarkdownExportOptions,
    ) -> SpecDocumentMarkdown<'a> {
        *self.export_options.borrow_mut() = options;
        self
    }

    /// [`export_root_with_map`](Self::export_root_with_map) with `options`
    /// for this export alone. Errors are `export_root`'s.
    pub fn export_root_with_options(
        &self,
        root: &SpecRoot,
        options: &SpecMarkdownExportOptions,
    ) -> Result<SpecMarkdownRendition, String> {
        let before = self.export_options.replace(options.clone());
        let result = self.export_root_with_map(root);
        *self.export_options.borrow_mut() = before;
        result
    }

    /// The codec with `file_stem` for the files a reference to another
    /// document root links to.
    pub fn with_file_stem(mut self, file_stem: &str) -> SpecDocumentMarkdown<'a> {
        self.file_stem = file_stem.to_string();
        self
    }

    /// The codec with `document_files` naming the rendition file of a
    /// document root (keyed by its section id or type).
    pub fn with_document_files(
        mut self,
        document_files: HashMap<String, String>,
    ) -> SpecDocumentMarkdown<'a> {
        self.document_files = document_files;
        self
    }

    /// The codec with the set's `link_targets` (see
    /// [`link_targets`](Self::link_targets)); `None` writes every link the
    /// model implies.
    pub fn with_link_targets(
        mut self,
        link_targets: Option<HashMap<String, HashSet<String>>>,
    ) -> SpecDocumentMarkdown<'a> {
        self.link_targets = link_targets;
        self
    }

    /// Whether a link into `root` at `anchor` is written: always without
    /// [`link_targets`](Self::link_targets), else only when the set holds
    /// `root` and its rendition the anchor.
    pub(crate) fn has_target(&self, root: &SpecRoot, anchor: &str) -> bool {
        let Some(targets) = &self.link_targets else {
            return true;
        };
        let key = if root.section_id.is_empty() {
            &root.type_
        } else {
            &root.section_id
        };
        targets
            .get(key)
            .or_else(|| targets.get(&root.type_))
            .is_some_and(|anchors| anchors.contains(anchor))
    }

    /// Whether the set holds `root` but its rendition lacks `anchor`: the
    /// element is not there. False without
    /// [`link_targets`](Self::link_targets) or when `root` is not in the set.
    pub(crate) fn lacks_target(&self, root: &SpecRoot, anchor: &str) -> bool {
        let Some(targets) = &self.link_targets else {
            return false;
        };
        let key = if root.section_id.is_empty() {
            &root.type_
        } else {
            &root.section_id
        };
        targets
            .get(key)
            .or_else(|| targets.get(&root.type_))
            .is_some_and(|anchors| !anchors.contains(anchor))
    }

    /// The codec writing the `linked` markers (SOM §11.11) and the generated
    /// parts (SOM §11.12), or not.
    pub fn with_navigation(
        mut self,
        linked_markers: bool,
        generated_parts: bool,
    ) -> SpecDocumentMarkdown<'a> {
        self.linked_markers = linked_markers;
        self.generated_parts = generated_parts;
        self
    }

    /// The Blueprint's root and the model's anchor pairs, from the model
    /// alone; none when the model's synced positions cannot be paired.
    fn sync_pairs(&self) -> &(String, Vec<SpecSyncPair>) {
        self.sync
            .get_or_init(|| match SpecDocumentSet::new(self.model, Vec::new()) {
                Ok(set) => (set.blueprint_root.clone(), set.pairs().to_vec()),
                Err(_) => (String::new(), Vec::new()),
            })
    }

    /// The rendition file of `root`: `<file_stem>.<root id in lower
    /// case>.tomspecs.md` (without the stem when it is empty), or the name
    /// [`document_files`](Self::document_files) gives it.
    fn file_of_root(&self, root: &SpecRoot) -> String {
        let id = if root.section_id.is_empty() {
            &root.type_
        } else {
            &root.section_id
        };
        if let Some(mapped) = self
            .document_files
            .get(id)
            .or_else(|| self.document_files.get(&root.type_))
        {
            return mapped.clone();
        }
        let name = format!("{}.tomspecs.md", id.to_lowercase());
        if self.file_stem.is_empty() {
            name
        } else {
            format!("{}.{}", self.file_stem, name)
        }
    }

    /// Whether a generated part stands at or beneath `path` of the current
    /// export, which writes its heading even without a value.
    fn forced(&self, path: &str) -> bool {
        let gen = self.gen.borrow().clone();
        gen.is_some_and(|g| g.forces(self, path))
    }

    fn tree_for(&self, root_type: &str) -> Result<Rc<SomMetaTree>, String> {
        if let Some(tree) = self.trees.borrow().get(root_type) {
            return Ok(tree.clone());
        }
        let tree = Rc::new(build_som_meta_tree(self.model, root_type)?);
        self.trees
            .borrow_mut()
            .insert(root_type.to_string(), tree.clone());
        Ok(tree)
    }

    // --- Naming / heading helpers (SOM §11.2 / §11.8) ---------------------------

    /// The section id written into (and matched from) a heading for `node`
    /// (SOM §11.2/§11.8): the field-level `@SectionId` when present; for
    /// section/complex nodes whose field carries none, the target **class**'s
    /// `@SectionId` (the id the generated schema types are keyed by); else the path
    /// segment (the member name).
    fn heading_id_of(&self, node: &SomMetaNode) -> String {
        if !node.section_id.is_empty() {
            return node.section_id.clone();
        }
        // The class id is the node's class_section_id, as the YAML key uses —
        // never class_named(node.class_name): a wrapper section (TextSection,
        // ...) carries its OWNER's class name, and that lookup returned the
        // owner's id.
        if (node.kind == SOM_META_KIND_SECTION || node.kind == SOM_META_KIND_COMPLEX)
            && !node.class_section_id.is_empty()
        {
            return node.class_section_id.clone();
        }
        node.segment().to_string()
    }

    // --- Transparency (SOM §11.2, mirroring the schema generator , SOM §13) ----------
    //
    // The `docspecs-schema` generator (SOM §13) is normative: only **section-bearing**
    // nodes (those with a real `@SectionId`, field- or class-level) become
    // section types; id-less members are *transparent* — they are not sections
    // of their own. The markdown format mirrors that exactly:
    //
    //   - a transparent value member (content/scalar/enum/form without an id)
    //     is emitted headinglessly into its owner's *body region* (text, or a
    //     form block of tables and `Field:` paragraphs);
    //   - a transparent section/complex member gets no heading; its id-bearing
    //     descendants surface as the owner's direct child headings (the
    //     schema's "nearest section-bearing descendant" hoisting), with
    //     document paths still running through the transparent segments;
    //   - lists are never transparent — the `-LST` container always heads (SOM
    //     §11.2) at the owner's child level and the items sit one level below it
    //     (`@SectionIdPattern` / `<member>-<pos>`).
    //
    // Principled canonicalisation losses (documented, accepted): multiple
    // transparent content members of one owner merge into the first on parse,
    // and a form-field label colliding across an owner's transparent forms
    // binds to the nearest form in slot order.

    /// A section/complex member with no field- or class-level `@SectionId`:
    /// heading-less, its children hoist to the owner.
    fn is_transparent_section(&self, n: &SomMetaNode) -> bool {
        if n.kind != SOM_META_KIND_SECTION && n.kind != SOM_META_KIND_COMPLEX {
            return false;
        }
        if !n.section_id.is_empty() {
            return false;
        }
        // class_section_id, not class_named(n.class_name): see heading_id_of.
        // A wrapper section (TextSection, ...) has neither id, so it is
        // transparent (SOM §11.6).
        n.class_section_id.is_empty()
    }

    /// The ordered *body slots* of `node`: every transparent value member and
    /// every transparent section (whose own path may carry body text),
    /// collected depth-first through transparent sections. These are the value
    /// positions that share the owner's heading body.
    fn body_slots(&self, node: &SomMetaNode) -> Vec<MdNodeRel> {
        let mut out = Vec::new();
        self.collect_body_slots(node, "", &mut out);
        out
    }

    fn collect_body_slots(&self, n: &SomMetaNode, prefix: &str, out: &mut Vec<MdNodeRel>) {
        for child in &n.children {
            if child.recursive {
                continue;
            }
            let rel = if prefix.is_empty() {
                child.segment().to_string()
            } else {
                format!("{}/{}", prefix, child.segment())
            };
            if md_is_transparent_value(child) {
                out.push(MdNodeRel {
                    node: child.clone(),
                    rel,
                });
            } else if self.is_transparent_section(child) {
                out.push(MdNodeRel {
                    node: child.clone(),
                    rel: rel.clone(),
                });
                self.collect_body_slots(child, &rel, out);
            }
        }
    }

    /// The ordered *effective children* of `node`: every section-bearing child
    /// and every list, hoisted through transparent sections — exactly the
    /// headings (and item-heading owners) the generated schema knows at this
    /// position. Each entry carries the relative path from `node` (which runs
    /// through the transparent segments).
    fn effective_children(&self, node: &SomMetaNode) -> Vec<MdNodeRel> {
        let mut out = Vec::new();
        self.collect_effective_children(node, "", &mut out);
        out
    }

    fn collect_effective_children(&self, n: &SomMetaNode, prefix: &str, out: &mut Vec<MdNodeRel>) {
        for child in &n.children {
            if child.recursive {
                continue;
            }
            let rel = if prefix.is_empty() {
                child.segment().to_string()
            } else {
                format!("{}/{}", prefix, child.segment())
            };
            if md_is_transparent_value(child) {
                continue; // body region
            }
            if self.is_transparent_section(child) {
                self.collect_effective_children(child, &rel, out);
            } else {
                out.push(MdNodeRel {
                    node: child.clone(),
                    rel,
                });
            }
        }
    }

    // --- Export (SOM §11.1–§11.8) ------------------------------------------------

    /// Renders the populated subtree of `root` as a DocSpecs-conform Markdown
    /// document. Returns an error — the Rust analogue of the other ports'
    /// throw — on the two conditions this format cannot represent without
    /// losing the round-trip: a content value containing an unterminated fenced
    /// code block (which would shield the remainder of the document from
    /// heading detection), and a form holding a field the model does not
    /// declare (SOM §9, "Form-field order").
    pub fn export_root(&self, root: &SpecRoot) -> Result<String, String> {
        Ok(self.export_root_with_map(root)?.markdown)
    }

    /// [`export_root`](Self::export_root), plus the document path behind every
    /// heading it wrote — the one place that knows which node a heading came
    /// from.
    ///
    /// A caller holding a rendition line (a DocSpecs schema finding, an editor
    /// cursor) resolves it through [`SpecMarkdownRendition::path_at_line`]
    /// instead of re-deriving the renderer's layout. Section ids repeat across
    /// a document, so the id alone does not say which node a line belongs to.
    /// Errors are `export_root`'s.
    pub fn export_root_with_map(&self, root: &SpecRoot) -> Result<SpecMarkdownRendition, String> {
        self.heading_paths.borrow_mut().clear();
        let markdown = self.export_root_text(root)?;
        let recorded = self.heading_paths.borrow();
        let mut heading_paths = BTreeMap::new();
        let mut fence = MarkdownFenceTracker::new();
        let mut next = 0;
        for (i, line) in markdown.split('\n').enumerate() {
            if next >= recorded.len() {
                break;
            }
            if !fence.in_fence() && md_emitted_heading(line) {
                heading_paths.insert(i + 1, recorded[next].clone());
                next += 1;
            }
            fence.feed(line);
        }
        Ok(SpecMarkdownRendition {
            markdown,
            heading_paths,
        })
    }

    fn export_root_text(&self, root: &SpecRoot) -> Result<String, String> {
        let tree = self.tree_for(&root.type_)?;
        let node = tree.root.clone();
        *self.current_root_type.borrow_mut() = Some(root.type_.clone());
        let nav = Rc::new(MdNavigation::new(self.model, root, tree.clone()));
        *self.gen.borrow_mut() = if self.generated_parts {
            Some(Rc::new(MdGenerated::new(nav.clone())))
        } else {
            None
        };
        *self.nav.borrow_mut() = Some(nav);
        self.sorted_keys.borrow_mut().clear();
        let result = self.export_root_body(root, &node);
        *self.current_root_type.borrow_mut() = None;
        *self.nav.borrow_mut() = None;
        *self.gen.borrow_mut() = None;
        result.map(|md| {
            // References first: the linked pass reads the paragraphs they
            // stand in.
            let resolved = md_resolve_linked_placeholders(md_resolve_reference_links(
                md_resolve_derived_placeholders(md),
            ));
            // A stored reference `[ID]` is written as a link to its heading
            // (SOM §11.3, *Markdown inside a value*); the parser reads it back
            // as `[ID]`.
            let anchors = md_rendition_anchors(&resolved);
            let markdown = if anchors.is_empty() {
                resolved
            } else {
                spec_link_value_references(&resolved, |id| md_resolve_anchor(&anchors, id))
            };
            // One newline ends the file: the last section's blank line would
            // make two (MD012).
            format!("{}\n", markdown.trim_end())
        })
    }

    fn export_root_body(&self, root: &SpecRoot, node: &Rc<SomMetaNode>) -> Result<String, String> {
        let mut b = MdBuffer::new();
        b.writeln(&format!(
            "<!-- docspec: {}/{} -->",
            spec_markdown_kebab_case(&root.title),
            self.model.model_version_string()
        ));
        if let Some(header) = &self.export_options.borrow().readable_header {
            b.writeln(header); // SOM §11.1: a stripped rendition's readable header.
        }
        b.writeln(SPEC_MARKDOWN_LINT_SCOPE_COMMENT);
        let root_seg = node.segment().to_string();
        // YRD3: a stored headline overrides the derived title at every heading.
        // YRD4: the `@Headline` default wins over the `@Document` title.
        let mut root_title = self.document.headline_or(&root_seg);
        if root_title.is_empty() {
            root_title = node.headline.clone();
        }
        if root_title.is_empty() {
            root_title = root.title.clone();
        }
        self.write_heading(
            &mut b,
            1,
            &root_seg,
            &root_title,
            &root_seg,
            &self.document.code_spec_or(&root_seg),
            &self.document.units_or(&root_seg),
            false,
        );
        self.write_section_body(&mut b, node, &root_seg)?;
        self.write_children(&mut b, node, &root_seg, 2)?;
        Ok(b.out)
    }

    /// Writes the body region of a section heading: the section path's own
    /// content value plus every transparent body slot (id-less content text
    /// and form blocks, hoisted through transparent sections) in model order.
    ///
    /// A slot whose text the parser would otherwise bind elsewhere is preceded
    /// by a slot marker (SOM §11.6): text after anything already written, a
    /// form preamble that is not the region's default target, and a form whose
    /// labels another form of the region shares. A body the parser reads
    /// correctly without markers gets none, so such documents render as
    /// before.
    fn write_section_body(
        &self,
        b: &mut MdBuffer,
        node: &SomMetaNode,
        path: &str,
    ) -> Result<(), String> {
        let slots = self.body_slots(node);
        if slots.is_empty() {
            if let Some(value) = self.document.content(path) {
                self.write_body(b, value, path)?;
            }
            return Ok(());
        }
        let form_slots: Vec<&MdNodeRel> = slots
            .iter()
            .filter(|s| s.node.kind == SOM_META_KIND_FORM)
            .collect();
        let has_forms = !form_slots.is_empty();
        let default_rel = md_default_body_rel(&slots);
        let mut written = false;

        fn marker(b: &mut MdBuffer, rel: &str) {
            b.writeln(&format!("<!-- slot: {} -->", rel));
            b.writeln("");
        }

        let text = |b: &mut MdBuffer,
                    written: &mut bool,
                    rel: &str,
                    value: Option<&String>,
                    value_path: &str|
         -> Result<(), String> {
            let value = match value {
                Some(v) => v,
                None => return Ok(()),
            };
            let prepared = self.prepare_value(value, value_path)?;
            if prepared.is_empty() {
                return Ok(());
            }
            if *written || rel != default_rel {
                marker(b, rel);
            }
            for line in prepared.split('\n') {
                if has_forms && md_label_shaped(line) {
                    b.writeln(&format!(" {}", line));
                } else {
                    b.writeln(line);
                }
            }
            b.writeln("");
            *written = true;
            Ok(())
        };

        text(b, &mut written, ".", self.document.content(path), path)?;
        for slot in &slots {
            let slot_path = format!("{}/{}", path, slot.rel);
            if slot.node.kind != SOM_META_KIND_FORM {
                text(
                    b,
                    &mut written,
                    &slot.rel,
                    self.document.content(&slot_path),
                    &slot_path,
                )?;
                continue;
            }
            if !self.form_has_values(&slot.node, &slot_path) {
                continue;
            }
            let has_preamble = match self.document.content(&slot_path) {
                Some(p) => !self.prepare_value(p, &slot_path)?.is_empty(),
                None => false,
            };
            let labels: Vec<String> = slot
                .node
                .form
                .as_ref()
                .map(|f| f.fields.iter().map(|x| x.name.to_lowercase()).collect())
                .unwrap_or_default();
            let collides = form_slots.iter().any(|o| {
                o.rel != slot.rel
                    && o.node.form.as_ref().is_some_and(|f| {
                        f.fields
                            .iter()
                            .any(|x| labels.contains(&x.name.to_lowercase()))
                    })
            });
            let needs_marker = if has_preamble {
                written || slot.rel != default_rel
            } else {
                collides && (written || form_slots[0].rel != slot.rel)
            };
            if needs_marker {
                marker(b, &slot.rel);
            }
            self.write_form(b, &slot.node, &slot_path)?;
            written = true;
        }
        Ok(())
    }

    fn write_children(
        &self,
        b: &mut MdBuffer,
        node: &SomMetaNode,
        base_path: &str,
        depth: usize,
    ) -> Result<(), String> {
        for entry in self.effective_children(node) {
            let child = &entry.node;
            let path = format!("{}/{}", base_path, entry.rel);
            if !self.document.has_values_under(&path) && !self.forced(&path) {
                continue;
            }
            match child.kind.as_str() {
                SOM_META_KIND_CONTENT | SOM_META_KIND_SCALAR | SOM_META_KIND_ENUM_VALUE => {
                    let value = match self.document.content(&path) {
                        Some(v) => v.clone(),
                        None if self.forced(&path) => String::new(),
                        None => continue,
                    };
                    self.write_heading(
                        b,
                        depth,
                        &self.heading_id_of(child),
                        &self.heading_title(&path, child),
                        &path,
                        &self.document.code_spec_or(&path),
                        &self.document.units_or(&path),
                        false,
                    );
                    self.write_body(b, &value, &path)?;
                }
                SOM_META_KIND_FORM => {
                    if !self.form_has_values(child, &path) {
                        continue;
                    }
                    self.write_heading(
                        b,
                        depth,
                        &self.heading_id_of(child),
                        &self.heading_title(&path, child),
                        &path,
                        &self.document.code_spec_or(&path),
                        &self.document.units_or(&path),
                        false,
                    );
                    self.write_form(b, child, &path)?;
                }
                SOM_META_KIND_SECTION | SOM_META_KIND_COMPLEX => {
                    let section_table =
                        self.write_section_table(&mut MdBuffer::new(), child, &path)?;
                    self.write_heading(
                        b,
                        depth,
                        &self.heading_id_of(child),
                        &self.heading_title(&path, child),
                        &path,
                        &self.document.code_spec_or(&path),
                        &self.document.units_or(&path),
                        section_table,
                    );
                    self.write_section_body(b, child, &path)?;
                    if !self.write_section_table(b, child, &path)? {
                        self.write_children(b, child, &path, depth + 1)?;
                    }
                }
                SOM_META_KIND_LIST => {
                    self.write_list_items(b, child, &path, depth)?;
                }
                _ => {}
            }
        }
        Ok(())
    }

    /// Writes a heading ([`md_write_heading`]) and records `path`, the document
    /// path it renders, for [`export_root_with_map`](Self::export_root_with_map).
    ///
    /// The `linked` marker follows the heading (SOM §11.11), then a generated
    /// table opening its section (SOM §11.12). `section_table`: the heading's
    /// children are written as a section table.
    #[allow(clippy::too_many_arguments)]
    fn write_heading(
        &self,
        b: &mut MdBuffer,
        depth: usize,
        id: &str,
        title: &str,
        path: &str,
        code_spec: &str,
        units: &str,
        section_table: bool,
    ) {
        self.heading_paths.borrow_mut().push(path.to_string());
        let anchor = self.anchor_for(path, id);
        let div = self.export_options.borrow().heading_divs && depth > 6;
        // SOM §11.2: the heading change ids follow codeSpec and units.
        let changes = self
            .document
            .changes(path)
            .map(|ids| crate::spec_document::join_changes(&ids));
        md_write_heading(
            b,
            depth,
            id,
            &anchor,
            title,
            code_spec,
            units,
            changes.as_deref(),
            div,
        );
        let nav = self.nav.borrow().clone();
        if let (Some(nav), true) = (&nav, self.linked_markers) {
            let entries = nav.entries(self, path, section_table);
            if !entries.is_empty() {
                b.writeln(&format!("[{}]{{.linked}}", entries.join("; ")));
                b.writeln("");
            } else if nav.markable(self, path) {
                b.writeln(MD_LINKED_PLACEHOLDER);
                b.writeln("");
            }
        }
        let gen = self.gen.borrow().clone();
        if let Some(gen) = gen.filter(|g| g.is_place(self, path)) {
            match gen.blocks(self).get(path) {
                Some(block) => {
                    for line in block {
                        b.writeln(line);
                    }
                }
                None => b.writeln(MD_DERIVED_PLACEHOLDER),
            }
            b.writeln("");
        }
    }

    /// Resolves the heading title for a node at `path`: the document's STORED
    /// headline when present, else the derived title (YRD3).
    fn heading_title(&self, path: &str, node: &SomMetaNode) -> String {
        let h = self.document.headline_or(path);
        if !h.is_empty() {
            return h;
        }
        md_title_of(node)
    }

    /// Emits list `node` as its `-LST` container heading (SOM §11.2/§11.5) at
    /// `depth`, wrapping the numbered item headings one level deeper. The
    /// container is a real section — the id the generated schema keys its container
    /// type by — but carries **no content of its own** (schema content
    /// min/max-text-length 0). Item identity is purely positional.
    fn write_list_items(
        &self,
        b: &mut MdBuffer,
        node: &SomMetaNode,
        list_path: &str,
        depth: usize,
    ) -> Result<(), String> {
        let items = self.document.list_items(list_path);
        if items.is_empty() && !self.forced(list_path) {
            return Ok(());
        }
        // The container heading: its id is the list's `-LST` `@SectionId` (else
        // the member segment for a pattern-less list); its title is the member
        // name.
        self.write_heading(
            b,
            depth,
            &self.heading_id_of(node),
            &self.heading_title(list_path, node),
            list_path,
            &self.document.code_spec_or(list_path),
            &self.document.units_or(list_path),
            false,
        );
        // Item heading stem. Complex lists derive it from the element class
        // name (SOM §11.5, `Entry` dropped). A scalar list (shape 6) has no
        // element class - its element `type_name` is literally `String`, which
        // would render "String 1", "String 2". Derive the stem from the list
        // FIELD instead (its member name, Title-Cased like the container
        // heading) so a populated scalar list gets meaningful headings (YRC5).
        let element = node.element_node.as_ref();
        let stem = md_item_stem_of(node);
        let pattern = md_item_pattern(node);
        let member_stem = md_member_stem(node);
        if self.write_reference_line(b, node, &items, &pattern)?
            || self.write_record_table(b, node, &items, &pattern)?
        {
            return Ok(());
        }
        for (i, item_path) in items.iter().enumerate() {
            let pos = i + 1;
            // YRD3: the item's heading id is its STORED
            // `@SectionId` when present; otherwise the resolved
            // `@SectionIdPattern` id (`GOAL-ITEM-xxx` → `GOAL-ITEM-1`);
            // pattern-less lists fall back to `<member>-<pos>`.
            let item_id = crate::spec_section_id::effective_list_item_section_id(
                self.document.item_section_id(item_path).map(|s| s.as_str()),
                &pattern,
                pos,
                &member_stem,
            );
            // Items sit one level below the container. Title: stored headline
            // when present, else the derived `<stem> <pos>` (YRD3).
            let mut item_title = self.document.headline_or(item_path);
            if item_title.is_empty() {
                item_title = format!("{} {}", stem, pos);
            }
            let section_table = match element {
                Some(e) if !e.recursive => {
                    self.write_section_table(&mut MdBuffer::new(), e, item_path)?
                }
                _ => false,
            };
            self.write_heading(
                b,
                depth + 1,
                &item_id,
                &item_title,
                item_path,
                &self.document.code_spec_or(item_path),
                &self.document.units_or(item_path),
                section_table,
            );
            match element {
                None => {
                    // Scalar list: the item's value is its body.
                    let value = self.document.content_or(item_path);
                    self.write_body(b, &value, item_path)?;
                }
                Some(e) => {
                    self.write_section_body(b, e, item_path)?;
                    if !e.recursive && !self.write_section_table(b, e, item_path)? {
                        self.write_children(b, e, item_path, depth + 2)?;
                    }
                }
            }
        }
        Ok(())
    }

    // --- Reading view: anchors, reference lines, record and section tables ----

    /// The anchor of the heading or table row standing for `path` (SOM §11.2):
    /// qualified below a list item and in a `@SameAs` copy, else `id` itself.
    fn anchor_for(&self, path: &str, id: &str) -> String {
        let nav = self.nav.borrow().clone();
        match nav {
            Some(nav) => nav.anchor_of(self, path),
            None => id.to_string(),
        }
    }

    /// Whether `n` is a `@SameAs` copy (SOM §11.2): its anchor and its
    /// descendants' are qualified with the section above it.
    fn is_copy_node(&self, n: &SomMetaNode) -> bool {
        if n.member_name.is_empty() {
            return false;
        }
        let Some(parent) = n.parent().ok().flatten() else {
            return false;
        };
        self.model
            .class_named(&parent.class_name)
            .and_then(|c| c.field_named(&n.member_name))
            .is_some_and(|f| f.has_annotation("SameAs"))
    }

    /// The item class's own form (its class-level `@Form`, a transparent body
    /// slot), or `None` when the class carries none or more than one.
    fn item_form(&self, element: &SomMetaNode) -> Option<MdNodeRel> {
        let mut forms = self
            .body_slots(element)
            .into_iter()
            .filter(|s| s.node.kind == SOM_META_KIND_FORM);
        let form = forms.next()?;
        if forms.next().is_some() {
            return None;
        }
        Some(form)
    }

    /// The document's keys of one kind, sorted, cached for the current export.
    fn sorted(&self, kind: &'static str) -> Rc<Vec<String>> {
        if let Some(found) = self.sorted_keys.borrow().get(kind) {
            return found.clone();
        }
        let d = self.document;
        let mut keys = match kind {
            "content" => d.content_paths(),
            "lists" => d.list_paths(),
            "units" => d.units_paths(),
            "changes" => d.changes_paths(),
            "forms" => d.form_paths(),
            _ => d.headline_paths(),
        };
        keys.sort();
        let keys = Rc::new(keys);
        self.sorted_keys.borrow_mut().insert(kind, keys.clone());
        keys
    }

    /// Whether any key of `kind` lies at or below `prefix`.
    fn any_under(&self, kind: &'static str, prefix: &str) -> bool {
        !md_keys_under(&self.sorted(kind), prefix).is_empty()
    }

    /// Whether `path` carries a `codeSpec`, `units` or `changes` key.
    fn has_keys(&self, path: &str) -> bool {
        self.document.code_spec(path).is_some_and(|v| !v.is_empty())
            || self.document.units(path).is_some_and(|v| !v.is_empty())
            || self.document.changes(path).is_some()
    }

    /// Whether the value at `path` is an embedded member (SOM §11.3 rule 7);
    /// cached per path.
    fn is_embedded(&self, path: &str) -> bool {
        if let Some(known) = self.embedded_paths.borrow().get(path) {
            return *known;
        }
        let known = crate::spec_embedded_api::spec_embedded_content_at(self.model, path).is_some();
        self.embedded_paths
            .borrow_mut()
            .insert(path.to_string(), known);
        known
    }

    /// Whether the item at `item_path` holds values only in its form at
    /// `form_path`, all of them table cells: no preamble, no other content,
    /// form or list, no `codeSpec` / `units`, no headline other than the
    /// item's own when `allow_headline`.
    fn is_form_only_item(
        &self,
        form: &SomMetaNode,
        item_path: &str,
        form_path: &str,
        allow_headline: bool,
    ) -> bool {
        if self.any_under("content", item_path)
            || self.any_under("lists", item_path)
            || self.any_under("units", item_path)
            || self.any_under("changes", item_path)
        {
            return false;
        }
        let forms = self.sorted("forms");
        if md_keys_under(&forms, item_path)
            .iter()
            .any(|k| k.as_str() != form_path)
        {
            return false;
        }
        let headlines = self.sorted("headlines");
        if md_keys_under(&headlines, item_path)
            .iter()
            .any(|h| !allow_headline || h.as_str() != item_path)
        {
            return false;
        }
        if self.has_keys(item_path) || self.has_keys(form_path) {
            return false;
        }
        if !self.undeclared_form_fields(form, form_path).is_empty() {
            return false;
        }
        let mut any_value = false;
        for f in md_fields_of(form) {
            let Some(value) = self.document.form_field(form_path, &f.name) else {
                continue;
            };
            if !md_is_cell_value(f, value) {
                return false;
            }
            any_value = true;
        }
        any_value
    }

    /// A list whose every item holds only one reference id becomes one `refs`
    /// div of links in list order. All or nothing; returns whether it was
    /// written.
    fn write_reference_line(
        &self,
        b: &mut MdBuffer,
        node: &SomMetaNode,
        items: &[String],
        pattern: &str,
    ) -> Result<bool, String> {
        let Some(element) = node.element_node.as_ref().filter(|e| !e.recursive) else {
            return Ok(false);
        };
        let reference = self.effective_children(element).into_iter().find(|c| {
            c.node.kind == SOM_META_KIND_FORM
                && c.node
                    .form
                    .as_ref()
                    .is_some_and(|f| f.fields.len() == 1 && !f.fields[0].refers_to.is_empty())
                && c.node.extra.iter().any(|e| e.annotation == "Reference")
        });
        let Some(reference) = reference else {
            return Ok(false);
        };
        let field = &reference.node.form.as_ref().unwrap().fields[0];
        let member = md_member_stem(node);
        let mut links: Vec<String> = Vec::new();
        for (i, item_path) in items.iter().enumerate() {
            let ref_path = format!("{}/{}", item_path, reference.rel);
            let positional = effective_list_item_section_id(None, pattern, i + 1, &member);
            if self
                .document
                .item_section_id(item_path)
                .is_some_and(|stored| *stored != positional)
            {
                return Ok(false);
            }
            if self.any_under("content", item_path)
                || self.any_under("lists", item_path)
                || self.any_under("units", item_path)
                || self.any_under("changes", item_path)
                || self.any_under("headlines", item_path)
                || self.has_keys(item_path)
                || self.has_keys(&ref_path)
            {
                return Ok(false);
            }
            let forms = self.sorted("forms");
            if md_keys_under(&forms, item_path)
                .iter()
                .any(|k| **k != ref_path)
            {
                return Ok(false);
            }
            if self.document.form_field_names(&ref_path) != [field.name.clone()] {
                return Ok(false);
            }
            let raw = self
                .document
                .form_field(&ref_path, &field.name)
                .map(|s| s.as_str())
                .unwrap_or("");
            let id = md_trim_js_ws(raw);
            if !md_is_id_shape(id) {
                return Ok(false);
            }
            links.push(self.link_for(field, id).unwrap_or_else(|| id.to_string()));
        }
        b.writeln("::: {.refs}");
        b.writeln(&links.join(", "));
        b.writeln(":::");
        b.writeln("");
        Ok(true)
    }

    /// A list whose every item is one form of table cells becomes a `records`
    /// div with one table: `Id` (with its anchor), `Title` when any item has a
    /// stored headline, one column per declared field any item populates. All
    /// or nothing; returns whether it was written.
    fn write_record_table(
        &self,
        b: &mut MdBuffer,
        node: &SomMetaNode,
        items: &[String],
        pattern: &str,
    ) -> Result<bool, String> {
        let Some(element) = node.element_node.as_ref().filter(|e| !e.recursive) else {
            return Ok(false);
        };
        let Some(slot) = self.item_form(element) else {
            return Ok(false);
        };
        let form = &slot.node;
        let form_path = |item_path: &str| format!("{}/{}", item_path, slot.rel);
        for item_path in items {
            if !self.is_form_only_item(form, item_path, &form_path(item_path), true) {
                return Ok(false);
            }
        }
        let doc = self.document;
        let columns: Vec<&SomFormFieldMeta> = md_fields_of(form)
            .iter()
            .filter(|f| {
                items
                    .iter()
                    .any(|i| doc.form_field(&form_path(i), &f.name).is_some())
            })
            .collect();
        let with_title = items.iter().any(|i| doc.headline(i).is_some());
        let mut header = vec!["Id".to_string()];
        if with_title {
            header.push("Title".to_string());
        }
        header.extend(columns.iter().map(|f| spec_markdown_form_label(&f.name)));
        // The div's fences stand apart from the table: a table touching
        // other lines is not one to a Markdown linter (MD058), and the closing
        // fence would read as a row of it.
        b.writeln("::: {.records}");
        b.writeln("");
        b.writeln(&spec_markdown_table_row(&header));
        b.writeln(&spec_markdown_table_row(&vec!["---"; header.len()]));
        let member = md_member_stem(node);
        for (i, item_path) in items.iter().enumerate() {
            let id = effective_list_item_section_id(
                doc.item_section_id(item_path).map(|s| s.as_str()),
                pattern,
                i + 1,
                &member,
            );
            // A summary naming its detail element by its own id links it from
            // the Id cell (SOM §11.5, §11.11).
            let nav = self.nav.borrow().clone();
            let linked = nav.and_then(|nav| {
                let list_path = &item_path[..item_path.rfind('-').unwrap_or(item_path.len())];
                nav.summary_id_cell(self, item_path, list_path, &id)
            });
            let cell = linked.unwrap_or_else(|| {
                format!("<a id=\"{}\"></a>{}", self.anchor_for(item_path, &id), id)
            });
            let mut cells = vec![cell];
            if with_title {
                let title = doc.headline_or(item_path);
                cells.push(title.replace('\n', "<br>").replace('|', "\\|"));
            }
            for f in &columns {
                cells.push(match doc.form_field(&form_path(item_path), &f.name) {
                    Some(v) => self.linked_cell_text(f, v),
                    None => String::new(),
                });
            }
            b.writeln(&spec_markdown_table_row(&cells));
        }
        b.writeln("");
        b.writeln(":::");
        b.writeln("");
        Ok(true)
    }

    /// The section-table rows of the populated fields of `form` at
    /// `form_path`, the first carrying `section_cell`.
    fn add_section_rows(
        &self,
        rows: &mut Vec<String>,
        section_cell: &str,
        form: &SomMetaNode,
        form_path: &str,
    ) {
        let mut first = true;
        for f in md_fields_of(form) {
            let Some(value) = self.document.form_field(form_path, &f.name) else {
                continue;
            };
            rows.push(spec_markdown_table_row(&[
                if first {
                    section_cell.to_string()
                } else {
                    String::new()
                },
                spec_markdown_form_label(&f.name),
                self.linked_cell_text(f, value),
            ]));
            first = false;
        }
    }

    /// A section whose populated children are all single forms of table cells
    /// with default headlines (or lists of such single-form items) becomes one
    /// `| Section | TomSpecField | Value |` table after its own body; the
    /// children's headings are not written. All or nothing; returns whether it
    /// was written.
    fn write_section_table(
        &self,
        b: &mut MdBuffer,
        node: &SomMetaNode,
        path: &str,
    ) -> Result<bool, String> {
        let doc = self.document;
        let mut rows: Vec<String> = Vec::new();
        let mut children = 0;
        for entry in self.effective_children(node) {
            let child = &entry.node;
            let child_path = format!("{}/{}", path, entry.rel);
            if !doc.has_values_under(&child_path) {
                continue;
            }
            children += 1;
            let child_id = self.heading_id_of(child);
            if child.kind == SOM_META_KIND_FORM {
                if !self.is_form_only_item(child, &child_path, &child_path, false) {
                    return Ok(false);
                }
                let cell = format!(
                    "<a id=\"{}\"></a>{}",
                    self.anchor_for(&child_path, &child_id),
                    child_id
                );
                self.add_section_rows(&mut rows, &cell, child, &child_path);
            } else if child.kind == SOM_META_KIND_LIST {
                let Some(element) = child.element_node.as_ref().filter(|e| !e.recursive) else {
                    return Ok(false);
                };
                if doc.headline(&child_path).is_some() || self.has_keys(&child_path) {
                    return Ok(false);
                }
                let Some(slot) = self.item_form(element) else {
                    return Ok(false);
                };
                let pattern = md_item_pattern(child);
                let member = md_member_stem(child);
                for (i, item_path) in doc.list_items(&child_path).iter().enumerate() {
                    let form_path = format!("{}/{}", item_path, slot.rel);
                    if !self.is_form_only_item(&slot.node, item_path, &form_path, false) {
                        return Ok(false);
                    }
                    let item_id = effective_list_item_section_id(
                        doc.item_section_id(item_path).map(|s| s.as_str()),
                        &pattern,
                        i + 1,
                        &member,
                    );
                    let cell = format!(
                        "<a id=\"{}\"></a>{} / {}",
                        self.anchor_for(item_path, &item_id),
                        child_id,
                        item_id
                    );
                    self.add_section_rows(&mut rows, &cell, &slot.node, &form_path);
                }
            } else {
                return Ok(false);
            }
        }
        if children == 0 || rows.is_empty() {
            return Ok(false);
        }
        b.writeln("| Section | TomSpecField | Value |");
        b.writeln("| --- | --- | --- |");
        for row in &rows {
            b.writeln(row);
        }
        b.writeln("");
        Ok(true)
    }

    /// `value` as a table cell, every reference id of a `refersTo` field
    /// written as a link to its section.
    fn linked_cell_text(&self, f: &SomFormFieldMeta, value: &str) -> String {
        if f.refers_to.is_empty() || f.code {
            return md_cell_text(f, value);
        }
        let joined = SpecDocumentMarkdown::wrapped_paragraph_joined(value);
        let value = joined.as_deref().unwrap_or(value);
        let mut links: Vec<String> = Vec::new();
        for part in value.split(',') {
            let id = md_trim_js_ws(part);
            if !md_is_id_shape(id) {
                return md_cell_text(f, value);
            }
            match self.link_for(f, id) {
                Some(link) => links.push(link),
                None => return md_cell_text(f, value),
            }
        }
        links.join(", ")
    }

    /// `[ID](<file>#<anchor>)` for a reference id of form field `f`,
    /// `[ID](#<anchor>)` when the target lives in the document being
    /// rendered; `None` when no target of `f` names a section id
    /// (`<SECTIONID>.@sectionId`), which has no anchor. The anchor is the id,
    /// or the qualified anchor of the one heading whose anchor ends in it (an
    /// item below a list item, SOM §11.2); a link with no such heading is
    /// written as the id alone.
    fn link_for(&self, f: &SomFormFieldMeta, id: &str) -> Option<String> {
        let class_ids: Vec<&str> = f
            .refers_to
            .iter()
            .filter_map(|t| t.strip_suffix(".@sectionId"))
            .collect();
        if class_ids.is_empty() {
            return None;
        }
        let current = self.current_root_type.borrow().clone();
        if let Some(current) = &current {
            let reached = self.reached_by(current);
            for class_id in &class_ids {
                if let Some(name) = self.class_by_section_id(class_id) {
                    if reached.contains(&name) {
                        return Some(md_reference_placeholder(id, id));
                    }
                }
            }
        }
        match self.root_for(self.class_by_section_id(class_ids[0]), current.as_deref()) {
            Some(target) => match self.target_anchor(target, id) {
                Some(anchor) => Some(format!(
                    "[{}]({}#{})",
                    id,
                    self.file_of_root(target),
                    anchor
                )),
                None => Some(id.to_string()),
            },
            None => Some(md_reference_placeholder(id, id)),
        }
    }

    /// The anchor of the heading `id` names in `root`'s rendition: `id`
    /// itself, else the one qualified anchor ending in `/<id>` (SOM §11.2);
    /// `None` when [`link_targets`](Self::link_targets) list neither, or more
    /// than one ends in it. Without them the id is taken as it is.
    fn target_anchor(&self, root: &SpecRoot, id: &str) -> Option<String> {
        let Some(targets) = &self.link_targets else {
            return Some(id.to_string());
        };
        let key = if root.section_id.is_empty() {
            &root.type_
        } else {
            &root.section_id
        };
        let anchors = targets.get(key).or_else(|| targets.get(&root.type_))?;
        md_resolve_anchor(anchors, id)
    }

    /// The name of the class carrying `section_id` (the first by name when
    /// several do), or `None`.
    fn class_by_section_id(&self, section_id: &str) -> Option<String> {
        self.model
            .classes
            .values()
            .filter(|c| c.section_id == section_id)
            .map(|c| c.name.clone())
            .min()
    }

    /// The class names the meta tree of the root of type `root_type` reaches.
    fn reached_by(&self, root_type: &str) -> Rc<HashSet<String>> {
        if let Some(found) = self.reach.borrow().get(root_type) {
            return found.clone();
        }
        let mut names = HashSet::new();
        if let Ok(tree) = self.tree_for(root_type) {
            let mut stack: Vec<Rc<SomMetaNode>> = vec![tree.root.clone()];
            while let Some(n) = stack.pop() {
                names.insert(n.class_name.clone());
                if n.recursive {
                    continue;
                }
                stack.extend(n.children.iter().cloned());
                if let Some(e) = &n.element_node {
                    stack.push(e.clone());
                }
            }
        }
        let names = Rc::new(names);
        self.reach
            .borrow_mut()
            .insert(root_type.to_string(), names.clone());
        names
    }

    /// The root a reference to `class_name` points into: the root other than the current one that reaches the class, the
    /// most specific (fewest classes) first, so a detailed document wins over
    /// a projection such as the Solution Blueprint. The CodeSpecs projection
    /// is no document anyone renders, so it is never a target.
    fn root_for(&self, class_name: Option<String>, current: Option<&str>) -> Option<&'a SpecRoot> {
        let class_name = class_name?;
        let mut best: Option<(&SpecRoot, usize)> = None;
        for r in &self.model.roots {
            if Some(r.type_.as_str()) == current || self.model.is_generation_input(r) {
                continue;
            }
            let reached = self.reached_by(&r.type_);
            if !reached.contains(&class_name) {
                continue;
            }
            let better = match best {
                Some((_, n)) => reached.len() < n,
                None => true,
            };
            if better {
                best = Some((r, reached.len()));
            }
        }
        best.map(|(r, _)| r)
    }

    /// `value` on one line when it is one paragraph wrapped over several lines
    /// — no blank line, and no line that Markdown reads as a block or a
    /// block's start (a list item, a quote, a fence, a fenced div, a table
    /// row, a heading, a setext underline or a thematic break), that ends in a
    /// hard break (a trailing backslash or spaces) or that starts with a
    /// space: its soft line breaks, which Markdown reads as spaces, become
    /// spaces (SOM §11.4 rule 13). `None` for any other value, a one-line
    /// value among them.
    pub fn wrapped_paragraph_joined(value: &str) -> Option<String> {
        if !value.contains('\n') {
            return None;
        }
        let lines: Vec<&str> = value.split('\n').collect();
        for line in &lines {
            if line.is_empty()
                || *line != md_trim_js_ws(line)
                || line.ends_with('\\')
                || md_block_start(line)
                || md_wrapped_line_block(line)
            {
                return None;
            }
        }
        Some(lines.join(" "))
    }

    /// The stored field names at form `path` that `node` does not declare,
    /// sorted (SOM §9, "Form-field order").
    ///
    /// The emit walk is meta-driven — it iterates the model's declared fields —
    /// so a stored field the model does not know is invisible to it and cannot
    /// be dropped *loudly*. Seeing it at all needs this deliberate reverse
    /// check: store keys minus meta keys, which is the check the yaml codec
    /// already has (SOM §12.8).
    fn undeclared_form_fields(&self, node: &SomMetaNode, path: &str) -> Vec<String> {
        let declared: std::collections::HashSet<&str> = match &node.form {
            Some(form) => form.fields.iter().map(|f| f.name.as_str()).collect(),
            None => std::collections::HashSet::new(),
        };
        let mut out: Vec<String> = self
            .document
            .form_field_names(path)
            .into_iter()
            .filter(|n| !declared.contains(n.as_str()))
            .collect();
        out.sort();
        out
    }

    /// Returns an error when the form at `path` holds a field the model does
    /// not declare (SOM §9, "Form-field order" — md refuses, matching yaml).
    ///
    /// Emitting it is impossible: the DocSpecs markdown grammar has no spelling
    /// for a field outside the model, and omitting it would lose a stored value
    /// in a file that looks complete. On import a partial document is normal
    /// and the codec reports-and-skips (SOM §11.7); on export the document is
    /// complete and a lossy rendering is a trap, so the codec refuses instead.
    fn check_form_declared(&self, node: &SomMetaNode, path: &str) -> Result<(), String> {
        match self.undeclared_form_fields(node, path).first() {
            None => Ok(()),
            Some(name) => Err(format!(
                "form at \"{}\" holds a field \"{}\" unknown to the model; it \
                 cannot be represented in the DocSpecs markdown format",
                path, name
            )),
        }
    }

    /// Whether the `@Form` node at `path` has anything to emit: its preamble
    /// content (SOM §11.4 rule 7 — the DocSpecs `${text[]}` region), or any
    /// populated field.
    ///
    /// An undeclared stored field counts too — not because it can be emitted,
    /// but so the section is still *visited* and [`Self::write_form`] refuses.
    /// Without it a form holding nothing but undeclared fields would vanish
    /// unseen, which is the silent drop this check exists to prevent.
    fn form_has_values(&self, node: &SomMetaNode, path: &str) -> bool {
        if self.document.has_content(path) {
            return true;
        }
        if let Some(form) = &node.form {
            if form
                .fields
                .iter()
                .any(|f| self.document.form_field(path, &f.name).is_some())
            {
                return true;
            }
        }
        !self.undeclared_form_fields(node, path).is_empty()
    }

    /// Writes a `@Form` section body (SOM §11.4): the preamble, then the
    /// declared fields in model order — each run of consecutive cell values
    /// one `| TomSpecField | Value |` table, each paragraph value a `Field:`
    /// group at its place (table – text – table). Groups are one blank line
    /// apart. A value line that would read as a table header is escaped by
    /// [`Self::prepare_value`]. Returns an error when the form holds a field
    /// the model does not declare.
    fn write_form(&self, b: &mut MdBuffer, node: &SomMetaNode, path: &str) -> Result<(), String> {
        self.check_form_declared(node, path)?;
        let mut groups: Vec<Vec<String>> = Vec::new();
        let mut table: Option<usize> = None;
        for f in md_fields_of(node) {
            let value = match self.document.form_field(path, &f.name) {
                Some(v) => v.clone(),
                None => continue,
            };
            let label = spec_markdown_form_label(&f.name);
            if md_is_cell_value(f, &value) {
                let at = match table {
                    Some(at) => at,
                    None => {
                        groups.push(vec![
                            "| TomSpecField | Value |".to_string(),
                            "| --- | --- |".to_string(),
                        ]);
                        groups.len() - 1
                    }
                };
                table = Some(at);
                groups[at].push(format!(
                    "| {} | {} |",
                    label,
                    self.linked_cell_text(f, &value)
                ));
                continue;
            }
            table = None;
            // SOM §11.4 rule 8: a single-line code value is written as an
            // inline code span, so markdown leaves it literal (`](` is not a
            // link).
            let prepared = if f.code && md_is_inline_code(&value) {
                md_encode_code_span(&value)
            } else if f.url {
                self.prepare_value(&spec_url_autolink(&value), path)?
            } else {
                self.prepare_value(&value, path)?
            };
            let mut lines = prepared.split('\n');
            let first = lines.next().unwrap_or("");
            let mut group = vec![format!("{}: {}", label, first)];
            for line in lines {
                // Any continuation line that could be mistaken for a
                // field-label line gains one leading space; parse strips it.
                if md_label_shaped(line) {
                    group.push(format!(" {}", line));
                } else {
                    group.push(line.to_string());
                }
            }
            groups.push(group);
        }

        if let Some(preamble) = self.document.content(path) {
            let prepared = self.prepare_value(preamble, path)?;
            if !prepared.is_empty() {
                // Every preamble line gets the same label-shaped escape a
                // continuation line gets: the parser reaches a field label
                // before it knows which text is preamble, so a `Word:` line at
                // column 0 would mis-split.
                for line in prepared.split('\n') {
                    if md_label_shaped(line) {
                        b.writeln(&format!(" {}", line));
                    } else {
                        b.writeln(line);
                    }
                }
                if !groups.is_empty() {
                    b.writeln("");
                }
            }
        }
        for (i, group) in groups.iter().enumerate() {
            if i > 0 {
                b.writeln("");
            }
            for line in group {
                b.writeln(line);
            }
        }
        b.writeln("");
        Ok(())
    }

    /// Writes `value` as a section body followed by a blank line; no-op for
    /// blank values.
    fn write_body(&self, b: &mut MdBuffer, value: &str, path: &str) -> Result<(), String> {
        let prepared = self.prepare_value(value, path)?;
        if prepared.is_empty() {
            return Ok(());
        }
        b.writeln(&prepared);
        b.writeln("");
        Ok(())
    }

    /// The emit-side value normalisation (SOM §11.3): trim leading/trailing
    /// blank lines, escape heading-like lines outside fences. Blank lines
    /// inside the value are kept. Returns an error for an unterminated fence.
    fn prepare_value(&self, value: &str, path: &str) -> Result<String, String> {
        // An embedded member's YAML is the one fenced `yaml` block of its
        // section (SOM §11.3 rule 7), passed through verbatim.
        let fenced;
        let value = if self.is_embedded(path) {
            fenced = crate::spec_embedded_api::embedded_yaml_fence(value);
            fenced.as_str()
        } else {
            value
        };
        let collapsed = md_trim_blank_ends(value);
        let mut fence = MarkdownFenceTracker::new();
        let mut out: Vec<String> = Vec::new();
        for line in collapsed.split('\n') {
            if fence.in_fence() {
                out.push(line.to_string()); // SOM §11.3: fences shield their lines.
            } else if md_escapable(line) || markdown_escapable_div(line) {
                out.push(format!("\\{}", line));
            } else if md_header_shaped(line, 0) {
                out.push(format!(" {}", line)); // DI-2: a value line is never a layout table.
            } else {
                out.push(line.to_string());
            }
            fence.feed(line);
        }
        if fence.in_fence() {
            return Err(format!(
                "content at \"{}\" contains an unterminated fenced code block; \
it cannot be represented in the DocSpecs markdown format",
                path
            ));
        }
        Ok(out.join("\n"))
    }

    // --- Import (SOM §11.7) -------------------------------------------------------

    /// Parses `text` into staged values + a rejection report, **without**
    /// mutating the document. [`SpecDocument::apply_markdown_result`] applies the result as a full
    /// overwrite.
    pub fn parse(&self, text: &str) -> SpecMarkdownResult {
        let mut p = MdParser::new(self);
        p.run(text.split('\n'));
        // Every Markdown value is staged in its canonical form, a resolved
        // reference `[ID](#…/ID)` read back as `[ID]` (SOM §11.3, *Markdown
        // inside a value*).
        let reflection = SpecReflection::new(self.model);
        for (path, value) in p.content.iter_mut() {
            // An embedded member stores the inner text of its one fenced
            // `yaml` block; text that is not one such block is kept as written
            // (SOM §11.3 rule 7), for the validators to report.
            if crate::spec_embedded_api::spec_embedded_content_at(self.model, path).is_some() {
                *value = crate::spec_embedded_api::embedded_text_of_rendition(value);
            } else if spec_value_is_markdown(&reflection, path, None) {
                *value = spec_normalize_value_markdown(value);
            }
        }
        for (path, fields) in p.forms.iter_mut() {
            for (field, value) in fields.iter_mut() {
                if spec_value_is_markdown(&reflection, path, Some(field)) {
                    *value = spec_normalize_value_markdown(value);
                }
            }
        }
        SpecMarkdownResult {
            content: p.content,
            forms: p.forms,
            lists: md_lists_json(&p.list_order, &p.lists),
            headlines: p.headlines,
            code_specs: p.code_specs,
            units: p.units,
            changes: p.changes,
            rejections: p.rejections,
            root_prefixes: p.root_prefixes,
            kept_content: p.kept_content,
            readable_header: p.readable_header,
        }
    }
}

/// `## <!--[ID]--> <a id="ANCHOR"></a> Title` at `depth`. SOM §11.2 is normative — heading level =
/// 1 + section depth, **uncapped**: deep models (the Solution Blueprint nests
/// past markdown's native 6 levels) keep their structure; the parse grammar
/// accepts `#{7,}` accordingly. Capping would silently flatten distinct
/// nesting positions into siblings and break schema validation. With `div`
/// (the reading view's heading divs) the heading is a styled-div line.
#[allow(clippy::too_many_arguments)]
fn md_write_heading(
    b: &mut MdBuffer,
    depth: usize,
    id: &str,
    anchor: &str,
    title: &str,
    code_spec: &str,
    units: &str,
    changes: Option<&str>,
    div: bool,
) {
    // codespecs_mapping.md §9.2: when a codeSpec mapping is present it rides
    // inside the same headline comment as a `codeSpec="…"` key: `## <!--[ID]
    // codeSpec="A,B"--> Title`. Non-empty `units` follow as a second key,
    // `units="…"`, after `codeSpec` (SOM §11.2). Byte-identical to the id-only
    // form when both are empty.
    let mut code = String::new();
    if !code_spec.is_empty() {
        code.push_str(&format!(" codeSpec=\"{}\"", code_spec));
    }
    if !units.is_empty() {
        code.push_str(&format!(" units=\"{}\"", units));
    }
    if let Some(changes) = changes {
        code.push_str(&format!(" changes=\"{}\"", changes));
    }
    // Reading view (DI-3): the section id as an HTML anchor after the id
    // comment and its keys, so `#<ID>` links jump in every viewer; below a
    // list item or in a `@SameAs` copy the anchor is qualified (SOM §11.2).
    if div {
        // A styled-div heading (SOM §11.2, DocSpecs *Styled-div headings*):
        // one line, the title HTML-escaped, the indent growing with the depth.
        let escaped = title
            .replace('&', "&amp;")
            .replace('<', "&lt;")
            .replace('>', "&gt;")
            .replace('\n', "<br>");
        b.writeln(&format!(
            "<div class=\"heading{}\" style=\"{}{}em;font-weight:bold\"><!--[{}]{}--> <a id=\"{}\"></a> {}</div>",
            depth,
            MD_HEADING_DIV_STYLE_START,
            markdown_heading_div_indent(depth),
            id,
            code,
            anchor,
            escaped
        ));
        b.writeln("");
        return;
    }
    b.writeln(&format!(
        "{} <!--[{}]{}--> <a id=\"{}\"></a> {}",
        "#".repeat(depth),
        id,
        code,
        anchor,
        title.replace('\n', "<br>")
    ));
    b.writeln("");
}

/// The key=value pairs a heading comment carries: `codeSpec`
/// (codespecs_mapping.md §9.2) and `units` (SOM §11.2), each `""` when absent.
struct MdHeadingKeys {
    code_spec: String,
    units: String,
    /// The heading change ids (SOM §11.2), as written; `""` when absent.
    changes: String,
}

/// Whether `line` is a heading as [`md_write_heading`] writes it — `^#+ <!--\[`,
/// or a styled-div heading `<div class="heading[0-9]+"[^>]*><!--\[` (SOM
/// §11.2). Body text never matches: heading-like body lines are escaped (SOM
/// §11.3) and fenced ones skipped.
fn md_emitted_heading(line: &str) -> bool {
    let rest = line.trim_start_matches('#');
    if rest.len() < line.len() {
        return rest.starts_with(" <!--[");
    }
    let Some(r) = line.strip_prefix("<div class=\"heading") else {
        return false;
    };
    let digits = r.bytes().take_while(|b| b.is_ascii_digit()).count();
    if digits == 0 {
        return false;
    }
    let Some(r) = r[digits..].strip_prefix('"') else {
        return false;
    };
    r.find('>').is_some_and(|gt| r[gt..].starts_with("><!--["))
}

/// A Markdown rendition of a document and the document path behind each of
/// its headings ([`SpecDocumentMarkdown::export_root_with_map`]).
#[derive(Debug, Clone, PartialEq)]
pub struct SpecMarkdownRendition {
    /// The rendered Markdown, identical to [`SpecDocumentMarkdown::export_root`].
    pub markdown: String,
    /// Every heading line (1-based) and the document path it renders.
    pub heading_paths: BTreeMap<usize, String>,
}

impl SpecMarkdownRendition {
    /// The document path of the section `line` belongs to: the path of the
    /// heading on that line, else of the nearest heading above it. `None` for
    /// a line before the first heading.
    pub fn path_at_line(&self, line: usize) -> Option<&str> {
        self.heading_paths
            .range(..=line)
            .next_back()
            .map(|(_, p)| p.as_str())
    }
}

/// The effective DEFAULT title of `node` (YRD4): the `@Headline` default when
/// authored, else the name derivation. The stored headline (checked by
/// callers first) always wins over this.
fn md_title_of(node: &SomMetaNode) -> String {
    if !node.headline.is_empty() {
        return node.headline.clone();
    }
    let name = if node.member_name.is_empty() {
        &node.class_name
    } else {
        &node.member_name
    };
    spec_markdown_title_case(name)
}

/// The effective default item-title stem of list `node` (YRD4): the element
/// class's `@Headline` default when authored, else the SOM §11.5 derivation
/// (element class name with `Entry` dropped; member name for scalar lists).
fn md_item_stem_of(node: &SomMetaNode) -> String {
    match node.element_node.as_ref() {
        Some(e) => {
            if !e.headline.is_empty() {
                e.headline.clone()
            } else {
                spec_markdown_item_title_stem(&e.class_name)
            }
        }
        None => {
            let member = if node.member_name.is_empty() {
                node.segment().to_string()
            } else {
                node.member_name.clone()
            };
            spec_markdown_title_case(&member)
        }
    }
}

// --- Naming helpers (SOM §11.2 / §11.5) ------------------------------------------

/// Expands a camel/Pascal-case identifier into Title Case:
/// `introductionAndScope` / `DemoItem` → `Introduction And Scope` /
/// `Demo Item`.
pub fn spec_markdown_title_case(name: &str) -> String {
    let mut words: Vec<String> = Vec::new();
    let mut buf = String::new();
    for r in name.chars() {
        if r.is_uppercase() && !buf.is_empty() {
            words.push(std::mem::take(&mut buf));
        }
        buf.push(r);
    }
    if !buf.is_empty() {
        words.push(buf);
    }
    let out: Vec<String> = words
        .iter()
        .map(|w| {
            let mut cs = w.chars();
            match cs.next() {
                None => String::new(),
                Some(first) => first.to_uppercase().collect::<String>() + cs.as_str(),
            }
        })
        .collect();
    out.join(" ")
}

/// Derives the DocSpecs schema id of a `@Document` name (SOM §11.1):
/// `Demo Document` → `demo-document`. Every run of characters other than
/// letters and digits becomes one dash, and dashes at either end go, the
/// generator's rule for the shipped schema folders:
/// `Architecture & Technology Specification` → `architecture-technology-specification`.
pub fn spec_markdown_kebab_case(title: &str) -> String {
    let mut out = String::with_capacity(title.len());
    let mut dash_pending = false;
    for c in title.to_lowercase().chars() {
        if c.is_ascii_lowercase() || c.is_ascii_digit() {
            if dash_pending && !out.is_empty() {
                out.push('-');
            }
            dash_pending = false;
            out.push(c);
        } else {
            dash_pending = true;
        }
    }
    out
}

/// The item heading title stem: Title-Case element class name with a trailing
/// `Entry` dropped (SOM §11.5, normative).
pub fn spec_markdown_item_title_stem(element_class_name: &str) -> String {
    let mut stem = element_class_name;
    if stem.len() > 5 && stem.ends_with("Entry") {
        stem = &stem[..stem.len() - 5];
    }
    spec_markdown_title_case(stem)
}

/// The `FieldName` label written for a form field: the model field name with
/// the first letter upper-cased (SOM §11.4).
pub fn spec_markdown_form_label(field_name: &str) -> String {
    let mut cs = field_name.chars();
    match cs.next() {
        None => String::new(),
        Some(first) => first.to_uppercase().collect::<String>() + cs.as_str(),
    }
}

// --- Parser --------------------------------------------------------------------

/// One open section during the parse: its heading level, resolved node (`None`
/// for an unresolvable/ignored section), path, and accumulated body lines.
struct MdFrame {
    level: usize,
    node: Option<Rc<SomMetaNode>>,
    path: String,
    line: usize,
    ignored: bool,
    body: Vec<String>,
    /// The scope this heading's descendants' anchors are qualified with (SOM
    /// §11.2, [`md_qualify_anchor`]).
    anchor_scope: Option<Vec<String>>,
    /// The id of the nearest heading at or above this one that is no list
    /// container.
    anchor_section: Option<String>,
    /// Rejected blocks to keep in this frame's text (RN-11): the body index
    /// they stand before, the block, and the end of the body lines it
    /// replaces (the index itself when it replaces none).
    kept: Vec<MdKeptMark>,
    /// For an ignored frame: the blocks of its ignored children, kept after
    /// its own block wherever that lands.
    deferred: Vec<MdKeptBlock>,
    /// Whether its body opened with a generated block (SOM §11.12): the
    /// heading stands for the block, so an empty value is no rejection.
    generated: bool,
}

impl MdFrame {
    fn new(level: usize, node: Option<Rc<SomMetaNode>>, path: String, line: usize) -> MdFrame {
        MdFrame {
            level,
            node,
            path,
            line,
            ignored: false,
            body: Vec::new(),
            anchor_scope: None,
            anchor_section: None,
            kept: Vec::new(),
            deferred: Vec::new(),
            generated: false,
        }
    }

    fn ignored(level: usize, line: usize) -> MdFrame {
        MdFrame {
            ignored: true,
            ..MdFrame::new(level, None, String::new(), line)
        }
    }
}

// --- Rejected blocks kept for review (SOM §11.7, DocSpecs RN-11) ------------

/// A rejected block an import that accepts rejections keeps for review (SOM
/// §11.7, DocSpecs RN-11): the source lines it held and what its `rejected`
/// div records for a resolution.
#[derive(Clone)]
struct MdKeptBlock {
    rejection: SpecMarkdownRejection,
    /// The source lines of the block, as written.
    lines: Vec<String>,
    /// The field given twice, or the declared field a near-miss label names.
    field: Option<String>,
    /// The child section a near-miss section-table cell names.
    section: Option<String>,
    /// For a field given twice: the path of the form holding the kept value.
    kept: Option<String>,
}

impl MdKeptBlock {
    fn new(rejection: SpecMarkdownRejection, lines: Vec<String>) -> MdKeptBlock {
        MdKeptBlock {
            rejection,
            lines,
            field: None,
            section: None,
            kept: None,
        }
    }

    /// The block as a `rejected` div: `reason`, `line`, then `field` /
    /// `section` / `kept` where they apply, then `label` (the report's
    /// message, its double quotes written as single ones). A fence the block
    /// does not close, or closes without opening, would pair with the div's
    /// own fences, so it is written escaped (`\:::`, RN-9); the div's fences
    /// are longer than any fence inside it, for the eye (RN-7).
    fn div(&self) -> Vec<String> {
        let blank = |l: &str| md_trim_js_ws(l).is_empty();
        let mut inner: Vec<String> = self.lines.clone();
        let first = inner.iter().position(|l| !blank(l)).unwrap_or(inner.len());
        inner.drain(..first);
        while inner.last().is_some_and(|l| blank(l)) {
            inner.pop();
        }
        let mut fence = MarkdownFenceTracker::new();
        let mut open: Vec<usize> = Vec::new();
        let mut unpaired: BTreeSet<usize> = BTreeSet::new();
        for (k, line) in inner.iter().enumerate() {
            if !fence.in_fence() {
                if md_kept_fence_line(line, false) {
                    if open.pop().is_none() {
                        unpaired.insert(k);
                    }
                } else if md_kept_fence_line(line, true) {
                    open.push(k);
                }
            }
            fence.feed(line);
        }
        unpaired.extend(open);
        let mut longest = 0;
        for (k, line) in inner.iter_mut().enumerate() {
            let sp = line.bytes().take(3).take_while(|&c| c == b' ').count();
            if unpaired.contains(&k) {
                if line.as_bytes().get(sp) == Some(&b':') {
                    line.insert(sp, '\\');
                }
                continue;
            }
            let run = line.bytes().skip(sp).take_while(|&c| c == b':').count();
            if run >= 3 && run > longest {
                longest = run;
            }
        }
        let colons = ":".repeat(if longest >= 3 { longest + 1 } else { 3 });
        let quoted = |v: &str| v.replace('"', "'");
        let r = &self.rejection;
        let mut attributes = format!("reason=\"{}\" line=\"{}\"", r.reason, r.line);
        if let Some(field) = &self.field {
            attributes.push_str(&format!(" field=\"{}\"", quoted(field)));
        }
        if let Some(section) = &self.section {
            attributes.push_str(&format!(" section=\"{}\"", quoted(section)));
        }
        if let Some(kept) = &self.kept {
            attributes.push_str(&format!(" kept=\"{}\"", quoted(kept)));
        }
        attributes.push_str(&format!(" label=\"{}\"", quoted(&r.message)));
        let mut out = Vec::with_capacity(inner.len() + 2);
        out.push(format!("{} {{.rejected {}}}", colons, attributes));
        out.extend(inner);
        out.push(colons);
        out
    }
}

/// A kept block's place in a frame's body: before `at`, replacing the body
/// lines up to `end` (`at` itself: none).
struct MdKeptMark {
    at: usize,
    block: MdKeptBlock,
    end: usize,
}

/// `^ {0,3}:{3,}[ \t]*` then, `opening`, braces `{...}` or a word and
/// `[ \t]*$` (an opening div fence), else nothing (a closing fence).
fn md_kept_fence_line(line: &str, opening: bool) -> bool {
    let b = line.as_bytes();
    let mut i = b.iter().take_while(|&&c| c == b' ').count();
    if i > 3 {
        return false;
    }
    let colons = i;
    while i < b.len() && b[i] == b':' {
        i += 1;
    }
    if i - colons < 3 {
        return false;
    }
    while i < b.len() && (b[i] == b' ' || b[i] == b'\t') {
        i += 1;
    }
    if !opening {
        return i == b.len();
    }
    if i >= b.len() {
        return false;
    }
    if b[i] == b'{' {
        let mut end = b.len();
        while end > i + 1 && (b[end - 1] == b' ' || b[end - 1] == b'\t') {
            end -= 1;
        }
        return end > i + 1 && b[end - 1] == b'}';
    }
    if !b[i].is_ascii_alphabetic() {
        return false;
    }
    i += 1;
    while i < b.len() && (b[i].is_ascii_alphanumeric() || b[i] == b'_' || b[i] == b'-') {
        i += 1;
    }
    while i < b.len() && (b[i] == b' ' || b[i] == b'\t') {
        i += 1;
    }
    i == b.len()
}

/// `part` with the divs of `ins` (position, div lines) written in at their
/// positions, a blank line between a div and the text around it; the lines at
/// `replaced` positions are left out (a div took their place).
fn md_merge_kept(
    part: &[String],
    ins: &[(usize, Vec<String>)],
    replaced: &BTreeSet<usize>,
) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    let mut blank_due = false;
    for k in 0..=part.len() {
        for (at, div) in ins {
            if *at != k {
                continue;
            }
            if out.last().is_some_and(|l| !md_trim_js_ws(l).is_empty()) {
                out.push(String::new());
            }
            out.extend(div.iter().cloned());
            blank_due = true;
        }
        if k == part.len() || replaced.contains(&k) {
            continue;
        }
        let line = &part[k];
        if blank_due && !md_trim_js_ws(line).is_empty() {
            out.push(String::new());
        }
        blank_due = false;
        out.push(line.clone());
    }
    out
}

/// Whether `a` becomes `b` by at most one insertion, deletion or
/// substitution.
fn md_one_edit(a: &[char], b: &[char]) -> bool {
    if a.len().abs_diff(b.len()) > 1 {
        return false;
    }
    let (mut i, mut j, mut edits) = (0, 0, 0);
    while i < a.len() && j < b.len() {
        if a[i] == b[j] {
            i += 1;
            j += 1;
            continue;
        }
        edits += 1;
        if edits > 1 {
            return false;
        }
        if a.len() > b.len() {
            i += 1;
        } else if b.len() > a.len() {
            j += 1;
        } else {
            i += 1;
            j += 1;
        }
    }
    edits + (a.len() - i) + (b.len() - j) <= 1
}

/// The declared name one edit (or only case and separators) away from
/// `label`, when exactly one is: what a *Rename to* choice offers (RN-11).
fn md_near_miss<S: AsRef<str>>(label: &str, names: &[S]) -> Option<String> {
    let norm = |v: &str| -> String {
        v.to_lowercase()
            .chars()
            .filter(|&c| !md_is_js_space(c) && c != '_' && c != '-')
            .collect()
    };
    let lower = |v: &str| -> Vec<char> { v.to_lowercase().chars().collect() };
    let mut hits: Vec<&str> = Vec::new();
    for n in names {
        let n = n.as_ref();
        if n != label
            && (norm(n) == norm(label) || md_one_edit(&lower(n), &lower(label)))
            && !hits.contains(&n)
        {
            hits.push(n);
        }
    }
    if hits.len() == 1 {
        Some(hits[0].to_string())
    } else {
        None
    }
}

/// Whether a frame of `node` passes its rejected blocks to its parent: a list
/// container, which holds no text, and a scalar or enum value, whose text is a
/// typed value (RN-11).
fn md_kept_in_parent(node: Option<&Rc<SomMetaNode>>) -> bool {
    node.is_some_and(|n| {
        n.kind == SOM_META_KIND_LIST
            || n.kind == SOM_META_KIND_SCALAR
            || n.kind == SOM_META_KIND_ENUM_VALUE
    })
}

/// Where the rejected blocks of one frame's body go (RN-11): each text part of
/// the frame (an index into the caller's parts) and the divs written into it,
/// by position.
struct MdKeeper {
    /// The frame's marks by place (stable: blocks at one place keep their
    /// order).
    marks: Vec<(usize, MdKeptBlock)>,
    next: usize,
    inserts: BTreeMap<usize, Vec<(usize, Vec<String>)>>,
}

impl MdKeeper {
    fn new(frame: &MdFrame) -> MdKeeper {
        let mut marks: Vec<(usize, MdKeptBlock)> =
            frame.kept.iter().map(|m| (m.at, m.block.clone())).collect();
        marks.sort_by_key(|m| m.0);
        MdKeeper {
            marks,
            next: 0,
            inserts: BTreeMap::new(),
        }
    }

    /// Writes `b` into part `into`, whose length is `len`, at its end.
    fn keep(&mut self, into: usize, len: usize, b: &MdKeptBlock) {
        self.inserts.entry(into).or_default().push((len, b.div()));
    }

    /// Writes the frame's blocks standing before body index `up_to` into part
    /// `into`, whose length is `len`.
    fn drain(&mut self, up_to: usize, into: usize, len: usize) {
        while self.next < self.marks.len() && self.marks[self.next].0 <= up_to {
            let div = self.marks[self.next].1.div();
            self.inserts.entry(into).or_default().push((len, div));
            self.next += 1;
        }
    }

    /// The value of the parts `ids` with the kept divs written in, joined as
    /// the parts are; `None` when no part holds one.
    fn kept_value(&self, parts: &[Vec<String>], ids: &[usize]) -> Option<String> {
        if !ids.iter().any(|id| self.inserts.contains_key(id)) {
            return None;
        }
        let none = BTreeSet::new();
        let values: Vec<String> = ids
            .iter()
            .map(|id| match self.inserts.get(id) {
                Some(ins) => md_restore_value(&md_merge_kept(&parts[*id], ins, &none)),
                None => md_restore_value(&parts[*id]),
            })
            .filter(|v| !v.is_empty())
            .collect();
        Some(values.join("\n\n"))
    }
}

/// An open field given twice, whose paragraph is kept whole (RN-11): its held
/// block and the body index of its label line.
struct MdDiscarded {
    block: MdKeptBlock,
    start: usize,
}

/// Keeps the paragraph of a field given twice — body lines `start..at` — in
/// part `into` (of length `len`).
fn md_keep_discarded(
    keeper: &mut MdKeeper,
    discarded: &mut Option<MdDiscarded>,
    body: &[String],
    at: usize,
    into: usize,
    len: usize,
) {
    if let Some(mut d) = discarded.take() {
        d.block.lines = body[d.start..at].to_vec();
        keeper.keep(into, len, &d.block);
    }
}

/// The 1-based source line of body line `i` of the frame whose heading is on
/// `frame_line`.
fn md_body_line(frame_line: usize, i: usize) -> usize {
    frame_line + 1 + i
}

/// One table read off body lines: its header cells, the body rows with their
/// line indexes, and the index after it.
struct MdTable {
    rows: Vec<(usize, Vec<String>)>,
    end: usize,
}

/// Per-list bookkeeping while parsing: ordered item paths, stored ids, and the
/// highest item number handed out (drives both fresh numbers for stored-id
/// items and the resulting seq).
#[derive(Default)]
struct MdListState {
    items: Vec<String>,
    ids: BTreeMap<String, String>,
    max_n: i64,
}

struct MdParser<'c, 'a> {
    codec: &'c SpecDocumentMarkdown<'a>,
    content: BTreeMap<String, String>,
    forms: BTreeMap<String, BTreeMap<String, String>>,
    lists: HashMap<String, MdListState>,
    list_order: Vec<String>,
    /// Stored headlines staged from heading titles that differ from their
    /// effective default (SOM §11.7) — path → headline.
    headlines: BTreeMap<String, String>,
    /// Stored codeSpec mappings staged from the `codeSpec="…"` heading-comment
    /// key (codespecs_mapping.md §9.2) — path → comma-joined code locations,
    /// staged whenever present.
    code_specs: BTreeMap<String, String>,
    /// Stored generation units staged from the `units="…"` heading-comment key
    /// (SOM §11.2) — staged exactly like `code_specs`.
    units: BTreeMap<String, String>,
    /// The heading change ids (SOM §11.2), staged exactly like `units`.
    changes: BTreeMap<String, Vec<String>>,
    rejections: Vec<SpecMarkdownRejection>,
    root_prefixes: BTreeSet<String>,
    stack: Vec<MdFrame>,
    fence: MarkdownFenceTracker,
    /// The fields given so far per form path, for the given-twice rule.
    given: HashMap<String, HashSet<String>>,
    /// The rejected blocks kept for review (RN-11): path → its value with each
    /// block written as a `rejected` div ("" removes the path's text).
    kept_content: BTreeMap<String, String>,
    /// The source lines, for the text of a rejected block.
    source: Vec<String>,
    /// Blocks reported by [`reject`](Self::reject) and not yet placed.
    pending: Vec<MdKeptBlock>,
    /// Text before the root heading, kept at the start of the root's text.
    orphans: Vec<MdKeptBlock>,
    /// The readable header a stripped rendition carries (SOM §11.1).
    readable_header: Option<String>,
    /// The navigation of each root parsed, for its markable places.
    navs: HashMap<String, Rc<MdNavigation<'a>>>,
}

impl<'c, 'a> MdParser<'c, 'a> {
    fn new(codec: &'c SpecDocumentMarkdown<'a>) -> MdParser<'c, 'a> {
        MdParser {
            codec,
            content: BTreeMap::new(),
            forms: BTreeMap::new(),
            lists: HashMap::new(),
            list_order: Vec::new(),
            headlines: BTreeMap::new(),
            code_specs: BTreeMap::new(),
            units: BTreeMap::new(),
            changes: BTreeMap::new(),
            rejections: Vec::new(),
            root_prefixes: BTreeSet::new(),
            stack: Vec::new(),
            fence: MarkdownFenceTracker::new(),
            given: HashMap::new(),
            kept_content: BTreeMap::new(),
            source: Vec::new(),
            pending: Vec::new(),
            orphans: Vec::new(),
            readable_header: None,
            navs: HashMap::new(),
        }
    }

    fn run<'t>(&mut self, lines: impl Iterator<Item = &'t str>) {
        let lines: Vec<&str> = lines.collect();
        self.source = lines.iter().map(|l| l.to_string()).collect();
        for (i, raw) in lines.into_iter().enumerate() {
            let line_no = i + 1;
            let trimmed = md_trim_trailing_ws(raw);

            if !self.fence.in_fence() {
                if self.stack.is_empty() && md_docspec_comment(trimmed) {
                    continue; // SOM §11.1 header — informational.
                }
                if self.stack.is_empty()
                    && self.readable_header.is_none()
                    && markdown_is_readable_comment(trimmed)
                {
                    // SOM §11.1 readable header — skipped.
                    self.readable_header = Some(trimmed.to_string());
                    continue;
                }
                if self.stack.is_empty() && markdown_is_lint_comment(trimmed) {
                    continue; // SOM §11.1 lint scope — skipped.
                }
                if self.readable_header.is_some() && trimmed == SPEC_MARKDOWN_APPENDIX_MARKER {
                    break; // A stripped rendition's appendix is not the document.
                }
                if let Some((level, rest)) = md_heading_line(trimmed) {
                    self.close_to(level);
                    self.open_heading(level, rest, line_no);
                    continue;
                }
                if let Some((level, inner)) = markdown_heading_div(trimmed) {
                    self.close_to(level);
                    self.open_heading(level, &inner, line_no);
                    continue;
                }
            }
            if let Some(top) = self.stack.last_mut() {
                top.body.push(raw.to_string());
            } else if !trimmed.is_empty() {
                let r = SpecMarkdownRejection {
                    line: line_no,
                    reason: SPEC_MARKDOWN_REJECT_ORPHAN_CONTENT.to_string(),
                    message: "text before the document root heading".to_string(),
                    anchor: String::new(),
                };
                self.rejections.push(r.clone());
                self.orphans
                    .push(MdKeptBlock::new(r, vec![raw.to_string()]));
            }
            self.fence.feed(raw);
        }
        self.close_to(1);
        while let Some(frame) = self.stack.pop() {
            self.finalize(frame);
        }
    }

    /// Pops (and finalizes) every frame at `level` or deeper.
    fn close_to(&mut self, level: usize) {
        while self.stack.last().is_some_and(|f| f.level >= level) {
            let frame = self.stack.pop().unwrap();
            self.finalize(frame);
        }
    }

    fn open_heading(&mut self, level: usize, rest: &str, line_no: usize) {
        let (id, keys, raw_title) = match md_headline_comment(rest.trim()) {
            Some((id, region, title)) => (
                id.to_string(),
                MdHeadingKeys {
                    code_spec: md_code_spec_of(region),
                    units: md_units_of(region),
                    changes: md_changes_of(region),
                },
                title.to_string(),
            ),
            None => {
                self.rejections.push(SpecMarkdownRejection {
                    line: line_no,
                    reason: SPEC_MARKDOWN_REJECT_MALFORMED_HEADING.to_string(),
                    message: "heading carries no <!--[SECTION-ID]--> headline comment".to_string(),
                    anchor: rest.trim().to_string(),
                });
                self.stack.push(MdFrame::ignored(level, line_no));
                return;
            }
        };

        // Reading view (DI-3): an anchor equal to the section id after the id
        // comment, or to its qualified form (SOM §11.2), is the renderer's, not
        // part of the title; a `<br>` in a heading title is a stored line break.
        if self.stack.is_empty() {
            let title = md_title_without_anchor(&raw_title, &id, &id);
            self.open_root(level, &id, &title, &keys, line_no);
            return;
        }

        let (parent_ignored, parent_node, parent_path, parent_scope, parent_section) = {
            let parent = self.stack.last().unwrap();
            (
                parent.ignored,
                parent.node.clone(),
                parent.path.clone(),
                parent.anchor_scope.clone(),
                parent.anchor_section.clone(),
            )
        };
        if parent_ignored {
            self.rejections.push(SpecMarkdownRejection {
                line: line_no,
                reason: SPEC_MARKDOWN_REJECT_UNKNOWN_SECTION.to_string(),
                message: "section nested under an unresolvable parent".to_string(),
                anchor: id,
            });
            self.stack.push(MdFrame::ignored(level, line_no));
            return;
        }
        let p_node = match &parent_node {
            Some(n) if !md_is_value_leaf(&n.kind) => n.clone(),
            _ => {
                self.rejections.push(SpecMarkdownRejection {
                    line: line_no,
                    reason: SPEC_MARKDOWN_REJECT_KIND_MISMATCH.to_string(),
                    message: "child heading under a value-leaf or form section".to_string(),
                    anchor: id,
                });
                self.stack.push(MdFrame::ignored(level, line_no));
                return;
            }
        };

        // 1. Under a `-LST` container frame (SOM §11.2), every child heading is
        //    one of that list's items — resolved positionally, not by the
        //    schema tree.
        if p_node.kind == SOM_META_KIND_LIST {
            let (anchor, scope) =
                md_qualify_anchor(&parent_scope, &parent_section, &id, MdAnchorKind::Item);
            let title = md_title_without_anchor(&raw_title, &id, &anchor);
            self.open_item_heading(level, &parent_path, p_node, &id, &title, &keys, line_no);
            let top = self.stack.last_mut().unwrap();
            top.anchor_scope = scope;
            top.anchor_section = Some(id);
            return;
        }

        // 2. A regular (non-list) or list-**container** *effective* child —
        //    section-bearing children hoisted through transparent sections —
        //    whose heading id matches. A list heads its `-LST` container here;
        //    its items are resolved above once the container frame is open.
        //    Transparent value members never head, so they never match; the
        //    bound path runs through the transparent segments.
        for entry in &self.codec.effective_children(&p_node) {
            if self.codec.heading_id_of(&entry.node) == id {
                let path = format!("{}/{}", parent_path, entry.rel);
                let container = entry.node.kind == SOM_META_KIND_LIST;
                let kind = if container {
                    MdAnchorKind::Container
                } else if self.is_copy_node(&entry.node) {
                    MdAnchorKind::Copy
                } else {
                    MdAnchorKind::Plain
                };
                let (anchor, scope) = md_qualify_anchor(&parent_scope, &parent_section, &id, kind);
                let title = md_title_without_anchor(&raw_title, &id, &anchor);
                // Stage the heading title as a stored headline only when it
                // differs from the effective default (SOM §11.7).
                if !title.is_empty() && title != md_title_of(&entry.node) {
                    self.headlines.insert(path.clone(), title);
                }
                // codespecs_mapping.md §9.2: stage the codeSpec mapping
                // whenever present (no default); SOM §11.2 `units` likewise.
                self.stage_keys(&path, &keys);
                let mut frame = MdFrame::new(level, Some(entry.node.clone()), path, line_no);
                frame.anchor_scope = scope;
                frame.anchor_section = if container {
                    parent_section.clone()
                } else {
                    Some(id.clone())
                };
                self.stack.push(frame);
                return;
            }
        }

        self.rejections.push(SpecMarkdownRejection {
            line: line_no,
            reason: SPEC_MARKDOWN_REJECT_UNKNOWN_SECTION.to_string(),
            message: format!(
                "section id does not resolve against the schema tree at this \
position (under \"{}\")",
                parent_path
            ),
            anchor: id,
        });
        self.stack.push(MdFrame::ignored(level, line_no));
    }

    /// Stages a heading's `codeSpec` (codespecs_mapping.md §9.2) and `units`
    /// (SOM §11.2) keys at `path`, each whenever present (neither has a
    /// default).
    fn stage_keys(&mut self, path: &str, keys: &MdHeadingKeys) {
        if !keys.code_spec.is_empty() {
            self.code_specs
                .insert(path.to_string(), keys.code_spec.clone());
        }
        if !keys.units.is_empty() {
            self.units.insert(path.to_string(), keys.units.clone());
        }
        // SOM §11.2: `changes` is staged exactly like units.
        if !keys.changes.is_empty() {
            self.changes.insert(
                path.to_string(),
                crate::spec_document::split_changes(&keys.changes),
            );
        }
    }

    fn open_root(
        &mut self,
        level: usize,
        id: &str,
        title: &str,
        keys: &MdHeadingKeys,
        line_no: usize,
    ) {
        for root in &self.codec.model.roots {
            let seg = if root.section_id.is_empty() {
                root.type_.as_str()
            } else {
                root.section_id.as_str()
            };
            if seg == id {
                let tree = match self.codec.tree_for(&root.type_) {
                    Ok(t) => t,
                    Err(_) => break,
                };
                // Stage a stored headline when the root title differs from
                // the effective default (SOM §11.7): the `@Headline` default
                // (YRD4), else the model's document title.
                let default_title = if tree.root.headline.is_empty() {
                    root.title.as_str()
                } else {
                    tree.root.headline.as_str()
                };
                if !title.is_empty() && title != default_title {
                    self.headlines.insert(seg.to_string(), title.to_string());
                }
                // codespecs_mapping.md §9.2: stage the root codeSpec mapping
                // whenever present; SOM §11.2 `units` likewise.
                self.stage_keys(seg, keys);
                self.root_prefixes.insert(seg.to_string());
                let mut frame =
                    MdFrame::new(level, Some(tree.root.clone()), seg.to_string(), line_no);
                frame.anchor_section = Some(seg.to_string());
                // Text before the root heading is kept at the start of its
                // text.
                for block in self.orphans.drain(..) {
                    frame.kept.push(MdKeptMark {
                        at: 0,
                        block,
                        end: 0,
                    });
                }
                self.stack.push(frame);
                return;
            }
        }
        let known: Vec<&str> = self
            .codec
            .model
            .roots
            .iter()
            .map(|r| {
                if r.section_id.is_empty() {
                    r.type_.as_str()
                } else {
                    r.section_id.as_str()
                }
            })
            .collect();
        self.rejections.push(SpecMarkdownRejection {
            line: line_no,
            reason: SPEC_MARKDOWN_REJECT_UNKNOWN_SECTION.to_string(),
            message: format!(
                "no document root with this section id (known: {})",
                known.join(", ")
            ),
            anchor: id.to_string(),
        });
        self.stack.push(MdFrame::ignored(level, line_no));
    }

    /// Opens a list-item frame under a `-LST` container frame (SOM §11.2): the
    /// heading `id` names the item as [`md_item_identity`] reads it.
    #[allow(clippy::too_many_arguments)]
    fn open_item_heading(
        &mut self,
        level: usize,
        list_path: &str,
        list_node: Rc<SomMetaNode>,
        id: &str,
        title: &str,
        keys: &MdHeadingKeys,
        line_no: usize,
    ) {
        let (n, stored_id, has_n) = md_item_identity(&list_node, id);
        self.open_item(
            level, list_path, list_node, n, &stored_id, has_n, title, keys, line_no, true,
        );
    }

    /// Opens a list item and returns its path; with `push` its frame goes on
    /// the stack (an item heading), without it the item is only registered (a
    /// records row, a reference, a section-table row). `n` (with
    /// `has_n = true`) is the anonymous heading number (also the path number);
    /// a stored-id item gets the next free number instead.
    #[allow(clippy::too_many_arguments)]
    fn open_item(
        &mut self,
        level: usize,
        list_path: &str,
        list_node: Rc<SomMetaNode>,
        n: i64,
        stored_id: &str,
        has_n: bool,
        title: &str,
        keys: &MdHeadingKeys,
        line_no: usize,
        push: bool,
    ) -> String {
        if !self.lists.contains_key(list_path) {
            self.lists
                .insert(list_path.to_string(), MdListState::default());
            self.list_order.push(list_path.to_string());
        }
        let state = self.lists.get_mut(list_path).unwrap();
        let number = if has_n { n } else { state.max_n + 1 };
        if number > state.max_n {
            state.max_n = number;
        }
        let item_path = format!("{}-{}", list_path, number);
        state.items.push(item_path.clone());
        // A positional item (`has_n`) stores an id only when one is given —
        // the numbered `@SectionIdPattern` form; the `<member>-<n>` fallback
        // stores none.
        if !has_n || !stored_id.is_empty() {
            state.ids.insert(item_path.clone(), stored_id.to_string());
        }
        // Stage the heading title as a stored headline only when it differs
        // from the derived `<stem> <n>` default (SOM §11.7).
        let stem = md_item_stem_of(&list_node);
        if !title.is_empty() && title != format!("{} {}", stem, number) {
            self.headlines.insert(item_path.clone(), title.to_string());
        }
        // codespecs_mapping.md §9.2: stage the item codeSpec mapping whenever
        // present (no default); SOM §11.2 `units` likewise.
        self.stage_keys(&item_path, keys);
        if push {
            self.stack.push(MdFrame::new(
                level,
                list_node.element_node.clone(),
                item_path.clone(),
                line_no,
            ));
        }
        item_path
    }

    // --- Body finalisation -----------------------------------------------------

    /// The navigation of the root `path` lies in, for its markable places;
    /// one per root parsed. `None` when the root is unknown.
    fn nav_for(&mut self, path: &str) -> Option<Rc<MdNavigation<'a>>> {
        let seg = path.split('/').next().unwrap_or("");
        let codec = self.codec;
        let root = codec.model.roots.iter().find(|r| {
            let id = if r.section_id.is_empty() {
                &r.type_
            } else {
                &r.section_id
            };
            id == seg
        })?;
        if let Some(nav) = self.navs.get(&root.type_) {
            return Some(nav.clone());
        }
        let tree = codec.tree_for(&root.type_).ok()?;
        let nav = Rc::new(MdNavigation::new(codec.model, root, tree));
        self.navs.insert(root.type_.clone(), nav.clone());
        Some(nav)
    }

    /// Removes the `linked` marker (SOM §11.11): the first paragraph of the
    /// body of a markable heading when it is one `linked` span. Its lines are
    /// blanked, not removed, so the body indices kept blocks refer to hold.
    fn strip_linked_marker(&mut self, frame: &mut MdFrame) {
        let Some(nav) = self.nav_for(&frame.path) else {
            return;
        };
        if !nav.markable(self.codec, &frame.path) {
            return;
        }
        let body = &mut frame.body;
        let mut k = 0;
        while k < body.len() && body[k].trim().is_empty() {
            k += 1;
        }
        let mut end = k;
        while end < body.len() && !body[end].trim().is_empty() {
            end += 1;
        }
        if end == k || !md_is_linked_paragraph(&body[k..end].join("\n")) {
            return;
        }
        for line in &mut body[k..end] {
            line.clear();
        }
    }

    /// Removes a generated part (SOM §11.12): the first block of a generated
    /// place's body, after its marker, when it is a `derived` block. Its
    /// lines are blanked, as the marker's are.
    fn strip_generated(&mut self, frame: &mut MdFrame) {
        let Some(nav) = self.nav_for(&frame.path) else {
            return;
        };
        if !md_is_generated_place(&nav, self.codec, &frame.path) {
            return;
        }
        let body = &mut frame.body;
        let mut k = 0;
        while k < body.len() && body[k].trim().is_empty() {
            k += 1;
        }
        if k >= body.len() || !md_opens_derived(&body[k]) {
            return;
        }
        let mut end = k + 1;
        while end < body.len() && !md_closes_derived(&body[k], &body[end]) {
            end += 1;
        }
        if end >= body.len() {
            return; // unclosed: the value's, reported there
        }
        for line in &mut body[k..=end] {
            line.clear();
        }
        frame.generated = true;
    }

    fn finalize(&mut self, mut frame: MdFrame) {
        if frame.ignored {
            self.keep_ignored(frame);
            return;
        }
        // A scalar list item's frame has no node; it is markable all the same.
        self.strip_linked_marker(&mut frame);
        self.strip_generated(&mut frame);
        let node = frame.node.clone();
        if let Some(node) = &node {
            if node.kind == SOM_META_KIND_FORM {
                let path = frame.path.clone();
                self.finalize_form(&frame, node, &path);
                return;
            }
            if node.kind == SOM_META_KIND_LIST {
                self.finalize_list_body(&mut frame, node);
            } else if node.kind == SOM_META_KIND_SECTION || node.kind == SOM_META_KIND_COMPLEX {
                self.extract_section_tables(&mut frame, node);
            }
        }
        let slots = match &frame.node {
            Some(node) => self.codec.body_slots(node),
            None => Vec::new(),
        };
        if slots.is_empty() {
            let value = md_restore_value(&frame.body);
            if !frame.kept.is_empty() {
                let replaced: BTreeSet<usize> =
                    frame.kept.iter().flat_map(|m| m.at..m.end).collect();
                if md_kept_in_parent(frame.node.as_ref()) && !self.stack.is_empty() {
                    // A list container (no text of its own, SOM §11.5) or a
                    // typed value has no place for a block: its parent takes
                    // them, after its own text (RN-11); the lines they replace
                    // leave this frame's text.
                    let own = md_restore_value(&md_merge_kept(&frame.body, &[], &replaced));
                    if own != value {
                        self.kept_content.insert(frame.path.clone(), own);
                    }
                    let parent = self.stack.last_mut().unwrap();
                    let at = parent.body.len();
                    for mark in frame.kept.drain(..) {
                        parent.kept.push(MdKeptMark {
                            at,
                            block: mark.block,
                            end: at,
                        });
                    }
                } else {
                    let ins: Vec<(usize, Vec<String>)> =
                        frame.kept.iter().map(|m| (m.at, m.block.div())).collect();
                    let kept = md_restore_value(&md_merge_kept(&frame.body, &ins, &replaced));
                    if !kept.is_empty() {
                        self.kept_content.insert(frame.path.clone(), kept);
                    }
                }
            }
            if !value.is_empty() {
                self.content.insert(frame.path.clone(), value);
            } else if !frame.generated
                && frame
                    .node
                    .as_ref()
                    .is_some_and(|n| md_is_value_leaf(&n.kind))
            {
                self.rejections.push(SpecMarkdownRejection {
                    line: frame.line,
                    reason: SPEC_MARKDOWN_REJECT_MISSING_VALUE.to_string(),
                    message: "no value text under this section heading".to_string(),
                    anchor: frame.path.clone(),
                });
            }
            return;
        }
        self.finalize_body_slots(&frame, slots);
    }

    /// Reports a rejection and holds its block for an import that keeps
    /// rejected blocks (RN-11): `lines` are the source lines it held (`None`:
    /// its own line), `field` / `section` / `kept` what its div records for a
    /// resolution. Returns the index of the held block in the hold.
    #[allow(clippy::too_many_arguments)]
    fn reject_block(
        &mut self,
        line: usize,
        reason: &str,
        message: String,
        anchor: &str,
        lines: Option<Vec<String>>,
        field: Option<String>,
        section: Option<String>,
        kept: Option<String>,
    ) -> usize {
        let r = SpecMarkdownRejection {
            line,
            reason: reason.to_string(),
            message,
            anchor: anchor.to_string(),
        };
        self.rejections.push(r.clone());
        let held = match lines {
            Some(lines) => lines,
            None if line >= 1 && line <= self.source.len() => vec![self.source[line - 1].clone()],
            None => Vec::new(),
        };
        let mut b = MdKeptBlock::new(r, held);
        b.field = field;
        b.section = section;
        b.kept = kept;
        self.pending.push(b);
        self.pending.len() - 1
    }

    /// The held blocks in source order, the hold emptied.
    fn take_pending(&mut self) -> Vec<MdKeptBlock> {
        let mut out = std::mem::take(&mut self.pending);
        out.sort_by_key(|b| b.rejection.line); // stable
        out
    }

    /// Places the held blocks before `frame`'s body index `at`, taking the
    /// place of the body lines up to `replace_end` (`at` itself: none).
    fn mark_pending(&mut self, frame: &mut MdFrame, at: usize, replace_end: usize) {
        for block in self.take_pending() {
            frame.kept.push(MdKeptMark {
                at,
                block,
                end: replace_end,
            });
        }
    }

    /// An ignored frame's heading and body, with its ignored children's
    /// blocks after it, go to the text of the nearest section above it that
    /// was read, after that section's own text (RN-11); with none above (an
    /// unknown root) nothing holds them and only the report remains.
    fn keep_ignored(&mut self, frame: MdFrame) {
        let mut blocks: Vec<MdKeptBlock> = Vec::new();
        if let Some(own) = self.rejections.iter().rev().find(|r| r.line == frame.line) {
            let mut lines = Vec::with_capacity(frame.body.len() + 1);
            lines.push(self.source.get(frame.line - 1).cloned().unwrap_or_default());
            lines.extend(frame.body);
            blocks.push(MdKeptBlock::new(own.clone(), lines));
        }
        blocks.extend(frame.deferred);
        let Some(parent) = self.stack.last_mut() else {
            return;
        };
        if blocks.is_empty() {
            return;
        }
        if parent.ignored {
            parent.deferred.extend(blocks);
            return;
        }
        let at = parent.body.len();
        for block in blocks {
            parent.kept.push(MdKeptMark { at, block, end: at });
        }
    }

    /// The child a section-table `Section` cell naming none is a near miss of
    /// (RN-11): a child form section's id, or `<LIST> / <ITEM>` with a near
    /// list id.
    fn near_section(&self, node: &SomMetaNode, section: &str) -> Option<String> {
        let parts: Vec<&str> = section.split('/').map(str::trim).collect();
        if parts.len() != 1 && parts.len() != 2 {
            return None;
        }
        let kind = if parts.len() == 1 {
            SOM_META_KIND_FORM
        } else {
            SOM_META_KIND_LIST
        };
        let ids: Vec<String> = self
            .codec
            .effective_children(node)
            .iter()
            .filter(|c| c.node.kind == kind)
            .map(|c| self.codec.heading_id_of(&c.node))
            .filter(|id| !id.is_empty())
            .collect();
        if parts.len() == 1 {
            return md_near_miss(section, &ids);
        }
        md_near_miss(parts[0], &ids).map(|list| format!("{} / {}", list, parts[1]))
    }

    /// Binds a heading's body region against the owner's transparent body
    /// slots (SOM §11.6): `FieldName:` lines and form-table rows matching a
    /// transparent form's fields route to that form (nearest form in slot
    /// order, wrapping); a slot marker (`<!-- slot: <rel> -->`) sends the text
    /// after it to the named slot — a content slot, a form's preamble, or the
    /// owner itself (`.`) — and ends any open field. Unmarked text binds to the
    /// first content slot; with no content slot it is a form's preamble (SOM
    /// §11.4 rule 7) — the form slot named `content`, else the first form slot.
    /// Only an owner with no slot at all takes the text on its own path. In a
    /// region with forms every label-shaped text line carries one escape
    /// space, which is stripped.
    fn finalize_body_slots(&mut self, frame: &MdFrame, slots: Vec<MdNodeRel>) {
        let default_rel = md_default_body_rel(&slots);
        let path_of = |rel: &str| -> String {
            if rel == "." {
                frame.path.clone()
            } else {
                format!("{}/{}", frame.path, rel)
            }
        };
        let form_slots: Vec<&MdNodeRel> = slots
            .iter()
            .filter(|s| s.node.kind == SOM_META_KIND_FORM)
            .collect();
        let has_forms = !form_slots.is_empty();

        // Rolling pointer into the body region's transparent form slots —
        // labels bind to the nearest form at or after the last hit (wrapping),
        // so repeated field names across an owner's transparent forms follow
        // emit order.
        let mut current_form_idx: usize = 0;
        let find_field = |from_idx: usize, label: &str| -> Option<(usize, SomFormFieldMeta)> {
            let lower = label.to_lowercase();
            for k in 0..form_slots.len() {
                let idx = (from_idx + k) % form_slots.len();
                let form = match &form_slots[idx].node.form {
                    Some(f) => f,
                    None => continue,
                };
                for f in &form.fields {
                    if f.name.to_lowercase() == lower {
                        return Some((idx, f.clone()));
                    }
                }
            }
            None
        };

        let mut fence = MarkdownFenceTracker::new();
        let mut current_field = String::new();
        let mut current_form_path = String::new();
        let mut have_field = false;
        // The open field repeats one given before: its lines are read and
        // dropped (the first is kept).
        let mut discard = false;
        let mut current_code = false;
        let mut current_url = false;
        let mut current_lines: Vec<String> = Vec::new();
        // Unlabelled text per target path, in the order the targets were
        // opened; a target opened twice gets its parts joined by a blank line.
        // The parts live in `parts`; a target holds their indexes, `cur` the
        // part text goes to now.
        let mut parts: Vec<Vec<String>> = vec![Vec::new()];
        let mut text_parts: Vec<(String, Vec<usize>)> = vec![(path_of(&default_rel), vec![0])];
        let mut cur: usize = 0;
        // Rejected blocks go to the unlabelled text at their place (RN-11); a
        // field given twice is kept whole, its label line and continuation.
        let mut keeper = MdKeeper::new(frame);
        let mut discarded: Option<MdDiscarded> = None;
        let all_field_names: Vec<String> = form_slots
            .iter()
            .filter_map(|s| s.node.form.as_ref())
            .flat_map(|f| f.fields.iter().map(|x| x.name.clone()))
            .collect();

        let mut i = 0;
        while i < frame.body.len() {
            let line = &frame.body[i];
            keeper.drain(i, cur, parts[cur].len());
            if !fence.in_fence() {
                if let Some(rel) = md_slot_marker(line) {
                    let slot = if rel == "." {
                        None
                    } else {
                        slots.iter().find(|s| s.rel == rel)
                    };
                    if rel == "." || slot.is_some() {
                        if have_field && !discard {
                            stage_form_value(
                                &mut self.forms,
                                &current_form_path,
                                &current_field,
                                current_code,
                                current_url,
                                &current_lines,
                            );
                        }
                        md_keep_discarded(
                            &mut keeper,
                            &mut discarded,
                            &frame.body,
                            i,
                            cur,
                            parts[cur].len(),
                        );
                        have_field = false;
                        discard = false;
                        current_lines = Vec::new();
                        current_field = String::new();
                        current_form_path = String::new();
                        if let Some(slot) = slot {
                            if slot.node.kind == SOM_META_KIND_FORM {
                                if let Some(k) = form_slots.iter().position(|f| f.rel == slot.rel) {
                                    current_form_idx = k;
                                }
                            }
                        }
                        let target = path_of(rel);
                        parts.push(Vec::new());
                        cur = parts.len() - 1;
                        match text_parts.iter_mut().find(|(p, _)| *p == target) {
                            Some(entry) => entry.1.push(cur),
                            None => text_parts.push((target, vec![cur])),
                        }
                        i += 1;
                        continue;
                    }
                }
                if has_forms && md_layout_table_header(line) == Some(false) {
                    // A form table ends the open field (SOM §11.4); its rows
                    // bind like `Field:` labels, each to the nearest form
                    // declaring it.
                    if have_field && !discard {
                        stage_form_value(
                            &mut self.forms,
                            &current_form_path,
                            &current_field,
                            current_code,
                            current_url,
                            &current_lines,
                        );
                    }
                    md_keep_discarded(
                        &mut keeper,
                        &mut discarded,
                        &frame.body,
                        i,
                        cur,
                        parts[cur].len(),
                    );
                    have_field = false;
                    discard = false;
                    current_lines = Vec::new();
                    current_field = String::new();
                    current_form_path = String::new();
                    let frame_line = frame.line;
                    let table = self.read_table(
                        &frame.body,
                        i,
                        &|k| md_body_line(frame_line, k),
                        &frame.path,
                    );
                    for (row, cells) in &table.rows {
                        let row_line = md_body_line(frame_line, *row);
                        match find_field(current_form_idx, &cells[0]) {
                            None => {
                                self.reject_block(
                                    row_line,
                                    SPEC_MARKDOWN_REJECT_UNKNOWN_FIELD,
                                    format!("row \"{}\" names no field of this form", cells[0]),
                                    &frame.path,
                                    Some(vec![frame.body[*row].clone()]),
                                    md_near_miss(&cells[0], &all_field_names),
                                    None,
                                    None,
                                );
                            }
                            Some((idx, field)) => {
                                current_form_idx = idx;
                                let form_path = format!("{}/{}", frame.path, form_slots[idx].rel);
                                self.stage_row(
                                    &form_path,
                                    &[field],
                                    &cells[0],
                                    &cells[1],
                                    row_line,
                                );
                            }
                        }
                    }
                    // What the table rejected is kept where the table stood.
                    for b in self.take_pending() {
                        keeper.keep(cur, parts[cur].len(), &b);
                    }
                    i = table.end;
                    continue;
                }
                if let Some((label, first)) = md_field_label(line) {
                    if let Some((idx, field)) = find_field(current_form_idx, label) {
                        if have_field && !discard {
                            stage_form_value(
                                &mut self.forms,
                                &current_form_path,
                                &current_field,
                                current_code,
                                current_url,
                                &current_lines,
                            );
                        }
                        md_keep_discarded(
                            &mut keeper,
                            &mut discarded,
                            &frame.body,
                            i,
                            cur,
                            parts[cur].len(),
                        );
                        current_lines = Vec::new();
                        current_form_idx = idx;
                        have_field = true;
                        current_code = field.code;
                        current_url = field.url;
                        current_field = field.name;
                        current_form_path = format!("{}/{}", frame.path, form_slots[idx].rel);
                        discard = self.given_twice(
                            &current_form_path,
                            &current_field,
                            md_body_line(frame.line, i),
                        );
                        if discard {
                            discarded = self
                                .pending
                                .pop()
                                .map(|block| MdDiscarded { block, start: i });
                        }
                        current_lines.push(first.to_string());
                        fence.feed(line);
                        i += 1;
                        continue;
                    }
                }
            }
            // In a region with forms every label-shaped text line carries the
            // one escape space the emitter adds (SOM §11.4 rule 3); strip it.
            let text = if !fence.in_fence() && has_forms && md_continuation_label(line) {
                &line[1..]
            } else {
                line.as_str()
            };
            if have_field {
                current_lines.push(text.to_string());
            } else {
                parts[cur].push(text.to_string());
            }
            fence.feed(line);
            i += 1;
        }
        if have_field && !discard {
            stage_form_value(
                &mut self.forms,
                &current_form_path,
                &current_field,
                current_code,
                current_url,
                &current_lines,
            );
        }
        let end = frame.body.len();
        md_keep_discarded(
            &mut keeper,
            &mut discarded,
            &frame.body,
            end,
            cur,
            parts[cur].len(),
        );
        keeper.drain(end, cur, parts[cur].len());
        for (target, ids) in text_parts {
            let value = ids
                .iter()
                .map(|id| md_restore_value(&parts[*id]))
                .filter(|v| !v.is_empty())
                .collect::<Vec<_>>()
                .join("\n\n");
            if let Some(kept) = keeper.kept_value(&parts, &ids) {
                if !kept.is_empty() {
                    self.kept_content.insert(target.clone(), kept);
                }
            }
            if !value.is_empty() {
                self.content.insert(target, value);
            }
        }
    }

    /// Parses an id-bearing `@Form` section's body: `FieldName:` paragraphs
    /// and form-table rows bind to the named fields wherever they stand (SOM
    /// §11.4); the text that belongs to no field — before the first field, or
    /// after a table — is the form's preamble, its own content (rule 7).
    fn finalize_form(&mut self, frame: &MdFrame, node: &SomMetaNode, path: &str) {
        let declared: Vec<SomFormFieldMeta> = node
            .form
            .as_ref()
            .map(|f| f.fields.clone())
            .unwrap_or_default();
        let mut fence = MarkdownFenceTracker::new();
        let mut current_field: Option<SomFormFieldMeta> = None;
        let mut discard = false;
        let mut current_lines: Vec<String> = Vec::new();
        // The preamble's parts: the text before the first field, and text a
        // table interrupts; joined by one blank line.
        let mut preamble_parts: Vec<Vec<String>> = vec![Vec::new()];
        // Rejected blocks go to the preamble at their place (RN-11); a field
        // given twice is kept whole, its label line and continuation.
        let mut keeper = MdKeeper::new(frame);
        let mut discarded: Option<MdDiscarded> = None;

        let mut i = 0;
        while i < frame.body.len() {
            let line = &frame.body[i];
            let last = preamble_parts.len() - 1;
            keeper.drain(i, last, preamble_parts[last].len());
            if !fence.in_fence() {
                if md_layout_table_header(line) == Some(false) {
                    self.flush_form_field(path, current_field.take(), discard, &current_lines);
                    md_keep_discarded(
                        &mut keeper,
                        &mut discarded,
                        &frame.body,
                        i,
                        last,
                        preamble_parts[last].len(),
                    );
                    current_lines.clear();
                    discard = false;
                    preamble_parts.push(Vec::new());
                    let frame_line = frame.line;
                    let table =
                        self.read_table(&frame.body, i, &|k| md_body_line(frame_line, k), path);
                    for (row, cells) in &table.rows {
                        self.stage_row(
                            path,
                            &declared,
                            &cells[0],
                            &cells[1],
                            md_body_line(frame_line, *row),
                        );
                    }
                    let last = preamble_parts.len() - 1;
                    for b in self.take_pending() {
                        keeper.keep(last, preamble_parts[last].len(), &b);
                    }
                    i = table.end;
                    continue;
                }
                if let Some((label, first)) = md_field_label(line) {
                    let lower = label.to_lowercase();
                    if let Some(field) = declared.iter().find(|f| f.name.to_lowercase() == lower) {
                        self.flush_form_field(path, current_field.take(), discard, &current_lines);
                        md_keep_discarded(
                            &mut keeper,
                            &mut discarded,
                            &frame.body,
                            i,
                            last,
                            preamble_parts[last].len(),
                        );
                        current_lines.clear();
                        discard = self.given_twice(path, &field.name, md_body_line(frame.line, i));
                        if discard {
                            discarded = self
                                .pending
                                .pop()
                                .map(|block| MdDiscarded { block, start: i });
                        }
                        current_field = Some(field.clone());
                        current_lines.push(first.to_string());
                        fence.feed(line);
                        i += 1;
                        continue;
                    }
                }
            }
            // Continuation: strip the one escape space of a label-shaped line.
            let text = if !fence.in_fence() && md_continuation_label(line) {
                line[1..].to_string()
            } else {
                line.clone()
            };
            if current_field.is_some() {
                current_lines.push(text);
            } else {
                preamble_parts.last_mut().unwrap().push(text);
            }
            fence.feed(line);
            i += 1;
        }
        self.flush_form_field(path, current_field, discard, &current_lines);
        let (end, last) = (frame.body.len(), preamble_parts.len() - 1);
        md_keep_discarded(
            &mut keeper,
            &mut discarded,
            &frame.body,
            end,
            last,
            preamble_parts[last].len(),
        );
        keeper.drain(end, last, preamble_parts[last].len());
        let preamble = preamble_parts
            .iter()
            .map(|part| md_restore_value(part))
            .filter(|v| !v.is_empty())
            .collect::<Vec<_>>()
            .join("\n\n");
        if !preamble.is_empty() {
            self.content.insert(path.to_string(), preamble);
        }
        let ids: Vec<usize> = (0..preamble_parts.len()).collect();
        if let Some(kept) = keeper.kept_value(&preamble_parts, &ids) {
            if !kept.is_empty() {
                self.kept_content.insert(path.to_string(), kept);
            }
        }
    }

    /// Stages the open `Field:` paragraph of an id-bearing form, unless it
    /// repeats a field given before.
    fn flush_form_field(
        &mut self,
        path: &str,
        field: Option<SomFormFieldMeta>,
        discard: bool,
        lines: &[String],
    ) {
        if let Some(field) = field {
            if !discard {
                stage_form_value(
                    &mut self.forms,
                    path,
                    &field.name,
                    field.code,
                    field.url,
                    lines,
                );
            }
        }
    }

    // --- Layout tables (SOM §11.4, §11.5) --------------------------------------

    /// Reads the table whose header is `lines[start]`; a broken delimiter row
    /// or a row of another cell count is a malformedBlock.
    fn read_table(
        &mut self,
        lines: &[String],
        start: usize,
        line_of: &dyn Fn(usize) -> usize,
        anchor: &str,
    ) -> MdTable {
        let mut end = start + 1;
        while end < lines.len() && md_table_line(&lines[end]) {
            end += 1;
        }
        let mut table = MdTable {
            rows: Vec::new(),
            end,
        };
        let header = md_row_cells(&lines[start]);
        let delimiter = if start + 1 < end {
            let cells = md_row_cells(&lines[start + 1]);
            if cells.iter().all(|c| md_delimiter_cell(c)) {
                Some(cells)
            } else {
                None
            }
        } else {
            None
        };
        match &delimiter {
            Some(d) if d.len() == header.len() => {}
            _ => {
                let message = if delimiter.is_none() {
                    "table without its delimiter row"
                } else {
                    "table whose delimiter row does not match its header"
                };
                self.reject_block(
                    line_of(start),
                    SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
                    message.to_string(),
                    anchor,
                    Some(lines[start..end].to_vec()),
                    None,
                    None,
                    None,
                );
                return table;
            }
        }
        for (k, line) in lines.iter().enumerate().take(end).skip(start + 2) {
            let cells = md_row_cells(line);
            if cells.len() != header.len() {
                self.reject_block(
                    line_of(k),
                    SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
                    format!(
                        "table row with {} cells, the header has {}",
                        cells.len(),
                        header.len()
                    ),
                    anchor,
                    Some(vec![line.clone()]),
                    None,
                    None,
                    None,
                );
                continue;
            }
            table.rows.push((k, cells));
        }
        table
    }

    /// Whether `field` of the form at `form_path` was given before; reports the
    /// repeat (malformedBlock, the first occurrence kept) when it was.
    fn given_twice(&mut self, form_path: &str, field: &str, line: usize) -> bool {
        if self
            .given
            .entry(form_path.to_string())
            .or_default()
            .insert(field.to_string())
        {
            return false;
        }
        // The repeat's held block names the field and the form holding the
        // kept value (RN-11).
        self.reject_block(
            line,
            SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
            format!("field \"{}\" given twice", field),
            form_path,
            None,
            Some(field.to_string()),
            None,
            Some(form_path.to_string()),
        );
        true
    }

    /// Stages one row of a form table (or a section table).
    fn stage_row(
        &mut self,
        form_path: &str,
        fields: &[SomFormFieldMeta],
        label: &str,
        cell: &str,
        line: usize,
    ) {
        let lower = label.to_lowercase();
        let Some(field) = fields.iter().find(|f| f.name.to_lowercase() == lower) else {
            let names: Vec<&str> = fields.iter().map(|f| f.name.as_str()).collect();
            self.reject_block(
                line,
                SPEC_MARKDOWN_REJECT_UNKNOWN_FIELD,
                format!("row \"{}\" names no field of this form", label),
                form_path,
                None,
                md_near_miss(label, &names),
                None,
                None,
            );
            return;
        };
        let value = md_cell_value(cell, field);
        if value.is_empty() || self.given_twice(form_path, &field.name, line) {
            return;
        }
        self.forms
            .entry(form_path.to_string())
            .or_default()
            .insert(field.name.clone(), value);
    }

    /// Reads and removes every section table of `frame`'s body (SOM §11.5).
    fn extract_section_tables(&mut self, frame: &mut MdFrame, node: &SomMetaNode) {
        let mut fence = MarkdownFenceTracker::new();
        let mut i = 0;
        while i < frame.body.len() {
            if fence.in_fence() || md_layout_table_header(&frame.body[i]) != Some(true) {
                fence.feed(&frame.body[i]);
                i += 1;
                continue;
            }
            let frame_line = frame.line;
            let table = self.read_table(
                &frame.body,
                i,
                &|k| md_body_line(frame_line, k),
                &frame.path,
            );
            let mut target: Option<(String, Vec<SomFormFieldMeta>)> = None;
            let mut skip = false;
            // The rejected section's block (its index in the hold): its row
            // and the rows continuing it.
            let mut skipped: Option<usize> = None;
            for (row, cells) in &table.rows {
                let line_no = md_body_line(frame_line, *row);
                let section = md_cell_id(&cells[0]);
                if section.is_empty() && skip {
                    if let Some(k) = skipped {
                        self.pending[k].lines.push(frame.body[*row].clone());
                    }
                    continue;
                }
                if !section.is_empty() {
                    target = self.section_table_target(&frame.path, frame_line, node, &section);
                    skip = target.is_none();
                    if skip {
                        let near = self.near_section(node, &section);
                        skipped = Some(self.reject_block(
                            line_no,
                            SPEC_MARKDOWN_REJECT_UNKNOWN_SECTION,
                            format!(
                                "section-table row names no child section of \"{}\"",
                                frame.path
                            ),
                            &section,
                            Some(vec![frame.body[*row].clone()]),
                            None,
                            near,
                            None,
                        ));
                        continue;
                    }
                }
                let Some((form_path, fields)) = &target else {
                    self.reject_block(
                        line_no,
                        SPEC_MARKDOWN_REJECT_UNKNOWN_SECTION,
                        "section-table row names no section".to_string(),
                        &frame.path,
                        Some(vec![frame.body[*row].clone()]),
                        None,
                        None,
                        None,
                    );
                    continue;
                };
                let (form_path, fields) = (form_path.clone(), fields.clone());
                self.stage_row(&form_path, &fields, &cells[1], &cells[2], line_no);
            }
            for line in &mut frame.body[i..table.end] {
                line.clear();
            }
            // What the table rejected is kept where the table stood.
            self.mark_pending(frame, i, i);
            i = table.end;
        }
    }

    /// The item class's own form (its class-level `@Form`, a transparent body
    /// slot), or `None` when the class carries none or more than one.
    fn item_form(&self, element: &SomMetaNode) -> Option<MdNodeRel> {
        self.codec.item_form(element)
    }

    /// The form a section-table `Section` cell names under `node`: its path
    /// and fields. A `<LIST>/<item>` cell names an item's form, registering the
    /// item when no heading opened it.
    fn section_table_target(
        &mut self,
        frame_path: &str,
        frame_line: usize,
        node: &SomMetaNode,
        section: &str,
    ) -> Option<(String, Vec<SomFormFieldMeta>)> {
        let parts: Vec<&str> = section.split('/').map(str::trim).collect();
        for entry in self.codec.effective_children(node) {
            let child = &entry.node;
            let child_id = self.codec.heading_id_of(child);
            if parts.len() == 1 && child.kind == SOM_META_KIND_FORM && child_id == section {
                let fields = child
                    .form
                    .as_ref()
                    .map(|f| f.fields.clone())
                    .unwrap_or_default();
                return Some((format!("{}/{}", frame_path, entry.rel), fields));
            }
            if parts.len() == 2 && child.kind == SOM_META_KIND_LIST && child_id == parts[0] {
                let form = child
                    .element_node
                    .as_ref()
                    .and_then(|e| self.item_form(e))?;
                let (n, stored_id, has_n) = md_item_identity(child, parts[1]);
                let list_path = format!("{}/{}", frame_path, entry.rel);
                let existing = self.lists.get(&list_path).and_then(|state| {
                    state
                        .items
                        .iter()
                        .find(|p| {
                            let key = state
                                .ids
                                .get(*p)
                                .map(String::as_str)
                                .unwrap_or(&p[list_path.len() + 1..]);
                            key == parts[1]
                        })
                        .cloned()
                });
                let item_path = match existing {
                    Some(p) => p,
                    None => self.open_item(
                        0,
                        &list_path,
                        child.clone(),
                        n,
                        &stored_id,
                        has_n,
                        "",
                        &MD_NO_KEYS,
                        frame_line,
                        false,
                    ),
                };
                let fields = form
                    .node
                    .form
                    .as_ref()
                    .map(|f| f.fields.clone())
                    .unwrap_or_default();
                return Some((format!("{}/{}", item_path, form.rel), fields));
            }
        }
        None
    }

    // --- List bodies: `refs` and `records` (SOM §11.5) -------------------------

    /// A list container's body: one `refs` or `records` div stands for its
    /// items.
    fn finalize_list_body(&mut self, frame: &mut MdFrame, list_node: &Rc<SomMetaNode>) {
        let mut fence = MarkdownFenceTracker::new();
        for i in 0..frame.body.len() {
            let kind = match md_list_div_open(&frame.body[i]) {
                Some(kind) if !fence.in_fence() => kind,
                _ => {
                    fence.feed(&frame.body[i]);
                    continue;
                }
            };
            let Some(close) =
                (i + 1..frame.body.len()).find(|&k| md_div_close_line(&frame.body[k]))
            else {
                // The fence's lines read as text; kept, they are the rejected
                // div (the container's parent holds it, see `finalize`).
                self.reject_block(
                    md_body_line(frame.line, i),
                    SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
                    format!("unclosed {} fence", kind),
                    &frame.path,
                    Some(frame.body[i..].to_vec()),
                    None,
                    None,
                    None,
                );
                let end = frame.body.len();
                self.mark_pending(frame, i, end);
                return;
            };
            let div_lines = frame.body[i..=close].to_vec();
            let beside_text = frame
                .body
                .iter()
                .enumerate()
                .any(|(k, l)| (k < i || k > close) && !l.trim().is_empty());
            let has_items = self
                .lists
                .get(&frame.path)
                .is_some_and(|s| !s.items.is_empty());
            if beside_text || has_items {
                self.reject_block(
                    md_body_line(frame.line, i),
                    SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
                    format!(
                        "a {} div beside {} in a list container",
                        kind,
                        if has_items {
                            "item headings"
                        } else {
                            "other text"
                        }
                    ),
                    &frame.path,
                    Some(div_lines),
                    None,
                    None,
                    None,
                );
            } else {
                let inner = frame.body[i + 1..close].to_vec();
                if kind == "refs" {
                    self.stage_reference_line(frame, list_node, &inner, i, &div_lines);
                } else {
                    self.stage_record_table(frame, list_node, &inner, i, &div_lines);
                }
            }
            for line in &mut frame.body[i..=close] {
                line.clear();
            }
            // What the div rejected is kept after it.
            self.mark_pending(frame, close + 1, close + 1);
            return;
        }
    }

    /// The reference field of `element`'s items, with the rel of its form.
    fn reference_field(&self, element: &SomMetaNode) -> Option<(String, SomFormFieldMeta)> {
        let is_ref = |n: &SomMetaNode| -> Option<SomFormFieldMeta> {
            let form = n.form.as_ref()?;
            if n.kind != SOM_META_KIND_FORM
                || form.fields.len() != 1
                || form.fields[0].refers_to.is_empty()
                || !n.extra.iter().any(|e| e.annotation == "Reference")
            {
                return None;
            }
            Some(form.fields[0].clone())
        };
        self.codec
            .body_slots(element)
            .into_iter()
            .chain(self.codec.effective_children(element))
            .find_map(|s| is_ref(&s.node).map(|f| (s.rel, f)))
    }

    /// A `refs` div: ids split on commas and whitespace, links read as their
    /// texts.
    fn stage_reference_line(
        &mut self,
        frame: &MdFrame,
        list_node: &Rc<SomMetaNode>,
        inner: &[String],
        at: usize,
        div_lines: &[String],
    ) {
        let reference = list_node
            .element_node
            .as_ref()
            .and_then(|e| self.reference_field(e));
        let Some((rel, field)) = reference else {
            self.reject_div(
                frame,
                at,
                SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
                "a refs div in a list whose items are not references",
                div_lines,
            );
            return;
        };
        let joined = inner.join(" ");
        let ids: Vec<String> = joined
            .split(|c: char| c == ',' || is_go_space(c))
            .filter(|t| !t.is_empty())
            .map(|t| md_find_link_text(t).unwrap_or(t).to_string())
            .collect();
        if ids.is_empty() {
            self.reject_div(
                frame,
                at,
                SPEC_MARKDOWN_REJECT_MISSING_VALUE,
                "an empty refs div",
                div_lines,
            );
            return;
        }
        let pattern = md_item_pattern(list_node);
        let member = if list_node.member_name.is_empty() {
            list_node.segment().to_string()
        } else {
            list_node.member_name.clone()
        };
        for (k, id) in ids.iter().enumerate() {
            let positional = effective_list_item_section_id(None, &pattern, k + 1, &member);
            let (n, stored_id, has_n) = md_item_identity(list_node, &positional);
            let item_path = self.open_item(
                0,
                &frame.path,
                list_node.clone(),
                n,
                &stored_id,
                has_n,
                "",
                &MD_NO_KEYS,
                frame.line,
                false,
            );
            let form_path = if rel == "." {
                item_path
            } else {
                format!("{}/{}", item_path, rel)
            };
            self.forms
                .entry(form_path)
                .or_default()
                .insert(field.name.clone(), id.clone());
        }
    }

    /// A `records` div: one table, `Id` first, `Title` optionally second.
    fn stage_record_table(
        &mut self,
        frame: &MdFrame,
        list_node: &Rc<SomMetaNode>,
        inner: &[String],
        at: usize,
        div_lines: &[String],
    ) {
        let frame_line = frame.line;
        let line_of = |k: usize| md_body_line(frame_line, at + 1 + k);
        let Some(start) = inner.iter().position(|l| !l.trim().is_empty()) else {
            self.reject_div(
                frame,
                at,
                SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
                "a records div holding no table",
                div_lines,
            );
            return;
        };
        if !md_table_line(&inner[start]) {
            self.reject_div(
                frame,
                at,
                SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
                "a records div holding no table",
                div_lines,
            );
            return;
        }
        let header = md_row_cells(&inner[start]);
        if header[0] != "Id" {
            self.reject_div(
                frame,
                at,
                SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
                "a records table whose first column is not Id",
                div_lines,
            );
            return;
        }
        let Some(form) = list_node
            .element_node
            .as_ref()
            .and_then(|e| self.item_form(e))
        else {
            self.reject_div(
                frame,
                at,
                SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
                "a records div in a list whose items have no single form",
                div_lines,
            );
            return;
        };
        let fields: Vec<SomFormFieldMeta> = form
            .node
            .form
            .as_ref()
            .map(|f| f.fields.clone())
            .unwrap_or_default();
        let with_title = header.len() > 1 && header[1] == "Title";
        let first_column = if with_title { 2 } else { 1 };
        let mut columns: Vec<SomFormFieldMeta> = Vec::new();
        for name in &header[first_column..] {
            let lower = name.to_lowercase();
            let Some(field) = fields.iter().find(|f| f.name.to_lowercase() == lower) else {
                // The table is skipped whole, so the whole div is kept.
                let names: Vec<&str> = fields.iter().map(|f| f.name.as_str()).collect();
                self.reject_block(
                    line_of(start),
                    SPEC_MARKDOWN_REJECT_UNKNOWN_FIELD,
                    format!("records column \"{}\" names no field of the items", name),
                    &frame.path,
                    Some(div_lines.to_vec()),
                    md_near_miss(name, &names),
                    None,
                    None,
                );
                return;
            };
            columns.push(field.clone());
        }
        let table = self.read_table(inner, start, &line_of, &frame.path);
        for (row, cells) in &table.rows {
            let (n, stored_id, has_n) = md_item_identity(list_node, &md_cell_id(&cells[0]));
            let title = if with_title {
                cells[1].replace("\\|", "|").replace("<br>", "\n")
            } else {
                String::new()
            };
            // open_item stages a title that differs from the `<stem> <n>`
            // default.
            let item_path = self.open_item(
                0,
                &frame.path,
                list_node.clone(),
                n,
                &stored_id,
                has_n,
                &title,
                &MD_NO_KEYS,
                line_of(*row),
                false,
            );
            let form_path = format!("{}/{}", item_path, form.rel);
            for (c, field) in columns.iter().enumerate() {
                let value = md_cell_value(&cells[first_column + c], field);
                if !value.is_empty() {
                    self.forms
                        .entry(form_path.clone())
                        .or_default()
                        .insert(field.name.clone(), value);
                }
            }
        }
    }

    /// Whether `n` is a `@SameAs` copy (SOM §11.2): its anchor and its
    /// descendants' are qualified with the section above it.
    fn is_copy_node(&self, n: &SomMetaNode) -> bool {
        self.codec.is_copy_node(n)
    }

    /// Rejects a `refs` / `records` div whole: reported at its opening line
    /// (body index `at`), held as its lines `div_lines` (RN-11).
    fn reject_div(
        &mut self,
        frame: &MdFrame,
        at: usize,
        reason: &str,
        message: &str,
        div_lines: &[String],
    ) {
        self.reject_block(
            md_body_line(frame.line, at),
            reason,
            message.to_string(),
            &frame.path,
            Some(div_lines.to_vec()),
            None,
            None,
            None,
        );
    }
}

/// The heading keys of a list item the body registers (no heading comment).
const MD_NO_KEYS: MdHeadingKeys = MdHeadingKeys {
    code_spec: String::new(),
    units: String::new(),
    changes: String::new(),
};

fn stage_form_value(
    forms: &mut BTreeMap<String, BTreeMap<String, String>>,
    path: &str,
    field: &str,
    code: bool,
    url: bool,
    lines: &[String],
) {
    let restored = md_restore_value(lines);
    let value = if code {
        md_decode_code_span(&restored)
    } else if url {
        spec_normalize_url_value(&restored)
    } else {
        restored
    };
    if !value.is_empty() {
        forms
            .entry(path.to_string())
            .or_default()
            .insert(field.to_string(), value);
    }
}

/// `^<member>-([0-9]+)$` — the anonymous `<member>-<n>` item id.
fn md_anon_item_number(member: &str, id: &str) -> Option<i64> {
    let rest = id.strip_prefix(member)?.strip_prefix('-')?;
    if rest.is_empty() || !rest.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    rest.parse::<i64>().ok()
}

/// How an item `id` of `list_node` is read, as a heading's, a records row's or
/// a section-table row's: `(n, stored_id, has_n)` — the item number it names
/// (`has_n`; else the next free one) and the id it stores (`""` for none). The
/// `<member>-<n>` fallback id is positional and stores nothing; any other id
/// — the `@SectionIdPattern` resolved with a number included — is stored, on
/// the next item (YRD3: stored ids round-trip through md as well as yaml; the
/// path is only the item's position, SOM §11.6).
fn md_item_identity(list_node: &SomMetaNode, id: &str) -> (i64, String, bool) {
    let member = if list_node.member_name.is_empty() {
        list_node.segment()
    } else {
        list_node.member_name.as_str()
    };
    if let Some(n) = md_anon_item_number(member, id) {
        return (n, String::new(), true);
    }
    (0, id.to_string(), false)
}

// --- Reading view: cells, ids, links (SOM §11.4, §11.5) ----------------------

/// The whitespace JavaScript's `\s` and `trim()` know, which the reference
/// codecs decide by.
fn md_is_js_space(c: char) -> bool {
    matches!(
        c,
        '\t' | '\n' | '\u{0B}' | '\u{0C}' | '\r' | ' ' | '\u{A0}' | '\u{1680}' | '\u{2000}'
            ..='\u{200A}'
                | '\u{2028}'
                | '\u{2029}'
                | '\u{202F}'
                | '\u{205F}'
                | '\u{3000}'
                | '\u{FEFF}'
    )
}

/// `s` without the leading and trailing whitespace the reference codecs trim.
fn md_trim_js_ws(s: &str) -> &str {
    s.trim_matches(md_is_js_space)
}

/// The declared fields of form `node` (none for a node without a form).
fn md_fields_of(node: &SomMetaNode) -> &[SomFormFieldMeta] {
    match &node.form {
        Some(form) => &form.fields,
        None => &[],
    }
}

/// The stem of the positional ids of a pattern-less list: its member name,
/// else its segment.
fn md_member_stem(node: &SomMetaNode) -> String {
    if node.member_name.is_empty() {
        node.segment().to_string()
    } else {
        node.member_name.clone()
    }
}

/// The keys of `sorted` at or below `prefix` (equal, or continuing after a
/// `/`): a binary search to the first key not before it, then the run sharing
/// it as a prefix, so a large document is not scanned once per list item.
fn md_keys_under<'k>(sorted: &'k [String], prefix: &str) -> Vec<&'k String> {
    let start = sorted.partition_point(|k| k.as_str() < prefix);
    sorted[start..]
        .iter()
        .take_while(|k| k.starts_with(prefix))
        .filter(|k| k.len() == prefix.len() || k.as_bytes()[prefix.len()] == b'/')
        .collect()
}

/// `^[A-Z][A-Z0-9]*(-[A-Z0-9]+)*$`: a section id as a reference holds it.
fn md_is_id_shape(s: &str) -> bool {
    let b = s.as_bytes();
    let up_digit = |c: u8| c.is_ascii_uppercase() || c.is_ascii_digit();
    if b.is_empty() || !b[0].is_ascii_uppercase() {
        return false;
    }
    let mut i = 1;
    while i < b.len() && up_digit(b[i]) {
        i += 1;
    }
    while i < b.len() {
        if b[i] != b'-' || i + 1 >= b.len() || !up_digit(b[i + 1]) {
            return false;
        }
        i += 1;
        while i < b.len() && up_digit(b[i]) {
            i += 1;
        }
    }
    true
}

/// `^\s*([-*+]\s|[0-9]+[.)]\s|>|```|~~~|:::)`: a one-line value Markdown reads
/// as a block — a list item, a block quote (review comment and question blocks
/// among them), a fence or a fenced div. A table needs two lines, so it is
/// caught by the line break.
fn md_block_start(v: &str) -> bool {
    let rest = v.trim_start_matches(md_is_js_space);
    let mut chars = rest.chars();
    let Some(first) = chars.next() else {
        return false;
    };
    if matches!(first, '-' | '*' | '+') && chars.next().is_some_and(md_is_js_space) {
        return true;
    }
    if first.is_ascii_digit() {
        let after = rest.trim_start_matches(|c: char| c.is_ascii_digit());
        let mut a = after.chars();
        if matches!(a.next(), Some('.') | Some(')')) && a.next().is_some_and(md_is_js_space) {
            return true;
        }
    }
    first == '>' || rest.starts_with("```") || rest.starts_with("~~~") || rest.starts_with(":::")
}

/// `^(?:\||#{1,6}(?:\s|$)|=+$|(?:[-*_]\s*){3,}$|<)`: a line that is a block of
/// its own or would make the line above one, beyond [`md_block_start`] — a
/// table row, an ATX heading, a setext underline or a thematic break, an HTML
/// block.
fn md_wrapped_line_block(l: &str) -> bool {
    if l.starts_with('|') || l.starts_with('<') {
        return true;
    }
    let hashes = l.len() - l.trim_start_matches('#').len();
    if (1..=6).contains(&hashes) {
        match l[hashes..].chars().next() {
            None => return true,
            Some(c) if md_is_js_space(c) => return true,
            _ => {}
        }
    }
    if !l.is_empty() && l.bytes().all(|c| c == b'=') {
        return true;
    }
    if !l.starts_with(['-', '*', '_']) {
        return false;
    }
    let mut marks = 0;
    for c in l.chars() {
        if matches!(c, '-' | '*' | '_') {
            marks += 1;
        } else if !md_is_js_space(c) {
            return false;
        }
    }
    marks >= 3
}

/// Whether `value` of form field `f` is written as a table row: not when the
/// model flags the field `multiParagraph`, nor when the value holds a line
/// break other than the soft breaks of one wrapped paragraph
/// ([`SpecDocumentMarkdown::wrapped_paragraph_joined`]; a `code` value keeps
/// every line break), is a block of Markdown, holds a backslash directly
/// before `|`, or holds `<!--`. There is no length limit.
fn md_is_cell_value(f: &SomFormFieldMeta, value: &str) -> bool {
    if f.multi_paragraph || value.contains("\\|") || value.contains("<!--") {
        return false;
    }
    if value.contains('\n')
        && (f.code || SpecDocumentMarkdown::wrapped_paragraph_joined(value).is_none())
    {
        return false;
    }
    !md_block_start(value)
}

/// The table cell for `value`: a wrapped paragraph on one line, a
/// `code: true` value as its inline code span, a `url: true` value that is one
/// URL as its autolink, every `|` written `\|`.
fn md_cell_text(f: &SomFormFieldMeta, value: &str) -> String {
    let joined = SpecDocumentMarkdown::wrapped_paragraph_joined(value);
    let value = joined.as_deref().unwrap_or(value);
    let text = if f.code && md_is_inline_code(value) {
        md_encode_code_span(value)
    } else if f.url {
        spec_url_autolink(value)
    } else {
        value.to_string()
    };
    text.replace('|', "\\|")
}

/// The `@SectionIdPattern` of a list's items: the list's own, else its element
/// class's.
fn md_item_pattern(list_node: &SomMetaNode) -> String {
    if !list_node.section_id_pattern.is_empty() {
        return list_node.section_id_pattern.clone();
    }
    list_node
        .element_node
        .as_ref()
        .map(|e| e.section_id_pattern.clone())
        .unwrap_or_default()
}

fn md_is_value_leaf(kind: &str) -> bool {
    kind == SOM_META_KIND_CONTENT
        || kind == SOM_META_KIND_SCALAR
        || kind == SOM_META_KIND_ENUM_VALUE
}

/// The parse-side value restoration (SOM §11.3): trim leading/trailing blank
/// lines and unescape `\#`-escaped heading lines outside fences.
/// Whether a code field's `value` is written as an inline code span (SOM §11.4
/// rule 8): it is non-empty and on one line. A multi-line value keeps the prose
/// rendering — a code span cannot cross a line break without markdown joining
/// the lines.
fn md_is_inline_code(value: &str) -> bool {
    !value.is_empty() && !value.contains('\n')
}

/// `value` as a CommonMark inline code span: delimited by one backtick more
/// than the longest backtick run inside it, and padded with one space on each
/// side when it begins or ends with a backtick or a space — the padding
/// CommonMark strips again, so the span's content is exactly `value`.
fn md_encode_code_span(value: &str) -> String {
    let mut longest = 0usize;
    let mut run = 0usize;
    for c in value.chars() {
        if c == '`' {
            run += 1;
            longest = longest.max(run);
        } else {
            run = 0;
        }
    }
    let fence = "`".repeat(longest + 1);
    let edge = |c: Option<char>| matches!(c, Some('`') | Some(' '));
    let pad = if edge(value.chars().next()) || edge(value.chars().last()) {
        " "
    } else {
        ""
    };
    format!("{}{}{}{}{}", fence, pad, value, pad, fence)
}

/// The inverse of the emitter's code span (SOM §11.4 rule 8): a single-line
/// `value` delimited by equal backtick runs loses them, and one padding space on
/// each side when both are present. Anything else — a value written by hand
/// without a span — is kept as written.
fn md_decode_code_span(value: &str) -> String {
    if value.contains('\n') {
        return value.to_string();
    }
    // `^(`+)([\s\S]*[^`])(`+)$`: the maximal leading and trailing backtick
    // runs around an inner part that holds at least one other character.
    let lead = value.len() - value.trim_start_matches('`').len();
    let trail = value.len() - value.trim_end_matches('`').len();
    if lead == 0 || trail == 0 || lead == value.len() || lead != trail {
        return value.to_string();
    }
    let inner = &value[lead..value.len() - trail];
    if inner.len() >= 2
        && inner.starts_with(' ')
        && inner.ends_with(' ')
        && !inner.trim().is_empty()
    {
        return inner[1..inner.len() - 1].to_string();
    }
    inner.to_string()
}

fn md_restore_value(body: &[String]) -> String {
    let mut fence = MarkdownFenceTracker::new();
    let mut out: Vec<&str> = Vec::with_capacity(body.len());
    for line in body {
        if !fence.in_fence()
            && (md_escaped_heading(line)
                || (line.starts_with('\\') && markdown_escapable_div(line)))
        {
            out.push(&line[1..]);
        } else if !fence.in_fence() && md_header_shaped(line, 1) {
            out.push(&line[1..]); // DI-2: the emitter's escape space.
        } else {
            out.push(line);
        }
        fence.feed(line);
    }
    let joined = out.join("\n");
    let stripped = md_strip_leading_blank_lines(&joined);
    md_strip_trailing_blank_lines(stripped).to_string()
}

fn md_lists_json(
    list_order: &[String],
    lists: &HashMap<String, MdListState>,
) -> BTreeMap<String, ListJson> {
    let mut out = BTreeMap::new();
    for key in list_order {
        let state = &lists[key];
        out.insert(
            key.clone(),
            ListJson {
                seq: state.max_n,
                items: state.items.clone(),
                ids: state.ids.clone(),
            },
        );
    }
    out
}

#[cfg(test)]
mod heading_key_tests {
    use super::{md_code_spec_of, md_units_of};

    // Both keys follow the pattern `"…"|'…'|[^,\s>]+`: an unclosed quote is
    // not a quoted value, so the third alternative reads it as a bare one.
    #[test]
    fn code_spec_and_units_read_quoted_bare_and_unclosed_alike() {
        assert_eq!(md_code_spec_of(r#" codeSpec="A,B""#), "A,B");
        assert_eq!(md_code_spec_of(" codeSpec='A'"), "A");
        assert_eq!(md_code_spec_of(" codeSpec=A,B"), "A");
        assert_eq!(md_code_spec_of(r#" codeSpec="A"#), r#""A"#);
        assert_eq!(md_units_of(r#" units="A"#), r#""A"#);
        assert_eq!(md_code_spec_of(" other=1"), "");
    }
}
