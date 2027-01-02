//! The release-folder tier of the conformance corpus
//! (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-FLD-INI, §RCY-PAR-ONE;
//! `tom_specs_model_rules.md` §2.7): `create_release_folder` — the base's
//! documents stripped of their heading change ids, the new `PRM` with its
//! release part and the base's open state, and the refusals —
//! `release_folder_cases.json`, replayed as the Dart reference
//! (`release_folder_case_runner.dart`) replays it: every case's outcome
//! against its `expect` (compact JSON, key order included), and the log of
//! the outcomes — `golden/release_folder/rust.log` — against the committed
//! file and byte for byte against `golden/release_folder/dart.log`.
//!
//! `UPDATE_RELEASE_FOLDER=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.
//!
//! The context [`FolderCtx`] (the release tier's model, its meta trees and
//! the corpus documents read from YAML) is shared with the change-set and
//! consolidation runners.

use std::cell::RefCell;
use std::rc::Rc;

use super::conformance_log::{
    check_log_or_corpus, esc, get, gs, gs_opt, list, opt, str_list, text,
};
use super::*;

use tom_som_rust_runtime::{
    compare_release_versions, create_release_folder, read_spec_release, release_version_bump,
    spec_set_embedded, SpecDocumentSet, SpecRelease, SpecReleaseFolderBase,
    SpecReleaseFolderRequest,
};

/// The release tier's model and its meta trees.
pub(super) struct FolderCtx {
    pub(super) model: SpecModel,
    trees: RefCell<HashMap<String, Rc<SomMetaTree>>>,
}

impl FolderCtx {
    /// The context of the case file `file` (its `model`).
    pub(super) fn of(file: &Json) -> FolderCtx {
        FolderCtx {
            model: SpecModel::from_json(&read_json(&file.str_or("model"))),
            trees: RefCell::new(HashMap::new()),
        }
    }

    pub(super) fn tree(&self, root_type: &str) -> Rc<SomMetaTree> {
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

    /// The corpus file `file`, read from YAML (its root found by its
    /// `<id> <type>:` key at the start of a line).
    pub(super) fn load(&self, file: &str) -> SpecDocument {
        let text = read_corpus(file);
        let root = self
            .model
            .roots
            .iter()
            .find(|r| {
                let key = format!("{} {}:", r.section_id, r.type_);
                text.split('\n')
                    .any(|l| l.trim_start_matches([' ', '\t']).starts_with(&key))
            })
            .map(|r| r.type_.clone())
            .unwrap_or_else(|| panic!("no root of the model in {}", file));
        SpecDocument::from_yaml(&text, &self.tree(&root))
            .unwrap_or_else(|e| panic!("{}: {:?}", file, e))
    }

    /// The corpus file `file` read, its `edits` applied (formField,
    /// embedded, raw, changes, clear, addItem, content, removeItem).
    pub(super) fn load_edited(&self, file: &str, edits: Option<&Json>) -> SpecDocument {
        let mut doc = self.load(file);
        self.edit(&mut doc, edits);
        doc
    }

    pub(super) fn edit(&self, doc: &mut SpecDocument, edits: Option<&Json>) {
        for e in list(edits) {
            let p = gs(&e, "path");
            match gs(&e, "op").as_str() {
                "formField" => doc.set_form_field(&p, &gs(&e, "field"), &gs(&e, "value")),
                "embedded" => spec_set_embedded(
                    doc,
                    &p,
                    get(Some(&e), "value").unwrap_or(&Json::Null),
                    &self.model,
                    None,
                )
                .unwrap_or_else(|x| panic!("{}", x.message)),
                "raw" => {
                    let binding = doc.embedded_binding();
                    doc.set_embedded_binding(None);
                    doc.set_content(&p, &gs(&e, "value"));
                    doc.set_embedded_binding(binding);
                }
                "content" => doc
                    .try_set_content(&p, &gs(&e, "value"))
                    .unwrap_or_else(|x| panic!("{}", x.message)),
                "changes" => doc.set_changes(&p, &str_list(get(Some(&e), "value"))),
                "clear" => doc.remove_values_under(&p),
                "addItem" => {
                    doc.add_list_item_with_section_id(&p, &gs(&e, "sectionId"))
                        .unwrap_or_else(|x| panic!("addItem {}: {:?}", p, x));
                }
                "removeItem" => {
                    doc.remove_list_item(&p);
                }
                op => panic!("unknown edit {}", op),
            }
        }
    }

    /// `doc` as YAML: its root's tree, no model version stamp.
    pub(super) fn yaml(&self, doc: &SpecDocument) -> String {
        let root = self
            .model
            .roots
            .iter()
            .find(|r| doc.has_values_under(&r.section_id))
            .map(|r| r.type_.clone())
            .expect("a document without a root");
        encode_yaml(doc, &self.tree(&root), "").unwrap_or_else(|e| panic!("encode: {:?}", e))
    }

    /// The release of the one document `doc`, named `name` in its set.
    pub(super) fn release_of(&self, name: &str, doc: SpecDocument) -> SpecRelease {
        let set = SpecDocumentSet::new(&self.model, vec![(name.to_string(), doc)])
            .unwrap_or_else(|e| panic!("{}", e));
        read_spec_release(&set)
            .unwrap_or_else(|e| panic!("{}", e))
            .expect("a release")
    }
}

/// Runs `cases` with `run`, each outcome against its `expect` (a panic
/// fails the case and leaves an empty outcome).
pub(super) fn replay(
    c: &mut Checker,
    prefix: &str,
    cases: &[Json],
    run: impl Fn(&Json) -> Json,
) -> Vec<Json> {
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in cases {
        let name = format!("{}.{}", prefix, gs(case, "name"));
        match std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| run(case))) {
            Ok(outcome) => {
                let got = text(&outcome);
                let want = text(case.get("expect").unwrap_or(&Json::Null));
                c.check(&name, got == want, &format!("got {} want {}", got, want));
                outcomes.push(outcome);
            }
            Err(e) => {
                let why = e
                    .downcast_ref::<String>()
                    .cloned()
                    .or_else(|| e.downcast_ref::<&str>().map(|s| s.to_string()))
                    .unwrap_or_default();
                c.check(&name, false, &format!("threw {}", why));
                outcomes.push(Json::Object(Vec::new()));
            }
        }
    }
    outcomes
}

fn s(v: &str) -> Json {
    Json::Str(v.to_string())
}

fn obj(kv: Vec<(&str, Json)>) -> Json {
    Json::Object(kv.into_iter().map(|(k, v)| (k.to_string(), v)).collect())
}

/// The outcome of the case `c`, in the shape of its `expect`.
fn run_case(x: &FolderCtx, c: &Json) -> Json {
    match gs(c, "kind").as_str() {
        "versions" => {
            let rows = list(c.get("pairs"))
                .iter()
                .map(|p| {
                    let p = str_list(Some(p));
                    let order = compare_release_versions(&p[1], &p[0]);
                    Json::Array(vec![
                        s(&p[0]),
                        s(&p[1]),
                        s(if order < 0 {
                            "below"
                        } else if order == 0 {
                            "equal"
                        } else {
                            "above"
                        }),
                        release_version_bump(&p[0], &p[1])
                            .map(s)
                            .unwrap_or(Json::Null),
                    ])
                })
                .collect();
            obj(vec![("rows", Json::Array(rows))])
        }
        "create" => {
            let load = |d: &Json| x.load_edited(&gs(d, "file"), d.get("edits"));
            let request = c.get("request").cloned().unwrap_or(Json::Null);
            let base = match c.get("base") {
                Some(b @ Json::Object(_)) => {
                    let prm = b.get("prm").expect("a base PRM");
                    Some(SpecReleaseFolderBase {
                        documents: list(b.get("documents"))
                            .iter()
                            .map(|d| (gs(d, "name"), load(d)))
                            .collect(),
                        prm_name: gs(prm, "name"),
                        prm: load(prm),
                    })
                }
                _ => None,
            };
            let releases: Vec<SpecRelease> = list(c.get("releases"))
                .iter()
                .map(|r| x.release_of(&gs(r, "name"), load(r)))
                .collect();
            let (line, prm_name, date, author) = (
                gs_opt(&request, "line"),
                gs_opt(&request, "prmName"),
                gs_opt(&request, "date"),
                gs_opt(&request, "author"),
            );
            let product = gs(&request, "product");
            let version = gs(&request, "version");
            let kind = gs(&request, "kind");
            let req = SpecReleaseFolderRequest {
                product: &product,
                version: &version,
                kind: &kind,
                line: line.as_deref(),
                prm_name: prm_name.as_deref(),
                date: date.as_deref(),
                author: author.as_deref(),
            };
            match create_release_folder(&x.model, &req, base.as_ref(), &releases, None) {
                Ok(folder) => obj(vec![
                    ("refused", Json::Null),
                    ("folder", folder.to_json()),
                    (
                        "documents",
                        Json::Object(
                            folder
                                .documents
                                .iter()
                                .map(|(n, d)| (n.clone(), s(&x.yaml(d))))
                                .collect(),
                        ),
                    ),
                    ("prm", s(&x.yaml(&folder.prm))),
                ]),
                Err(r) => obj(vec![
                    ("refused", r.to_json()),
                    ("folder", Json::Null),
                    ("documents", Json::Null),
                    ("prm", Json::Null),
                ]),
            }
        }
        k => panic!("unknown case kind {}", k),
    }
}

/// The log of every case, as the Dart runner's `releaseFolderLog` writes
/// it.
fn release_folder_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut out = String::new();
    let mut w = |line: String| {
        out.push_str(&line);
        out.push('\n');
    };
    w("# TomSpecs SOM release folders — corpus/release_folder_cases.json.".into());
    w("# Dart and TypeScript must emit byte-identical output.".into());
    w("FORMAT\t1".into());
    let ids = |v: Option<&Json>| {
        let l = str_list(v);
        if l.is_empty() {
            "-".to_string()
        } else {
            l.join(",")
        }
    };
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        let kind = gs(c, "kind");
        w(format!("CASE\t{}\t{}\t{}", i, kind, gs(c, "name")));
        match kind.as_str() {
            "versions" => {
                let rows = list(e.get("rows"));
                for r in &rows {
                    let r = list(Some(r));
                    w(format!(
                        "VERSION\t{}\t{}\t{}\t{}",
                        r[0].as_str().unwrap_or(""),
                        r[1].as_str().unwrap_or(""),
                        r[2].as_str().unwrap_or(""),
                        opt(Some(&r[3]))
                    ));
                }
                w(format!("COUNT\t{}", rows.len()));
            }
            "create" => {
                if let Some(r @ Json::Object(_)) = e.get("refused") {
                    w(format!(
                        "REFUSED\t{}\t{}\t{}",
                        gs(r, "code"),
                        opt(r.get("concerns")),
                        opt(r.get("message"))
                    ));
                    if let Some(set) = r.get("set").filter(|v| !matches!(v, Json::Null)) {
                        w(format!("SET\t{}", text(set)));
                    }
                    continue;
                }
                w("REFUSED\t-".into());
                let f = e.get("folder").cloned().unwrap_or(Json::Null);
                for (k, v) in f.get("release").and_then(|r| r.as_object()).unwrap_or(&[]) {
                    w(format!("RELEASE\t{}\t{}", k, opt(Some(v))));
                }
                for k in ["carried", "left"] {
                    for (key, v) in f.get(k).and_then(|r| r.as_object()).unwrap_or(&[]) {
                        w(format!("{}\t{}\t{}", k.to_uppercase(), key, ids(Some(v))));
                    }
                }
                for (key, v) in f.get("stripped").and_then(|r| r.as_object()).unwrap_or(&[]) {
                    w(format!("STRIPPED\t{}\t{}", key, ids(Some(v))));
                }
                let docs = e
                    .get("documents")
                    .and_then(|d| d.as_object())
                    .unwrap_or(&[]);
                for (key, v) in docs {
                    w(format!(
                        "DOCUMENT\t{}\t{}",
                        key,
                        esc(v.as_str().unwrap_or(""))
                    ));
                }
                w(format!("COUNT\t{}", docs.len()));
                w(format!("PRM\t{}\t{}", gs(&f, "prm"), esc(&gs(e, "prm"))));
            }
            _ => {}
        }
    }
    out
}

/// Replays `release_folder_cases.json`, every case kind.
pub(super) fn test_release_folder(c: &mut Checker) {
    let file = read_json("release_folder_cases.json");
    let x = FolderCtx::of(&file);
    let cases = list(file.get("cases"));
    let outcomes = replay(c, "releaseFolder", &cases, |case| run_case(&x, case));
    println!("release_folder: {} cases replayed", cases.len());
    check_log_or_corpus(
        c,
        "releaseFolder",
        "release_folder",
        &release_folder_log(&cases, &outcomes),
        "UPDATE_RELEASE_FOLDER",
    );
}
