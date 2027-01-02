//! The clarification-merge tier of the conformance corpus
//! (`tom_specs_release_cycles.md` §RCY-DEF-MRG): `clarification_worklist`,
//! `test_mappings_of_backlinks` and `check_clarifications` over
//! `clarification_cases.json` and the history-reset tier's model and
//! documents, replayed as the Dart reference
//! (`clarification_case_runner.dart`) replays them: every case's outcome
//! against its `expect` (compact JSON, key order included), and the log —
//! `golden/clarification/rust.log` — against the committed file and byte for
//! byte against `golden/clarification/dart.log`.
//!
//! `UPDATE_CLARIFICATION=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.

use super::conformance_log::{check_log_or_corpus, dart, esc, get, gs, list, obj, opt, text};
use super::conformance_major_baseline::MajorBaselineCtx;
use super::*;

use tom_som_rust_runtime::{
    check_clarifications, clarification_worklist, test_mappings_of_backlinks, SpecImpactTestMapping,
};

fn mappings(v: Option<&Json>) -> Vec<SpecImpactTestMapping> {
    list(v)
        .iter()
        .map(|t| SpecImpactTestMapping {
            test: gs(t, "test"),
            sections: list(t.get("sections"))
                .iter()
                .map(|s| s.as_str().unwrap_or("").to_string())
                .collect(),
        })
        .collect()
}

fn run_case(x: &MajorBaselineCtx, c: &Json) -> Json {
    let backlinks = match get(Some(c), "backlinks") {
        Some(b @ Json::Object(_)) => Some(b),
        _ => None,
    };
    let tests = match backlinks {
        Some(b) => test_mappings_of_backlinks(b),
        None => mappings(c.get("tests")),
    };
    let edits = list(c.get("edits"));
    let mut out: Vec<(&str, Json)> = Vec::new();
    if backlinks.is_some() {
        out.push((
            "tests",
            Json::Array(
                tests
                    .iter()
                    .map(|t| {
                        obj(vec![
                            ("test", Json::Str(t.test.clone())),
                            (
                                "sections",
                                Json::Array(
                                    t.sections.iter().map(|s| Json::Str(s.clone())).collect(),
                                ),
                            ),
                        ])
                    })
                    .collect(),
            ),
        ));
    }
    match gs(c, "kind").as_str() {
        "worklist" => {
            let change_item = get(Some(c), "changeItem").and_then(|v| v.as_str());
            out.push((
                "worklist",
                clarification_worklist(&x.documents(&edits), &tests, change_item).to_json(),
            ));
        }
        "check" => {
            let worklist_tests = match get(Some(c), "worklistBacklinks") {
                Some(b @ Json::Object(_)) => test_mappings_of_backlinks(b),
                _ => mappings(c.get("worklistTests")),
            };
            let mut worklist =
                clarification_worklist(&x.documents(&[]), &worklist_tests, None).to_json();
            for d in list(c.get("decisions")) {
                if let Json::Object(w) = &mut worklist {
                    for (k, items) in w.iter_mut() {
                        if k != "items" {
                            continue;
                        }
                        let Json::Array(items) = items else { continue };
                        for it in items.iter_mut() {
                            let Json::Object(it) = it else { continue };
                            for (k, cs) in it.iter_mut() {
                                if k != "clarifications" {
                                    continue;
                                }
                                let Json::Array(cs) = cs else { continue };
                                for cl in cs.iter_mut() {
                                    if gs(cl, "sectionId") != gs(&d, "sectionId") {
                                        continue;
                                    }
                                    let Json::Object(cl) = cl else { continue };
                                    for (k, v) in cl.iter_mut() {
                                        if k == "decision" {
                                            *v = d.get("decision").cloned().unwrap_or(Json::Null);
                                        } else if k == "reason" {
                                            *v = d.get("reason").cloned().unwrap_or(Json::Null);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            out.push((
                "check",
                check_clarifications(&x.documents(&edits), &worklist, &tests).to_json(),
            ));
        }
        k => panic!("unknown kind {}", k),
    }
    obj(out)
}

fn joined(v: Option<&Json>) -> String {
    let l: Vec<String> = list(v).iter().map(|x| dart(Some(x))).collect();
    if l.is_empty() {
        "-".to_string()
    } else {
        esc(&l.join(","))
    }
}

fn fields(v: Option<&Json>) -> String {
    match v {
        Some(Json::Object(m)) if !m.is_empty() => esc(&m
            .iter()
            .map(|(k, v)| format!("{}={}", k, dart(Some(v))))
            .collect::<Vec<_>>()
            .join("; ")),
        _ => "-".to_string(),
    }
}

fn clarification_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str("# TomSpecs SOM clarification merge — corpus/clarification_cases.json.\n");
    b.push_str("# Dart and TypeScript must emit byte-identical output.\n");
    b.push_str("FORMAT\t1\n");
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        b.push_str(&format!(
            "CASE\t{}\t{}\t{}\n",
            i,
            gs(c, "kind"),
            esc(&gs(c, "name"))
        ));
        for t in list(get(Some(e), "tests")) {
            b.push_str(&format!(
                "TEST\t{}\t{}\n",
                esc(&gs(&t, "test")),
                joined(t.get("sections"))
            ));
        }
        let g = |v: &Json, k: &str| dart(get(Some(v), k));
        if let Some(w @ Json::Object(_)) = get(Some(e), "worklist") {
            let items = list(w.get("items"));
            let count: usize = items
                .iter()
                .map(|it| list(it.get("clarifications")).len())
                .sum();
            b.push_str(&format!(
                "WORKLIST\t{}\t{}\t{}\n",
                opt(w.get("changeItem")),
                items.len(),
                count
            ));
            for it in &items {
                b.push_str(&format!(
                    "ITEM\t{}\t{}\t{}\t{}\t{}\n",
                    g(it, "document"),
                    g(it, "sectionId"),
                    g(it, "path"),
                    opt(it.get("headline")),
                    fields(it.get("mainText"))
                ));
                for x in list(it.get("clarifications")) {
                    b.push_str(&format!(
                        "CLARIFICATION\t{}\t{}\t{}\t{}\t{}\n",
                        g(&x, "sectionId"),
                        g(&x, "kind"),
                        esc(&g(&x, "origin")),
                        joined(x.get("tests")),
                        fields(x.get("fields"))
                    ));
                }
                for grp in list(it.get("overlaps")) {
                    b.push_str(&format!("OVERLAP\t{}\n", joined(Some(&grp))));
                }
            }
        }
        if let Some(k @ Json::Object(_)) = get(Some(e), "check") {
            for o in list(k.get("clarifications")) {
                b.push_str(&format!(
                    "OUTCOME\t{}\t{}\t{}\n",
                    g(&o, "document"),
                    g(&o, "sectionId"),
                    g(&o, "outcome")
                ));
            }
            for f in list(k.get("findings")) {
                b.push_str(&format!(
                    "FINDING\t{}\t{}\t{}\t{}\t{}\n",
                    g(&f, "code"),
                    g(&f, "document"),
                    g(&f, "sectionId"),
                    opt(f.get("test")),
                    esc(&g(&f, "message"))
                ));
            }
        }
    }
    b
}

/// Replays `clarification_cases.json`.
pub(super) fn test_clarification(c: &mut Checker) {
    let file = read_json("clarification_cases.json");
    let x = MajorBaselineCtx::new();
    let cases = list(file.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let outcome = run_case(&x, case);
        let got = text(&outcome);
        let want = text(case.get("expect").unwrap_or(&Json::Null));
        c.check(
            &format!("clarification.{}", gs(case, "name")),
            got == want,
            &format!("got {} want {}", got, want),
        );
        outcomes.push(outcome);
    }
    println!("clarification: {} cases replayed", cases.len());
    check_log_or_corpus(
        c,
        "clarification",
        "clarification",
        &clarification_log(&cases, &outcomes),
        "UPDATE_CLARIFICATION",
    );
}
