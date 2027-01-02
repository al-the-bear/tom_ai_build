//! The embedded-sections tier of the conformance corpus (SOM §11.3 rule 7,
//! SOM §12.3 rule 8; the DocSpecs specification, *Embedded YAML*):
//! `embedded_cases.json`, its model `embedded.meta.json`, its schemas
//! (`embedded_schemas/`, the override folder of every case, and
//! `embedded_override/`, one case's), replayed as the Dart reference
//! (`tom_som_dart_runtime/test/embedded_case_runner.dart`) replays them: every
//! case's outcome against its `expect` (key order aside), and the log of the
//! outcomes — `golden/embedded/rust.log` — against the committed file and
//! byte for byte against `golden/embedded/dart.log`.
//!
//! `UPDATE_EMBEDDED=1` rewrites `rust.log` from the outcomes.

use std::rc::Rc;

#[allow(unused_imports)]
use super::conformance_log::{
    check_log, dart, esc, gb, get, gi, gs, gs_opt, list, obj, opt, opt_n, opt_s, s, same, set,
    str_list, strs, text,
};
use super::*;

use tom_som_rust_runtime::{
    check_embedded_yaml, decode_yaml_with_schemas, embedded_schema_view, encode_yaml_with_schemas,
    parse_embedded_yaml, spec_embedded, spec_embedded_entry, spec_set_embedded,
    validate_document_with_schemas, write_embedded_yaml, SpecEmbeddedBinding, SpecEmbeddedContent,
    SpecEmbeddedFinding, SpecSchemaResolver, SPEC_EMBEDDED_PARSER_PREFIX,
};

/// The context every case of the file shares.
struct EmbeddedCtx {
    corpus: String,
    model: SpecModel,
    override_dirs: Vec<String>,
    docspecs_schema: String,
    tree: SomMetaTree,
}

impl EmbeddedCtx {
    /// The resolver of case `c`: its own override folders, else the file's,
    /// relative to the corpus folder, which is also the base folder.
    fn resolver(&self, c: &Json) -> SpecSchemaResolver {
        let dirs = match get(Some(c), "overrideDirs") {
            Some(own @ Json::Array(_)) => str_list(Some(own)),
            _ => self.override_dirs.clone(),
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

fn content_of(v: Option<&Json>) -> Option<SpecEmbeddedContent> {
    let v = v.filter(|x| matches!(x, Json::Object(_)))?;
    let opt = |k: &str| gs_opt(v, k).filter(|x| !x.is_empty());
    Some(SpecEmbeddedContent {
        media_type: opt("mediaType"),
        schema: opt("schema"),
        shape: opt("shape").unwrap_or_else(|| "value".to_string()),
        item_key: opt("itemKey"),
    })
}

fn message(m: &str) -> Json {
    if m.starts_with(SPEC_EMBEDDED_PARSER_PREFIX) {
        Json::Null
    } else {
        s(m)
    }
}

fn findings(fs: &[SpecEmbeddedFinding]) -> Json {
    Json::Array(
        fs.iter()
            .map(|f| {
                obj(vec![
                    ("code", s(f.code)),
                    ("line", opt_n(f.line)),
                    ("message", message(&f.message)),
                ])
            })
            .collect(),
    )
}

/// The content store of `doc`, sorted by path.
fn content_store(doc: &SpecDocument) -> Json {
    Json::Object(
        doc.content_paths()
            .into_iter()
            .map(|p| {
                let v = doc.content_or(&p);
                (p, Json::Str(v))
            })
            .collect(),
    )
}

fn with_content(c: &Json) -> SpecDocument {
    let mut doc = SpecDocument::new();
    if let Some(Json::Object(pairs)) = get(Some(c), "content") {
        for (k, v) in pairs {
            doc.set_content(k, &dart(Some(v)));
        }
    }
    doc
}

fn stored(c: &Json) -> SpecDocument {
    let mut doc = SpecDocument::new();
    if let Some(text) = gs_opt(c, "stored") {
        doc.set_content(&gs(c, "path"), &text);
    }
    doc
}

fn stored_at(doc: &SpecDocument, path: &str) -> Json {
    opt_s(doc.content(path).map(String::as_str))
}

/// The JSON Pointers of `value` in pre-order.
fn line_pointers(value: &Json) -> Vec<String> {
    fn walk(v: &Json, pointer: &str, out: &mut Vec<String>) {
        out.push(pointer.to_string());
        match v {
            Json::Object(pairs) => {
                for (k, x) in pairs {
                    let key = k.replace('~', "~0").replace('/', "~1");
                    walk(x, &format!("{}/{}", pointer, key), out);
                }
            }
            Json::Array(items) => {
                for (i, x) in items.iter().enumerate() {
                    walk(x, &format!("{}/{}", pointer, i), out);
                }
            }
            _ => {}
        }
    }
    let mut out = Vec::new();
    walk(value, "", &mut out);
    out
}

/// The section ids of the headings of `markdown` (`<!--[ID]-->`).
#[allow(dead_code)]
fn heading_ids(markdown: &str) -> Vec<String> {
    markdown
        .lines()
        .filter(|l| l.starts_with('#'))
        .filter_map(|l| {
            let st = l.find("<!--[")? + 5;
            let e = l[st..].find("]-->")? + st;
            Some(l[st..e].to_string())
        })
        .collect()
}

/// The outcome of case `c`, in the shape of its `expect`.
fn run_case(c: &Json, x: &EmbeddedCtx) -> Json {
    let res = x.resolver(c);
    let path = gs(c, "path");
    let name = gs(c, "name");
    match gs(c, "kind").as_str() {
        "parse" => {
            let p = parse_embedded_yaml(&gs(c, "text"));
            let mut out = obj(vec![("ok", Json::Bool(p.ok()))]);
            if p.ok() {
                set(&mut out, "value", p.value.clone());
            } else {
                set(
                    &mut out,
                    "errors",
                    Json::Array(p.errors.iter().map(|(_, l)| opt_n(*l)).collect()),
                );
            }
            set(&mut out, "commentLine", opt_n(p.comment_line));
            if gb(c, "lines") && p.ok() {
                let lines: Vec<(String, Json)> = line_pointers(&p.value)
                    .into_iter()
                    .filter_map(|ptr| p.lines.get(&ptr).map(|n| (ptr, Json::Int(*n as i64))))
                    .collect();
                set(&mut out, "lines", Json::Object(lines));
            }
            out
        }
        kind @ ("write" | "rewrite") => {
            let def = content_of(get(Some(c), "content"));
            let view = embedded_schema_view(def.as_ref(), &res);
            if kind == "write" {
                let value = get(Some(c), "value").cloned().unwrap_or(Json::Null);
                let text = write_embedded_yaml(&value, view.as_ref());
                let back = parse_embedded_yaml(&text);
                assert!(
                    back.ok() && same(&back.value, &value),
                    "{}: the written text does not read back",
                    name
                );
                return obj(vec![("text", s(&text))]);
            }
            let text = gs(c, "text");
            let written = write_embedded_yaml(&parse_embedded_yaml(&text).value, view.as_ref());
            obj(vec![
                ("unchanged", Json::Bool(written == text)),
                ("text", s(&written)),
            ])
        }
        "check" => {
            let first = match get(Some(c), "firstLine") {
                Some(_) => gi(c, "firstLine") as usize,
                None => 1,
            };
            let def = content_of(get(Some(c), "content")).unwrap_or_default();
            obj(vec![(
                "findings",
                findings(&check_embedded_yaml(
                    &gs(c, "text"),
                    &def,
                    &res,
                    &gs(c, "sectionId"),
                    first,
                )),
            )])
        }
        "setEmbedded" => {
            let mut doc = stored(c);
            let value = get(Some(c), "value").cloned().unwrap_or(Json::Null);
            match spec_set_embedded(&mut doc, &path, &value, &x.model, Some(&res)) {
                Err(refused) => obj(vec![
                    ("refused", s(&refused.code)),
                    ("findings", findings(&refused.findings)),
                    ("stored", stored_at(&doc, &path)),
                ]),
                Ok(()) => obj(vec![("text", stored_at(&doc, &path))]),
            }
        }
        "embedded" => match spec_embedded(&stored(c), &path) {
            Err(refused) => obj(vec![("error", s(&refused.code))]),
            Ok(value) => obj(vec![("value", value.unwrap_or(Json::Null))]),
        },
        "entry" => {
            let entry = spec_embedded_entry(&stored(c), &path, &gs(c, "key"), &x.model)
                .unwrap_or_else(|e| panic!("{}: {}", name, e));
            obj(vec![("entry", entry.unwrap_or(Json::Null))])
        }
        "validate" => {
            let doc = with_content(c);
            let errors = validate_document_with_schemas(&x.model, &doc, Some(&res))
                .into_iter()
                .map(|e| {
                    obj(vec![
                        ("path", s(&e.path)),
                        ("code", s(&e.code)),
                        ("line", opt_n(e.line)),
                        ("message", message(&e.message)),
                        ("warning", Json::Bool(e.is_warning())),
                    ])
                })
                .collect();
            obj(vec![("errors", Json::Array(errors))])
        }
        kind @ ("yaml" | "yamlMarkdown") => {
            let yaml = gs(c, "yaml");
            let decoded = decode_yaml_with_schemas(&yaml, &x.tree, Some(&res))
                .unwrap_or_else(|e| panic!("decode: {:?}", e));
            if kind == "yaml" {
                let encoded =
                    encode_yaml_with_schemas(&decoded.document, &x.tree, "", None, Some(&res))
                        .unwrap_or_else(|e| panic!("encode: {:?}", e));
                return obj(vec![
                    ("content", content_store(&decoded.document)),
                    ("encoded", s(&encoded)),
                ]);
            }
            let markdown = SpecDocumentMarkdown::new(&x.model, &decoded.document)
                .export_root(&x.model.roots[0])
                .unwrap_or_else(|e| panic!("export: {}", e));
            let mut back = SpecDocument::new();
            let parsed = SpecDocumentMarkdown::new(&x.model, &back).parse(&markdown);
            back.apply_markdown_result(&parsed, false)
                .unwrap_or_else(|e| panic!("apply: {}", e));
            let again =
                encode_yaml_with_schemas(&back, &x.tree, &decoded.model_version, None, Some(&res))
                    .unwrap_or_else(|e| panic!("encode: {:?}", e));
            obj(vec![
                ("markdown", s(&markdown)),
                ("unchanged", Json::Bool(again == yaml)),
                ("yaml", s(&again)),
            ])
        }
        "markdown" => {
            let mut doc = SpecDocument::new();
            let parsed = SpecDocumentMarkdown::new(&x.model, &doc).parse(&gs(c, "markdown"));
            doc.apply_markdown_result(&parsed, true)
                .unwrap_or_else(|e| panic!("apply: {}", e));
            let exported = SpecDocumentMarkdown::new(&x.model, &doc)
                .export_root(&x.model.roots[0])
                .unwrap_or_else(|e| panic!("export: {}", e));
            obj(vec![
                ("content", content_store(&doc)),
                ("exported", s(&exported)),
            ])
        }
        "docspecs" => {
            let schema = DocSpecsSchema::from_yaml_text(&x.docspecs_schema)
                .expect("the embedded cases' DocSpecs schema");
            let violations = DocSpecsValidator::new(schema)
                .with_schemas(res)
                .validate_markdown(&gs(c, "markdown"))
                .into_iter()
                .filter(|v| v.rule.starts_with("embedded"))
                .map(|v| {
                    obj(vec![
                        ("rule", s(&v.rule)),
                        (
                            "sectionId",
                            if v.section_id.is_empty() {
                                Json::Null
                            } else {
                                s(&v.section_id)
                            },
                        ),
                        ("line", Json::Int(v.line as i64)),
                        ("message", message(&v.message)),
                        ("warning", Json::Bool(v.is_warning())),
                    ])
                })
                .collect();
            obj(vec![("violations", Json::Array(violations))])
        }
        "docspecsSchema" => obj(vec![(
            "error",
            match DocSpecsSchema::from_yaml_text(&gs(c, "schema")) {
                Ok(_) => Json::Null,
                Err(e) => s(&e),
            },
        )]),
        "boundWrite" => {
            let mut doc = with_content(c);
            doc.set_embedded_binding(Some(Rc::new(SpecEmbeddedBinding::new(
                &x.model,
                Some(&res),
            ))));
            let mut results = Vec::new();
            for w in list(get(Some(c), "writes")) {
                let p = gs(&w, "path");
                match doc.try_set_content(&p, &gs(&w, "text")) {
                    Err(refused) => results.push(obj(vec![
                        ("refused", s(&refused.code)),
                        ("message", message(&refused.message)),
                    ])),
                    Ok(()) => results.push(obj(vec![("text", stored_at(&doc, &p))])),
                }
            }
            obj(vec![("results", Json::Array(results))])
        }
        "review" => {
            let mut doc = with_content(c);
            doc.set_embedded_binding(Some(Rc::new(SpecEmbeddedBinding::new(
                &x.model,
                Some(&res),
            ))));
            let report = {
                let mut review = SpecReviewAnnotations::new(&mut doc);
                match gs(c, "op").as_str() {
                    "acceptAll" => review.accept_all_marks(None),
                    "rejectAll" => review.reject_all_marks(None),
                    _ => review
                        .remove_all_annotations()
                        .unwrap_or_else(|e| panic!("removeAll: {}", e.message)),
                }
            };
            let applied = report.applied.iter().map(|a| s(&a.path)).collect();
            let refused = report
                .refused
                .iter()
                .map(|r| {
                    obj(vec![
                        ("path", s(&r.path)),
                        ("code", s(&r.code)),
                        ("message", s(&r.message)),
                    ])
                })
                .collect();
            obj(vec![
                ("applied", Json::Array(applied)),
                ("refused", Json::Array(refused)),
                ("content", content_store(&doc)),
            ])
        }
        "resolve" => {
            let Some(found) = res.resolve(&gs(c, "schema")) else {
                return obj(vec![("found", Json::Bool(false))]);
            };
            let mut out = obj(vec![
                ("found", Json::Bool(true)),
                ("source", s(&found.source)),
            ]);
            let file = found.file.as_deref().map(|f| x.relative(f));
            if found.uri.starts_with("file:") {
                set(&mut out, "file", s(&file.clone().unwrap_or_default()));
            } else {
                set(&mut out, "uri", s(&found.uri));
            }
            if found.source == "override" {
                set(&mut out, "file", s(&file.unwrap_or_default()));
            }
            out
        }
        other => panic!("unknown embedded case kind {}", other),
    }
}

fn finding_lines(out: &mut String, tag: &str, list_value: Option<&Json>) {
    for f in list(list_value) {
        let code = get(Some(&f), "code").or_else(|| get(Some(&f), "rule"));
        out.push_str(&format!(
            "{}\t{}\t{}\t{}\n",
            tag,
            dart(code),
            opt(get(Some(&f), "line")),
            opt(get(Some(&f), "message"))
        ));
    }
}

/// The log of every case, as `embeddedLog` of the Dart runner writes it.
fn embedded_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    let mut w = |line: String| {
        b.push_str(&line);
        b.push('\n');
    };
    w("# TomSpecs SOM embedded sections — corpus/embedded_cases.json.".to_string());
    w("# Dart and TypeScript must emit byte-identical output.".to_string());
    w("FORMAT\t1".to_string());
    let mut out = b;
    for (i, c) in cases.iter().enumerate() {
        let e = &outcomes[i];
        let kind = gs(c, "kind");
        let g = |k: &str| get(Some(e), k);
        let mut w = |line: String| {
            out.push_str(&line);
            out.push('\n');
        };
        w(format!("CASE\t{}\t{}\t{}", i, kind, gs(c, "name")));
        match kind.as_str() {
            "parse" => {
                w(format!("OK\t{}", dart(g("ok"))));
                if gb(e, "ok") {
                    w(format!(
                        "VALUE\t{}",
                        text(g("value").unwrap_or(&Json::Null))
                    ));
                }
                for err in list(g("errors")) {
                    w(format!("ERROR\t{}", opt(Some(&err))));
                }
                w(format!("COMMENT\t{}", opt(g("commentLine"))));
                if let Some(Json::Object(lines)) = g("lines") {
                    for (k, v) in lines {
                        let key = if k.is_empty() { "/" } else { k.as_str() };
                        w(format!("LINE\t{}\t{}", key, dart(Some(v))));
                    }
                }
            }
            "write" => w(format!("TEXT\t{}", esc(&gs(e, "text")))),
            "rewrite" => {
                w(format!("TEXT\t{}", esc(&gs(e, "text"))));
                w(format!("UNCHANGED\t{}", dart(g("unchanged"))));
            }
            "check" => {
                let mut tmp = String::new();
                finding_lines(&mut tmp, "F", g("findings"));
                out.push_str(&tmp);
            }
            "setEmbedded" => {
                if g("refused").is_some() {
                    w(format!("REFUSED\t{}", dart(g("refused"))));
                    let mut tmp = String::new();
                    finding_lines(&mut tmp, "F", g("findings"));
                    out.push_str(&tmp);
                    out.push_str(&format!("STORED\t{}\n", opt(g("stored"))));
                } else {
                    w(format!("TEXT\t{}", opt(g("text"))));
                }
            }
            "embedded" => {
                if g("error").is_some() {
                    w(format!("ERROR\t{}", dart(g("error"))));
                } else {
                    w(format!(
                        "VALUE\t{}",
                        text(g("value").unwrap_or(&Json::Null))
                    ));
                }
            }
            "entry" => w(format!(
                "ENTRY\t{}",
                text(g("entry").unwrap_or(&Json::Null))
            )),
            "validate" => {
                for f in list(g("errors")) {
                    let f = Some(&f);
                    w(format!(
                        "E\t{}\t{}\t{}\t{}\t{}",
                        dart(get(f, "path")),
                        dart(get(f, "code")),
                        opt(get(f, "line")),
                        dart(get(f, "warning")),
                        opt(get(f, "message"))
                    ));
                }
            }
            "yaml" | "markdown" => {
                if let Some(Json::Object(content)) = g("content") {
                    for (k, v) in content {
                        w(format!("C\t{}\t{}", k, esc(&dart(Some(v)))));
                    }
                }
                if kind == "yaml" {
                    w(format!("ENCODED\t{}", esc(&gs(e, "encoded"))));
                } else {
                    w(format!("EXPORTED\t{}", esc(&gs(e, "exported"))));
                }
            }
            "yamlMarkdown" => {
                w(format!("MARKDOWN\t{}", esc(&gs(e, "markdown"))));
                w(format!("YAML\t{}", esc(&gs(e, "yaml"))));
                w(format!("UNCHANGED\t{}", dart(g("unchanged"))));
            }
            "docspecs" => {
                for f in list(g("violations")) {
                    let f = Some(&f);
                    w(format!(
                        "V\t{}\t{}\t{}\t{}\t{}",
                        dart(get(f, "rule")),
                        opt(get(f, "sectionId")),
                        dart(get(f, "line")),
                        dart(get(f, "warning")),
                        opt(get(f, "message"))
                    ));
                }
            }
            "docspecsSchema" => w(format!("ERROR\t{}", opt(g("error")))),
            "boundWrite" => {
                for (k, r) in list(g("results")).iter().enumerate() {
                    let r = Some(r);
                    if get(r, "refused").is_some_and(|x| *x != Json::Null) {
                        w(format!(
                            "W\t{}\tREFUSED\t{}\t{}",
                            k,
                            dart(get(r, "refused")),
                            opt(get(r, "message"))
                        ));
                    } else {
                        w(format!("W\t{}\tTEXT\t{}", k, opt(get(r, "text"))));
                    }
                }
            }
            "review" => {
                for a in list(g("applied")) {
                    w(format!("APPLIED\t{}", dart(Some(&a))));
                }
                for r in list(g("refused")) {
                    let r = Some(&r);
                    w(format!(
                        "REFUSED\t{}\t{}\t{}",
                        dart(get(r, "path")),
                        dart(get(r, "code")),
                        opt(get(r, "message"))
                    ));
                }
                if let Some(Json::Object(content)) = g("content") {
                    for (k, v) in content {
                        w(format!("C\t{}\t{}", k, esc(&dart(Some(v)))));
                    }
                }
            }
            "resolve" => w(format!(
                "FOUND\t{}\t{}\t{}\t{}",
                dart(g("found")),
                opt(g("source")),
                opt(g("uri")),
                opt(g("file"))
            )),
            _ => {}
        }
    }
    out
}

/// Replays every case of `embedded_cases.json`.
pub(super) fn test_embedded(c: &mut Checker) {
    let file = read_json("embedded_cases.json");
    let model = SpecModel::from_json(&read_json(&file.str_or("model")));
    let tree = build_som_meta_tree(&model, "").expect("the embedded model's meta tree");
    let x = EmbeddedCtx {
        corpus: corpus_dir().to_string_lossy().into_owned(),
        model,
        override_dirs: str_list(file.get("overrideDirs")),
        docspecs_schema: file.str_or("docspecsSchema"),
        tree,
    };
    let cases = list(file.get("cases"));
    c.check("embedded.cases", !cases.is_empty(), "no cases");
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let name = format!("embedded.{}", gs(case, "name"));
        let outcome = run_case(case, &x);
        let want = case.get("expect").cloned().unwrap_or(Json::Null);
        c.check(
            &name,
            same(&outcome, &want),
            &format!("got {} want {}", text(&outcome), text(&want)),
        );
        outcomes.push(outcome);
    }
    println!("embedded: {} cases replayed", cases.len());
    check_log(
        c,
        "embedded",
        "embedded",
        &embedded_log(&cases, &outcomes),
        "UPDATE_EMBEDDED",
    );
}
