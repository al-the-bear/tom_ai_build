//! The dependency double-check tier of the conformance corpus
//! (`tom_specs_release_cycles.md`, the dependency changes; `tomspecs
//! :spec-dep-check`): `check_dependencies`. The case file
//! `dep_check_cases.json` (model `dep_check.meta.json`; documents the release
//! tier's Blueprint and `PRM` and `dep_check/dep_check.iis.tomspecs.yaml`) is
//! built by the Dart reference (`dep_check_case_runner.dart`) and replayed
//! here as it replays it.
//!
//! A case: `name`; `documents` and `edits` (as the release tier applies
//! them); `todos` (the todo snapshot); `options` (`unreadable`, `excused`,
//! `gate`, `prmFile`, `otherReleases` [{documents, edits}], `integrationAt`
//! {commit: {documents, edits}}); `expect` `{findings}`.
//!
//! Every case's outcome is compared with its `expect`; every finding code has
//! a case; the log is compared with the committed `golden/dep_check/rust.log`
//! and byte for byte with `dart.log`. `UPDATE_DEP_CHECK=1` (or
//! `UPDATE_CORPUS=1`) rewrites `rust.log`.

use super::conformance_log::{check_log_or_corpus, dart, esc, get, gs, list, str_list, text};
use super::conformance_release::RelCtx;
use super::*;

use tom_som_rust_runtime::{
    check_dependencies, SpecDepCheckCode, SpecDepCheckOptions, SpecDepTodo, SpecRelease,
};

const IIS: &str = "dep_check.iis.tomspecs.yaml";

/// The release of the case side `side` (`{documents, edits}`).
fn read_release(x: &RelCtx, side: &Json) -> SpecRelease {
    let set = x.set(
        &str_list(get(Some(side), "documents")),
        get(Some(side), "edits"),
        None,
    );
    x.release(&set).expect("a set without a PRM")
}

/// The outcome of the case `c`, as its `expect`.
fn run_case(x: &RelCtx, c: &Json) -> Json {
    let set = x.set(
        &str_list(get(Some(c), "documents")),
        get(Some(c), "edits"),
        None,
    );
    let release = x.release(&set).expect("a set without a PRM");
    let o = get(Some(c), "options");
    let others: Vec<SpecRelease> = list(get(o, "otherReleases"))
        .iter()
        .map(|side| read_release(x, side))
        .collect();
    let mut integration_at = HashMap::new();
    if let Some(Json::Object(pairs)) = get(o, "integrationAt") {
        for (commit, side) in pairs {
            let docs = x.documents(
                &str_list(get(Some(side), "documents")),
                get(Some(side), "edits"),
                None,
            );
            let iis = docs
                .into_iter()
                .find(|(n, _)| n == IIS)
                .map(|(_, d)| d)
                .expect("the integration specification");
            integration_at.insert(commit.clone(), iis);
        }
    }
    let text_of = |k: &str| get(o, k).and_then(|v| v.as_str()).map(str::to_string);
    let options = SpecDepCheckOptions {
        unreadable: str_list(get(o, "unreadable")),
        other_releases: others.iter().collect(),
        excused_entries: str_list(get(o, "excused")).into_iter().collect(),
        gate: text_of("gate"),
        prm_file: text_of("prmFile"),
        integration_at,
    };
    let todos: Vec<SpecDepTodo> = list(get(Some(c), "todos"))
        .iter()
        .map(SpecDepTodo::from_json)
        .collect();
    let result = check_dependencies(&release, &set, &todos, &options);
    Json::Object(vec![(
        "findings".into(),
        Json::Array(result.findings.iter().map(|f| f.to_json()).collect()),
    )])
}

/// `v` as a log field: `-` for null, else as Dart prints it.
fn dash(v: Option<&Json>) -> String {
    match v {
        None | Some(Json::Null) => "-".to_string(),
        other => dart(other),
    }
}

/// The log of every case, as `depCheckLog` of the Dart runner writes it.
fn dep_check_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str("# TomSpecs SOM dependency double check — corpus/dep_check_cases.json.\n");
    b.push_str("# Dart and TypeScript must emit byte-identical output.\n");
    b.push_str("FORMAT\t1\n");
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        b.push_str(&format!("CASE\t{}\t{}\n", i, gs(c, "name")));
        let findings = list(get(Some(e), "findings"));
        for f in &findings {
            b.push_str(&format!(
                "F\t{}\t{}\t{}\t{}\t{}\t{}\n",
                gs(f, "code"),
                dash(get(Some(f), "entry")),
                dash(get(Some(f), "item")),
                dash(get(Some(f), "todo")),
                dash(get(Some(f), "side")),
                esc(&dart(get(Some(f), "detail")))
            ));
        }
        b.push_str(&format!("COUNT\t{}\n", findings.len()));
    }
    b
}

/// Replays `dep_check_cases.json`.
pub(super) fn test_dep_check(c: &mut Checker) {
    let data = read_json("dep_check_cases.json");
    let x = RelCtx::new(SpecModel::from_json(&read_json(&data.str_or("model"))));
    let cases = list(data.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let name = format!("dep_check.{}", gs(case, "name"));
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

    let mut codes: Vec<String> = Vec::new();
    for case in &cases {
        for f in list(get(case.get("expect"), "findings")) {
            let code = gs(&f, "code");
            if !codes.contains(&code) {
                codes.push(code);
            }
        }
    }
    let missing: Vec<&str> = SpecDepCheckCode::ALL
        .iter()
        .map(|k| k.name())
        .filter(|n| !codes.iter().any(|x| x == n))
        .collect();
    let unknown: Vec<&str> = codes
        .iter()
        .filter(|x| SpecDepCheckCode::from_name(x).is_none())
        .map(String::as_str)
        .collect();
    c.check(
        "dep_check.every finding code has a case",
        missing.is_empty() && unknown.is_empty(),
        &format!(
            "missing {}; unknown {}",
            missing.join(", "),
            unknown.join(", ")
        ),
    );

    let log = dep_check_log(&cases, &outcomes);
    check_log_or_corpus(c, "dep_check", "dep_check", &log, "UPDATE_DEP_CHECK");
}
