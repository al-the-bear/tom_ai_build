//! The candidates-sync tier of the conformance corpus
//! (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs
//! :spec-candidates-sync`): `plan_candidates_sync`. The case file
//! `candidates_sync_cases.json` (model `candidates_sync.meta.json`; documents
//! under `candidates_sync/`: the Blueprint, the released `PRM` 1.0.0 and the
//! `PRM` 1.1.0 still in work) is built by the Dart reference
//! (`candidates_sync_case_runner.dart`) and replayed here as it replays it.
//!
//! A case: `name`; `documents` and `edits` (the Blueprint); `releases`
//! [{documents, edits}]; `todos`; `options` (`quest`, `product`,
//! `blueprintSource`); `expect` `{plan}`.
//!
//! Every case's outcome is compared with its `expect`; the log is compared
//! with the committed `golden/candidates_sync/rust.log` and byte for byte
//! with `dart.log`. `UPDATE_CANDIDATES_SYNC=1` (or `UPDATE_CORPUS=1`)
//! rewrites `rust.log`.

use super::conformance_log::{check_log_or_corpus, get, gs, list, str_list, text};
use super::conformance_release::RelCtx;
use super::*;

use tom_som_rust_runtime::{plan_candidates_sync, CandidatesSyncOptions, SpecDepTodo, SpecRelease};

const SBP: &str = "candidates_sync.sbp.tomspecs.yaml";

/// The outcome of the case `c`, as its `expect`.
fn run_case(x: &RelCtx, c: &Json) -> Json {
    let docs = x.documents(
        &str_list(get(Some(c), "documents")),
        get(Some(c), "edits"),
        None,
    );
    let blueprint = docs
        .iter()
        .find(|(n, _)| n == SBP)
        .map(|(_, d)| d)
        .expect("the Blueprint");
    let releases: Vec<SpecRelease> = list(get(Some(c), "releases"))
        .iter()
        .map(|r| {
            let set = x.set(
                &str_list(get(Some(r), "documents")),
                get(Some(r), "edits"),
                None,
            );
            x.release(&set).expect("a release without a PRM")
        })
        .collect();
    let o = get(Some(c), "options");
    let text_of = |k: &str| get(o, k).and_then(|v| v.as_str()).unwrap_or("").to_string();
    let options = CandidatesSyncOptions {
        quest: text_of("quest"),
        product: text_of("product"),
        blueprint_source: text_of("blueprintSource"),
        releases: releases.iter().collect(),
        todos: list(get(Some(c), "todos"))
            .iter()
            .map(SpecDepTodo::from_json)
            .collect(),
    };
    let plan = plan_candidates_sync(blueprint, &x.model, &options);
    Json::Object(vec![("plan".into(), plan.to_json())])
}

/// The log of every case, as `candidatesSyncLog` of the Dart runner writes
/// it.
fn candidates_sync_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str("# TomSpecs SOM candidates sync — corpus/candidates_sync_cases.json.\n");
    b.push_str("# Dart and TypeScript must emit byte-identical output.\n");
    b.push_str("FORMAT\t1\n");
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        b.push_str(&format!("CASE\t{}\t{}\n", i, gs(c, "name")));
        let plan = get(Some(e), "plan");
        let group = match get(plan, "candidatesGroup") {
            None | Some(Json::Null) => "-".to_string(),
            Some(Json::Str(g)) => g.clone(),
            Some(other) => text(other),
        };
        b.push_str(&format!(
            "R\t{}\t{}\n",
            str_list(get(plan, "releases")).join(","),
            group
        ));
        for (tag, key) in [
            ("G", "ensureGroups"),
            ("C", "create"),
            ("U", "update"),
            ("MV", "move"),
            ("X", "cancel"),
            ("F", "findings"),
        ] {
            for x in list(get(plan, key)) {
                b.push_str(&format!("{}\t{}\n", tag, text(&x)));
            }
        }
    }
    b
}

/// Replays `candidates_sync_cases.json`.
pub(super) fn test_candidates_sync(c: &mut Checker) {
    let data = read_json("candidates_sync_cases.json");
    let x = RelCtx::new(SpecModel::from_json(&read_json(&data.str_or("model"))));
    let cases = list(data.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let name = format!("candidates_sync.{}", gs(case, "name"));
        let result = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| run_case(&x, case)));
        let outcome = match result {
            Ok(o) => o,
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
        let got = text(&outcome);
        let want = text(case.get("expect").unwrap_or(&Json::Null));
        c.check(&name, got == want, &format!("got {} want {}", got, want));
        outcomes.push(outcome);
    }
    c.check(
        "candidates_sync.every case replayed",
        !cases.is_empty() && outcomes.len() == cases.len(),
        &format!("{} cases", cases.len()),
    );

    let log = candidates_sync_log(&cases, &outcomes);
    check_log_or_corpus(
        c,
        "candidates_sync",
        "candidates_sync",
        &log,
        "UPDATE_CANDIDATES_SYNC",
    );
}
