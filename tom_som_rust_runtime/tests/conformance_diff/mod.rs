//! The semantic-diff tier of the conformance corpus (RC-T1,
//! `tom_specs_release_cycles.md`): `diff_cases.json`, replayed as the Dart
//! reference (`diff_case_runner.dart`) replays it — `spec_diff` of two
//! document sets and `spec_diff_markdown`, every case's outcome against its
//! `expect`, and the log of the outcomes, `golden/diff/rust.log`, against the
//! committed file and byte for byte against `golden/diff/dart.log`.
//!
//! `UPDATE_DIFF=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.

use super::conformance_case_docs::{case_documents, CaseCtx};
use super::conformance_log::{check_log_or_corpus, esc, get, gs, list, obj, text};
use super::*;

use tom_som_rust_runtime::{spec_diff, spec_diff_markdown, SpecDiffMarks, SpecDiffOptions};

/// The outcome of the case `c`, as its `expect`.
fn run_case(x: &CaseCtx, c: &Json) -> Json {
    let options = SpecDiffOptions {
        marks: SpecDiffMarks::by_name(&gs(c, "marks")).expect("marks"),
        path: get(Some(c), "path").and_then(|p| p.as_str()),
        schemas: Some(&x.schemas),
        ..SpecDiffOptions::default()
    };
    match spec_diff(
        &x.model,
        case_documents(x, get(Some(c), "from")),
        case_documents(x, get(Some(c), "to")),
        &options,
    ) {
        Ok(diff) => obj(vec![
            ("refused", Json::Null),
            ("result", diff.to_json()),
            ("markdown", Json::Str(spec_diff_markdown(&diff))),
        ]),
        Err(e) => obj(vec![
            ("refused", e.to_json()),
            ("result", Json::Null),
            ("markdown", Json::Null),
        ]),
    }
}

/// The golden log of the cases' outcomes.
fn diff_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str("# TomSpecs SOM semantic diff — corpus/diff_cases.json.\n");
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
        let result = get(Some(e), "result").cloned().unwrap_or(Json::Null);
        for d in list(get(Some(&result), "documents")) {
            b.push_str(&format!(
                "DOCUMENT\t{}\t{}\n",
                gs(&d, "document"),
                gs(&d, "root")
            ));
            for ch in list(get(Some(&d), "changes")) {
                b.push_str(&format!("CHANGE\t{}\n", esc(&text(&ch))));
            }
        }
        b.push_str(&format!(
            "COUNTS\t{}\n",
            text(get(Some(&result), "counts").unwrap_or(&Json::Null))
        ));
        b.push_str(&format!("MARKDOWN\t{}\n", esc(&gs(e, "markdown"))));
    }
    b
}

/// Replays `diff_cases.json`.
pub(super) fn test_diff(c: &mut Checker) {
    let data = read_json("diff_cases.json");
    let x = CaseCtx::of(&data);
    let cases = list(data.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let outcome = run_case(&x, case);
        let got = text(&outcome);
        let want = text(case.get("expect").unwrap_or(&Json::Null));
        c.check(
            &format!("diff.{}", gs(case, "name")),
            got == want,
            &format!("got {} want {}", got, want),
        );
        outcomes.push(outcome);
    }
    let log = diff_log(&cases, &outcomes);
    check_log_or_corpus(c, "diff", "diff", &log, "UPDATE_DIFF");
}
