//! The release-checks tier of the conformance corpus
//! (`tom_specs_model_rules.md` §2.7, the release document `PRM` and its
//! checks; SOM §11.2 and SOM §12.3, the heading change ids `changes`):
//! `release_check_cases.json`, its model `release.meta.json`, its documents
//! `release/release.sbp.tomspecs.yaml` and `release/release.prm.tomspecs.yaml`,
//! replayed as the Dart reference (`release_case_runner.dart`) replays them:
//! every case's outcome against its `expect` (compact JSON, key order
//! included), and the log of the outcomes — `golden/release/rust.log` —
//! against the committed file and byte for byte against
//! `golden/release/dart.log`.
//!
//! `UPDATE_RELEASE=1` rewrites `rust.log` from the outcomes.

use std::cell::RefCell;
use std::rc::Rc;

#[allow(unused_imports)]
use super::conformance_log::{
    check_log, dart, esc, gb, get, gi, gs, gs_opt, list, obj, opt, opt_n, opt_s, s, same, set,
    str_list, strs, text,
};
use super::*;

use tom_som_rust_runtime::{
    read_spec_release, release_category_condition, release_category_table_json, release_checks,
    release_line_findings, spec_json_encode, spec_set_embedded, SpecDocumentSet, SpecRelease,
    SpecReleaseFinding, SPEC_CHANGE_CATEGORIES, SPEC_RELEASE_KINDS,
    SPEC_VALIDATION_CODE_CHANGES_MALFORMED,
};

/// The model of the case file and its meta trees (the dependency double
/// check's runner reads its releases with it too).
pub(super) struct RelCtx {
    pub(super) model: SpecModel,
    trees: RefCell<HashMap<String, Rc<SomMetaTree>>>,
}

impl RelCtx {
    /// The context of `model`.
    pub(super) fn new(model: SpecModel) -> RelCtx {
        RelCtx {
            model,
            trees: RefCell::new(HashMap::new()),
        }
    }

    fn tree(&self, root_type: &str) -> Rc<SomMetaTree> {
        if let Some(t) = self.trees.borrow().get(root_type) {
            return t.clone();
        }
        let t = Rc::new(
            build_som_meta_tree(&self.model, root_type)
                .unwrap_or_else(|e| panic!("meta tree {}: {}", root_type, e)),
        );
        self.trees
            .borrow_mut()
            .insert(root_type.to_string(), t.clone());
        t
    }

    /// The root type of the YAML `text`: the root whose `<id> <type>:` key it
    /// holds at the start of a line.
    fn root_of(&self, text: &str) -> String {
        for r in &self.model.roots {
            let key = format!("{} {}:", r.section_id, r.type_);
            if text
                .split('\n')
                .any(|line| line.trim_start_matches([' ', '\t']).starts_with(&key))
            {
                return r.type_.clone();
            }
        }
        panic!("no root of the model")
    }

    /// The document of the corpus file, read from YAML.
    fn load(&self, file: &str) -> SpecDocument {
        let text = read_corpus(file);
        SpecDocument::from_yaml(&text, &self.tree(&self.root_of(&text)))
            .unwrap_or_else(|e| panic!("{}: {:?}", file, e))
    }

    /// The documents of `files`, each named by its file name, with `edits`
    /// applied; `name`, given for one file, renames its document.
    pub(super) fn documents(
        &self,
        files: &[String],
        edits: Option<&Json>,
        name: Option<String>,
    ) -> Vec<(String, SpecDocument)> {
        let mut docs: Vec<(String, SpecDocument)> = files
            .iter()
            .map(|f| {
                (
                    f[f.rfind('/').map_or(0, |i| i + 1)..].to_string(),
                    self.load(f),
                )
            })
            .collect();
        for e in list(edits) {
            let d = &mut docs
                .iter_mut()
                .find(|(n, _)| *n == gs(&e, "document"))
                .unwrap_or_else(|| panic!("edit of an unknown document {}", gs(&e, "document")))
                .1;
            let p = gs(&e, "path");
            match gs(&e, "op").as_str() {
                "formField" => d.set_form_field(&p, &gs(&e, "field"), &gs(&e, "value")),
                "content" => d
                    .try_set_content(&p, &gs(&e, "value"))
                    .unwrap_or_else(|x| panic!("{}", x.message)),
                "embedded" => spec_set_embedded(
                    d,
                    &p,
                    get(Some(&e), "value").unwrap_or(&Json::Null),
                    &self.model,
                    None,
                )
                .unwrap_or_else(|x| panic!("{}", x.message)),
                "changes" => d.set_changes(&p, &str_list(get(Some(&e), "value"))),
                "clear" => d.remove_values_under(&p),
                "removeItem" => {
                    d.remove_list_item(&p);
                }
                op => panic!("unknown edit {}", op),
            }
        }
        if let Some(name) = name {
            assert!(docs.len() == 1, "a renamed release holds one document");
            docs[0].0 = name;
        }
        docs
    }

    pub(super) fn set(
        &self,
        files: &[String],
        edits: Option<&Json>,
        name: Option<String>,
    ) -> SpecDocumentSet<'_> {
        SpecDocumentSet::from_fragments(&self.model, self.documents(files, edits, name))
            .unwrap_or_else(|e| panic!("{}", e.message))
    }

    pub(super) fn release(&self, set: &SpecDocumentSet<'_>) -> Option<SpecRelease> {
        read_spec_release(set).unwrap_or_else(|e| panic!("{}", e))
    }

    fn encode(&self, doc: &SpecDocument, root_type: &str) -> String {
        encode_yaml(doc, &self.tree(root_type), "").unwrap_or_else(|e| panic!("encode: {:?}", e))
    }

    fn read_markdown(&self, text: &str) -> SpecDocument {
        SpecDocument::from_markdown(text, &self.model).document
    }
}

// --- compact JSON -------------------------------------------------------------

fn js(v: &str) -> String {
    spec_json_encode(&Json::Str(v.to_string()))
}

fn jarr(items: &[String]) -> String {
    format!("[{}]", items.join(","))
}

fn jstrs(items: &[String]) -> String {
    jarr(&items.iter().map(|i| js(i)).collect::<Vec<_>>())
}

fn jobj(kv: &[(&str, String)]) -> String {
    format!(
        "{{{}}}",
        kv.iter()
            .map(|(k, v)| format!("{}:{}", js(k), v))
            .collect::<Vec<_>>()
            .join(",")
    )
}

fn findings_json(f: &[SpecReleaseFinding]) -> String {
    jarr(&f.iter().map(|x| x.to_json()).collect::<Vec<_>>())
}

fn changes_of(doc: &SpecDocument) -> String {
    let kv: Vec<(String, String)> = doc
        .changes_paths()
        .into_iter()
        .map(|p| {
            let items = doc.changes(&p).unwrap_or_default();
            (p, jstrs(&items))
        })
        .collect();
    format!(
        "{{{}}}",
        kv.iter()
            .map(|(k, v)| format!("{}:{}", js(k), v))
            .collect::<Vec<_>>()
            .join(",")
    )
}

/// The outcome of the case `c` as compact JSON.
fn run_case(x: &RelCtx, c: &Json) -> String {
    let files = |v: &Json| str_list(get(Some(v), "documents"));
    let out: Vec<(&str, String)> = match gs(c, "kind").as_str() {
        "categoryTable" => {
            let mut cells = Vec::new();
            for k in SPEC_RELEASE_KINDS {
                for g in SPEC_CHANGE_CATEGORIES {
                    let cond = release_category_condition(k, g).map_or("null".to_string(), js);
                    cells.push(jarr(&[js(k), js(g), cond]));
                }
            }
            let kinds: Vec<String> = SPEC_RELEASE_KINDS.iter().map(|k| k.to_string()).collect();
            let categories: Vec<String> = SPEC_CHANGE_CATEGORIES
                .iter()
                .map(|k| k.to_string())
                .collect();
            vec![
                ("kinds", jstrs(&kinds)),
                ("categories", jstrs(&categories)),
                ("cells", jarr(&cells)),
            ]
        }
        "read" => {
            let set = x.set(&files(c), get(Some(c), "edits"), None);
            let v = x.release(&set).map_or("null".to_string(), |r| r.to_json());
            vec![("release", v)]
        }
        "checks" => {
            let set = x.set(&files(c), get(Some(c), "edits"), None);
            let f = release_checks(&set, gb(c, "atGate")).unwrap_or_else(|e| panic!("{}", e));
            vec![("findings", findings_json(&f))]
        }
        "line" => {
            let mut releases: Vec<SpecRelease> = Vec::new();
            for r in list(get(Some(c), "releases")) {
                let set = x.set(&files(&r), get(Some(&r), "edits"), gs_opt(&r, "name"));
                releases.push(x.release(&set).expect("a line release without a PRM"));
            }
            let refs: Vec<&SpecRelease> = releases.iter().collect();
            vec![("findings", findings_json(&release_line_findings(&refs)))]
        }
        "set" => {
            let docs: Vec<(String, SpecDocument)> = list(get(Some(c), "documents"))
                .iter()
                .map(|d| (gs(d, "name"), x.load(&gs(d, "file"))))
                .collect();
            let result = if gb(c, "assemble") {
                SpecDocumentSet::from_fragments(&x.model, docs).map(|_| ())
            } else {
                SpecDocumentSet::new(&x.model, docs).map(|_| ())
            };
            let refused = match result {
                Ok(()) => "null".to_string(),
                Err(se) => {
                    let mut kv = vec![
                        ("refusal", js(se.refusal.name())),
                        ("documents", jstrs(&se.documents)),
                    ];
                    if !se.class_name.is_empty() {
                        kv.push(("className", js(&se.class_name)));
                    }
                    jobj(&kv)
                }
            };
            vec![("refused", refused)]
        }
        "changes" => {
            let file = gs(c, "document");
            let doc = x
                .documents(std::slice::from_ref(&file), get(Some(c), "edits"), None)
                .remove(0)
                .1;
            let root = x
                .model
                .roots
                .iter()
                .find(|r| doc.has_values_under(&r.section_id))
                .unwrap_or_else(|| panic!("{}: no root holds a value", file));
            let yaml = x.encode(&doc, &root.type_);
            let markdown = doc
                .to_markdown(&x.model, Some(&root.type_))
                .unwrap_or_else(|e| panic!("{}", e));
            let again = x.encode(&x.read_markdown(&markdown), &root.type_);
            vec![
                ("yaml", js(&yaml)),
                ("markdown", js(&markdown)),
                ("changes", changes_of(&doc)),
                ("again", (again == yaml).to_string()),
            ]
        }
        "parseChanges" => {
            let doc = x.read_markdown(&gs(c, "markdown"));
            vec![
                ("changes", changes_of(&doc)),
                ("yaml", js(&x.encode(&doc, "D00SolutionBlueprint"))),
            ]
        }
        "validate" => {
            let doc = x
                .documents(&[gs(c, "document")], get(Some(c), "edits"), None)
                .remove(0)
                .1;
            let errors: Vec<String> = validate_document(&x.model, &doc)
                .into_iter()
                .filter(|e| e.code == SPEC_VALIDATION_CODE_CHANGES_MALFORMED)
                .map(|e| {
                    jobj(&[
                        ("path", js(&e.path)),
                        ("code", js(&e.code)),
                        ("message", js(&e.message)),
                    ])
                })
                .collect();
            vec![("errors", jarr(&errors))]
        }
        kind => panic!("unknown case kind {}", kind),
    };
    jobj(&out)
}

// --- the log ------------------------------------------------------------------

fn at(v: Option<&Json>, i: usize) -> Option<Json> {
    list(v).get(i).cloned()
}

/// The log of every case, as `releaseLog` of the Dart runner writes it.
fn release_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut out = String::new();
    let mut w = |line: String| {
        out.push_str(&line);
        out.push('\n');
    };
    w("# TomSpecs SOM release checks — corpus/release_check_cases.json.".to_string());
    w("# Dart and TypeScript must emit byte-identical output.".to_string());
    w("FORMAT\t1".to_string());
    for (i, c) in cases.iter().enumerate() {
        let e = &outcomes[i];
        let kind = gs(c, "kind");
        let g = |k: &str| get(Some(e), k);
        w(format!("CASE\t{}\t{}\t{}", i, kind, gs(c, "name")));
        match kind.as_str() {
            "categoryTable" => {
                for l in list(g("cells")) {
                    w(format!(
                        "CELL\t{}\t{}\t{}",
                        dart(at(Some(&l), 0).as_ref()),
                        dart(at(Some(&l), 1).as_ref()),
                        opt(at(Some(&l), 2).as_ref())
                    ));
                }
            }
            "read" => w(format!(
                "RELEASE\t{}",
                text(g("release").unwrap_or(&Json::Null))
            )),
            "checks" | "line" => {
                let findings = list(g("findings"));
                for f in &findings {
                    let f = Some(f);
                    w(format!(
                        "F\t{}\t{}\t{}\t{}\t{}\t{}\t{}",
                        dart(get(f, "code")),
                        dart(get(f, "severity")),
                        opt(get(f, "document")),
                        opt(get(f, "path")),
                        opt(get(f, "field")),
                        opt(get(f, "concerns")),
                        opt(get(f, "message"))
                    ));
                }
                w(format!("COUNT\t{}", findings.len()));
            }
            "set" => match g("refused") {
                None | Some(Json::Null) => w("REFUSED\t-".to_string()),
                Some(r) => w(format!(
                    "REFUSED\t{}\t{}",
                    dart(get(Some(r), "refusal")),
                    str_list(get(Some(r), "documents")).join(",")
                )),
            },
            "changes" | "parseChanges" => {
                if let Some(Json::Object(changes)) = g("changes") {
                    for (k, v) in changes {
                        w(format!(
                            "CHANGES\t{}\t{}",
                            k,
                            esc(&str_list(Some(v)).join(","))
                        ));
                    }
                }
                w(format!("YAML\t{}", esc(&gs(e, "yaml"))));
                if kind == "changes" {
                    w(format!("MARKDOWN\t{}", esc(&gs(e, "markdown"))));
                    w(format!("AGAIN\t{}", dart(g("again"))));
                }
            }
            "validate" => {
                for f in list(g("errors")) {
                    let f = Some(&f);
                    w(format!(
                        "E\t{}\t{}\t{}",
                        dart(get(f, "path")),
                        dart(get(f, "code")),
                        opt(get(f, "message"))
                    ));
                }
            }
            _ => {}
        }
    }
    out
}

/// Replays `release_check_cases.json`, every case kind.
pub(super) fn test_release(c: &mut Checker) {
    let file = read_json("release_check_cases.json");
    let model = SpecModel::from_json(&read_json(&file.str_or("model")));
    let x = RelCtx::new(model);
    let table = release_category_table_json();
    let file_table = text(file.get("categoryTable").unwrap_or(&Json::Null));
    c.check(
        "release.categoryTable == RELEASE_CATEGORY_TABLE",
        table == file_table,
        &format!("got {} want {}", table, file_table),
    );
    let cases = list(file.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let name = format!("release.{}", gs(case, "name"));
        let result = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| run_case(&x, case)));
        let outcome_text = match result {
            Ok(t) => t,
            Err(e) => {
                let why = e
                    .downcast_ref::<String>()
                    .cloned()
                    .or_else(|| e.downcast_ref::<&str>().map(|s| s.to_string()))
                    .unwrap_or_default();
                c.check(&name, false, &format!("threw {}", why));
                outcomes.push(Json::Object(Vec::new()));
                continue;
            }
        };
        let outcome = match Json::parse(&outcome_text) {
            Ok(v) => v,
            Err(e) => {
                c.check(&name, false, &format!("outcome is no JSON: {}", e));
                outcomes.push(Json::Object(Vec::new()));
                continue;
            }
        };
        let got = text(&outcome);
        let want = text(case.get("expect").unwrap_or(&Json::Null));
        c.check(&name, got == want, &format!("got {} want {}", got, want));
        outcomes.push(outcome);
    }
    println!("release: {} cases replayed", cases.len());
    check_log(
        c,
        "release",
        "release",
        &release_log(&cases, &outcomes),
        "UPDATE_RELEASE",
    );
}
