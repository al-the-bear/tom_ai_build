//! `spec_embedded` — embedded YAML sections as DocSpecs checks them (SOM
//! §11.3 rule 7; DocSpecs specification, *Embedded YAML*), a faithful port of
//! the checking half of the Dart `spec_embedded.dart`: a section type with
//! `format: yaml` and a `content:` block ([`SpecEmbeddedContent`]) holds one
//! fenced `yaml` block ([`find_embedded_yaml_block`]) whose value is read
//! into the JSON data model ([`parse_embedded_yaml`]) and checked against
//! its shape, its item key and its JSON Schema ([`check_embedded_yaml`]),
//! under the DocSpecs finding names: `embeddedMissing`, `embeddedParse`,
//! `embeddedSchema`, `embeddedDuplicateKey`, `embeddedSchemaNotFound`,
//! `embeddedSchemaUnsupported`, and the warning `embeddedComments`.
//!
//! The value is read as DocSpecs reads it: YAML 1.2 with the core schema,
//! aliases expanded, a date kept as the string written, a map key that is not
//! a string a parse finding. The data model is [`Json`] (mappings keep their
//! key order). The SOM API of embedded members (writing them canonically,
//! `setEmbedded`, the bound document) is not part of this port.

use std::collections::{BTreeMap, HashMap};

use crate::docspecs_validator::{
    DOCSPECS_RULE_EMBEDDED_COMMENTS, DOCSPECS_RULE_EMBEDDED_DUPLICATE_KEY,
    DOCSPECS_RULE_EMBEDDED_MISSING, DOCSPECS_RULE_EMBEDDED_PARSE, DOCSPECS_RULE_EMBEDDED_SCHEMA,
    DOCSPECS_RULE_EMBEDDED_SCHEMA_NOT_FOUND, DOCSPECS_RULE_EMBEDDED_SCHEMA_UNSUPPORTED,
};
use crate::json::Json;
use crate::spec_embedded_yaml::{read_yaml, YKind, YNode};
use crate::spec_json_schema::{
    dart_to_string, escape_pointer, SpecJsonSchemaChecker, SpecSchemaResolver,
};

/// What the YAML of an embedded section must be: the `content:` block of a
/// DocSpecs section type with `format: yaml`.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecEmbeddedContent {
    /// The content's media type, e.g.
    /// `application/vnd.tom.tomspecs.dependency-changes+yaml`.
    pub media_type: Option<String>,
    /// The JSON Schema the value satisfies: a `$id` or a path relative to the
    /// DocSpecs schema file; `None` when none is named.
    pub schema: Option<String>,
    /// The top level: `list`, `map` or `value` (any value, the default).
    pub shape: String,
    /// With `shape` `list`: the key whose value identifies an entry.
    pub item_key: Option<String>,
}

impl Default for SpecEmbeddedContent {
    fn default() -> Self {
        SpecEmbeddedContent {
            media_type: None,
            schema: None,
            shape: "value".to_string(),
            item_key: None,
        }
    }
}

impl SpecEmbeddedContent {
    /// The shapes a value's top level may take.
    pub const SHAPES: [&'static str; 3] = ["list", "map", "value"];

    /// The keys a DocSpecs `content:` block may hold.
    pub const DOCSPECS_KEYS: [&'static str; 4] = ["media-type", "schema", "shape", "item-key"];

    /// Reads the DocSpecs `content:` block `entries` (key, value as text;
    /// `None` for a value that is no string scalar, `Some("")` never stands
    /// for a missing one) of section type `type_name` (DocSpecs
    /// specification, *The `content:` block*).
    ///
    /// Refused, naming the type: an unknown key, a missing `media-type` or
    /// `schema`, a `shape` other than `list`, `map` or `value`, and an
    /// `item-key` without `shape: list`.
    pub fn from_docspecs(
        type_name: &str,
        entries: &[(String, Option<DocSpecsContentValue>)],
    ) -> Result<SpecEmbeddedContent, String> {
        let fail = |message: String| -> Result<SpecEmbeddedContent, String> {
            Err(format!(
                "Section type '{}': content: {}",
                type_name, message
            ))
        };
        let unknown: Vec<&str> = entries
            .iter()
            .map(|(k, _)| k.as_str())
            .filter(|k| !Self::DOCSPECS_KEYS.contains(k))
            .collect();
        if !unknown.is_empty() {
            return fail(format!(
                "unknown key{} {} (known: {})",
                if unknown.len() == 1 { "" } else { "s" },
                unknown
                    .iter()
                    .map(|k| format!("'{}'", k))
                    .collect::<Vec<_>>()
                    .join(", "),
                Self::DOCSPECS_KEYS.join(", ")
            ));
        }
        let get = |key: &str| -> Option<&DocSpecsContentValue> {
            entries
                .iter()
                .find(|(k, _)| k == key)
                .and_then(|(_, v)| v.as_ref())
        };
        let required = |key: &str| -> Result<String, String> {
            match get(key) {
                Some(DocSpecsContentValue::Str(s)) if !s.trim().is_empty() => {
                    Ok(s.trim().to_string())
                }
                _ => Err(format!(
                    "Section type '{}': content: '{}' is required and must be a string",
                    type_name, key
                )),
            }
        };
        let media_type = required("media-type")?;
        let schema = required("schema")?;
        let mut shape = "value".to_string();
        if let Some(v) = get("shape") {
            match v {
                DocSpecsContentValue::Str(s) if Self::SHAPES.contains(&s.as_str()) => {
                    shape = s.clone();
                }
                other => {
                    return fail(format!(
                        "shape '{}' is not one of list, map, value",
                        other.text()
                    ))
                }
            }
        }
        let mut item_key = None;
        if let Some(v) = get("item-key") {
            match v {
                DocSpecsContentValue::Str(s) if !s.trim().is_empty() => {
                    if shape != "list" {
                        return fail("'item-key' is allowed only with 'shape: list'".to_string());
                    }
                    item_key = Some(s.trim().to_string());
                }
                _ => return fail("'item-key' must be a string".to_string()),
            }
        }
        Ok(SpecEmbeddedContent {
            media_type: Some(media_type),
            schema: Some(schema),
            shape,
            item_key,
        })
    }

    /// The address of the list entry whose item key value is `key_value` in
    /// the section `section_id`: `<SECTION-ID>#<key value>` (`DEPCH#DEP-3`).
    pub fn entry_address(section_id: &str, key_value: &str) -> String {
        format!("{}#{}", section_id, key_value)
    }
}

/// A value of a DocSpecs `content:` block as the schema reader gives it: a
/// string, or another scalar or collection (shown by its text).
#[derive(Debug, Clone, PartialEq)]
pub enum DocSpecsContentValue {
    /// A string scalar.
    Str(String),
    /// Anything else, by the text it is shown by in a refusal.
    Other(String),
}

impl DocSpecsContentValue {
    fn text(&self) -> &str {
        match self {
            DocSpecsContentValue::Str(s) | DocSpecsContentValue::Other(s) => s,
        }
    }
}

// ---------------------------------------------------------------------------
// The fenced block of a section
// ---------------------------------------------------------------------------

/// The fenced `yaml` block of an embedded section's text: its content and the
/// line of its first content line; or why the text holds no single block.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecEmbeddedBlock {
    /// The YAML between the fences.
    pub content: String,
    /// The line (1-based, in the numbering the caller gave) of the content's
    /// first line.
    pub content_line: usize,
    /// Why there is no single block; `None` when there is one.
    pub problem: Option<String>,
}

impl SpecEmbeddedBlock {
    fn problem(message: String) -> SpecEmbeddedBlock {
        SpecEmbeddedBlock {
            content: String::new(),
            content_line: 0,
            problem: Some(message),
        }
    }
}

/// An opening fence `^ {0,3}(`{3,}|~{3,})\s*([^\s`]*)`: the fence and the
/// language.
fn opening_fence(line: &str) -> Option<(String, String)> {
    let chars: Vec<char> = line.chars().collect();
    let mut i = 0;
    while i < chars.len() && chars[i] == ' ' && i < 3 {
        i += 1;
    }
    let c = *chars.get(i)?;
    if c != '`' && c != '~' {
        return None;
    }
    let s = i;
    while i < chars.len() && chars[i] == c {
        i += 1;
    }
    if i - s < 3 {
        return None;
    }
    let fence: String = chars[s..i].iter().collect();
    while i < chars.len() && chars[i].is_whitespace() {
        i += 1;
    }
    let ls = i;
    while i < chars.len() && !chars[i].is_whitespace() && chars[i] != '`' {
        i += 1;
    }
    Some((fence, chars[ls..i].iter().collect()))
}

/// Whether `line` closes a block opened by `fence`:
/// `^ {0,3}<c>{len,}\s*$`.
fn closes(line: &str, fence: &str) -> bool {
    let c = fence.chars().next().unwrap_or('`');
    let n = fence.chars().count();
    let chars: Vec<char> = line.chars().collect();
    let mut i = 0;
    while i < chars.len() && chars[i] == ' ' && i < 3 {
        i += 1;
    }
    let s = i;
    while i < chars.len() && chars[i] == c {
        i += 1;
    }
    i - s >= n && chars[i..].iter().all(|ch| ch.is_whitespace())
}

/// The one fenced `yaml` block of an embedded section's text `lines` (the
/// DocSpecs specification, *Embedded YAML*: exactly one block whose language
/// is `yaml`, nothing beside it but blank lines), or why there is none.
/// `first_line` is the line number of `lines[0]`.
pub fn find_embedded_yaml_block<S: AsRef<str>>(
    lines: &[S],
    first_line: usize,
) -> SpecEmbeddedBlock {
    let mut blocks: Vec<(usize, usize, String)> = Vec::new();
    let mut i = 0;
    let mut outside = false;
    while i < lines.len() {
        let line = lines[i].as_ref();
        let (fence, language) = match opening_fence(line) {
            Some(m) => m,
            None => {
                if !line.trim().is_empty() {
                    outside = true;
                }
                i += 1;
                continue;
            }
        };
        let mut end = i + 1;
        while end < lines.len() && !closes(lines[end].as_ref(), &fence) {
            end += 1;
        }
        if end >= lines.len() {
            return SpecEmbeddedBlock::problem(format!(
                "the fenced block opened on line {} is never closed",
                first_line + i
            ));
        }
        blocks.push((i, end, language.to_lowercase()));
        i = end + 1;
    }
    let yaml_blocks: Vec<&(usize, usize, String)> =
        blocks.iter().filter(|b| b.2 == "yaml").collect();
    if yaml_blocks.is_empty() {
        return SpecEmbeddedBlock::problem("the section holds no fenced yaml block".to_string());
    }
    if yaml_blocks.len() > 1 {
        return SpecEmbeddedBlock::problem(format!(
            "the section holds {} fenced yaml blocks; it must hold exactly one",
            yaml_blocks.len()
        ));
    }
    if blocks.len() > 1 || outside {
        return SpecEmbeddedBlock::problem(
            "the section holds text beside its fenced yaml block; it must hold the block alone"
                .to_string(),
        );
    }
    let (start, end, _) = yaml_blocks[0];
    SpecEmbeddedBlock {
        content: lines[start + 1..*end]
            .iter()
            .map(|l| l.as_ref())
            .collect::<Vec<_>>()
            .join("\n"),
        content_line: first_line + start + 1,
        problem: None,
    }
}

// ---------------------------------------------------------------------------
// Parsing
// ---------------------------------------------------------------------------

/// An embedded YAML text read into the JSON data model.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecEmbeddedParse {
    /// The value: objects with string keys, arrays, strings, numbers,
    /// booleans and null. `Json::Null` too when `errors` is not empty.
    pub value: Json,
    /// The line (1-based, in the text) of each node, by its JSON Pointer
    /// (`""` the root, `/0/provider`).
    pub lines: BTreeMap<String, usize>,
    /// Why the text does not read: (message, 1-based line or `None`), in
    /// order. A message from the YAML reader itself is the reader's own and
    /// differs between runtimes; the line is the contract.
    pub errors: Vec<(String, Option<usize>)>,
    /// The line (1-based) of the first YAML comment, or `None`.
    pub comment_line: Option<usize>,
}

impl SpecEmbeddedParse {
    /// Whether the text reads.
    pub fn ok(&self) -> bool {
        self.errors.is_empty()
    }

    /// The line of the node at `pointer`, else of its nearest ancestor that
    /// has one.
    pub fn line_of(&self, pointer: &str) -> Option<usize> {
        let mut current = pointer;
        loop {
            if let Some(line) = self.lines.get(current) {
                return Some(*line);
            }
            if current.is_empty() {
                return None;
            }
            current = &current[..current.rfind('/').unwrap_or(0)];
        }
    }
}

/// The prefix of an `embeddedParse` message the YAML reader words.
pub const SPEC_EMBEDDED_PARSER_PREFIX: &str = "the YAML does not parse: ";

/// Reads the YAML `text` of an embedded value (YAML 1.2 core schema, aliases
/// expanded, dates kept as the string written). A map key that is not a
/// string is an error at its line.
pub fn parse_embedded_yaml(text: &str) -> SpecEmbeddedParse {
    let root = match read_yaml(text) {
        Ok(n) => n,
        Err((message, line)) => {
            return SpecEmbeddedParse {
                value: Json::Null,
                lines: BTreeMap::new(),
                errors: vec![(
                    format!("{}{}", SPEC_EMBEDDED_PARSER_PREFIX, message),
                    Some(line),
                )],
                comment_line: None,
            }
        }
    };
    let chars: Vec<char> = text.chars().collect();
    let mut cv = Converter {
        chars: &chars,
        scalar_spans: Vec::new(),
        errors: Vec::new(),
        lines: BTreeMap::new(),
    };
    let value = cv.convert(&root, "");
    if !cv.errors.is_empty() {
        return SpecEmbeddedParse {
            value: Json::Null,
            lines: cv.lines,
            errors: cv.errors,
            comment_line: None,
        };
    }
    let comment_line = first_comment_line(&chars, &cv.scalar_spans);
    SpecEmbeddedParse {
        value,
        lines: cv.lines,
        errors: Vec::new(),
        comment_line,
    }
}

struct Converter<'a> {
    chars: &'a [char],
    scalar_spans: Vec<(usize, usize)>,
    errors: Vec<(String, Option<usize>)>,
    lines: BTreeMap<String, usize>,
}

impl Converter<'_> {
    fn convert(&mut self, node: &YNode, pointer: &str) -> Json {
        self.lines.insert(pointer.to_string(), node.line);
        match &node.kind {
            YKind::Map(entries) => {
                let mut out: Vec<(String, Json)> = Vec::new();
                for (key, value) in entries {
                    let key_str = match &key.kind {
                        YKind::Scalar {
                            value: Json::Str(s),
                            start,
                            end,
                        } => {
                            self.scalar_spans.push((*start, *end));
                            Some(s.clone())
                        }
                        YKind::Scalar { start, end, .. } => {
                            self.scalar_spans.push((*start, *end));
                            None
                        }
                        _ => None,
                    };
                    let k = match key_str {
                        Some(k) => k,
                        None => {
                            self.errors.push((
                                format!("map key {} is not a string", self.span_text(key)),
                                Some(key.line),
                            ));
                            continue;
                        }
                    };
                    let child = format!("{}/{}", pointer, escape_pointer(&k));
                    let v = self.convert(value, &child);
                    match out.iter_mut().find(|(e, _)| *e == k) {
                        Some(slot) => slot.1 = v,
                        None => out.push((k, v)),
                    }
                }
                Json::Object(out)
            }
            YKind::Seq(items) => Json::Array(
                items
                    .iter()
                    .enumerate()
                    .map(|(i, item)| self.convert(item, &format!("{}/{}", pointer, i)))
                    .collect(),
            ),
            YKind::Scalar { value, start, end } => {
                self.scalar_spans.push((*start, *end));
                value.clone()
            }
        }
    }

    /// The text a key node is shown by in a finding: its source, trimmed.
    fn span_text(&self, node: &YNode) -> String {
        match &node.kind {
            YKind::Scalar { start, end, .. } => self.chars[*start..*end]
                .iter()
                .collect::<String>()
                .trim()
                .to_string(),
            _ => {
                let v = self_value(node);
                dart_to_string(&v)
            }
        }
    }
}

/// A node's value as a plain JSON tree (keys shown by their text), for the
/// text of a key that is a collection.
fn self_value(node: &YNode) -> Json {
    match &node.kind {
        YKind::Scalar { value, .. } => value.clone(),
        YKind::Seq(items) => Json::Array(items.iter().map(self_value).collect()),
        YKind::Map(entries) => Json::Object(
            entries
                .iter()
                .map(|(k, v)| (dart_to_string(&self_value(k)), self_value(v)))
                .collect(),
        ),
    }
}

/// The 1-based line of the first comment in `content`: a `#` at the start of
/// a line or after a space or tab that lies inside no scalar.
fn first_comment_line(chars: &[char], scalar_spans: &[(usize, usize)]) -> Option<usize> {
    let mut line = 1;
    for (at, c) in chars.iter().enumerate() {
        if *c == '\n' {
            line += 1;
            continue;
        }
        if *c != '#' {
            continue;
        }
        if at > 0 && chars[at - 1] != ' ' && chars[at - 1] != '\t' && chars[at - 1] != '\n' {
            continue;
        }
        if !scalar_spans.iter().any(|(s, e)| at >= *s && at < *e) {
            return Some(line);
        }
    }
    None
}

// ---------------------------------------------------------------------------
// Checking
// ---------------------------------------------------------------------------

/// One finding of an embedded value: its `code` (one of the
/// `DOCSPECS_RULE_EMBEDDED_*` names), its `message` and the `line` it
/// concerns (in the numbering the check was given), when known.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecEmbeddedFinding {
    /// The finding's code, e.g. `embeddedSchema`.
    pub code: &'static str,
    /// What is wrong. For `embeddedParse` from the YAML reader the text after
    /// [`SPEC_EMBEDDED_PARSER_PREFIX`] is the reader's own.
    pub message: String,
    /// The line it concerns, or `None` (the section as a whole).
    pub line: Option<usize>,
}

impl SpecEmbeddedFinding {
    fn new(code: &'static str, message: String, line: Option<usize>) -> SpecEmbeddedFinding {
        SpecEmbeddedFinding {
            code,
            message,
            line,
        }
    }

    /// Whether it is a warning: only `embeddedComments` is.
    pub fn is_warning(&self) -> bool {
        self.code == DOCSPECS_RULE_EMBEDDED_COMMENTS
    }
}

impl std::fmt::Display for SpecEmbeddedFinding {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self.line {
            Some(l) => write!(f, "[{}] line {}: {}", self.code, l, self.message),
            None => write!(f, "[{}]: {}", self.code, self.message),
        }
    }
}

/// The findings of an embedded YAML `text` (the content of its fenced block,
/// whose first line is line `first_line`) of a section defined by `content`
/// in the section `section_id` — the DocSpecs checks, in this order: the
/// parse (`embeddedParse`, and nothing else then), the comments
/// (`embeddedComments`), then [`check_embedded_value`].
pub fn check_embedded_yaml(
    text: &str,
    content: &SpecEmbeddedContent,
    resolver: &SpecSchemaResolver,
    section_id: &str,
    first_line: usize,
) -> Vec<SpecEmbeddedFinding> {
    let doc = |yaml_line: Option<usize>| yaml_line.map(|l| first_line + l - 1);
    let parsed = parse_embedded_yaml(text);
    if !parsed.ok() {
        return parsed
            .errors
            .iter()
            .map(|(m, l)| {
                SpecEmbeddedFinding::new(DOCSPECS_RULE_EMBEDDED_PARSE, m.clone(), doc(*l))
            })
            .collect();
    }
    let mut findings = Vec::new();
    if let Some(l) = parsed.comment_line {
        findings.push(SpecEmbeddedFinding::new(
            DOCSPECS_RULE_EMBEDDED_COMMENTS,
            "the YAML block holds comments, which a canonical write drops; a remark belongs in \
             a notes field"
                .to_string(),
            doc(Some(l)),
        ));
    }
    findings.extend(check_embedded_value(
        &parsed.value,
        content,
        resolver,
        section_id,
        &|pointer: &str| doc(parsed.line_of(pointer)),
    ));
    findings
}

/// The findings of a parsed embedded `value`, in this order: the shape (an
/// `embeddedSchema` at `$`), the item key (`embeddedDuplicateKey`: an entry
/// without the key, a key value that repeats — reported at the repeat), then
/// the schema — `embeddedSchemaNotFound` when it or a schema it `$ref`s is
/// not found, else each unsupported keyword met
/// (`embeddedSchemaUnsupported`) and each error (`embeddedSchema`,
/// `<JSON path>: <message>`). `line_of` maps a JSON Pointer to its line.
pub fn check_embedded_value(
    value: &Json,
    content: &SpecEmbeddedContent,
    resolver: &SpecSchemaResolver,
    section_id: &str,
    line_of: &dyn Fn(&str) -> Option<usize>,
) -> Vec<SpecEmbeddedFinding> {
    let mut findings = Vec::new();
    let fits = match content.shape.as_str() {
        "list" => matches!(value, Json::Array(_)),
        "map" => matches!(value, Json::Object(_)),
        _ => true,
    };
    if !fits {
        findings.push(SpecEmbeddedFinding::new(
            DOCSPECS_RULE_EMBEDDED_SCHEMA,
            format!(
                "$: the value must be a {} (shape: {}), not {}",
                content.shape,
                content.shape,
                json_type_article(value)
            ),
            line_of(""),
        ));
    }

    if let (Some(item_key), Json::Array(items)) = (&content.item_key, value) {
        let mut seen: HashMap<String, Option<usize>> = HashMap::new();
        for (i, entry) in items.iter().enumerate() {
            let entry_line = line_of(&format!("/{}", i));
            let key_value = match entry {
                Json::Object(_) => entry.get(item_key),
                _ => None,
            };
            let key_value = match key_value {
                Some(v) => key_string(v),
                None => {
                    findings.push(SpecEmbeddedFinding::new(
                        DOCSPECS_RULE_EMBEDDED_DUPLICATE_KEY,
                        format!("$[{}]: the entry has no {}", i, item_key),
                        entry_line,
                    ));
                    continue;
                }
            };
            match seen.get(&key_value) {
                Some(first) => findings.push(SpecEmbeddedFinding::new(
                    DOCSPECS_RULE_EMBEDDED_DUPLICATE_KEY,
                    format!(
                        "{}: {} {} repeats{}",
                        SpecEmbeddedContent::entry_address(section_id, &key_value),
                        item_key,
                        key_value,
                        lines_text(*first, entry_line)
                    ),
                    entry_line,
                )),
                None => {
                    seen.insert(key_value, entry_line);
                }
            }
        }
    }

    let name = match &content.schema {
        Some(n) => n,
        None => {
            findings.push(SpecEmbeddedFinding::new(
                DOCSPECS_RULE_EMBEDDED_SCHEMA_NOT_FOUND,
                "the member names no schema".to_string(),
                None,
            ));
            return findings;
        }
    };
    let root = match resolver.resolve(name) {
        Some(r) => r,
        None => {
            findings.push(SpecEmbeddedFinding::new(
                DOCSPECS_RULE_EMBEDDED_SCHEMA_NOT_FOUND,
                format!(
                    "the schema {} is neither a readable path nor a known $id",
                    name
                ),
                None,
            ));
            return findings;
        }
    };
    let mut checker = SpecJsonSchemaChecker::new(resolver);
    if let Some(missing) = checker.missing_reference(&root, name) {
        findings.push(SpecEmbeddedFinding::new(
            DOCSPECS_RULE_EMBEDDED_SCHEMA_NOT_FOUND,
            missing,
            None,
        ));
        return findings;
    }
    let result = checker.check(value, &root, name);
    for u in &result.unsupported {
        findings.push(SpecEmbeddedFinding::new(
            DOCSPECS_RULE_EMBEDDED_SCHEMA_UNSUPPORTED,
            u.message(),
            None,
        ));
    }
    for e in &result.errors {
        findings.push(SpecEmbeddedFinding::new(
            DOCSPECS_RULE_EMBEDDED_SCHEMA,
            format!("{}: {}", e.path, e.message),
            line_of(&e.pointer),
        ));
    }
    findings
}

/// ` (lines A and B)` naming the lines of a repeated key, `?` for one not
/// known; empty when neither is.
fn lines_text(first: Option<usize>, second: Option<usize>) -> String {
    if first.is_none() && second.is_none() {
        return String::new();
    }
    let show = |l: Option<usize>| l.map(|n| n.to_string()).unwrap_or_else(|| "?".to_string());
    format!(" (lines {} and {})", show(first), show(second))
}

/// An item key value as the address and the messages write it: a string as
/// it is, any other value as Dart prints it.
fn key_string(v: &Json) -> String {
    match v {
        Json::Float(f) if f.is_nan() => ".nan".to_string(),
        Json::Float(f) if f.is_infinite() => if *f > 0.0 { ".inf" } else { "-.inf" }.to_string(),
        other => dart_to_string(other),
    }
}

fn json_type_article(value: &Json) -> &'static str {
    match value {
        Json::Null => "null",
        Json::Array(_) => "a list",
        Json::Object(_) => "a map",
        Json::Str(_) => "a string",
        Json::Bool(_) => "a boolean",
        Json::Int(_) | Json::Float(_) => "a number",
    }
}

/// The findings of an embedded section's body `lines` (its first line is
/// line `first_line` of the document): `embeddedMissing` when it holds no
/// single fenced `yaml` block, else [`check_embedded_yaml`] of the block,
/// each finding's line in the document's numbering.
pub fn check_embedded_section<S: AsRef<str>>(
    lines: &[S],
    first_line: usize,
    content: &SpecEmbeddedContent,
    resolver: &SpecSchemaResolver,
    section_id: &str,
) -> Vec<SpecEmbeddedFinding> {
    let block = find_embedded_yaml_block(lines, first_line);
    if let Some(problem) = block.problem {
        return vec![SpecEmbeddedFinding::new(
            DOCSPECS_RULE_EMBEDDED_MISSING,
            problem,
            None,
        )];
    }
    check_embedded_yaml(
        &block.content,
        content,
        resolver,
        section_id,
        block.content_line,
    )
}
