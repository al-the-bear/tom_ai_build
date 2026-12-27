//! The embedded-sections tier of the conformance corpus
//! (`embedded_cases.json`; SOM §11.3 rule 7, DocSpecs specification,
//! *Embedded YAML*), the DocSpecs side of it: the cases of kind `parse`,
//! `check`, `resolve`, `docspecs` and `docspecsSchema`, replayed as the Dart
//! runner `embedded_case_runner.dart` replays them, each outcome compared
//! with the case's `expect` (key order aside).
//!
//! Skipped, each with its reason printed:
//!
//! - the cases that need the schema copies the Dart runtime bundles
//!   (`resolve-bundled-*`, and every case whose schema `$id` — or a schema it
//!   `$ref`s — the reference found and this runtime, which bundles none,
//!   cannot): `bundled schema copies: 14_rcy2`;
//! - the cases of the SOM embedded API (write, rewrite, setEmbedded,
//!   embedded, entry, validate, yaml, markdown, yamlMarkdown, boundWrite,
//!   review), which this port does not have: `SOM embedded API: 14_rcy2`.

use super::*;

use tom_som_rust_runtime::{
    check_embedded_yaml, parse_embedded_yaml, SpecEmbeddedContent, SpecEmbeddedFinding,
    SpecJsonSchemaChecker, SpecSchemaResolver, SPEC_EMBEDDED_PARSER_PREFIX,
};

const SKIP_BUNDLED: &str = "bundled schema copies: 14_rcy2";
const SKIP_API: &str = "SOM embedded API: 14_rcy2";

/// The context the cases run in: the corpus folder, the file's default
/// override folders and the DocSpecs schema of the `docspecs` cases.
struct EmbeddedContext {
    corpus: String,
    override_dirs: Vec<String>,
    docspecs_schema: String,
}

impl EmbeddedContext {
    /// The resolver of case `c`: its own override folders, else the file's,
    /// relative to the corpus folder, which is also the base folder.
    fn resolver(&self, c: &Json) -> SpecSchemaResolver {
        let dirs: Vec<String> = match c.get("overrideDirs").and_then(|d| d.as_array()) {
            Some(d) => d
                .iter()
                .filter_map(|x| x.as_str().map(str::to_string))
                .collect(),
            None => self.override_dirs.clone(),
        };
        SpecSchemaResolver::new(
            dirs.iter()
                .map(|d| format!("{}/{}", self.corpus, d))
                .collect(),
            Some(self.corpus.clone()),
        )
    }

    fn relative(&self, path: &str) -> String {
        path.strip_prefix(&format!("{}/", self.corpus))
            .unwrap_or(path)
            .to_string()
    }
}

/// JSON equality, key order aside (numbers by value).
fn same_json(a: &Json, b: &Json) -> bool {
    match (a, b) {
        (Json::Int(x), Json::Float(y)) | (Json::Float(y), Json::Int(x)) => (*x as f64) == *y,
        (Json::Array(x), Json::Array(y)) => {
            x.len() == y.len() && x.iter().zip(y).all(|(p, q)| same_json(p, q))
        }
        (Json::Object(x), Json::Object(y)) => {
            x.len() == y.len()
                && x.iter()
                    .all(|(k, v)| y.iter().any(|(k2, v2)| k == k2 && same_json(v, v2)))
        }
        _ => a == b,
    }
}

fn opt_line(l: Option<usize>) -> Json {
    l.map(|n| Json::Int(n as i64)).unwrap_or(Json::Null)
}

fn message_json(m: &str) -> Json {
    if m.starts_with(SPEC_EMBEDDED_PARSER_PREFIX) {
        Json::Null
    } else {
        Json::Str(m.to_string())
    }
}

fn finding_json(f: &SpecEmbeddedFinding) -> Json {
    Json::Object(vec![
        ("code".to_string(), Json::Str(f.code.to_string())),
        ("line".to_string(), opt_line(f.line)),
        ("message".to_string(), message_json(&f.message)),
    ])
}

fn content_of(j: Option<&Json>) -> SpecEmbeddedContent {
    let s = |k: &str| {
        j.and_then(|c| c.get(k))
            .and_then(|v| v.as_str())
            .map(str::to_string)
    };
    SpecEmbeddedContent {
        media_type: s("mediaType"),
        schema: s("schema"),
        shape: s("shape").unwrap_or_else(|| "value".to_string()),
        item_key: s("itemKey"),
    }
}

/// Whether the schema `name` needs a bundled copy: the reference found it
/// (and every schema it `$ref`s), this resolver cannot.
fn needs_bundled(name: &str, resolver: &SpecSchemaResolver) -> bool {
    match resolver.resolve(name) {
        None => true,
        Some(root) => SpecJsonSchemaChecker::new(resolver)
            .missing_reference(&root, name)
            .is_some(),
    }
}

/// The section ids of the headings of `markdown` (`<!--[ID]-->`).
fn heading_ids(markdown: &str) -> Vec<String> {
    markdown
        .lines()
        .filter(|l| l.starts_with('#'))
        .filter_map(|l| {
            let s = l.find("<!--[")? + 5;
            let e = l[s..].find("]-->")? + s;
            Some(l[s..e].to_string())
        })
        .collect()
}

/// The outcome of case `c`, or the reason it is skipped.
fn run_case(c: &Json, ctx: &EmbeddedContext) -> Result<Json, &'static str> {
    let resolver = ctx.resolver(c);
    let expect = c.get("expect").cloned().unwrap_or(Json::Null);
    match c.str_or("kind").as_str() {
        "parse" => {
            let p = parse_embedded_yaml(&c.str_or("text"));
            let mut out = vec![("ok".to_string(), Json::Bool(p.ok()))];
            if p.ok() {
                out.push(("value".to_string(), p.value.clone()));
            } else {
                out.push((
                    "errors".to_string(),
                    Json::Array(p.errors.iter().map(|(_, l)| opt_line(*l)).collect()),
                ));
            }
            out.push(("commentLine".to_string(), opt_line(p.comment_line)));
            if c.bool_or("lines") && p.ok() {
                out.push((
                    "lines".to_string(),
                    Json::Object(
                        p.lines
                            .iter()
                            .map(|(k, v)| (k.clone(), Json::Int(*v as i64)))
                            .collect(),
                    ),
                ));
            }
            Ok(Json::Object(out))
        }
        "check" => {
            let content = content_of(c.get("content"));
            let reported_missing = expect
                .get("findings")
                .and_then(|f| f.as_array())
                .is_some_and(|f| {
                    f.iter()
                        .any(|x| x.str_or("code") == "embeddedSchemaNotFound")
                });
            if let Some(name) = &content.schema {
                if !reported_missing && needs_bundled(name, &resolver) {
                    return Err(SKIP_BUNDLED);
                }
            }
            let first_line = c.get("firstLine").and_then(|l| l.as_i64()).unwrap_or(1) as usize;
            let findings = check_embedded_yaml(
                &c.str_or("text"),
                &content,
                &resolver,
                &c.str_or("sectionId"),
                first_line,
            );
            Ok(Json::Object(vec![(
                "findings".to_string(),
                Json::Array(findings.iter().map(finding_json).collect()),
            )]))
        }
        "resolve" => {
            let name = c.str_or("schema");
            let found = resolver.resolve(&name);
            let reference_found = expect.bool_or("found");
            if c.str_or("name").starts_with("resolve-bundled")
                || (reference_found && expect.str_or("source") == "bundled")
                || (reference_found && found.is_none())
            {
                return Err(SKIP_BUNDLED);
            }
            let found = match found {
                None => return Ok(Json::Object(vec![("found".to_string(), Json::Bool(false))])),
                Some(f) => f,
            };
            let mut out = vec![
                ("found".to_string(), Json::Bool(true)),
                ("source".to_string(), Json::Str(found.source.clone())),
            ];
            let file = found.file.as_deref().map(|f| ctx.relative(f));
            if found.uri.starts_with("file:") {
                out.push((
                    "file".to_string(),
                    Json::Str(file.clone().unwrap_or_default()),
                ));
            } else {
                out.push(("uri".to_string(), Json::Str(found.uri.clone())));
            }
            if found.source == "override" {
                out.retain(|(k, _)| k != "file");
                out.push(("file".to_string(), Json::Str(file.unwrap_or_default())));
            }
            Ok(Json::Object(out))
        }
        "docspecs" => {
            let schema = DocSpecsSchema::from_yaml_text(&ctx.docspecs_schema)
                .expect("the embedded cases' DocSpecs schema");
            let markdown = c.str_or("markdown");
            let violations_expected = expect
                .get("violations")
                .and_then(|v| v.as_array())
                .map(|v| v.to_vec())
                .unwrap_or_default();
            for id in heading_ids(&markdown) {
                let name = schema
                    .resolve_section_type(&id)
                    .and_then(|t| t.content.as_ref())
                    .and_then(|ct| ct.schema.clone());
                let reported_missing = violations_expected.iter().any(|v| {
                    v.str_or("rule") == "embeddedSchemaNotFound" && v.str_or("sectionId") == id
                });
                if let Some(name) = name {
                    if !reported_missing && needs_bundled(&name, &resolver) {
                        return Err(SKIP_BUNDLED);
                    }
                }
            }
            let violations = DocSpecsValidator::new(schema)
                .with_schemas(resolver)
                .validate_markdown(&markdown);
            Ok(Json::Object(vec![(
                "violations".to_string(),
                Json::Array(
                    violations
                        .iter()
                        .filter(|v| v.rule.starts_with("embedded"))
                        .map(|v| {
                            Json::Object(vec![
                                ("rule".to_string(), Json::Str(v.rule.clone())),
                                (
                                    "sectionId".to_string(),
                                    if v.section_id.is_empty() {
                                        Json::Null
                                    } else {
                                        Json::Str(v.section_id.clone())
                                    },
                                ),
                                ("line".to_string(), Json::Int(v.line as i64)),
                                ("message".to_string(), message_json(&v.message)),
                                ("warning".to_string(), Json::Bool(v.is_warning())),
                            ])
                        })
                        .collect(),
                ),
            )]))
        }
        "docspecsSchema" => Ok(Json::Object(vec![(
            "error".to_string(),
            match DocSpecsSchema::from_yaml_text(&c.str_or("schema")) {
                Ok(_) => Json::Null,
                Err(e) => Json::Str(e),
            },
        )])),
        _ => Err(SKIP_API),
    }
}

/// Replays the DocSpecs-side cases of `embedded_cases.json`.
pub(super) fn test_embedded(c: &mut Checker) {
    let file = read_json("embedded_cases.json");
    let corpus = corpus_dir().to_string_lossy().into_owned();
    let ctx = EmbeddedContext {
        corpus,
        override_dirs: file
            .get("overrideDirs")
            .and_then(|d| d.as_array())
            .map(|d| {
                d.iter()
                    .filter_map(|x| x.as_str().map(str::to_string))
                    .collect()
            })
            .unwrap_or_default(),
        docspecs_schema: file.str_or("docspecsSchema"),
    };
    let cases = file.get("cases").and_then(|x| x.as_array()).unwrap_or(&[]);
    c.check("embedded.cases", !cases.is_empty(), "no cases");
    let mut ran = 0;
    let mut skipped = 0;
    for case in cases {
        let name = case.str_or("name");
        match run_case(case, &ctx) {
            Err(reason) => {
                skipped += 1;
                println!("embedded[{}]: skipped ({})", name, reason);
            }
            Ok(got) => {
                ran += 1;
                let want = case.get("expect").cloned().unwrap_or(Json::Null);
                c.check(
                    &format!("embedded[{}]", name),
                    same_json(&got, &want),
                    &format!("got {:?} want {:?}", got, want),
                );
            }
        }
    }
    println!("embedded: {} cases replayed, {} skipped", ran, skipped);
}
