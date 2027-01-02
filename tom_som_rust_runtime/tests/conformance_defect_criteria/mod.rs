//! The defect-tools tier of the conformance corpus: `spec_criteria`, the
//! document side of `tomspecs :spec-derivation-check` and
//! `:spec-suite-check`, over `defect_criteria_cases.json`, its model
//! `defect_criteria.meta.json` and its document
//! `defect_criteria/defect_criteria.sbp.tomspecs.yaml`, replayed as the Dart
//! reference (`defect_criteria_case_runner.dart`) replays them: every case's
//! outcome against its `expect` (compact JSON, key order included), and the
//! log — `golden/defect_criteria/rust.log` — against the committed file and
//! byte for byte against `golden/defect_criteria/dart.log`.
//!
//! `UPDATE_DEFECT_CRITERIA=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.

use std::collections::BTreeMap;

use super::conformance_log::{check_log_or_corpus, dart, get, gs, list, obj, text};
use super::*;

use tom_som_rust_runtime::spec_criteria;

fn run_case(model: &SpecModel, c: &Json) -> Json {
    let tree = build_som_meta_tree(model, "D00SolutionBlueprint").expect("the meta tree");
    let mut d = SpecDocument::from_yaml(
        &read_corpus("defect_criteria/defect_criteria.sbp.tomspecs.yaml"),
        &tree,
    )
    .expect("the document");
    for e in list(c.get("edits")) {
        let path = gs(&e, "path");
        match gs(&e, "op").as_str() {
            "formField" => d.set_form_field(&path, &gs(&e, "field"), &gs(&e, "value")),
            "clear" => d.remove_values_under(&path),
            op => panic!("unknown edit {}", op),
        }
    }
    let mut docs = BTreeMap::new();
    docs.insert("defect_criteria.sbp.tomspecs.yaml".to_string(), d);
    let criteria = spec_criteria(&docs);
    obj(vec![
        (
            "criteria",
            Json::Array(criteria.iter().map(|x| x.to_json()).collect()),
        ),
        (
            "clarifications",
            Json::Array(
                criteria
                    .iter()
                    .filter(|x| x.is_clarification())
                    .map(|x| Json::Str(x.section_id.clone()))
                    .collect(),
            ),
        ),
    ])
}

fn defect_criteria_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str(
        "# TomSpecs SOM defect tools, the document side — corpus/defect_criteria_cases.json.\n",
    );
    b.push_str("# Dart and TypeScript must emit byte-identical output.\n");
    b.push_str("FORMAT\t1\n");
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        b.push_str(&format!("CASE\t{}\t{}\n", i, gs(c, "name")));
        for x in list(get(Some(e), "criteria")) {
            let g = |k: &str| dart(get(Some(&x), k));
            let origin = match get(Some(&x), "origin") {
                None | Some(Json::Null) => "-".to_string(),
                v => dart(v),
            };
            b.push_str(&format!(
                "CRITERION\t{}\t{}\t{}\t{}\t{}\n",
                g("document"),
                g("sectionId"),
                g("kind"),
                g("itemId"),
                origin
            ));
        }
        let cl: Vec<String> = list(get(Some(e), "clarifications"))
            .iter()
            .map(|v| dart(Some(v)))
            .collect();
        b.push_str(&format!(
            "CLARIFICATIONS\t{}\n",
            if cl.is_empty() {
                "-".to_string()
            } else {
                cl.join(",")
            }
        ));
    }
    b
}

/// Replays `defect_criteria_cases.json`.
pub(super) fn test_defect_criteria(c: &mut Checker) {
    let file = read_json("defect_criteria_cases.json");
    let model = SpecModel::from_json(&read_json("defect_criteria.meta.json"));
    let cases = list(file.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let outcome = run_case(&model, case);
        let got = text(&outcome);
        let want = text(case.get("expect").unwrap_or(&Json::Null));
        c.check(
            &format!("defect_criteria.{}", gs(case, "name")),
            got == want,
            &format!("got {} want {}", got, want),
        );
        outcomes.push(outcome);
    }
    println!("defect_criteria: {} cases replayed", cases.len());
    check_log_or_corpus(
        c,
        "defect_criteria",
        "defect_criteria",
        &defect_criteria_log(&cases, &outcomes),
        "UPDATE_DEFECT_CRITERIA",
    );
}
