//! The release-report tier of the conformance corpus (BP-9,
//! `tom_specs_release_cycles.md` §RCY-MRK-REP): `release_report_cases.json`,
//! replayed as the Dart reference (`release_report_case_runner.dart`)
//! replays it — `release_report`: the round reports of
//! `section_history_cases.json` (by index), the base-to-release report, the
//! completeness check and the index — every case's outcome against its
//! `expect`, and the log of the outcomes, `golden/release_report/rust.log`,
//! against the committed file and byte for byte against
//! `golden/release_report/dart.log`.
//!
//! `UPDATE_RELEASE_REPORT=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.

use super::conformance_case_docs::{case_documents, CaseCtx};
use super::conformance_log::{check_log_or_corpus, esc, get, gs, list, obj, text};
use super::*;

use tom_som_rust_runtime::{release_report, SpecReleaseArtefactPart, SpecReleaseReportOptions};

/// The outcome of the case `c`, as its `expect`.
fn run_case(x: &CaseCtx, c: &Json, reports: &[Json]) -> Json {
    let rounds: Vec<(String, String)> = list(get(Some(c), "rounds"))
        .iter()
        .map(|i| {
            let r = &reports[i.as_i64().unwrap_or(0) as usize];
            (gs(r, "name"), gs(r, "text"))
        })
        .collect();
    let base = match get(Some(c), "base") {
        None | Some(Json::Null) => None,
        b => Some(case_documents(x, b)),
    };
    let options = SpecReleaseReportOptions {
        product: "tom_uam",
        version: "1.1.0",
        kind: get(Some(c), "kind").and_then(|v| v.as_str()),
        base_version: get(Some(c), "baseVersion").and_then(|v| v.as_str()),
        artefacts: vec![
            SpecReleaseArtefactPart::new("extracts", false, "no --extracts given"),
            SpecReleaseArtefactPart::new("ir", true, "1 file(s), +3 -1 lines"),
        ],
        schemas: Some(&x.schemas),
        not_covered: list(get(Some(c), "notCovered"))
            .iter()
            .filter_map(|v| v.as_str().map(str::to_string))
            .collect(),
    };
    match release_report(
        &x.model,
        &rounds,
        base,
        case_documents(x, get(Some(c), "release")),
        &options,
    ) {
        Ok(r) => obj(vec![
            ("refused", Json::Null),
            ("result", r.to_json()),
            (
                "files",
                Json::Array(r.rounds.iter().map(|(f, _)| Json::Str(f.clone())).collect()),
            ),
            ("baseToRelease", Json::Str(r.base_to_release.report.clone())),
            ("index", Json::Str(r.index.clone())),
        ]),
        Err(e) => obj(vec![
            (
                "refused",
                obj(vec![
                    ("code", Json::Str(e.code().to_string())),
                    ("message", Json::Str(e.message().to_string())),
                ]),
            ),
            ("result", Json::Null),
            ("files", Json::Null),
            ("baseToRelease", Json::Null),
            ("index", Json::Null),
        ]),
    }
}

/// The golden log of the cases' outcomes.
fn release_report_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str("# TomSpecs SOM release report — corpus/release_report_cases.json.\n");
    b.push_str("# Dart and TypeScript must emit byte-identical output.\n");
    b.push_str("FORMAT\t1\n");
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        b.push_str(&format!("CASE\t{}\t{}\n", i, gs(c, "name")));
        if let Some(r) = get(Some(e), "refused").filter(|r| matches!(r, Json::Object(_))) {
            b.push_str(&format!(
                "REFUSED\t{}\t{}\n",
                gs(r, "code"),
                esc(&gs(r, "message"))
            ));
            continue;
        }
        b.push_str(&format!(
            "RESULT\t{}\n",
            esc(&text(get(Some(e), "result").unwrap_or(&Json::Null)))
        ));
        b.push_str(&format!(
            "FILES\t{}\n",
            list(get(Some(e), "files"))
                .iter()
                .map(|f| f.as_str().unwrap_or("").to_string())
                .collect::<Vec<_>>()
                .join(",")
        ));
        b.push_str(&format!(
            "BASE-TO-RELEASE\t{}\n",
            esc(&gs(e, "baseToRelease"))
        ));
        b.push_str(&format!("INDEX\t{}\n", esc(&gs(e, "index"))));
    }
    b
}

/// Replays `release_report_cases.json`.
pub(super) fn test_release_report(c: &mut Checker) {
    let data = read_json("release_report_cases.json");
    let x = CaseCtx::of(&data);
    let reports = list(read_json(&data.str_or("reports")).get("reports"));
    let cases = list(data.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let outcome = run_case(&x, case, &reports);
        let got = text(&outcome);
        let want = text(case.get("expect").unwrap_or(&Json::Null));
        c.check(
            &format!("releaseReport.{}", gs(case, "name")),
            got == want,
            &format!("got {} want {}", got, want),
        );
        outcomes.push(outcome);
    }
    let log = release_report_log(&cases, &outcomes);
    check_log_or_corpus(
        c,
        "releaseReport",
        "release_report",
        &log,
        "UPDATE_RELEASE_REPORT",
    );
}
