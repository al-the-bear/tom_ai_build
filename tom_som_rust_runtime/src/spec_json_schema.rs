//! `spec_json_schema` — the JSON Schemas of embedded sections (SOM §11.3
//! rule 7), a faithful port of the Dart `spec_json_schema.dart`: where a
//! schema is found ([`SpecSchemaResolver`]) and a checker of the keywords the
//! bundled schemas use ([`SpecJsonSchemaChecker`]).
//!
//! No dependency: the checker is hand-written, as in every runtime, so the
//! conformance cases (`embedded_cases.json`) decide all of them.
//!
//! **Versions.** A schema's version is part of its `$id`
//! (`…/schemas/<id>/<version>/<id>.schema.json`), so an older or newer
//! version of a schema is simply another `$id`: it is resolved like any
//! other, and found when an override folder or the bundled copies hold it.
//!
//! **Bundled copies.** The runtime bundles copies of the published schemas
//! the model names ([`SPEC_BUNDLED_JSON_SCHEMAS`]: the dependency changes, the
//! todo record and the change report); an override folder holding a copy of a
//! `$id` wins over the bundled one.
//!
//! **Patterns.** `pattern` is matched by the crate's own backtracking matcher
//! (the one behind the DocSpecs pattern checks): literals, `.`, classes with
//! `\d\w\s`, anchors, greedy quantifiers, groups and alternation. A pattern
//! outside that subset (a lookahead, a back-reference, a lazy quantifier) is
//! reported as the unsupported keyword `pattern`, as Dart reports a pattern
//! its engine cannot read: the `todo` and `dependency-change` schemas 1.0 to
//! 1.3 carry the todo id pattern with a lookahead and are reported so; 1.4
//! writes it without one and is checked.

use std::cell::RefCell;
use std::collections::{HashMap, HashSet};
use std::rc::Rc;

use crate::docspecs_validator::dv_regex_search;
use crate::json::{encode_str, Json};
use crate::spec_bundled_schemas::SPEC_BUNDLED_JSON_SCHEMAS;
use crate::spec_document_yaml::format_yaml_float;

/// A JSON Schema [`SpecSchemaResolver`] found.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecResolvedSchema {
    /// The decoded schema: a JSON object or a boolean schema.
    pub schema: Json,
    /// The URI the schema is known by: its `$id` (without a fragment), else
    /// the `file:` URI of the file it was read from. A `$ref` in it resolves
    /// against this URI.
    pub uri: String,
    /// Where it was found: `override` (an override folder), `bundled` (the
    /// bundled copies) or `path` (a file named by path).
    pub source: String,
    /// The file it was read from; `None` for a bundled copy.
    pub file: Option<String>,
}

/// Finds the JSON Schemas of embedded sections. It never reads from the
/// network.
///
/// A `schema` value is resolved as follows:
///
/// 1. **A `$id`** (a value with a URI scheme of two or more letters,
///    [`SpecSchemaResolver::is_schema_id`]) is looked up, the first match
///    winning: in each of [`override_dirs`](Self::override_dirs), in order,
///    the published layout `<dir>/<id>/<version>/<id>.schema.json` (the
///    file matches only when its own `$id` is the one asked for); then in
///    the [`bundled`](Self::bundled) copies, by `$id`. A `file:` URI is read
///    from its file.
/// 2. **A path** is read relative to [`base_dir`](Self::base_dir) (the
///    DocSpecs schema file's folder; the current folder when none is given).
///
/// A `$ref` to another schema resolves through the same lookup.
#[derive(Debug)]
pub struct SpecSchemaResolver {
    /// The folders searched for a `$id` before the bundled copies, in order.
    pub override_dirs: Vec<String>,
    /// The folder a relative schema path is read from; `None` reads it from
    /// the current folder.
    pub base_dir: Option<String>,
    /// The bundled copies, `$id` → JSON text. By default the copies bundled
    /// with the runtime ([`SPEC_BUNDLED_JSON_SCHEMAS`]).
    pub bundled: HashMap<String, String>,
    cache: RefCell<HashMap<String, Option<SpecResolvedSchema>>>,
}

impl Default for SpecSchemaResolver {
    /// A resolver without override folders, reading relative paths from the
    /// current folder, over the bundled copies.
    fn default() -> SpecSchemaResolver {
        SpecSchemaResolver::new(Vec::new(), None)
    }
}

impl Clone for SpecSchemaResolver {
    fn clone(&self) -> SpecSchemaResolver {
        SpecSchemaResolver {
            override_dirs: self.override_dirs.clone(),
            base_dir: self.base_dir.clone(),
            bundled: self.bundled.clone(),
            cache: RefCell::new(self.cache.borrow().clone()),
        }
    }
}

/// The copies bundled with the runtime, `$id` → JSON text.
pub fn spec_bundled_json_schemas() -> HashMap<String, String> {
    SPEC_BUNDLED_JSON_SCHEMAS
        .iter()
        .map(|(id, text)| (id.to_string(), text.to_string()))
        .collect()
}

impl SpecSchemaResolver {
    /// Creates a resolver searching `override_dirs` and reading relative
    /// paths from `base_dir`, over the copies bundled with the runtime
    /// ([`spec_bundled_json_schemas`]; [`Self::with_bundled`] with an empty
    /// map for none).
    pub fn new(override_dirs: Vec<String>, base_dir: Option<String>) -> SpecSchemaResolver {
        SpecSchemaResolver {
            override_dirs,
            base_dir,
            bundled: spec_bundled_json_schemas(),
            cache: RefCell::new(HashMap::new()),
        }
    }

    /// The same resolver with the bundled copies `bundled` (`$id` → JSON
    /// text; empty: none).
    pub fn with_bundled(mut self, bundled: HashMap<String, String>) -> SpecSchemaResolver {
        self.bundled = bundled;
        self.cache.borrow_mut().clear();
        self
    }

    /// Whether a `schema` value is a `$id`: a URI with a scheme of two or
    /// more letters (so a Windows drive letter `C:` stays a path).
    pub fn is_schema_id(value: &str) -> bool {
        let chars: Vec<char> = value.chars().collect();
        if chars.is_empty() || !chars[0].is_ascii_alphabetic() {
            return false;
        }
        let mut i = 1;
        while i < chars.len()
            && (chars[i].is_ascii_alphanumeric() || matches!(chars[i], '+' | '.' | '-'))
        {
            i += 1;
        }
        i >= 2 && i < chars.len() && chars[i] == ':'
    }

    /// The path below an override folder of the schema `id`: its last three
    /// path segments, `<id>/<version>/<id>.schema.json`. `None` when the
    /// `$id` does not end that way.
    pub fn override_relative_path(id: &str) -> Option<String> {
        let uri = SpecUri::parse(&Self::without_fragment(id));
        let segments: Vec<String> = uri
            .path
            .split('/')
            .filter(|s| !s.is_empty())
            .map(percent_decode)
            .collect();
        if segments.len() < 3 {
            return None;
        }
        let last = &segments[segments.len() - 3..];
        if last[2] != format!("{}.schema.json", last[0]) {
            return None;
        }
        Some(last.join("/"))
    }

    /// `uri` without its fragment.
    pub fn without_fragment(uri: &str) -> String {
        match uri.find('#') {
            Some(hash) => uri[..hash].to_string(),
            None => uri.to_string(),
        }
    }

    /// Resolves a `schema` value: a `$id` by [`Self::lookup_id`], a path by
    /// reading the file. `None` when it is neither a readable path nor a
    /// known `$id`.
    pub fn resolve(&self, schema_value: &str) -> Option<SpecResolvedSchema> {
        let value = schema_value.trim();
        if Self::is_schema_id(value) {
            let uri = SpecUri::parse(value);
            if uri.scheme.as_deref() == Some("file") {
                return self.read_file(&uri.to_file_path(), "path");
            }
            return self.lookup_id(value);
        }
        let base = match &self.base_dir {
            Some(b) => b.clone(),
            None => current_dir(),
        };
        let path = if value.starts_with('/') {
            value.to_string()
        } else {
            format!("{}/{}", base, value)
        };
        self.read_file(&path, "path")
    }

    /// The schema whose `$id` is `id` (a fragment is ignored), from the
    /// override folders or the bundled copies; `None` when none holds it.
    pub fn lookup_id(&self, id: &str) -> Option<SpecResolvedSchema> {
        let key = Self::without_fragment(id);
        let cache_key = format!("id:{}", key);
        if let Some(hit) = self.cache.borrow().get(&cache_key) {
            return hit.clone();
        }
        let result = self.lookup_id_uncached(&key);
        self.cache.borrow_mut().insert(cache_key, result.clone());
        result
    }

    fn lookup_id_uncached(&self, id: &str) -> Option<SpecResolvedSchema> {
        if let Some(relative) = Self::override_relative_path(id) {
            for dir in &self.override_dirs {
                let found = self.read_file(&format!("{}/{}", dir, relative), "override");
                if let Some(f) = &found {
                    if let Some(Json::Str(own)) = f.schema.get("$id") {
                        if Self::without_fragment(own) == id {
                            return found;
                        }
                    }
                }
            }
        }
        let text = self.bundled.get(id)?;
        let decoded = decode_schema(text)?;
        Some(SpecResolvedSchema {
            schema: decoded,
            uri: id.to_string(),
            source: "bundled".to_string(),
            file: None,
        })
    }

    /// The schema in the file `path`, known by its `$id` when it has one,
    /// else by the file's URI; `None` when the file is missing or holds no
    /// JSON object or boolean.
    pub fn read_file(&self, path: &str, source: &str) -> Option<SpecResolvedSchema> {
        let absolute = if path.starts_with('/') {
            path.to_string()
        } else {
            format!("{}/{}", current_dir(), path)
        };
        let key = format!("file:{}:{}", source, absolute);
        if let Some(hit) = self.cache.borrow().get(&key) {
            return hit.clone();
        }
        let result = std::fs::read_to_string(&absolute)
            .ok()
            .and_then(|text| decode_schema(&text))
            .map(|decoded| {
                let uri = match decoded.get("$id") {
                    Some(Json::Str(id)) => Self::without_fragment(id),
                    _ => file_uri(&absolute),
                };
                SpecResolvedSchema {
                    schema: decoded,
                    uri,
                    source: source.to_string(),
                    file: Some(absolute.clone()),
                }
            });
        self.cache.borrow_mut().insert(key, result.clone());
        result
    }
}

fn current_dir() -> String {
    std::env::current_dir()
        .map(|p| p.to_string_lossy().into_owned())
        .unwrap_or_else(|_| ".".to_string())
}

fn decode_schema(text: &str) -> Option<Json> {
    match Json::parse(text) {
        Ok(v @ Json::Object(_)) | Ok(v @ Json::Bool(_)) => Some(v),
        _ => None,
    }
}

/// One schema error: the instance's JSON Pointer (`pointer`, `""` the root,
/// `/0/provider`), its JSON path (`path`, `$`, `$[0].provider`) and the
/// message.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecJsonSchemaError {
    /// The JSON Pointer of the instance node the error is about.
    pub pointer: String,
    /// The DocSpecs JSON path of the same node ([`spec_json_path`]).
    pub path: String,
    /// What is wrong, in the checker's words.
    pub message: String,
}

/// A schema keyword the checker met but does not support. Reported, never
/// silently ignored (`embeddedSchemaUnsupported`).
#[derive(Debug, Clone, PartialEq)]
pub struct SpecJsonSchemaUnsupported {
    /// The keyword (`patternProperties`), or `format: <name>`, or `items` for
    /// the array form of `items`, or `pattern` for a pattern the matcher
    /// cannot read.
    pub keyword: String,
    /// Where it stands: the schema it was reached by (the value named, else
    /// its `$id`), `#`, and the JSON Pointer into that schema.
    pub location: String,
}

impl SpecJsonSchemaUnsupported {
    /// The finding's message.
    pub fn message(&self) -> String {
        format!(
            "the schema keyword \"{}\" is not supported (at {})",
            self.keyword, self.location
        )
    }
}

/// The result of [`SpecJsonSchemaChecker::check`].
#[derive(Debug, Clone, PartialEq, Default)]
pub struct SpecJsonSchemaResult {
    /// The schema errors, in the checker's order.
    pub errors: Vec<SpecJsonSchemaError>,
    /// The unsupported keywords met, in the order met, each once.
    pub unsupported: Vec<SpecJsonSchemaUnsupported>,
}

impl SpecJsonSchemaResult {
    /// Whether the value passed (unsupported keywords aside).
    pub fn passed(&self) -> bool {
        self.errors.is_empty()
    }
}

/// One schema document: its root, the URI its `$ref`s resolve against, the
/// name it is shown by in a finding, and whether it is draft-07.
#[derive(Debug)]
struct Resource {
    root: Json,
    uri: String,
    display: String,
    draft07: bool,
}

impl Resource {
    fn new(root: Json, uri: String, display: String) -> Resource {
        let draft07 = matches!(&root, Json::Object(_))
            && dart_to_string(root.get("$schema").unwrap_or(&Json::Null)).contains("draft-07");
        Resource {
            root,
            uri,
            display,
            draft07,
        }
    }
}

/// One schema as the checker walks it: the resource it belongs to and the
/// node at a JSON Pointer of that resource.
#[derive(Debug, Clone)]
struct Loc {
    res: Rc<Resource>,
    node: Json,
    pointer: String,
}

impl Loc {
    fn at(&self, key: &str, node: &Json) -> Loc {
        Loc {
            res: self.res.clone(),
            node: node.clone(),
            pointer: format!("{}/{}", self.pointer, escape_pointer(key)),
        }
    }
}

/// The keywords the checker evaluates.
pub const SPEC_JSON_SCHEMA_SUPPORTED_KEYWORDS: [&str; 24] = [
    "$ref",
    "type",
    "enum",
    "const",
    "minLength",
    "pattern",
    "format",
    "minimum",
    "maximum",
    "minItems",
    "uniqueItems",
    "items",
    "contains",
    "required",
    "minProperties",
    "properties",
    "additionalProperties",
    "propertyNames",
    "allOf",
    "anyOf",
    "oneOf",
    "if",
    "then",
    "else",
];

/// The annotation keywords, ignored by design. `contentMediaType`
/// `text/markdown` marks a prose field, which takes release change marks
/// (SOM §11.9.3).
pub const SPEC_JSON_SCHEMA_ANNOTATION_KEYWORDS: [&str; 9] = [
    "$schema",
    "$id",
    "title",
    "description",
    "$defs",
    "default",
    "examples",
    "$comment",
    "contentMediaType",
];

/// The formats `format` checks.
pub const SPEC_JSON_SCHEMA_SUPPORTED_FORMATS: [&str; 2] = ["date", "uri"];

/// Checks a JSON value against a JSON Schema, supporting exactly the
/// keywords the bundled schemas use:
///
/// - applicators and references: `$ref` (within a schema, `#/…` JSON
///   Pointers, and to another schema by `$id` or path, with a fragment),
///   `allOf`, `anyOf`, `oneOf`, `if` / `then` / `else`, `properties`,
///   `additionalProperties` (boolean or schema), `propertyNames`, `items` (a
///   schema), `contains`;
/// - assertions: `type` (a name or a list; `integer` is a number without a
///   fraction), `enum`, `const`, `minLength` (Unicode code points),
///   `pattern` (searched anywhere in the string), `format` (`date`:
///   `YYYY-MM-DD`, a real calendar date; `uri`: a scheme, `:`, and no
///   whitespace), `minimum`, `maximum`, `minItems`, `uniqueItems`,
///   `minProperties`, `required`;
/// - annotations, ignored by design ([`SPEC_JSON_SCHEMA_ANNOTATION_KEYWORDS`]).
///
/// Every other keyword is reported as unsupported where the check meets it,
/// and so is another `format` and the array form of `items`. A schema whose
/// `$schema` names draft-07 reads a `$ref` as replacing its siblings; every
/// other schema applies them beside it (2020-12).
///
/// **The order of the errors** is part of the cross-runtime contract. At one
/// schema: `$ref`; `type`; `enum`; `const`; for a string `minLength`,
/// `pattern`, `format`; for a number `minimum`, `maximum`; for an array
/// `minItems`, `uniqueItems`, `items` (item by item), `contains`; for an
/// object `required` (in the schema's order), `minProperties`, then each of
/// the value's keys in the value's order — its `properties` schema, else
/// `additionalProperties` — then `propertyNames` key by key; then `allOf`
/// member by member, `anyOf`, `oneOf`, `if` / `then` / `else`. `anyOf` and
/// `oneOf` report one error of their own, never their branches' errors.
pub struct SpecJsonSchemaChecker<'r> {
    resolver: &'r SpecSchemaResolver,
    resources: HashMap<String, Option<Rc<Resource>>>,
    unsupported: Vec<SpecJsonSchemaUnsupported>,
    unsupported_seen: HashSet<String>,
}

impl<'r> SpecJsonSchemaChecker<'r> {
    /// Creates a checker that follows `$ref`s through `resolver`.
    pub fn new(resolver: &'r SpecSchemaResolver) -> SpecJsonSchemaChecker<'r> {
        SpecJsonSchemaChecker {
            resolver,
            resources: HashMap::new(),
            unsupported: Vec::new(),
            unsupported_seen: HashSet::new(),
        }
    }

    /// The first `$ref` reachable from `root` (transitively, through the
    /// other schemas it names) that resolves to no schema, as a message
    /// naming it; `None` when every one resolves. `name` is the `schema`
    /// value `root` was found by.
    pub fn missing_reference(&mut self, root: &SpecResolvedSchema, name: &str) -> Option<String> {
        let start = self.resource(root, name);
        let mut pending: Vec<Rc<Resource>> = vec![start.clone()];
        let mut seen: HashSet<String> = HashSet::new();
        seen.insert(start.uri.clone());
        while !pending.is_empty() {
            let res = pending.remove(0);
            let mut refs = Vec::new();
            references(&res.root, &mut refs);
            for r in refs {
                match self.resolve_ref(&res, &r) {
                    None => {
                        return Some(format!(
                            "the schema {} refers to {}, which is neither a readable path nor a \
                             known $id",
                            name, r
                        ))
                    }
                    Some(target) => {
                        if seen.insert(target.res.uri.clone()) {
                            pending.push(target.res.clone());
                        }
                    }
                }
            }
        }
        None
    }

    /// Checks `instance` against `root` (found by the `schema` value `name`).
    pub fn check(
        &mut self,
        instance: &Json,
        root: &SpecResolvedSchema,
        name: &str,
    ) -> SpecJsonSchemaResult {
        self.unsupported.clear();
        self.unsupported_seen.clear();
        let res = self.resource(root, name);
        let mut errors = Vec::new();
        let loc = Loc {
            node: res.root.clone(),
            res,
            pointer: String::new(),
        };
        self.validate(&loc, instance, "", instance, &mut errors);
        SpecJsonSchemaResult {
            errors,
            unsupported: self.unsupported.clone(),
        }
    }

    fn resource(&mut self, schema: &SpecResolvedSchema, name: &str) -> Rc<Resource> {
        let key = format!("root:{}", schema.uri);
        if let Some(Some(r)) = self.resources.get(&key) {
            return r.clone();
        }
        let r = Rc::new(Resource::new(
            schema.schema.clone(),
            schema.uri.clone(),
            name.to_string(),
        ));
        self.resources.insert(key, Some(r.clone()));
        r
    }

    /// The schema a `$ref` `r` in `from` names, or `None` when its document
    /// or its fragment resolves to nothing (or the fragment is an anchor).
    fn resolve_ref(&mut self, from: &Rc<Resource>, r: &str) -> Option<Loc> {
        let (doc_part, fragment) = match r.find('#') {
            Some(h) => (&r[..h], &r[h + 1..]),
            None => (r, ""),
        };
        let res: Rc<Resource> = if doc_part.is_empty() {
            from.clone()
        } else {
            let base = SpecUri::parse(&from.uri);
            let target = SpecUri::parse(doc_part);
            let absolute = SpecSchemaResolver::without_fragment(&base.resolve(&target).to_string());
            if !self.resources.contains_key(&absolute) {
                let uri = SpecUri::parse(&absolute);
                let found = if uri.scheme.as_deref() == Some("file") {
                    self.resolver.read_file(&uri.to_file_path(), "path")
                } else {
                    self.resolver.lookup_id(&absolute)
                };
                let entry =
                    found.map(|f| Rc::new(Resource::new(f.schema, f.uri, absolute.clone())));
                self.resources.insert(absolute.clone(), entry);
            }
            self.resources.get(&absolute).cloned().flatten()?
        };
        if fragment.is_empty() {
            return Some(Loc {
                node: res.root.clone(),
                res,
                pointer: String::new(),
            });
        }
        let rest = fragment.strip_prefix('/')?;
        let mut node: &Json = &res.root;
        let mut pointer = String::new();
        for raw in rest.split('/') {
            let key = percent_decode(&raw.replace("~1", "/").replace("~0", "~"));
            pointer = format!("{}/{}", pointer, escape_pointer(&key));
            match node {
                Json::Object(_) if node.get(&key).is_some() => {
                    node = node.get(&key).unwrap();
                }
                Json::Array(items) if dart_int_parse(&key).is_some() => {
                    let i = dart_int_parse(&key).unwrap();
                    if i < 0 || i as usize >= items.len() {
                        return None;
                    }
                    node = &items[i as usize];
                }
                _ => return None,
            }
        }
        let node = node.clone();
        Some(Loc { res, node, pointer })
    }

    fn unsupported_at(&mut self, loc: &Loc, keyword: &str) {
        let location = format!("{}#{}", loc.res.display, loc.pointer);
        if self
            .unsupported_seen
            .insert(format!("{} {}", location, keyword))
        {
            self.unsupported.push(SpecJsonSchemaUnsupported {
                keyword: keyword.to_string(),
                location,
            });
        }
    }

    /// Whether `instance` passes `loc` (errors discarded).
    fn passes(&mut self, loc: &Loc, instance: &Json, pointer: &str, root: &Json) -> bool {
        let mut errors = Vec::new();
        self.validate(loc, instance, pointer, root, &mut errors);
        errors.is_empty()
    }

    fn validate(
        &mut self,
        loc: &Loc,
        instance: &Json,
        pointer: &str,
        root: &Json,
        errors: &mut Vec<SpecJsonSchemaError>,
    ) {
        let error = |errors: &mut Vec<SpecJsonSchemaError>, message: String, at: Option<&str>| {
            let p = at.unwrap_or(pointer).to_string();
            errors.push(SpecJsonSchemaError {
                path: spec_json_path(&p, root),
                pointer: p,
                message,
            });
        };
        let schema = &loc.node;
        if let Json::Bool(b) = schema {
            if !b {
                error(
                    errors,
                    "No value is allowed by this false schema.".to_string(),
                    None,
                );
            }
            return;
        }
        let pairs = match schema {
            Json::Object(p) => p,
            _ => return,
        };

        let r = schema.get("$ref").and_then(|v| v.as_str());
        let ref_only = r.is_some() && loc.res.draft07;
        if !ref_only {
            for (k, _) in pairs {
                if !SPEC_JSON_SCHEMA_SUPPORTED_KEYWORDS.contains(&k.as_str())
                    && !SPEC_JSON_SCHEMA_ANNOTATION_KEYWORDS.contains(&k.as_str())
                {
                    self.unsupported_at(loc, k);
                }
            }
        }
        if let Some(r) = r {
            let res = loc.res.clone();
            if let Some(target) = self.resolve_ref(&res, r) {
                self.validate(&target, instance, pointer, root, errors);
            }
            if ref_only {
                return;
            }
        }

        // type
        if let Some(t) = schema.get("type") {
            if !matches!(t, Json::Null) {
                let types: Vec<String> = match t {
                    Json::Array(items) => items.iter().map(dart_to_string).collect(),
                    other => vec![dart_to_string(other)],
                };
                if !types.iter().any(|t| is_type(instance, t)) {
                    error(
                        errors,
                        format!(
                            "Expected {}; received {}.",
                            types.join(" or "),
                            type_name(instance)
                        ),
                        None,
                    );
                }
            }
        }
        // enum, const
        if let Some(Json::Array(values)) = schema.get("enum") {
            if !values.iter().any(|e| json_equal(e, instance)) {
                error(
                    errors,
                    format!(
                        "Value must be one of {}.",
                        dart_json_encode(schema.get("enum").unwrap())
                    ),
                    None,
                );
            }
        }
        if let Some(c) = schema.get("const") {
            if !json_equal(c, instance) {
                error(
                    errors,
                    format!("Value must equal {}.", dart_json_encode(c)),
                    None,
                );
            }
        }
        // strings
        if let Json::Str(s) = instance {
            if let Some(min_length) = schema.get("minLength").and_then(as_num) {
                let length = s.chars().count();
                if (length as f64) < min_length {
                    error(
                        errors,
                        format!(
                            "Text must contain at least {} {}; received {}.",
                            number(min_length),
                            if min_length == 1.0 {
                                "Unicode character"
                            } else {
                                "Unicode characters"
                            },
                            length
                        ),
                        None,
                    );
                }
            }
            if let Some(Json::Str(pattern)) = schema.get("pattern") {
                match dv_regex_search(pattern, s) {
                    None => {
                        let at = loc.at("pattern", &Json::Str(pattern.clone()));
                        self.unsupported_at(&at, "pattern");
                    }
                    Some(false) => error(
                        errors,
                        format!(
                            "Text must match the pattern {}.",
                            dart_json_encode(&Json::Str(pattern.clone()))
                        ),
                        None,
                    ),
                    Some(true) => {}
                }
            }
            if let Some(Json::Str(format)) = schema.get("format") {
                if !SPEC_JSON_SCHEMA_SUPPORTED_FORMATS.contains(&format.as_str()) {
                    self.unsupported_at(loc, &format!("format: {}", format));
                } else if !format_holds(format, s) {
                    error(
                        errors,
                        format!(
                            "Text must be a valid {} value.",
                            dart_json_encode(&Json::Str(format.clone()))
                        ),
                        None,
                    );
                }
            }
        } else if let Some(Json::Str(format)) = schema.get("format") {
            if !SPEC_JSON_SCHEMA_SUPPORTED_FORMATS.contains(&format.as_str()) {
                self.unsupported_at(loc, &format!("format: {}", format));
            }
        }
        // numbers
        if let Some(n) = as_num(instance) {
            if let Some(minimum) = schema.get("minimum").and_then(as_num) {
                if n < minimum {
                    error(
                        errors,
                        format!(
                            "Number must be at least {}; received {}.",
                            number(minimum),
                            number_json(instance)
                        ),
                        None,
                    );
                }
            }
            if let Some(maximum) = schema.get("maximum").and_then(as_num) {
                if n > maximum {
                    error(
                        errors,
                        format!(
                            "Number must be at most {}; received {}.",
                            number(maximum),
                            number_json(instance)
                        ),
                        None,
                    );
                }
            }
        }
        // arrays
        if let Json::Array(items) = instance {
            if let Some(min_items) = schema.get("minItems").and_then(as_num) {
                if (items.len() as f64) < min_items {
                    error(
                        errors,
                        format!(
                            "Array must contain at least {} {}; received {}.",
                            number(min_items),
                            if min_items == 1.0 { "item" } else { "items" },
                            items.len()
                        ),
                        None,
                    );
                }
            }
            if schema.get("uniqueItems") == Some(&Json::Bool(true)) {
                'outer: for i in 0..items.len() {
                    for j in i + 1..items.len() {
                        if json_equal(&items[i], &items[j]) {
                            error(
                                errors,
                                format!(
                                    "Array items must be unique; indexes {} and {} contain \
                                     equal values.",
                                    i, j
                                ),
                                None,
                            );
                            break 'outer;
                        }
                    }
                }
            }
            match schema.get("items") {
                Some(Json::Array(_)) => self.unsupported_at(loc, "items"),
                Some(it @ (Json::Object(_) | Json::Bool(_))) => {
                    let at = loc.at("items", it);
                    for (i, item) in items.iter().enumerate() {
                        self.validate(&at, item, &format!("{}/{}", pointer, i), root, errors);
                    }
                }
                _ => {}
            }
            if let Some(c @ (Json::Object(_) | Json::Bool(_))) = schema.get("contains") {
                let at = loc.at("contains", c);
                let mut matches = 0;
                for (i, item) in items.iter().enumerate() {
                    if self.passes(&at, item, &format!("{}/{}", pointer, i), root) {
                        matches += 1;
                    }
                }
                if matches == 0 {
                    error(
                        errors,
                        "Array must contain at least 1 item matching the \"contains\" schema; \
                         0 matched."
                            .to_string(),
                        None,
                    );
                }
            }
        }
        // objects
        if let Json::Object(entries) = instance {
            if let Some(Json::Array(required)) = schema.get("required") {
                for name in required {
                    let present = match name {
                        Json::Str(n) => entries.iter().any(|(k, _)| k == n),
                        _ => false,
                    };
                    if !present {
                        error(
                            errors,
                            format!("Property {} is required.", dart_json_encode(name)),
                            None,
                        );
                    }
                }
            }
            if let Some(min_properties) = schema.get("minProperties").and_then(as_num) {
                if (entries.len() as f64) < min_properties {
                    error(
                        errors,
                        format!(
                            "Object must contain at least {} {}; received {}.",
                            number(min_properties),
                            if min_properties == 1.0 {
                                "property"
                            } else {
                                "properties"
                            },
                            entries.len()
                        ),
                        None,
                    );
                }
            }
            let properties = schema.get("properties");
            let additional = schema.get("additionalProperties");
            for (key, value) in entries {
                let child_pointer = format!("{}/{}", pointer, escape_pointer(key));
                let declared = match properties {
                    Some(p @ Json::Object(_)) => p.get(key).map(|s| (p, s)),
                    _ => None,
                };
                if let Some((p, s)) = declared {
                    let at = loc.at("properties", p).at(key, s);
                    self.validate(&at, value, &child_pointer, root, errors);
                } else if additional == Some(&Json::Bool(false)) {
                    error(
                        errors,
                        format!(
                            "Additional property {} is not allowed.",
                            dart_json_encode(&Json::Str(key.clone()))
                        ),
                        None,
                    );
                } else if let Some(a @ Json::Object(_)) = additional {
                    let at = loc.at("additionalProperties", a);
                    self.validate(&at, value, &child_pointer, root, errors);
                }
            }
            if let Some(pn @ (Json::Object(_) | Json::Bool(_))) = schema.get("propertyNames") {
                let at = loc.at("propertyNames", pn);
                for (key, _) in entries {
                    let mut name_errors = Vec::new();
                    self.validate(
                        &at,
                        &Json::Str(key.clone()),
                        pointer,
                        root,
                        &mut name_errors,
                    );
                    for e in name_errors {
                        error(
                            errors,
                            format!(
                                "Property name {}: {}",
                                dart_json_encode(&Json::Str(key.clone())),
                                e.message
                            ),
                            None,
                        );
                    }
                }
            }
        }
        // combinators
        if let Some(all @ Json::Array(members)) = schema.get("allOf") {
            let at = loc.at("allOf", all);
            for (i, m) in members.iter().enumerate() {
                self.validate(&at.at(&i.to_string(), m), instance, pointer, root, errors);
            }
        }
        if let Some(any @ Json::Array(members)) = schema.get("anyOf") {
            let at = loc.at("anyOf", any);
            let mut matched = false;
            for (i, m) in members.iter().enumerate() {
                if self.passes(&at.at(&i.to_string(), m), instance, pointer, root) {
                    matched = true;
                }
            }
            if !matched {
                error(
                    errors,
                    format!(
                        "Value must match at least one of {} schemas; none matched.",
                        members.len()
                    ),
                    None,
                );
            }
        }
        if let Some(one @ Json::Array(members)) = schema.get("oneOf") {
            let at = loc.at("oneOf", one);
            let mut matches = 0;
            for (i, m) in members.iter().enumerate() {
                if self.passes(&at.at(&i.to_string(), m), instance, pointer, root) {
                    matches += 1;
                }
            }
            if matches != 1 {
                error(
                    errors,
                    format!(
                        "Value must match exactly one of {} schemas; {}.",
                        members.len(),
                        if matches == 0 {
                            "none matched"
                        } else {
                            "more than one matched"
                        }
                    ),
                    None,
                );
            }
        }
        if let Some(if_schema @ (Json::Object(_) | Json::Bool(_))) = schema.get("if") {
            let branch = if self.passes(&loc.at("if", if_schema), instance, pointer, root) {
                "then"
            } else {
                "else"
            };
            if let Some(next @ (Json::Object(_) | Json::Bool(_))) = schema.get(branch) {
                self.validate(&loc.at(branch, next), instance, pointer, root, errors);
            }
        }
    }
}

/// The `$ref` strings of `node` (every object at any depth; `enum` and
/// `const` hold data and are skipped), in document order.
fn references(node: &Json, out: &mut Vec<String>) {
    match node {
        Json::Object(pairs) => {
            if let Some(Json::Str(r)) = node.get("$ref") {
                out.push(r.clone());
            }
            for (k, v) in pairs {
                if k == "enum" || k == "const" {
                    continue;
                }
                references(v, out);
            }
        }
        Json::Array(items) => {
            for v in items {
                references(v, out);
            }
        }
        _ => {}
    }
}

fn is_integer(v: &Json) -> bool {
    match v {
        Json::Int(_) => true,
        Json::Float(f) => f.is_finite() && *f == f.trunc(),
        _ => false,
    }
}

fn is_type(v: &Json, t: &str) -> bool {
    match t {
        "null" => matches!(v, Json::Null),
        "boolean" => matches!(v, Json::Bool(_)),
        "string" => matches!(v, Json::Str(_)),
        "array" => matches!(v, Json::Array(_)),
        "object" => matches!(v, Json::Object(_)),
        "number" => matches!(v, Json::Int(_) | Json::Float(_)),
        "integer" => is_integer(v),
        _ => false,
    }
}

/// The JSON type name of `v` (`integer` for a number without a fraction).
fn type_name(v: &Json) -> &'static str {
    match v {
        Json::Null => "null",
        Json::Bool(_) => "boolean",
        Json::Str(_) => "string",
        Json::Array(_) => "array",
        Json::Object(_) => "object",
        Json::Int(_) | Json::Float(_) => {
            if is_integer(v) {
                "integer"
            } else {
                "number"
            }
        }
    }
}

fn as_num(v: &Json) -> Option<f64> {
    match v {
        Json::Int(n) => Some(*n as f64),
        Json::Float(f) => Some(*f),
        _ => None,
    }
}

fn format_holds(format: &str, value: &str) -> bool {
    match format {
        "date" => {
            let b = value.as_bytes();
            let digits = |r: std::ops::Range<usize>| b[r].iter().all(|c| c.is_ascii_digit());
            if b.len() != 10 || b[4] != b'-' || b[7] != b'-' {
                return false;
            }
            if !digits(0..4) || !digits(5..7) || !digits(8..10) {
                return false;
            }
            let year: i64 = value[0..4].parse().unwrap_or(0);
            let month: usize = value[5..7].parse().unwrap_or(0);
            let day: u32 = value[8..10].parse().unwrap_or(0);
            if !(1..=12).contains(&month) || day < 1 {
                return false;
            }
            const DAYS: [u32; 12] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
            let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
            let max = if month == 2 && leap {
                29
            } else {
                DAYS[month - 1]
            };
            day <= max
        }
        "uri" => {
            let chars: Vec<char> = value.chars().collect();
            if chars.is_empty() || !chars[0].is_ascii_alphabetic() {
                return false;
            }
            let mut i = 1;
            while i < chars.len()
                && (chars[i].is_ascii_alphanumeric() || matches!(chars[i], '+' | '.' | '-'))
            {
                i += 1;
            }
            if i >= chars.len() || chars[i] != ':' {
                return false;
            }
            chars[i + 1..].iter().all(|c| !is_js_space(*c))
        }
        _ => true,
    }
}

/// ECMAScript's `\s`: the white space and line terminator characters.
fn is_js_space(c: char) -> bool {
    c.is_whitespace() || c == '\u{FEFF}'
}

/// JSON equality: numbers by value, lists by item, objects by key set.
pub(crate) fn json_equal(a: &Json, b: &Json) -> bool {
    if let (Some(x), Some(y)) = (as_num(a), as_num(b)) {
        return x == y;
    }
    match (a, b) {
        (Json::Array(x), Json::Array(y)) => {
            x.len() == y.len() && x.iter().zip(y).all(|(p, q)| json_equal(p, q))
        }
        (Json::Object(x), Json::Object(y)) => {
            x.len() == y.len()
                && x.iter()
                    .all(|(k, v)| y.iter().any(|(k2, v2)| k2 == k && json_equal(v, v2)))
        }
        _ => a == b,
    }
}

/// A number as the messages print it: an integral value as a whole number.
fn number(n: f64) -> String {
    if n.is_finite() && n == n.trunc() && n.abs() < 1e15 {
        format!("{}", n as i64)
    } else {
        dart_double_string(n)
    }
}

fn number_json(v: &Json) -> String {
    match v {
        Json::Int(n) => n.to_string(),
        Json::Float(f) => number(*f),
        _ => String::new(),
    }
}

/// A double as Dart's `toString` writes it.
fn dart_double_string(x: f64) -> String {
    if x.is_nan() {
        return "NaN".to_string();
    }
    if x.is_infinite() {
        return if x > 0.0 { "Infinity" } else { "-Infinity" }.to_string();
    }
    format_yaml_float(x)
}

/// `value` as Dart's string interpolation writes it (`'$value'`): a string
/// as it is, `null`, `true`, a number, a list `[a, b]`, a map `{k: v}`.
pub(crate) fn dart_to_string(value: &Json) -> String {
    match value {
        Json::Null => "null".to_string(),
        Json::Bool(b) => b.to_string(),
        Json::Int(n) => n.to_string(),
        Json::Float(f) => dart_double_string(*f),
        Json::Str(s) => s.clone(),
        Json::Array(items) => format!(
            "[{}]",
            items
                .iter()
                .map(dart_to_string)
                .collect::<Vec<_>>()
                .join(", ")
        ),
        Json::Object(pairs) => format!(
            "{{{}}}",
            pairs
                .iter()
                .map(|(k, v)| format!("{}: {}", k, dart_to_string(v)))
                .collect::<Vec<_>>()
                .join(", ")
        ),
    }
}

/// `value` as Dart's `jsonEncode` writes it: compact, strings escaped as
/// `JSON.stringify` escapes them.
pub(crate) fn dart_json_encode(value: &Json) -> String {
    match value {
        Json::Null => "null".to_string(),
        Json::Bool(b) => b.to_string(),
        Json::Int(n) => n.to_string(),
        Json::Float(f) => dart_double_string(*f),
        Json::Str(s) => encode_str(s),
        Json::Array(items) => format!(
            "[{}]",
            items
                .iter()
                .map(dart_json_encode)
                .collect::<Vec<_>>()
                .join(",")
        ),
        Json::Object(pairs) => format!(
            "{{{}}}",
            pairs
                .iter()
                .map(|(k, v)| format!("{}:{}", encode_str(k), dart_json_encode(v)))
                .collect::<Vec<_>>()
                .join(",")
        ),
    }
}

/// Dart's `int.tryParse` for a pointer segment: an optional sign and
/// decimal digits.
fn dart_int_parse(s: &str) -> Option<i64> {
    let digits = s.strip_prefix(['+', '-']).unwrap_or(s);
    if digits.is_empty() || !digits.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    s.trim_start_matches('+').parse().ok()
}

pub(crate) fn escape_pointer(key: &str) -> String {
    key.replace('~', "~0").replace('/', "~1")
}

/// The DocSpecs JSON path of the JSON Pointer `pointer` into `value`: `$`,
/// `$[0].provider`, `$['a key']` — a list index in brackets, a key matching
/// `[A-Za-z_][A-Za-z0-9_-]*` after a dot, any other key quoted with `'`
/// (a `'` in it escaped as `\'`).
pub fn spec_json_path(pointer: &str, value: &Json) -> String {
    if pointer.is_empty() {
        return "$".to_string();
    }
    let mut out = String::from("$");
    let mut current: Option<&Json> = Some(value);
    for raw in pointer[1..].split('/') {
        let segment = raw.replace("~1", "/").replace("~0", "~");
        match current {
            Some(Json::Array(items)) => {
                out.push_str(&format!("[{}]", segment));
                current = dart_int_parse(&segment)
                    .filter(|i| *i >= 0 && (*i as usize) < items.len())
                    .map(|i| &items[i as usize]);
            }
            other => {
                if plain_segment(&segment) {
                    out.push('.');
                    out.push_str(&segment);
                } else {
                    out.push_str(&format!("['{}']", segment.replace('\'', "\\'")));
                }
                current = match other {
                    Some(o @ Json::Object(_)) => o.get(&segment),
                    _ => None,
                };
            }
        }
    }
    out
}

fn plain_segment(s: &str) -> bool {
    let mut chars = s.chars();
    match chars.next() {
        Some(c) if c.is_ascii_alphabetic() || c == '_' => {}
        _ => return false,
    }
    chars.all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-')
}

// ---------------------------------------------------------------------------
// URIs: the part of RFC 3986 the resolver needs (parse, resolve a reference
// against a base, recompose; `file:` URIs to paths and back).
// ---------------------------------------------------------------------------

#[derive(Debug, Clone, Default)]
struct SpecUri {
    scheme: Option<String>,
    authority: Option<String>,
    path: String,
    query: Option<String>,
    fragment: Option<String>,
}

impl SpecUri {
    /// Splits `s` by RFC 3986 appendix B.
    fn parse(s: &str) -> SpecUri {
        let mut rest = s;
        let mut uri = SpecUri::default();
        if let Some(h) = rest.find('#') {
            uri.fragment = Some(rest[h + 1..].to_string());
            rest = &rest[..h];
        }
        if let Some(q) = rest.find('?') {
            uri.query = Some(rest[q + 1..].to_string());
            rest = &rest[..q];
        }
        if let Some(colon) = rest.find(':') {
            let scheme = &rest[..colon];
            if !scheme.is_empty() && !scheme.contains('/') {
                uri.scheme = Some(scheme.to_ascii_lowercase());
                rest = &rest[colon + 1..];
            }
        }
        if let Some(after) = rest.strip_prefix("//") {
            let end = after.find('/').unwrap_or(after.len());
            uri.authority = Some(after[..end].to_string());
            rest = &after[end..];
        }
        uri.path = rest.to_string();
        uri
    }

    /// `reference` resolved against this base (RFC 3986 § 5.2.2).
    fn resolve(&self, r: &SpecUri) -> SpecUri {
        let mut t = SpecUri::default();
        if r.scheme.is_some() {
            t.scheme = r.scheme.clone();
            t.authority = r.authority.clone();
            t.path = remove_dot_segments(&r.path);
            t.query = r.query.clone();
        } else {
            if r.authority.is_some() {
                t.authority = r.authority.clone();
                t.path = remove_dot_segments(&r.path);
                t.query = r.query.clone();
            } else {
                if r.path.is_empty() {
                    t.path = self.path.clone();
                    t.query = r.query.clone().or_else(|| self.query.clone());
                } else {
                    if r.path.starts_with('/') {
                        t.path = remove_dot_segments(&r.path);
                    } else {
                        let merged = if self.authority.is_some() && self.path.is_empty() {
                            format!("/{}", r.path)
                        } else {
                            match self.path.rfind('/') {
                                Some(i) => format!("{}{}", &self.path[..=i], r.path),
                                None => r.path.clone(),
                            }
                        };
                        t.path = remove_dot_segments(&merged);
                    }
                    t.query = r.query.clone();
                }
                t.authority = self.authority.clone();
            }
            t.scheme = self.scheme.clone();
        }
        t.fragment = r.fragment.clone();
        t
    }

    /// The path of a `file:` URI, percent-decoded.
    fn to_file_path(&self) -> String {
        percent_decode(&self.path)
    }
}

impl std::fmt::Display for SpecUri {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        if let Some(s) = &self.scheme {
            write!(f, "{}:", s)?;
        }
        if let Some(a) = &self.authority {
            write!(f, "//{}", a)?;
        }
        write!(f, "{}", self.path)?;
        if let Some(q) = &self.query {
            write!(f, "?{}", q)?;
        }
        if let Some(h) = &self.fragment {
            write!(f, "#{}", h)?;
        }
        Ok(())
    }
}

fn remove_dot_segments(path: &str) -> String {
    let mut input = path.to_string();
    let mut output = String::new();
    while !input.is_empty() {
        if let Some(rest) = input.strip_prefix("../") {
            input = rest.to_string();
        } else if let Some(rest) = input.strip_prefix("./") {
            input = rest.to_string();
        } else if input.starts_with("/./") {
            input = input[2..].to_string();
        } else if input == "/." {
            input = "/".to_string();
        } else if input.starts_with("/../") || input == "/.." {
            input = if input == "/.." {
                "/".to_string()
            } else {
                input[3..].to_string()
            };
            match output.rfind('/') {
                Some(i) => output.truncate(i),
                None => output.clear(),
            }
        } else if input == "." || input == ".." {
            input.clear();
        } else {
            let start = usize::from(input.starts_with('/'));
            let end = input[start..]
                .find('/')
                .map(|i| i + start)
                .unwrap_or(input.len());
            output.push_str(&input[..end]);
            input = input[end..].to_string();
        }
    }
    output
}

fn percent_decode(s: &str) -> String {
    let bytes = s.as_bytes();
    let mut out: Vec<u8> = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' && i + 2 < bytes.len() {
            let hex = std::str::from_utf8(&bytes[i + 1..i + 3]).ok();
            if let Some(v) = hex.and_then(|h| u8::from_str_radix(h, 16).ok()) {
                out.push(v);
                i += 3;
                continue;
            }
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

/// The `file:` URI of the absolute path `path` (Dart's `Uri.file`): every
/// byte outside the unreserved characters, the sub-delimiters, `:`, `@` and
/// `/` percent-encoded.
fn file_uri(path: &str) -> String {
    let mut out = String::from("file://");
    for b in path.bytes() {
        let keep = b.is_ascii_alphanumeric()
            || matches!(
                b,
                b'-' | b'.'
                    | b'_'
                    | b'~'
                    | b'!'
                    | b'$'
                    | b'&'
                    | b'\''
                    | b'('
                    | b')'
                    | b'*'
                    | b'+'
                    | b','
                    | b';'
                    | b'='
                    | b':'
                    | b'@'
                    | b'/'
            );
        if keep {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{:02X}", b));
        }
    }
    out
}

// ---------------------------------------------------------------------------
// The view the canonical writing reads
// ---------------------------------------------------------------------------

/// The `contentMediaType` of a prose string: a string field whose schema
/// declares it takes release change marks inside an embedded value (SOM
/// §11.9.3).
pub const SPEC_PROSE_MEDIA_TYPE: &str = "text/markdown";

/// The view of a JSON Schema the canonical writing of an embedded value reads
/// (SOM §11.3 rule 7): the order a schema declares its `properties` in, and
/// the schema of a key or a list item.
///
/// A view holds every schema that applies at a place — the one there, the
/// targets of its `$ref`s and the members of its `allOf` — so the properties a
/// `$ref`'d schema declares come first, then those of the `allOf` members,
/// then the schema's own. Under draft-07 a `$ref` replaces its siblings, as
/// the checker reads it. A view that is not there (`None`) declares nothing.
pub struct SpecSchemaView<'r> {
    checker: Rc<RefCell<SpecJsonSchemaChecker<'r>>>,
    places: Vec<Loc>,
}

impl<'r> SpecSchemaView<'r> {
    /// The view of the whole of `root` (found by the `schema` value `name`).
    pub fn new(
        resolver: &'r SpecSchemaResolver,
        root: &SpecResolvedSchema,
        name: &str,
    ) -> SpecSchemaView<'r> {
        let mut checker = SpecJsonSchemaChecker::new(resolver);
        let res = checker.resource(root, name);
        let loc = Loc {
            node: res.root.clone(),
            res,
            pointer: String::new(),
        };
        SpecSchemaView {
            checker: Rc::new(RefCell::new(checker)),
            places: vec![loc],
        }
    }

    fn add(&self, loc: &Loc, depth: usize, out: &mut Vec<Loc>, seen: &mut HashSet<String>) {
        if depth > 32 || !matches!(loc.node, Json::Object(_)) {
            return;
        }
        let key = format!("{}#{}", loc.res.uri, loc.pointer);
        if !seen.insert(key) {
            return;
        }
        if let Some(Json::Str(r)) = loc.node.get("$ref") {
            let target = self.checker.borrow_mut().resolve_ref(&loc.res, r);
            if let Some(target) = target {
                self.add(&target, depth + 1, out, seen);
            }
            if loc.res.draft07 {
                return;
            }
        }
        if let Some(Json::Array(all_of)) = loc.node.get("allOf") {
            let base = loc.at("allOf", &Json::Array(all_of.clone()));
            for (i, member) in all_of.iter().enumerate() {
                self.add(&base.at(&i.to_string(), member), depth + 1, out, seen);
            }
        }
        out.push(loc.clone());
    }

    fn expanded(&self) -> Vec<Loc> {
        let mut out = Vec::new();
        let mut seen = HashSet::new();
        for p in &self.places {
            self.add(p, 0, &mut out, &mut seen);
        }
        out
    }

    /// The property names the schemas declare, in declaration order: a
    /// `$ref`'d schema's first, then the `allOf` members', then the schema's
    /// own; each once.
    pub fn property_order(&self) -> Vec<String> {
        let mut out: Vec<String> = Vec::new();
        for p in self.expanded() {
            if let Some(Json::Object(properties)) = p.node.get("properties") {
                for (k, _) in properties {
                    if !out.contains(k) {
                        out.push(k.clone());
                    }
                }
            }
        }
        out
    }

    /// The view of the value under `key`; `None` when no schema declares it.
    pub fn child(&self, key: &str) -> Option<SpecSchemaView<'r>> {
        let mut places = Vec::new();
        for p in self.expanded() {
            let properties = match p.node.get("properties") {
                Some(pr @ Json::Object(_)) => pr.clone(),
                _ => continue,
            };
            let child = match properties.get(key) {
                Some(c) => c.clone(),
                None => continue,
            };
            places.push(p.at("properties", &properties).at(key, &child));
        }
        if places.is_empty() {
            return None;
        }
        Some(SpecSchemaView {
            checker: self.checker.clone(),
            places,
        })
    }

    /// The view of a list item; `None` when no schema declares `items`.
    pub fn items(&self) -> Option<SpecSchemaView<'r>> {
        let mut places = Vec::new();
        for p in self.expanded() {
            if let Some(items @ Json::Object(_)) = p.node.get("items") {
                places.push(p.at("items", &items.clone()));
            }
        }
        if places.is_empty() {
            return None;
        }
        Some(SpecSchemaView {
            checker: self.checker.clone(),
            places,
        })
    }

    /// The `contentMediaType` the schemas declare here (the first one); `None`
    /// when none does.
    pub fn content_media_type(&self) -> Option<String> {
        for p in self.expanded() {
            if let Some(Json::Str(s)) = p.node.get("contentMediaType") {
                return Some(s.clone());
            }
        }
        None
    }

    /// Whether the schemas declare this place prose (`contentMediaType`
    /// `text/markdown`).
    pub fn is_prose(&self) -> bool {
        self.content_media_type().as_deref() == Some(SPEC_PROSE_MEDIA_TYPE)
    }
}

/// `value` as Dart's `jsonEncode` writes it — the JSON data model in its own
/// key order: compact, keys in insertion order.
pub fn spec_json_encode(value: &Json) -> String {
    dart_json_encode(value)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn resolves_relative_references() {
        let base = SpecUri::parse("https://example.org/a/pair/1.0/pair.schema.json");
        let r = SpecUri::parse("../../base/1.0/base.schema.json");
        assert_eq!(
            base.resolve(&r).to_string(),
            "https://example.org/a/base/1.0/base.schema.json"
        );
        let file = SpecUri::parse("file:///x/y/z.json");
        assert_eq!(
            file.resolve(&SpecUri::parse("w.json")).to_string(),
            "file:///x/y/w.json"
        );
    }

    #[test]
    fn json_paths() {
        let v = Json::parse(r#"[{"a key": {"b": 1}}]"#).unwrap();
        assert_eq!(spec_json_path("/0/a key/b", &v), "$[0]['a key'].b");
        assert_eq!(spec_json_path("", &v), "$");
    }

    #[test]
    fn schema_ids() {
        assert!(SpecSchemaResolver::is_schema_id("https://x/y"));
        assert!(!SpecSchemaResolver::is_schema_id("C:/x"));
        assert!(!SpecSchemaResolver::is_schema_id("a/b.json"));
        assert_eq!(
            SpecSchemaResolver::override_relative_path(
                "https://example.org/s/settings/1.0/settings.schema.json"
            )
            .as_deref(),
            Some("settings/1.0/settings.schema.json")
        );
    }
}
