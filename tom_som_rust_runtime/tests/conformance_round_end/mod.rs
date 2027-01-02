//! The round-end tier of the conformance corpus
//! (`tom_specs_release_cycles.md` §RCY-MRK-RND; the change report format):
//! `round_end_cases.json`, replayed as the Dart reference
//! (`round_end_case_runner.dart`) replays it — the views a value is read
//! through, `diff_embedded_values`, `compare_spec_versions` and `round_end`
//! (the changes with their attribution, the changed sections, the report, the
//! documents with their release change marks removed, the refusals) — every
//! case's outcome against its `expect`, and the log of the outcomes,
//! `golden/round_end/rust.log`, against the committed file and byte for byte
//! against `golden/round_end/dart.log`.
//!
//! `UPDATE_ROUND_END=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.

use super::conformance_case_docs::{case_documents, load_case_document, CaseCtx};
use super::conformance_log::{check_log_or_corpus, dart, esc, get, gs, list, obj, opt, text};
use super::*;

use tom_som_rust_runtime::{
    compare_spec_versions, diff_embedded_values, round_end, spec_compare_view_text,
    spec_round_original_text, SpecCompareView, SpecRoundEndOptions,
};

/// The outcome of the case `c`, as its `expect`.
fn run_case(x: &CaseCtx, c: &Json) -> Json {
    match gs(c, "kind").as_str() {
        "views" => obj(vec![(
            "rows",
            Json::Array(
                list(get(Some(c), "texts"))
                    .iter()
                    .map(|t| {
                        let t = t.as_str().unwrap_or("");
                        Json::Array(vec![
                            Json::Str(t.to_string()),
                            Json::Str(spec_compare_view_text(t, SpecCompareView::Release)),
                            Json::Str(spec_round_original_text(t)),
                        ])
                    })
                    .collect(),
            ),
        )]),
        "embeddedDiff" => obj(vec![(
            "changes",
            Json::Array(
                diff_embedded_values(
                    get(Some(c), "from").unwrap_or(&Json::Null),
                    get(Some(c), "to").unwrap_or(&Json::Null),
                    get(Some(c), "itemKey").and_then(|k| k.as_str()),
                )
                .iter()
                .map(|e| e.to_json())
                .collect(),
            ),
        )]),
        "compare" => {
            let with_model = get(Some(c), "model") == Some(&Json::Bool(true));
            let from = load_case_document(x, get(Some(c), "from").expect("from"));
            let to = load_case_document(x, get(Some(c), "to").expect("to"));
            obj(vec![(
                "comparison",
                compare_spec_versions(
                    &from,
                    &to,
                    if with_model { Some(&x.model) } else { None },
                    SpecCompareView::by_name(&gs(c, "view")).expect("view"),
                    Some(&x.schemas),
                )
                .to_json(),
            )])
        }
        "roundEnd" => {
            let prm = load_case_document(x, get(Some(c), "prm").expect("prm"));
            let round = gs(c, "round");
            let step = get(Some(c), "step").and_then(|s| s.as_str());
            let from_commit = gs(c, "fromCommit");
            let to_commit = gs(c, "toCommit");
            match round_end(
                &x.model,
                &prm,
                case_documents(x, get(Some(c), "from")),
                case_documents(x, get(Some(c), "to")),
                &SpecRoundEndOptions {
                    round: &round,
                    step,
                    from_commit: &from_commit,
                    to_commit: &to_commit,
                    report_only: get(Some(c), "reportOnly") == Some(&Json::Bool(true)),
                    schemas: Some(&x.schemas),
                },
            ) {
                Ok(r) => obj(vec![
                    ("refused", Json::Null),
                    ("result", r.to_json()),
                    ("report", Json::Str(r.report.clone())),
                    (
                        "documents",
                        Json::Object(
                            r.cleaned
                                .iter()
                                .map(|(k, d)| (k.clone(), Json::Str(x.yaml(d))))
                                .collect(),
                        ),
                    ),
                ]),
                Err(e) => obj(vec![
                    ("refused", e.to_json()),
                    ("result", Json::Null),
                    ("report", Json::Null),
                    ("documents", Json::Null),
                ]),
            }
        }
        k => panic!("unknown case kind {}", k),
    }
}

fn json_field(v: Option<&Json>) -> String {
    esc(&text(v.unwrap_or(&Json::Null)))
}

/// A list joined with `,`, or `-`.
fn joined(v: Option<&Json>) -> String {
    let items = list(v);
    if items.is_empty() {
        return "-".to_string();
    }
    esc(&items
        .iter()
        .map(|i| dart(Some(i)))
        .collect::<Vec<_>>()
        .join(","))
}

fn embedded(b: &mut String, v: Option<&Json>) {
    for e in list(v) {
        b.push_str(&format!(
            "EMBEDDED\t{}\t{}\t{}\t{}\t{}\t{}{}\n",
            gs(&e, "kind"),
            opt(get(Some(&e), "key")),
            opt(get(Some(&e), "address")),
            esc(&gs(&e, "pointer")),
            json_field(get(Some(&e), "old")),
            json_field(get(Some(&e), "new")),
            if get(Some(&e), "planning") == Some(&Json::Bool(true)) {
                "\tplanning"
            } else {
                ""
            }
        ));
    }
}

/// The golden log of the cases' outcomes.
fn round_end_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str("# TomSpecs SOM round end — corpus/round_end_cases.json.\n");
    b.push_str("# Dart and TypeScript must emit byte-identical output.\n");
    b.push_str("FORMAT\t1\n");
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        let kind = gs(c, "kind");
        b.push_str(&format!("CASE\t{}\t{}\t{}\n", i, kind, gs(c, "name")));
        match kind.as_str() {
            "views" => {
                let rows = list(get(Some(e), "rows"));
                for r in &rows {
                    let r = list(Some(r));
                    b.push_str(&format!(
                        "VIEW\t{}\t{}\t{}\n",
                        esc(r[0].as_str().unwrap_or("")),
                        esc(r[1].as_str().unwrap_or("")),
                        esc(r[2].as_str().unwrap_or(""))
                    ));
                }
                b.push_str(&format!("COUNT\t{}\n", rows.len()));
            }
            "embeddedDiff" => {
                let changes = get(Some(e), "changes");
                embedded(&mut b, changes);
                b.push_str(&format!("COUNT\t{}\n", list(changes).len()));
            }
            "compare" => {
                let cmp = get(Some(e), "comparison");
                let changes = list(get(cmp, "changes"));
                for ch in &changes {
                    b.push_str(&format!(
                        "CHANGE\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\n",
                        gs(ch, "kind"),
                        gs(ch, "what"),
                        esc(&gs(ch, "path")),
                        opt(get(Some(ch), "fromPath")),
                        opt(get(Some(ch), "field")),
                        esc(&gs(ch, "section")),
                        opt(get(Some(ch), "sectionId")),
                        opt(get(Some(ch), "old")),
                        opt(get(Some(ch), "new"))
                    ));
                    embedded(&mut b, get(Some(ch), "embedded"));
                }
                if let Some(Json::Object(renamed)) = get(cmp, "renamed") {
                    for (k, v) in renamed {
                        b.push_str(&format!("RENAMED\t{}\t{}\n", k, dart(Some(v))));
                    }
                }
                b.push_str(&format!("COUNT\t{}\n", changes.len()));
            }
            "roundEnd" => {
                if let Some(r) = get(Some(e), "refused").filter(|r| !matches!(r, Json::Null)) {
                    b.push_str(&format!(
                        "REFUSED\t{}\t{}\t{}\n",
                        gs(r, "code"),
                        opt(get(Some(r), "concerns")),
                        opt(get(Some(r), "message"))
                    ));
                    if let Some(set) = get(Some(r), "set").filter(|s| !matches!(s, Json::Null)) {
                        b.push_str(&format!("SET\t{}\n", text(set)));
                    }
                    continue;
                }
                b.push_str("REFUSED\t-\n");
                let res = get(Some(e), "result");
                if let Some(Json::Object(rel)) = get(res, "release") {
                    for (k, v) in rel {
                        b.push_str(&format!("RELEASE\t{}\t{}\n", k, opt(Some(v))));
                    }
                }
                let res_v = res.cloned().unwrap_or(Json::Null);
                b.push_str(&format!(
                    "ROUND\t{}\t{}\t{}\t{}\n",
                    gs(&res_v, "round"),
                    opt(get(res, "step")),
                    gs(&res_v, "fromCommit"),
                    gs(&res_v, "toCommit")
                ));
                b.push_str(&format!("DOCUMENTS\t{}\n", joined(get(res, "documents"))));
                let changes = list(get(res, "changes"));
                for ch in &changes {
                    b.push_str(&format!(
                        "ROUNDCHANGE\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\n",
                        gs(ch, "document"),
                        gs(ch, "kind"),
                        gs(ch, "what"),
                        esc(&gs(ch, "path")),
                        opt(get(Some(ch), "fromPath")),
                        opt(get(Some(ch), "field")),
                        esc(&gs(ch, "section")),
                        esc(&gs(ch, "chain")),
                        opt(get(Some(ch), "sectionId")),
                        joined(get(Some(ch), "changeItems")),
                        dart(get(Some(ch), "unattributed")),
                        opt(get(Some(ch), "old")),
                        opt(get(Some(ch), "new"))
                    ));
                    embedded(&mut b, get(Some(ch), "embedded"));
                }
                for s in list(get(res, "sections")) {
                    let n = dart(get(Some(&s), "number"));
                    b.push_str(&format!(
                        "SECTION\t{}\t{}\t{}\t{}\t{}\n",
                        n,
                        gs(&s, "document"),
                        esc(&gs(&s, "path")),
                        esc(&gs(&s, "chain")),
                        joined(get(Some(&s), "changes"))
                    ));
                    if let Some(Json::Str(start)) = get(Some(&s), "start") {
                        b.push_str(&format!("START\t{}\t{}\n", n, esc(start)));
                    }
                    if let Some(Json::Str(now)) = get(Some(&s), "now") {
                        b.push_str(&format!("NOW\t{}\t{}\n", n, esc(now)));
                    }
                }
                for w in list(get(res, "planningWrites")) {
                    b.push_str(&format!(
                        "PLANNING\t{}\t{}\t{}\t{}\t{}\t{}\t{}\n",
                        gs(&w, "document"),
                        esc(&gs(&w, "path")),
                        opt(get(Some(&w), "address")),
                        esc(&gs(&w, "pointer")),
                        gs(&w, "kind"),
                        json_field(get(Some(&w), "old")),
                        json_field(get(Some(&w), "new"))
                    ));
                }
                if let Some(Json::Object(removed)) = get(res, "removed") {
                    for (k, v) in removed {
                        for m in list(Some(v)) {
                            b.push_str(&format!(
                                "REMOVED\t{}\t{}\t{}\n",
                                k,
                                esc(&gs(&m, "path")),
                                opt(get(Some(&m), "field"))
                            ));
                        }
                    }
                }
                if let Some(Json::Object(docs)) = get(Some(e), "documents") {
                    for (k, v) in docs {
                        b.push_str(&format!(
                            "DOCUMENT\t{}\t{}\n",
                            k,
                            esc(v.as_str().unwrap_or(""))
                        ));
                    }
                }
                b.push_str(&format!("REPORT\t{}\n", esc(&gs(e, "report"))));
                b.push_str(&format!("COUNT\t{}\n", changes.len()));
            }
            _ => {}
        }
    }
    b
}

/// Replays `round_end_cases.json`.
pub(super) fn test_round_end(c: &mut Checker) {
    let data = read_json("round_end_cases.json");
    let x = CaseCtx::of(&data);
    let cases = list(data.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let outcome = run_case(&x, case);
        let got = text(&outcome);
        let want = text(case.get("expect").unwrap_or(&Json::Null));
        c.check(
            &format!("roundEnd.{}", gs(case, "name")),
            got == want,
            &format!("got {} want {}", got, want),
        );
        outcomes.push(outcome);
    }
    let log = round_end_log(&cases, &outcomes);
    check_log_or_corpus(c, "roundEnd", "round_end", &log, "UPDATE_ROUND_END");
}
