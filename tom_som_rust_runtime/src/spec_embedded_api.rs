//! `spec_embedded_api` — the SOM document API of embedded members (SOM §11.3
//! rule 7, SOM §12.3 rule 8), a port of the Dart reference
//! `spec_embedded.dart` (by way of the Go and C++ runtimes): the definition of
//! a member, the canonical writing, the document API and the binding.
//!
//! A member annotated `@ContentType('Embedded', …)` holds a YAML value checked
//! against a JSON Schema (the release document's dependency changes, `DEPCH`,
//! a list of todos keyed by `id`, are one):
//!
//! - **Stored as text.** A [`SpecDocument`] keeps the value as its YAML text
//!   in the content store, so [`SpecDocument::content`] answers the text and
//!   every text-level tool (review marks, diffs) keeps working;
//!   [`SpecDocument::embedded`] answers the parsed value. The
//!   `.tomspecs.yaml` codec writes it as the YAML list or mapping itself, the
//!   Markdown rendition as one fenced `yaml` block ([`embedded_yaml_fence`]).
//! - **Written canonically.** [`SpecDocument::set_embedded`] writes a value
//!   as canonical YAML ([`write_embedded_yaml`]): the keys of a mapping in the
//!   order its schema declares them, two-space indent, block style only,
//!   strings quoted only where YAML needs it — so rewriting an unchanged value
//!   changes no byte. It refuses a value its schema does not accept and a
//!   stored block it cannot read. A document bound to its model
//!   ([`SpecEmbeddedBinding`]) writes every value of an embedded member this
//!   way.
//! - **Checked as DocSpecs checks it,** under the same finding names.

use std::cell::RefCell;
use std::collections::HashMap;

use crate::docspecs_validator::{
    DOCSPECS_RULE_EMBEDDED_MISSING, DOCSPECS_RULE_EMBEDDED_PARSE,
    DOCSPECS_RULE_EMBEDDED_SCHEMA_UNSUPPORTED,
};
use crate::json::Json;
use crate::spec_document::SpecDocument;
use crate::spec_document_yaml::{format_yaml_float, is_plain_yaml_scalar};
use crate::spec_embedded::{
    check_embedded_value, check_embedded_yaml, find_embedded_yaml_block, parse_embedded_yaml,
    SpecEmbeddedContent, SpecEmbeddedFinding, SpecEmbeddedParse,
};
use crate::spec_embedded_yaml::{YKind, YNode};
use crate::spec_json_schema::{SpecSchemaResolver, SpecSchemaView};
use crate::spec_meta::{SomContentTypeMeta, SomMetaNode, SomMetaTree, SOM_META_KIND_CONTENT};
use crate::spec_model::{SpecField, SpecModel};
use crate::spec_reflection::{SpecReflection, SPEC_NODE_KIND_CONTENT};
use crate::spec_review_annotations::review_marks;

/// An embedded value that was not read or not written; nothing was changed.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecEmbeddedException {
    /// Why: `embeddedParse` (the stored text, or the text written, does not
    /// read), `embeddedMissing` (rendition text), `embeddedSchema`,
    /// `embeddedDuplicateKey` or `embeddedSchemaNotFound` (the value was not
    /// written); `notEmbedded` when the path is no embedded member.
    pub code: String,
    /// The document path.
    pub path: String,
    /// What went wrong.
    pub message: String,
    /// The findings behind it, in order; may be empty.
    pub findings: Vec<SpecEmbeddedFinding>,
}

impl SpecEmbeddedException {
    fn new(code: &str, path: &str, message: impl Into<String>) -> SpecEmbeddedException {
        SpecEmbeddedException {
            code: code.to_string(),
            path: path.to_string(),
            message: message.into(),
            findings: Vec::new(),
        }
    }
}

impl std::fmt::Display for SpecEmbeddedException {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}", self.message)
    }
}

impl std::error::Error for SpecEmbeddedException {}

fn finding(
    code: &'static str,
    message: impl Into<String>,
    line: Option<usize>,
) -> SpecEmbeddedFinding {
    SpecEmbeddedFinding {
        code,
        message: message.into(),
        line,
    }
}

// ---------------------------------------------------------------------------
// The definition
// ---------------------------------------------------------------------------

/// The definition of a model member annotated `@ContentType('Embedded', …)`;
/// `None` for any other member (and for `None`).
pub fn spec_embedded_content_of_field(field: Option<&SpecField>) -> Option<SpecEmbeddedContent> {
    let field = field?;
    let annotation = field.annotation("ContentType");
    let argument = |name: &str| -> Option<String> {
        match annotation.and_then(|a| a.argument(name)) {
            Some(Json::Str(s)) if !s.is_empty() => Some(s.clone()),
            _ => None,
        }
    };
    let typ = if field.content_type.is_empty() {
        argument("type").unwrap_or_default()
    } else {
        field.content_type.clone()
    };
    if typ != "Embedded" {
        return None;
    }
    Some(SpecEmbeddedContent {
        media_type: argument("mediaType"),
        schema: argument("schema"),
        shape: argument("shape").unwrap_or_else(|| "value".to_string()),
        item_key: argument("itemKey"),
    })
}

/// The definition carried by a metadata node's content type; `None` unless
/// it is embedded.
pub fn spec_embedded_content_of_meta(
    meta: Option<&SomContentTypeMeta>,
) -> Option<SpecEmbeddedContent> {
    let meta = meta?;
    if !meta.is_embedded() {
        return None;
    }
    let nonempty = |v: &Option<String>| v.clone().filter(|s| !s.is_empty());
    Some(SpecEmbeddedContent {
        media_type: nonempty(&meta.media_type),
        schema: nonempty(&meta.schema),
        shape: nonempty(&meta.shape).unwrap_or_else(|| "value".to_string()),
        item_key: nonempty(&meta.item_key),
    })
}

/// The findings of a stored embedded value `text` of the member `content` in
/// the section `section_id` (the instance tier, SOM §9 phase 11):
/// `embeddedMissing` for an empty value, and for rendition text
/// ([`is_embedded_rendition_text`]) whose content is not one fenced `yaml`
/// block (else its block is checked, lines counted in `text`); otherwise
/// [`check_embedded_yaml`], lines counted in the YAML text.
pub fn check_embedded_stored(
    text: &str,
    content: &SpecEmbeddedContent,
    resolver: &SpecSchemaResolver,
    section_id: &str,
) -> Vec<SpecEmbeddedFinding> {
    if text.trim().is_empty() {
        return vec![finding(
            DOCSPECS_RULE_EMBEDDED_MISSING,
            "the member holds no value",
            None,
        )];
    }
    if is_embedded_rendition_text(text) {
        let lines: Vec<&str> = text.split('\n').collect();
        let block = find_embedded_yaml_block(&lines, 1);
        if let Some(problem) = block.problem {
            return vec![finding(DOCSPECS_RULE_EMBEDDED_MISSING, problem, None)];
        }
        return check_embedded_yaml(
            &block.content,
            content,
            resolver,
            section_id,
            block.content_line,
        );
    }
    check_embedded_yaml(text, content, resolver, section_id, 1)
}

/// The definition of the embedded member at `path` of a document of
/// `model`; `None` when `path` is no embedded content leaf.
pub fn spec_embedded_content_at(model: &SpecModel, path: &str) -> Option<SpecEmbeddedContent> {
    let res = SpecReflection::new(model).resolve(path)?;
    if res.kind != SPEC_NODE_KIND_CONTENT {
        return None;
    }
    spec_embedded_content_of_field(res.field.as_ref())
}

/// The section id an embedded value at `path` reports its entries under
/// (`DEPCH` in `DEPCH#DEP-3`): the stored id of the item it belongs to, else
/// the owner's section id, else the owner's path segment.
pub fn spec_embedded_section_id(model: &SpecModel, doc: &SpecDocument, path: &str) -> String {
    let slash = match path.rfind('/') {
        Some(s) if s > 0 => s,
        _ => return path.to_string(),
    };
    let owner = &path[..slash];
    if let Some(stored) = doc.item_section_id(owner) {
        return stored.clone();
    }
    if let Some(res) = SpecReflection::new(model).resolve(owner) {
        if let Some(f) = res.field.as_ref().filter(|f| !f.section_id.is_empty()) {
            return f.section_id.clone();
        }
        if let Some(c) = res
            .target_class
            .as_ref()
            .filter(|c| !c.section_id.is_empty())
        {
            return c.section_id.clone();
        }
        if res.field.is_none() {
            if let Some(r) = res.root.as_ref().filter(|r| !r.section_id.is_empty()) {
                return r.section_id.clone();
            }
        }
    }
    owner[owner.rfind('/').map_or(0, |i| i + 1)..].to_string()
}

// ---------------------------------------------------------------------------
// The fenced block of a rendition
// ---------------------------------------------------------------------------

/// Whether a stored embedded value is rendition text rather than YAML: it
/// holds a line opening a fence at column 0 (three backticks or `~~~`), which
/// no YAML text of a value holds. Such text comes from a Markdown section
/// whose content was not one fenced `yaml` block; it is kept as written.
pub fn is_embedded_rendition_text(text: &str) -> bool {
    text.split('\n')
        .any(|line| line.starts_with("```") || line.starts_with("~~~"))
}

/// The fenced block the Markdown rendition writes for the stored YAML text: a
/// `yaml` fence of backticks one longer than the longest run of backticks
/// starting any line of `text` (at least three). Rendition text is written as
/// it is.
pub fn embedded_yaml_fence(text: &str) -> String {
    if is_embedded_rendition_text(text) {
        return text.to_string();
    }
    let mut longest = 0;
    for line in text.split('\n') {
        let rest = line.trim_start_matches([' ', '\t', '\n', '\u{0b}', '\u{0c}', '\r']);
        let n = rest.bytes().take_while(|&b| b == b'`').count();
        longest = longest.max(n);
    }
    let fence = "`".repeat((longest + 1).max(3));
    format!("{}yaml\n{}\n{}", fence, text, fence)
}

/// The stored text of a Markdown section's body value for an embedded
/// member: the inner text of its one fenced `yaml` block, else `value` as
/// written.
pub fn embedded_text_of_rendition(value: &str) -> String {
    let lines: Vec<&str> = value.split('\n').collect();
    let block = find_embedded_yaml_block(&lines, 1);
    if block.problem.is_none() {
        return block.content;
    }
    value.to_string()
}

// ---------------------------------------------------------------------------
// Canonical writing
// ---------------------------------------------------------------------------

/// The view of `content`'s schema the canonical writing orders keys by;
/// `None` when the content names no schema or it is not found (keys then
/// keep their given order).
pub fn embedded_schema_view<'r>(
    content: Option<&SpecEmbeddedContent>,
    resolver: &'r SpecSchemaResolver,
) -> Option<SpecSchemaView<'r>> {
    let name = content?.schema.as_ref()?;
    let found = resolver.resolve(name)?;
    Some(SpecSchemaView::new(resolver, &found, name))
}

fn is_core_null(s: &str) -> bool {
    matches!(s, "~" | "null" | "Null" | "NULL")
}

fn is_core_bool(s: &str) -> bool {
    matches!(s, "true" | "True" | "TRUE" | "false" | "False" | "FALSE")
}

fn all_of(s: &str, f: impl Fn(u8) -> bool) -> bool {
    !s.is_empty() && s.bytes().all(f)
}

/// `^([-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$`.
fn is_core_int(s: &str) -> bool {
    let signed = s.strip_prefix(['-', '+']).unwrap_or(s);
    all_of(signed, |b| b.is_ascii_digit())
        || s.strip_prefix("0o")
            .is_some_and(|r| all_of(r, |b| (b'0'..=b'7').contains(&b)))
        || s.strip_prefix("0x")
            .is_some_and(|r| all_of(r, |b| b.is_ascii_hexdigit()))
}

/// `^([-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?|[-+]?\.(inf|Inf|INF)|\.(nan|NaN|NAN))$`.
fn is_core_float(s: &str) -> bool {
    if matches!(s, ".nan" | ".NaN" | ".NAN") {
        return true;
    }
    let signed = s.strip_prefix(['-', '+']).unwrap_or(s);
    if matches!(signed, ".inf" | ".Inf" | ".INF") {
        return true;
    }
    let b = signed.as_bytes();
    let mut i = 0;
    let digits = |i: &mut usize| {
        let start = *i;
        while *i < b.len() && b[*i].is_ascii_digit() {
            *i += 1;
        }
        *i - start
    };
    if i < b.len() && b[i] == b'.' {
        i += 1;
        if digits(&mut i) == 0 {
            return false;
        }
    } else {
        if digits(&mut i) == 0 {
            return false;
        }
        if i < b.len() && b[i] == b'.' {
            i += 1;
            digits(&mut i);
        }
    }
    if i < b.len() && (b[i] == b'e' || b[i] == b'E') {
        i += 1;
        if i < b.len() && (b[i] == b'-' || b[i] == b'+') {
            i += 1;
        }
        if digits(&mut i) == 0 {
            return false;
        }
    }
    i == b.len()
}

/// Whether `s` is written plain: [`is_plain_yaml_scalar`] allows it and the
/// YAML 1.2 core schema reads it as a string.
fn embedded_is_plain_string(s: &str) -> bool {
    is_plain_yaml_scalar(s)
        && !is_core_null(s)
        && !is_core_bool(s)
        && !is_core_int(s)
        && !is_core_float(s)
}

fn embedded_key_text(key: &str) -> String {
    if embedded_is_plain_string(key) {
        key.to_string()
    } else {
        embedded_double_quoted(key)
    }
}

fn indent_line(line: &str) -> String {
    if line.is_empty() {
        String::new()
    } else {
        format!("  {}", line)
    }
}

fn block_reads_back(lines: &[&str], value: &str) -> bool {
    let mut b = String::from("_v: |-\n");
    for line in lines {
        b.push_str(&indent_line(line));
        b.push('\n');
    }
    let parsed = parse_embedded_yaml(&b);
    parsed.ok() && matches!(parsed.value.get("_v"), Some(Json::Str(s)) if s == value)
}

/// A number as the review pass prints it.
fn number_text(value: &Json) -> String {
    match value {
        Json::Int(n) => n.to_string(),
        Json::Float(f) => format_yaml_float(*f),
        _ => String::new(),
    }
}

fn scalar_lines(value: &Json) -> Vec<String> {
    match value {
        Json::Null => vec!["null".to_string()],
        Json::Bool(b) => vec![b.to_string()],
        Json::Float(f) if !f.is_finite() => {
            panic!("{}: not a finite number", format_yaml_float(*f))
        }
        Json::Int(_) | Json::Float(_) => vec![number_text(value)],
        Json::Str(s) => {
            if embedded_is_plain_string(s) {
                return vec![s.clone()];
            }
            if is_embedded_block_string(s) {
                let lines: Vec<&str> = s.split('\n').collect();
                if block_reads_back(&lines, s) {
                    let mut out = vec!["|-".to_string()];
                    out.extend(lines.iter().map(|l| l.to_string()));
                    return out;
                }
            }
            vec![embedded_double_quoted(s)]
        }
        Json::Array(_) | Json::Object(_) => embedded_yaml_lines(value, None),
    }
}

pub(crate) fn embedded_non_empty_collection(v: &Json) -> bool {
    match v {
        Json::Array(a) => !a.is_empty(),
        Json::Object(o) => !o.is_empty(),
        _ => false,
    }
}

/// `value` (the data model) as canonical YAML text, without a final line
/// break (SOM §11.3 rule 7): the keys of a mapping in the order `schema`
/// declares its `properties` (a `$ref`'d schema's first), then the keys it
/// does not name in their given order; block style, two-space indent; an
/// empty list `[]`, an empty mapping `{}`; `null`, `true` / `false`, an
/// integer in decimal, a float as the review pass prints it; a string plain
/// when [`is_plain_yaml_scalar`] allows it and the YAML 1.2 core schema reads
/// it as a string, a string with line breaks as a `|-` block when
/// [`is_embedded_block_string`] allows it (verified by reading it back),
/// every other string double-quoted ([`embedded_double_quoted`]). A mapping
/// key is written the same way, never as a block. It panics for a number that
/// is not finite.
pub fn write_embedded_yaml(value: &Json, schema: Option<&SpecSchemaView>) -> String {
    let lines = embedded_yaml_lines(value, schema);
    if matches!(value, Json::Array(_) | Json::Object(_)) {
        return lines.join("\n");
    }
    let mut b = lines[0].clone();
    for line in &lines[1..] {
        b.push('\n');
        b.push_str(&indent_line(line));
    }
    b
}

/// The canonical lines of `value` as a mapping value or list item lays them
/// out: the first line follows `key: ` or `- `; every further line is
/// indented by two by the caller.
pub fn embedded_yaml_lines(value: &Json, schema: Option<&SpecSchemaView>) -> Vec<String> {
    match value {
        Json::Array(items) => {
            if items.is_empty() {
                return vec!["[]".to_string()];
            }
            let item_view = schema.and_then(|s| s.items());
            let mut out = Vec::new();
            for item in items {
                let lines = embedded_yaml_lines(item, item_view.as_ref());
                out.push(format!("- {}", lines[0]));
                out.extend(lines[1..].iter().map(|l| indent_line(l)));
            }
            out
        }
        Json::Object(pairs) => {
            if pairs.is_empty() {
                return vec!["{}".to_string()];
            }
            let order = schema.map(|s| s.property_order()).unwrap_or_default();
            let mut keys: Vec<&str> = Vec::new();
            for k in &order {
                if pairs.iter().any(|(pk, _)| pk == k) {
                    keys.push(k);
                }
            }
            for (k, _) in pairs {
                if !order.contains(k) {
                    keys.push(k);
                }
            }
            let mut out = Vec::new();
            for k in keys {
                let v = &pairs.iter().find(|(pk, _)| pk == k).expect("a key").1;
                let child = schema.and_then(|s| s.child(k));
                let lines = embedded_yaml_lines(v, child.as_ref());
                let rendered = embedded_key_text(k);
                if embedded_non_empty_collection(v) {
                    out.push(format!("{}:", rendered));
                    out.extend(lines.iter().map(|l| indent_line(l)));
                } else {
                    out.push(format!("{}: {}", rendered, lines[0]));
                    out.extend(lines[1..].iter().map(|l| indent_line(l)));
                }
            }
            out
        }
        _ => scalar_lines(value),
    }
}

/// Whether `c` is white space as Dart's and JavaScript's `trim` read it.
fn is_trim_space(c: char) -> bool {
    crate::spec_review_annotations::is_trim_space(c)
}

/// Whether the string `s` may be written as a `|-` block: it holds a line
/// break and does not end with one; no control character but line break and
/// tab; its first non-empty line does not start with a space; no line is made
/// of white space alone.
pub fn is_embedded_block_string(s: &str) -> bool {
    if !s.contains('\n') || s.ends_with('\n') {
        return false;
    }
    for c in s.chars() {
        let u = c as u32;
        if c == '\n' || c == '\t' {
            continue;
        }
        if u < 0x20 || (0x7f..=0x9f).contains(&u) || u == 0xfeff || u == 0x2028 || u == 0x2029 {
            return false;
        }
    }
    let lines: Vec<&str> = s.split('\n').collect();
    for line in &lines {
        if !line.is_empty() && line.chars().all(is_trim_space) {
            return false;
        }
    }
    for line in &lines {
        if !line.is_empty() {
            return !line.starts_with(' ');
        }
    }
    true
}

/// `s` as a double-quoted YAML scalar.
pub fn embedded_double_quoted(s: &str) -> String {
    let mut b = String::from("\"");
    for c in s.chars() {
        match c {
            '"' => b.push_str("\\\""),
            '\\' => b.push_str("\\\\"),
            '\n' => b.push_str("\\n"),
            '\t' => b.push_str("\\t"),
            '\r' => b.push_str("\\r"),
            '\u{08}' => b.push_str("\\b"),
            '\u{0c}' => b.push_str("\\f"),
            _ => {
                let u = c as u32;
                if u < 0x20
                    || (0x7f..=0x9f).contains(&u)
                    || u == 0xfeff
                    || u == 0x2028
                    || u == 0x2029
                {
                    b.push_str(&format!("\\u{:04x}", u));
                } else {
                    b.push(c);
                }
            }
        }
    }
    b.push('"');
    b
}

/// An item key value as the address and the messages write it, as Dart's
/// string interpolation prints it.
pub fn embedded_key_string(v: &Json) -> String {
    match v {
        Json::Null => "null".to_string(),
        Json::Str(s) => s.clone(),
        Json::Bool(b) => b.to_string(),
        Json::Int(_) | Json::Float(_) => number_text(v),
        Json::Array(items) => format!(
            "[{}]",
            items
                .iter()
                .map(embedded_key_string)
                .collect::<Vec<_>>()
                .join(", ")
        ),
        Json::Object(pairs) => format!(
            "{{{}}}",
            pairs
                .iter()
                .map(|(k, x)| format!("{}: {}", k, embedded_key_string(x)))
                .collect::<Vec<_>>()
                .join(", ")
        ),
    }
}

// ---------------------------------------------------------------------------
// The API on SpecDocument
// ---------------------------------------------------------------------------

fn parse_findings(p: &SpecEmbeddedParse) -> Vec<SpecEmbeddedFinding> {
    p.errors
        .iter()
        .map(|(m, l)| finding(DOCSPECS_RULE_EMBEDDED_PARSE, m.clone(), *l))
        .collect()
}

pub(crate) fn embedded_parse_exception(path: &str, p: &SpecEmbeddedParse) -> SpecEmbeddedException {
    SpecEmbeddedException {
        code: DOCSPECS_RULE_EMBEDDED_PARSE.to_string(),
        path: path.to_string(),
        message: p.errors[0].0.clone(),
        findings: parse_findings(p),
    }
}

/// The parsed value at `path` (lists, maps, strings, numbers, booleans,
/// null), or `None` when the path holds none. An `embeddedParse`
/// [`SpecEmbeddedException`], or `embeddedMissing` for rendition text, when
/// the stored text does not read.
pub fn spec_embedded(
    doc: &SpecDocument,
    path: &str,
) -> Result<Option<Json>, SpecEmbeddedException> {
    let text = doc.content_or(path);
    if text.is_empty() {
        return Ok(None);
    }
    if is_embedded_rendition_text(&text) {
        return Err(SpecEmbeddedException::new(
            DOCSPECS_RULE_EMBEDDED_MISSING,
            path,
            "the stored text is not YAML but a section body that is not one fenced yaml block",
        ));
    }
    let parsed = parse_embedded_yaml(&text);
    if !parsed.ok() {
        return Err(embedded_parse_exception(path, &parsed));
    }
    Ok(Some(parsed.value))
}

/// The findings that refuse a write: every one but
/// `embeddedSchemaUnsupported`.
pub fn embedded_refusing(findings: Vec<SpecEmbeddedFinding>) -> Vec<SpecEmbeddedFinding> {
    findings
        .into_iter()
        .filter(|f| f.code != DOCSPECS_RULE_EMBEDDED_SCHEMA_UNSUPPORTED)
        .collect()
}

fn refusal(path: &str, refusing: Vec<SpecEmbeddedFinding>) -> SpecEmbeddedException {
    SpecEmbeddedException {
        code: refusing[0].code.to_string(),
        path: path.to_string(),
        message: refusing[0].message.clone(),
        findings: refusing,
    }
}

/// Writes `value` at the embedded member `path` of a document of `model` as
/// canonical YAML (keys in its schema's order). Every runtime writer of an
/// embedded value goes through here. Refused with a
/// [`SpecEmbeddedException`], nothing written: `embeddedParse` when the text
/// stored there does not read; `embeddedSchema`, `embeddedDuplicateKey` or
/// `embeddedSchemaNotFound` when `value` does not pass
/// [`check_embedded_value`] (an unsupported keyword alone does not refuse
/// it); `notEmbedded` when `path` is no embedded member. `schemas` finds the
/// schema (`None`: the bundled copies).
pub fn spec_set_embedded(
    doc: &mut SpecDocument,
    path: &str,
    value: &Json,
    model: &SpecModel,
    schemas: Option<&SpecSchemaResolver>,
) -> Result<(), SpecEmbeddedException> {
    let def = match spec_embedded_content_at(model, path) {
        Some(d) => d,
        None => {
            return Err(SpecEmbeddedException::new(
                "notEmbedded",
                path,
                format!("{}: is no embedded member", path),
            ))
        }
    };
    let existing = doc.content_or(path);
    if !existing.is_empty() {
        let rendition = is_embedded_rendition_text(&existing);
        let parsed = if rendition {
            None
        } else {
            Some(parse_embedded_yaml(&existing))
        };
        if rendition || !parsed.as_ref().is_some_and(|p| p.ok()) {
            let mut e = SpecEmbeddedException::new(
                DOCSPECS_RULE_EMBEDDED_PARSE,
                path,
                "the stored block does not parse; it is not overwritten",
            );
            if let Some(p) = &parsed {
                e.findings = parse_findings(p);
            }
            return Err(e);
        }
    }
    let default_resolver;
    let schemas = match schemas {
        Some(s) => s,
        None => {
            default_resolver = SpecSchemaResolver::default();
            &default_resolver
        }
    };
    let section_id = spec_embedded_section_id(model, doc, path);
    let refusing = embedded_refusing(check_embedded_value(
        value,
        &def,
        schemas,
        &section_id,
        &|_: &str| None,
    ));
    if !refusing.is_empty() {
        return Err(refusal(path, refusing));
    }
    let view = embedded_schema_view(Some(&def), schemas);
    doc.set_content_raw(path, &write_embedded_yaml(value, view.as_ref()));
    Ok(())
}

/// The entry of the list at the embedded member `path` whose item key value
/// is `key` (the `DEPCH#DEP-3` address); `None` when none has it. An error
/// when the member has no item key or the stored text does not read.
pub fn spec_embedded_entry(
    doc: &SpecDocument,
    path: &str,
    key: &str,
    model: &SpecModel,
) -> Result<Option<Json>, SpecEmbeddedException> {
    let item_key = match spec_embedded_content_at(model, path).and_then(|d| d.item_key) {
        Some(k) => k,
        None => {
            return Err(SpecEmbeddedException::new(
                "notEmbedded",
                path,
                format!("{}: is no embedded list with a key", path),
            ))
        }
    };
    let value = spec_embedded(doc, path)?;
    if let Some(Json::Array(list)) = value {
        for entry in list {
            if let Json::Object(_) = entry {
                if let Some(v) = entry.get(&item_key) {
                    if embedded_key_string(v) == key {
                        return Ok(Some(entry));
                    }
                }
            }
        }
    }
    Ok(None)
}

impl SpecDocument {
    /// The parsed embedded value at `path` ([`spec_embedded`]).
    pub fn embedded(&self, path: &str) -> Result<Option<Json>, SpecEmbeddedException> {
        spec_embedded(self, path)
    }

    /// Writes `value` at the embedded member `path` of a document of `model`
    /// as canonical YAML, checked against its schema (`schemas` `None`: the
    /// bundled copies) — [`spec_set_embedded`].
    pub fn set_embedded(
        &mut self,
        path: &str,
        value: &Json,
        model: &SpecModel,
        schemas: Option<&SpecSchemaResolver>,
    ) -> Result<(), SpecEmbeddedException> {
        spec_set_embedded(self, path, value, model, schemas)
    }

    /// The entry of the embedded list at `path` whose item key value is
    /// `key`; `None` when none has it ([`spec_embedded_entry`]).
    pub fn embedded_entry(
        &self,
        path: &str,
        key: &str,
        model: &SpecModel,
    ) -> Result<Option<Json>, SpecEmbeddedException> {
        spec_embedded_entry(self, path, key, model)
    }
}

// ---------------------------------------------------------------------------
// Every writer through the canonical writing
// ---------------------------------------------------------------------------

/// Whether `a` and `b` hold the same review marks, markup for markup.
pub fn embedded_same_marks(a: &str, b: &str) -> bool {
    if !a.contains('{') && !b.contains('{') {
        return true;
    }
    let ma = review_marks(a);
    let mb = review_marks(b);
    ma.len() == mb.len() && ma.iter().zip(mb.iter()).all(|(x, y)| x.markup == y.markup)
}

/// The canonical text of `text` at `path` of a document of `model`, for the
/// writers that carry a value over as it is (a rename of an id, a merge of
/// review copies, a strip of the notation): the canonical writing when `path`
/// is an embedded member, `text` reads as YAML and every review mark in it
/// stays as written; `None` otherwise. `schemas` `None`: the bundled copies.
pub fn embedded_canonical_text(
    model: &SpecModel,
    path: &str,
    text: &str,
    schemas: Option<&SpecSchemaResolver>,
) -> Option<String> {
    let def = spec_embedded_content_at(model, path)?;
    if text.is_empty() || is_embedded_rendition_text(text) {
        return None;
    }
    let parsed = parse_embedded_yaml(text);
    if !parsed.ok() {
        return None;
    }
    let default_resolver;
    let schemas = match schemas {
        Some(s) => s,
        None => {
            default_resolver = SpecSchemaResolver::default();
            &default_resolver
        }
    };
    let view = embedded_schema_view(Some(&def), schemas);
    let out = write_embedded_yaml(&parsed.value, view.as_ref());
    if !embedded_same_marks(text, &out) {
        return None;
    }
    Some(out)
}

// ---------------------------------------------------------------------------
// The binding
// ---------------------------------------------------------------------------

/// The embedded members of a document's model, bound to the document
/// ([`SpecDocument::set_embedded_binding`]) so that every write of one goes
/// through the canonical writing (SOM §11.3 rule 7). With a binding,
/// [`SpecDocument::set_content`] reads a non-empty value written at an
/// embedded member as YAML, checks it against the member's schema and stores
/// it canonically ([`canonical`](Self::canonical)); a value that does not
/// read or does not pass is refused with a [`SpecEmbeddedException`] and
/// nothing is written. [`SpecDocument::from_yaml`] binds a document whose
/// tree has an embedded member ([`SpecEmbeddedBinding::of_tree`]).
pub struct SpecEmbeddedBinding {
    model: Option<SpecModel>,
    tree: Option<SomMetaTree>,
    schemas: SpecSchemaResolver,
    defs: RefCell<HashMap<String, Option<SpecEmbeddedContent>>>,
}

impl std::fmt::Debug for SpecEmbeddedBinding {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("SpecEmbeddedBinding")
            .field("model", &self.model.is_some())
            .field("tree", &self.tree.is_some())
            .finish()
    }
}

impl SpecEmbeddedBinding {
    /// Binds `model`'s embedded members; `schemas` `None`: the bundled
    /// copies.
    pub fn new(model: &SpecModel, schemas: Option<&SpecSchemaResolver>) -> SpecEmbeddedBinding {
        SpecEmbeddedBinding {
            model: Some(model.clone()),
            tree: None,
            schemas: schemas.cloned().unwrap_or_default(),
            defs: RefCell::new(HashMap::new()),
        }
    }

    /// Binds the embedded members of the root `tree` describes.
    pub fn of_tree(
        tree: &SomMetaTree,
        schemas: Option<&SpecSchemaResolver>,
    ) -> SpecEmbeddedBinding {
        SpecEmbeddedBinding {
            model: None,
            tree: Some(tree.clone()),
            schemas: schemas.cloned().unwrap_or_default(),
            defs: RefCell::new(HashMap::new()),
        }
    }

    /// The model whose members are bound; `None` for a binding of a tree.
    pub fn model(&self) -> Option<&SpecModel> {
        self.model.as_ref()
    }

    /// The tree whose members are bound; `None` for a binding of a model.
    pub fn tree(&self) -> Option<&SomMetaTree> {
        self.tree.as_ref()
    }

    /// Finds the members' JSON Schemas.
    pub fn schemas(&self) -> &SpecSchemaResolver {
        &self.schemas
    }

    /// The definition of the embedded member at `path`; `None` for any other
    /// path.
    pub fn content_at(&self, path: &str) -> Option<SpecEmbeddedContent> {
        if let Some(def) = self.defs.borrow().get(path) {
            return def.clone();
        }
        let def = match (&self.model, &self.tree) {
            (Some(model), _) => spec_embedded_content_at(model, path),
            (None, Some(tree)) => tree
                .by_path(path)
                .filter(|n| n.kind == SOM_META_KIND_CONTENT)
                .and_then(|n| spec_embedded_content_of_meta(n.content_type.as_ref())),
            _ => None,
        };
        self.defs.borrow_mut().insert(path.to_string(), def.clone());
        def
    }

    /// The section id the entries of the member at `path` are addressed
    /// under.
    pub fn section_id_at(&self, doc: &SpecDocument, path: &str) -> String {
        if let Some(model) = &self.model {
            return spec_embedded_section_id(model, doc, path);
        }
        let slash = match path.rfind('/') {
            Some(s) if s > 0 => s,
            _ => return path.to_string(),
        };
        let owner = &path[..slash];
        if let Some(stored) = doc.item_section_id(owner) {
            return stored.clone();
        }
        if let Some(node) = self.tree.as_ref().and_then(|t| t.by_path(owner)) {
            if !node.section_id.is_empty() {
                return node.section_id.clone();
            }
            if !node.class_section_id.is_empty() {
                return node.class_section_id.clone();
            }
        }
        owner[owner.rfind('/').map_or(0, |i| i + 1)..].to_string()
    }

    /// The canonical text of `text` written at the embedded member `path` of
    /// `doc`, checked as [`spec_set_embedded`] checks a value; `text` itself
    /// when `path` is no embedded member. A [`SpecEmbeddedException`]
    /// `embeddedParse` when `text` is not YAML or a review mark in it stands
    /// outside a text value; `embeddedSchema`, `embeddedDuplicateKey` or
    /// `embeddedSchemaNotFound` when the value does not pass.
    pub fn canonical(
        &self,
        doc: &SpecDocument,
        path: &str,
        text: &str,
    ) -> Result<String, SpecEmbeddedException> {
        let def = match self.content_at(path) {
            Some(d) => d,
            None => return Ok(text.to_string()),
        };
        if is_embedded_rendition_text(text) {
            return Err(SpecEmbeddedException::new(
                DOCSPECS_RULE_EMBEDDED_PARSE,
                path,
                "the value is a section body, not YAML",
            ));
        }
        let parsed = parse_embedded_yaml(text);
        if !parsed.ok() {
            return Err(embedded_parse_exception(path, &parsed));
        }
        let section_id = self.section_id_at(doc, path);
        let refusing = embedded_refusing(check_embedded_value(
            &parsed.value,
            &def,
            &self.schemas,
            &section_id,
            &|pointer: &str| parsed.line_of(pointer),
        ));
        if !refusing.is_empty() {
            return Err(refusal(path, refusing));
        }
        let view = embedded_schema_view(Some(&def), &self.schemas);
        let out = write_embedded_yaml(&parsed.value, view.as_ref());
        if !embedded_same_marks(text, &out) {
            return Err(SpecEmbeddedException::new(
                DOCSPECS_RULE_EMBEDDED_PARSE,
                path,
                "a review mark stands outside a text value of the YAML; the value cannot be \
                 written canonically",
            ));
        }
        Ok(out)
    }
}

/// Whether `tree` holds an embedded member anywhere.
pub fn spec_tree_has_embedded(tree: &SomMetaTree) -> bool {
    fn has(n: &SomMetaNode, seen: &mut Vec<*const SomMetaNode>) -> bool {
        let ptr = n as *const SomMetaNode;
        if seen.contains(&ptr) {
            return false;
        }
        seen.push(ptr);
        if n.content_type.as_ref().is_some_and(|c| c.is_embedded()) {
            return true;
        }
        for c in &n.children {
            if !c.recursive && has(c, seen) {
                return true;
            }
        }
        n.element_node.as_ref().is_some_and(|e| has(e, seen))
    }
    has(&tree.root, &mut Vec::new())
}

/// The data-model value of a node of the full YAML reader; an error for a map
/// key that is not a string.
pub(crate) fn embedded_value_of_yaml_node(node: &YNode) -> Result<Json, String> {
    match &node.kind {
        YKind::Map(entries) => {
            let mut out: Vec<(String, Json)> = Vec::new();
            for (k, v) in entries {
                let key = match &k.kind {
                    YKind::Scalar {
                        value: Json::Str(s),
                        ..
                    } => s.clone(),
                    _ => return Err("a map key is not a string".to_string()),
                };
                let value = embedded_value_of_yaml_node(v)?;
                match out.iter_mut().find(|(e, _)| *e == key) {
                    Some(slot) => slot.1 = value,
                    None => out.push((key, value)),
                }
            }
            Ok(Json::Object(out))
        }
        YKind::Seq(items) => Ok(Json::Array(
            items
                .iter()
                .map(embedded_value_of_yaml_node)
                .collect::<Result<Vec<_>, _>>()?,
        )),
        YKind::Scalar { value, .. } => Ok(value.clone()),
    }
}
