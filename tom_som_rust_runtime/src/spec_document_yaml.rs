//! `spec_document_yaml` — generic YAML codec for the native `*.tomspecs.yaml`
//! document format — **hierarchical format v2** (SOM §12); a faithful port of
//! the Go `spec_document_yaml.go` (itself a port of
//! `tom_som_dart_runtime/lib/src/spec_document_yaml.dart`).
//!
//! One nested YAML tree whose indentation mirrors the document structure: every
//! model node becomes a mapping key (`<section-id> <member-name>`, SOM §12.2),
//! sections nest their children, list items appear under their container keyed
//! by their stored section id (or an anonymous positional `<member>-<n>` key), a
//! node's own body text uses the literal key `content`, a node's own stored
//! headline (YRD3) uses the literal key `headline`, and form fields use their
//! bare field names. A `@Form` node's mapping carries its own preamble text —
//! the free text before the first field (SOM §11.4 rule 7) — under the same
//! literal `content` key, so a form section stores its body exactly as every
//! other section does. A scalar-valued node (content/scalar/enum leaf or scalar
//! list item) that carries a stored headline is emitted as a
//! `{headline: …, content: …}` mapping. The former flat two-level path-map format
//! (`document: {content: {"A/b": …}}`) is **retired**; readers reject
//! `version: 1` files with a clear error (no compatibility path).
//!
//! Text values are written as literal block scalars (`|2-`), with the SOM §12.4
//! escaping rules: the emitter is **self-verifying** (it re-parses each scalar
//! it produces via the hand-rolled [`crate::yaml`] reader — the runtime ships
//! no external YAML library — and falls back to a double-quoted JSON-escaped
//! flow scalar when the parse differs). Text is written as stored: runs of
//! empty lines are kept, so a value round-trips exactly. Non-text values
//! (`int`/`double`/`bool`, enum member names) are plain scalars when
//! [`is_plain_yaml_scalar`] allows it — an explicit rule, no re-parse (SOM
//! §12.5). The JSON quoting is byte-for-byte identical to JavaScript's `JSON.stringify` (see
//! [`js_json_string`]) so output is stable across every language port.
//!
//! Both [`encode_yaml`] and [`decode_yaml`] walk the [`SomMetaTree`] of the
//! document root: the file carries **no paths** — the runtime reconstructs
//! them by matching keys against the metadata tree, and a key that matches
//! nothing at its position is a structured load error
//! ([`SpecYamlFormatException`]; no silent skips). Symmetrically,
//! [`encode_yaml`] errors when the document holds values the tree cannot place
//! (nothing is silently dropped).
//!
//! The optional `review:` pass is carried by the runtime uninterpreted, read and written back ([`decode_yaml`]
//! returns it as a raw mapping for the editor to interpret).
//!
//! Divergences shared with the hand-rolled parser (documented in the JS/TS
//! ports too): a bare `key:` parses as an empty mapping (which counts as an
//! empty scalar at scalar positions), and the parser never yields booleans, so
//! plain-scalar self-verification needs no bool canonicalisation.

use std::collections::{BTreeMap, BTreeSet, HashSet};
use std::fmt;

use crate::json::Json;
use crate::spec_document::SpecDocument;
use crate::spec_embedded::{parse_embedded_yaml, SpecEmbeddedContent};
use crate::spec_embedded_api::{
    embedded_non_empty_collection, embedded_schema_view, embedded_value_of_yaml_node,
    embedded_yaml_lines, is_embedded_rendition_text, spec_embedded_content_of_meta,
    spec_tree_has_embedded, write_embedded_yaml,
};
use crate::spec_embedded_yaml::{read_yaml, YKind, YNode};
use crate::spec_json_schema::SpecSchemaResolver;
use crate::spec_meta::{
    SomFormMeta, SomMetaNode, SomMetaTree, SOM_META_KIND_COMPLEX, SOM_META_KIND_CONTENT,
    SOM_META_KIND_ENUM_VALUE, SOM_META_KIND_FORM, SOM_META_KIND_LIST, SOM_META_KIND_SCALAR,
    SOM_META_KIND_SECTION,
};
use crate::spec_model::SpecModel;
use crate::spec_paths::spec_path_join;
use crate::spec_reflection::{
    SpecReflection, SPEC_NODE_KIND_LIST_ITEM_COMPLEX, SPEC_NODE_KIND_LIST_ITEM_SCALAR,
};
use crate::spec_section_id::SpecSectionIdError;
use crate::yaml::{yaml_parse, yaml_parse_typed, YamlMap, YamlSyntaxError, YamlValue};

/// The on-disk format version (independent of the model-version stamp).
/// Version 2 is the hierarchical tree format; version-1 flat files are rejected
/// on read.
pub const FORMAT_VERSION: i64 = 2;

/// A structural error in a `*.tomspecs.yaml` file: wrong/unsupported format
/// version, a key that does not match the metadata tree at its position, a
/// malformed value shape, or (on encode) document values the tree cannot place.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecYamlFormatException {
    /// Says what went wrong, naming the offending path/key where applicable.
    pub message: String,
}

impl fmt::Display for SpecYamlFormatException {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "SpecYamlFormatException: {}", self.message)
    }
}

impl std::error::Error for SpecYamlFormatException {}

/// The error surface of the YAML codec: a structural format error, or a
/// section-id collision propagated from the document's list-item write path
/// (the Rust analogue of the Go functions returning either error type through
/// the `error` interface).
#[derive(Debug, Clone, PartialEq)]
pub enum SpecYamlError {
    /// A structural `*.tomspecs.yaml` error.
    Format(SpecYamlFormatException),
    /// A section-id error raised while materialising a decoded list item.
    SectionId(SpecSectionIdError),
    /// A line the YAML reader cannot read (the text is refused, never read
    /// as a shorter document).
    Syntax(YamlSyntaxError),
}

impl fmt::Display for SpecYamlError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            SpecYamlError::Format(e) => write!(f, "{}", e),
            SpecYamlError::SectionId(e) => write!(f, "{}", e),
            SpecYamlError::Syntax(e) => write!(f, "{}", e),
        }
    }
}

impl std::error::Error for SpecYamlError {}

fn yaml_format_err(message: String) -> SpecYamlError {
    SpecYamlError::Format(SpecYamlFormatException { message })
}

/// The decoded passes of a `*.tomspecs.yaml` file: the `document:` pass as a
/// populated [`SpecDocument`], the `review:` pass as a raw mapping (the runtime carries it
/// uninterpreted and writes it back), and the optional authoring model-version stamp.
#[derive(Debug, Clone, Default)]
pub struct SpecYamlContents {
    /// The `document:` pass, loaded into a live document (its
    /// [`SpecDocument::model_version`] is already set from the file stamp).
    pub document: SpecDocument,
    /// The `review:` pass exactly as parsed: `None` when the file has no
    /// `review:` key, `Some` map — empty for an explicit `review: {}` or a bare
    /// `review:` — when it has one. Passing it straight back to
    /// [`encode_yaml_with_review`] (`contents.review.as_ref()`) writes no pass
    /// for `None` and `review: {}` for an empty map, so a decode followed by an
    /// encode reproduces the file either way (SOM §12.1). The runtime does not
    /// interpret it; the editor maps it onto its own review entries.
    pub review: Option<YamlMap>,
    /// The authoring object-model version (major.minor) this document was last
    /// written against, or `""` for an unstamped/hand-written file. Distinct
    /// from [`FORMAT_VERSION`] (the on-disk format version).
    pub model_version: String,
}

// --- Shared scalar machinery (public for the review-pass writer) ---------

/// Returns the mapping key a metadata node writes (SOM §12.2): its effective
/// section id, one space, then the exact member name (class name on the
/// document root); just the name when the node carries no id.
///
/// A section/complex node's key carries the *full* section id — the field-level
/// `@SectionId` if present, else the target class's own `@SectionId`
/// (`class_section_id`, the SOM §12.2 class fallback) — mirroring the markdown
/// codec's heading rule. Content/scalar/enum/form and list-item keys keep only
/// their field-level id; the path segment is never affected (see
/// [`SomMetaNode::segment`]).
pub fn node_key(node: &SomMetaNode) -> String {
    let name = if node.member_name.is_empty() {
        &node.class_name
    } else {
        &node.member_name
    };
    let id = if node.section_id.is_empty()
        && matches!(
            node.kind.as_str(),
            SOM_META_KIND_SECTION | SOM_META_KIND_COMPLEX
        ) {
        &node.class_section_id
    } else {
        &node.section_id
    };
    if id.is_empty() {
        return name.clone();
    }
    format!("{} {}", id, name)
}

/// Renders `s` exactly as JavaScript's `JSON.stringify` would: wrapped in
/// double quotes, with the short escapes for `" \ \b \f \n \r \t`, control
/// characters below `0x20` as lowercase `\u00xx`, and every other char
/// (including all non-ASCII and the HTML-sensitive `< > & /`) emitted verbatim.
pub fn js_json_string(s: &str) -> String {
    crate::json::encode_str(s)
}

/// Returns a safely-quoted mapping key. JSON strings are valid YAML flow
/// scalars, so this both quotes and escapes any path/field name unambiguously.
pub fn yaml_key(key: &str) -> String {
    js_json_string(key)
}

/// Reports whether `key` matches the plain-key pattern
/// `^[A-Za-z0-9_][A-Za-z0-9_. -]*[A-Za-z0-9_.\-]$|^[A-Za-z0-9_]$` (the
/// dependency-free stand-in for the other ports' regex).
fn is_plain_key(key: &str) -> bool {
    let b = key.as_bytes();
    let word = |c: u8| c.is_ascii_alphanumeric() || c == b'_';
    match b.len() {
        0 => false,
        1 => word(b[0]),
        n => {
            let last = b[n - 1];
            word(b[0])
                && (word(last) || last == b'.' || last == b'-')
                && b[1..n - 1]
                    .iter()
                    .all(|&c| word(c) || c == b'.' || c == b' ' || c == b'-')
        }
    }
}

/// Returns `key` as a plain key when it is YAML-safe by construction (section
/// ids, member names, `<id> <name>` pairs), else a JSON-quoted one.
pub fn plain_key(key: &str) -> String {
    if is_plain_key(key) {
        return key.to_string();
    }
    yaml_key(key)
}

/// Collapses runs of two or more consecutive empty lines to a single empty
/// line. A helper for callers that want that normalisation; the codec itself
/// writes text as stored (SOM §12.4), so a value round-trips exactly.
pub fn dedup_empty_lines(value: &str) -> String {
    let mut out = String::with_capacity(value.len());
    let mut rest = value;
    while let Some(pos) = rest.find('\n') {
        out.push_str(&rest[..pos]);
        let after = &rest[pos..];
        let run = after.bytes().take_while(|&b| b == b'\n').count();
        if run >= 3 {
            out.push_str("\n\n");
        } else {
            out.push_str(&after[..run]);
        }
        rest = &after[run..];
    }
    out.push_str(rest);
    out
}

/// The Dart-toString-compatible string of a parsed YAML scalar (the
/// hand-rolled parser yields string or int only, so no bool canonicalisation
/// is needed).
fn parsed_scalar_str(v: &YamlValue) -> String {
    match v {
        YamlValue::Str(s) => s.clone(),
        YamlValue::Int(n) => n.to_string(),
        _ => String::new(),
    }
}

fn trailing_newlines(value: &str) -> usize {
    value.bytes().rev().take_while(|&b| b == b'\n').count()
}

/// Builds a literal block scalar (`|2<chomp>`) with body at relative indent 2,
/// or `None` when chomping can't reproduce the value's trailing newlines (two
/// or more) — those fall back to JSON quoting.
fn literal_block(value: &str) -> Option<String> {
    let trailing = trailing_newlines(value);
    let (chomp, core): (&str, &str) = match trailing {
        0 => ("-", value),
        1 => ("", &value[..value.len() - 1]),
        _ => return None,
    };
    let mut parts = String::new();
    parts.push_str("|2");
    parts.push_str(chomp);
    for line in core.split('\n') {
        parts.push('\n');
        if !line.is_empty() {
            parts.push_str("  ");
            parts.push_str(line);
        }
    }
    Some(parts)
}

/// Reports whether re-parsing `_v: <block>` yields exactly `value` (the
/// emitter's correctness guard).
fn round_trips(block: &str, value: &str) -> bool {
    let parsed = yaml_parse(&format!("_v: {}\n", block));
    matches!(parsed.as_ref().ok().and_then(|p| p.get("_v")), Some(YamlValue::Str(s)) if s == value)
}

/// Returns the scalar representation of `value`: a literal block at relative
/// indent 2 when that round-trips, else a JSON-quoted scalar.
fn scalar_repr(value: &str) -> String {
    if let Some(block) = literal_block(value) {
        if round_trips(&block, value) {
            return block;
        }
    }
    js_json_string(value)
}

/// Reports whether `value` is a YAML 1.1 boolean word that YAML 1.2 treats as
/// a plain string (`^(y|Y|yes|Yes|YES|n|N|no|No|NO|on|On|ON|off|Off|OFF)$`).
fn is_yaml11_bool(value: &str) -> bool {
    matches!(
        value,
        "y" | "Y"
            | "yes"
            | "Yes"
            | "YES"
            | "n"
            | "N"
            | "no"
            | "No"
            | "NO"
            | "on"
            | "On"
            | "ON"
            | "off"
            | "Off"
            | "OFF"
    )
}

/// Reports whether `value` is a YAML 1.1 sexagesimal literal — an int
/// (`^[-+]?[1-9][0-9_]*(:[0-5]?[0-9])+$`) when `float` is false, or a float
/// (`^[-+]?[0-9][0-9_]*(:[0-5]?[0-9])+\.[0-9_]*$`) when true. A dependency-free
/// stand-in for the other ports' regexes (Rust runtime has no `regex` crate).
fn is_yaml11_sexagesimal(value: &str, float: bool) -> bool {
    let b = value.as_bytes();
    let n = b.len();
    let mut i = 0usize;
    if n == 0 {
        return false;
    }
    if b[i] == b'+' || b[i] == b'-' {
        i += 1;
    }
    if i >= n {
        return false;
    }
    // First digit: [1-9] for int, [0-9] for float.
    if float {
        if !b[i].is_ascii_digit() {
            return false;
        }
    } else if !(b[i] >= b'1' && b[i] <= b'9') {
        return false;
    }
    i += 1;
    // [0-9_]*
    while i < n && (b[i].is_ascii_digit() || b[i] == b'_') {
        i += 1;
    }
    // (:[0-5]?[0-9])+  — greedy two-digit consumption is equivalent to the
    // regex here (any trailing digit that is not `:`/end/`.` fails either way).
    let mut groups = 0usize;
    while i < n && b[i] == b':' {
        i += 1;
        if i >= n || !b[i].is_ascii_digit() {
            return false;
        }
        if b[i] >= b'0' && b[i] <= b'5' && i + 1 < n && b[i + 1].is_ascii_digit() {
            i += 2;
        } else {
            i += 1;
        }
        groups += 1;
    }
    if groups == 0 {
        return false;
    }
    if float {
        if i >= n || b[i] != b'.' {
            return false;
        }
        i += 1;
        while i < n && (b[i].is_ascii_digit() || b[i] == b'_') {
            i += 1;
        }
    }
    i == n
}

/// Returns a plain one-line scalar for a non-text value (int/double/bool/enum
/// member name, scalar list item; SOM §12.5) when [`is_plain_yaml_scalar`]
/// allows it; `None` otherwise. Reference rule for SOM §12.5, mirrored by
/// every port: the decision is the rule itself, never a re-parse with a port's
/// own reader, so every runtime writes the same bytes and every plain scalar it
/// writes is one a strict YAML 1.2 parser reads back as exactly `value`.
fn plain_scalar(value: &str) -> Option<String> {
    if is_plain_yaml_scalar(value) {
        Some(value.to_string())
    } else {
        None
    }
}

/// The indicators a plain scalar may not start with (`-` is handled apart).
const PLAIN_INDICATORS: &[u8] = b"?:,[]{}#&*!|>'\"%@`";

/// Whether `value` may be written as a plain one-line YAML scalar (SOM §12.5):
/// a strict YAML 1.2 parser reads `_v: <value>` (and `- <value>`) back as
/// exactly `value`, and a YAML 1.1 parser does too. The rule, every part
/// needed by some reader:
///
/// - not empty, no line break, no control character (below U+0020, U+007F to
///   U+009F, U+FEFF, U+2028, U+2029), no space or tab at either end;
/// - not starting with an indicator — `?` `:` `,` `[` `]` `{` `}` `#` `&` `*`
///   `!` `|` `>` `'` `"` `%` `@` and the backtick — nor with `-` followed by
///   a space or alone, nor with `---` or `...`;
/// - no `: `, no ` #`, not ending with `:`;
/// - not a YAML 1.1-only boolean word or sexagesimal number;
/// - a value the YAML 1.2 core schema reads as null, a bool or a number only
///   in a form every runtime prints back the same: `true`, `false`, a decimal
///   integer of up to 15 digits (not `-0`), or a decimal fraction with up to
///   15 significant digits, no trailing zero (but `x.0`), no exponent and not
///   below 0.000001 (`-0.0` excluded).
///
/// A port of the Dart reference `isPlainYamlScalar` (the Rust runtime has no
/// `regex` crate, so its regular expressions are written out as matchers).
pub fn is_plain_yaml_scalar(value: &str) -> bool {
    if value.is_empty() {
        return false;
    }
    for c in value.chars() {
        let c = c as u32;
        if c < 0x20 || (0x7f..=0x9f).contains(&c) || c == 0xfeff || c == 0x2028 || c == 0x2029 {
            return false;
        }
    }
    let b = value.as_bytes();
    let first = b[0];
    let last = b[b.len() - 1];
    if first == b' ' || last == b' ' {
        return false;
    }
    if value.starts_with("---") || value.starts_with("...") {
        return false;
    }
    if first == b'-' {
        if b.len() == 1 || b[1] == b' ' {
            return false;
        }
    } else if PLAIN_INDICATORS.contains(&first) {
        return false;
    }
    if value.contains(": ") || value.contains(" #") || last == b':' {
        return false;
    }
    if is_yaml11_bool(value)
        || is_yaml11_sexagesimal(value, false)
        || is_yaml11_sexagesimal(value, true)
    {
        return false;
    }
    if is_core_null(value) || is_core_bool(value) || is_core_int(value) || is_core_float(value) {
        return is_canonical_core_scalar(value);
    }
    true
}

/// `^(~|null|Null|NULL)$`
fn is_core_null(value: &str) -> bool {
    matches!(value, "~" | "null" | "Null" | "NULL")
}

/// `^(true|True|TRUE|false|False|FALSE)$`
fn is_core_bool(value: &str) -> bool {
    matches!(
        value,
        "true" | "True" | "TRUE" | "false" | "False" | "FALSE"
    )
}

/// Whether `s` is non-empty and every byte satisfies `pred`.
fn all_of(s: &[u8], pred: impl Fn(u8) -> bool) -> bool {
    !s.is_empty() && s.iter().all(|&c| pred(c))
}

/// Strips one leading `-` or `+`.
fn strip_sign(s: &[u8]) -> &[u8] {
    match s.first() {
        Some(b'-') | Some(b'+') => &s[1..],
        _ => s,
    }
}

/// `^([-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$`
fn is_core_int(value: &str) -> bool {
    let b = value.as_bytes();
    if let Some(rest) = b.strip_prefix(b"0o") {
        if all_of(rest, |c| (b'0'..=b'7').contains(&c)) {
            return true;
        }
    }
    if let Some(rest) = b.strip_prefix(b"0x") {
        if all_of(rest, |c| c.is_ascii_hexdigit()) {
            return true;
        }
    }
    all_of(strip_sign(b), |c| c.is_ascii_digit())
}

/// `^([-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?|[-+]?\.(inf|Inf|INF)|\.(nan|NaN|NAN))$`
fn is_core_float(value: &str) -> bool {
    if matches!(value, ".nan" | ".NaN" | ".NAN") {
        return true;
    }
    let b = strip_sign(value.as_bytes());
    if matches!(b, b".inf" | b".Inf" | b".INF") {
        return true;
    }
    // Mantissa: `\.[0-9]+` or `[0-9]+(\.[0-9]*)?`.
    let n = b.len();
    let mut i = 0usize;
    while i < n && b[i].is_ascii_digit() {
        i += 1;
    }
    if i == 0 {
        if i >= n || b[i] != b'.' {
            return false;
        }
        i += 1;
        let start = i;
        while i < n && b[i].is_ascii_digit() {
            i += 1;
        }
        if i == start {
            return false;
        }
    } else if i < n && b[i] == b'.' {
        i += 1;
        while i < n && b[i].is_ascii_digit() {
            i += 1;
        }
    }
    if i == n {
        return true;
    }
    // Exponent: `[eE][-+]?[0-9]+`.
    if b[i] != b'e' && b[i] != b'E' {
        return false;
    }
    all_of(strip_sign(&b[i + 1..]), |c| c.is_ascii_digit())
}

/// Whether a value the YAML 1.2 core schema types (null, bool, number) is in a
/// form every runtime prints back identically (see [`is_plain_yaml_scalar`]).
fn is_canonical_core_scalar(value: &str) -> bool {
    if value == "true" || value == "false" {
        return true;
    }
    if value == "-0" || value == "-0.0" {
        return false;
    }
    let unsigned = value.strip_prefix('-').unwrap_or(value).as_bytes();
    // `^-?(0|[1-9][0-9]{0,14})$`
    if unsigned == b"0"
        || (!unsigned.is_empty()
            && unsigned.len() <= 15
            && (b'1'..=b'9').contains(&unsigned[0])
            && unsigned.iter().all(|c| c.is_ascii_digit()))
    {
        return true;
    }
    // `^-?(0|[1-9][0-9]*)\.([0-9]+)$`
    let Some(dot) = unsigned.iter().position(|&c| c == b'.') else {
        return false;
    };
    let whole = &unsigned[..dot];
    let fraction = &unsigned[dot + 1..];
    let whole_ok = whole == b"0"
        || (!whole.is_empty()
            && (b'1'..=b'9').contains(&whole[0])
            && whole.iter().all(|c| c.is_ascii_digit()));
    if !whole_ok || !all_of(fraction, |c| c.is_ascii_digit()) {
        return false;
    }
    if fraction.len() > 1 && fraction.ends_with(b"0") {
        return false;
    }
    if whole == b"0" {
        if fraction == b"0" {
            return true;
        }
        let leading_zeros = fraction.iter().take_while(|&&c| c == b'0').count();
        let significant = fraction.len() - leading_zeros;
        return leading_zeros <= 5 && significant <= 15;
    }
    let digits = whole.len() + if fraction == b"0" { 0 } else { fraction.len() };
    digits <= 15
}

struct YamlBuffer {
    out: String,
}

impl YamlBuffer {
    fn new() -> YamlBuffer {
        YamlBuffer { out: String::new() }
    }

    fn writeln(&mut self, text: &str) {
        self.out.push_str(text);
        self.out.push('\n');
    }

    fn write(&mut self, text: &str) {
        self.out.push_str(text);
    }
}

/// Writes `<indent><renderedKey>: <repr>` where block body lines, emitted by
/// the builder at a relative indent of 2, are re-indented past `key_indent`.
fn write_rendered(b: &mut YamlBuffer, key_indent: usize, rendered_key: &str, repr: &str) {
    let pad = " ".repeat(key_indent);
    let lines: Vec<&str> = repr.split('\n').collect();
    b.writeln(&format!("{}{}: {}", pad, rendered_key, lines[0]));
    for line in &lines[1..] {
        if line.is_empty() {
            b.writeln("");
        } else {
            b.writeln(&format!("{}{}", pad, line));
        }
    }
}

/// Appends `<indent><key>: <scalar>` to `out`, as the codec writes every
/// scalar of a document: a self-verified block scalar, or a JSON-quoted
/// fallback, with the key quoted by [`yaml_key`]. `key_indent` is the key's
/// indent in spaces; block body lines are indented past it (TS `writeScalar`).
pub fn write_scalar(out: &mut String, key_indent: usize, key: &str, value: &str) {
    let mut b = YamlBuffer {
        out: std::mem::take(out),
    };
    write_rendered(&mut b, key_indent, &yaml_key(key), &scalar_repr(value));
    *out = b.out;
}

/// Appends a document's header to `out`: the header comment, the `version:`
/// line, and the `modelVersion:` stamp when `model_version` is non-empty (TS
/// `writeHeader`).
pub fn write_header(out: &mut String, model_version: &str) {
    let mut b = YamlBuffer {
        out: std::mem::take(out),
    };
    write_header_to(&mut b, model_version);
    *out = b.out;
}

/// Writes the file header comment + `version:` line, and the optional
/// `modelVersion:` stamp when `model_version` is non-empty.
fn write_header_to(b: &mut YamlBuffer, model_version: &str) {
    b.writeln("# TomSpecs document (*.tomspecs.yaml). Hierarchical format v2.");
    b.writeln(&format!("version: {}", FORMAT_VERSION));
    if !model_version.is_empty() {
        b.writeln(&format!("modelVersion: {}", js_json_string(model_version)));
    }
}

// --- Encode -------------------------------------------------------------------

fn is_numeric_or_bool(type_name: &str) -> bool {
    type_name == "int" || type_name == "double" || type_name == "num" || type_name == "bool"
}

/// Serializes `document` to a header + `version:` (+ `modelVersion:`) +
/// hierarchical `document:` pass, walking `tree` (the metadata tree of the
/// document's root).
///
/// Sibling order is the tree's child order (`@SerializationOrder`), list items
/// follow their stored sequence; emission is sparse (only populated subtrees
/// appear). Returns a [`SpecYamlError::Format`] when the document holds values
/// `tree` cannot place — nothing is silently dropped.
pub fn encode_yaml(
    document: &SpecDocument,
    tree: &SomMetaTree,
    model_version: &str,
) -> Result<String, SpecYamlError> {
    encode_yaml_with_review(document, tree, model_version, None)
}

/// [`encode_yaml`] plus the `review:` pass: `review` is written back after the
/// document pass when given (even empty) — typically the raw map
/// [`decode_yaml`] returned, so that a load followed by a save keeps a reviewed
/// document's review state. The runtime does not interpret it
/// ([`write_review_pass`]); with `None` the file carries no `review:` pass.
pub fn encode_yaml_with_review(
    document: &SpecDocument,
    tree: &SomMetaTree,
    model_version: &str,
    review: Option<&YamlMap>,
) -> Result<String, SpecYamlError> {
    encode_yaml_with_schemas(document, tree, model_version, review, None)
}

/// [`encode_yaml_with_review`] with the resolver that finds the JSON Schemas
/// of embedded members (`None`: the bundled copies). An embedded member (SOM
/// §12.3 rule 8) is written as the YAML list or mapping itself, canonically
/// ([`embedded_yaml_lines`], keys in the order of the schema `schemas`
/// finds); stored text that does not parse as YAML cannot be written as
/// structure and fails. A section's heading change ids (SOM §11.2) are written
/// as the literal `changes` key, a block YAML list right after `units` (SOM
/// §12.3 rule 6).
pub fn encode_yaml_with_schemas(
    document: &SpecDocument,
    tree: &SomMetaTree,
    model_version: &str,
    review: Option<&YamlMap>,
    schemas: Option<&SpecSchemaResolver>,
) -> Result<String, SpecYamlError> {
    let mut b = YamlBuffer::new();
    write_header_to(&mut b, model_version);
    let mut encoder = YamlEncoder::new(document);
    encoder.schemas = schemas.cloned().unwrap_or_default();
    encoder.write_document_pass(&mut b, tree)?;
    if let Some(review) = review {
        write_review_pass_to(&mut b, review);
    }
    Ok(b.out)
}

// --- Review pass --------------------------------------------------------------

/// Appends `review` to `out` as the `review:` pass, passed through without
/// interpretation: entries sorted by path (JSON-quoted keys), each entry's
/// fields sorted by name. Sorting, rather than keeping the map's order, is
/// what makes the output the same in every port, and it keeps decode followed
/// by encode byte-identical.
///
/// Scalars keep their YAML 1.2 type (SOM §12.5, review scalars; [`decode_yaml`]
/// reads them with [`yaml_parse_typed`]): [`YamlValue::Null`] writes `null`,
/// booleans `true`/`false`, integers in decimal, a [`YamlValue::Float`] in the
/// form that reads back as the same float ([`format_yaml_float`]: `3.0`, `1e+300`,
/// `.nan`, `-.inf`). Identifier-like strings that are not a YAML word are
/// written plain, any other string as a self-verified block scalar, so a
/// string never reads back as another type. A nested map is written one level
/// deeper; a list as a JSON flow sequence. An empty map writes `review: {}`.
pub fn write_review_pass(out: &mut String, review: &YamlMap) {
    let mut b = YamlBuffer {
        out: std::mem::take(out),
    };
    write_review_pass_to(&mut b, review);
    *out = b.out;
}

fn write_review_pass_to(b: &mut YamlBuffer, review: &YamlMap) {
    if review.is_empty() {
        b.writeln("review: {}");
        return;
    }
    b.writeln("review:");
    let mut keys = review.keys();
    keys.sort_unstable();
    for key in keys {
        if let Some(value) = review.get(key) {
            write_review_value(b, 2, &yaml_key(key), value);
        }
    }
}

fn write_review_value(b: &mut YamlBuffer, indent: usize, rendered_key: &str, value: &YamlValue) {
    let pad = " ".repeat(indent);
    match value {
        YamlValue::Map(m) => {
            if m.is_empty() {
                b.writeln(&format!("{}{}: {{}}", pad, rendered_key));
                return;
            }
            b.writeln(&format!("{}{}:", pad, rendered_key));
            let mut fields = m.keys();
            fields.sort_unstable();
            for field in fields {
                if let Some(v) = m.get(field) {
                    write_review_value(b, indent + 2, &plain_key(field), v);
                }
            }
        }
        YamlValue::Null | YamlValue::Bool(_) | YamlValue::Int(_) | YamlValue::Float(_) => b
            .writeln(&format!(
                "{}{}: {}",
                pad,
                rendered_key,
                review_scalar(value)
            )),
        YamlValue::Seq(_) => b.writeln(&format!("{}{}: {}", pad, rendered_key, review_json(value))),
        YamlValue::Str(s) => {
            if is_review_token(s) && !is_yaml_word(s) {
                b.writeln(&format!("{}{}: {}", pad, rendered_key, s));
            } else {
                write_rendered(b, indent, rendered_key, &scalar_repr(s));
            }
        }
    }
}

/// Reports whether `s` matches `^[A-Za-z_][A-Za-z0-9_]*$`.
fn is_review_token(s: &str) -> bool {
    let b = s.as_bytes();
    !b.is_empty()
        && (b[0].is_ascii_alphabetic() || b[0] == b'_')
        && b.iter().all(|&c| c.is_ascii_alphanumeric() || c == b'_')
}

/// Words a YAML parser (1.1 or 1.2) reads as something other than a string.
fn is_yaml_word(s: &str) -> bool {
    matches!(
        s.to_ascii_lowercase().as_str(),
        "true" | "false" | "null" | "yes" | "no" | "on" | "off" | "y" | "n"
    )
}

/// A decoded null, bool or number as the review-pass writer prints it (SOM
/// §12.5, review scalars): the form that reads back as the same value and
/// type — integers in decimal, floats through [`format_yaml_float`].
pub fn review_scalar(value: &YamlValue) -> String {
    match value {
        YamlValue::Null => "null".to_string(),
        YamlValue::Bool(v) => v.to_string(),
        YamlValue::Int(n) => n.to_string(),
        YamlValue::Float(f) => format_yaml_float(*f),
        other => review_json(other),
    }
}

/// Writes `x` so that it reads back as the same `f64` (SOM §12.5): NaN `.nan`,
/// ±infinity `.inf` / `-.inf`; otherwise the shortest digit string that parses
/// back to `x`, laid out like JavaScript's `Number.prototype.toString` — fixed
/// notation when `x` is 0 or `1e-6 <= |x| < 1e21`, exponent notation with an
/// explicit exponent sign and no padding otherwise (`1e+300`, `1.5e-300`,
/// `1e-7`) — with `.0` appended to a fixed form without a fraction (`3.0`,
/// `-0.0`, `100000000000000000000.0`) so it stays a float.
///
/// `{}` on an `f64` is shortest round-trip but never uses an exponent, so the
/// digits are taken from `{:e}` and laid out here.
pub fn format_yaml_float(x: f64) -> String {
    if x.is_nan() {
        return ".nan".to_string();
    }
    if x.is_infinite() {
        return if x > 0.0 { ".inf" } else { "-.inf" }.to_string();
    }
    let sign = if x.is_sign_negative() { "-" } else { "" };
    if x == 0.0 {
        return format!("{}0.0", sign);
    }
    // Shortest round-trip digits: "d[.ddd]e[-]X".
    let e = format!("{:e}", x.abs());
    let (mantissa, exp) = e.split_once('e').unwrap_or((&e, "0"));
    let digits: String = mantissa.chars().filter(|&c| c != '.').collect();
    let exp: i32 = exp.parse().unwrap_or(0);
    let abs = x.abs();
    if (1e-6..1e21).contains(&abs) {
        let point = exp + 1; // digits before the decimal point
        let len = digits.len() as i32;
        return if point <= 0 {
            format!("{}0.{}{}", sign, "0".repeat((-point) as usize), digits)
        } else if point >= len {
            format!("{}{}{}.0", sign, digits, "0".repeat((point - len) as usize))
        } else {
            let (int, frac) = digits.split_at(point as usize);
            format!("{}{}.{}", sign, int, frac)
        };
    }
    let mut out = format!("{}{}", sign, &digits[..1]);
    if digits.len() > 1 {
        out.push('.');
        out.push_str(&digits[1..]);
    }
    out.push_str(&format!(
        "e{}{}",
        if exp < 0 { '-' } else { '+' },
        exp.abs()
    ));
    out
}

/// Renders `value` as a compact JSON flow value (a review list), keys in
/// insertion order.
fn review_json(value: &YamlValue) -> String {
    match value {
        YamlValue::Map(m) => {
            let parts: Vec<String> = m
                .iter()
                .map(|(k, v)| format!("{}:{}", js_json_string(k), review_json(v)))
                .collect();
            format!("{{{}}}", parts.join(","))
        }
        YamlValue::Seq(items) => {
            let parts: Vec<String> = items.iter().map(review_json).collect();
            format!("[{}]", parts.join(","))
        }
        YamlValue::Null => "null".to_string(),
        YamlValue::Bool(v) => v.to_string(),
        YamlValue::Int(n) => n.to_string(),
        YamlValue::Float(f) => format_yaml_float(*f),
        YamlValue::Str(s) => js_json_string(s),
    }
}

/// `review` with every path `renamed` (old item path → new, as
/// [`SpecDocument::move_list_item`] returns it) re-keyed — the entry for an
/// item and every entry under it. Entries under no renamed path are kept as
/// they are. A new map; `review` is not changed.
pub fn rekey_review(review: &YamlMap, renamed: &[(String, String)]) -> YamlMap {
    let mut out = YamlMap::new();
    for (key, value) in review.iter() {
        out.insert(
            crate::spec_document::remap_path(key, renamed),
            value.clone(),
        );
    }
    out
}

/// The review paths in `review` that no longer resolve against `document`:
/// paths the model cannot resolve, and paths running through a list item the
/// document does not hold (an item that was removed). Sorted. Reports only —
/// it never edits `review` — so a consumer that removed a list item can tell
/// its user which review entries it left behind.
pub fn stale_review_paths(
    model: &SpecModel,
    document: &SpecDocument,
    review: &YamlMap,
) -> Vec<String> {
    let refl = SpecReflection::new(model);
    let is_stale = |path: &str| -> bool {
        let segments: Vec<&str> = path.split('/').collect();
        for i in 1..=segments.len() {
            let prefix = segments[..i].join("/");
            let res = match refl.resolve(&prefix) {
                Some(res) => res,
                None => return true,
            };
            if res.kind == SPEC_NODE_KIND_LIST_ITEM_COMPLEX
                || res.kind == SPEC_NODE_KIND_LIST_ITEM_SCALAR
            {
                let list_path = &prefix[..prefix.rfind('-').unwrap_or(0)];
                if !document.list_items(list_path).contains(&prefix) {
                    return true;
                }
            }
        }
        false
    };
    let mut stale: Vec<String> = review
        .keys()
        .into_iter()
        .filter(|k| is_stale(k))
        .map(|k| k.to_string())
        .collect();
    stale.sort_unstable();
    stale
}

/// One encode run: it walks the metadata tree, consuming values from snapshots
/// of the document's stores so anything left unconsumed at the end is a
/// structured error (nothing is silently dropped).
struct YamlEncoder<'a> {
    doc: &'a SpecDocument,
    content: BTreeMap<String, String>,
    forms: BTreeMap<String, BTreeMap<String, String>>,
    lists: BTreeSet<String>,
    headlines: BTreeMap<String, String>,
    code_specs: BTreeMap<String, String>,
    units: BTreeMap<String, String>,
    changes: BTreeMap<String, Vec<String>>,
    schemas: SpecSchemaResolver,
}

impl<'a> YamlEncoder<'a> {
    fn new(doc: &'a SpecDocument) -> YamlEncoder<'a> {
        let mut e = YamlEncoder {
            doc,
            content: BTreeMap::new(),
            forms: BTreeMap::new(),
            lists: BTreeSet::new(),
            headlines: BTreeMap::new(),
            code_specs: BTreeMap::new(),
            units: BTreeMap::new(),
            changes: BTreeMap::new(),
            schemas: SpecSchemaResolver::default(),
        };
        for p in doc.changes_paths() {
            let v = doc.changes(&p).unwrap_or_default();
            e.changes.insert(p, v);
        }
        for p in doc.content_paths() {
            let v = doc.content_or(&p);
            e.content.insert(p, v);
        }
        for p in doc.form_paths() {
            let mut fields = BTreeMap::new();
            for f in doc.form_field_names(&p) {
                let v = doc.form_field_or(&p, &f);
                fields.insert(f, v);
            }
            e.forms.insert(p, fields);
        }
        for p in doc.list_paths() {
            e.lists.insert(p);
        }
        for p in doc.headline_paths() {
            let v = doc.headline_or(&p);
            e.headlines.insert(p, v);
        }
        for p in doc.code_spec_paths() {
            let v = doc.code_spec_or(&p);
            e.code_specs.insert(p, v);
        }
        for p in doc.units_paths() {
            let v = doc.units_or(&p);
            e.units.insert(p, v);
        }
        e
    }

    /// Writes the `document:` pass. An empty document keeps its root key with
    /// an empty body (`document:` then `  <root key>: {}`), never
    /// `document: {}`: the root key is the file's only record of which
    /// document root it is (SOM §12.3 rule 4). Decode still accepts
    /// `document: {}`.
    fn write_document_pass(
        &mut self,
        b: &mut YamlBuffer,
        tree: &SomMetaTree,
    ) -> Result<(), SpecYamlError> {
        let root = &tree.root;
        let body = self.mapping_body(root, root.segment(), 4)?;
        self.assert_nothing_left()?;
        if body.is_empty() {
            // The root key is the only record of which document root the file
            // is, so an empty document keeps it, with an empty body (SOM §12.3
            // rule 4).
            b.writeln("document:");
            b.writeln(&format!("  {}: {{}}", plain_key(&node_key(root))));
            return Ok(());
        }
        b.writeln("document:");
        b.writeln(&format!("  {}:", plain_key(&node_key(root))));
        b.write(&body);
        Ok(())
    }

    /// Renders the mapping body of `node` at `path` (root, a collapsed
    /// section/complex field, or a list item's element), one line per
    /// populated entry at `indent`. Empty when nothing under the node is
    /// populated.
    fn mapping_body(
        &mut self,
        node: &SomMetaNode,
        path: &str,
        indent: usize,
    ) -> Result<String, SpecYamlError> {
        let mut b = YamlBuffer::new();

        // The node's own stored headline — the literal `headline` key (YRD3).
        if let Some(own_headline) = self.headlines.remove(path) {
            for c in &node.children {
                if node_key(c) == "headline" {
                    return Err(yaml_format_err(format!(
                        "cannot emit the stored headline at `{}`: a child of {} also serializes as key `headline`",
                        path,
                        node.debug_name()
                    )));
                }
            }
            self.write_text(&mut b, indent, "headline", &own_headline);
        }

        // The node's own codeSpec mapping — the literal `codeSpec` key
        // (codespecs_mapping.md §9.2).
        if let Some(own_code_spec) = self.code_specs.remove(path) {
            for c in &node.children {
                if node_key(c) == "codeSpec" {
                    return Err(yaml_format_err(format!(
                        "cannot emit the stored codeSpec at `{}`: a child of {} also serializes as key `codeSpec`",
                        path,
                        node.debug_name()
                    )));
                }
            }
            self.write_text(&mut b, indent, "codeSpec", &own_code_spec);
        }

        // The node's own generation units — the literal `units` key, right
        // after `codeSpec` (SOM §12.3 rule 6).
        if let Some(own_units) = self.units.remove(path) {
            for c in &node.children {
                if node_key(c) == "units" {
                    return Err(yaml_format_err(format!(
                        "cannot emit the stored units at `{}`: a child of {} also serializes as key `units`",
                        path,
                        node.debug_name()
                    )));
                }
            }
            self.write_text(&mut b, indent, "units", &own_units);
        }

        // The node's own heading change ids — the literal `changes` key, a
        // YAML list right after `units` (SOM §12.3 rule 6).
        if let Some(own_changes) = self.changes.remove(path) {
            for c in &node.children {
                if node_key(c) == "changes" {
                    return Err(yaml_format_err(format!(
                        "cannot emit the stored changes at `{}`: a child of {} also serializes as key `changes`",
                        path,
                        node.debug_name()
                    )));
                }
            }
            self.write_changes(&mut b, indent, &own_changes);
        }

        // The node's own body text — the literal `content` key (SOM §12.2).
        if let Some(own) = self.content.remove(path) {
            for c in &node.children {
                if node_key(c) == "content" {
                    return Err(yaml_format_err(format!(
                        "cannot emit body text at `{}`: a child of {} also serializes as key `content`",
                        path,
                        node.debug_name()
                    )));
                }
            }
            self.write_text(&mut b, indent, "content", &own);
        }

        for child in &node.children {
            let child_path = spec_path_join(path, child.segment());
            let key = node_key(child);
            match child.kind.as_str() {
                SOM_META_KIND_CONTENT => {
                    let v = self.content.remove(&child_path);
                    let h = self.headlines.remove(&child_path);
                    let cs = self.code_specs.remove(&child_path);
                    let u = self.units.remove(&child_path);
                    let ch = self.changes.remove(&child_path);
                    let keys = MetaKeys {
                        headline: h,
                        code_spec: cs,
                        units: u,
                        changes: ch,
                    };
                    if let Some(embedded) =
                        spec_embedded_content_of_meta(child.content_type.as_ref())
                    {
                        self.write_embedded_node(
                            &mut b,
                            indent,
                            &key,
                            &keys,
                            &v,
                            &embedded,
                            &child_path,
                        )?;
                    } else if keys.any() {
                        self.write_scalar_with_meta(&mut b, indent, &key, &keys, &v, true);
                    } else if let Some(v) = v {
                        self.write_text(&mut b, indent, &key, &v);
                    }
                }
                SOM_META_KIND_SCALAR | SOM_META_KIND_ENUM_VALUE => {
                    let v = self.content.remove(&child_path);
                    let h = self.headlines.remove(&child_path);
                    let cs = self.code_specs.remove(&child_path);
                    let u = self.units.remove(&child_path);
                    let ch = self.changes.remove(&child_path);
                    let keys = MetaKeys {
                        headline: h,
                        code_spec: cs,
                        units: u,
                        changes: ch,
                    };
                    if keys.any() {
                        self.write_scalar_with_meta(&mut b, indent, &key, &keys, &v, false);
                    } else if let Some(v) = v {
                        self.write_value(&mut b, indent, &key, &v);
                    }
                }
                SOM_META_KIND_FORM => {
                    self.write_form(&mut b, indent, &key, child, &child_path)?;
                }
                SOM_META_KIND_SECTION | SOM_META_KIND_COMPLEX => {
                    let sub = self.mapping_body(child, &child_path, indent + 2)?;
                    if !sub.is_empty() {
                        b.writeln(&format!("{}{}:", " ".repeat(indent), plain_key(&key)));
                        b.write(&sub);
                    }
                }
                SOM_META_KIND_LIST => {
                    self.write_list(&mut b, indent, &key, child, &child_path)?;
                }
                _ => {}
            }
        }
        Ok(b.out)
    }

    /// Emits a scalar-valued node (content/scalar/enum leaf or scalar list
    /// item) that carries a stored headline, a codeSpec mapping and/or units as
    /// a `{headline?: …, codeSpec?: …, units?: …, content?: …}` mapping (YRD3 +
    /// codespecs_mapping.md §9.2 + SOM §12.3 rule 6). Each entry is emitted
    /// only when its value is `Some`; at least one of
    /// `headline`/`code_spec`/`units` is `Some` at every call.
    fn write_scalar_with_meta(
        &self,
        b: &mut YamlBuffer,
        indent: usize,
        key: &str,
        keys: &MetaKeys,
        value: &Option<String>,
        text: bool,
    ) {
        b.writeln(&format!("{}{}:", " ".repeat(indent), plain_key(key)));
        self.write_meta_keys(b, indent + 2, keys);
        if let Some(v) = value {
            if text {
                self.write_text(b, indent + 2, "content", v);
            } else {
                self.write_value(b, indent + 2, "content", v);
            }
        }
    }

    fn write_form(
        &mut self,
        b: &mut YamlBuffer,
        indent: usize,
        key: &str,
        node: &SomMetaNode,
        path: &str,
    ) -> Result<(), SpecYamlError> {
        let fields = self.forms.remove(path).unwrap_or_default();
        let headline = self.headlines.remove(path);
        let code_spec = self.code_specs.remove(path);
        let units = self.units.remove(path);
        let form_changes = self.changes.remove(path);
        // The form's preamble — the free text before its first field (SOM §11.4
        // rule 7, the DocSpecs `${text[]}` region) — rides in the same mapping
        // under the literal `content` key, exactly as a section's body does.
        let content = self.content.remove(path);
        if fields.is_empty()
            && headline.is_none()
            && code_spec.is_none()
            && units.is_none()
            && form_changes.is_none()
            && content.is_none()
        {
            return Ok(());
        }
        let empty_meta = SomFormMeta::default();
        let meta = node.form.as_ref().unwrap_or(&empty_meta);
        for name in fields.keys() {
            if meta.field_named(name).is_none() {
                return Err(yaml_format_err(format!(
                    "form `{}` holds a field `{}` unknown to the model",
                    path, name
                )));
            }
        }
        if headline.is_some() && meta.field_named("headline").is_some() {
            return Err(yaml_format_err(format!(
                "cannot emit the stored headline at `{}`: the form declares a field literally named `headline`",
                path
            )));
        }
        if code_spec.is_some() && meta.field_named("codeSpec").is_some() {
            return Err(yaml_format_err(format!(
                "cannot emit the stored codeSpec at `{}`: the form declares a field literally named `codeSpec`",
                path
            )));
        }
        if units.is_some() && meta.field_named("units").is_some() {
            return Err(yaml_format_err(format!(
                "cannot emit the stored units at `{}`: the form declares a field literally named `units`",
                path
            )));
        }
        if form_changes.is_some() && meta.field_named("changes").is_some() {
            return Err(yaml_format_err(format!(
                "cannot emit the stored changes at `{}`: the form declares a field literally named `changes`",
                path
            )));
        }
        if content.is_some() && meta.field_named("content").is_some() {
            return Err(yaml_format_err(format!(
                "cannot emit the preamble content at `{}`: the form declares a field literally named `content`",
                path
            )));
        }
        b.writeln(&format!("{}{}:", " ".repeat(indent), plain_key(key)));
        if let Some(h) = &headline {
            self.write_text(b, indent + 2, "headline", h);
        }
        if let Some(cs) = &code_spec {
            self.write_text(b, indent + 2, "codeSpec", cs);
        }
        if let Some(u) = &units {
            self.write_text(b, indent + 2, "units", u);
        }
        if let Some(ch) = &form_changes {
            self.write_changes(b, indent + 2, ch);
        }
        if let Some(c) = &content {
            self.write_text(b, indent + 2, "content", c);
        }
        for f in &meta.fields {
            let v = match fields.get(&f.name) {
                Some(v) => v,
                None => continue,
            };
            if is_numeric_or_bool(&f.type_name) {
                self.write_value(b, indent + 2, &f.name, v);
            } else {
                self.write_text(b, indent + 2, &f.name, v);
            }
        }
        Ok(())
    }

    fn write_list(
        &mut self,
        b: &mut YamlBuffer,
        indent: usize,
        key: &str,
        node: &SomMetaNode,
        path: &str,
    ) -> Result<(), SpecYamlError> {
        self.lists.remove(path);
        let headline = self.headlines.remove(path);
        let code_spec = self.code_specs.remove(path);
        let units = self.units.remove(path);
        let list_changes = self.changes.remove(path);
        let items = self.doc.list_items(path);
        if items.is_empty()
            && headline.is_none()
            && code_spec.is_none()
            && units.is_none()
            && list_changes.is_none()
        {
            return Ok(());
        }
        b.writeln(&format!("{}{}:", " ".repeat(indent), plain_key(key)));
        if let Some(h) = &headline {
            self.write_text(b, indent + 2, "headline", h);
        }
        if let Some(cs) = &code_spec {
            self.write_text(b, indent + 2, "codeSpec", cs);
        }
        if let Some(u) = &units {
            self.write_text(b, indent + 2, "units", u);
        }
        if let Some(ch) = &list_changes {
            self.write_changes(b, indent + 2, ch);
        }
        let mut used: HashSet<String> = HashSet::new();
        used.insert("headline".to_string());
        used.insert("codeSpec".to_string());
        used.insert("units".to_string());
        used.insert("changes".to_string());
        let mut pos = 0usize;
        for item_path in &items {
            pos += 1;
            let stored_id = self.doc.item_section_id(item_path);
            match stored_id {
                Some(id) => {
                    let item_key = id.clone();
                    if used.contains(&item_key) {
                        return Err(yaml_format_err(format!(
                            "duplicate list item key `{}` at `{}`",
                            item_key, path
                        )));
                    }
                    used.insert(item_key.clone());
                    self.write_list_item(b, indent, node, &item_key, item_path)?;
                }
                None => {
                    let mut item_key = format!("{}-{}", node.member_name, pos);
                    let mut bump = pos;
                    while used.contains(&item_key) {
                        bump += 1;
                        item_key = format!("{}-{}", node.member_name, bump);
                    }
                    used.insert(item_key.clone());
                    self.write_list_item(b, indent, node, &item_key, item_path)?;
                }
            }
        }
        Ok(())
    }

    fn write_list_item(
        &mut self,
        b: &mut YamlBuffer,
        indent: usize,
        node: &SomMetaNode,
        item_key: &str,
        item_path: &str,
    ) -> Result<(), SpecYamlError> {
        match &node.element_node {
            None => {
                // Scalar list: the item is a direct value — unless it carries
                // a stored headline, codeSpec and/or units, in which case it
                // becomes a `{headline?: …, codeSpec?: …, units?: …, content: …}`
                // mapping (YRD3 + codespecs_mapping.md §9.2 + SOM §12.3 rule 6).
                let v = self.content.remove(item_path);
                let h = self.headlines.remove(item_path);
                let cs = self.code_specs.remove(item_path);
                let u = self.units.remove(item_path);
                let ch = self.changes.remove(item_path);
                let keys = MetaKeys {
                    headline: h,
                    code_spec: cs,
                    units: u,
                    changes: ch,
                };
                if keys.any() {
                    self.write_scalar_with_meta(b, indent + 2, item_key, &keys, &v, false);
                } else {
                    self.write_value(b, indent + 2, item_key, &v.unwrap_or_default());
                }
            }
            Some(element) => {
                let sub = self.mapping_body(element, item_path, indent + 4)?;
                if sub.is_empty() {
                    b.writeln(&format!(
                        "{}{}: {{}}",
                        " ".repeat(indent + 2),
                        plain_key(item_key)
                    ));
                } else {
                    b.writeln(&format!(
                        "{}{}:",
                        " ".repeat(indent + 2),
                        plain_key(item_key)
                    ));
                    b.write(&sub);
                }
            }
        }
        Ok(())
    }

    /// Writes the stored headline, codeSpec, units and heading change ids of
    /// `keys`, each when present, at `indent`.
    fn write_meta_keys(&self, b: &mut YamlBuffer, indent: usize, keys: &MetaKeys) {
        if let Some(h) = &keys.headline {
            self.write_text(b, indent, "headline", h);
        }
        if let Some(cs) = &keys.code_spec {
            self.write_text(b, indent, "codeSpec", cs);
        }
        if let Some(u) = &keys.units {
            self.write_text(b, indent, "units", u);
        }
        if let Some(ch) = &keys.changes {
            self.write_changes(b, indent, ch);
        }
    }

    /// Writes the heading change ids as the literal `changes` key: a block
    /// YAML list, one item per line, each a plain scalar when it
    /// self-verifies, else JSON-quoted (SOM §12.3 rule 6).
    fn write_changes(&self, b: &mut YamlBuffer, indent: usize, items: &[String]) {
        b.writeln(&format!("{}changes:", " ".repeat(indent)));
        for item in items {
            let rendered = if is_plain_yaml_scalar(item) {
                item.clone()
            } else {
                js_json_string(item)
            };
            b.writeln(&format!("{}- {}", " ".repeat(indent + 2), rendered));
        }
    }

    /// Writes the embedded value `text` under `key` as YAML structure (SOM
    /// §12.3 rule 8); an error when it does not parse.
    fn write_embedded(
        &self,
        b: &mut YamlBuffer,
        indent: usize,
        key: &str,
        text: &str,
        content: &SpecEmbeddedContent,
        path: &str,
    ) -> Result<(), SpecYamlError> {
        let rendition = is_embedded_rendition_text(text);
        let parsed = if rendition {
            None
        } else {
            Some(parse_embedded_yaml(text))
        };
        let parsed = match parsed {
            Some(p) if p.ok() => p,
            other => {
                let why = match other {
                    Some(p) => format!(": {}", p.errors[0].0),
                    None => " (it is a section body, not one fenced yaml block)".to_string(),
                };
                return Err(yaml_format_err(format!(
                    "the embedded value at `{}` does not parse as YAML{}; it cannot be written as YAML structure",
                    path, why
                )));
            }
        };
        let value = &parsed.value;
        let view = embedded_schema_view(Some(content), &self.schemas);
        let lines = embedded_yaml_lines(value, view.as_ref());
        let padding = " ".repeat(indent);
        let line = |l: &str| {
            if l.is_empty() {
                String::new()
            } else {
                format!("{}  {}", padding, l)
            }
        };
        if embedded_non_empty_collection(value) {
            b.writeln(&format!("{}{}:", padding, plain_key(key)));
            for l in &lines {
                b.writeln(&line(l));
            }
            return Ok(());
        }
        b.writeln(&format!("{}{}: {}", padding, plain_key(key), lines[0]));
        for l in &lines[1..] {
            b.writeln(&line(l));
        }
        Ok(())
    }

    /// Emits an embedded member (SOM §12.3 rule 8): its value as YAML
    /// structure under `key`, or — with a stored headline, codeSpec, units
    /// and/or change ids — under the literal `content` key of the extended
    /// mapping.
    #[allow(clippy::too_many_arguments)]
    fn write_embedded_node(
        &self,
        b: &mut YamlBuffer,
        indent: usize,
        key: &str,
        keys: &MetaKeys,
        value: &Option<String>,
        content: &SpecEmbeddedContent,
        path: &str,
    ) -> Result<(), SpecYamlError> {
        if !keys.any() {
            return match value {
                Some(v) => self.write_embedded(b, indent, key, v, content, path),
                None => Ok(()),
            };
        }
        b.writeln(&format!("{}{}:", " ".repeat(indent), plain_key(key)));
        self.write_meta_keys(b, indent + 2, keys);
        match value {
            Some(v) => self.write_embedded(b, indent + 2, "content", v, content, path),
            None => Ok(()),
        }
    }

    /// Writes a text value as stored: a self-verified block scalar (or the
    /// JSON-quoted fallback).
    fn write_text(&self, b: &mut YamlBuffer, indent: usize, key: &str, value: &str) {
        write_rendered(b, indent, &plain_key(key), &scalar_repr(value));
    }

    /// Writes a non-text value (SOM §12.5): plain when it self-verifies, else the
    /// text path.
    fn write_value(&self, b: &mut YamlBuffer, indent: usize, key: &str, value: &str) {
        if let Some(plain) = plain_scalar(value) {
            b.writeln(&format!(
                "{}{}: {}",
                " ".repeat(indent),
                plain_key(key),
                plain
            ));
        } else {
            self.write_text(b, indent, key, value);
        }
    }

    fn assert_nothing_left(&self) -> Result<(), SpecYamlError> {
        let mut leftovers: Vec<String> = Vec::new();
        for p in self.content.keys() {
            leftovers.push(format!("content at `{}`", p));
        }
        for p in self.forms.keys() {
            leftovers.push(format!("form values at `{}`", p));
        }
        for p in &self.lists {
            leftovers.push(format!("list items at `{}`", p));
        }
        for p in self.headlines.keys() {
            leftovers.push(format!("headline at `{}`", p));
        }
        for p in self.code_specs.keys() {
            leftovers.push(format!("codeSpec at `{}`", p));
        }
        for p in self.units.keys() {
            leftovers.push(format!("units at `{}`", p));
        }
        for p in self.changes.keys() {
            leftovers.push(format!("changes at `{}`", p));
        }
        if leftovers.is_empty() {
            return Ok(());
        }
        leftovers.sort();
        Err(yaml_format_err(format!(
            "document holds values the metadata tree cannot place: {}",
            leftovers.join("; ")
        )))
    }
}

// --- Decode -------------------------------------------------------------------

/// Parses a `*.tomspecs.yaml` file into its passes, matching every `document:`
/// key against `tree`.
///
/// Returns a [`SpecYamlError::Format`] for a missing/unsupported `version:`
/// (version 1 is rejected explicitly — the flat format has no compatibility
/// path), for any key the metadata tree cannot place, and for malformed value
/// shapes. A missing/empty `document:` pass decodes as an empty document.
pub fn decode_yaml(yaml_text: &str, tree: &SomMetaTree) -> Result<SpecYamlContents, SpecYamlError> {
    decode_yaml_with_schemas(yaml_text, tree, None)
}

/// [`decode_yaml`] with the resolver that finds the JSON Schemas of embedded
/// members (`None`: the bundled copies). An embedded member's node (SOM §12.3
/// rule 8) is read as its value and stored as its canonical YAML text, keys in
/// the order of the schema `schemas` finds; a `changes` key holds a section's
/// heading change ids.
pub fn decode_yaml_with_schemas(
    yaml_text: &str,
    tree: &SomMetaTree,
    schemas: Option<&SpecSchemaResolver>,
) -> Result<SpecYamlContents, SpecYamlError> {
    let root = if yaml_text.trim().is_empty() {
        None
    } else {
        Some(yaml_parse(yaml_text).map_err(SpecYamlError::Syntax)?)
    };
    let root_map = match root.as_ref().and_then(|r| r.as_map()) {
        Some(m) => m,
        None => {
            return Err(yaml_format_err(
                "not a *.tomspecs.yaml mapping (expected version/document keys)".to_string(),
            ))
        }
    };
    match root_map.get("version") {
        None => {
            return Err(yaml_format_err(format!(
                "missing `version:` (expected version: {})",
                FORMAT_VERSION
            )));
        }
        Some(version) => {
            let repr = parsed_scalar_str(version);
            if repr != FORMAT_VERSION.to_string() {
                if repr == "1" {
                    return Err(yaml_format_err(
                        "format version 1 (flat path-map) is no longer supported; \
re-save the document in the hierarchical v2 format"
                            .to_string(),
                    ));
                }
                return Err(yaml_format_err(format!(
                    "unsupported format version `{}` (expected {})",
                    version_repr(version),
                    FORMAT_VERSION
                )));
            }
        }
    }

    let stamp = root_map
        .get("modelVersion")
        .map(parsed_scalar_str)
        .unwrap_or_default();

    // The review pass is uninterpreted: its plain scalars keep their YAML 1.2
    // core-schema types (SOM §12.5: null, booleans, ints and floats kept
    // distinct), so it is read with the typed parser.
    // An absent key stays `None` so encode writes no pass; a present one —
    // `review: {}`, or a bare `review:` — is a pass, and is written back.
    let review = if root_map.has("review") {
        Some(
            match yaml_parse_typed(yaml_text)
                .map_err(SpecYamlError::Syntax)?
                .get("review")
            {
                Some(YamlValue::Map(m)) => m.clone(),
                _ => YamlMap::new(),
            },
        )
    } else {
        None
    };

    let mut document = SpecDocument::new();
    document.model_version = stamp.clone();
    if let Some(doc_pass) = root_map.get("document") {
        let doc_map = match doc_pass.as_map() {
            Some(m) => m,
            None => return Err(yaml_format_err("`document:` must be a mapping".to_string())),
        };
        if !doc_map.is_empty() {
            let root_key = node_key(&tree.root);
            let keys = doc_map.keys();
            if keys.len() != 1 || keys[0] != root_key {
                let found: Vec<String> = keys.iter().map(|k| format!("`{}`", k)).collect();
                return Err(yaml_format_err(format!(
                    "expected the single document root key `{}`, found: {}",
                    root_key,
                    found.join(", ")
                )));
            }
            let body = doc_map.get(keys[0]).unwrap();
            let body_map = match body.as_map() {
                Some(m) => m,
                None => {
                    return Err(yaml_format_err(format!(
                        "root `{}` must hold a mapping, not a scalar",
                        root_key
                    )))
                }
            };
            let mut d = YamlDecoder {
                doc: &mut document,
                schemas: schemas.cloned().unwrap_or_default(),
                full_error: None,
            };
            // An embedded member's node is any YAML (flow collections,
            // anchors, quoted and folded scalars), which the codec's own
            // reader does not cover: a document whose tree has one is also
            // read by the full reader, walked beside the first.
            let mut full: Option<YNode> = None;
            if spec_tree_has_embedded(tree) {
                match read_yaml(yaml_text) {
                    Err((message, _)) => d.full_error = Some(message),
                    Ok(whole) => {
                        full = full_child(Some(&whole), "document")
                            .and_then(|n| full_child(Some(n), &root_key))
                            .cloned();
                    }
                }
            }
            d.load_mapping(&tree.root, tree.root.segment(), body_map, full.as_ref())?;
        }
    }

    Ok(SpecYamlContents {
        document,
        review,
        model_version: stamp,
    })
}

/// Renders the raw parsed `version:` value for the unsupported-version error
/// message (mirroring JS/TS string interpolation, where a non-scalar mapping
/// renders as `"[object Object]"`).
fn version_repr(v: &YamlValue) -> String {
    match v {
        YamlValue::Map(_) => "[object Object]".to_string(),
        _ => parsed_scalar_str(v),
    }
}

/// One decode run: it walks a parsed YAML mapping alongside the metadata tree
/// and populates `doc`. Any key that matches nothing at its position is an
/// error.
struct YamlDecoder<'a> {
    doc: &'a mut SpecDocument,
    schemas: SpecSchemaResolver,
    /// Why the full reader did not read the document; `None` when it did
    /// (or was not needed).
    full_error: Option<String>,
}

/// The text of a full-reader key scalar.
fn full_key_text(k: &YNode) -> Option<String> {
    match &k.kind {
        YKind::Scalar { value, .. } => Some(match value {
            Json::Str(s) => s.clone(),
            Json::Null => "null".to_string(),
            Json::Bool(b) => b.to_string(),
            Json::Int(n) => n.to_string(),
            Json::Float(f) => format_yaml_float(*f),
            other => crate::spec_json_schema::spec_json_encode(other),
        }),
        _ => None,
    }
}

/// The full reader's node under `key` of the mapping node `full`.
fn full_child<'n>(full: Option<&'n YNode>, key: &str) -> Option<&'n YNode> {
    match &full?.kind {
        YKind::Map(entries) => entries
            .iter()
            .find(|(k, _)| full_key_text(k).as_deref() == Some(key))
            .map(|(_, v)| v),
        _ => None,
    }
}

/// The stored headline, codeSpec, units and heading change ids of one node,
/// each when present.
struct MetaKeys {
    headline: Option<String>,
    code_spec: Option<String>,
    units: Option<String>,
    changes: Option<Vec<String>>,
}

impl MetaKeys {
    fn any(&self) -> bool {
        self.headline.is_some()
            || self.code_spec.is_some()
            || self.units.is_some()
            || self.changes.is_some()
    }
}

impl YamlDecoder<'_> {
    /// The heading change ids of a `changes:` key (SOM §12.3 rule 6): a YAML
    /// list of scalars, each kept as written; a scalar is read as the text of
    /// a heading's `changes` value. A mapping, or a list item that is not a
    /// scalar, does not read.
    fn changes_of(value: &YamlValue, path: &str) -> Result<Vec<String>, SpecYamlError> {
        let where_ = format!("{} (changes)", path);
        if let YamlValue::Seq(items) = value {
            return items
                .iter()
                .map(|i| decoder_scalar_of(i, &where_))
                .collect();
        }
        let text = decoder_scalar_of(value, &where_)?;
        if text.is_empty() {
            return Ok(Vec::new());
        }
        Ok(crate::spec_document::split_changes(&text))
    }

    fn load_changes(&mut self, value: &YamlValue, path: &str) -> Result<(), SpecYamlError> {
        let items = Self::changes_of(value, path)?;
        self.doc.set_changes(path, &items);
        Ok(())
    }

    /// Loads an embedded member (SOM §12.3 rule 8): the node is the value. A
    /// mapping holding `content` and at least one of `headline`, `codeSpec`,
    /// `units`, `changes`, and no other key, is the extended form of a member
    /// that carries them; its `content` is the value. The value is stored as
    /// its canonical YAML text (keys in its schema's order).
    fn load_embedded(
        &mut self,
        content: &SpecEmbeddedContent,
        path: &str,
        key: &str,
        value: &YamlValue,
        full: Option<&YNode>,
    ) -> Result<(), SpecYamlError> {
        if let Some(e) = &self.full_error {
            return Err(yaml_format_err(format!(
                "embedded value `{}` at `{}`: the document does not read as YAML: {}",
                key, path, e
            )));
        }
        let Some(full) = full else {
            return Err(yaml_format_err(format!(
                "embedded value `{}` at `{}`: its node was not found",
                key, path
            )));
        };
        const RESERVED: [&str; 5] = ["headline", "codeSpec", "units", "changes", "content"];
        let mut node = full;
        if let YKind::Map(entries) = &full.kind {
            let keys: Vec<Option<String>> = entries.iter().map(|(k, _)| full_key_text(k)).collect();
            let all_reserved = keys
                .iter()
                .all(|k| k.as_deref().is_some_and(|k| RESERVED.contains(&k)));
            let has_content = keys.iter().any(|k| k.as_deref() == Some("content"));
            let has_other = keys
                .iter()
                .any(|k| k.as_deref().is_some_and(|k| k != "content"));
            if all_reserved && has_content && has_other {
                let value_map = value.as_map();
                for (k, v) in entries {
                    let k = full_key_text(k).unwrap_or_default();
                    let codec = value_map
                        .and_then(|m| m.get(&k))
                        .cloned()
                        .unwrap_or(YamlValue::Null);
                    match k.as_str() {
                        "headline" => {
                            let text = decoder_scalar_of(&codec, &format!("{} (headline)", path))?;
                            self.doc.set_headline(path, &text);
                        }
                        "codeSpec" => {
                            let text = decoder_scalar_of(&codec, &format!("{} (codeSpec)", path))?;
                            self.doc.set_code_spec(path, &text);
                        }
                        "units" => {
                            let text = decoder_scalar_of(&codec, &format!("{} (units)", path))?;
                            self.doc.set_units(path, &text);
                        }
                        "changes" => self.load_changes(&codec, path)?,
                        _ => node = v,
                    }
                }
            }
        }
        let json = embedded_value_of_yaml_node(node).map_err(|e| {
            yaml_format_err(format!("embedded value `{}` at `{}`: {}", key, path, e))
        })?;
        let view = embedded_schema_view(Some(content), &self.schemas);
        let text = write_embedded_yaml(&json, view.as_ref());
        self.doc.set_content_raw(path, &text);
        Ok(())
    }

    fn load_mapping(
        &mut self,
        node: &SomMetaNode,
        path: &str,
        body: &YamlMap,
        full: Option<&YNode>,
    ) -> Result<(), SpecYamlError> {
        for (key, value) in body.iter() {
            if let Some(child) = decoder_child_by_key(node, key) {
                let child_path = spec_path_join(path, child.segment());
                self.load_child(&child, &child_path, key, value, full_child(full, key))?;
                continue;
            }
            if key == "content" {
                let v = decoder_scalar_of(value, &format!("{}/content", path))?;
                self.doc.set_content(path, &v);
                continue;
            }
            if key == "headline" {
                let v = decoder_scalar_of(value, &format!("{} (headline)", path))?;
                self.doc.set_headline(path, &v);
                continue;
            }
            if key == "codeSpec" {
                let v = decoder_scalar_of(value, &format!("{} (codeSpec)", path))?;
                self.doc.set_code_spec(path, &v);
                continue;
            }
            if key == "units" {
                let v = decoder_scalar_of(value, &format!("{} (units)", path))?;
                self.doc.set_units(path, &v);
                continue;
            }
            if key == "changes" {
                self.load_changes(value, path)?;
                continue;
            }
            return Err(yaml_format_err(format!(
                "key `{}` under `{}` matches no member of {} (expected one of: {})",
                key,
                path,
                node.debug_name(),
                decoder_expected_keys(node).join(", ")
            )));
        }
        Ok(())
    }

    fn load_child(
        &mut self,
        child: &SomMetaNode,
        path: &str,
        key: &str,
        value: &YamlValue,
        full: Option<&YNode>,
    ) -> Result<(), SpecYamlError> {
        if child.kind == SOM_META_KIND_CONTENT {
            if let Some(embedded) = spec_embedded_content_of_meta(child.content_type.as_ref()) {
                return self.load_embedded(&embedded, path, key, value, full);
            }
        }
        match child.kind.as_str() {
            SOM_META_KIND_CONTENT | SOM_META_KIND_SCALAR | SOM_META_KIND_ENUM_VALUE => {
                // A populated mapping is a headline-/codeSpec-extended scalar
                // node (YRD3 + codespecs_mapping.md §9.2): `{headline?: …,
                // codeSpec?: …, content: …}`. An empty mapping is the
                // hand-rolled parser's spelling of a bare `key:` and stays the
                // empty scalar.
                if let Some(m) = value.as_map() {
                    if !m.is_empty() {
                        return self.load_scalar_with_meta(path, key, m);
                    }
                }
                let v = decoder_scalar_of(value, path)?;
                self.doc.set_content(path, &v);
                Ok(())
            }
            SOM_META_KIND_FORM => {
                let fields = match value.as_map() {
                    Some(m) => m,
                    None => {
                        return Err(yaml_format_err(format!(
                            "form `{}` at `{}` must hold a field mapping",
                            key, path
                        )))
                    }
                };
                let empty_meta = SomFormMeta::default();
                let meta = child.form.as_ref().unwrap_or(&empty_meta);
                for (name, raw) in fields.iter() {
                    if meta.field_named(name).is_none() {
                        if name == "headline" {
                            let v = decoder_scalar_of(raw, &format!("{} (headline)", path))?;
                            self.doc.set_headline(path, &v);
                            continue;
                        }
                        if name == "codeSpec" {
                            let v = decoder_scalar_of(raw, &format!("{} (codeSpec)", path))?;
                            self.doc.set_code_spec(path, &v);
                            continue;
                        }
                        if name == "units" {
                            let v = decoder_scalar_of(raw, &format!("{} (units)", path))?;
                            self.doc.set_units(path, &v);
                            continue;
                        }
                        if name == "changes" {
                            // The form's own heading change ids (SOM §11.2) —
                            // only reachable when the model declares no field
                            // literally named `changes`.
                            self.load_changes(raw, path)?;
                            continue;
                        }
                        if name == "content" {
                            // The form's preamble (SOM §11.4 rule 7 / §12.2).
                            let v = decoder_scalar_of(raw, &format!("{}/content", path))?;
                            self.doc.set_content(path, &v);
                            continue;
                        }
                        return Err(yaml_format_err(format!(
                            "form `{}` has no field `{}` in the model",
                            path, name
                        )));
                    }
                    let v = decoder_scalar_of(raw, &format!("{}.{}", path, name))?;
                    self.doc.set_form_field(path, name, &v);
                }
                Ok(())
            }
            SOM_META_KIND_SECTION | SOM_META_KIND_COMPLEX => {
                let mapping = match value.as_map() {
                    Some(m) => m,
                    None => {
                        return Err(yaml_format_err(format!(
                            "section `{}` at `{}` must hold a mapping, not a scalar",
                            key, path
                        )))
                    }
                };
                self.load_mapping(child, path, mapping, full)
            }
            SOM_META_KIND_LIST => {
                let items = match value.as_map() {
                    Some(m) => m,
                    None => {
                        return Err(yaml_format_err(format!(
                            "list `{}` at `{}` must hold an item mapping",
                            key, path
                        )))
                    }
                };
                self.load_list(child, path, items, full)
            }
            _ => Ok(()),
        }
    }

    fn load_list(
        &mut self,
        node: &SomMetaNode,
        path: &str,
        items: &YamlMap,
        full: Option<&YNode>,
    ) -> Result<(), SpecYamlError> {
        for (key, value) in items.iter() {
            if key == "headline" {
                // The list container's own stored headline (YRD3), not an item.
                let v = decoder_scalar_of(value, &format!("{} (headline)", path))?;
                self.doc.set_headline(path, &v);
                continue;
            }
            if key == "codeSpec" {
                // The list container's own codeSpec mapping
                // (codespecs_mapping.md §9.2), not an item.
                let v = decoder_scalar_of(value, &format!("{} (codeSpec)", path))?;
                self.doc.set_code_spec(path, &v);
                continue;
            }
            if key == "units" {
                // The list container's own generation units (SOM §11.2), not
                // an item.
                let v = decoder_scalar_of(value, &format!("{} (units)", path))?;
                self.doc.set_units(path, &v);
                continue;
            }
            if key == "changes" {
                // The list container's own heading change ids (SOM §11.2).
                self.load_changes(value, path)?;
                continue;
            }
            let item_path = if is_anonymous_item_key(&node.member_name, key) {
                self.doc.add_list_item(path)
            } else {
                self.doc
                    .add_list_item_with_section_id(path, key)
                    .map_err(SpecYamlError::SectionId)?
            };
            match &node.element_node {
                None => {
                    // Scalar list item: the value is the item itself — or a
                    // `{headline?: …, codeSpec?: …, content: …}` mapping when
                    // it carries a stored headline and/or codeSpec (YRD3 +
                    // codespecs_mapping.md §9.2). The hand-rolled parser cannot
                    // distinguish a bare `key:` (null) from `key: {}`, so an
                    // empty mapping counts as "no value" here.
                    match value {
                        YamlValue::Seq(_) => {
                            return Err(yaml_format_err(format!(
                                "scalar list item `{}` at `{}` must hold a scalar",
                                key, path
                            )));
                        }
                        YamlValue::Map(m) => {
                            if !m.is_empty() {
                                self.load_scalar_with_meta(&item_path, key, m)?;
                            }
                            continue;
                        }
                        _ => {
                            self.doc.set_content(&item_path, &parsed_scalar_str(value));
                        }
                    }
                }
                Some(element) => {
                    let mapping = match value.as_map() {
                        Some(m) => m,
                        None => {
                            return Err(yaml_format_err(format!(
                                "list item `{}` at `{}` must hold a mapping (use `{{}}` for an empty item)",
                                key, path
                            )))
                        }
                    };
                    self.load_mapping(element, &item_path, mapping, full_child(full, key))?;
                }
            }
        }
        Ok(())
    }

    /// Loads a headline-/codeSpec-/units-extended scalar node (YRD3 +
    /// codespecs_mapping.md §9.2 + SOM §12.3 rule 6): a mapping holding only
    /// the literal keys `headline`, `codeSpec`, `units` and `content`.
    fn load_scalar_with_meta(
        &mut self,
        path: &str,
        key: &str,
        value: &YamlMap,
    ) -> Result<(), SpecYamlError> {
        for (name, v) in value.iter() {
            match name.as_str() {
                "headline" => {
                    let s = decoder_scalar_of(v, &format!("{} (headline)", path))?;
                    self.doc.set_headline(path, &s);
                }
                "codeSpec" => {
                    let s = decoder_scalar_of(v, &format!("{} (codeSpec)", path))?;
                    self.doc.set_code_spec(path, &s);
                }
                "units" => {
                    let s = decoder_scalar_of(v, &format!("{} (units)", path))?;
                    self.doc.set_units(path, &s);
                }
                "changes" => self.load_changes(v, path)?,
                "content" => {
                    let s = decoder_scalar_of(v, &format!("{}/content", path))?;
                    self.doc.set_content(path, &s);
                }
                _ => {
                    return Err(yaml_format_err(format!(
                        "scalar node `{}` at `{}` may only hold `headline`/`codeSpec`/`units`/`changes`/`content` keys when written as a mapping, found `{}`",
                        key, path, name
                    )));
                }
            }
        }
        Ok(())
    }
}

/// Reports whether `key` is an anonymous positional item key
/// (`^<member>-[0-9]+$`).
fn is_anonymous_item_key(member_name: &str, key: &str) -> bool {
    match key
        .strip_prefix(member_name)
        .and_then(|r| r.strip_prefix('-'))
    {
        Some(digits) => !digits.is_empty() && digits.bytes().all(|b| b.is_ascii_digit()),
        None => false,
    }
}

fn decoder_child_by_key(node: &SomMetaNode, key: &str) -> Option<std::rc::Rc<SomMetaNode>> {
    node.children.iter().find(|c| node_key(c) == key).cloned()
}

fn decoder_expected_keys(node: &SomMetaNode) -> Vec<String> {
    let mut out: Vec<String> = node
        .children
        .iter()
        .map(|c| format!("`{}`", node_key(c)))
        .collect();
    out.push("`content`".to_string());
    out.push("`headline`".to_string());
    out.push("`codeSpec`".to_string());
    out.push("`units`".to_string());
    out.push("`changes`".to_string());
    out
}

/// Coerces a parsed leaf value to the document's string store. The hand-rolled
/// parser yields an empty mapping for a bare `key:` (where a real YAML parser
/// yields null), so an *empty* mapping counts as the empty string; a populated
/// mapping or a sequence is still a structural error.
fn decoder_scalar_of(value: &YamlValue, where_: &str) -> Result<String, SpecYamlError> {
    match value {
        YamlValue::Seq(_) => Err(yaml_format_err(format!(
            "expected a scalar value at `{}`",
            where_
        ))),
        YamlValue::Map(m) => {
            if m.is_empty() {
                Ok(String::new())
            } else {
                Err(yaml_format_err(format!(
                    "expected a scalar value at `{}`",
                    where_
                )))
            }
        }
        _ => Ok(parsed_scalar_str(value)),
    }
}
