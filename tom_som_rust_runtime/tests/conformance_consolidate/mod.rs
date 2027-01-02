//! The consolidation tier of the conformance corpus
//! (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ): `consolidate` —
//! `consolidate_cases.json` over the release tier's model and documents,
//! replayed as the Dart reference (`consolidate_case_runner.dart`) replays
//! it: every case's outcome against its `expect`, and the log of the
//! outcomes — `golden/consolidate/rust.log` — against the committed file and
//! byte for byte against `golden/consolidate/dart.log`.
//!
//! `UPDATE_CONSOLIDATE=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.

use super::conformance_log::{check_log_or_corpus, dart, esc, gs, list, opt, str_list};
use super::conformance_release_folder::{replay, FolderCtx};
use super::*;

use tom_som_rust_runtime::{consolidate, read_spec_release, SpecDocumentSet, SpecRelease};

const PRM_FILE: &str = "release/release.prm.tomspecs.yaml";
const SBP_FILE: &str = "release/release.sbp.tomspecs.yaml";

/// The outcome of the case `c`: the consolidation's JSON.
fn run_case(x: &FolderCtx, c: &Json) -> Json {
    let sets: Vec<SpecDocumentSet<'_>> = list(c.get("releases"))
        .iter()
        .map(|r| {
            SpecDocumentSet::new(
                &x.model,
                vec![
                    (gs(r, "name"), x.load_edited(PRM_FILE, r.get("edits"))),
                    ("release.sbp.tomspecs.yaml".to_string(), x.load(SBP_FILE)),
                ],
            )
            .unwrap_or_else(|e| panic!("{}", e))
        })
        .collect();
    let releases: Vec<SpecRelease> = sets
        .iter()
        .map(|s| {
            read_spec_release(s)
                .unwrap_or_else(|e| panic!("{}", e))
                .expect("a release")
        })
        .collect();
    let pairs: Vec<(&SpecRelease, &SpecDocumentSet<'_>)> = releases.iter().zip(&sets).collect();
    consolidate(&pairs).to_json()
}

fn ids(v: Option<&Json>) -> String {
    let l = str_list(v);
    if l.is_empty() {
        "-".to_string()
    } else {
        l.join(",")
    }
}

/// The log of every case, as the Dart runner's `consolidateLog` writes it.
fn consolidate_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut out = String::new();
    let mut w = |line: String| {
        out.push_str(&line);
        out.push('\n');
    };
    w("# TomSpecs SOM consolidation — corpus/consolidate_cases.json.".into());
    w("# Dart and TypeScript must emit byte-identical output.".into());
    w("FORMAT\t1".into());
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        w(format!("CASE\t{}\t{}", i, gs(c, "name")));
        w(format!(
            "MAJOR\t{}\t{}",
            opt(e.get("product")),
            opt(e.get("major"))
        ));
        w(format!("RELEASES\t{}", ids(e.get("releases"))));
        w(format!("LEFTOUT\t{}", ids(e.get("leftOut"))));
        for (tag, key) in [
            ("FEATURE", "features"),
            ("REQUIREMENT", "requirements"),
            ("STAGE", "stages"),
        ] {
            for x in list(e.get(key)) {
                w(format!(
                    "{}\t{}\t{}\t{}\t{}\t{}",
                    tag,
                    dart(x.get("id")),
                    opt(x.get("deliveredBy")),
                    ids(x.get("deliveredIn")),
                    ids(x.get("switchedOffIn")),
                    dart(x.get("planned"))
                ));
            }
        }
        for x in list(e.get("items")) {
            w(format!(
                "ITEM\t{}\t{}\t{}\t{}\t{}\t{}",
                dart(x.get("item")),
                opt(x.get("status")),
                opt(x.get("replaces")),
                ids(x.get("deliveredIn")),
                ids(x.get("lines")),
                ids(x.get("replayedBy"))
            ));
        }
        let nd = e.get("notDelivered").cloned().unwrap_or(Json::Null);
        for x in list(nd.get("items")) {
            w(format!(
                "NOTITEM\t{}\t{}\t{}",
                dart(x.get("item")),
                opt(x.get("status")),
                dart(x.get("recorded"))
            ));
        }
        for x in list(nd.get("switchedOff")) {
            w(format!(
                "NOTFEATURE\t{}\t{}\t{}",
                dart(x.get("feature")),
                dart(x.get("release")),
                opt(x.get("dependency"))
            ));
        }
        for st in list(nd.get("stages")) {
            w(format!("NOTSTAGE\t{}", dart(Some(&st))));
        }
        for x in list(e.get("openDependencyChanges")) {
            w(format!(
                "OPEN\t{}\t{}\t{}\t{}",
                dart(x.get("release")),
                dart(x.get("id")),
                opt(x.get("status")),
                opt(x.get("title"))
            ));
        }
        for f in list(e.get("findings")) {
            w(format!(
                "FINDING\t{}\t{}\t{}\t{}",
                dart(f.get("code")),
                dart(f.get("release")),
                opt(f.get("concerns")),
                esc(&dart(f.get("message")))
            ));
        }
    }
    out
}

/// Replays `consolidate_cases.json`.
pub(super) fn test_consolidate(c: &mut Checker) {
    let file = read_json("consolidate_cases.json");
    let x = FolderCtx::of(&file);
    let cases = list(file.get("cases"));
    let outcomes = replay(c, "consolidate", &cases, |case| run_case(&x, case));
    println!("consolidate: {} cases replayed", cases.len());
    check_log_or_corpus(
        c,
        "consolidate",
        "consolidate",
        &consolidate_log(&cases, &outcomes),
        "UPDATE_CONSOLIDATE",
    );
}
