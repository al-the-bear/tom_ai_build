//! The cross-product check tier of the conformance corpus
//! (`tom_specs_release_cycles.md` §RCY-SYN-CHK, `tom_specs_model_rules.md`
//! §9.7.1): `sync_check_cases.json` over the release tier's model
//! (`release.meta.json`) and a second model version
//! (`sync_partner.meta.json`), replayed as the Dart reference
//! (`sync_check_case_runner.dart`) replays it — `sync_check`, every case's
//! outcome against its `expect`, and the log of the outcomes,
//! `golden/sync_check/rust.log`, against the committed file and byte for
//! byte against `golden/sync_check/dart.log`.
//!
//! `UPDATE_SYNC_CHECK=1` (or `UPDATE_CORPUS=1`) rewrites `rust.log`.

use super::conformance_case_docs::CaseCtx;
use super::conformance_log::{check_log_or_corpus, dart, esc, get, gs, list, str_list, text};
use super::*;

use tom_som_rust_runtime::{sync_check, SpecDocumentSet, SpecSyncAgreed, SpecSyncSide};

/// The models of the tier: `release` (with its trees) and `partner`.
struct SyncModels {
    ctx: CaseCtx,
    partner: SpecModel,
}

impl SyncModels {
    fn model(&self, name: &str) -> &SpecModel {
        if name == "partner" {
            &self.partner
        } else {
            &self.ctx.model
        }
    }

    /// The document `{name, file, edits}`, read with the release model.
    fn load(&self, d: &Json) -> SpecDocument {
        let mut doc = match get(Some(d), "file").and_then(|f| f.as_str()) {
            None => SpecDocument::new(),
            Some(file) => {
                let text = read_corpus(file);
                SpecDocument::from_yaml(&text, &self.ctx.tree(&self.ctx.root_of(&text)))
                    .unwrap_or_else(|e| panic!("{}: {:?}", file, e))
            }
        };
        for e in list(get(Some(d), "edits")) {
            let p = gs(&e, "path");
            match gs(&e, "op").as_str() {
                "formField" => doc.set_form_field(&p, &gs(&e, "field"), &gs(&e, "value")),
                "clear" => doc.remove_values_under(&p),
                "addItem" => {
                    doc.add_list_item_with_section_id(&p, &gs(&e, "sectionId"))
                        .unwrap_or_else(|x| panic!("addItem {}: {}", p, x));
                }
                "itemId" => doc
                    .set_item_section_id(&p, &gs(&e, "value"))
                    .unwrap_or_else(|x| panic!("itemId {}: {}", p, x)),
                "changes" => doc.set_changes(&p, &str_list(get(Some(&e), "value"))),
                op => panic!("unknown edit {}", op),
            }
        }
        doc
    }

    fn side(&self, s: &Json) -> SpecSyncSide<'_> {
        let model = self.model(&gs(s, "model"));
        let docs: Vec<(String, SpecDocument)> = list(get(Some(s), "documents"))
            .iter()
            .map(|d| (gs(d, "name"), self.load(d)))
            .collect();
        let set = SpecDocumentSet::new(model, docs).unwrap_or_else(|e| panic!("set: {}", e));
        SpecSyncSide::new(&gs(s, "product"), set)
    }
}

/// The outcome of the case `c`, as its `expect`.
fn run_case(m: &SyncModels, c: &Json) -> Json {
    let ours = m.side(get(Some(c), "ours").expect("ours"));
    let partner = get(Some(c), "partner")
        .filter(|p| matches!(p, Json::Object(_)))
        .map(|p| m.side(p));
    let mut agreed: HashMap<String, SpecSyncAgreed<'_>> = HashMap::new();
    if let Some(Json::Object(pairs)) = get(Some(c), "agreed") {
        for (k, v) in pairs {
            agreed.insert(
                k.clone(),
                SpecSyncAgreed {
                    document: m.load(get(Some(v), "document").expect("document")),
                    path: gs(v, "path"),
                    model: None,
                },
            );
        }
    }
    let only = match get(Some(c), "only") {
        Some(Json::Array(_)) => Some(str_list(get(Some(c), "only"))),
        _ => None,
    };
    sync_check(
        &ours,
        partner.as_ref(),
        &gs(c, "partnerProduct"),
        &agreed,
        only.as_deref(),
    )
    .to_json()
}

/// `v` as a log field: `-` for null, else escaped.
fn opt(v: Option<&Json>) -> String {
    match v {
        None | Some(Json::Null) => "-".to_string(),
        other => esc(&dart(other)),
    }
}

/// The golden log of the cases' outcomes.
fn sync_check_log(cases: &[Json], outcomes: &[Json]) -> String {
    let mut b = String::new();
    b.push_str("# TomSpecs SOM cross-product check — corpus/sync_check_cases.json.\n");
    b.push_str("# Dart and TypeScript must emit byte-identical output.\n");
    b.push_str("FORMAT\t1\n");
    for (i, (c, e)) in cases.iter().zip(outcomes).enumerate() {
        b.push_str(&format!("CASE\t{}\t{}\n", i, gs(c, "name")));
        for s in list(get(Some(e), "sections")) {
            b.push_str(&format!(
                "SECTION\t{}\t{}\t{}\t{}\n",
                gs(&s, "section"),
                gs(&s, "side"),
                gs(&s, "verdict"),
                opt(get(Some(&s), "reason"))
            ));
            for x in list(get(Some(&s), "entries")) {
                b.push_str(&format!(
                    "ENTRY\t{}\t{}\t{}\n",
                    esc(&gs(&x, "path")),
                    opt(get(Some(&x), "old")),
                    opt(get(Some(&x), "new"))
                ));
            }
            let nc = str_list(get(Some(&s), "notComparable"));
            if !nc.is_empty() {
                b.push_str(&format!("NOTCOMPARABLE\t{}\n", esc(&nc.join(","))));
            }
            let ours = str_list(get(Some(&s), "ourChangeItems"));
            let theirs = str_list(get(Some(&s), "partnerChangeItems"));
            if !ours.is_empty() || !theirs.is_empty() {
                let join = |v: &[String]| {
                    if v.is_empty() {
                        "-".to_string()
                    } else {
                        v.join(",")
                    }
                };
                b.push_str(&format!("ITEMS\t{}\t{}\n", join(&ours), join(&theirs)));
            }
        }
        b.push_str(&format!("CLEAN\t{}\n", dart(get(Some(e), "clean"))));
    }
    b
}

/// Replays `sync_check_cases.json`.
pub(super) fn test_sync_check(c: &mut Checker) {
    let data = read_json("sync_check_cases.json");
    let m = SyncModels {
        ctx: CaseCtx::of(&data),
        partner: SpecModel::from_json(&read_json(&data.str_or("partnerModel"))),
    };
    let cases = list(data.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let outcome = run_case(&m, case);
        let got = text(&outcome);
        let want = text(case.get("expect").unwrap_or(&Json::Null));
        c.check(
            &format!("syncCheck.{}", gs(case, "name")),
            got == want,
            &format!("got {} want {}", got, want),
        );
        outcomes.push(outcome);
    }
    let log = sync_check_log(&cases, &outcomes);
    check_log_or_corpus(c, "syncCheck", "sync_check", &log, "UPDATE_SYNC_CHECK");
}
