//! The replay tier of the conformance corpus (`tom_specs_release_cycles.md`
//! §RCY-PAR-REP): `replay`, `owe_replay` and `owed_replay_states` —
//! `replay_cases.json` over the release tier's model and documents,
//! replayed as the Dart reference (`replay_case_runner.dart`) replays it:
//! every case's outcome against its `expect`, and the log of the outcomes,
//! `golden/replay/rust.log`, against the committed file and byte for byte
//! against `golden/replay/dart.log`.
//!
//! `UPDATE_REPLAY=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.

use super::conformance_log::{check_log_or_corpus, esc, get, gs, list, obj, opt, str_list, text};
use super::conformance_release_folder::{replay as run_cases, FolderCtx};
use super::*;

use tom_som_rust_runtime::{
    owe_replay, owed_replay_states, replay, SpecRelease, SpecReleaseFolderBase, SpecReplayError,
    SpecReplayRequest,
};

/// The document `d` (`{name, file, edits}`) of a case; a null file is an
/// empty document.
fn load(x: &FolderCtx, d: &Json) -> SpecDocument {
    let mut doc = match get(Some(d), "file").and_then(|f| f.as_str()) {
        None => SpecDocument::new(),
        Some(file) => x.load(file),
    };
    x.edit(&mut doc, get(Some(d), "edits"));
    doc
}

fn read(x: &FolderCtx, d: &Json) -> SpecRelease {
    x.release_of(&gs(d, "name"), load(x, d))
}

fn refused(r: &Json, source: &str) -> Json {
    obj(vec![
        (
            "refused",
            obj(vec![
                ("source", Json::Str(source.to_string())),
                ("code", get(Some(r), "code").cloned().unwrap_or(Json::Null)),
                (
                    "concerns",
                    get(Some(r), "concerns").cloned().unwrap_or(Json::Null),
                ),
                (
                    "message",
                    get(Some(r), "message").cloned().unwrap_or(Json::Null),
                ),
            ]),
        ),
        ("result", Json::Null),
        ("prm", Json::Null),
    ])
}

/// The outcome of the case `c`, as its `expect`.
fn run_case(x: &FolderCtx, c: &Json) -> Json {
    match gs(c, "kind").as_str() {
        "replay" => {
            let request = get(Some(c), "request").cloned().unwrap_or(Json::Null);
            let o = get(Some(c), "onto").cloned().unwrap_or(Json::Null);
            let prm = get(Some(&o), "prm").cloned().unwrap_or(Json::Null);
            let onto = SpecReleaseFolderBase {
                documents: list(get(Some(&o), "documents"))
                    .iter()
                    .map(|d| (gs(d, "name"), load(x, d)))
                    .collect(),
                prm_name: gs(&prm, "name"),
                prm: load(x, &prm),
            };
            let select = match get(Some(&request), "select") {
                Some(Json::Array(_)) => Some(str_list(get(Some(&request), "select"))),
                _ => None,
            };
            let line = get(Some(&request), "line").and_then(|l| l.as_str());
            let releases: Vec<SpecRelease> = list(get(Some(c), "releases"))
                .iter()
                .map(|d| read(x, d))
                .collect();
            let version = gs(&request, "version");
            match replay(
                &x.model,
                &load(x, get(Some(c), "items").unwrap_or(&Json::Null)),
                &onto,
                &SpecReplayRequest {
                    version: &version,
                    line,
                    select: select.as_deref(),
                    ..SpecReplayRequest::default()
                },
                &releases,
                None,
            ) {
                Ok(r) => obj(vec![
                    ("refused", Json::Null),
                    ("result", r.to_json()),
                    ("prm", Json::Str(x.yaml(&r.folder.prm))),
                ]),
                Err(SpecReplayError::Replay(e)) => refused(&e.to_json(), "replay"),
                Err(SpecReplayError::Folder(e)) => refused(&e.to_json(), "folder"),
            }
        }
        "owe" => match owe_replay(
            &x.model,
            &load(x, get(Some(c), "release").unwrap_or(&Json::Null)),
            &load(x, get(Some(c), "items").unwrap_or(&Json::Null)),
            get(Some(c), "date").and_then(|d| d.as_str()),
        ) {
            Ok(r) => obj(vec![
                ("refused", Json::Null),
                ("result", r.to_json()),
                ("prm", Json::Str(x.yaml(&r.prm))),
            ]),
            Err(e) => refused(&e.to_json(), "replay"),
        },
        "states" => {
            let release = read(x, get(Some(c), "release").unwrap_or(&Json::Null));
            let product: Vec<SpecRelease> = list(get(Some(c), "product"))
                .iter()
                .map(|d| read(x, d))
                .collect();
            obj(vec![(
                "states",
                Json::Array(
                    owed_replay_states(&release, &product)
                        .iter()
                        .map(|s| s.to_json())
                        .collect(),
                ),
            )])
        }
        k => panic!("unknown case kind {}", k),
    }
}

/// The golden log of the cases' outcomes.
fn replay_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str("# TomSpecs SOM replays — corpus/replay_cases.json.\n");
    b.push_str("# Dart and TypeScript must emit byte-identical output.\n");
    b.push_str("FORMAT\t1\n");
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        let kind = gs(c, "kind");
        b.push_str(&format!("CASE\t{}\t{}\t{}\n", i, kind, gs(c, "name")));
        if kind == "states" {
            for s in list(get(Some(e), "states")) {
                let by = str_list(get(Some(&s), "settledBy"));
                b.push_str(&format!(
                    "STATE\t{}\t{}\t{}\n",
                    opt(get(get(Some(&s), "owed"), "version")),
                    text(get(Some(&s), "settled").unwrap_or(&Json::Null)),
                    if by.is_empty() {
                        "-".to_string()
                    } else {
                        esc(&by.join(","))
                    }
                ));
            }
            continue;
        }
        if let Some(r) = get(Some(e), "refused").filter(|r| matches!(r, Json::Object(_))) {
            b.push_str(&format!(
                "REFUSED\t{}\t{}\t{}\t{}\n",
                gs(r, "source"),
                gs(r, "code"),
                opt(get(Some(r), "concerns")),
                opt(get(Some(r), "message"))
            ));
            continue;
        }
        b.push_str(&format!(
            "RESULT\t{}\n",
            esc(&text(get(Some(e), "result").unwrap_or(&Json::Null)))
        ));
        b.push_str(&format!("PRM\t{}\n", esc(&gs(e, "prm"))));
    }
    b
}

/// Replays `replay_cases.json`.
pub(super) fn test_replay(c: &mut Checker) {
    let data = read_json("replay_cases.json");
    let x = FolderCtx::of(&data);
    let cases = list(data.get("cases"));
    let outcomes = run_cases(c, "replay", &cases, |case| run_case(&x, case));
    let log = replay_log(&cases, &outcomes);
    check_log_or_corpus(c, "replay", "replay", &log, "UPDATE_REPLAY");
}
