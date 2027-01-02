//! The change-set tier of the conformance corpus
//! (`tom_specs_release_cycles.md` §RCY-MOD, the planning of a release):
//! `apply_change_set_ops` over the release tier's documents —
//! `change_set_cases.json`, replayed as the Dart reference
//! (`change_set_case_runner.dart`) replays it: every case's outcome against
//! its `expect`, and the log of the outcomes — `golden/change_set/rust.log` —
//! against the committed file and byte for byte against
//! `golden/change_set/dart.log`.
//!
//! `UPDATE_CHANGE_SET=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.

use super::conformance_log::{check_log_or_corpus, esc, get, gs, list, str_list, text};
use super::conformance_release_folder::{replay, FolderCtx};
use super::*;

use tom_som_rust_runtime::{apply_change_set_ops, SpecChangeSetOp};

const PRM: &str = "release.prm.tomspecs.yaml";
const SBP: &str = "release.sbp.tomspecs.yaml";

/// The outcome of the case `c`, in the shape of its `expect`.
fn run_case(x: &FolderCtx, files: &[String], c: &Json) -> Json {
    let mut docs: Vec<(String, SpecDocument)> = files
        .iter()
        .map(|f| {
            (
                f[f.rfind('/').map_or(0, |i| i + 1)..].to_string(),
                x.load(f),
            )
        })
        .collect();
    for e in list(c.get("edits")) {
        let name = gs(&e, "document");
        let d = &mut docs
            .iter_mut()
            .find(|(n, _)| *n == name)
            .unwrap_or_else(|| panic!("edit of an unknown document {}", name))
            .1;
        x.edit(d, Some(&Json::Array(vec![e.clone()])));
    }
    let doc = |n: &str| &docs.iter().find(|(m, _)| m == n).expect("a document").1;
    let prm = doc(PRM);
    let before = prm.to_json();
    let ops: Vec<SpecChangeSetOp> = list(c.get("ops"))
        .iter()
        .map(SpecChangeSetOp::from_json)
        .collect();
    let blueprint = (get(Some(c), "blueprint") == Some(&Json::Bool(true))).then(|| doc(SBP));
    match apply_change_set_ops(&x.model, prm, &ops, blueprint) {
        Ok(r) => {
            assert!(
                prm.to_json() == before,
                "apply_change_set_ops changed its input"
            );
            let change_set = match &r.prm {
                None => Json::Null,
                Some(out) => Json::Array(
                    x.release_of(PRM, out.clone())
                        .change_items
                        .iter()
                        .map(|i| {
                            let j = Json::parse(&i.to_json()).expect("an item's JSON");
                            Json::Object(
                                j.as_object()
                                    .unwrap_or(&[])
                                    .iter()
                                    .filter(|(k, _)| k != "defect" && k != "path")
                                    .cloned()
                                    .collect(),
                            )
                        })
                        .collect(),
                ),
            };
            Json::Object(vec![
                ("refused".into(), Json::Null),
                ("result".into(), r.to_json()),
                ("changeSet".into(), change_set),
            ])
        }
        Err(e) => Json::Object(vec![
            ("refused".into(), e.to_json()),
            ("result".into(), Json::Null),
            ("changeSet".into(), Json::Null),
        ]),
    }
}

/// The log of every case, as the Dart runner's `changeSetLog` writes it.
fn change_set_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut out = String::new();
    let mut w = |line: String| {
        out.push_str(&line);
        out.push('\n');
    };
    w("# TomSpecs SOM change set — corpus/change_set_cases.json.".into());
    w("# Dart and TypeScript must emit byte-identical output.".into());
    w("FORMAT\t1".into());
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        w(format!("CASE\t{}\t{}", i, gs(c, "name")));
        if let Some(r @ Json::Object(_)) = e.get("refused") {
            w(format!(
                "REFUSED\t{}\t{}",
                gs(r, "code"),
                esc(&super::conformance_log::dart(r.get("message")))
            ));
            continue;
        }
        let result = e.get("result").cloned().unwrap_or(Json::Null);
        w(format!(
            "RESULT\t{}\t{}",
            super::conformance_log::dart(result.get("applied")),
            gs(&result, "featureCheck")
        ));
        for o in list(result.get("ops")) {
            w(format!("OP\t{}", esc(&text(&o))));
        }
        w(format!(
            "CHANGESET\t{}",
            match e.get("changeSet") {
                None | Some(Json::Null) => "-".to_string(),
                Some(v) => esc(&text(v)),
            }
        ));
    }
    out
}

/// Replays `change_set_cases.json`.
pub(super) fn test_change_set(c: &mut Checker) {
    let file = read_json("change_set_cases.json");
    let x = FolderCtx::of(&file);
    let files = str_list(file.get("documents"));
    let cases = list(file.get("cases"));
    let outcomes = replay(c, "changeSet", &cases, |case| run_case(&x, &files, case));
    println!("change_set: {} cases replayed", cases.len());
    check_log_or_corpus(
        c,
        "changeSet",
        "change_set",
        &change_set_log(&cases, &outcomes),
        "UPDATE_CHANGE_SET",
    );
}
