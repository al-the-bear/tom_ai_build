//! The dependency-update tier of the conformance corpus
//! (`tom_specs_release_cycles.md` §RCY-DEP-BAC, §RCY-DEP-UPD; `tomspecs
//! :spec-dep-update`): `plan_dependency_update` and
//! `apply_dependency_update`. The case file `dep_update_cases.json` (model
//! `dep_update.meta.json`; documents the release tier's Blueprint,
//! `dep_update/dep_update.prm.tomspecs.yaml` and the dependency-check tier's
//! integration specification) is built by the Dart reference
//! (`dep_update_case_runner.dart`) and replayed here as it replays it.
//!
//! A case: `name`; `documents` and `edits`; `todos`; `options`
//! (`ownerQuest`, `prmSource`, `interfaceBodies`, `providerReleases`,
//! `phaseDates`, `integrationAt`, `gate`, `applied`, `rawDepch`); `expect`
//! `{refused}` or `{plan, depch}`.
//!
//! Every case's outcome is compared with its `expect`; every provider kind is
//! filed and every proposal kind proposed; the log is compared with the
//! committed `golden/dep_update/rust.log` and byte for byte with `dart.log`.
//! `UPDATE_DEP_UPDATE=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.

use super::conformance_log::{check_log_or_corpus, get, gs, list, obj, str_list, text};
use super::conformance_release::RelCtx;
use super::*;

use tom_som_rust_runtime::{
    apply_dependency_update, plan_dependency_update, read_spec_release, SpecDepProposalKind,
    SpecDepTodo, SpecDepUpdateOptions, SpecDocumentSet,
};

const IIS: &str = "dep_check.iis.tomspecs.yaml";
const PRM: &str = "dep_update.prm.tomspecs.yaml";
const DEPCH: &str = "PRM/dependencyChanges/content";

/// The string map member `k` of `o`.
fn strings(o: Option<&Json>, k: &str) -> HashMap<String, String> {
    let mut out = HashMap::new();
    if let Some(Json::Object(pairs)) = get(o, k) {
        for (key, v) in pairs {
            let v = match v {
                Json::Str(x) => x.clone(),
                other => text(other),
            };
            out.insert(key.clone(), v);
        }
    }
    out
}

/// The outcome of the case `c`, as its `expect`.
fn run_case(x: &RelCtx, c: &Json) -> Json {
    let mut docs = x.documents(
        &str_list(get(Some(c), "documents")),
        get(Some(c), "edits"),
        None,
    );
    let o = get(Some(c), "options");
    // A block a person edited that no longer reads: stored as written, past
    // the checks set_content makes (the Markdown reader keeps such a block).
    if let Some(Json::Str(raw)) = get(o, "rawDepch") {
        let prm = &mut docs.iter_mut().find(|(n, _)| n == PRM).expect("the PRM").1;
        let mut json = prm.to_json();
        json.content.insert(DEPCH.to_string(), raw.clone());
        prm.load_json(&json);
    }
    let set = SpecDocumentSet::from_fragments(&x.model, docs).unwrap_or_else(|e| panic!("{}", e));
    let release = read_spec_release(&set)
        .unwrap_or_else(|e| panic!("{}", e))
        .expect("a set without a PRM");
    let mut integration_at = HashMap::new();
    if let Some(Json::Object(pairs)) = get(o, "integrationAt") {
        for (commit, side) in pairs {
            let iis = x
                .documents(
                    &str_list(get(Some(side), "documents")),
                    get(Some(side), "edits"),
                    None,
                )
                .into_iter()
                .find(|(n, _)| n == IIS)
                .map(|(_, d)| d)
                .expect("the integration specification");
            integration_at.insert(commit.clone(), iis);
        }
    }
    let text_of = |k: &str| get(o, k).and_then(|v| v.as_str()).map(str::to_string);
    let options = SpecDepUpdateOptions {
        todos: list(get(Some(c), "todos"))
            .iter()
            .map(SpecDepTodo::from_json)
            .collect(),
        owner_quest: text_of("ownerQuest").unwrap_or_default(),
        prm_source: text_of("prmSource").unwrap_or_default(),
        interface_bodies: strings(o, "interfaceBodies"),
        provider_releases: strings(o, "providerReleases"),
        phase_dates: strings(o, "phaseDates"),
        gate: text_of("gate"),
        integration_at,
        ..SpecDepUpdateOptions::default()
    };
    let result = match get(o, "applied") {
        Some(applied @ Json::Object(_)) => {
            apply_dependency_update(&release, &set, applied, &options)
        }
        _ => plan_dependency_update(&release, &set, &options),
    };
    let result = match result {
        Ok(r) => r,
        Err(e) => {
            return obj(vec![(
                "refused",
                obj(vec![("code", Json::Str(e.code.clone()))]),
            )])
        }
    };
    let mut prm = release.prm(&set).cloned().expect("the PRM");
    result
        .write_to(&mut prm, &x.model, None)
        .unwrap_or_else(|e| panic!("{}", e.message));
    let depch = prm
        .content(&release.dependency_changes_path)
        .map(|v| Json::Str(v.clone()))
        .unwrap_or(Json::Null);
    obj(vec![("plan", result.plan.to_json()), ("depch", depch)])
}

/// `s` with `\`, line breaks and tabs escaped, as the log holds the text.
fn esc(s: &str) -> String {
    s.replace('\\', "\\\\")
        .replace('\n', "\\n")
        .replace('\t', "\\t")
}

/// `v` as a log field: `-` for null, else as Dart prints it.
fn dash(v: Option<&Json>) -> String {
    match v {
        None | Some(Json::Null) => "-".to_string(),
        Some(Json::Str(s)) => s.clone(),
        Some(other) => text(other),
    }
}

/// A plan entry as the log writes it: a body by its length (in UTF-16 code
/// units, as Dart counts it).
fn short(v: &Json) -> Json {
    match v {
        Json::Object(pairs) => Json::Object(
            pairs
                .iter()
                .map(|(k, x)| {
                    let x = match (k.as_str(), x) {
                        ("body" | "ours" | "theirs", Json::Str(s)) => {
                            Json::Str(format!("<{} chars>", s.encode_utf16().count()))
                        }
                        ("body" | "ours" | "theirs", other) => other.clone(),
                        (_, other) => short(other),
                    };
                    (k.clone(), x)
                })
                .collect(),
        ),
        Json::Array(items) => Json::Array(items.iter().map(short).collect()),
        other => other.clone(),
    }
}

/// The log of every case, as `depUpdateLog` of the Dart runner writes it.
fn dep_update_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str("# TomSpecs SOM dependency update — corpus/dep_update_cases.json.\n");
    b.push_str("# Dart and TypeScript must emit byte-identical output.\n");
    b.push_str("FORMAT\t1\n");
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        b.push_str(&format!("CASE\t{}\t{}\n", i, gs(c, "name")));
        if let Some(refused @ Json::Object(_)) = get(Some(e), "refused") {
            b.push_str(&format!("REFUSED\t{}\n", gs(refused, "code")));
            continue;
        }
        let plan = get(Some(e), "plan");
        for (tag, key) in [
            ("C", "create"),
            ("U", "update"),
            ("P", "place"),
            ("PR", "proposals"),
            ("M", "messages"),
            ("W", "prmWrites"),
        ] {
            for x in list(get(plan, key)) {
                b.push_str(&format!("{}\t{}\n", tag, text(&short(&x))));
            }
        }
        for f in list(get(get(plan, "check"), "findings")) {
            b.push_str(&format!(
                "F\t{}\t{}\t{}\t{}\n",
                gs(&f, "code"),
                dash(get(Some(&f), "entry")),
                dash(get(Some(&f), "todo")),
                dash(get(Some(&f), "side"))
            ));
        }
        b.push_str(&format!(
            "D\t{}\n",
            text(get(plan, "derived").unwrap_or(&Json::Null))
        ));
        let depch = match get(Some(e), "depch") {
            None | Some(Json::Null) => String::new(),
            Some(Json::Str(s)) => s.clone(),
            Some(other) => text(other),
        };
        b.push_str(&format!("T\t{}\n", esc(&depch)));
    }
    b
}

/// Replays `dep_update_cases.json`.
pub(super) fn test_dep_update(c: &mut Checker) {
    let data = read_json("dep_update_cases.json");
    let x = RelCtx::new(SpecModel::from_json(&read_json(&data.str_or("model"))));
    let cases = list(data.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let name = format!("dep_update.{}", gs(case, "name"));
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
        c.check(
            &name,
            got == want,
            &byte_diff(
                &name,
                &got.replace(",\"", ",\n\""),
                &want.replace(",\"", ",\n\""),
            ),
        );
        outcomes.push(outcome);
    }

    let mut roles: Vec<String> = Vec::new();
    let mut kinds: Vec<String> = Vec::new();
    for case in &cases {
        let plan = get(case.get("expect"), "plan");
        for x in list(get(plan, "create")) {
            roles.push(gs(&x, "role"));
        }
        for x in list(get(plan, "proposals")) {
            kinds.push(gs(&x, "kind"));
        }
    }
    let want_roles = [
        "candidate",
        "group",
        "change",
        "pullRequest",
        "recheck",
        "negotiation",
        "watch",
        "request",
    ];
    let missing_roles: Vec<&str> = want_roles
        .iter()
        .copied()
        .filter(|r| !roles.iter().any(|x| x == r))
        .collect();
    c.check(
        "dep_update.every provider kind is filed",
        missing_roles.is_empty(),
        &format!("missing {}", missing_roles.join(", ")),
    );
    let missing_kinds: Vec<&str> = SpecDepProposalKind::ALL
        .iter()
        .map(|k| k.name())
        .filter(|k| !kinds.iter().any(|x| x == k))
        .collect();
    c.check(
        "dep_update.every proposal kind is proposed",
        missing_kinds.is_empty(),
        &format!("missing {}", missing_kinds.join(", ")),
    );

    let log = dep_update_log(&cases, &outcomes);
    check_log_or_corpus(c, "dep_update", "dep_update", &log, "UPDATE_DEP_UPDATE");
}
