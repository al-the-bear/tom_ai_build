//! The three-way merge tier of the conformance corpus
//! (`tom_specs_release_cycles.md` §RCY-PAR-TAK): `three_way_merge_cases.json`
//! over `change_marks.meta.json` and `change_marks/change_marks.sbp.tomspecs.yaml`,
//! replayed as the Dart reference (`three_way_merge_case_runner.dart`)
//! replays it: every case's outcome against its `expect` (compact JSON, key
//! order included), every merged document read back from its YAML, and the
//! log of the outcomes — `golden/three_way_merge/rust.log` — against the
//! committed file and byte for byte against `golden/three_way_merge/dart.log`.
//!
//! `UPDATE_THREE_WAY_MERGE=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.
//!
//! The case documents are read with the shared `conformance_case_docs`.

use super::conformance_case_docs::{load_case_document, CaseCtx};
use super::conformance_log::{check_log_or_corpus, esc, get, gs, list, text};
use super::*;

use tom_som_rust_runtime::{
    merge_three_way, split_into_fragments, SpecThreeWayOptions, SpecThreeWayResult,
};

/// `{clean, ...report}` of a merge.
fn result_json(r: &SpecThreeWayResult) -> Json {
    let mut pairs = vec![("clean".to_string(), Json::Bool(r.clean()))];
    if let Json::Object(more) = r.report.to_json() {
        pairs.extend(more);
    }
    Json::Object(pairs)
}

/// The outcome of the case `c`, as its `expect`.
fn run_case(c: &Json, x: &CaseCtx) -> Json {
    let base = load_case_document(x, get(Some(c), "base").unwrap_or(&Json::Null));
    let theirs = load_case_document(x, get(Some(c), "theirs").unwrap_or(&Json::Null));
    let mut options = SpecThreeWayOptions::new(&x.model);
    options.path = get(Some(c), "path")
        .and_then(|p| p.as_str())
        .map(str::to_string);
    if gs(c, "kind") == "split" {
        let fragments: Vec<(String, SpecDocument)> = list(get(Some(c), "ours"))
            .iter()
            .map(|f| (gs(f, "name"), load_case_document(x, f)))
            .collect();
        let refs: Vec<(&str, &SpecDocument)> =
            fragments.iter().map(|(n, d)| (n.as_str(), d)).collect();
        let ours = SpecDocument::assemble(&refs)
            .document
            .expect("the fragments assemble");
        let r = merge_three_way(&base, &ours, &theirs, &options);
        let back = split_into_fragments(&x.model, &r.merged, &fragments);
        return Json::Object(vec![
            ("result".to_string(), result_json(&r)),
            (
                "fragments".to_string(),
                Json::Object(
                    back.iter()
                        .map(|(n, d)| (n.clone(), Json::Str(x.yaml(d))))
                        .collect(),
                ),
            ),
        ]);
    }
    let ours = load_case_document(x, get(Some(c), "ours").unwrap_or(&Json::Null));
    let r = merge_three_way(&base, &ours, &theirs, &options);
    Json::Object(vec![
        ("result".to_string(), result_json(&r)),
        ("yaml".to_string(), Json::Str(x.yaml(&r.merged))),
    ])
}

/// The log of the outcomes, as `threeWayMergeLog` of the Dart runner writes
/// it.
fn three_way_merge_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str("# TomSpecs SOM three-way merge — corpus/three_way_merge_cases.json.\n");
    b.push_str("# Dart and TypeScript must emit byte-identical output.\n");
    b.push_str("FORMAT\t1\n");
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        b.push_str(&format!("CASE\t{}\t{}\n", i, gs(c, "name")));
        b.push_str(&format!(
            "RESULT\t{}\n",
            esc(&text(get(Some(e), "result").unwrap_or(&Json::Null)))
        ));
        match get(Some(e), "fragments") {
            Some(Json::Object(f)) => {
                for (k, v) in f {
                    b.push_str(&format!(
                        "FRAGMENT\t{}\t{}\n",
                        k,
                        esc(v.as_str().unwrap_or(""))
                    ));
                }
            }
            _ => b.push_str(&format!("YAML\t{}\n", esc(&gs(e, "yaml")))),
        }
    }
    b
}

/// Replays `three_way_merge_cases.json`.
pub(super) fn test_three_way_merge(c: &mut Checker) {
    let data = read_json("three_way_merge_cases.json");
    let x = CaseCtx::of(&data);
    let cases = list(data.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let name = format!("threeWayMerge.{}", gs(case, "name"));
        let outcome = run_case(case, &x);
        let got = text(&outcome);
        let want = text(case.get("expect").unwrap_or(&Json::Null));
        c.check(&name, got == want, &format!("got {} want {}", got, want));
        outcomes.push(outcome);
    }
    // Every merged document reads back from its YAML.
    let tree = x.tree("D00SolutionBlueprint");
    for case in &cases {
        let e = case.get("expect").unwrap_or(&Json::Null);
        let mut yamls: Vec<String> = Vec::new();
        if let Some(y) = get(Some(e), "yaml").and_then(|y| y.as_str()) {
            yamls.push(y.to_string());
        }
        if let Some(Json::Object(f)) = get(Some(e), "fragments") {
            yamls.extend(f.iter().map(|(_, v)| v.as_str().unwrap_or("").to_string()));
        }
        let n = yamls.len();
        for (k, yaml) in yamls.iter().enumerate() {
            let name = format!(
                "threeWayMerge.{}.yaml{}",
                gs(case, "name"),
                if n > 1 {
                    format!(".{}", k)
                } else {
                    String::new()
                }
            );
            let again = SpecDocument::from_yaml(yaml, &tree)
                .map_err(|e| format!("{:?}", e))
                .and_then(|d| encode_yaml(&d, &tree, "").map_err(|e| format!("{:?}", e)));
            match again {
                Ok(again) => c.check(&name, again == *yaml, &byte_diff(&name, &again, yaml)),
                Err(e) => c.check(&name, false, &e),
            }
        }
    }
    check_log_or_corpus(
        c,
        "threeWayMerge",
        "three_way_merge",
        &three_way_merge_log(&cases, &outcomes),
        "UPDATE_THREE_WAY_MERGE",
    );
}
