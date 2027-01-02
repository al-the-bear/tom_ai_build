//! The section-history tier of the conformance corpus
//! (`tom_specs_release_cycles.md` §RCY-MRK-RND):
//! `section_history_cases.json`, replayed as the Dart reference
//! (`section_history_case_runner.dart`) replays it — the text readers
//! `release_change_marks_of` and `conflict_blocks_of`,
//! `SpecChangeReport::read` and `section_history` — every case's outcome
//! against its `expect`, and the log of the outcomes,
//! `golden/section_history/rust.log`, against the committed file and byte for
//! byte against `golden/section_history/dart.log`.
//!
//! `UPDATE_SECTION_HISTORY=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.

use super::conformance_log::{check_log_or_corpus, esc, get, gi, gs, list, obj, text};
use super::*;

use tom_som_rust_runtime::{
    conflict_blocks_of, release_change_marks_of, section_history, SpecChangeReport,
    SpecReleaseChangeMark, SpecSectionHistoryRefusal,
};

/// `SpecReleaseChangeMark.toJson` of the Dart reference.
pub(super) fn release_mark_json(m: &SpecReleaseChangeMark) -> Json {
    obj(vec![
        ("kind", Json::Str(m.kind.name().to_string())),
        ("removed", Json::Str(m.removed.clone())),
        ("added", Json::Str(m.added.clone())),
        (
            "changeItems",
            Json::Array(
                m.change_items
                    .iter()
                    .map(|i| Json::Str(i.clone()))
                    .collect(),
            ),
        ),
    ])
}

/// The report `i` of the case file's `reports`, read.
pub(super) fn read_report(
    reports: &[Json],
    i: usize,
) -> Result<SpecChangeReport, SpecSectionHistoryRefusal> {
    SpecChangeReport::read(&gs(&reports[i], "text"), &gs(&reports[i], "name"), None)
}

/// The outcome of the case `c`, as its `expect`.
fn run_case(c: &Json, reports: &[Json]) -> Json {
    match gs(c, "kind").as_str() {
        "marks" => obj(vec![(
            "rows",
            Json::Array(
                list(get(Some(c), "texts"))
                    .iter()
                    .map(|t| {
                        let t = t.as_str().unwrap_or("");
                        Json::Array(vec![
                            Json::Str(t.to_string()),
                            Json::Array(
                                release_change_marks_of(t)
                                    .iter()
                                    .map(release_mark_json)
                                    .collect(),
                            ),
                            Json::Array(conflict_blocks_of(t).into_iter().map(Json::Str).collect()),
                        ])
                    })
                    .collect(),
            ),
        )]),
        "read" => match read_report(reports, gi(c, "report") as usize) {
            Ok(r) => obj(vec![
                ("refused", Json::Null),
                (
                    "report",
                    obj(vec![
                        ("name", Json::Str(r.name.clone())),
                        ("data", r.data.clone()),
                        (
                            "sections",
                            Json::Array(r.sections.iter().map(|s| s.to_json()).collect()),
                        ),
                    ]),
                ),
            ]),
            Err(e) => obj(vec![("refused", e.to_json()), ("report", Json::Null)]),
        },
        "history" => {
            let refused = |e: SpecSectionHistoryRefusal| {
                obj(vec![
                    ("refused", e.to_json()),
                    ("result", Json::Null),
                    ("markdown", Json::Null),
                ])
            };
            let mut read = Vec::new();
            for i in list(get(Some(c), "reports")) {
                match read_report(reports, i.as_i64().unwrap_or(0) as usize) {
                    Ok(r) => read.push(r),
                    Err(e) => return refused(e),
                }
            }
            match section_history(
                read,
                &gs(c, "section"),
                get(Some(c), "chain").and_then(|v| v.as_str()),
                get(Some(c), "document").and_then(|v| v.as_str()),
            ) {
                Ok(h) => obj(vec![
                    ("refused", Json::Null),
                    ("result", h.to_json()),
                    ("markdown", h.markdown.clone().map_or(Json::Null, Json::Str)),
                ]),
                Err(e) => refused(e),
            }
        }
        k => panic!("unknown case kind {}", k),
    }
}

/// The golden log of the cases' outcomes.
fn section_history_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str("# TomSpecs SOM section history — corpus/section_history_cases.json.\n");
    b.push_str("# Dart and TypeScript must emit byte-identical output.\n");
    b.push_str("FORMAT\t1\n");
    let j = |v: Option<&Json>| esc(&text(v.unwrap_or(&Json::Null)));
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        let kind = gs(c, "kind");
        b.push_str(&format!("CASE\t{}\t{}\t{}\n", i, kind, gs(c, "name")));
        match kind.as_str() {
            "marks" => {
                for r in list(get(Some(e), "rows")) {
                    let r = list(Some(&r));
                    b.push_str(&format!(
                        "ROW\t{}\t{}\t{}\n",
                        esc(r[0].as_str().unwrap_or("")),
                        j(Some(&r[1])),
                        j(Some(&r[2]))
                    ));
                }
            }
            "read" => {
                b.push_str(&format!("REFUSED\t{}\n", j(get(Some(e), "refused"))));
                if let Some(r) = get(Some(e), "report").filter(|r| !matches!(r, Json::Null)) {
                    b.push_str(&format!("DATA\t{}\n", j(get(Some(r), "data"))));
                    b.push_str(&format!("SECTIONS\t{}\n", j(get(Some(r), "sections"))));
                }
            }
            "history" => {
                b.push_str(&format!("REFUSED\t{}\n", j(get(Some(e), "refused"))));
                b.push_str(&format!("RESULT\t{}\n", j(get(Some(e), "result"))));
                b.push_str(&format!(
                    "MARKDOWN\t{}\n",
                    match get(Some(e), "markdown") {
                        Some(Json::Str(m)) => esc(m),
                        _ => "-".to_string(),
                    }
                ));
            }
            _ => {}
        }
    }
    b
}

/// Replays `section_history_cases.json`.
pub(super) fn test_section_history(c: &mut Checker) {
    let data = read_json("section_history_cases.json");
    let reports = list(data.get("reports"));
    let cases = list(data.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let outcome = run_case(case, &reports);
        let got = text(&outcome);
        let want = text(case.get("expect").unwrap_or(&Json::Null));
        c.check(
            &format!("sectionHistory.{}", gs(case, "name")),
            got == want,
            &format!("got {} want {}", got, want),
        );
        outcomes.push(outcome);
    }
    let log = section_history_log(&cases, &outcomes);
    check_log_or_corpus(
        c,
        "sectionHistory",
        "section_history",
        &log,
        "UPDATE_SECTION_HISTORY",
    );
}
