//! The impact-set tier of the conformance corpus (RC-T4,
//! `tom_specs_release_cycles.md` §RCY-PTH-P0): `SpecImpactVerdicts::read`,
//! `read_impact_tests_map`, `impact_set` and `impact_evaluation_markdown` over
//! `impact_set_cases.json`, replayed as the Dart reference
//! (`impact_set_case_runner.dart`) replays it: every case over the walk of
//! the shared Demo document (`model.meta.json`, `state.json` as `Demo`, the
//! absent `Sidecar` walked too), the area catalogue and — with
//! `extracts: true` — the extracts of `codespecs_extract_cases.json`. Every
//! outcome against its `expect` (compact JSON, key order included), and the
//! log — `golden/impact_set/rust.log` — against the committed file and byte
//! for byte against `golden/impact_set/dart.log`.
//!
//! `UPDATE_IMPACT_SET=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.

use super::conformance_log::{check_log_or_corpus, esc, get, gs, list, obj, text};
use super::*;

use tom_som_rust_runtime::{
    impact_evaluation_markdown, impact_set, read_impact_tests_map, spec_impact_walk,
    write_embedded_yaml, CodeSpecsExtract, SpecImpactRootWalk, SpecImpactSetInputs,
    SpecImpactVerdicts,
};

struct Ctx {
    walk: Vec<SpecImpactRootWalk>,
    catalog: CodeSpecsAreaCatalog,
    extracts: Vec<CodeSpecsExtract>,
}

fn context() -> Ctx {
    let codespecs = read_json("codespecs_extract_cases.json");
    let model = SpecModel::from_json(&read_json("model.meta.json"));
    let mut demo = SpecDocument::new();
    demo.load_json(&DocumentJson::from_json(&read_json("state.json")));
    let mut docs = HashMap::new();
    docs.insert("Demo".to_string(), demo);
    let walk = spec_impact_walk(&model, &docs).expect("the walk");
    let catalog = CodeSpecsAreaCatalog::from_json(codespecs.get("catalog").expect("catalog"))
        .expect("the catalogue loads");
    let extracts = list(codespecs.get("extracts"))
        .iter()
        .map(|x| CodeSpecsExtract::from_yaml(&gs(x, "yaml"), "extract").expect("an extract"))
        .collect();
    Ctx {
        walk,
        catalog,
        extracts,
    }
}

fn opt_str(c: &Json, k: &str) -> Option<String> {
    get(Some(c), k).and_then(|v| v.as_str()).map(str::to_string)
}

/// The outcome of case `c`, as its `expect`.
fn run_case(x: &Ctx, c: &Json) -> Json {
    let refused = |r: Json| {
        obj(vec![
            ("refused", r),
            ("result", Json::Null),
            ("evaluation", Json::Null),
        ])
    };
    let verdicts = match SpecImpactVerdicts::read(&gs(c, "verdicts")) {
        Ok(v) => v,
        Err(e) => return refused(e.to_json()),
    };
    let tests = match opt_str(c, "tests") {
        None => None,
        Some(t) => match read_impact_tests_map(&t) {
            Ok(t) => Some(t),
            Err(e) => return refused(e.to_json()),
        },
    };
    let backlinks = match get(Some(c), "backlinks") {
        Some(b @ Json::Object(_)) => Some(b),
        _ => None,
    };
    let product = opt_str(c, "product");
    let version = opt_str(c, "version");
    let extracts = matches!(get(Some(c), "extracts"), Some(Json::Bool(true)));
    let set = impact_set(
        &x.walk,
        &verdicts,
        &x.catalog,
        &SpecImpactSetInputs {
            extracts: if extracts { Some(&x.extracts) } else { None },
            backlinks,
            tests: tests.as_deref(),
            product: product.clone(),
            version: version.clone(),
        },
    );
    obj(vec![
        ("refused", Json::Null),
        ("result", set.to_json()),
        (
            "evaluation",
            Json::Str(impact_evaluation_markdown(
                &verdicts,
                &set,
                product.as_deref(),
                version.as_deref(),
            )),
        ),
    ])
}

fn impact_set_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str("# TomSpecs SOM impact set — corpus/impact_set_cases.json.\n");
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
        let result = get(Some(e), "result");
        for f in list(get(result, "findings")) {
            b.push_str(&format!("FINDING\t{}\n", esc(&text(&f))));
        }
        let set = match get(result, "set") {
            None | Some(Json::Null) => "-".to_string(),
            Some(s) => esc(&write_embedded_yaml(s, None)),
        };
        b.push_str(&format!("SET\t{}\n", set));
        b.push_str(&format!("EVALUATION\t{}\n", esc(&gs(e, "evaluation"))));
    }
    b
}

/// Replays `impact_set_cases.json`.
pub(super) fn test_impact_set(c: &mut Checker) {
    let file = read_json("impact_set_cases.json");
    let x = context();
    let cases = list(file.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let outcome = run_case(&x, case);
        let got = text(&outcome);
        let want = text(case.get("expect").unwrap_or(&Json::Null));
        c.check(
            &format!("impact_set.{}", gs(case, "name")),
            got == want,
            &format!("got {} want {}", got, want),
        );
        outcomes.push(outcome);
    }
    println!("impact_set: {} cases replayed", cases.len());
    check_log_or_corpus(
        c,
        "impact_set",
        "impact_set",
        &impact_set_log(&cases, &outcomes),
        "UPDATE_IMPACT_SET",
    );
}
