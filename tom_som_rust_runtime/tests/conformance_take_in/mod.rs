//! The take-in tier of the conformance corpus (`tom_specs_release_cycles.md`
//! §RCY-PAR-TAK): `take_in_cases.json` over `change_marks.meta.json`, the
//! change-marks Blueprint and the release document, replayed as the Dart
//! reference (`take_in_case_runner.dart`) replays it: every case's outcome
//! against its `expect` (compact JSON, key order included), and the log of
//! the outcomes — `golden/take_in/rust.log` — against the committed file and
//! byte for byte against `golden/take_in/dart.log`.
//!
//! `UPDATE_TAKE_IN=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.

use super::conformance_case_docs::{load_case_document, CaseCtx};
use super::conformance_log::{check_log_or_corpus, esc, get, gs, list, text};
use super::*;

use tom_som_rust_runtime::{take_in, SpecTakeInOptions, SpecTakeInSide};

/// The outcome of the case `c`, as its `expect`.
fn run_case(c: &Json, x: &CaseCtx) -> Json {
    let side = |s: Option<&Json>| -> SpecTakeInSide {
        SpecTakeInSide {
            documents: vec![(
                "a.sbp.tomspecs.yaml".to_string(),
                load_case_document(x, get(s, "sbp").unwrap_or(&Json::Null)),
            )],
            prm: load_case_document(x, get(s, "prm").unwrap_or(&Json::Null)),
        }
    };
    let options = SpecTakeInOptions {
        date: "2027-03-01".to_string(),
        others: list(get(Some(c), "others"))
            .iter()
            .map(|o| load_case_document(x, o))
            .collect(),
        impact: match get(Some(c), "impact") {
            Some(Json::Null) | None => None,
            Some(i) => Some(i.clone()),
        },
        phase: get(Some(c), "phase").and_then(|p| p.as_i64()),
        author: Some("alice".to_string()),
        at: Some("2027-03-01T10:00+01:00".to_string()),
        schemas: Some(&x.schemas),
    };
    let obj = |kv: Vec<(&str, Json)>| -> Json {
        Json::Object(kv.into_iter().map(|(k, v)| (k.to_string(), v)).collect())
    };
    match take_in(
        &x.model,
        &side(get(Some(c), "release")),
        &side(get(Some(c), "from")),
        &side(get(Some(c), "base")),
        &options,
    ) {
        Ok(r) => obj(vec![
            ("refused", Json::Null),
            ("result", r.to_json()),
            (
                "documents",
                Json::Object(
                    r.changed
                        .iter()
                        .map(|n| {
                            (
                                n.clone(),
                                Json::Str(x.yaml(r.document(n).expect("a changed document"))),
                            )
                        })
                        .collect(),
                ),
            ),
            (
                "prm",
                r.prm.as_ref().map_or(Json::Null, |p| Json::Str(x.yaml(p))),
            ),
        ]),
        Err(e) => obj(vec![
            ("refused", e.to_json()),
            ("result", Json::Null),
            ("documents", Json::Null),
            ("prm", Json::Null),
        ]),
    }
}

/// The log of the outcomes, as `takeInLog` of the Dart runner writes it.
fn take_in_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str("# TomSpecs SOM take-in — corpus/take_in_cases.json.\n");
    b.push_str("# Dart and TypeScript must emit byte-identical output.\n");
    b.push_str("FORMAT\t1\n");
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        b.push_str(&format!("CASE\t{}\t{}\n", i, gs(c, "name")));
        if let Some(r @ Json::Object(_)) = get(Some(e), "refused") {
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
        if let Some(Json::Object(docs)) = get(Some(e), "documents") {
            for (k, v) in docs {
                b.push_str(&format!(
                    "DOCUMENT\t{}\t{}\n",
                    k,
                    esc(v.as_str().unwrap_or(""))
                ));
            }
        }
        let prm = match get(Some(e), "prm") {
            Some(Json::Str(p)) => p.clone(),
            _ => "-".to_string(),
        };
        b.push_str(&format!("PRM\t{}\n", esc(&prm)));
    }
    b
}

/// Replays `take_in_cases.json`.
pub(super) fn test_take_in(c: &mut Checker) {
    let data = read_json("take_in_cases.json");
    let x = CaseCtx::of(&data);
    let cases = list(data.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let name = format!("takeIn.{}", gs(case, "name"));
        let outcome = run_case(case, &x);
        let got = text(&outcome);
        let want = text(case.get("expect").unwrap_or(&Json::Null));
        c.check(&name, got == want, &format!("got {} want {}", got, want));
        outcomes.push(outcome);
    }
    check_log_or_corpus(
        c,
        "takeIn",
        "take_in",
        &take_in_log(&cases, &outcomes),
        "UPDATE_TAKE_IN",
    );
}
