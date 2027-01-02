//! The history-reset tier of the conformance corpus
//! (`tom_specs_release_cycles.md` §RCY-MAJ): `major_baseline` over
//! `major_baseline_cases.json`, its model `major_baseline.meta.json` and its
//! documents `major_baseline/major_baseline.sbp.tomspecs.yaml` and
//! `major_baseline/major_baseline.prm.tomspecs.yaml`, replayed as the Dart
//! reference (`major_baseline_case_runner.dart`) replays them: every case's
//! outcome against its `expect` (compact JSON, key order included), and the
//! log — `golden/major_baseline/rust.log` — against the committed file and
//! byte for byte against `golden/major_baseline/dart.log`.
//!
//! `UPDATE_MAJOR_BASELINE=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`. The
//! context is shared with the clarification tier.

use std::collections::BTreeMap;

use super::conformance_log::{
    check_log_or_corpus, dart, esc, get, gs, list, obj, opt, set, str_list, text,
};
use super::*;

use tom_som_rust_runtime::{
    major_baseline, spec_item_id_of, SpecMajorBaselineInputs, SpecReleasePart,
};

/// The Blueprint's name in the cases.
pub(super) const SBP: &str = "major_baseline.sbp.tomspecs.yaml";
/// The release document's name in the cases.
pub(super) const PRM: &str = "major_baseline.prm.tomspecs.yaml";

/// The model and the documents of the tier.
pub(super) struct MajorBaselineCtx {
    pub(super) model: SpecModel,
}

impl MajorBaselineCtx {
    pub(super) fn new() -> MajorBaselineCtx {
        MajorBaselineCtx {
            model: SpecModel::from_json(&read_json("major_baseline.meta.json")),
        }
    }

    fn load(&self, file: &str, root_type: &str) -> SpecDocument {
        let tree = build_som_meta_tree(&self.model, root_type)
            .unwrap_or_else(|e| panic!("meta tree {}: {}", root_type, e));
        SpecDocument::from_yaml(&read_corpus(file), &tree)
            .unwrap_or_else(|e| panic!("{}: {:?}", file, e))
    }

    /// The two documents with `edits` applied.
    pub(super) fn documents(&self, edits: &[Json]) -> BTreeMap<String, SpecDocument> {
        let mut docs = BTreeMap::new();
        docs.insert(
            SBP.to_string(),
            self.load(
                "major_baseline/major_baseline.sbp.tomspecs.yaml",
                "D00SolutionBlueprint",
            ),
        );
        docs.insert(
            PRM.to_string(),
            self.load(
                "major_baseline/major_baseline.prm.tomspecs.yaml",
                "D14ProductReleaseManagement",
            ),
        );
        for e in edits {
            let d = docs
                .get_mut(&gs(e, "document"))
                .unwrap_or_else(|| panic!("edit of an unknown document"));
            let path = gs(e, "path");
            match gs(e, "op").as_str() {
                "formField" => d.set_form_field(&path, &gs(e, "field"), &gs(e, "value")),
                "clear" => d.remove_values_under(&path),
                "addItem" => {
                    d.add_list_item_with_section_id(&path, &gs(e, "sectionId"))
                        .unwrap_or_else(|x| panic!("{:?}", x));
                }
                "removeItem" => {
                    d.remove_list_item(&path);
                }
                op => panic!("unknown edit {}", op),
            }
        }
        docs
    }
}

fn part(r: Option<&Json>) -> SpecReleasePart {
    let f = |k: &str| get(r, k).and_then(|v| v.as_str()).map(str::to_string);
    SpecReleasePart {
        path: "PRM/release/content".to_string(),
        version: f("version"),
        kind: f("kind"),
        status: f("status"),
        tag: f("tag"),
        ..SpecReleasePart::default()
    }
}

/// The values of every entry of `list` in `doc`: its id and form.
fn revision_entries_of(doc: &SpecDocument, list: &str) -> Json {
    Json::Array(
        doc.list_items(list)
            .iter()
            .map(|item| {
                let form = format!("{}/content", item);
                let mut names = doc.form_field_names(&form);
                names.sort();
                obj(vec![
                    ("path", Json::Str(item.clone())),
                    ("id", Json::Str(spec_item_id_of(doc, item))),
                    (
                        "fields",
                        Json::Object(
                            names
                                .iter()
                                .map(|f| {
                                    (
                                        f.clone(),
                                        doc.form_field(&form, f)
                                            .map(|v| Json::Str(v.clone()))
                                            .unwrap_or(Json::Null),
                                    )
                                })
                                .collect(),
                        ),
                    ),
                ])
            })
            .collect(),
    )
}

fn run_case(x: &MajorBaselineCtx, c: &Json) -> Json {
    let docs = x.documents(&list(c.get("edits")));
    let reachable = str_list(c.get("reachable"));
    let reach = |r: &str| reachable.iter().any(|x| x == r);
    let release = part(c.get("release"));
    let previous = part(c.get("previous"));
    let author = get(Some(c), "author")
        .and_then(|v| v.as_str())
        .map(str::to_string);
    let delivery = gs(c, "deliveryRecord");
    let date = gs(c, "date");
    match major_baseline(
        &x.model,
        &docs,
        &SpecMajorBaselineInputs {
            release: &release,
            previous: &previous,
            reachable: &reach,
            delivery_record: &delivery,
            date: &date,
            author: author.as_deref(),
        },
    ) {
        Err(e) => obj(vec![("refused", e.to_json())]),
        Ok(r) => {
            let mut out = r.to_json();
            let written = Json::Object(
                r.documents
                    .iter()
                    .filter_map(|d| {
                        let w = r.written.get(&d.name)?;
                        Some((
                            d.name.clone(),
                            revision_entries_of(w, d.list.as_deref().unwrap_or("")),
                        ))
                    })
                    .collect(),
            );
            set(&mut out, "written", written);
            out
        }
    }
}

fn major_baseline_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str("# TomSpecs SOM history reset at a major — corpus/major_baseline_cases.json.\n");
    b.push_str("# Dart and TypeScript must emit byte-identical output.\n");
    b.push_str("FORMAT\t1\n");
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        b.push_str(&format!("CASE\t{}\t{}\n", i, gs(c, "name")));
        if let Some(r @ Json::Object(_)) = get(Some(e), "refused") {
            b.push_str(&format!(
                "REFUSED\t{}\t{}\t{}\n",
                gs(r, "code"),
                opt(get(Some(r), "concerns")),
                esc(&dart(get(Some(r), "message")))
            ));
            for x in list(get(Some(r), "entries")) {
                b.push_str(&format!(
                    "UNREACHABLE\t{}\t{}\t{}\n",
                    dart(get(Some(&x), "document")),
                    dart(get(Some(&x), "id")),
                    opt(get(Some(&x), "changeId"))
                ));
            }
            continue;
        }
        let entry = get(Some(e), "entry");
        let g = |v: Option<&Json>, k: &str| dart(get(v, k));
        b.push_str(&format!(
            "BASELINE\t{}\t{}\t{}\t{}\t{}\n",
            g(Some(e), "major"),
            g(Some(e), "release"),
            g(Some(e), "previous"),
            g(Some(e), "tag"),
            g(entry, "id")
        ));
        b.push_str(&format!(
            "ENTRY\t{}\t{}\t{}\t{}\n",
            g(entry, "version"),
            g(entry, "date"),
            g(entry, "changeId"),
            esc(&g(entry, "summary"))
        ));
        let written = get(Some(e), "written");
        for d in list(get(Some(e), "documents")) {
            b.push_str(&format!(
                "DOCUMENT\t{}\t{}\t{}\t{}\n",
                g(Some(&d), "name"),
                g(Some(&d), "status"),
                opt(get(Some(&d), "entry")),
                opt(get(Some(&d), "author"))
            ));
            for x in list(get(Some(&d), "dropped")) {
                b.push_str(&format!(
                    "DROPPED\t{}\t{}\t{}\n",
                    g(Some(&x), "id"),
                    opt(get(Some(&x), "version")),
                    opt(get(Some(&x), "changeId"))
                ));
            }
            for x in list(get(written, &gs(&d, "name"))) {
                let f = get(Some(&x), "fields");
                b.push_str(&format!(
                    "KEPT\t{}\t{}\t{}\t{}\n",
                    g(Some(&x), "id"),
                    opt(get(f, "version")),
                    opt(get(f, "author")),
                    opt(get(f, "changeId"))
                ));
            }
        }
    }
    b
}

/// Replays `major_baseline_cases.json`.
pub(super) fn test_major_baseline(c: &mut Checker) {
    let file = read_json("major_baseline_cases.json");
    let x = MajorBaselineCtx::new();
    let cases = list(file.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let outcome = run_case(&x, case);
        let got = text(&outcome);
        let want = text(case.get("expect").unwrap_or(&Json::Null));
        c.check(
            &format!("major_baseline.{}", gs(case, "name")),
            got == want,
            &format!("got {} want {}", got, want),
        );
        outcomes.push(outcome);
    }
    println!("major_baseline: {} cases replayed", cases.len());
    check_log_or_corpus(
        c,
        "major_baseline",
        "major_baseline",
        &major_baseline_log(&cases, &outcomes),
        "UPDATE_MAJOR_BASELINE",
    );
}
