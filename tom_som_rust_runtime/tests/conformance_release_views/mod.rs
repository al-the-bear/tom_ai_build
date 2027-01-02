//! The release-views tier of the conformance corpus: `release_view` (the
//! view filter over feature membership) and `spec_trace` (from a change item
//! or a section to its sections, areas, code and tests, with the trace
//! strip) — `release_views_cases.json` over its own model and document
//! (`release_views.meta.json`, `release_views/release_views.sbp.tomspecs.yaml`),
//! replayed as the Dart reference (`release_views_case_runner.dart`)
//! replays it: every case's outcome against its `expect`, and the log of the
//! outcomes, `golden/release_views/rust.log`, against the committed file and
//! byte for byte against `golden/release_views/dart.log`.
//!
//! `UPDATE_RELEASE_VIEWS=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.

use super::conformance_log::{check_log_or_corpus, get, gs, list, obj, opt, str_list, text};
use super::*;

use tom_som_rust_runtime::{
    release_view, spec_item_id_of, spec_trace, SpecChangeItem, SpecDefectDetail, SpecEvidenceRun,
    SpecImpactTestMapping, SpecReleaseViewLater, SpecTraceExtractEntry, SpecTraceInputs,
    SpecTraceRoute, SpecTraceRun, TRACE_STRIP_COLUMNS,
};

const SBP_FILE: &str = "release_views/release_views.sbp.tomspecs.yaml";
const SBP_NAME: &str = "release_views.sbp.tomspecs.yaml";

/// The items `doc` keeps, in path order, with their headlines.
fn kept(doc: &SpecDocument) -> Json {
    let mut lists = doc.list_paths();
    lists.sort();
    let mut out = Vec::new();
    for l in &lists {
        for item in doc.list_items(l) {
            out.push(obj(vec![
                ("path", Json::Str(item.clone())),
                ("id", Json::Str(spec_item_id_of(doc, &item))),
                (
                    "headline",
                    doc.headline(&item)
                        .map(|h| Json::Str(h.clone()))
                        .unwrap_or(Json::Null),
                ),
            ]));
        }
    }
    Json::Array(out)
}

/// The outcome of the case `c`, as its `expect`.
fn run_case(tree: &SomMetaTree, c: &Json) -> Json {
    let doc = SpecDocument::from_yaml(&read_corpus(SBP_FILE), tree)
        .unwrap_or_else(|e| panic!("{}: {:?}", SBP_FILE, e));
    let mut docs = BTreeMap::new();
    docs.insert(SBP_NAME.to_string(), doc);
    if gs(c, "kind") == "view" {
        let v = release_view(
            &docs,
            &str_list(get(Some(c), "features")),
            SpecReleaseViewLater::by_name(&gs(c, "later")).expect("later"),
            get(Some(c), "path").and_then(|p| p.as_str()),
        );
        let mut out = v.to_json();
        if let Json::Object(pairs) = &mut out {
            pairs.push((
                "documents".to_string(),
                Json::Object(
                    v.documents
                        .iter()
                        .map(|(k, d)| (k.clone(), kept(d)))
                        .collect(),
                ),
            ));
        }
        return out;
    }
    let given = |key: &str| match get(Some(c), key) {
        Some(Json::Array(items)) => Some(items.clone()),
        _ => None,
    };
    let routes: Option<Vec<SpecTraceRoute>> = given("routes").map(|v| {
        v.iter()
            .map(|r| SpecTraceRoute {
                path: gs(r, "path"),
                area: gs(r, "area"),
                ir_document: gs(r, "irDocument"),
            })
            .collect()
    });
    let extracts: Option<Vec<SpecTraceExtractEntry>> = given("extracts").map(|v| {
        v.iter()
            .map(|e| SpecTraceExtractEntry {
                area: gs(e, "area"),
                path: gs(e, "path"),
                section_id: gs(e, "sectionId"),
            })
            .collect()
    });
    let tests: Option<Vec<SpecImpactTestMapping>> = given("tests").map(|v| {
        v.iter()
            .map(|t| SpecImpactTestMapping {
                test: gs(t, "test"),
                sections: str_list(get(Some(t), "sections")),
            })
            .collect()
    });
    let runs: Option<Vec<SpecTraceRun>> = given("runs").map(|v| {
        v.iter()
            .map(|r| SpecTraceRun {
                test: gs(r, "test"),
                result: gs(r, "result"),
            })
            .collect()
    });
    let change_items: Vec<SpecChangeItem> = list(get(Some(c), "changeItems"))
        .iter()
        .map(|i| SpecChangeItem {
            id: gs(i, "id"),
            category: get(Some(i), "category")
                .and_then(|v| v.as_str())
                .map(str::to_string),
            defect: Some(SpecDefectDetail {
                evidence: list(get(Some(i), "evidence"))
                    .iter()
                    .map(|e| SpecEvidenceRun {
                        side: get(Some(e), "side")
                            .and_then(|v| v.as_str())
                            .map(str::to_string),
                        result: get(Some(e), "result")
                            .and_then(|v| v.as_str())
                            .map(str::to_string),
                        ..SpecEvidenceRun::default()
                    })
                    .collect(),
                ..SpecDefectDetail::default()
            }),
            ..SpecChangeItem::default()
        })
        .collect();
    let backlinks = get(Some(c), "backlinks").filter(|b| matches!(b, Json::Object(_)));
    let phase = match get(Some(c), "phase") {
        Some(Json::Int(n)) => Some(*n),
        _ => None,
    };
    let trace = spec_trace(
        &docs,
        get(Some(c), "item").and_then(|v| v.as_str()),
        get(Some(c), "section").and_then(|v| v.as_str()),
        &SpecTraceInputs {
            change_items: &change_items,
            routes: routes.as_deref(),
            extracts: extracts.as_deref(),
            backlinks,
            tests: tests.as_deref(),
            runs: runs.as_deref(),
            phase,
        },
    )
    .unwrap_or_else(|e| panic!("{}", e));
    trace.to_json()
}

/// A list as the log writes it: `-` when empty, its items joined with `,`;
/// anything else as itself.
fn ids(v: Option<&Json>) -> String {
    match v {
        Some(Json::Array(items)) if items.is_empty() => "-".to_string(),
        Some(Json::Array(_)) => str_list(v).join(","),
        Some(Json::Str(s)) => s.clone(),
        None | Some(Json::Null) => "null".to_string(),
        Some(other) => text(other),
    }
}

/// The golden log of the cases' outcomes.
fn release_views_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str("# TomSpecs SOM release views and traces — corpus/release_views_cases.json.\n");
    b.push_str("# Dart and TypeScript must emit byte-identical output.\n");
    b.push_str("FORMAT\t1\n");
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        let kind = gs(c, "kind");
        b.push_str(&format!("CASE\t{}\t{}\t{}\n", i, kind, gs(c, "name")));
        if kind == "view" {
            b.push_str(&format!("FEATURES\t{}\n", ids(get(Some(e), "features"))));
            b.push_str(&format!("DEFERRED\t{}\n", ids(get(Some(e), "deferred"))));
            for x in list(get(Some(e), "items")) {
                b.push_str(&format!(
                    "ITEM\t{}\t{}\t{}\t{}\n",
                    gs(&x, "document"),
                    gs(&x, "id"),
                    gs(&x, "state"),
                    ids(get(Some(&x), "features"))
                ));
            }
            if let Some(Json::Object(docs)) = get(Some(e), "documents") {
                for (name, items) in docs {
                    for x in list(Some(items)) {
                        b.push_str(&format!(
                            "KEPT\t{}\t{}\t{}\n",
                            name,
                            gs(&x, "id"),
                            opt(get(Some(&x), "headline"))
                        ));
                    }
                }
            }
            continue;
        }
        for s in list(get(Some(e), "sections")) {
            b.push_str(&format!(
                "SECTION\t{}\t{}\t{}\t{}\n",
                gs(&s, "document"),
                gs(&s, "path"),
                gs(&s, "sectionId"),
                ids(get(Some(&s), "changeItems"))
            ));
        }
        let areas = match get(Some(e), "areas") {
            Some(Json::Array(a)) if a.is_empty() => "-".to_string(),
            Some(Json::Array(a)) => a
                .iter()
                .map(|x| format!("{}:{}", gs(x, "area"), gs(x, "irDocument")))
                .collect::<Vec<_>>()
                .join(","),
            other => ids(other),
        };
        b.push_str(&format!("ITEMS\t{}\n", ids(get(Some(e), "items"))));
        b.push_str(&format!("AREAS\t{}\n", areas));
        b.push_str(&format!(
            "EXTRACTS\t{}\n",
            ids(get(Some(e), "extractAreas"))
        ));
        b.push_str(&format!("CODE\t{}\n", ids(get(Some(e), "code"))));
        b.push_str(&format!("TESTS\t{}\n", ids(get(Some(e), "tests"))));
        let strip = get(Some(e), "strip").cloned().unwrap_or(Json::Null);
        b.push_str(&format!(
            "STRIP\t{}\n",
            TRACE_STRIP_COLUMNS
                .iter()
                .map(|k| format!("{}={}", k, ids(get(Some(&strip), k))))
                .collect::<Vec<_>>()
                .join(",")
        ));
    }
    b
}

/// Replays `release_views_cases.json`.
pub(super) fn test_release_views(c: &mut Checker) {
    let data = read_json("release_views_cases.json");
    let model = SpecModel::from_json(&read_json(&data.str_or("model")));
    let tree = build_som_meta_tree(&model, "D00SolutionBlueprint")
        .unwrap_or_else(|e| panic!("meta tree: {}", e));
    let cases = list(data.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let outcome = run_case(&tree, case);
        let got = text(&outcome);
        let want = text(case.get("expect").unwrap_or(&Json::Null));
        c.check(
            &format!("releaseViews.{}", gs(case, "name")),
            got == want,
            &format!("got {} want {}", got, want),
        );
        outcomes.push(outcome);
    }
    let log = release_views_log(&cases, &outcomes);
    check_log_or_corpus(
        c,
        "releaseViews",
        "release_views",
        &log,
        "UPDATE_RELEASE_VIEWS",
    );
}
