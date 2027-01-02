//! Shared-corpus conformance suite for the Rust generic runtime
//! (`tom_som_rust_runtime`).
//!
//! It loads the language-agnostic conformance corpus produced from the Dart
//! reference (`tom_som_conformance/corpus`) and asserts the Rust port reproduces
//! every golden byte-for-byte and matches every behavioural case:
//!
//!   - model meta-data loads (root + class structure);
//!   - state.json loads and re-serialises identically;
//!   - YAML encode == expected.tomspecs.yaml (byte-for-byte, hierarchical v2);
//!   - YAML decode → memory → encode is byte-stable + preserves the stamp and
//!     lands the fixture memory (state.json);
//!   - Markdown export == expected.tables.md, parse round-trips byte-stable, and the
//!     parsed values land the fixture memory (md.export / md.parse.* /
//!     md.land.*), and applying a parsed import overwrites only the roots it
//!     covers (mdApply[…]);
//!   - the YAML `review:` pass: written back sorted and byte-stable, and stale
//!     entries reported (yamlReview[…]);
//!   - the SOM §4.2/§21 editability contract (classification + refusal message);
//!   - reflection resolution cases;
//!   - validation cases;
//!   - the imperative operations script;
//!   - the generic typed editing script (YRD7 `SpecEditor`);
//!   - the SOM §9 search tier: the portable text-pattern subset, the query /
//!     projection surfaces, the lazy cursor over a mutating document, and the
//!     meta-model-validated node-creation gate;
//!   - the Phase-4 CodeSpecs tier: the routing diagnostic, the per-area extracts
//!     with their YAML/Markdown goldens, the "copied, never composed" guard, and
//!     the `ROUTE-TOTAL` error cases;
//!   - reading the CodeSpecs records back: extract files (round-tripping byte
//!     for byte), the gate record (read, written, edited, refused) and the
//!     scoping of a file set by its record (codespecs_record_cases.json);
//!   - the Stage-A CodeSpecs gate, A1–A5, over every case of
//!     codespecs_gate_cases.json;
//!   - the SOM §11.9 review annotations: every operation of
//!     `SpecReviewAnnotations` over the scripts of annotation_cases.json, and
//!     accepting / rejecting inline marks (inline_mark_cases.json), and
//!     writing changes as marks (change_mark_cases.json);
//!   - review annotations in the YAML form behaving as in the Markdown
//!     rendition, a team round merged in either form included
//!     (review_form_cases.json);
//!   - extracting a review round's answers for a step folder and rendering
//!     them as `answers.md` (answer_cases.json);
//!   - stripped renditions (SOM §11.10): the strip of one value with each
//!     case's options, its pieces restoring the original, and the options'
//!     usage errors (strip_cases.json, `cases` and `usageCases`);
//!   - the merge back of an edited stripped rendition (SOM §11.10): one
//!     value's merge and a whole document's (strip_merge_cases.json,
//!     `valueCases` and `documentCases`);
//!   - the embedded YAML sections (embedded_cases.json, every case kind:
//!     the DocSpecs side, the SOM embedded API, the canonical writing, the
//!     binding and the bundled schema copies; `conformance_embedded/mod.rs`),
//!     its log byte-equal to the Dart reference's;
//!   - the release document `PRM` read with its Blueprint and its checks
//!     (release_check_cases.json; `conformance_release/mod.rs`), and release
//!     change marks with the write path of a release in work
//!     (release_mark_cases.json, change_write_cases.json;
//!     `conformance_change_marks/mod.rs`), their logs byte-equal to the Dart
//!     reference's;
//!   - the SOM §14 DocSpecs tier (one case per violation rule), and its
//!     findings bound to document paths through the renderer's heading map
//!     (docspecs_path_cases.json);
//!   - the section-link readers and the place / filter grammar
//!     (link_reader_cases.json), the link checks of one document
//!     (link_validation_cases.json) and the typed values and headlines under
//!     review (the typedCases of inline_mark_cases.json /
//!     change_mark_cases.json), `tom_specs_model_rules.md` §9.7
//!     (`conformance_links/mod.rs`);
//!   - the document set (`tom_specs_model_rules.md` §9.7): its construction,
//!     the sync report and the global rename (document_set_cases.json), the
//!     derived places of one document (derive_cases.json), and prefill and
//!     backfill (prefill_cases.json, backfill_cases.json)
//!     (`conformance_document_set/mod.rs`);
//!   - the dependency double check of a release against its todos
//!     (dep_check_cases.json; `conformance_dep_check/mod.rs`), its log
//!     byte-equal to the Dart reference's;
//!   - the section extract across the documents of a set
//!     (section_extract_cases.json; `conformance_section_extract/mod.rs`);
//!   - the dependency update of a release — the plan, the back-sync, the
//!     applied record and the refusals (dep_update_cases.json;
//!     `conformance_dep_update/mod.rs`), its log byte-equal to the Dart
//!     reference's;
//!   - the candidates sync of a product's candidates group with its
//!     Blueprint (candidates_sync_cases.json;
//!     `conformance_candidates_sync/mod.rs`), its log byte-equal to the Dart
//!     reference's.
//!
//! `cargo test` is the native runner; exit 0 == all green.

use std::collections::{BTreeMap, HashMap, HashSet};
use std::path::PathBuf;

use tom_som_rust_runtime::json::Json;
use tom_som_rust_runtime::som_facade::{
    check_som_model_version, doc_ref, som_editability_for, som_write_stamp, SomEditability, SomList,
};
use tom_som_rust_runtime::spec_answers::{
    extract_answers, render_answers, SpecAnswerExtract, SpecAnswerRenderOptions,
};
use tom_som_rust_runtime::spec_codespecs_extract::{
    CodeSpecsAreaCatalog, CodeSpecsExtract, CodeSpecsExtractor,
};
use tom_som_rust_runtime::spec_codespecs_gate::{CodeSpecsGate, CodeSpecsGateReport};
use tom_som_rust_runtime::spec_codespecs_records::{
    CodeSpecsExtractSet, CodeSpecsGateEntry, CodeSpecsGateGap, CodeSpecsGateRecord,
    CodeSpecsGateVerdict,
};
use tom_som_rust_runtime::spec_document::{DocumentJson, SpecDocument, SpecListMoveError};
use tom_som_rust_runtime::spec_document_markdown::{SpecDocumentMarkdown, SpecMarkdownResult};
use tom_som_rust_runtime::spec_document_yaml::{
    decode_yaml, encode_yaml, encode_yaml_with_review, rekey_review, stale_review_paths,
    SpecYamlError,
};
use tom_som_rust_runtime::spec_editor::{SomValue, SpecEditor};
use tom_som_rust_runtime::spec_meta::SomMetaTree;
use tom_som_rust_runtime::spec_meta_bridge::build_som_meta_tree;
use tom_som_rust_runtime::spec_model::{
    SpecModel, DEFAULT_MAX_SNAPSHOT_AGE_SECONDS, SECONDS_PER_DAY,
};
use tom_som_rust_runtime::spec_node_creation::{check_add_node, SpecNodeCreator};
use tom_som_rust_runtime::spec_query::{
    SpecQuery, SpecQueryCursor, SpecQueryEngine, SpecQueryMatch, SpecStateFilter,
};
use tom_som_rust_runtime::spec_reflection::SpecReflection;
use tom_som_rust_runtime::spec_review_annotations::{
    apply_inline_marks_text, decide_all_marks_text, mark_change_text, mark_change_text_in_line,
    SpecMarkDecision, SpecQuestionDraft, SpecReviewAnnotationError, SpecReviewAnnotations,
    SpecReviewJsonOptions,
};
use tom_som_rust_runtime::spec_review_merge::{
    merge_reviews, merge_reviews_markdown, SpecReviewMember, SpecReviewMergeOptions,
    SpecReviewedCopy,
};
use tom_som_rust_runtime::spec_section_id::{
    encode_two_letter_date, generate_list_item_section_id, is_collision,
};
use tom_som_rust_runtime::spec_serialization_order::SpecSerializationOrder;
use tom_som_rust_runtime::spec_text_pattern::SomTextPattern;
use tom_som_rust_runtime::spec_validator::{
    deprecated_field_findings, preamble_prose_findings, validate_document,
};
use tom_som_rust_runtime::spec_value_markdown::{
    spec_normalize_url_value, spec_normalize_value_markdown, spec_url_autolink,
};
use tom_som_rust_runtime::yaml::{yaml_parse, YamlMap, YamlValue};
use tom_som_rust_runtime::{
    merge_stripped_value, scan_notation, spec_default_units, spec_generation_units,
    spec_impact_document_files, spec_impact_level, spec_impact_walk, spec_impact_walk_markdown,
    strip_annotations_text, strip_notation_text, validate_spec_document, DocSpecsDocument,
    DocSpecsSchema, DocSpecsValidator, NotationFindingCode, SpecDocumentStrip,
    SpecDocumentStripOptions, SpecImpactFolder, SpecReadableHeader, SpecReadableSource,
    SpecStripMerge, SpecStripMergeOptions, SpecStripOptions, SpecStripTextResult,
    SpecStripUsageError, DOCSPECS_ALL_RULES, DOCSPECS_RULE_REJECTED_BLOCK, SPEC_STANDARD_EMITTERS,
};

mod conformance_candidates_sync;
mod conformance_case_docs;
mod conformance_change_marks;
mod conformance_change_set;
mod conformance_clarification;
mod conformance_consolidate;
mod conformance_defect_criteria;
mod conformance_dep_check;
mod conformance_dep_update;
mod conformance_diff;
mod conformance_document_set;
mod conformance_embedded;
mod conformance_impact_set;
mod conformance_links;
mod conformance_log;
mod conformance_major_baseline;
mod conformance_release;
mod conformance_release_folder;
mod conformance_release_report;
mod conformance_release_views;
mod conformance_rendition;
mod conformance_replay;
mod conformance_round_end;
mod conformance_section_history;
mod conformance_section_extract;
mod conformance_sync_check;
mod conformance_take_in;
mod conformance_three_way_merge;

const MODEL_VERSION: &str = "1.0";

fn corpus_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../tom_som_conformance/corpus")
}

fn read_corpus(name: &str) -> String {
    let path = corpus_dir().join(name);
    std::fs::read_to_string(&path)
        .unwrap_or_else(|e| panic!("read corpus {}: {}", path.display(), e))
}

fn read_json(name: &str) -> Json {
    Json::parse(&read_corpus(name)).unwrap_or_else(|e| panic!("parse corpus {}: {}", name, e))
}

struct Checker {
    passed: usize,
    failed: Vec<String>,
}

impl Checker {
    fn new() -> Checker {
        Checker {
            passed: 0,
            failed: Vec::new(),
        }
    }

    fn check(&mut self, name: &str, cond: bool, detail: &str) {
        if cond {
            self.passed += 1;
        } else if detail.is_empty() {
            self.failed.push(name.to_string());
        } else {
            self.failed.push(format!("{}: {}", name, detail));
        }
    }

    fn finish(&self) {
        let total = self.passed + self.failed.len();
        if !self.failed.is_empty() {
            for f in &self.failed {
                eprintln!("  - {}", f);
            }
            panic!("FAIL: {}/{} checks failed", self.failed.len(), total);
        }
        println!("OK: {} checks passed", total);
    }
}

fn load_model() -> SpecModel {
    SpecModel::from_json(&read_json("model.meta.json"))
}

fn doc_from_state(state: &DocumentJson) -> SpecDocument {
    let mut doc = SpecDocument::new();
    doc.load_json(state);
    doc
}

fn byte_diff(label: &str, actual: &str, expected: &str) -> String {
    if actual == expected {
        return String::new();
    }
    let a_lines: Vec<&str> = actual.split('\n').collect();
    let e_lines: Vec<&str> = expected.split('\n').collect();
    let max = a_lines.len().max(e_lines.len());
    for idx in 0..max {
        let a = a_lines.get(idx).copied().unwrap_or("<EOF>");
        let e = e_lines.get(idx).copied().unwrap_or("<EOF>");
        if a != e {
            return format!(
                "{}: first diff at line {}: got {:?} want {:?}",
                label,
                idx + 1,
                a,
                e
            );
        }
    }
    format!(
        "{}: differ (len got {} want {})",
        label,
        actual.len(),
        expected.len()
    )
}

/// The semantic diff of two specification versions (diff_cases.json).
#[test]
fn conformance_diff() {
    let mut c = Checker::new();
    conformance_diff::test_diff(&mut c);
    c.finish();
}

/// The cross-product check over shared sections (sync_check_cases.json).
#[test]
fn conformance_sync_check() {
    let mut c = Checker::new();
    conformance_sync_check::test_sync_check(&mut c);
    c.finish();
}

/// The release-folder tier (release_folder_cases.json), on its own.
#[test]
fn conformance_release_folder() {
    let mut c = Checker::new();
    conformance_release_folder::test_release_folder(&mut c);
    c.finish();
}

/// The change-set tier (change_set_cases.json), on its own.
#[test]
fn conformance_change_set() {
    let mut c = Checker::new();
    conformance_change_set::test_change_set(&mut c);
    c.finish();
}

/// The consolidation tier (consolidate_cases.json), on its own.
#[test]
fn conformance_consolidate() {
    let mut c = Checker::new();
    conformance_consolidate::test_consolidate(&mut c);
    c.finish();
}

/// The impact set of a release (impact_set_cases.json).
#[test]
fn conformance_impact_set() {
    let mut c = Checker::new();
    conformance_impact_set::test_impact_set(&mut c);
    c.finish();
}

/// The history reset at a major (major_baseline_cases.json).
#[test]
fn conformance_major_baseline() {
    let mut c = Checker::new();
    conformance_major_baseline::test_major_baseline(&mut c);
    c.finish();
}

/// The clarification merge at a major (clarification_cases.json).
#[test]
fn conformance_clarification() {
    let mut c = Checker::new();
    conformance_clarification::test_clarification(&mut c);
    c.finish();
}

/// The document side of the defect tools (defect_criteria_cases.json).
#[test]
fn conformance_defect_criteria() {
    let mut c = Checker::new();
    conformance_defect_criteria::test_defect_criteria(&mut c);
    c.finish();
}

/// The dependency double check (`dep_check_cases.json`).
#[test]
fn conformance_dep_check() {
    let mut c = Checker::new();
    conformance_dep_check::test_dep_check(&mut c);
    c.finish();
}

/// The section extract across the documents of a set
/// (`section_extract_cases.json`).
#[test]
fn conformance_section_extract() {
    let mut c = Checker::new();
    conformance_section_extract::test_section_extract(&mut c);
    c.finish();
}

/// The dependency update (`dep_update_cases.json`).
#[test]
fn conformance_dep_update() {
    let mut c = Checker::new();
    conformance_dep_update::test_dep_update(&mut c);
    c.finish();
}

/// The candidates sync (`candidates_sync_cases.json`).
#[test]
fn conformance_candidates_sync() {
    let mut c = Checker::new();
    conformance_candidates_sync::test_candidates_sync(&mut c);
    c.finish();
}

/// The three-way merge tier (`three_way_merge_cases.json`).
#[test]
fn conformance_three_way_merge() {
    let mut c = Checker::new();
    conformance_three_way_merge::test_three_way_merge(&mut c);
    c.finish();
}

/// The take-in tier (`take_in_cases.json`).
#[test]
fn conformance_take_in() {
    let mut c = Checker::new();
    conformance_take_in::test_take_in(&mut c);
    c.finish();
}

/// The end of a review round (round_end_cases.json).
#[test]
fn conformance_round_end() {
    let mut c = Checker::new();
    conformance_round_end::test_round_end(&mut c);
    c.finish();
}

/// A section's history from a release's round reports
/// (section_history_cases.json).
#[test]
fn conformance_section_history() {
    let mut c = Checker::new();
    conformance_section_history::test_section_history(&mut c);
    c.finish();
}

/// A release's change report (release_report_cases.json).
#[test]
fn conformance_release_report() {
    let mut c = Checker::new();
    conformance_release_report::test_release_report(&mut c);
    c.finish();
}

/// Replays and owed replays (replay_cases.json).
#[test]
fn conformance_replay() {
    let mut c = Checker::new();
    conformance_replay::test_replay(&mut c);
    c.finish();
}

/// Release views and traces (release_views_cases.json).
#[test]
fn conformance_release_views() {
    let mut c = Checker::new();
    conformance_release_views::test_release_views(&mut c);
    c.finish();
}

#[test]
fn conformance() {
    assert!(
        corpus_dir().is_dir(),
        "corpus not found at {}",
        corpus_dir().display()
    );
    let mut c = Checker::new();
    let model = load_model();
    let tree = build_som_meta_tree(&model, "").expect("meta tree");

    test_model_meta(&mut c, &model);
    test_stamp(&mut c, &model);
    test_editability(&mut c);
    test_state_round_trip(&mut c);
    test_yaml_encode(&mut c, &tree);
    test_yaml_decode_round_trip(&mut c, &tree);
    test_markdown_export(&mut c, &model);
    test_markdown_round_trip(&mut c, &model);
    test_markdown_memory_landing(&mut c, &model);
    test_markdown_import_rejections(&mut c, &model);
    test_markdown_apply(&mut c, &model);
    test_assembly(&mut c);
    test_list_move(&mut c, &model);
    test_yaml_review(&mut c, &model, &tree);
    test_yaml_reader(&mut c, &model);
    test_reflection(&mut c, &model);
    test_validation(&mut c, &model);
    test_annotations(&mut c, &model, &tree);
    test_team_annotations(&mut c, &model, &tree);
    test_review_merge(&mut c, &model);
    test_review_form(&mut c, &model, &tree);
    test_inline_marks(&mut c, &model, &tree);
    test_change_marks(&mut c, &model, &tree);
    test_answers(&mut c, &model);
    test_value_markdown(&mut c, &model);
    test_operations(&mut c);
    test_editor(&mut c, &model);
    test_deprecated_fields(&mut c);
    test_preamble_prose(&mut c);
    test_section_id(&mut c);
    test_schema_id(&mut c);
    test_serialization_order(&mut c);
    test_text_pattern(&mut c);
    test_query(&mut c, &model);
    test_projection(&mut c, &model);
    test_codespecs_extract(&mut c, &model);
    test_codespecs_records(&mut c);
    test_codespecs_gate(&mut c);
    test_cursor_script(&mut c, &model);
    test_node_creation_cases(&mut c, &model);
    test_node_creation_script(&mut c, &model);
    test_docspecs(&mut c);
    conformance_embedded::test_embedded(&mut c);
    conformance_release::test_release(&mut c);
    conformance_change_marks::test_change_marks(&mut c);
    test_notation(&mut c);
    test_strip(&mut c, &model);
    test_strip_merge(&mut c, &model);
    test_docspecs_replace(&mut c);
    test_docspecs_paths(&mut c, &model);
    test_generation_units(&mut c, &model);
    test_impact_walk(&mut c);
    test_typed_values(&mut c);
    conformance_links::test_link_readers(&mut c);
    conformance_links::test_link_validation(&mut c);
    conformance_document_set::test_document_set(&mut c);
    conformance_document_set::test_derive_fields(&mut c);
    conformance_document_set::test_prefill_backfill(&mut c);
    conformance_rendition::test_link_rendition(&mut c);
    conformance_rendition::test_set_rendition(&mut c);
    conformance_rendition::test_rendition_schema_tier(&mut c);

    c.finish();
}

fn test_model_meta(c: &mut Checker, model: &SpecModel) {
    let root = &model.roots[0];
    c.check(
        "model.root.sectionId",
        root.section_id == "DEMO",
        &root.section_id,
    );
    c.check("model.root.type", root.type_ == "Demo", &root.type_);
    c.check(
        "model.classCount",
        model.classes.len() == 20,
        &model.classes.len().to_string(),
    );
    let demo = model.class_named("Demo");
    c.check("model.Demo.found", demo.is_some(), "");
    if let Some(demo) = demo {
        let names: Vec<&str> = demo.fields.iter().map(|f| f.name.as_str()).collect();
        // `cards` is the card list (CARD-LST) added by the Demo corpus's Card
        // class; `notes` is the fixture's one `section`-kind member;
        // `deliverables` is the SOM §11.2 generation-unit register
        // (`DLV-LST`).
        let want = [
            "title",
            "summary",
            "priority",
            "count",
            "ratio",
            "score",
            "details",
            "items",
            "refs",
            "cards",
            "meta",
            "control",
            "notes",
            "mixed",
            "registry",
            "deliverables",
        ];
        c.check("model.Demo.fields", names == want, &names.join(","));
    }
}

/// The generation stamp: the five keys the exporter writes, and the staleness
/// verdict every runtime must reach from the same input.
fn test_stamp(c: &mut Checker, model: &SpecModel) {
    // The shared model fixture carries the stamp, minus `containerRoot` (it is a
    // single synthetic document with no container class).
    c.check(
        "stamp.meta.generatedAt",
        model.generated_at == Some(1_784_534_400),
        "",
    );
    c.check(
        "stamp.meta.metaSchemaVersion",
        model.meta_schema_version == Some(1),
        "",
    );
    c.check(
        "stamp.meta.classCount",
        model.class_count == Some(model.classes.len() as i64),
        "",
    );
    c.check(
        "stamp.meta.rootCount",
        model.root_count == Some(model.roots.len() as i64),
        "",
    );
    c.check(
        "stamp.meta.containerRoot",
        model.container_root.is_empty(),
        "",
    );

    let table = read_json("stamp_cases.json");
    c.check(
        "stamp.defaultMaxAgeDays",
        table.get("defaultMaxAgeDays").and_then(|v| v.as_i64())
            == Some(DEFAULT_MAX_SNAPSHOT_AGE_SECONDS / SECONDS_PER_DAY),
        "",
    );
    for kase in table.get("cases").and_then(|v| v.as_array()).unwrap_or(&[]) {
        let name = kase.str_or("name");
        let loaded = SpecModel::from_json(kase.get("model").expect("case.model"));
        let want = kase.get("expect").expect("case.expect");
        let opt = |v: &Json, k: &str| v.get(k).and_then(|x| x.as_i64());
        c.check(
            &format!("stamp[{}].generatedAt", name),
            loaded.generated_at == opt(want, "generatedAtEpochSeconds"),
            &format!("{:?}", loaded.generated_at),
        );
        c.check(
            &format!("stamp[{}].metaSchemaVersion", name),
            loaded.meta_schema_version == opt(want, "metaSchemaVersion"),
            "",
        );
        c.check(
            &format!("stamp[{}].classCount", name),
            loaded.class_count == opt(want, "classCount"),
            "",
        );
        c.check(
            &format!("stamp[{}].rootCount", name),
            loaded.root_count == opt(want, "rootCount"),
            "",
        );
        c.check(
            &format!("stamp[{}].containerRoot", name),
            loaded.container_root == want.str_or("containerRoot"),
            &loaded.container_root,
        );
        c.check(
            &format!("stamp[{}].actualClassCount", name),
            Some(loaded.classes.len() as i64) == opt(want, "actualClassCount"),
            "",
        );
        c.check(
            &format!("stamp[{}].actualRootCount", name),
            Some(loaded.roots.len() as i64) == opt(want, "actualRootCount"),
            "",
        );

        let wc = kase.get("check").expect("case.check");
        let got = loaded.check_stamp(
            opt(wc, "maxAgeDays").unwrap_or(0) * SECONDS_PER_DAY,
            opt(wc, "nowEpochSeconds").unwrap_or(0),
        );
        c.check(
            &format!("stamp[{}].ageSeconds", name),
            got.age_seconds == opt(wc, "ageSeconds"),
            &format!("{:?}", got.age_seconds),
        );
        for (key, actual) in [
            ("isAged", got.is_aged()),
            ("classCountDisagrees", got.class_count_disagrees()),
            ("rootCountDisagrees", got.root_count_disagrees()),
            ("countsDisagree", got.counts_disagree()),
            ("isStale", got.is_stale()),
        ] {
            c.check(
                &format!("stamp[{}].{}", name, key),
                actual == wc.bool_or(key),
                "",
            );
        }
        let want_warnings: Vec<String> = wc
            .get("warnings")
            .and_then(|v| v.as_array())
            .unwrap_or(&[])
            .iter()
            .map(|v| v.as_str().unwrap_or("").to_string())
            .collect();
        c.check(
            &format!("stamp[{}].warnings", name),
            got.warnings() == want_warnings,
            &got.warnings().join(" | "),
        );
    }
}

/// Maps a corpus token — spelled as the Dart constant name — to the Rust port's
/// own spelling.
fn editability_token(token: &str) -> SomEditability {
    match token {
        "editable" => SomEditability::Editable,
        "readOnlyCrossMajor" => SomEditability::ReadOnlyCrossMajor,
        "rejectedNewerMinor" => SomEditability::RejectedNewerMinor,
        "invalidVersion" => SomEditability::InvalidVersion,
        other => panic!("unknown editability token: {}", other),
    }
}

/// The SOM §4.2/§21 version check. The classifier and the check are one rule
/// seen twice — `rejects` is just "the classification is not editable" — so
/// asserting both is what makes a port that classifies right and refuses wrong
/// fail. The message is pinned because `invalidVersion` is one outcome with two
/// causes, and the message is where they separate. The corpus spells "no stamp"
/// and "no refusal" as JSON null; `str_or` maps both to "" — for the stamp that
/// is exactly the CS4-D2 sentinel this port's non-nullable signature uses.
fn test_editability(c: &mut Checker) {
    let table = read_json("editability_cases.json");
    for kase in table.get("cases").and_then(|v| v.as_array()).unwrap_or(&[]) {
        let name = kase.str_or("name");
        let generated = kase.str_or("generated");
        let document_version = kase.str_or("documentVersion");
        let want = editability_token(&kase.str_or("editability"));
        let got = som_editability_for(&generated, &document_version);
        c.check(
            &format!("editability[{}].classification", name),
            got == want,
            &format!("{:?} != {:?}", got, want),
        );

        let raised = match check_som_model_version(&generated, &document_version) {
            Ok(()) => String::new(),
            Err(e) => e.message,
        };
        c.check(
            &format!("editability[{}].rejects", name),
            !raised.is_empty() == kase.bool_or("rejects"),
            &raised,
        );
        c.check(
            &format!("editability[{}].message", name),
            raised == kase.str_or("message"),
            &raised,
        );
        // A JSON null ("may not be written") is this port's `None`.
        let want_stamp = |key: &str| -> Option<String> {
            kase.get(key)
                .and_then(|v| v.as_str())
                .map(|s| s.to_string())
        };
        let stamp = som_write_stamp(&generated, &document_version, false);
        c.check(
            &format!("editability[{}].writeStamp", name),
            stamp == want_stamp("writeStamp"),
            &format!("{:?}", stamp),
        );
        let kept = som_write_stamp(&generated, &document_version, true);
        c.check(
            &format!("editability[{}].keepWriteStamp", name),
            kept == want_stamp("keepWriteStamp"),
            &format!("{:?}", kept),
        );
    }
}

fn test_state_round_trip(c: &mut Checker) {
    let state = DocumentJson::from_json(&read_json("state.json"));
    let doc = doc_from_state(&state);
    let got = doc.to_json().to_canonical_json();
    let want = state.to_canonical_json();
    c.check(
        "state.toJson",
        got == want,
        &format!("got {} want {}", got, want),
    );
}

fn test_yaml_encode(c: &mut Checker, tree: &SomMetaTree) {
    let state = DocumentJson::from_json(&read_json("state.json"));
    let doc = doc_from_state(&state);
    let expected = read_corpus("expected.tomspecs.yaml");
    match encode_yaml(&doc, tree, MODEL_VERSION) {
        Ok(actual) => c.check(
            "yaml.encode",
            actual == expected,
            &byte_diff("yaml.encode", &actual, &expected),
        ),
        Err(e) => c.check("yaml.encode", false, &e.to_string()),
    }
}

fn test_yaml_decode_round_trip(c: &mut Checker, tree: &SomMetaTree) {
    let expected = read_corpus("expected.tomspecs.yaml");
    let contents = match decode_yaml(&expected, tree) {
        Ok(contents) => contents,
        Err(e) => {
            c.check("yaml.decode", false, &e.to_string());
            return;
        }
    };
    c.check(
        "yaml.decode.stamp",
        contents.model_version == MODEL_VERSION,
        &contents.model_version,
    );
    // The decoded document must land the same memory as the state.json fixture.
    let canonical = DocumentJson::from_json(&read_json("state.json"));
    let got = contents.document.to_json().to_canonical_json();
    let want = canonical.to_canonical_json();
    c.check(
        "yaml.decode.memory",
        got == want,
        &format!("got {} want {}", got, want),
    );
    let stamp = if contents.model_version.is_empty() {
        MODEL_VERSION.to_string()
    } else {
        contents.model_version.clone()
    };
    match encode_yaml(&contents.document, tree, &stamp) {
        Ok(actual) => c.check(
            "yaml.decode.reencode",
            actual == expected,
            &byte_diff("yaml.decode.reencode", &actual, &expected),
        ),
        Err(e) => c.check("yaml.decode.reencode", false, &e.to_string()),
    }
}

// --- markdown conformance (SOM §11) -----------------------------------------

// The layout this runtime emits: `tables` (SOM §11.4, §11.5). Its export
// golden is expected.tables.md; expected.tomspecs.md, the `Field:`-line
// layout, is parsed only.
const EXPORT_GOLDEN: &str = "expected.tables.md";

fn test_markdown_export(c: &mut Checker, model: &SpecModel) {
    let state = DocumentJson::from_json(&read_json("state.json"));
    let doc = doc_from_state(&state);
    let expected = read_corpus(EXPORT_GOLDEN);
    match SpecDocumentMarkdown::new(model, &doc).export_root(&model.roots[0]) {
        Ok(actual) => c.check(
            "md.export",
            actual == expected,
            &byte_diff("md.export", &actual, &expected),
        ),
        Err(e) => c.check("md.export", false, &e),
    }
}

fn test_markdown_round_trip(c: &mut Checker, model: &SpecModel) {
    let golden = read_corpus(EXPORT_GOLDEN);
    let state = DocumentJson::from_json(&read_json("state.json"));
    let doc = doc_from_state(&state);
    let parsed = SpecDocumentMarkdown::new(model, &doc).parse(&golden);
    c.check(
        "md.parse.clean",
        parsed.rejections.is_empty(),
        &rej_detail(&parsed),
    );
    let mut re_doc = SpecDocument::new();
    re_doc.load_json(&parsed.to_document_json());
    // YRD3: the stored item id and stored headline round-trip through md.
    c.check(
        "md.parse.storedId",
        re_doc.item_section_id_or("DEMO/REF-LST-1") == "REF-SPEC",
        &re_doc.item_section_id_or("DEMO/REF-LST-1"),
    );
    c.check(
        "md.parse.headline",
        re_doc.headline_or("DEMO/REF-LST-1") == "Reference to the Spec",
        &re_doc.headline_or("DEMO/REF-LST-1"),
    );
    match SpecDocumentMarkdown::new(model, &re_doc).export_root(&model.roots[0]) {
        Ok(actual) => c.check(
            "md.parse.reexport",
            actual == golden,
            &byte_diff("md.parse.reexport", &actual, &golden),
        ),
        Err(e) => c.check("md.parse.reexport", false, &e),
    }
}

// Markdown/YAML convergence: parsing either golden (`expected.tables.md`, the
// reading view's tables, and `expected.tomspecs.md`, the `Field:` lines) and
// applying it must reproduce `state.json` (the YAML-route memory) exactly,
// proving both formats converge on one in-memory document (SOM §8).
fn test_markdown_memory_landing(c: &mut Checker, model: &SpecModel) {
    let canonical = DocumentJson::from_json(&read_json("state.json"));
    let want = canonical.to_canonical_json();
    for (label, golden) in [
        ("tables", "expected.tables.md"),
        ("fields", "expected.tomspecs.md"),
    ] {
        let imported = SpecDocument::from_markdown(&read_corpus(golden), model);
        c.check(
            &format!("md.land.{}.clean", label),
            imported.rejections().is_empty(),
            &rej_detail(&imported.result),
        );
        let got = imported.document.to_json().to_canonical_json();
        c.check(
            &format!("md.land.{}.memory", label),
            got == want,
            &format!("got {} want {}", got, want),
        );
    }
}

/// SOM §11.7: applying a parsed import is a runtime operation. `fromMarkdown`
/// loads a fresh document; `apply` overwrites the covered root of an existing
/// one, keeps every other root, and refuses a result with rejections unless the
/// caller allows them. Each case runs exactly like the Dart reference's
/// `_runMarkdownApplyCase` and is compared field by field with its `expect`.
/// `assembly_cases.json`: [`SpecDocument::assemble`] over ordered fragments,
/// each loaded with `load_json` into a fresh document — the Dart reference's
/// `_runAssemblyCase`. The document split in two must assemble back into
/// `whole`; the other cases pin the refusing rule per store.
fn test_assembly(c: &mut Checker) {
    let table = read_json("assembly_cases.json");
    let canonical = |v: Option<&Json>| match v {
        None | Some(Json::Null) => "null".to_string(),
        Some(v) => DocumentJson::from_json(v).to_canonical_json(),
    };
    for (index, kase) in cases(&table, "cases").iter().enumerate() {
        let tag = format!("assembly[{}]", kase.str_or("name"));
        let mut names = Vec::new();
        let mut docs = Vec::new();
        for pair in kase
            .get("fragments")
            .and_then(|v| v.as_array())
            .unwrap_or(&[])
        {
            let pair = pair.as_array().unwrap_or(&[]);
            names.push(
                pair.first()
                    .and_then(|v| v.as_str())
                    .unwrap_or("")
                    .to_string(),
            );
            docs.push(doc_from_state(&DocumentJson::from_json(
                pair.get(1).unwrap_or(&Json::Null),
            )));
        }
        let fragments: Vec<(&str, &SpecDocument)> =
            names.iter().map(|n| n.as_str()).zip(docs.iter()).collect();
        let result = SpecDocument::assemble(&fragments);
        let expect = kase.get("expect").unwrap_or(&Json::Null);

        let want_ok = expect.get("ok").and_then(|v| v.as_bool());
        c.check(
            &format!("{}.ok", tag),
            want_ok == Some(result.ok()),
            &format!("got {} want {:?}", result.ok(), want_ok),
        );
        let got = match &result.document {
            None => "null".to_string(),
            Some(d) => d.to_json().to_canonical_json(),
        };
        let want = canonical(expect.get("document"));
        c.check(
            &format!("{}.document", tag),
            got == want,
            &format!("got {} want {}", got, want),
        );
        let got_overlaps = Json::Array(
            result
                .overlaps
                .iter()
                .map(|o| {
                    obj(vec![
                        ("store", jstr(&o.store)),
                        ("path", jstr(&o.path)),
                        ("field", jopt(&o.field)),
                        ("fragments", jstrs(&o.fragments)),
                        ("message", jstr(&o.message())),
                    ])
                })
                .collect(),
        );
        let want_overlaps = expect.get("overlaps").unwrap_or(&Json::Null);
        c.check(
            &format!("{}.overlaps", tag),
            json_eq(&got_overlaps, want_overlaps),
            &format!("got {:?} want {:?}", got_overlaps, want_overlaps),
        );
        if index == 0 {
            let whole = canonical(table.get("whole"));
            c.check(
                "assembly.whole",
                got == whole,
                &format!("got {} want {}", got, whole),
            );
        }
    }
}

/// `list_move_cases.json`: [`SpecDocument::move_list_item`] over a loaded
/// state — the renames, the pinned ids and the resulting document, or the
/// refusal mapped to its error word — and [`rekey_review`] over the review
/// re-key table (the Dart reference's `_runListMoveCase`).
fn test_list_move(c: &mut Checker, model: &SpecModel) {
    let table = read_json("list_move_cases.json");
    let pairs = |v: &[(String, String)]| {
        Json::Object(v.iter().map(|(k, x)| (k.clone(), jstr(x))).collect())
    };
    for kase in cases(&table, "cases") {
        let tag = format!("listMove[{}]", kase.str_or("name"));
        let state = kase.get("state").unwrap_or(&Json::Null);
        let mut doc = doc_from_state(&DocumentJson::from_json(state));
        let mv = kase.get("move").unwrap_or(&Json::Null);
        let to_list = mv.get("toList").and_then(|v| v.as_str());
        let to_index = mv.get("toIndex").and_then(|v| v.as_i64()).unwrap_or(0);
        let result = doc.move_list_item(model, &mv.str_or("itemPath"), to_index, to_list);
        let expect = kase.get("expect").unwrap_or(&Json::Null);
        match result {
            Ok(moved) => {
                let got = obj(vec![
                    ("ok", Json::Bool(true)),
                    ("path", jstr(&moved.path)),
                    ("renamed", pairs(&moved.renamed)),
                    ("pinnedIds", pairs(&moved.pinned_ids)),
                ]);
                let want = obj(vec![
                    ("ok", expect.get("ok").cloned().unwrap_or(Json::Null)),
                    ("path", expect.get("path").cloned().unwrap_or(Json::Null)),
                    (
                        "renamed",
                        expect.get("renamed").cloned().unwrap_or(Json::Null),
                    ),
                    (
                        "pinnedIds",
                        expect.get("pinnedIds").cloned().unwrap_or(Json::Null),
                    ),
                ]);
                c.check(
                    &format!("{}.result", tag),
                    json_eq(&got, &want),
                    &format!("got {:?} want {:?}", got, want),
                );
                let got_doc = doc.to_json().to_canonical_json();
                let want_doc = match expect.get("document") {
                    Some(d) => DocumentJson::from_json(d).to_canonical_json(),
                    None => "missing".to_string(),
                };
                c.check(
                    &format!("{}.document", tag),
                    got_doc == want_doc,
                    &format!("got {} want {}", got_doc, want_doc),
                );
            }
            Err(err) => {
                let word = match err {
                    SpecListMoveError::Collision(_) => "collision",
                    SpecListMoveError::IndexOutOfRange { .. } => "range",
                    _ => "argument",
                };
                let got = obj(vec![("ok", Json::Bool(false)), ("error", jstr(word))]);
                c.check(
                    &format!("{}.refusal", tag),
                    json_eq(&got, expect),
                    &format!("got {:?} ({}) want {:?}", got, err, expect),
                );
            }
        }
    }
    for kase in cases(&table, "reviewCases") {
        let tag = format!("reviewRekey[{}]", kase.str_or("name"));
        let review = match json_to_yaml(kase.get("review").unwrap_or(&Json::Null)) {
            YamlValue::Map(m) => m,
            _ => YamlMap::new(),
        };
        let renamed: Vec<(String, String)> = kase
            .get("renamed")
            .and_then(|v| v.as_object())
            .unwrap_or(&[])
            .iter()
            .map(|(k, v)| (k.clone(), v.as_str().unwrap_or("").to_string()))
            .collect();
        let got = yaml_to_json(&YamlValue::Map(rekey_review(&review, &renamed)));
        let want = kase.get("expect").unwrap_or(&Json::Null);
        c.check(
            &tag,
            json_eq(&got, want),
            &format!("got {:?} want {:?}", got, want),
        );
    }
}

/// A corpus JSON value as the YAML codec's value (the typed shapes a `review:`
/// pass holds: null, booleans, integers, floats, strings, maps, sequences).
fn json_to_yaml(v: &Json) -> YamlValue {
    match v {
        Json::Object(pairs) => {
            let mut m = YamlMap::new();
            for (k, x) in pairs {
                m.insert(k.clone(), json_to_yaml(x));
            }
            YamlValue::Map(m)
        }
        Json::Array(items) => YamlValue::Seq(items.iter().map(json_to_yaml).collect()),
        Json::Int(n) => YamlValue::Int(*n),
        Json::Str(s) => YamlValue::Str(s.clone()),
        Json::Bool(b) => YamlValue::Bool(*b),
        Json::Float(f) => YamlValue::Float(*f),
        Json::Null => YamlValue::Null,
    }
}

/// The inverse of [`json_to_yaml`] for comparison against the corpus.
fn yaml_to_json(v: &YamlValue) -> Json {
    match v {
        YamlValue::Map(m) => Json::Object(
            m.iter()
                .map(|(k, x)| (k.clone(), yaml_to_json(x)))
                .collect(),
        ),
        YamlValue::Seq(items) => Json::Array(items.iter().map(yaml_to_json).collect()),
        YamlValue::Int(n) => Json::Int(*n),
        YamlValue::Str(s) => Json::Str(s.clone()),
        YamlValue::Null => Json::Null,
        YamlValue::Bool(b) => Json::Bool(*b),
        YamlValue::Float(f) => Json::Float(*f),
    }
}

fn test_markdown_apply(c: &mut Checker, model: &SpecModel) {
    let table = read_json("markdown_apply_cases.json");
    // The table's DocSpecs schema: the reading view's cases check the
    // `rejectedBlock` findings of the landed document against it.
    let schema = match DocSpecsSchema::from_yaml_text(&table.str_or("schema")) {
        Ok(schema) => Some(schema),
        Err(e) => {
            c.check("mdApply.schema", false, &e);
            None
        }
    };
    for kase in table.get("cases").and_then(|v| v.as_array()).unwrap_or(&[]) {
        let name = kase.str_or("name");
        let markdown = kase.str_or("markdown");
        let (refused, rejection_count, document) = if kase.str_or("op") == "fromMarkdown" {
            let imported = SpecDocument::from_markdown(&markdown, model);
            (
                false,
                imported.rejections().len(),
                imported.document.to_json(),
            )
        } else {
            let base = DocumentJson::from_json(kase.get("base").unwrap_or(&Json::Null));
            let mut document = doc_from_state(&base);
            let parsed = SpecDocumentMarkdown::new(model, &document).parse(&markdown);
            let allow = kase
                .get("allowRejections")
                .and_then(|v| v.as_bool())
                .unwrap_or(false);
            let refused = document.apply_markdown_result(&parsed, allow).is_err();
            (refused, parsed.rejections.len(), document.to_json())
        };
        let expect = kase.get("expect").unwrap_or(&Json::Null);
        let tag = format!("mdApply[{}]", name);
        // The validator reports every kept block of an apply case as
        // `rejectedBlock` (DocSpecs RN-11), with the document path it stands
        // in.
        if let (Some(want), Some(schema)) = (expect.get("rejectedBlocks"), schema.as_ref()) {
            let landed = doc_from_state(&document);
            let got = match validate_spec_document(model, &landed, schema, Some("Demo")) {
                Ok(found) => Json::Array(
                    found
                        .into_iter()
                        .filter(|v| v.rule == DOCSPECS_RULE_REJECTED_BLOCK)
                        .map(|v| {
                            Json::Object(vec![
                                ("line".to_string(), Json::Int(v.line as i64)),
                                ("path".to_string(), Json::Str(v.path)),
                            ])
                        })
                        .collect(),
                ),
                Err(e) => Json::Str(e),
            };
            c.check(
                &format!("{}.rejectedBlocks", tag),
                json_eq(&got, want),
                &format!("got {:?} want {:?}", got, want),
            );
        }
        let want_refused = expect.get("refused").and_then(|v| v.as_bool());
        c.check(
            &format!("{}.refused", tag),
            want_refused == Some(refused),
            &format!("got {} want {:?}", refused, want_refused),
        );
        let want_count = expect.get("rejectionCount").and_then(|v| v.as_i64());
        c.check(
            &format!("{}.rejectionCount", tag),
            want_count == Some(rejection_count as i64),
            &format!("got {} want {:?}", rejection_count, want_count),
        );
        let got = document.to_canonical_json();
        let want = DocumentJson::from_json(expect.get("document").unwrap_or(&Json::Null))
            .to_canonical_json();
        c.check(
            &format!("{}.document", tag),
            got == want,
            &format!("got {} want {}", got, want),
        );
    }
}

/// The typed reading of a review map in the corpus's tagged form
/// (`yaml_review_cases.json`, op `typedReview`), as JSON text: a map as
/// `[key, value]` pairs sorted by key, a list in order, an int as its decimal
/// text, a float as the review writer prints it (`format_yaml_float`), a string
/// as itself.
fn typed_review_map(m: &YamlMap) -> String {
    let mut keys: Vec<&str> = m.keys();
    keys.sort();
    let pairs: Vec<String> = keys
        .iter()
        .map(|k| {
            let v = m.get(k).expect("a key of the map");
            format!(
                "[{},{}]",
                tom_som_rust_runtime::json::encode_str(k),
                typed_review(v)
            )
        })
        .collect();
    format!("{{\"type\":\"map\",\"value\":[{}]}}", pairs.join(","))
}

fn typed_review(v: &YamlValue) -> String {
    let tagged = |t: &str, value: String| format!("{{\"type\":\"{}\",\"value\":{}}}", t, value);
    let text = |s: &str| tom_som_rust_runtime::json::encode_str(s);
    match v {
        YamlValue::Null => "{\"type\":\"null\"}".to_string(),
        YamlValue::Bool(b) => tagged("bool", b.to_string()),
        YamlValue::Int(n) => tagged("int", text(&n.to_string())),
        YamlValue::Float(f) => tagged("float", text(&tom_som_rust_runtime::format_yaml_float(*f))),
        YamlValue::Str(s) => tagged("string", text(s)),
        YamlValue::Seq(items) => tagged(
            "list",
            format!(
                "[{}]",
                items.iter().map(typed_review).collect::<Vec<_>>().join(",")
            ),
        ),
        YamlValue::Map(m) => typed_review_map(m),
    }
}

/// The `review:` pass: written back sorted and byte-stable, and stale entries
/// (unresolvable paths, removed list items) reported. Each case runs exactly
/// like the Dart reference's `_runYamlReviewCase`: `roundTrip` re-encodes the
/// decoded document with its decoded stamp and review pass; `stale` removes the
/// named list items, then asks which review entries no longer resolve.
/// The YAML reader reads every line of a text or refuses it, never skipping a
/// line it cannot place (yaml_reader_cases.json, tom_specs yamlstrict1). A
/// `parse` case runs [`yaml_parse`], a `decode` case the document decoder with
/// the tree of the case's `rootType`; a refusal must be the reader's
/// [`tom_som_rust_runtime::yaml::YamlSyntaxError`] or the decoder's format
/// error, never a value. The line a refusal names is pinned by the reader's
/// own test (`src/yaml.rs`).
fn test_yaml_reader(c: &mut Checker, model: &SpecModel) {
    let table = read_json("yaml_reader_cases.json");
    for kase in table.get("cases").and_then(|v| v.as_array()).unwrap_or(&[]) {
        let tag = format!("yamlReader[{}]", kase.str_or("name"));
        let text = kase.str_or("text");
        let expect = kase.get("expect").expect("an expect");
        // The value read as JSON, or `Err(true)` for an accepted refusal and
        // `Err(false)` with its text for any other error.
        let read: Result<Json, (bool, String)> = match kase.str_or("kind").as_str() {
            "parse" => yaml_parse(&text)
                .map(|v| yaml_to_json(&v))
                .map_err(|e| (true, e.to_string())),
            "decode" => {
                let tree = build_som_meta_tree(model, &kase.str_or("rootType")).expect("meta tree");
                match decode_yaml(&text, &tree) {
                    Ok(_) => Ok(Json::Str("a decoded document".to_string())),
                    Err(e @ (SpecYamlError::Syntax(_) | SpecYamlError::Format(_))) => {
                        Err((true, e.to_string()))
                    }
                    Err(e) => Err((false, e.to_string())),
                }
            }
            k => {
                c.check(&tag, false, &format!("unknown kind {}", k));
                continue;
            }
        };
        if expect.bool_or("refused") {
            let detail = match &read {
                Ok(v) => format!("read {:?}", v),
                Err((accepted, e)) if !accepted => format!("refused with another error: {}", e),
                Err(_) => String::new(),
            };
            c.check(&tag, matches!(read, Err((true, _))), &detail);
        } else {
            let want = expect.get("value").expect("an expected value");
            match read {
                Ok(got) => c.check(
                    &tag,
                    json_eq(&got, want),
                    &format!("got {:?} want {:?}", got, want),
                ),
                Err((_, e)) => c.check(&tag, false, &e),
            }
        }
    }
}

fn test_yaml_review(c: &mut Checker, model: &SpecModel, tree: &SomMetaTree) {
    let table = read_json("yaml_review_cases.json");
    for kase in table.get("cases").and_then(|v| v.as_array()).unwrap_or(&[]) {
        let tag = format!("yamlReview[{}]", kase.str_or("name"));
        let mut contents = match decode_yaml(&kase.str_or("yaml"), tree) {
            Ok(contents) => contents,
            Err(e) => {
                c.check(&tag, false, &e.to_string());
                continue;
            }
        };
        if kase.str_or("op") == "typedReview" {
            let got_text = match contents.review.as_ref() {
                Some(m) => typed_review_map(m),
                None => "{\"type\":\"null\"}".to_string(),
            };
            let got = Json::parse(&got_text).expect("typed review JSON");
            let want = kase.get("expect").expect("an expect");
            c.check(
                &tag,
                json_eq(&got, want),
                &format!("got {:?} want {:?}", got, want),
            );
            continue;
        }
        if kase.str_or("op") == "roundTrip" {
            let want = kase.str_or("expect");
            match encode_yaml_with_review(
                &contents.document,
                tree,
                &contents.model_version,
                contents.review.as_ref(),
            ) {
                Ok(got) => c.check(&tag, got == want, &byte_diff(&tag, &got, &want)),
                Err(e) => c.check(&tag, false, &e.to_string()),
            }
            continue;
        }
        for item in kase
            .get("removeItems")
            .and_then(|v| v.as_array())
            .unwrap_or(&[])
        {
            contents
                .document
                .remove_list_item(item.as_str().unwrap_or(""));
        }
        let empty = YamlMap::new();
        let review = contents.review.as_ref().unwrap_or(&empty);
        let got = stale_review_paths(model, &contents.document, review);
        let want: Vec<String> = kase
            .get("expect")
            .and_then(|v| v.as_array())
            .unwrap_or(&[])
            .iter()
            .map(|v| v.as_str().unwrap_or("").to_string())
            .collect();
        c.check(&tag, got == want, &format!("got {:?} want {:?}", got, want));
    }
}

/// The SOM §11.7 rejection protocol: nothing is silently dropped. Each case
/// asserts both halves together — the full `(line, reason, anchor, message)`
/// report *and* the document that still landed. A port that drops an
/// unplaceable block fails the first; one that reports it and abandons the rest
/// of the parse fails the second. The corpus spells "no anchor" as JSON null;
/// `str_or` maps that to "", which is exactly this port's no-anchor sentinel.
fn test_markdown_import_rejections(c: &mut Checker, model: &SpecModel) {
    let table = read_json("markdown_import_cases.json");
    for kase in table.get("cases").and_then(|v| v.as_array()).unwrap_or(&[]) {
        let name = kase.str_or("name");
        let doc = SpecDocument::new();
        let parsed = SpecDocumentMarkdown::new(model, &doc).parse(&kase.str_or("markdown"));
        let want_rejections = kase
            .get("rejections")
            .and_then(|v| v.as_array())
            .unwrap_or(&[]);
        c.check(
            &format!("md.reject[{}].count", name),
            parsed.rejections.len() == want_rejections.len(),
            &rej_detail(&parsed),
        );
        for (i, want) in want_rejections.iter().enumerate() {
            if i >= parsed.rejections.len() {
                break;
            }
            let got = &parsed.rejections[i];
            let tag = format!("md.reject[{}][{}]", name, i);
            c.check(
                &format!("{}.line", tag),
                got.line as i64 == want.get("line").and_then(|v| v.as_i64()).unwrap_or(-1),
                &got.line.to_string(),
            );
            c.check(
                &format!("{}.reason", tag),
                got.reason == want.str_or("reason"),
                &got.reason,
            );
            c.check(
                &format!("{}.anchor", tag),
                got.anchor == want.str_or("anchor"),
                &got.anchor,
            );
            c.check(
                &format!("{}.message", tag),
                got.message == want.str_or("message"),
                &got.message,
            );
        }
        // The landed document holds the value maps only, as the TS reference
        // loads it; the heading-comment maps are checked on their own below.
        let mut landed = SpecDocument::new();
        let mut landed_json = parsed.to_document_json();
        landed_json.code_specs.clear();
        landed_json.units.clear();
        landed.load_json(&landed_json);
        let got = landed.to_json().to_canonical_json();
        let want = DocumentJson::from_json(kase.get("document").unwrap_or(&Json::Null))
            .to_canonical_json();
        c.check(
            &format!("md.reject[{}].landed", name),
            got == want,
            &format!("got {} want {}", got, want),
        );
        // A case naming the readable header holds it (null: none was read).
        if let Some(want_header) = kase.get("readableHeader") {
            c.check(
                &format!("md.reject[{}].readableHeader", name),
                parsed.readable_header.as_deref() == want_header.as_str(),
                &format!("{:?}", parsed.readable_header),
            );
        }
        // A case naming heading-comment values holds them too (read trimmed).
        for (key, got) in [("codeSpecs", &parsed.code_specs), ("units", &parsed.units)] {
            let Some(want_obj) = kase.get(key).and_then(|v| v.as_object()) else {
                continue;
            };
            let want: BTreeMap<String, String> = want_obj
                .iter()
                .map(|(k, v)| (k.clone(), v.as_str().unwrap_or("").to_string()))
                .collect();
            c.check(
                &format!("md.reject[{}].{}", name, key),
                *got == want,
                &format!("got {:?} want {:?}", got, want),
            );
        }
    }
}

fn rej_detail(r: &SpecMarkdownResult) -> String {
    r.rejections
        .iter()
        .map(|rej| rej.to_display())
        .collect::<Vec<String>>()
        .join("; ")
}

fn test_reflection(c: &mut Checker, model: &SpecModel) {
    let refl = SpecReflection::new(model);
    let cases = read_json("reflection_cases.json");
    for cc in cases.as_array().unwrap() {
        let path = cc.str_or("path");
        let resolves = cc.bool_or("resolves");
        let res = refl.resolve(&path);
        if !resolves {
            c.check(
                &format!("reflect[{}].none", path),
                res.is_none(),
                "expected no resolution",
            );
            continue;
        }
        let res = match res {
            Some(r) => r,
            None => {
                c.check(
                    &format!("reflect[{}].some", path),
                    false,
                    "expected resolution, got nil",
                );
                continue;
            }
        };
        let want_kind = cc.str_or("kind");
        c.check(
            &format!("reflect[{}].kind", path),
            res.kind == want_kind,
            &format!("{} != {}", res.kind, want_kind),
        );
        let field_name = res
            .field
            .as_ref()
            .map(|f| f.name.clone())
            .unwrap_or_default();
        let want_field = opt_str(cc.get("field"));
        c.check(
            &format!("reflect[{}].field", path),
            opt_eq(&field_name, &want_field),
            &format!("{} != {:?}", field_name, want_field),
        );
        let target = res
            .target_class
            .as_ref()
            .map(|t| t.name.clone())
            .unwrap_or_default();
        let want_target = opt_str(cc.get("targetClass"));
        c.check(
            &format!("reflect[{}].target", path),
            opt_eq(&target, &want_target),
            &format!("{} != {:?}", target, want_target),
        );
        c.check(
            &format!("reflect[{}].leaf", path),
            res.is_value_leaf() == cc.bool_or("isValueLeaf"),
            "",
        );
    }
}

fn test_validation(c: &mut Checker, model: &SpecModel) {
    let cases = read_json("validation_cases.json");
    for cc in cases.as_array().unwrap() {
        let name = cc.str_or("name");
        let state = DocumentJson::from_json(cc.get("state").unwrap());
        let doc = doc_from_state(&state);
        // A case naming another corpus model (`model`) is validated with it.
        let case_model = match cc.get("model") {
            None | Some(Json::Null) => None,
            Some(m) => Some(SpecModel::from_json(&read_json(
                m.as_str().expect("validation case model is a file name"),
            ))),
        };
        let errs = validate_document(case_model.as_ref().unwrap_or(model), &doc);
        let got: Vec<(String, String)> = errs
            .iter()
            .map(|e| (e.path.clone(), e.code.clone()))
            .collect();
        let mut want: Vec<(String, String)> = Vec::new();
        if let Some(arr) = cc.get("errors").and_then(|v| v.as_array()) {
            for e in arr {
                want.push((e.str_or("path"), e.str_or("code")));
            }
        }
        c.check(
            &format!("validate[{}]", name),
            got == want,
            &format!("{:?} != {:?}", got, want),
        );
    }
}

/// The SOM §14 DocSpecs tier: one shared schema, one case per violation rule.
///
/// The corpus carries the rule/sectionId/line triples the Dart reference
/// produces; matching them is what proves this port implements each rule at
/// all, rather than merely declaring its name. `str_or` yields `""` for the
/// corpus's JSON null, which is exactly this port's absent-section-id value.
fn test_docspecs(c: &mut Checker) {
    let schema = DocSpecsSchema::from_yaml_text(&read_corpus("docspecs_schema.yaml"))
        .expect("docspecs schema");
    c.check(
        "docspecs.schemaWarnings",
        schema.warnings.is_empty(),
        &format!("{:?}", schema.warnings),
    );
    c.check(
        "docspecs.rootSectionId",
        schema.root_section_id() == "D00",
        &schema.root_section_id(),
    );

    // The cases flagged `tomSpecs` are read in TomSpecs mode (the reading
    // notation's kinds).
    let tom_specs_validator = DocSpecsValidator::with_tom_specs(schema.clone(), true);
    let validator = DocSpecsValidator::new(schema);
    let cases = read_json("docspecs_cases.json");
    let mut covered: Vec<String> = Vec::new();
    for cc in cases.as_array().unwrap() {
        let name = cc.str_or("name");
        let case_validator = if cc.get("tomSpecs").and_then(|t| t.as_bool()) == Some(true) {
            &tom_specs_validator
        } else {
            &validator
        };
        let got: Vec<(String, String, i64)> = case_validator
            .validate_markdown(&cc.str_or("markdown"))
            .iter()
            .map(|v| (v.rule.clone(), v.section_id.clone(), v.line as i64))
            .collect();
        let mut want: Vec<(String, String, i64)> = Vec::new();
        if let Some(arr) = cc.get("violations").and_then(|v| v.as_array()) {
            for v in arr {
                let rule = v.str_or("rule");
                covered.push(rule.clone());
                want.push((
                    rule,
                    v.str_or("sectionId"),
                    v.get("line").and_then(|l| l.as_i64()).unwrap_or(-1),
                ));
            }
        }
        c.check(
            &format!("docspecs[{}]", name),
            got == want,
            &format!("{:?} != {:?}", got, want),
        );
    }

    // The embedded YAML rules (SOM §11.3 rule 7) are exercised by
    // `embedded_cases.json` (its `docspecs` cases, `conformance_embedded`).
    let embedded = read_json("embedded_cases.json");
    for ec in embedded
        .get("cases")
        .and_then(|x| x.as_array())
        .unwrap_or(&[])
    {
        if ec.str_or("kind") != "docspecs" {
            continue;
        }
        let violations = ec.get("expect").and_then(|e| e.get("violations"));
        for v in violations.and_then(|v| v.as_array()).unwrap_or(&[]) {
            covered.push(v.str_or("rule"));
        }
    }

    let uncovered: Vec<&str> = DOCSPECS_ALL_RULES
        .iter()
        .copied()
        .filter(|r| !covered.iter().any(|got| got == r))
        .collect();
    c.check(
        "docspecs.ruleCoverage",
        uncovered.is_empty(),
        &format!("uncovered: {:?}", uncovered),
    );
}

/// A strip case's options, from its name lists and flags.
fn strip_case_options(c: &Json) -> Result<SpecStripOptions, SpecStripUsageError> {
    SpecStripOptions::from_names(
        &str_list(c.get("drop")),
        &str_list(c.get("unmark")),
        &str_list(c.get("appendix")),
        c.get("appendixReferences").and_then(|v| v.as_bool()) == Some(true),
        c.get("headingDivs").and_then(|v| v.as_bool()) == Some(true),
    )
}

/// `stripped` with every piece's removed text put back: the original value.
/// The pieces' offsets count UTF-16 units, so the walk does too.
fn strip_unstrip(stripped: &str, r: &SpecStripTextResult) -> String {
    let t: Vec<u16> = stripped.encode_utf16().collect();
    let mut out: Vec<u16> = Vec::new();
    let mut at = 0;
    for p in &r.pieces {
        out.extend_from_slice(&t[at.min(t.len())..p.anchor.min(t.len())]);
        out.extend(p.removed.encode_utf16());
        at = p.anchor + p.inserted.encode_utf16().count();
    }
    out.extend_from_slice(&t[at.min(t.len())..]);
    String::from_utf16_lossy(&out)
}

/// Stripped renditions (`strip_cases.json`, SOM §11.10): each case's value
/// stripped with `strip_notation_text` (text, counts, appendix, pieces with
/// UTF-16 offsets, refusals), its pieces putting the original back, a
/// comments-only strip equal to `strip_annotations_text`; and the usage cases
/// of `SpecStripOptions::from_names`.
fn test_strip(c: &mut Checker, model: &SpecModel) {
    let table = read_json("strip_cases.json");
    let kases = cases(&table, "cases");
    c.check("strip.cases", !kases.is_empty(), "no cases");
    for kase in kases {
        let text = kase.str_or("text");
        let tag = format!("strip[{}]", kase.str_or("name"));
        let options = match strip_case_options(kase) {
            Ok(o) => o,
            Err(e) => {
                c.check(&tag, false, &format!("usage error {}", e));
                continue;
            }
        };
        let r = strip_notation_text(&text, &options);
        let got = r.to_json();
        let want = kase.get("expect").cloned().unwrap_or(Json::Null);
        c.check(
            &tag,
            json_eq(&got, &want),
            &format!("{:?} != {:?}", got, want),
        );
        let back = strip_unstrip(&r.text, &r);
        c.check(&format!("{}.pieces", tag), back == text, &back);
        let drop = str_list(kase.get("drop"));
        if drop.len() == 1 && drop[0] == "comments" {
            c.check(
                &format!("{}.stripAnnotationsText", tag),
                strip_annotations_text(&text) == r.text,
                &r.text,
            );
        }
    }
    let usage = cases(&table, "usageCases");
    c.check("strip.usageCases", !usage.is_empty(), "no usage cases");
    for kase in usage {
        let tag = format!("strip.usage[{}]", kase.str_or("name"));
        let got = match strip_case_options(kase) {
            Ok(o) => o.to_json(),
            Err(e) => obj(vec![("error", jstr(&e.message))]),
        };
        let want = kase.get("expect").cloned().unwrap_or(Json::Null);
        c.check(
            &tag,
            json_eq(&got, &want),
            &format!("{:?} != {:?}", got, want),
        );
    }

    // headerCases: the readable header's parse, and format and parse are
    // inverse.
    let headers = cases(&table, "headerCases");
    c.check("strip.headerCases", !headers.is_empty(), "no header cases");
    for kase in headers {
        let tag = format!("strip.header[{}]", kase.str_or("name"));
        let got = strip_header_json(&kase.str_or("line"));
        let want = kase.get("expect").cloned().unwrap_or(Json::Null);
        c.check(
            &tag,
            json_eq(&got, &want),
            &format!("got {:?} want {:?}", got, want),
        );
        if let Some(format) = got.get("format").and_then(|f| f.as_str()) {
            let again = strip_header_json(format);
            c.check(
                &format!("{}.inverse", tag),
                again.get("format").and_then(|f| f.as_str()) == Some(format),
                &format!("{:?}", again),
            );
        }
    }

    // documentCases: the document strip over the corpus model and the shared
    // schema, unless the case says `model: false`.
    let schema = DocSpecsSchema::from_yaml_text(&read_corpus("docspecs_schema.yaml"))
        .expect("docspecs_schema.yaml");
    let docs = cases(&table, "documentCases");
    c.check("strip.documentCases", !docs.is_empty(), "no document cases");
    for kase in docs {
        let tag = format!("strip.document[{}]", kase.str_or("name"));
        let options = match strip_case_options(kase) {
            Ok(o) => o,
            Err(e) => {
                c.check(&tag, false, &format!("usage error {}", e));
                continue;
            }
        };
        let doc = doc_from_state(&DocumentJson::from_json(
            kase.get("state").unwrap_or(&Json::Null),
        ));
        let with_model = kase.get("model").and_then(|v| v.as_bool()) != Some(false);
        let source = kase.get("source").map(|sj| SpecReadableSource {
            file: sj.str_or("file"),
            revision: sj
                .get("revision")
                .and_then(|v| v.as_str())
                .map(str::to_string),
            commit: sj
                .get("commit")
                .and_then(|v| v.as_str())
                .map(str::to_string),
            dirty: sj.get("dirty").and_then(|v| v.as_bool()) == Some(true),
        });
        let root_type = kase.get("rootType").and_then(|v| v.as_str());
        let extra = SpecDocumentStripOptions {
            model: with_model.then_some(model),
            schema: with_model.then_some(&schema),
            root_type,
            source: source.as_ref(),
            ..Default::default()
        };
        let r = SpecDocumentStrip::strip(&doc, &options, &extra);
        let got = r.to_json();
        let want = kase.get("expect").cloned().unwrap_or(Json::Null);
        for key in [
            "kept",
            "removedItems",
            "appendix",
            "dropped",
            "unmarked",
            "appended",
            "marksDropped",
            "readableHeader",
            "readable",
            "findings",
        ] {
            let (g, w) = (
                got.get(key).unwrap_or(&Json::Null),
                want.get(key).unwrap_or(&Json::Null),
            );
            let detail = match (g.as_str(), w.as_str()) {
                (Some(gs), Some(ws)) => byte_diff(key, gs, ws),
                _ => format!("got {:?} want {:?}", g, w),
            };
            c.check(&format!("{}.{}", tag, key), json_eq(g, w), &detail);
        }
        let g = r.document.to_json().to_canonical_json();
        let w = DocumentJson::from_json(want.get("document").unwrap_or(&Json::Null))
            .to_canonical_json();
        c.check(
            &format!("{}.document", tag),
            g == w,
            &format!("got {} want {}", g, w),
        );
        // The readable rendition reads back with its header (SOM §11.1).
        if let Some(readable) = &r.readable {
            let empty = SpecDocument::new();
            let parsed = SpecDocumentMarkdown::new(model, &empty).parse(readable);
            c.check(
                &format!("{}.readsBackHeader", tag),
                parsed.readable_header.as_deref() == Some(r.readable_header.as_str()),
                &format!("{:?}", parsed.readable_header),
            );
        }
        // stripped() is the strip with `drop: [comments]` alone.
        if !with_model
            && options.drop.len() == 1
            && options.drop.contains("comments")
            && options.unmark.is_empty()
            && options.appendix.is_empty()
        {
            let mut annotated = doc.clone();
            let plain = SpecReviewAnnotations::new(&mut annotated).stripped();
            let pc = plain.to_json().to_canonical_json();
            c.check(&format!("{}.stripped()", tag), pc == w, &pc);
        }
    }
}

/// `text` with each `[find, replace]` of `edits` applied; each find occurs
/// exactly once (an empty find replaces an empty text).
fn strip_merge_apply_edits(text: &str, edits: Option<&Json>) -> Result<String, String> {
    let mut out = text.to_string();
    let empty = Vec::new();
    let list = match edits {
        Some(Json::Array(a)) => a,
        _ => &empty,
    };
    for e in list {
        let pair = match e {
            Json::Array(p) if p.len() == 2 => p,
            _ => return Err("bad edit".to_string()),
        };
        let (Some(find), Some(replace)) = (pair[0].as_str(), pair[1].as_str()) else {
            return Err("bad edit".to_string());
        };
        if find.is_empty() {
            if !out.is_empty() {
                return Err("an empty find needs an empty text".to_string());
            }
            out = replace.to_string();
            continue;
        }
        if out.matches(find).count() != 1 {
            return Err(format!("the edit \"{}\" does not occur exactly once", find));
        }
        out = out.replacen(find, replace, 1);
    }
    Ok(out)
}

/// The merge back (`strip_merge_cases.json`, SOM §11.10): each value case's
/// `merge_stripped_value` against its expected JSON, and each document case's
/// `SpecStripMerge::merge` — exit code, staleness, report and merged document
/// (as canonical document JSON) or the usage error.
fn test_strip_merge(c: &mut Checker, model: &SpecModel) {
    let table = read_json("strip_merge_cases.json");
    let schema = DocSpecsSchema::from_yaml_text(&read_corpus("docspecs_schema.yaml"))
        .expect("docspecs_schema.yaml");
    let values = cases(&table, "valueCases");
    c.check(
        "stripMerge.valueCases",
        values.len() == 23,
        &values.len().to_string(),
    );
    for kase in values {
        let tag = format!("stripMerge.value[{}]", kase.str_or("name"));
        let options = match strip_case_options(kase) {
            Ok(o) => o,
            Err(e) => {
                c.check(&tag, false, &format!("usage error {}", e));
                continue;
            }
        };
        let original = kase.str_or("original");
        let s = strip_notation_text(&original, &options);
        let edited = match strip_merge_apply_edits(&s.text, kase.get("edits")) {
            Ok(e) => e,
            Err(e) => {
                c.check(&tag, false, &e);
                continue;
            }
        };
        let got = merge_stripped_value(&original, &s.text, &edited, &s.pieces).to_json();
        let want = kase.get("expect").cloned().unwrap_or(Json::Null);
        c.check(
            &tag,
            json_eq(&got, &want),
            &format!("{:?} != {:?}", got, want),
        );
    }
    let doc = |j: Option<&Json>| doc_from_state(&DocumentJson::from_json(j.unwrap_or(&Json::Null)));
    let docs = cases(&table, "documentCases");
    c.check(
        "stripMerge.documentCases",
        docs.len() == 20,
        &docs.len().to_string(),
    );
    for kase in docs {
        let tag = format!("stripMerge.document[{}]", kase.str_or("name"));
        let state = doc(kase.get("state"));
        let source = kase.get("source").map(|sj| SpecReadableSource {
            file: sj.str_or("file"),
            revision: sj
                .get("revision")
                .and_then(|v| v.as_str())
                .map(str::to_string),
            commit: sj
                .get("commit")
                .and_then(|v| v.as_str())
                .map(str::to_string),
            dirty: sj.get("dirty").and_then(|v| v.as_bool()) == Some(true),
        });
        let strip_options = match strip_case_options(kase) {
            Ok(o) => o,
            Err(e) => {
                c.check(&tag, false, &format!("usage error {}", e));
                continue;
            }
        };
        let stripped = SpecDocumentStrip::strip(
            &state,
            &strip_options,
            &SpecDocumentStripOptions {
                model: Some(model),
                schema: Some(&schema),
                root_type: None,
                source: source.as_ref(),
                ..Default::default()
            },
        );
        let edited = match strip_merge_apply_edits(
            stripped.readable.as_deref().unwrap_or(""),
            kase.get("edits"),
        ) {
            Ok(e) => e,
            Err(e) => {
                c.check(&tag, false, &e);
                continue;
            }
        };
        let given = match kase.get("options").map(strip_case_options) {
            None => None,
            Some(Ok(o)) => Some(o),
            Some(Err(e)) => {
                c.check(&tag, false, &format!("usage error {}", e));
                continue;
            }
        };
        let current = kase.get("current").map(|j| doc(Some(j)));
        let base = kase.get("base").map(|j| doc(Some(j)));
        let commits = kase.get("commits");
        let load = |s: &SpecReadableSource| -> Option<SpecDocument> {
            let j = commits?.get(s.commit.as_deref()?)?;
            Some(doc(Some(j)))
        };
        let extra = SpecStripMergeOptions {
            model: Some(model),
            schema: Some(&schema),
            root_type: None,
            options: given.as_ref(),
            current_revision: kase.get("currentRevision").and_then(|v| v.as_str()),
            base: base.as_ref(),
            load_base: Some(&load),
            ..Default::default()
        };
        let want = kase.get("expect").cloned().unwrap_or(Json::Null);
        let none = Json::Null;
        match SpecStripMerge::merge(current.as_ref().unwrap_or(&state), &edited, &extra) {
            Err(e) => {
                let w = want.get("error").unwrap_or(&none);
                c.check(
                    &tag,
                    json_eq(&jstr(&e.message), w),
                    &format!("error {:?} != {:?}", e.message, w),
                );
            }
            Ok(r) => {
                let got = obj(vec![
                    ("exitCode", Json::Int(r.exit_code() as i64)),
                    ("stale", Json::Bool(r.stale)),
                    ("report", jstrs(&r.report())),
                    ("error", Json::Null),
                ]);
                let mut same = true;
                let mut detail = String::new();
                for key in ["exitCode", "stale", "report", "error"] {
                    let (g, w) = (
                        got.get(key).unwrap_or(&none),
                        want.get(key).unwrap_or(&none),
                    );
                    if !json_eq(g, w) {
                        same = false;
                        detail = format!("{}: {:?} != {:?}", key, g, w);
                    }
                }
                let wd = want.get("document").filter(|d| !matches!(d, Json::Null));
                let g = r.document.as_ref().map(|d| d.to_json().to_canonical_json());
                let w = wd.map(|d| DocumentJson::from_json(d).to_canonical_json());
                if g != w {
                    same = false;
                    detail = format!("document: {:?} != {:?}", g, w);
                }
                c.check(&tag, same, &detail);
            }
        }
    }
}

/// A `headerCases` entry's parse as the corpus writes it, or null.
fn strip_header_json(line: &str) -> Json {
    let Some(h) = SpecReadableHeader::parse(line) else {
        return Json::Null;
    };
    let Json::Object(mut out) = h.options.to_json() else {
        return Json::Null;
    };
    if let Some(s) = &h.source {
        out.push((
            "source".to_string(),
            obj(vec![
                ("file", jstr(&s.file)),
                ("revision", jopt(&s.revision)),
                ("commit", jopt(&s.commit)),
                ("dirty", Json::Bool(s.dirty)),
            ]),
        ));
    }
    out.push((
        "format".to_string(),
        jstr(&SpecReadableHeader::format(&h.options, h.source.as_ref())),
    ));
    Json::Object(out)
}

/// The reading notation (`notation_cases.json`): each text value scanned with
/// `scan_notation` — its elements (UTF-16 `start`/`end`, `line`/`endLine`,
/// `source`/`content`, nesting) and findings — and the validator cases, the
/// nine notation rules of the embedded DocSpecs validator (DocSpecs
/// specification, Reading Notation RN-1 … RN-13).
fn test_notation(c: &mut Checker) {
    let table = read_json("notation_cases.json");
    let mut codes: Vec<String> = Vec::new();
    for cc in table
        .get("cases")
        .and_then(|v| v.as_array())
        .expect("cases")
    {
        let name = cc.str_or("name");
        let text = cc.str_or("text");
        let tom_specs = cc.get("tomSpecs").and_then(|v| v.as_bool()) == Some(true);
        let scan = scan_notation(&text, tom_specs);
        let elements = Json::Array(scan.elements.iter().map(|e| e.to_json(&text)).collect());
        let findings = Json::Array(scan.findings.iter().map(|f| f.to_json()).collect());
        let want_elements = cc.get("elements").cloned().unwrap_or(Json::Null);
        let want_findings = cc.get("findings").cloned().unwrap_or(Json::Null);
        c.check(
            &format!("notation.scan[{}].elements", name),
            elements == want_elements,
            &format!("{:?} != {:?}", elements, want_elements),
        );
        c.check(
            &format!("notation.scan[{}].findings", name),
            findings == want_findings,
            &format!("{:?} != {:?}", findings, want_findings),
        );
        for f in want_findings.as_array().unwrap_or(&[]) {
            codes.push(f.str_or("code"));
        }
    }
    let uncovered: Vec<&str> = NotationFindingCode::ALL
        .iter()
        .map(|c| c.as_str())
        .filter(|c| !codes.iter().any(|got| got == c))
        .collect();
    c.check(
        "notation.codeCoverage",
        uncovered.is_empty(),
        &format!("uncovered: {:?}", uncovered),
    );
    let schema = DocSpecsSchema::from_yaml_text(&read_corpus("docspecs_schema.yaml"))
        .expect("docspecs schema");
    for cc in table
        .get("validatorCases")
        .and_then(|v| v.as_array())
        .expect("validatorCases")
    {
        let tom_specs = cc.get("tomSpecs").and_then(|v| v.as_bool()) == Some(true);
        let validator = DocSpecsValidator::with_tom_specs(schema.clone(), tom_specs);
        let got: Vec<(String, String, i64)> = validator
            .validate_markdown(&cc.str_or("markdown"))
            .iter()
            .map(|v| (v.rule.clone(), v.section_id.clone(), v.line as i64))
            .collect();
        let want: Vec<(String, String, i64)> = cc
            .get("violations")
            .and_then(|v| v.as_array())
            .unwrap_or(&[])
            .iter()
            .map(|v| {
                (
                    v.str_or("rule"),
                    v.str_or("sectionId"),
                    v.get("line").and_then(|l| l.as_i64()).unwrap_or(-1),
                )
            })
            .collect();
        c.check(
            &format!("notation.validate[{}]", cc.str_or("name")),
            got == want,
            &format!("{:?} != {:?}", got, want),
        );
    }
}

/// `DocSpecsDocument::replace_section_body` over `docspecs_replace_cases.json`:
/// the error flag must match, and a successful replacement must reproduce the
/// expected text byte for byte.
fn test_docspecs_replace(c: &mut Checker) {
    let table = read_json("docspecs_replace_cases.json");
    for cc in table.get("cases").and_then(|v| v.as_array()).unwrap() {
        let name = cc.str_or("name");
        let expect = cc.get("expect").unwrap();
        let got = DocSpecsDocument::replace_section_body(
            &cc.str_or("markdown"),
            &cc.str_or("sectionId"),
            &cc.str_or("body"),
        );
        let ok = match (&got, expect.bool_or("error")) {
            (Err(_), true) => true,
            (Ok(text), false) => *text == expect.str_or("text"),
            _ => false,
        };
        c.check(
            &format!("docspecsReplace[{}]", name),
            ok,
            &format!("{:?}", got),
        );
    }
}

/// `docspecs_path_cases.json`: each document's rendition heading map
/// (`to_markdown_with_map`) and its schema findings bound to document paths
/// (`validate_spec_document`) — `{rule, line, sectionId, path}`, in order.
fn test_docspecs_paths(c: &mut Checker, model: &SpecModel) {
    let table = read_json("docspecs_path_cases.json");
    let schema = DocSpecsSchema::from_yaml_text(&table.str_or("schema"))
        .expect("docspecs_path_cases schema");
    let cases = cases(&table, "cases");
    c.check("docspecsPaths.cases", !cases.is_empty(), "no cases");
    let opt = |s: &str| if s.is_empty() { Json::Null } else { jstr(s) };
    for cc in cases {
        let name = cc.str_or("name");
        let root_type = cc.str_or("rootType");
        let doc = doc_from_state(&DocumentJson::from_json(
            cc.get("state").unwrap_or(&Json::Null),
        ));
        match doc.to_markdown_with_map(model, Some(&root_type)) {
            Ok(rendition) => {
                let got = Json::Object(
                    rendition
                        .heading_paths
                        .iter()
                        .map(|(line, path)| (line.to_string(), jstr(path)))
                        .collect(),
                );
                let want = cc.get("headingPaths").unwrap_or(&Json::Null);
                c.check(
                    &format!("docspecsPaths[{}].headingPaths", name),
                    json_eq(&got, want),
                    &format!("{:?} != {:?}", got, want),
                );
            }
            Err(e) => c.check(&format!("docspecsPaths[{}].render", name), false, &e),
        }
        match validate_spec_document(model, &doc, &schema, Some(&root_type)) {
            Ok(violations) => {
                let got = Json::Array(
                    violations
                        .iter()
                        .map(|v| {
                            obj(vec![
                                ("rule", jstr(&v.rule)),
                                ("line", Json::Int(v.line as i64)),
                                ("sectionId", opt(&v.section_id)),
                                ("path", opt(&v.path)),
                            ])
                        })
                        .collect(),
                );
                let want = cc.get("violations").unwrap_or(&Json::Null);
                c.check(
                    &format!("docspecsPaths[{}].violations", name),
                    json_eq(&got, want),
                    &format!("{:?} != {:?}", got, want),
                );
            }
            Err(e) => c.check(&format!("docspecsPaths[{}].validate", name), false, &e),
        }
    }
}

fn test_operations(c: &mut Checker) {
    let mut doc = SpecDocument::new();
    let cases = read_json("operations_cases.json");
    for (n, op) in cases.as_array().unwrap().iter().enumerate() {
        let op_name = op.str_or("op");
        let tag = format!("op[{}].{}", n, op_name);
        match op_name.as_str() {
            "isEmpty" => {
                let exp = op.get("expect").and_then(|v| v.as_bool()).unwrap_or(false);
                c.check(&tag, doc.is_empty() == exp, "");
            }
            "setContent" => {
                doc.set_content(&op.str_or("path"), &op.str_or("value"));
            }
            "content" => {
                let path = op.str_or("path");
                let val = doc.content(&path).cloned();
                match op.get("expect") {
                    Some(Json::Null) | None => c.check(&tag, val.is_none(), "expected unset"),
                    Some(e) => {
                        let exp = e.as_str().unwrap_or("").to_string();
                        c.check(
                            &tag,
                            val.as_deref() == Some(exp.as_str()),
                            &val.unwrap_or_default(),
                        );
                    }
                }
            }
            "setFormField" => {
                doc.set_form_field(&op.str_or("path"), &op.str_or("field"), &op.str_or("value"));
            }
            "formField" => {
                let path = op.str_or("path");
                let field = op.str_or("field");
                let val = doc.form_field(&path, &field).cloned();
                match op.get("expect") {
                    Some(Json::Null) | None => c.check(&tag, val.is_none(), "expected unset"),
                    Some(e) => {
                        let exp = e.as_str().unwrap_or("").to_string();
                        c.check(
                            &tag,
                            val.as_deref() == Some(exp.as_str()),
                            &val.unwrap_or_default(),
                        );
                    }
                }
            }
            "addListItem" => {
                let exp = op.str_or("expect");
                let got = doc.add_list_item(&op.str_or("listPath"));
                c.check(&tag, got == exp, &format!("{} != {}", got, exp));
            }
            "listItems" => {
                let exp: Vec<String> = op
                    .get("expect")
                    .and_then(|v| v.as_array())
                    .map(|a| {
                        a.iter()
                            .filter_map(|x| x.as_str().map(|s| s.to_string()))
                            .collect()
                    })
                    .unwrap_or_default();
                let got = doc.list_items(&op.str_or("listPath"));
                c.check(&tag, got == exp, &got.join(","));
            }
            "listItemCount" => {
                let exp = op.get("expect").and_then(|v| v.as_i64()).unwrap_or(0) as usize;
                let got = doc.list_item_count(&op.str_or("listPath"));
                c.check(&tag, got == exp, &got.to_string());
            }
            "hasValuesUnder" => {
                let exp = op.get("expect").and_then(|v| v.as_bool()).unwrap_or(false);
                c.check(&tag, doc.has_values_under(&op.str_or("prefix")) == exp, "");
            }
            "removeListItem" => {
                let exp = op.get("expect").and_then(|v| v.as_bool()).unwrap_or(false);
                c.check(
                    &tag,
                    doc.remove_list_item(&op.str_or("itemPath")) == exp,
                    "",
                );
            }
            "setHeadline" => {
                doc.set_headline(&op.str_or("path"), &op.str_or("value"));
            }
            "headline" => {
                let path = op.str_or("path");
                let val = doc.headline(&path).cloned();
                match op.get("expect") {
                    Some(Json::Null) | None => c.check(&tag, val.is_none(), "expected unset"),
                    Some(e) => {
                        let exp = e.as_str().unwrap_or("").to_string();
                        c.check(
                            &tag,
                            val.as_deref() == Some(exp.as_str()),
                            &val.unwrap_or_default(),
                        );
                    }
                }
            }
            other => c.check(&format!("{}.unknown", tag), false, other),
        }
    }
}

/// Deprecated form fields (`Field.deprecated`): one ordered script on one
/// document, replayed against the model the table names — the editor refuses
/// a non-empty value for a deprecated field and writes nothing, clearing stays
/// allowed, `deprecated_field_findings` lists the filled ones in path order,
/// then field order, and `validate_document` never reports them.
fn test_deprecated_fields(c: &mut Checker) {
    let table = read_json("deprecated_field_cases.json");
    let model = SpecModel::from_json(&read_json(&table.str_or("model")));
    let mut doc = SpecDocument::new();
    let steps = table.get("steps").and_then(|v| v.as_array()).unwrap_or(&[]);
    for (n, s) in steps.iter().enumerate() {
        let op = s.str_or("op");
        let path = s.str_or("path");
        let field = s.str_or("field");
        let expect = s.get("expect");
        let tag = format!("deprecatedFields[{}].{} {}#{}", n, op, path, field);
        match op.as_str() {
            "formFieldDeprecated" => {
                let ed = SpecEditor::for_model(&mut doc, &model);
                match ed.form_fields(&path) {
                    Ok(specs) => {
                        let got = specs
                            .iter()
                            .find(|f| f.name == field)
                            .and_then(|f| f.deprecated.clone());
                        let want = expect.and_then(|v| v.as_str()).map(|s| s.to_string());
                        c.check(&tag, got == want, &format!("{:?} != {:?}", got, want));
                    }
                    Err(e) => c.check(&tag, false, &e),
                }
            }
            "setFormValueThrows" => {
                let mut ed = SpecEditor::for_model(&mut doc, &model);
                match ed.set_form_value(&path, &field, som_value_of(s.get("value"))) {
                    Ok(()) => c.check(&tag, false, "did not error"),
                    Err(e) => {
                        let wanted = str_list(s.get("messageContains"));
                        let missing: Vec<&String> =
                            wanted.iter().filter(|t| !e.contains(t.as_str())).collect();
                        c.check(&tag, missing.is_empty(), &e);
                    }
                }
            }
            "setFormValue" => {
                let mut ed = SpecEditor::for_model(&mut doc, &model);
                if let Err(e) = ed.set_form_value(&path, &field, som_value_of(s.get("value"))) {
                    c.check(&tag, false, &e);
                }
            }
            "setRawFormField" => doc.set_form_field(&path, &field, &s.str_or("value")),
            "rawFormField" => {
                let got = doc.form_field(&path, &field);
                c.check(&tag, raw_matches(got, expect), &format!("{:?}", got));
            }
            "deprecatedFieldFindings" => {
                let got: Vec<(String, String, String, String)> =
                    deprecated_field_findings(&model, &doc)
                        .into_iter()
                        .map(|f| (f.path, f.field, f.value, f.reason))
                        .collect();
                let want: Vec<(String, String, String, String)> = expect
                    .and_then(|v| v.as_array())
                    .unwrap_or(&[])
                    .iter()
                    .map(|e| {
                        (
                            e.str_or("path"),
                            e.str_or("field"),
                            e.str_or("value"),
                            e.str_or("reason"),
                        )
                    })
                    .collect();
                c.check(&tag, got == want, &format!("{:?} != {:?}", got, want));
            }
            "validateDocument" => {
                let got: Vec<String> = validate_document(&model, &doc)
                    .iter()
                    .map(|v| v.to_string())
                    .collect();
                let want = str_list(expect);
                c.check(&tag, got == want, &format!("{:?} != {:?}", got, want));
            }
            other => c.check(&format!("{}.unknown", tag), false, other),
        }
    }
}

/// Form preambles holding prose (SOM §11.4 rule 7): one ordered script on one
/// document, replayed against the model the table names — `setFormField` and
/// `setContent` write the document directly, `preamble_prose_findings` lists
/// the forms whose preamble holds text once its annotations are left out, in
/// path order, and `validate_document` never reports them.
fn test_preamble_prose(c: &mut Checker) {
    let table = read_json("preamble_prose_cases.json");
    let model = SpecModel::from_json(&read_json(&table.str_or("model")));
    let mut doc = SpecDocument::new();
    let steps = table.get("steps").and_then(|v| v.as_array()).unwrap_or(&[]);
    for (n, s) in steps.iter().enumerate() {
        let op = s.str_or("op");
        let path = s.str_or("path");
        let expect = s.get("expect");
        let tag = format!("preambleProse[{}].{} {}", n, op, path);
        match op.as_str() {
            "setFormField" => doc.set_form_field(&path, &s.str_or("field"), &s.str_or("value")),
            "setContent" => doc.set_content(&path, &s.str_or("value")),
            "preambleProseFindings" => {
                let got: Vec<(String, String)> = preamble_prose_findings(&model, &doc)
                    .into_iter()
                    .map(|f| (f.path, f.text))
                    .collect();
                let want: Vec<(String, String)> = expect
                    .and_then(|v| v.as_array())
                    .unwrap_or(&[])
                    .iter()
                    .map(|e| (e.str_or("path"), e.str_or("text")))
                    .collect();
                c.check(&tag, got == want, &format!("{:?} != {:?}", got, want));
            }
            "validateDocument" => {
                let got: Vec<String> = validate_document(&model, &doc)
                    .iter()
                    .map(|v| v.to_string())
                    .collect();
                let want = str_list(expect);
                c.check(&tag, got == want, &format!("{:?} != {:?}", got, want));
            }
            other => c.check(&format!("{}.unknown", tag), false, other),
        }
    }
}

// --- generic typed editing conformance (YRD7) ------------------------------

/// Converts a corpus JSON value into the editor's boundary value.
///
/// The corpus deliberately distinguishes the integer `2` from the float `2.5`
/// and from the string `"12"`, and `true` from `"not-a-bool"`; the hand-rolled
/// [`Json`] parser keeps `Int` and `Float` apart, so that distinction survives
/// into [`SomValue`] instead of collapsing into one numeric type.
fn som_value_of(v: Option<&Json>) -> Option<SomValue> {
    match v {
        None | Some(Json::Null) => None,
        Some(Json::Int(n)) => Some(SomValue::Int(*n)),
        Some(Json::Float(f)) => Some(SomValue::Double(*f)),
        Some(Json::Bool(b)) => Some(SomValue::Bool(*b)),
        Some(Json::Str(s)) => Some(SomValue::Str(s.clone())),
        Some(other) => panic!("editor corpus value is not a scalar: {:?}", other),
    }
}

/// Compares a read-back typed value against the corpus expectation, variant and
/// all — an `Int` never satisfies a `Float` expectation and vice versa.
fn value_matches(got: &Option<SomValue>, expect: Option<&Json>) -> bool {
    *got == som_value_of(expect)
}

/// Compares a raw store string (`rawContent` / `rawFormField` / `headline` /
/// `itemSectionId`) against the corpus expectation, where JSON `null` means the
/// key is absent — the D4 "empty = no value" state.
fn raw_matches(got: Option<&String>, expect: Option<&Json>) -> bool {
    match expect {
        None | Some(Json::Null) => got.is_none(),
        Some(Json::Str(s)) => got.map(|g| g == s).unwrap_or(false),
        Some(other) => panic!("editor corpus raw expectation is not a string: {:?}", other),
    }
}

/// YRD7: the generic, meta-validated modification API ([`SpecEditor`]) — typed
/// value/form-field round-trips through the shared boundary helpers, enum domain
/// validation, and structural create/clear ops.
///
/// The script is **stateful and ordered**: every step mutates one shared
/// document and later steps depend on earlier ones, so it is replayed in corpus
/// order against a single document — exactly as the Dart and Python runners do.
fn test_editor(c: &mut Checker, model: &SpecModel) {
    let cases = read_json("editor_cases.json");
    let mut doc = SpecDocument::new();
    let mut ed = SpecEditor::for_model(&mut doc, model);
    for (n, s) in cases.as_array().unwrap().iter().enumerate() {
        let op = s.str_or("op");
        let path = s.str_or("path");
        let field = s.str_or("field");
        let expect = s.get("expect");
        let tag = format!("editor[{}].{}", n, op);
        match op.as_str() {
            "setValue" => {
                if let Err(e) = ed.set_value(&path, som_value_of(s.get("value"))) {
                    c.check(&format!("{} {}", tag, path), false, &e);
                }
            }
            "value" => {
                let got = ed.value(&path);
                match got {
                    Ok(got) => c.check(
                        &format!("{} {}", tag, path),
                        value_matches(&got, expect),
                        &format!("{:?}", got),
                    ),
                    Err(e) => c.check(&format!("{} {}", tag, path), false, &e),
                }
            }
            "setValueThrows" => c.check(
                &format!("{} {}", tag, path),
                ed.set_value(&path, som_value_of(s.get("value"))).is_err(),
                "did not error",
            ),
            "valueThrows" => c.check(
                &format!("{} {}", tag, path),
                ed.value(&path).is_err(),
                "did not error",
            ),
            // Raw store write, bypassing the typed boundary.
            "setContent" => ed.document.set_content(&path, &s.str_or("value")),
            // Raw form write (bypasses the typed boundary).
            "setRawFormField" => ed
                .document
                .set_form_field(&path, &field, &s.str_or("value")),
            // Stored text the declared type cannot read: the typed read refuses
            // it rather than answering None.
            "valueUnreadable" => c.check(
                &format!("{} {}", tag, path),
                ed.value(&path).is_err(),
                "did not error",
            ),
            "formValueUnreadable" => c.check(
                &format!("{} {}#{}", tag, path, field),
                ed.form_value(&path, &field).is_err(),
                "did not error",
            ),
            "rawContent" => {
                let got = ed.document.content(&path);
                c.check(
                    &format!("{} {}", tag, path),
                    raw_matches(got, expect),
                    &format!("{:?}", got),
                );
            }
            "setFormValue" => {
                if let Err(e) = ed.set_form_value(&path, &field, som_value_of(s.get("value"))) {
                    c.check(&format!("{} {}#{}", tag, path, field), false, &e);
                }
            }
            "formValue" => {
                let got = ed.form_value(&path, &field);
                match got {
                    Ok(got) => c.check(
                        &format!("{} {}#{}", tag, path, field),
                        value_matches(&got, expect),
                        &format!("{:?}", got),
                    ),
                    Err(e) => c.check(&format!("{} {}#{}", tag, path, field), false, &e),
                }
            }
            "setFormValueThrows" => c.check(
                &format!("{} {}#{}", tag, path, field),
                ed.set_form_value(&path, &field, som_value_of(s.get("value")))
                    .is_err(),
                "did not error",
            ),
            "formValueThrows" => c.check(
                &format!("{} {}#{}", tag, path, field),
                ed.form_value(&path, &field).is_err(),
                "did not error",
            ),
            "rawFormField" => {
                let got = ed.document.form_field(&path, &field);
                c.check(
                    &format!("{} {}#{}", tag, path, field),
                    raw_matches(got, expect),
                    &format!("{:?}", got),
                );
            }
            "formFieldNames" => match ed.form_fields(&path) {
                Ok(specs) => {
                    let got: Vec<String> = specs.iter().map(|f| f.name.clone()).collect();
                    let want = str_list(expect);
                    c.check(
                        &format!("{} {}", tag, path),
                        got == want,
                        &format!("{} != {}", got.join(","), want.join(",")),
                    );
                }
                Err(e) => c.check(&format!("{} {}", tag, path), false, &e),
            },
            "formFieldNamesThrows" => c.check(
                &format!("{} {}", tag, path),
                ed.form_fields(&path).is_err(),
                "did not error",
            ),
            "setHeadline" => {
                if let Err(e) = ed.set_headline(&path, s.get("value").and_then(|v| v.as_str())) {
                    c.check(&format!("{} {}", tag, path), false, &e);
                }
            }
            "headline" => match ed.headline(&path) {
                Ok(got) => c.check(
                    &format!("{} {}", tag, path),
                    raw_matches(got.as_ref(), expect),
                    &format!("{:?}", got),
                ),
                Err(e) => c.check(&format!("{} {}", tag, path), false, &e),
            },
            "headlineThrows" => c.check(
                &format!("{} {}", tag, path),
                ed.headline(&path).is_err(),
                "did not error",
            ),
            "itemSectionId" => {
                let item_path = s.str_or("itemPath");
                let got = ed.document.item_section_id(&item_path);
                c.check(
                    &format!("{} {}", tag, item_path),
                    raw_matches(got, expect),
                    &format!("{:?}", got),
                );
            }
            "addListItem" => {
                let list_path = s.str_or("listPath");
                let month = s.get("month").and_then(|v| v.as_i64()).unwrap_or(0);
                let day = s.get("day").and_then(|v| v.as_i64()).unwrap_or(0);
                match ed.add_list_item_on(&list_path, month, day) {
                    Ok(p) => {
                        let want_path = s.str_or("expectPath");
                        c.check(
                            &format!("{} {}", tag, list_path),
                            p == want_path,
                            &format!("{} != {}", p, want_path),
                        );
                        if s.get("expectId").is_some() {
                            let got = ed.document.item_section_id(&p);
                            c.check(
                                &format!("{} id {}", tag, list_path),
                                raw_matches(got, s.get("expectId")),
                                &format!("{:?}", got),
                            );
                        }
                    }
                    Err(e) => c.check(&format!("{} {}", tag, list_path), false, &e),
                }
            }
            "addListItemThrows" => {
                let list_path = s.str_or("listPath");
                let month = s.get("month").and_then(|v| v.as_i64()).unwrap_or(0);
                let day = s.get("day").and_then(|v| v.as_i64()).unwrap_or(0);
                c.check(
                    &format!("{} {}", tag, list_path),
                    ed.add_list_item_on(&list_path, month, day).is_err(),
                    "did not error",
                );
            }
            "removeListItem" => {
                let item_path = s.str_or("itemPath");
                let want = expect.and_then(|v| v.as_bool()).unwrap_or(false);
                c.check(
                    &format!("{} {}", tag, item_path),
                    ed.remove_list_item(&item_path) == want,
                    "",
                );
            }
            "clearSection" => {
                if let Err(e) = ed.clear_section(&path) {
                    c.check(&format!("{} {}", tag, path), false, &e);
                }
            }
            "clearSectionThrows" => c.check(
                &format!("{} {}", tag, path),
                ed.clear_section(&path).is_err(),
                "did not error",
            ),
            "hasValuesUnder" => {
                let prefix = s.str_or("prefix");
                let want = expect.and_then(|v| v.as_bool()).unwrap_or(false);
                c.check(
                    &format!("{} {}", tag, prefix),
                    ed.document.has_values_under(&prefix) == want,
                    "",
                );
            }
            other => c.check(&format!("{}.unknown", tag), false, other),
        }
    }
}

// --- section-id conformance (AA1 criteria 3–6) -----------------------------

fn str_list(v: Option<&Json>) -> Vec<String> {
    v.and_then(|j| j.as_array())
        .map(|a| {
            a.iter()
                .filter_map(|x| x.as_str().map(|s| s.to_string()))
                .collect()
        })
        .unwrap_or_default()
}

/// `schema_id_cases.json`: the DocSpecs schema id of a `@Document` title
/// (SOM §11.1).
fn test_schema_id(c: &mut Checker) {
    let cases = read_json("schema_id_cases.json");
    for tc in cases.as_array().unwrap_or(&[]) {
        let title = tc.get("title").and_then(|v| v.as_str()).unwrap_or("");
        let expect = tc.get("expect").and_then(|v| v.as_str()).unwrap_or("");
        let got = tom_som_rust_runtime::spec_document_markdown::spec_markdown_kebab_case(title);
        c.check(
            &format!("schemaId[{}]", title),
            got == expect,
            &format!("{} != {}", got, expect),
        );
    }
}

fn test_section_id(c: &mut Checker) {
    let cases = read_json("section_id_cases.json");

    // Criterion 4: the two-letter day code.
    for tc in cases
        .get("twoLetterDate")
        .and_then(|v| v.as_array())
        .unwrap_or(&[])
    {
        let month = tc.get("month").and_then(|v| v.as_i64()).unwrap_or(0);
        let day = tc.get("day").and_then(|v| v.as_i64()).unwrap_or(0);
        let expect = tc.str_or("expect");
        let got = encode_two_letter_date(month, day);
        c.check(
            &format!("sectionId.twoLetterDate[{}/{}]", month, day),
            got == expect,
            &format!("{} != {}", got, expect),
        );
    }

    // Criteria 3 & 6: generated id = prefix + day + (max-for-day + 1).
    for tc in cases
        .get("generate")
        .and_then(|v| v.as_array())
        .unwrap_or(&[])
    {
        let pattern = tc.str_or("pattern");
        let month = tc.get("month").and_then(|v| v.as_i64()).unwrap_or(0);
        let day = tc.get("day").and_then(|v| v.as_i64()).unwrap_or(0);
        let existing = str_list(tc.get("existing"));
        let expect = tc.str_or("expect");
        let got = generate_list_item_section_id(&pattern, month, day, &existing);
        c.check(
            &format!("sectionId.generate[{}]", pattern),
            got == expect,
            &format!("{} != {}", got, expect),
        );
    }

    // Criteria 5 & 6 at the document level.
    let mut doc = SpecDocument::new();
    for (i, s) in cases
        .get("documentOps")
        .and_then(|v| v.as_array())
        .unwrap_or(&[])
        .iter()
        .enumerate()
    {
        let op = s.str_or("op");
        let tag = format!("sectionId.op[{}].{}", i, op);
        match op.as_str() {
            "addGen" => {
                let list_path = s.str_or("listPath");
                let pattern = s.str_or("pattern");
                let month = s.get("month").and_then(|v| v.as_i64()).unwrap_or(0);
                let day = s.get("day").and_then(|v| v.as_i64()).unwrap_or(0);
                let expect_id = s.str_or("expectId");
                let expect_path = s.str_or("expectPath");
                let gen_id = generate_list_item_section_id(
                    &pattern,
                    month,
                    day,
                    &doc.list_item_section_ids(&list_path),
                );
                c.check(
                    &format!("{}.id", tag),
                    gen_id == expect_id,
                    &format!("{} != {}", gen_id, expect_id),
                );
                match doc.add_list_item_with_section_id(&list_path, &gen_id) {
                    Ok(p) => {
                        c.check(
                            &format!("{}.path", tag),
                            p == expect_path,
                            &format!("{} != {}", p, expect_path),
                        );
                    }
                    Err(e) => c.check(&format!("{}.add", tag), false, &e.to_string()),
                }
            }
            "sectionIds" => {
                let exp = str_list(s.get("expect"));
                let got = doc.list_item_section_ids(&s.str_or("listPath"));
                c.check(
                    &tag,
                    got == exp,
                    &format!("{} != {}", got.join(","), exp.join(",")),
                );
            }
            "removeListItem" => {
                let exp = s.get("expect").and_then(|v| v.as_bool()).unwrap_or(false);
                c.check(&tag, doc.remove_list_item(&s.str_or("itemPath")) == exp, "");
            }
            "override" => match doc.set_item_section_id(&s.str_or("itemPath"), &s.str_or("id")) {
                Ok(()) => {}
                Err(e) => c.check(&tag, false, &format!("unexpected error: {}", e)),
            },
            "overrideThrows" => {
                let collided = matches!(
                    doc.set_item_section_id(&s.str_or("itemPath"), &s.str_or("id")),
                    Err(ref e) if is_collision(e)
                );
                c.check(&tag, collided, "expected collision");
            }
            "addExplicitThrows" => {
                let collided = matches!(
                    doc.add_list_item_with_section_id(&s.str_or("listPath"), &s.str_or("id")),
                    Err(ref e) if is_collision(e)
                );
                c.check(&tag, collided, "expected collision");
            }
            other => c.check(&format!("{}.unknown", tag), false, other),
        }
    }

    // AA1 criterion 5 through the SomList facade: add / add_content with an
    // explicit section id (add_with_id / add_content_with_id), generated ids
    // for a date (add_on / add_content_on), and a pattern-less list ignoring
    // the id.
    let list_doc = doc_ref(SpecDocument::new());
    let steps = cases
        .get("listAdd")
        .and_then(|v| v.get("steps"))
        .and_then(|v| v.as_array())
        .unwrap_or(&[]);
    c.check(
        "sectionId.listAdd.steps",
        !steps.is_empty(),
        "no listAdd steps",
    );
    for (i, s) in steps.iter().enumerate() {
        let op = s.str_or("op");
        let list_path = s.str_or("listPath");
        let pattern = s
            .get("pattern")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .to_string();
        let list: SomList<String> = SomList::new(
            list_doc.clone(),
            list_path.clone(),
            Box::new(|_d, p| p),
            pattern,
        );
        let section_id = s.get("sectionId").and_then(|v| v.as_str());
        let date = s
            .get("month")
            .and_then(|v| v.as_i64())
            .map(|m| (m, s.get("day").and_then(|v| v.as_i64()).unwrap_or(0)));
        let content = s.str_or("content");
        let added = match (op.as_str(), section_id, date) {
            ("add", Some(id), _) => list.add_with_id(id),
            ("add", None, Some((m, d))) => Ok(list.add_on(m, d)),
            ("add", None, None) => Ok(list.add()),
            (_, Some(id), _) => list.add_content_with_id(&content, id),
            (_, None, Some((m, d))) => Ok(list.add_content_on(&content, m, d)),
            (_, None, None) => Ok(list.add_content(&content)),
        };
        let mut got: Vec<(String, Json)> = match added {
            Ok(p) => {
                let leaf = list_doc
                    .borrow()
                    .content(&format!("{}/content", p))
                    .cloned();
                vec![
                    ("path".to_string(), jstr(&p)),
                    ("content".to_string(), jopt(&leaf)),
                ]
            }
            Err(ref e) if is_collision(e) => vec![("error".to_string(), jstr("collision"))],
            Err(e) => vec![("error".to_string(), jstr(&e.to_string()))],
        };
        let ids = list_doc.borrow().list_item_section_ids(&list_path);
        let items = list_doc.borrow().list_items(&list_path);
        got.push((
            "sectionIds".to_string(),
            Json::Array(ids.iter().map(|x| jstr(x)).collect()),
        ));
        got.push((
            "items".to_string(),
            Json::Array(items.iter().map(|x| jstr(x)).collect()),
        ));
        let got = Json::Object(got);
        let want = s.get("expect").cloned().unwrap_or(Json::Null);
        c.check(
            &format!("sectionId.listAdd[{}].{}", i, op),
            json_eq(&got, &want),
            &format!("{:?} != {:?}", got, want),
        );
    }
}

// --- serialization-order conformance (AA1 criterion 7) ---------------------

fn test_serialization_order(c: &mut Checker) {
    let cases = read_json("serialization_order_cases.json");
    let model = SpecModel::from_json(cases.get("model").expect("serialization order model"));
    let order = SpecSerializationOrder::new(&model);

    let content_paths = str_list(cases.get("contentPaths"));
    let expected_order = str_list(cases.get("expectedOrder"));
    let got_paths = order.order_paths(&content_paths);
    c.check(
        "serialOrder.orderPaths",
        got_paths == expected_order,
        &format!("{} != {}", got_paths.join(","), expected_order.join(",")),
    );

    let form_fields = str_list(cases.get("formFields"));
    let expected_form_order = str_list(cases.get("expectedFormOrder"));
    let got_fields = order.order_form_fields(&cases.str_or("formPath"), &form_fields);
    c.check(
        "serialOrder.orderFormFields",
        got_fields == expected_form_order,
        &format!(
            "{} != {}",
            got_fields.join(","),
            expected_form_order.join(",")
        ),
    );
}

// --- search tier: text pattern / query / projection / creation (SOM §9) ----

/// The portable pattern subset: every committed match list, and every committed
/// compile rejection.
///
/// Spans are **UTF-16 code-unit offsets** (the corpus deliberately carries
/// non-ASCII text), so this port measures in `str::encode_utf16` units rather
/// than Rust byte or `char` indices.
fn test_text_pattern(c: &mut Checker) {
    let cases_json = read_json("pattern_cases.json");
    let cases = cases_json.as_array().expect("pattern_cases.json is a list");

    let mut rejections = 0usize;
    let mut matches = 0usize;
    for (n, tc) in cases.iter().enumerate() {
        let source = tc.str_or("pattern");
        let regex = tc.get("regex").and_then(|v| v.as_bool()).unwrap_or(false);
        let ci = tc
            .get("caseInsensitive")
            .and_then(|v| v.as_bool())
            .unwrap_or(false);
        let tag = format!("pattern[{}] {:?}", n, source);

        if tc.get("error").and_then(|v| v.as_bool()) == Some(true) {
            rejections += 1;
            // The Dart reference compiles rejections with the default (case
            // sensitive) flag; the flag cannot affect a parse decision.
            match SomTextPattern::compile(&source, false) {
                Ok(_) => c.check(&tag, false, "must be rejected but compiled"),
                Err(_) => c.check(&tag, true, ""),
            }
            continue;
        }
        matches += 1;

        let pattern = if regex {
            match SomTextPattern::compile(&source, ci) {
                Ok(p) => p,
                Err(e) => {
                    c.check(&tag, false, &format!("unexpected rejection: {}", e));
                    continue;
                }
            }
        } else {
            SomTextPattern::literal(&source, ci)
        };

        let text = tc.str_or("text");
        let got: Vec<(usize, usize)> = pattern
            .all_matches(&text)
            .iter()
            .map(|s| (s.start, s.end))
            .collect();
        let want = spans_of(tc.get("spans"));
        c.check(
            &tag,
            got == want,
            &format!("over {:?}: {:?} != {:?}", text, got, want),
        );
    }

    // A table of matches alone would let a port accept everything; a table of
    // rejections alone would let one reject everything.
    c.check("pattern.table.hasRejections", rejections > 0, "");
    c.check("pattern.table.hasMatches", matches > 0, "");
}

/// The query surface: every committed query reproduces its match list **in
/// order**, and `count` independently agrees with that list's length.
///
/// The second assertion is deliberately separate: a port that implements
/// `to_list` by draining but `count` by returning the candidate count passes the
/// first and fails this one.
fn test_query(c: &mut Checker, model: &SpecModel) {
    let state = DocumentJson::from_json(&read_json("state.json"));
    let doc = doc_from_state(&state);
    let engine = SpecQueryEngine::for_model(&doc, model);
    let cases_json = read_json("query_cases.json");
    let cases = cases_json.as_array().expect("query_cases.json is a list");

    for tc in cases {
        let name = tc.str_or("name");
        let query = query_from_json(tc.get("query").expect("case has a query"));
        let want = tc
            .get("matches")
            .and_then(|v| v.as_array())
            .expect("case has a match list");

        let mut cursor = match engine.query(query.clone()) {
            Ok(cur) => cur,
            Err(e) => {
                c.check(&format!("query[{}]", name), false, &e.to_string());
                continue;
            }
        };
        let got = cursor.to_list(&engine);
        c.check(
            &format!("query[{}].len", name),
            got.len() == want.len(),
            &format!("{} != {}", got.len(), want.len()),
        );
        for (i, expected) in want.iter().enumerate() {
            let Some(m) = got.get(i) else { break };
            check_query_match(c, &format!("query[{}][{}]", name, i), m, expected);
        }

        // `count` re-validates the *remaining* candidates without consuming, so
        // it is taken from a fresh cursor over the same query.
        let counted = match engine.query(query) {
            Ok(cur) => cur.count(&engine),
            Err(e) => {
                c.check(&format!("query[{}].count", name), false, &e.to_string());
                continue;
            }
        };
        c.check(
            &format!("query[{}].count", name),
            counted == want.len(),
            &format!("{} != {}", counted, want.len()),
        );
    }
}

/// Compares one materialised match against its corpus entry, field by field.
fn check_query_match(c: &mut Checker, tag: &str, got: &SpecQueryMatch, want: &Json) {
    c.check(
        &format!("{}.path", tag),
        got.path == want.str_or("path"),
        &format!("{} != {}", got.path, want.str_or("path")),
    );
    c.check(
        &format!("{}.kind", tag),
        got.kind == want.str_or("kind"),
        &format!("{} != {}", got.kind, want.str_or("kind")),
    );
    c.check(
        &format!("{}.classId", tag),
        got.class_id == opt_str(want.get("classId")),
        &format!("{:?}", got.class_id),
    );
    c.check(
        &format!("{}.headline", tag),
        got.headline == opt_str(want.get("headline")),
        &format!("{:?}", got.headline),
    );
    c.check(
        &format!("{}.snippet", tag),
        got.snippet == opt_str(want.get("snippet")),
        &format!("{:?}", got.snippet),
    );
    let spans: Vec<(usize, usize)> = got.match_spans.iter().map(|s| (s.start, s.end)).collect();
    let want_spans = spans_of(want.get("spans"));
    c.check(
        &format!("{}.spans", tag),
        spans == want_spans,
        &format!("{:?} != {:?}", spans, want_spans),
    );
}

/// The full structural walk in document order — the projection every UI/agent
/// surface reads before it queries anything.
fn test_projection(c: &mut Checker, model: &SpecModel) {
    let state = DocumentJson::from_json(&read_json("state.json"));
    let doc = doc_from_state(&state);
    let engine = SpecQueryEngine::for_model(&doc, model);
    let cases_json = read_json("projection_cases.json");
    let want = cases_json
        .as_array()
        .expect("projection_cases.json is a list");
    let got = engine.project_nodes();

    c.check(
        "projection.len",
        got.len() == want.len(),
        &format!("{} != {}", got.len(), want.len()),
    );
    for (i, expected) in want.iter().enumerate() {
        let Some(p) = got.get(i) else { break };
        let tag = format!("projection[{}] {}", i, expected.str_or("path"));
        c.check(
            &format!("{}.path", tag),
            p.path == expected.str_or("path"),
            &p.path,
        );
        c.check(
            &format!("{}.kind", tag),
            p.kind == expected.str_or("kind"),
            &p.kind,
        );
        c.check(
            &format!("{}.classId", tag),
            p.class_id == opt_str(expected.get("classId")),
            &format!("{:?}", p.class_id),
        );
        c.check(
            &format!("{}.sectionId", tag),
            p.section_id == opt_str(expected.get("sectionId")),
            &format!("{:?}", p.section_id),
        );
        c.check(
            &format!("{}.mapsTo", tag),
            p.maps_to == opt_str(expected.get("mapsTo")),
            &format!("{:?}", p.maps_to),
        );
        c.check(
            &format!("{}.detailedIn", tag),
            p.detailed_in == opt_str(expected.get("detailedIn")),
            &format!("{:?}", p.detailed_in),
        );
        c.check(
            &format!("{}.headline", tag),
            p.headline == opt_str(expected.get("headline")),
            &format!("{:?}", p.headline),
        );
        let want_strings = str_list(expected.get("searchableStrings"));
        c.check(
            &format!("{}.searchableStrings", tag),
            p.searchable_strings == want_strings,
            &format!("{:?} != {:?}", p.searchable_strings, want_strings),
        );
        c.check(
            &format!("{}.hasValue", tag),
            Some(p.has_value) == expected.get("hasValue").and_then(|v| v.as_bool()),
            &p.has_value.to_string(),
        );
    }
}

/// The catalogue's authoring-step table as a runtime reads it back: every
/// step's fields, `steps_for` per area, and a catalogue written before the table
/// was transcribed, which must still load with no steps.
fn codespecs_step_cases(catalog_json: &Json) -> Json {
    fn str_array(items: &[String]) -> Json {
        Json::Array(items.iter().map(|s| Json::Str(s.clone())).collect())
    }
    fn steps_by_area(catalog: &CodeSpecsAreaCatalog) -> Json {
        Json::Object(
            catalog
                .areas
                .iter()
                .map(|a| {
                    let numbers = catalog
                        .steps_for(a)
                        .iter()
                        .map(|s| Json::Int(s.number))
                        .collect();
                    (a.code.clone(), Json::Array(numbers))
                })
                .collect(),
        )
    }
    let catalog = CodeSpecsAreaCatalog::from_json(catalog_json).expect("the catalogue loads");
    let legacy_json = Json::Object(
        catalog_json
            .as_object()
            .expect("the catalogue is an object")
            .iter()
            .filter(|(k, _)| k != "steps")
            .cloned()
            .collect(),
    );
    let legacy = CodeSpecsAreaCatalog::from_json(&legacy_json).expect("the catalogue loads");
    let steps = catalog
        .steps
        .iter()
        .map(|s| {
            Json::Object(vec![
                ("number".to_string(), Json::Int(s.number)),
                ("title".to_string(), Json::Str(s.title.clone())),
                ("slice".to_string(), Json::Int(s.slice)),
                ("placedBy".to_string(), Json::Str(s.placed_by.clone())),
                ("areaCodes".to_string(), str_array(&s.area_codes)),
            ])
        })
        .collect();
    Json::Object(vec![
        ("steps".to_string(), Json::Array(steps)),
        ("stepsByArea".to_string(), steps_by_area(&catalog)),
        (
            "legacy".to_string(),
            Json::Object(vec![
                ("steps".to_string(), Json::Int(legacy.steps.len() as i64)),
                ("areas".to_string(), Json::Int(legacy.areas.len() as i64)),
                ("stepsByArea".to_string(), steps_by_area(&legacy)),
            ]),
        ),
    ])
}

/// The Phase-4 CodeSpecs extract generator: the routing diagnostic, the emitted
/// extracts (including their YAML and Markdown goldens), the "copied, never
/// composed" guard, and the `ROUTE-TOTAL` error cases.
fn test_codespecs_extract(c: &mut Checker, model: &SpecModel) {
    let table = read_json("codespecs_extract_cases.json");
    let catalog = CodeSpecsAreaCatalog::from_json(
        table
            .get("catalog")
            .expect("codespecs_extract_cases has a catalog"),
    )
    .expect("the catalogue loads");
    let state = DocumentJson::from_json(&read_json("state.json"));
    let doc = doc_from_state(&state);
    let extractor = CodeSpecsExtractor::for_model(&doc, model, catalog.clone(), None)
        .expect("the corpus model resolves to one root");

    // 0. the catalogue's §4.4.6 authoring steps read back as committed — and a
    // catalogue written before the step table was transcribed still loads.
    let got_steps = codespecs_step_cases(
        table
            .get("catalog")
            .expect("codespecs_extract_cases has a catalog"),
    );
    let want_steps = table
        .get("stepCases")
        .expect("codespecs_extract_cases has stepCases");
    c.check(
        "codespecs.stepCases",
        &got_steps == want_steps,
        &format!("{:?} != {:?}", got_steps, want_steps),
    );

    // 1. the routing verdicts reproduce the committed diagnostic.
    let got = extractor.routings();
    let want = table
        .get("routings")
        .and_then(|v| v.as_array())
        .expect("codespecs_extract_cases.routings is a list");
    c.check(
        "codespecs.routings.len",
        got.len() == want.len(),
        &format!("{} != {}", got.len(), want.len()),
    );
    for (i, expected) in want.iter().enumerate() {
        let Some(r) = got.get(i) else { break };
        let tag = format!("codespecs.routing[{}] {}", i, expected.str_or("path"));
        c.check(
            &format!("{}.path", tag),
            r.path == expected.str_or("path"),
            &r.path,
        );
        c.check(
            &format!("{}.className", tag),
            r.class_name == expected.str_or("className"),
            &r.class_name,
        );
        c.check(
            &format!("{}.verdict", tag),
            r.verdict.name() == expected.str_or("verdict"),
            r.verdict.name(),
        );
        let want_values = str_list(expected.get("values"));
        c.check(
            &format!("{}.values", tag),
            r.values == want_values,
            &format!("{:?} != {:?}", r.values, want_values),
        );
        let want_note = opt_str(expected.get("note"));
        c.check(
            &format!("{}.note", tag),
            r.note == want_note,
            &format!("{:?} != {:?}", r.note, want_note),
        );
        c.check(
            &format!("{}.declaredAt", tag),
            r.declared_at == expected.str_or("declaredAt"),
            &r.declared_at,
        );
    }

    // 2. the extracts reproduce the committed goldens byte for byte.
    let extracts = match extractor.extract_all() {
        Ok(x) => x,
        Err(e) => {
            c.check("codespecs.extractAll", false, &e.to_string());
            return;
        }
    };
    let want_extracts = table
        .get("extracts")
        .and_then(|v| v.as_array())
        .expect("codespecs_extract_cases.extracts is a list");
    c.check(
        "codespecs.extracts.len",
        extracts.len() == want_extracts.len(),
        &format!("{} != {}", extracts.len(), want_extracts.len()),
    );
    for (i, expected) in want_extracts.iter().enumerate() {
        let Some(x) = extracts.get(i) else { break };
        let tag = format!("codespecs.extract[{}]", expected.str_or("area"));
        c.check(
            &format!("{}.area", tag),
            x.area.code == expected.str_or("area"),
            &x.area.code,
        );
        c.check(
            &format!("{}.canonicalId", tag),
            x.area.canonical_id == expected.str_or("canonicalId"),
            &x.area.canonical_id,
        );
        c.check(
            &format!("{}.part", tag),
            x.area.kind_value() == expected.str_or("part"),
            &x.area.kind_value(),
        );
        c.check(
            &format!("{}.documentRoot", tag),
            x.document_root == expected.str_or("documentRoot"),
            &x.document_root,
        );
        c.check(
            &format!("{}.fileStem", tag),
            x.file_stem() == expected.str_or("fileStem"),
            &x.file_stem(),
        );
        let want_projects = str_list(expected.get("projects"));
        c.check(
            &format!("{}.projects", tag),
            x.projects == want_projects,
            &format!("{:?} != {:?}", x.projects, want_projects),
        );
        let want_citable = str_list(expected.get("citableParts"));
        c.check(
            &format!("{}.citableParts", tag),
            x.citable_parts == want_citable,
            &format!("{:?} != {:?}", x.citable_parts, want_citable),
        );

        let want_entries = expected
            .get("entries")
            .and_then(|v| v.as_array())
            .unwrap_or(&[]);
        c.check(
            &format!("{}.entries.len", tag),
            x.entries.len() == want_entries.len(),
            &format!("{} != {}", x.entries.len(), want_entries.len()),
        );
        for (n, we) in want_entries.iter().enumerate() {
            let Some(e) = x.entries.get(n) else { break };
            let etag = format!("{}.entry[{}]", tag, n);
            c.check(
                &format!("{}.sectionId", etag),
                e.section_id == we.str_or("sectionId"),
                &e.section_id,
            );
            let want_headline = opt_str(we.get("headline"));
            c.check(
                &format!("{}.headline", etag),
                e.headline == want_headline,
                &format!("{:?} != {:?}", e.headline, want_headline),
            );
            let want_instance_id = opt_str(we.get("instanceId"));
            c.check(
                &format!("{}.instanceId", etag),
                e.instance_id == want_instance_id,
                &format!("{:?} != {:?}", e.instance_id, want_instance_id),
            );
            c.check(
                &format!("{}.path", etag),
                e.path == we.str_or("path"),
                &e.path,
            );
            c.check(
                &format!("{}.className", etag),
                e.class_name == we.str_or("className"),
                &e.class_name,
            );
            c.check(
                &format!("{}.fieldName", etag),
                e.field_name == we.str_or("fieldName"),
                &e.field_name,
            );
            let want_form_field = opt_str(we.get("formField"));
            c.check(
                &format!("{}.formField", etag),
                e.form_field == want_form_field,
                &format!("{:?} != {:?}", e.form_field, want_form_field),
            );
            c.check(
                &format!("{}.routedBy", etag),
                e.routed_by == we.str_or("routedBy"),
                &e.routed_by,
            );
            c.check(
                &format!("{}.routedAt", etag),
                e.routed_at == we.str_or("routedAt"),
                &e.routed_at,
            );
            let want_note = opt_str(we.get("routingNote"));
            c.check(
                &format!("{}.routingNote", etag),
                e.routing_note == want_note,
                &format!("{:?} != {:?}", e.routing_note, want_note),
            );
            let want_units = str_list(we.get("units"));
            c.check(
                &format!("{}.units", etag),
                e.units == want_units,
                &format!("{:?} != {:?}", e.units, want_units),
            );
            c.check(
                &format!("{}.value", etag),
                e.value == we.str_or("value"),
                &format!("{:?} != {:?}", e.value, we.str_or("value")),
            );
        }

        let want_yaml = expected.str_or("yaml");
        c.check(
            &format!("{}.yaml", tag),
            x.to_yaml() == want_yaml,
            &byte_diff("yaml", &x.to_yaml(), &want_yaml),
        );
        let want_markdown = expected.str_or("markdown");
        c.check(
            &format!("{}.markdown", tag),
            x.to_markdown() == want_markdown,
            &byte_diff("markdown", &x.to_markdown(), &want_markdown),
        );
    }

    // 3. every emitted value occurs verbatim in the source document.
    //
    // The guard `codespecs_derivation_contract.md` §2.8 C1 rests on, carried in
    // the corpus rather than left to each port's own conscience: the generator
    // may copy and index, it may not compose. Membership, not substring — that
    // is what makes "verbatim" mean verbatim rather than "derived from".
    let mut stored: HashSet<&str> = HashSet::new();
    for v in state.content.values() {
        stored.insert(v.as_str());
    }
    for section in state.forms.values() {
        for v in section.values() {
            stored.insert(v.as_str());
        }
    }
    c.check("codespecs.stored.nonEmpty", !stored.is_empty(), "");
    for x in &extracts {
        for e in &x.entries {
            c.check(
                &format!("codespecs.copied[{}] {}", x.area.code, e.path),
                stored.contains(e.value.as_str()),
                "was not copied from the document",
            );
        }
    }

    // 4. a @FollowUpKind subtree contributes to no extract.
    //
    // `Control` is populated, and populated distinctively, so its absence cannot
    // be an accident of an empty section. `alice` covers the second half: a
    // @NoArtifact section's own leaf contributes nothing either.
    let emitted: Vec<&str> = extracts
        .iter()
        .flat_map(|x| x.entries.iter().map(|e| e.value.as_str()))
        .collect();
    for absent in ["Controlled summary", "ctrl-owner", "alice"] {
        c.check(
            &format!("codespecs.excluded[{}]", absent),
            !emitted.contains(&absent),
            "reached an extract",
        );
    }

    // 4b. a malformed catalogue row fails naming the row, never loading as 0
    //     or "" — every runtime pins the same message fragment, so the row
    //     label is part of the contract.
    let catalog_error_cases = table
        .get("catalogErrorCases")
        .and_then(|v| v.as_array())
        .expect("codespecs_extract_cases.catalogErrorCases is a list");
    for ce in catalog_error_cases {
        let tag = format!("codespecs.catalogError[{}]", ce.str_or("name"));
        let want = ce
            .get("expect")
            .expect("catalog error case has an expectation")
            .str_or("messageContains");
        match CodeSpecsAreaCatalog::from_json(ce.get("catalog").expect("case has a catalog")) {
            Ok(_) => c.check(&format!("{}.raised", tag), false, "the catalogue loaded"),
            Err(e) => c.check(&format!("{}.message", tag), e.contains(&want), &e),
        }
    }

    // 5. the ROUTE-TOTAL error cases: `extract_all` fails, `routings` reports.
    let error_cases = table
        .get("errorCases")
        .and_then(|v| v.as_array())
        .expect("codespecs_extract_cases.errorCases is a list");
    for ec in error_cases {
        let name = ec.str_or("name");
        // The error case carries its own model and state rather than mutating the
        // shared fixture: `model.meta.json` is a VALID model by construction
        // (§10.2 `ROUTE-TOTAL` holds over it), and a port in a language without
        // cheap structural editing should not have to break it to run this case.
        let err_model = SpecModel::from_json(ec.get("model").expect("error case has a model"));
        let err_state = match ec.get("state") {
            Some(s) => DocumentJson::from_json(s),
            None => DocumentJson::default(),
        };
        let err_doc = doc_from_state(&err_state);
        let err_extractor =
            CodeSpecsExtractor::for_model(&err_doc, &err_model, catalog.clone(), None)
                .expect("an error case's model resolves to one root");
        let want = ec.get("expect").expect("error case has an expectation");

        match err_extractor.extract_all() {
            Ok(_) => c.check(
                &format!("codespecs.error[{}].raised", name),
                false,
                "extract_all succeeded",
            ),
            Err(e) => {
                c.check(
                    &format!("codespecs.error[{}].path", name),
                    e.path == want.str_or("path"),
                    &e.path,
                );
                c.check(
                    &format!("codespecs.error[{}].className", name),
                    e.class_name == want.str_or("className"),
                    &e.class_name,
                );
                c.check(
                    &format!("codespecs.error[{}].message", name),
                    e.message.contains(&want.str_or("messageContains")),
                    &e.message,
                );
            }
        }

        let verdicts: Vec<&str> = err_extractor
            .routings()
            .iter()
            .filter(|r| r.path == want.str_or("path"))
            .map(|r| r.verdict.name())
            .collect();
        let want_verdicts = vec![want.str_or("routingVerdict")];
        c.check(
            &format!("codespecs.error[{}].routingVerdict", name),
            verdicts == want_verdicts,
            &format!("{:?} != {:?}", verdicts, want_verdicts),
        );
    }

    // 6. root scoping (`codespecs_prompt.md` §5): the walk starts at ONE root.
    // The models here carry two, because over a single-root model "walks the
    // named root" and "walks every root" give the same answer.
    let root_cases = table
        .get("rootCases")
        .and_then(|v| v.as_array())
        .expect("codespecs_extract_cases.rootCases is a list");
    for rc in root_cases {
        let name = rc.str_or("name");
        let root_model = SpecModel::from_json(rc.get("model").expect("root case has a model"));
        let root_state = match rc.get("state") {
            Some(s) => DocumentJson::from_json(s),
            None => DocumentJson::default(),
        };
        let root_doc = doc_from_state(&root_state);
        let want = rc.get("expect").expect("root case has an expectation");
        let built = CodeSpecsExtractor::for_model(
            &root_doc,
            &root_model,
            catalog.clone(),
            rc.get("rootType").and_then(|v| v.as_str()),
        );
        if want.bool_or("fails") {
            match built {
                Ok(_) => c.check(
                    &format!("codespecs.root[{}].thrown", name),
                    false,
                    "the extractor bound instead of failing",
                ),
                Err(e) => {
                    c.check(
                        &format!("codespecs.root[{}].path", name),
                        e.path == want.str_or("path"),
                        &e.path,
                    );
                    c.check(
                        &format!("codespecs.root[{}].className", name),
                        e.class_name == want.str_or("className"),
                        &e.class_name,
                    );
                    c.check(
                        &format!("codespecs.root[{}].message", name),
                        e.message.contains(&want.str_or("messageContains")),
                        &e.message,
                    );
                }
            }
            continue;
        }
        let x = built.expect("a passing root case binds");
        c.check(
            &format!("codespecs.root[{}].root", name),
            x.root.type_ == want.str_or("root"),
            &x.root.type_,
        );
        // `routings` and `extract_all` walk the same resolved root, so the
        // verdict sequence is scoped too — that is what makes the bare
        // `@Document` root of case 2 the corpus's `documentRoot` producer.
        let root_verdicts: Vec<String> = x
            .routings()
            .iter()
            .map(|r| r.verdict.name().to_string())
            .collect();
        let want_verdicts: Vec<String> = want
            .get("routingVerdicts")
            .and_then(|v| v.as_array())
            .map(|a| {
                a.iter()
                    .filter_map(|v| v.as_str().map(String::from))
                    .collect()
            })
            .unwrap_or_default();
        c.check(
            &format!("codespecs.root[{}].routingVerdicts", name),
            root_verdicts == want_verdicts,
            &format!("{:?} != {:?}", root_verdicts, want_verdicts),
        );
        let extracts = x.extract_all().expect("a passing root case extracts");
        c.check(
            &format!("codespecs.root[{}].documentRoot", name),
            extracts[0].document_root == want.str_or("documentRoot"),
            &extracts[0].document_root,
        );
        let paths: Vec<String> = extracts
            .iter()
            .flat_map(|g| g.entries.iter().map(|e| e.path.clone()))
            .collect();
        let want_paths: Vec<String> = want
            .get("paths")
            .and_then(|v| v.as_array())
            .map(|a| {
                a.iter()
                    .filter_map(|v| v.as_str().map(String::from))
                    .collect()
            })
            .unwrap_or_default();
        c.check(
            &format!("codespecs.root[{}].paths", name),
            paths == want_paths,
            &format!("{:?} != {:?}", paths, want_paths),
        );
    }
}

/// The lazy cursor replayed against a **mutating** document.
///
/// A cursor is a query plus a position, not a snapshot: it re-validates each
/// candidate against the live document as it steps, so an item removed after the
/// cursor was opened is skipped. Rust cannot hold a shared borrow of the
/// document across a mutation, so [`SpecQueryEngine`] is rebuilt per step (it is
/// a borrow pair, not state) and the cursor carries no engine reference.
/// Structural JSON equality with object keys compared as a set — the corpus is
/// written by the Dart reference, whose key order a summary need not copy.
fn json_eq(a: &Json, b: &Json) -> bool {
    match (a, b) {
        (Json::Object(x), Json::Object(y)) => {
            x.len() == y.len()
                && x.iter().all(|(k, v)| {
                    y.iter()
                        .find(|(k2, _)| k2 == k)
                        .is_some_and(|(_, v2)| json_eq(v, v2))
                })
        }
        (Json::Array(x), Json::Array(y)) => {
            x.len() == y.len() && x.iter().zip(y).all(|(p, q)| json_eq(p, q))
        }
        _ => a == b,
    }
}

fn jstr(s: &str) -> Json {
    Json::Str(s.to_string())
}

fn jopt(s: &Option<String>) -> Json {
    match s {
        Some(s) => jstr(s),
        None => Json::Null,
    }
}

fn jstrs<'a>(items: impl IntoIterator<Item = &'a String>) -> Json {
    Json::Array(items.into_iter().map(|s| jstr(s)).collect())
}

fn obj(pairs: Vec<(&str, Json)>) -> Json {
    Json::Object(pairs.into_iter().map(|(k, v)| (k.to_string(), v)).collect())
}

fn extract_summary(x: &CodeSpecsExtract) -> Json {
    obj(vec![
        ("area", jstr(&x.area.code)),
        ("canonicalId", jstr(&x.area.canonical_id)),
        ("part", jstr(&x.area.part)),
        ("documentRoot", jstr(&x.document_root)),
        ("projects", jstrs(&x.projects)),
        ("citableParts", jstrs(&x.citable_parts)),
        ("entryCount", Json::Int(x.entries.len() as i64)),
        ("sectionIds", jstrs(x.entries.iter().map(|e| &e.section_id))),
        ("values", jstrs(x.entries.iter().map(|e| &e.value))),
        ("classNames", jstrs(x.entries.iter().map(|e| &e.class_name))),
        (
            "headlines",
            Json::Array(x.entries.iter().map(|e| jopt(&e.headline)).collect()),
        ),
    ])
}

fn gate_summary(g: &CodeSpecsGateRecord) -> Json {
    let verdicts = g
        .verdicts()
        .iter()
        .map(|v| {
            let mut fields = vec![
                ("area", jstr(&v.area)),
                ("verdict", jstr(v.verdict.word())),
                ("resolution", jopt(&v.resolution)),
                ("note", jopt(&v.note)),
            ];
            // Only when present, so a gap-less entry's summary is unchanged.
            if !v.gaps.is_empty() {
                let gaps = v
                    .gaps
                    .iter()
                    .map(|g| {
                        obj(vec![
                            ("sectionId", jstr(&g.section_id)),
                            ("required", jstr(&g.required)),
                            ("carrier", jstr(&g.carrier)),
                        ])
                    })
                    .collect();
                fields.push(("gaps", Json::Array(gaps)));
            }
            obj(fields)
        })
        .collect();
    obj(vec![("verdicts", Json::Array(verdicts))])
}

fn scope_summary(set: &CodeSpecsExtractSet) -> Json {
    let excluded = set
        .excluded
        .iter()
        .map(|e| {
            obj(vec![
                ("area", jstr(&e.area)),
                ("verdict", jstr(e.verdict.word())),
                ("descoped", Json::Bool(e.descoped)),
                ("entryCount", Json::Int(e.entry_count as i64)),
                ("source", jstr(&e.source)),
            ])
        })
        .collect();
    obj(vec![
        ("inScope", jstrs(set.extracts.iter().map(|x| &x.area.code))),
        ("sources", jstrs(&set.sources)),
        ("hasGate", Json::Bool(set.gate.is_some())),
        ("excluded", Json::Array(excluded)),
    ])
}

fn gate_entry(v: &Json) -> CodeSpecsGateEntry {
    CodeSpecsGateEntry {
        area: v.str_or("area"),
        verdict: CodeSpecsGateVerdict::parse(&v.str_or("verdict")).expect("a known verdict"),
        resolution: v
            .get("resolution")
            .and_then(|r| r.as_str())
            .map(str::to_string),
        note: v.get("note").and_then(|r| r.as_str()).map(str::to_string),
        gaps: v
            .get("gaps")
            .and_then(|g| g.as_array())
            .map(|gaps| {
                gaps.iter()
                    .map(|g| CodeSpecsGateGap {
                        section_id: g.str_or("sectionId"),
                        required: g.str_or("required"),
                        carrier: g.str_or("carrier"),
                    })
                    .collect()
            })
            .unwrap_or_default(),
    }
}

fn cases<'a>(table: &'a Json, key: &str) -> &'a [Json] {
    table
        .get(key)
        .and_then(|v| v.as_array())
        .unwrap_or_else(|| panic!("codespecs_record_cases has {}", key))
}

/// Reading back what a Phase-4 run wrote: extract files (each read checked
/// against its summary and written back byte for byte), the gate record (read,
/// written, edited, refused) and the scoping of a file set by its record. Error
/// cases compare by substring of the Dart reference's message.
fn test_codespecs_records(c: &mut Checker) {
    let table = read_json("codespecs_record_cases.json");
    let extract_table = read_json("codespecs_extract_cases.json");
    let catalog = CodeSpecsAreaCatalog::from_json(
        extract_table
            .get("catalog")
            .expect("codespecs_extract_cases has a catalog"),
    )
    .expect("the catalogue loads");

    for case in cases(&table, "extractReads") {
        let source = case.str_or("source");
        let yaml = case.str_or("yaml");
        let at = format!("codespecsRecords.extractRead[{}]", source);
        match CodeSpecsExtract::from_yaml(&yaml, &source) {
            Ok(x) => {
                let got = extract_summary(&x);
                let want = case.get("expect").expect("an expect");
                c.check(
                    &at,
                    json_eq(&got, want),
                    &format!("{:?} != {:?}", got, want),
                );
                let back = x.to_yaml();
                c.check(
                    &format!("{}.roundTrip", at),
                    back == yaml,
                    &byte_diff(&at, &back, &yaml),
                );
            }
            Err(e) => c.check(&at, false, &e.message),
        }
    }

    let minimal = table
        .get("extractMinimal")
        .expect("codespecs_record_cases has extractMinimal");
    match CodeSpecsExtract::from_yaml(&minimal.str_or("yaml"), &minimal.str_or("source")) {
        Ok(x) => {
            let got = extract_summary(&x);
            let want = minimal.get("expect").expect("an expect");
            c.check(
                "codespecsRecords.extractMinimal",
                json_eq(&got, want),
                &format!("{:?} != {:?}", got, want),
            );
        }
        Err(e) => c.check("codespecsRecords.extractMinimal", false, &e.message),
    }

    for case in cases(&table, "extractErrors") {
        let at = format!("codespecsRecords.extractError[{}]", case.str_or("name"));
        let want = case.str_or("messageContains");
        match CodeSpecsExtract::from_yaml(&case.str_or("yaml"), &case.str_or("source")) {
            Ok(_) => c.check(
                &at,
                false,
                &format!("no error, want one containing {}", want),
            ),
            Err(e) => c.check(
                &at,
                e.message.contains(&want),
                &format!("{} does not contain {}", e.message, want),
            ),
        }
    }

    for case in cases(&table, "gateRecords") {
        let at = format!("codespecsRecords.gateRecord[{}]", case.str_or("name"));
        let yaml = case.str_or("yaml");
        match CodeSpecsGateRecord::from_yaml(&yaml, "") {
            Ok(g) => {
                let got = gate_summary(&g);
                let want = case.get("expect").expect("an expect");
                c.check(
                    &at,
                    json_eq(&got, want),
                    &format!("{:?} != {:?}", got, want),
                );
                let back = g.to_yaml();
                c.check(
                    &format!("{}.toYaml", at),
                    back == yaml,
                    &byte_diff(&at, &back, &yaml),
                );
                let checked = g.check_against(&catalog);
                c.check(
                    &format!("{}.checkAgainst", at),
                    checked.is_ok(),
                    &checked.err().map(|e| e.message).unwrap_or_default(),
                );
            }
            Err(e) => c.check(&at, false, &e.message),
        }
    }

    for case in cases(&table, "gateWrites") {
        let at = format!("codespecsRecords.gateWrite[{}]", case.str_or("name"));
        let verdicts = case
            .get("verdicts")
            .and_then(|v| v.as_array())
            .expect("a verdicts list")
            .iter()
            .map(gate_entry)
            .collect();
        let g = match CodeSpecsGateRecord::new(verdicts) {
            Ok(g) => g,
            Err(e) => {
                c.check(&at, false, &e.message);
                continue;
            }
        };
        let want = case.str_or("yaml");
        c.check(
            &at,
            g.to_yaml() == want,
            &byte_diff(&at, &g.to_yaml(), &want),
        );
        if let Some(then) = case.get("then").filter(|t| **t != Json::Null) {
            match g.with_verdict(gate_entry(then)) {
                Ok(g2) => {
                    let then_want = case.str_or("thenYaml");
                    c.check(
                        &format!("{}.then", at),
                        g2.to_yaml() == then_want,
                        &byte_diff(&at, &g2.to_yaml(), &then_want),
                    );
                }
                Err(e) => c.check(&format!("{}.then", at), false, &e.message),
            }
        }
    }

    for case in cases(&table, "gateErrors") {
        let at = format!("codespecsRecords.gateError[{}]", case.str_or("name"));
        let want = case.str_or("messageContains");
        let against = case
            .get("againstCatalog")
            .and_then(|v| v.as_bool())
            .unwrap_or(false);
        let result = CodeSpecsGateRecord::from_yaml(&case.str_or("yaml"), "").and_then(|g| {
            if against {
                g.check_against(&catalog)
            } else {
                Ok(())
            }
        });
        match result {
            Ok(()) => c.check(
                &at,
                false,
                &format!("no error, want one containing {}", want),
            ),
            Err(e) => c.check(
                &at,
                e.message.contains(&want),
                &format!("{} does not contain {}", e.message, want),
            ),
        }
    }

    for case in cases(&table, "scopeCases") {
        let at = format!("codespecsRecords.scope[{}]", case.str_or("name"));
        let files: Vec<(String, String)> = case
            .get("files")
            .and_then(|v| v.as_array())
            .expect("a files list")
            .iter()
            .map(|pair| {
                let pair = pair.as_array().expect("a [name, text] pair");
                (
                    pair[0].as_str().expect("a name").to_string(),
                    pair[1].as_str().expect("a text").to_string(),
                )
            })
            .collect();
        let want = case.get("expect").expect("an expect");
        let result = CodeSpecsExtractSet::from_files(files);
        match (want.get("error").and_then(|e| e.as_str()), result) {
            (Some(want_error), Err(e)) => c.check(
                &at,
                e.message.contains(want_error),
                &format!("{} does not contain {}", e.message, want_error),
            ),
            (Some(want_error), Ok(set)) => c.check(
                &at,
                false,
                &format!("got {:?}, want error {}", scope_summary(&set), want_error),
            ),
            (None, Ok(set)) => {
                let got = scope_summary(&set);
                c.check(
                    &at,
                    json_eq(&got, want),
                    &format!("{:?} != {:?}", got, want),
                );
            }
            (None, Err(e)) => c.check(&at, false, &e.message),
        }
    }
}

fn test_cursor_script(c: &mut Checker, model: &SpecModel) {
    let state = DocumentJson::from_json(&read_json("state.json"));
    let mut doc = doc_from_state(&state);
    let steps_json = read_json("cursor_cases.json");
    let steps = steps_json.as_array().expect("cursor_cases.json is a list");
    let mut cursor: Option<SpecQueryCursor> = None;

    for (n, s) in steps.iter().enumerate() {
        let op = s.str_or("op");
        let tag = format!("cursor[{}].{}", n, op);
        match op.as_str() {
            "open" => {
                let engine = SpecQueryEngine::for_model(&doc, model);
                let query = query_from_json(s.get("query").expect("open has a query"));
                match engine.query(query) {
                    Ok(cur) => cursor = Some(cur),
                    Err(e) => c.check(&tag, false, &e.to_string()),
                }
            }
            "count" => {
                let engine = SpecQueryEngine::for_model(&doc, model);
                let want = s.get("expect").and_then(|v| v.as_i64()).unwrap_or(-1) as usize;
                let got = cursor.as_ref().expect("cursor is open").count(&engine);
                c.check(&tag, got == want, &format!("{} != {}", got, want));
            }
            "take" => {
                let engine = SpecQueryEngine::for_model(&doc, model);
                let n_take = s.get("n").and_then(|v| v.as_i64()).unwrap_or(0) as usize;
                let got: Vec<String> = cursor
                    .as_mut()
                    .expect("cursor is open")
                    .take(&engine, n_take)
                    .into_iter()
                    .map(|m| m.path)
                    .collect();
                let want = str_list(s.get("expect"));
                c.check(&tag, got == want, &format!("{:?} != {:?}", got, want));
            }
            "next" => {
                let engine = SpecQueryEngine::for_model(&doc, model);
                let got = cursor
                    .as_mut()
                    .expect("cursor is open")
                    .next(&engine)
                    .map(|m| m.path);
                let want = opt_str(s.get("expect"));
                c.check(&tag, got == want, &format!("{:?} != {:?}", got, want));
            }
            "toList" => {
                let engine = SpecQueryEngine::for_model(&doc, model);
                let got: Vec<String> = cursor
                    .as_mut()
                    .expect("cursor is open")
                    .to_list(&engine)
                    .into_iter()
                    .map(|m| m.path)
                    .collect();
                let want = str_list(s.get("expect"));
                c.check(&tag, got == want, &format!("{:?} != {:?}", got, want));
            }
            "removeListItem" => {
                doc.remove_list_item(&s.str_or("itemPath"));
            }
            other => c.check(&format!("{}.unknown", tag), false, other),
        }
    }
}

/// The creation gate's decision table: every probe is stateless, so each runs
/// against a freshly loaded fixture document.
///
/// Rejections are asserted on the machine-readable triple (code / parentPath /
/// childSegment), never on the message prose.
fn test_node_creation_cases(c: &mut Checker, model: &SpecModel) {
    let state = DocumentJson::from_json(&read_json("state.json"));
    let cases_json = read_json("node_creation_cases.json");
    let cases = cases_json
        .as_array()
        .expect("node_creation_cases.json is a list");

    for tc in cases {
        let name = tc.str_or("name");
        let parent_path = tc.str_or("parentPath");
        let child_segment = tc.str_or("childSegment");
        let item_id = opt_str(tc.get("itemId"));
        let accepted = tc
            .get("accepted")
            .and_then(|v| v.as_bool())
            .unwrap_or(false);

        let doc = doc_from_state(&state);
        let err = check_add_node(
            model,
            &doc,
            &parent_path,
            &child_segment,
            item_id.as_deref(),
        );
        c.check(
            &format!("create[{}].accepted", name),
            err.is_none() == accepted,
            &format!("{:?}", err.as_ref().map(|e| e.to_string())),
        );
        if let Some(e) = err {
            let want_code = tc.str_or("code");
            c.check(
                &format!("create[{}].code", name),
                e.code.name() == want_code,
                &format!("{} != {}", e.code.name(), want_code),
            );
            c.check(
                &format!("create[{}].parentPath", name),
                e.parent_path == parent_path,
                &e.parent_path,
            );
            c.check(
                &format!("create[{}].childSegment", name),
                e.child_segment == child_segment,
                &e.child_segment,
            );
        }
    }
}

/// The creation script: **stateful and ordered**, replayed against a single
/// document, ending in a full document-state comparison.
///
/// The corpus dates every generated section id in the year 2026; only
/// `(month, day)` reach the two-letter-date encoder, so this port passes those
/// two directly (`today_month_day` has the same shape).
fn test_node_creation_script(c: &mut Checker, model: &SpecModel) {
    let state = DocumentJson::from_json(&read_json("state.json"));
    let mut doc = doc_from_state(&state);
    let steps_json = read_json("node_creation_script.json");
    let steps = steps_json
        .as_array()
        .expect("node_creation_script.json is a list");

    for (n, s) in steps.iter().enumerate() {
        let op = s.str_or("op");
        let tag = format!("createScript[{}].{}", n, op);
        match op.as_str() {
            "add" => {
                let parent_path = s.str_or("parentPath");
                let child_segment = s.str_or("childSegment");
                let item_id = opt_str(s.get("itemId"));
                let month = s.get("month").and_then(|v| v.as_i64()).unwrap_or(1);
                let day = s.get("day").and_then(|v| v.as_i64()).unwrap_or(1);
                let mut creator = SpecNodeCreator::for_model(&mut doc, model);
                let result = match &item_id {
                    Some(id) => creator.add_with_id(&parent_path, &child_segment, id),
                    None => creator.add_on(&parent_path, &child_segment, month, day),
                };
                match result {
                    Ok(path) => {
                        let want_path = s.str_or("expectPath");
                        c.check(
                            &format!("{}.path", tag),
                            path == want_path,
                            &format!("{} != {}", path, want_path),
                        );
                        c.check(
                            &format!("{}.id", tag),
                            raw_matches(doc.item_section_id(&path), s.get("expectId")),
                            &format!("{:?}", doc.item_section_id(&path)),
                        );
                    }
                    Err(e) => c.check(&tag, false, &format!("unexpected rejection: {}", e)),
                }
            }
            "addThrows" => {
                let parent_path = s.str_or("parentPath");
                let child_segment = s.str_or("childSegment");
                let item_id = opt_str(s.get("itemId"));
                let want_code = s.str_or("expectCode");
                let mut creator = SpecNodeCreator::for_model(&mut doc, model);
                // The reference dates every rejection probe 2026-03-04; the date
                // is unreachable because the gate rejects before it is used.
                let result = match &item_id {
                    Some(id) => creator.add_with_id(&parent_path, &child_segment, id),
                    None => creator.add_on(&parent_path, &child_segment, 3, 4),
                };
                match result {
                    Ok(path) => c.check(&tag, false, &format!("unexpectedly added {}", path)),
                    Err(e) => c.check(
                        &tag,
                        e.code.name() == want_code,
                        &format!("{} != {}", e.code.name(), want_code),
                    ),
                }
            }
            "finalState" => {
                let want = DocumentJson::from_json(s.get("expect").expect("finalState.expect"))
                    .to_canonical_json();
                let got = doc.to_json().to_canonical_json();
                c.check(&tag, got == want, &format!("got {} want {}", got, want));
            }
            other => c.check(&format!("{}.unknown", tag), false, other),
        }
    }
}

/// Rebuilds a [`SpecQuery`] from its corpus wire form.
///
/// Every port needs this same decode, so its shape *is* part of the contract: an
/// absent key means "dimension unset", never a default that happens to match.
/// Kept beside the replay tests rather than in `src/` because it belongs to the
/// corpus format, not to the runtime API.
fn query_from_json(j: &Json) -> SpecQuery {
    SpecQuery {
        text: opt_str(j.get("text")),
        regex: j.get("regex").and_then(|v| v.as_bool()).unwrap_or(false),
        case_insensitive: j
            .get("caseInsensitive")
            .and_then(|v| v.as_bool())
            .unwrap_or(false),
        kinds: j.get("kinds").and_then(|v| v.as_array()).map(|a| {
            a.iter()
                .filter_map(|k| k.as_str().map(String::from))
                .collect()
        }),
        class_name: opt_str(j.get("className")),
        section_id_exact: opt_str(j.get("sectionIdExact")),
        section_id_prefix: opt_str(j.get("sectionIdPrefix")),
        path_glob: opt_str(j.get("pathGlob")),
        maps_to: opt_str(j.get("mapsTo")),
        detailed_in: opt_str(j.get("detailedIn")),
        state: j.get("state").and_then(|v| v.as_str()).map(|s| {
            SpecStateFilter::from_name(s).unwrap_or_else(|| panic!("unknown state filter {:?}", s))
        }),
    }
}

/// Decodes a corpus `[[start, end], …]` span list.
fn spans_of(v: Option<&Json>) -> Vec<(usize, usize)> {
    v.and_then(|j| j.as_array())
        .map(|a| {
            a.iter()
                .map(|pair| {
                    let p = pair.as_array().expect("a span is a two-element list");
                    (
                        p[0].as_i64().unwrap_or(0) as usize,
                        p[1].as_i64().unwrap_or(0) as usize,
                    )
                })
                .collect()
        })
        .unwrap_or_default()
}

// --- small helpers ---------------------------------------------------------

fn opt_str(v: Option<&Json>) -> Option<String> {
    match v {
        Some(Json::Str(s)) => Some(s.clone()),
        _ => None,
    }
}

fn opt_eq(got: &str, want: &Option<String>) -> bool {
    match want {
        None => got.is_empty(),
        Some(w) => got == w,
    }
}

/// Every case of the Stage-A gate table (codespecs_gate_cases.json, A1–A5). The
/// catalogue is `catalog` plus the case's (or the table's) `gate` block, the
/// schema the case's (or the table's) `schema`. A case key that is **present
/// with null** overrides the default — no schema, or a catalogue without gate
/// tables — so presence is tested on the key, not on the value.
fn test_codespecs_gate(c: &mut Checker) {
    let table = read_json("codespecs_gate_cases.json");
    let meta = read_json("model.meta.json");
    for case in table
        .get("cases")
        .and_then(|v| v.as_array())
        .expect("codespecs_gate_cases has cases")
    {
        let at = format!("codespecsGate[{}]", case.str_or("name"));
        let want = case.get("expect").expect("a gate case has an expect");
        match run_gate_case(&table, case, &meta) {
            Ok(got) => c.check(
                &at,
                json_eq(&got, want),
                &format!("{:?} != {:?}", got, want),
            ),
            Err(e) => c.check(&at, false, &e),
        }
    }
}

/// The value of `key` when `case` carries the key at all (null included),
/// else the table's default.
fn case_or_default<'a>(table: &'a Json, case: &'a Json, key: &str) -> Option<&'a Json> {
    let present = case
        .as_object()
        .is_some_and(|o| o.iter().any(|(k, _)| k == key));
    if present {
        case.get(key)
    } else {
        table.get(key)
    }
}

fn run_gate_case(table: &Json, case: &Json, meta: &Json) -> Result<Json, String> {
    let mut catalog_pairs: Vec<(String, Json)> = table
        .get("catalog")
        .and_then(|v| v.as_object())
        .ok_or("codespecs_gate_cases has a catalog")?
        .to_vec();
    match case_or_default(table, case, "gate") {
        None | Some(Json::Null) => {}
        Some(gate) => {
            catalog_pairs.retain(|(k, _)| k != "gate");
            catalog_pairs.push(("gate".to_string(), gate.clone()));
        }
    }
    let catalog = CodeSpecsAreaCatalog::from_json(&Json::Object(catalog_pairs))?;
    let schema = match case_or_default(table, case, "schema") {
        None | Some(Json::Null) => None,
        Some(yaml) => Some(DocSpecsSchema::from_yaml_text(
            yaml.as_str().ok_or("a gate schema is a YAML string")?,
        )?),
    };
    let model = match case.get("model") {
        None | Some(Json::Null) => SpecModel::from_json(meta),
        Some(m) => SpecModel::from_json(m),
    };
    let state = DocumentJson::from_json(case.get("state").ok_or("a gate case has a state")?);
    let doc = doc_from_state(&state);
    let report = CodeSpecsGate::new(&model, &doc, &catalog, schema.as_ref(), None).run();
    Ok(gate_report_json(&report))
}

fn gate_report_json(report: &CodeSpecsGateReport) -> Json {
    let results = report
        .results
        .iter()
        .map(|r| {
            let findings = r
                .findings
                .iter()
                .map(|f| {
                    Json::Object(vec![
                        ("code".to_string(), jstr(&f.code)),
                        ("location".to_string(), jstr(&f.location)),
                        ("message".to_string(), jstr(&f.message)),
                    ])
                })
                .collect();
            Json::Object(vec![
                ("check".to_string(), jstr(r.check.label())),
                ("ran".to_string(), Json::Bool(r.ran)),
                ("notRunReason".to_string(), jopt(&r.not_run_reason)),
                ("findings".to_string(), Json::Array(findings)),
            ])
        })
        .collect();
    Json::Object(vec![
        ("passed".to_string(), Json::Bool(report.passed())),
        ("results".to_string(), Json::Array(results)),
    ])
}

// --- review annotations (SOM §11.9) -------------------------------------------

/// `annotation_cases.json`: each case loads one document from `state`, runs its
/// `ops` in order through [`SpecReviewAnnotations`] and compares every result
/// and the final state with `expect`. An op that fails answers
/// `{"error": true}` and changes nothing. Mirrors the Dart `_runAnnotationCase`.
fn test_annotations(c: &mut Checker, model: &SpecModel, tree: &SomMetaTree) {
    let table = read_json("annotation_cases.json");
    for cc in cases(&table, "cases") {
        check_annotation_case(c, model, tree, cc, "annotations");
    }
}

/// `team_annotation_cases.json` (SOM §11.9.8): the scripted `cases` run like
/// `annotation_cases.json` with the results in their team form; the
/// `validationCases` run like `validation_cases.json` over the corpus model.
fn test_team_annotations(c: &mut Checker, model: &SpecModel, tree: &SomMetaTree) {
    let table = read_json("team_annotation_cases.json");
    let scripted = cases(&table, "cases");
    c.check("teamAnnotations.cases", !scripted.is_empty(), "no cases");
    for cc in scripted {
        check_annotation_case_with(
            c,
            model,
            tree,
            cc,
            "teamAnnotations",
            SpecReviewJsonOptions::TEAM,
        );
    }
    let validation = cases(&table, "validationCases");
    c.check(
        "teamValidate.cases",
        !validation.is_empty(),
        "no validationCases",
    );
    for cc in validation {
        let name = cc.str_or("name");
        let doc = doc_from_state(&DocumentJson::from_json(cc.get("state").expect("state")));
        let got: Vec<(String, String)> = validate_document(model, &doc)
            .iter()
            .map(|e| (e.path.clone(), e.code.clone()))
            .collect();
        let want: Vec<(String, String)> = cc
            .get("errors")
            .and_then(|v| v.as_array())
            .unwrap_or(&[])
            .iter()
            .map(|e| (e.str_or("path"), e.str_or("code")))
            .collect();
        c.check(
            &format!("teamValidate[{}]", name),
            got == want,
            &format!("{:?} != {:?}", got, want),
        );
    }
}

/// The real model, for the review-merge cases written against it.
fn load_som_model() -> SpecModel {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../tom_som_dart_v0/meta/spec_model.meta.json");
    let text =
        std::fs::read_to_string(&path).unwrap_or_else(|e| panic!("read {}: {}", path.display(), e));
    SpecModel::from_json(&Json::parse(&text).expect("parse the SOM model"))
}

fn review_member(j: &Json) -> SpecReviewMember {
    SpecReviewMember {
        member_id: j.str_or("memberId"),
        display_name: j.str_or("displayName"),
        role: j.str_or("role"),
    }
}

/// One `review_merge_cases.json` case: the merged document (its state, or the
/// Markdown text) and the report; a refused merge answers `{error: true}`.
fn run_review_merge_case(models: &HashMap<&str, SpecModel>, cc: &Json) -> Json {
    let o = cc.get("options").expect("merge options");
    let options = SpecReviewMergeOptions {
        team: o
            .get("team")
            .and_then(|t| t.as_array())
            .unwrap_or(&[])
            .iter()
            .map(review_member)
            .collect(),
        date: o.str_or("date"),
        author: o.str_or("author"),
        question_prefix: o
            .get("questionPrefix")
            .and_then(|q| q.as_str())
            .map(str::to_string),
    };
    let copies = cc.get("copies").and_then(|c| c.as_array()).unwrap_or(&[]);
    if cc.str_or("format") == "markdown" {
        let copies: Vec<SpecReviewedCopy<String>> = copies
            .iter()
            .map(|x| SpecReviewedCopy {
                member: review_member(x),
                document: x.str_or("document"),
            })
            .collect();
        return match merge_reviews_markdown(&cc.str_or("base"), &copies, &options) {
            Ok(r) => obj(vec![
                ("merged", jstr(&r.merged)),
                ("report", r.report.to_json()),
            ]),
            Err(_) => obj(vec![("error", Json::Bool(true))]),
        };
    }
    let model = &models[cc.str_or("model").as_str()];
    let state = |j: &Json| doc_from_state(&DocumentJson::from_json(j));
    let copies: Vec<SpecReviewedCopy<SpecDocument>> = copies
        .iter()
        .map(|x| SpecReviewedCopy {
            member: review_member(x),
            document: state(x.get("document").expect("copy document")),
        })
        .collect();
    let base = state(cc.get("base").expect("merge base"));
    match merge_reviews(model, &base, &copies, &options) {
        Ok(r) => obj(vec![
            (
                "merged",
                Json::parse(&r.merged.to_json().to_canonical_json()).expect("merged state"),
            ),
            ("report", r.report.to_json()),
        ]),
        Err(_) => obj(vec![("error", Json::Bool(true))]),
    }
}

/// Merging reviewed copies (SOM §11.9.9), SOM documents and plain Markdown
/// (`review_merge_cases.json`). A merged state compares by its canonical
/// form, Markdown byte for byte.
fn test_review_merge(c: &mut Checker, model: &SpecModel) {
    let mut models: HashMap<&str, SpecModel> = HashMap::new();
    models.insert("demo", model.clone());
    models.insert("som", load_som_model());
    let table = read_json("review_merge_cases.json");
    let all = cases(&table, "cases");
    c.check("reviewMerge.cases", !all.is_empty(), "no cases");
    for cc in all {
        let name = cc.str_or("name");
        let got = run_review_merge_case(&models, cc);
        let want = cc.get("expect").expect("merge expect");
        let state_of = |j: &Json| {
            j.get("merged")
                .filter(|m| m.as_str().is_none())
                .map(|m| DocumentJson::from_json(m).to_canonical_json())
        };
        let merged_equal = match (got.get("merged"), want.get("merged")) {
            (Some(Json::Str(g)), Some(Json::Str(w))) => g == w,
            (Some(_), Some(_)) => state_of(&got) == state_of(want),
            (None, None) => true,
            _ => false,
        };
        let report_equal = match (got.get("report"), want.get("report")) {
            (Some(g), Some(w)) => json_eq(g, w),
            (None, None) => true,
            _ => false,
        };
        let error_equal = got.get("error") == want.get("error");
        let detail = match (got.get("merged"), want.get("merged")) {
            (Some(Json::Str(g)), Some(Json::Str(w))) => byte_diff("merged", g, w),
            _ => format!("got {:?} want {:?}", got, want),
        };
        c.check(
            &format!("reviewMerge[{}].merged", name),
            merged_equal && error_equal,
            &detail,
        );
        c.check(
            &format!("reviewMerge[{}].report", name),
            report_equal,
            &format!("got {:?} want {:?}", got.get("report"), want.get("report")),
        );
    }
}

/// One `review_form_cases.json` case, run like the Dart `_runReviewFormCase`:
/// the ops run once on the document read from the YAML form of `state` and
/// once on the document read from its Markdown rendition; `sameAsMarkdown`
/// says the two gave the same results and renditions equal byte for byte. A
/// team-round case merges copies built in either form.
fn run_review_form_case(model: &SpecModel, tree: &SomMetaTree, cc: &Json) -> Json {
    let root = &model.roots[0];
    let state_doc = || doc_from_state(&DocumentJson::from_json(cc.get("state").expect("state")));
    let yaml_of = |d: &SpecDocument| encode_yaml(d, tree, MODEL_VERSION).expect("YAML form");
    let rendition_of = |d: &SpecDocument| {
        SpecDocumentMarkdown::new(model, d)
            .export_root(root)
            .expect("rendition")
    };
    let from_yaml = |d: &SpecDocument| {
        decode_yaml(&yaml_of(d), tree)
            .expect("the YAML form reads back")
            .document
    };
    let from_rendition = |d: &SpecDocument| {
        let r = SpecDocument::from_markdown(&rendition_of(d), model);
        assert!(
            r.rejections().is_empty(),
            "the fixture does not read back from its rendition"
        );
        r.document
    };
    let apply = |d: &mut SpecDocument, ops: &[Json]| -> Json {
        let mut out = Vec::new();
        for op in ops {
            let s = |k: &str| op.get(k).and_then(|v| v.as_str()).unwrap_or("");
            match op.str_or("op").as_str() {
                // The edits a reviewer types into a copy, beside the
                // annotation ops.
                "setContent" => {
                    d.set_content(s("path"), s("text"));
                    out.push(Json::Null);
                }
                "setFormField" => {
                    d.set_form_field(s("path"), s("field"), s("text"));
                    out.push(Json::Null);
                }
                _ => out.push(
                    run_annotation_op(
                        model,
                        tree,
                        d,
                        op,
                        None,
                        CORPUS_NOW,
                        SpecReviewJsonOptions::default(),
                    )
                    .unwrap_or_else(|_| obj(vec![("error", Json::Bool(true))])),
                ),
            }
        }
        Json::Array(out)
    };
    let ops_of = |j: &Json| -> Vec<Json> {
        j.get("ops")
            .and_then(|o| o.as_array())
            .unwrap_or(&[])
            .to_vec()
    };

    let Some(copies) = cc.get("copies").and_then(|c| c.as_array()) else {
        let ops = ops_of(cc);
        let mut y = from_yaml(&state_doc());
        let mut m = from_rendition(&state_doc());
        let ry = apply(&mut y, &ops);
        let rm = apply(&mut m, &ops);
        let rendition = rendition_of(&from_yaml(&y));
        let same = ry == rm && rendition == rendition_of(&m);
        return obj(vec![
            ("results", ry),
            ("yaml", jstr(&yaml_of(&y))),
            ("rendition", jstr(&rendition)),
            ("sameAsMarkdown", Json::Bool(same)),
        ]);
    };

    let options = SpecReviewMergeOptions {
        team: cc
            .get("team")
            .and_then(|t| t.as_array())
            .unwrap_or(&[])
            .iter()
            .map(review_member)
            .collect(),
        date: "2026-11-07".to_string(),
        author: "alice".to_string(),
        question_prefix: None,
    };
    let merge = |read: &dyn Fn(&SpecDocument) -> SpecDocument| -> (String, String, Json) {
        let base = read(&state_doc());
        let reviewed: Vec<SpecReviewedCopy<SpecDocument>> = copies
            .iter()
            .map(|x| {
                let mut d = read(&state_doc());
                apply(&mut d, &ops_of(x));
                // A returned copy arrives as a file in its own form.
                SpecReviewedCopy {
                    member: review_member(x),
                    document: read(&d),
                }
            })
            .collect();
        let r = merge_reviews(model, &base, &reviewed, &options).expect("the round merges");
        (
            rendition_of(&r.merged),
            yaml_of(&r.merged),
            r.report.to_json(),
        )
    };
    let (y_rendition, y_yaml, y_report) = merge(&from_yaml);
    let (m_rendition, _, m_report) = merge(&from_rendition);
    let same = y_rendition == m_rendition && y_report == m_report;
    obj(vec![
        ("yaml", jstr(&y_yaml)),
        ("rendition", jstr(&y_rendition)),
        ("report", y_report),
        ("sameAsMarkdown", Json::Bool(same)),
    ])
}

/// Review annotations in the YAML form behave as in the Markdown rendition
/// (SOM §11.9, §12): `review_form_cases.json`. Each case equals its `expect`
/// and its two forms agree (`sameAsMarkdown`).
fn test_review_form(c: &mut Checker, model: &SpecModel, tree: &SomMetaTree) {
    let table = read_json("review_form_cases.json");
    let all = cases(&table, "cases");
    c.check("reviewForm.cases", !all.is_empty(), "no cases");
    for cc in all {
        let name = format!("reviewForm[{}]", cc.str_or("name"));
        let got = run_review_form_case(model, tree, cc);
        c.check(
            &format!("{} sameAsMarkdown", name),
            got.get("sameAsMarkdown") == Some(&Json::Bool(true)),
            "the YAML and Markdown forms differ",
        );
        let want = cc.get("expect").expect("review form expect");
        let detail = match (
            got.get("rendition").and_then(|r| r.as_str()),
            want.get("rendition").and_then(|r| r.as_str()),
        ) {
            (Some(g), Some(w)) if g != w => byte_diff("rendition", g, w),
            _ => match (
                got.get("yaml").and_then(|r| r.as_str()),
                want.get("yaml").and_then(|r| r.as_str()),
            ) {
                (Some(g), Some(w)) if g != w => byte_diff("yaml", g, w),
                _ => format!("got {:?} want {:?}", got, want),
            },
        };
        c.check(&name, json_eq(&got, want), &detail);
    }
}

/// `inline_mark_cases.json`: `textCases` pin [`apply_inline_marks_text`] for
/// accept and reject; `cases` are annotation scripts using the mark-review
/// ops (`revision`, `listMarks`, `decideMarks`, `acceptAll`, `rejectAll`,
/// `removeAll`), run by the same runner as `annotation_cases.json`.
fn test_inline_marks(c: &mut Checker, model: &SpecModel, tree: &SomMetaTree) {
    let table = read_json("inline_mark_cases.json");
    let text_cases = cases(&table, "textCases");
    c.check(
        "inlineMarks.textCases",
        !text_cases.is_empty(),
        "no textCases",
    );
    for tc in text_cases {
        let name = tc.str_or("name");
        let text = tc.str_or("text");
        for (accept, key) in [(true, "accept"), (false, "reject")] {
            let got = apply_inline_marks_text(&text, accept);
            let want = tc.str_or(key);
            c.check(
                &format!("inlineMarks.text[{}].{}", name, key),
                got == want,
                &format!("got {:?} want {:?}", got, want),
            );
        }
    }
    let change_comment_cases = cases(&table, "changeCommentTextCases");
    c.check(
        "inlineMarks.changeCommentTextCases",
        !change_comment_cases.is_empty(),
        "no changeCommentTextCases",
    );
    for tc in change_comment_cases {
        let name = tc.str_or("name");
        let text = tc.str_or("text");
        for (key, got) in [
            ("accept", decide_all_marks_text(&text, true)),
            ("reject", decide_all_marks_text(&text, false)),
            ("removed", apply_inline_marks_text(&text, true)),
        ] {
            let want = tc.str_or(key);
            c.check(
                &format!("inlineMarks.changeComments[{}].{}", name, key),
                got == want,
                &format!("got {:?} want {:?}", got, want),
            );
        }
    }
    // Typed values and headlines under review (SOM §11.9.3).
    let typed = cases(&table, "typedCases");
    c.check("typedInlineMark.cases", !typed.is_empty(), "no typedCases");
    for cc in typed {
        check_annotation_case(c, model, tree, cc, "typedInlineMark");
    }
    let scripted = cases(&table, "cases");
    c.check("inlineMarks.cases", !scripted.is_empty(), "no cases");
    for cc in scripted {
        check_annotation_case(c, model, tree, cc, "inlineMarks");
    }
}

/// `change_mark_cases.json`: `textCases` pin [`mark_change_text`] (marked
/// text, `exact`, and accepting / rejecting the result); `cases` are
/// annotation scripts using `setMarked` and `markAgainst`, run by the same
/// runner as `annotation_cases.json`.
fn test_change_marks(c: &mut Checker, model: &SpecModel, tree: &SomMetaTree) {
    let table = read_json("change_mark_cases.json");
    let text_cases = cases(&table, "textCases");
    c.check(
        "changeMarks.textCases",
        !text_cases.is_empty(),
        "no textCases",
    );
    for tc in text_cases {
        let name = tc.str_or("name");
        let r = mark_change_text(&tc.str_or("old"), &tc.str_or("new"));
        let marked = tc.str_or("marked");
        c.check(
            &format!("changeMarks.text[{}].marked", name),
            r.text == marked,
            &format!("got {:?} want {:?}", r.text, marked),
        );
        let exact = tc.bool_or("exact");
        c.check(
            &format!("changeMarks.text[{}].exact", name),
            r.exact == exact,
            &format!("got {} want {}", r.exact, exact),
        );
        for (accept, key) in [(true, "accept"), (false, "reject")] {
            let got = apply_inline_marks_text(&r.text, accept);
            let want = tc.str_or(key);
            c.check(
                &format!("changeMarks.text[{}].{}", name, key),
                got == want,
                &format!("got {:?} want {:?}", got, want),
            );
        }
    }
    // A stretch of a line, the line's text around it (SOM §11.9.3): marked
    // inline and checked in its line, never with whole-line marks.
    let stretch_cases = cases(&table, "stretchCases");
    c.check(
        "changeMarks.stretchCases",
        !stretch_cases.is_empty(),
        "no stretchCases",
    );
    for sc in stretch_cases {
        let name = sc.str_or("name");
        let (before, old, new, after) = (
            sc.str_or("before"),
            sc.str_or("old"),
            sc.str_or("new"),
            sc.str_or("after"),
        );
        let r = mark_change_text_in_line(&old, &new, &before, &after);
        let marked = sc.str_or("marked");
        c.check(
            &format!("changeMarks.stretch[{}].marked", name),
            r.text == marked,
            &format!("got {:?} want {:?}", r.text, marked),
        );
        let exact = sc.bool_or("exact");
        c.check(
            &format!("changeMarks.stretch[{}].exact", name),
            r.exact == exact,
            &format!("got {} want {}", r.exact, exact),
        );
        let line = format!("{}{}{}", before, r.text, after);
        for (accept, key) in [(true, "acceptLine"), (false, "rejectLine")] {
            let got = apply_inline_marks_text(&line, accept);
            let want = sc.str_or(key);
            c.check(
                &format!("changeMarks.stretch[{}].{}", name, key),
                got == want,
                &format!("got {:?} want {:?}", got, want),
            );
        }
        if r.exact {
            for (accept, key, value) in [(true, "acceptLine", &new), (false, "rejectLine", &old)] {
                let want =
                    apply_inline_marks_text(&format!("{}{}{}", before, value, after), accept);
                let got = sc.str_or(key);
                c.check(
                    &format!("changeMarks.stretch[{}].{}IsLine", name, key),
                    got == want,
                    &format!("got {:?} want {:?}", got, want),
                );
            }
        }
    }
    // Typed values and headlines written as marks (SOM §11.9.3).
    let typed = cases(&table, "typedCases");
    c.check("typedChangeMark.cases", !typed.is_empty(), "no typedCases");
    for cc in typed {
        check_annotation_case(c, model, tree, cc, "typedChangeMark");
    }
    let scripted = cases(&table, "cases");
    c.check("changeMarks.cases", !scripted.is_empty(), "no cases");
    for cc in scripted {
        check_annotation_case(c, model, tree, cc, "changeMarks");
    }
}

/// `value_markdown_cases.json` — the canonical form of value Markdown (SOM
/// §11.3, *Markdown inside a value*): `cases` pin
/// [`spec_normalize_value_markdown`] (the expected text, the fixed point,
/// `unchanged`); `urlCases` pin a `url` field's stored form
/// ([`spec_normalize_url_value`]) and rendered form ([`spec_url_autolink`]);
/// `renditionCases` render a document, read the rendition back
/// (its Markdown values staged in their canonical form) and read it again
/// after edits that change only the form of a value. Mirrors the Dart
/// harness's `_runValueMarkdownRenditionCase`.
fn test_value_markdown(c: &mut Checker, model: &SpecModel) {
    let table = read_json("value_markdown_cases.json");
    let plain = cases(&table, "cases");
    c.check("valueMarkdown.cases", !plain.is_empty(), "no cases");
    for vc in plain {
        let name = vc.str_or("name");
        let (input, expect) = (vc.str_or("input"), vc.str_or("expect"));
        let got = spec_normalize_value_markdown(&input);
        c.check(
            &format!("valueMarkdown[{}]", name),
            got == expect,
            &format!("got {:?} want {:?}", got, expect),
        );
        let again = spec_normalize_value_markdown(&expect);
        c.check(
            &format!("valueMarkdown[{}].fixedPoint", name),
            again == expect,
            &format!("got {:?}", again),
        );
        c.check(
            &format!("valueMarkdown[{}].unchanged", name),
            (expect == input) == vc.bool_or("unchanged"),
            "unchanged",
        );
    }
    let urls = cases(&table, "urlCases");
    c.check("valueMarkdown.urlCases", !urls.is_empty(), "no urlCases");
    for uc in urls {
        let value = uc.str_or("value");
        let (stored, rendered) = (uc.str_or("stored"), uc.str_or("rendered"));
        let label = format!("valueMarkdown.url[{:?}]", value);
        let got = spec_normalize_url_value(&value);
        c.check(
            &format!("{}.stored", label),
            got == stored,
            &format!("got {:?} want {:?}", got, stored),
        );
        let got = spec_url_autolink(&stored);
        c.check(
            &format!("{}.rendered", label),
            got == rendered,
            &format!("got {:?} want {:?}", got, rendered),
        );
        let got = spec_normalize_url_value(&rendered);
        c.check(
            &format!("{}.readBack", label),
            got == stored,
            &format!(
                "the rendered form reads back as {:?}, want {:?}",
                got, stored
            ),
        );
        let got = spec_normalize_url_value(&stored);
        c.check(
            &format!("{}.fixedPoint", label),
            got == stored,
            &format!("the stored form is no fixed point: {:?}", got),
        );
    }
    let renditions = cases(&table, "renditionCases");
    c.check(
        "valueMarkdown.renditionCases",
        !renditions.is_empty(),
        "no renditionCases",
    );
    for rc in renditions {
        let label = format!("valueMarkdown.rendition[{}]", rc.str_or("name"));
        let doc = doc_from_state(&DocumentJson::from_json(
            rc.get("state").expect("rendition case state"),
        ));
        let codec = SpecDocumentMarkdown::new(model, &doc);
        let rendition = match codec.export_root(&model.roots[0]) {
            Ok(md) => md,
            Err(e) => {
                c.check(&format!("{}.export", label), false, &e);
                continue;
            }
        };
        let staged = |text: &str| -> Json {
            let r = codec.parse(text);
            let str_map = |m: &std::collections::BTreeMap<String, String>| {
                Json::Object(
                    m.iter()
                        .map(|(k, v)| (k.clone(), Json::Str(v.clone())))
                        .collect(),
                )
            };
            Json::Object(vec![
                ("content".to_string(), str_map(&r.content)),
                (
                    "forms".to_string(),
                    Json::Object(
                        r.forms
                            .iter()
                            .map(|(k, f)| (k.clone(), str_map(f)))
                            .collect(),
                    ),
                ),
                (
                    "rejections".to_string(),
                    Json::Int(r.rejections.len() as i64),
                ),
            ])
        };
        let read = staged(&rendition);
        let mut edited = rendition.clone();
        for e in rc.get("edits").and_then(|e| e.as_array()).unwrap_or(&[]) {
            let pair = e.as_array().unwrap_or(&[]);
            let (from, to) = (
                pair.first().and_then(Json::as_str).unwrap_or(""),
                pair.get(1).and_then(Json::as_str).unwrap_or(""),
            );
            edited = edited.replacen(from, to, 1);
        }
        let same = json_eq(&staged(&edited), &read);
        let again = codec.export_root(&model.roots[0]).unwrap_or_default();
        let got = Json::Object(vec![
            ("rendition".to_string(), Json::Str(again)),
            ("staged".to_string(), read),
            ("editedStagesTheSame".to_string(), Json::Bool(same)),
        ]);
        let want = rc.get("expect").expect("rendition case expect");
        c.check(
            &label,
            json_eq(&got, want),
            &format!("got {:?} want {:?}", got, want),
        );
    }
}

/// `answer_cases.json`: every document of a case through [`extract_answers`]
/// (with the case's `path`), then all extracts through [`render_answers`]
/// with the case's options. The extracts compare structurally, the markdown
/// byte for byte. Mirrors the Dart `_runAnswerCase`.
fn test_answers(c: &mut Checker, model: &SpecModel) {
    let table = read_json("answer_cases.json");
    let all = cases(&table, "cases");
    c.check("answers.cases", !all.is_empty(), "no cases");
    for cc in all {
        let name = cc.str_or("name");
        let path = cc.get("path").and_then(|p| p.as_str());
        let mut extracts = Vec::new();
        let mut error = None;
        for d in cc
            .get("documents")
            .and_then(|d| d.as_array())
            .unwrap_or(&[])
        {
            let doc = doc_from_state(&DocumentJson::from_json(
                d.get("state").expect("answer case state"),
            ));
            match extract_answers(model, &doc, &d.str_or("label"), path) {
                Ok(x) => extracts.push(x),
                Err(e) => {
                    error = Some(e);
                    break;
                }
            }
        }
        if let Some(e) = error {
            c.check(&format!("answers[{}].extract", name), false, &e);
            continue;
        }
        let expect = cc.get("expect").expect("answer case expect");
        let got = Json::Array(extracts.iter().map(SpecAnswerExtract::to_json).collect());
        let want = expect.get("extracts").unwrap_or(&Json::Null);
        c.check(
            &format!("answers[{}].extracts", name),
            json_eq(&got, want),
            &format!("got {:?} want {:?}", got, want),
        );
        let options = SpecAnswerRenderOptions {
            include_open: cc.bool_or("includeOpen"),
            include_marks: cc.bool_or("includeMarks"),
            include_comment_threads: cc.bool_or("includeCommentThreads"),
            title: cc
                .get("title")
                .and_then(|t| t.as_str())
                .unwrap_or("Answers")
                .to_string(),
        };
        let md = render_answers(&extracts, &options);
        let want_md = expect.str_or("markdown");
        c.check(
            &format!("answers[{}].markdown", name),
            md == want_md,
            &byte_diff(&format!("answers[{}].markdown", name), &md, &want_md),
        );
    }
}

fn check_annotation_case(
    c: &mut Checker,
    model: &SpecModel,
    tree: &SomMetaTree,
    cc: &Json,
    label: &str,
) {
    check_annotation_case_with(c, model, tree, cc, label, SpecReviewJsonOptions::default());
}

/// [`check_annotation_case`] with the results rendered by `json`: the team
/// form for `team_annotation_cases.json`, the plain one everywhere else.
fn check_annotation_case_with(
    c: &mut Checker,
    model: &SpecModel,
    tree: &SomMetaTree,
    cc: &Json,
    label: &str,
    json: SpecReviewJsonOptions,
) {
    let name = cc.str_or("name");
    let (results, state) = run_annotation_case(model, tree, cc, json);
    let expect = cc.get("expect").expect("annotation case expect");
    let want_results = expect
        .get("results")
        .and_then(|r| r.as_array())
        .unwrap_or(&[]);
    let ops = cc.get("ops").and_then(|o| o.as_array()).unwrap_or(&[]);
    c.check(
        &format!("{}[{}].results.len", label, name),
        results.len() == want_results.len(),
        &format!("{} != {}", results.len(), want_results.len()),
    );
    for (i, (got, want)) in results.iter().zip(want_results).enumerate() {
        let op = ops.get(i).map(|o| o.str_or("op")).unwrap_or_default();
        let equal = match (op.as_str(), got) {
            // A document compares by its canonical state, which ignores how
            // empty stores are written.
            ("strip", Ok(g)) => {
                DocumentJson::from_json(g).to_canonical_json()
                    == DocumentJson::from_json(want).to_canonical_json()
            }
            // A typed reading compares numbers by value (`2` == `2.0`).
            ("typedRead", Ok(g)) => conformance_links::json_num_eq(g, want),
            (_, Ok(g)) => json_eq(g, want),
            (_, Err(_)) => json_eq(&obj(vec![("error", Json::Bool(true))]), want),
        };
        c.check(
            &format!("{}[{}].op{}.{}", label, name, i, op),
            equal,
            &format!("got {:?} want {:?}", got, want),
        );
    }
    let want_state = DocumentJson::from_json(expect.get("state").unwrap_or(&Json::Null));
    let got_state = state.to_canonical_json();
    let want_state = want_state.to_canonical_json();
    c.check(
        &format!("{}[{}].state", label, name),
        got_state == want_state,
        &format!("got {} want {}", got_state, want_state),
    );
}

type AnnotationResult = Result<Json, SpecReviewAnnotationError>;

/// The change time every annotation write records in the conformance cases
/// (SOM §11.9.10) unless a case names its own `now`.
const CORPUS_NOW: &str = "2026-11-07T14:05+01:00";

fn run_annotation_case(
    model: &SpecModel,
    tree: &SomMetaTree,
    cc: &Json,
    json: SpecReviewJsonOptions,
) -> (Vec<AnnotationResult>, DocumentJson) {
    let mut doc = doc_from_state(&DocumentJson::from_json(
        cc.get("state").expect("annotation case state"),
    ));
    let qualifier = cc
        .get("qualifier")
        .and_then(|q| q.as_str())
        .map(str::to_string);
    // A fixed clock, so a write's change time (SOM §11.9.10) is the same in
    // every runtime: the case's `now`, else the corpus default.
    let now = cc
        .get("now")
        .and_then(|n| n.as_str())
        .unwrap_or(CORPUS_NOW)
        .to_string();
    let mut results = Vec::new();
    for op in cc.get("ops").and_then(|o| o.as_array()).unwrap_or(&[]) {
        results.push(run_annotation_op(
            model,
            tree,
            &mut doc,
            op,
            qualifier.as_deref(),
            &now,
            json,
        ));
    }
    (results, doc.to_json())
}

/// One op of an annotation script on `doc`, with the clock fixed at `now`
/// (the runner of `annotation_cases.json`, shared by `review_form_cases.json`).
fn run_annotation_op(
    model: &SpecModel,
    tree: &SomMetaTree,
    doc: &mut SpecDocument,
    op: &Json,
    qualifier: Option<&str>,
    now: &str,
    json: SpecReviewJsonOptions,
) -> AnnotationResult {
    let now = now.to_string();
    {
        let mut api = SpecReviewAnnotations::with_clock(doc, qualifier, move || now.clone());
        let s = |k: &str| op.get(k).and_then(|v| v.as_str());
        let floor = op.get("floor").and_then(|v| v.as_i64()).unwrap_or(0).max(0) as u64;
        let draft = || SpecQuestionDraft::from_json(op.get("question").unwrap_or(&Json::Null));
        let unit = |r: Result<(), SpecReviewAnnotationError>| r.map(|_| Json::Null);
        let result: AnnotationResult = match op.str_or("op").as_str() {
            "list" => Ok(Json::Array(
                api.list().iter().map(|a| a.to_json_with(json)).collect(),
            )),
            "counts" => Ok(api.counts().to_json_with(json)),
            "nextId" => Ok(jstr(&api.next_comment_id(floor))),
            "assignIds" => Ok(jstrs(&api.assign_comment_ids(floor))),
            "insertComment" => api
                .insert_comment(
                    s("path").unwrap_or(""),
                    s("field"),
                    op.get("afterParagraph")
                        .and_then(|v| v.as_i64())
                        .unwrap_or(0),
                    s("text").unwrap_or(""),
                    s("author"),
                    s("id"),
                    s("at"),
                )
                .map(|id| jstr(&id)),
            "insertQuestion" => unit(
                api.insert_question(
                    s("path").unwrap_or(""),
                    s("field"),
                    op.get("afterParagraph")
                        .and_then(|v| v.as_i64())
                        .unwrap_or(0),
                    &draft(),
                    s("at"),
                ),
            ),
            "insertQuestionAfterComment" => unit(api.insert_question_after_comment(
                s("commentId").unwrap_or(""),
                &draft(),
                s("at"),
            )),
            "setAnswer" => unit(api.set_answer_by(
                s("id").unwrap_or(""),
                s("answer").unwrap_or(""),
                s("author"),
                s("at"),
            )),
            "editComment" => {
                unit(api.edit_comment(s("id").unwrap_or(""), s("text").unwrap_or(""), s("at")))
            }
            "resolve" => unit(api.resolve(s("id").unwrap_or(""))),
            "applyMark" => unit(api.apply_mark(
                s("path").unwrap_or(""),
                s("field"),
                op.get("index").and_then(|v| v.as_i64()).unwrap_or(0).max(0) as usize,
                op.get("accept").and_then(|v| v.as_bool()).unwrap_or(true),
            )),
            "revision" => Ok(jstr(&api.revision())),
            "paragraphs" => api
                .paragraphs(s("path").unwrap_or(""), s("field"))
                .map(|ps| Json::Array(ps.iter().map(|p| p.to_json()).collect())),
            "listMarks" => Ok(Json::Array(
                api.list_marks(s("path"))
                    .iter()
                    .map(|m| m.to_json_with(json))
                    .collect(),
            )),
            "decideMarks" => {
                let decisions: HashMap<String, SpecMarkDecision> = match op.get("decisions") {
                    Some(Json::Object(pairs)) => pairs
                        .iter()
                        .map(|(k, v)| {
                            let d = v.as_str().and_then(SpecMarkDecision::from_name);
                            (
                                k.clone(),
                                d.unwrap_or_else(|| panic!("bad decision {:?}", v)),
                            )
                        })
                        .collect(),
                    _ => HashMap::new(),
                };
                let revision = match s("revision") {
                    Some("@current") | None => api.revision(),
                    Some(r) => r.to_string(),
                };
                api.decide_marks(&decisions, &revision)
                    .map(|r| r.to_json_with(json))
            }
            "acceptAll" => Ok(api.accept_all_marks(s("path")).to_json_with(json)),
            "rejectAll" => Ok(api.reject_all_marks(s("path")).to_json_with(json)),
            "removeAll" => api.remove_all_annotations().map(|r| r.to_json_with(json)),
            "commentChange" => {
                let revision = match s("revision") {
                    Some("@current") => Some(api.revision()),
                    r => r.map(str::to_string),
                };
                api.comment_change(
                    s("id").unwrap_or(""),
                    s("text").unwrap_or(""),
                    s("author"),
                    revision.as_deref(),
                    s("at"),
                )
                .map(|id| jstr(&id))
            }
            "editMarkComment" => {
                let revision = match s("revision") {
                    Some("@current") => Some(api.revision()),
                    r => r.map(str::to_string),
                };
                unit(api.edit_mark_comment(
                    s("id").unwrap_or(""),
                    s("text").unwrap_or(""),
                    revision.as_deref(),
                    s("at"),
                ))
            }
            "setMarked" => api
                .set_marked(
                    s("path").unwrap_or(""),
                    s("field"),
                    s("text").unwrap_or(""),
                    s("author"),
                    s("at"),
                )
                .map(|m| m.to_json()),
            "markAgainst" => api
                .mark_against(
                    s("path").unwrap_or(""),
                    s("field"),
                    s("earlier").unwrap_or(""),
                    s("author"),
                    s("at"),
                )
                .map(|m| m.to_json()),
            // The instance tier's findings as `{path, code}`: a marked typed
            // value is read as its old value (SOM §11.9.3).
            "validate" => Ok(conformance_links::validation_pairs(&validate_document(
                model,
                api.doc(),
            ))),
            // The typed reading of one value, as the typed accessors read it.
            "typedRead" => Ok(conformance_links::typed_read(model, api.doc(), op)),
            "strip" => Json::parse(&api.stripped().to_json().to_canonical_json())
                .map_err(|e| panic!("strip state does not parse: {}", e)),
            "roundTrip" => {
                let doc = api.doc();
                let current = doc.to_json().to_canonical_json();
                let yaml_ok = encode_yaml(doc, tree, MODEL_VERSION)
                    .ok()
                    .and_then(|y| decode_yaml(&y, tree).ok())
                    .is_some_and(|d| d.document.to_json().to_canonical_json() == current);
                let md_ok = SpecDocumentMarkdown::new(model, doc)
                    .export_root(&model.roots[0])
                    .ok()
                    .map(|md| SpecDocument::from_markdown(&md, model))
                    .is_some_and(|imp| {
                        imp.rejections().is_empty()
                            && imp.document.to_json().to_canonical_json() == current
                    });
                Ok(obj(vec![
                    ("yaml", Json::Bool(yaml_ok)),
                    ("markdown", Json::Bool(md_ok)),
                ]))
            }
            other => panic!("unknown annotation op {}", other),
        };
        result
    }
}

/// `generation_unit_cases.json`: the standard emitters, then per case the units
/// [`spec_generation_units`] reads from the document's register, each unit's
/// [`SpecGenerationUnit::mapping_for`] per area, [`spec_default_units`] per
/// area and the document's units override of each listed section (the
/// TypeScript runner's `testGenerationUnits`).
fn test_generation_units(c: &mut Checker, model: &SpecModel) {
    let table = read_json("generation_unit_cases.json");
    let got_emitters = Json::Array(SPEC_STANDARD_EMITTERS.iter().map(|e| jstr(e)).collect());
    let want_emitters = table.get("standardEmitters").cloned().unwrap_or(Json::Null);
    c.check(
        "generationUnits.standardEmitters",
        json_eq(&got_emitters, &want_emitters),
        &format!("got {:?} want {:?}", got_emitters, want_emitters),
    );
    let areas = str_list(table.get("areas"));
    for kase in cases(&table, "cases") {
        let tag = format!("generationUnits[{}]", kase.str_or("name"));
        let state = kase.get("state").unwrap_or(&Json::Null);
        let doc = doc_from_state(&DocumentJson::from_json(state));
        let units = spec_generation_units(model, &doc);
        let units_json = Json::Array(
            units
                .iter()
                .map(|u| {
                    obj(vec![
                        ("unitId", jstr(&u.unit_id)),
                        ("kind", jstr(&u.kind)),
                        ("path", jstr(&u.path)),
                        (
                            "mappings",
                            Json::Array(
                                u.mappings
                                    .iter()
                                    .map(|m| {
                                        obj(vec![
                                            ("area", jstr(&m.area)),
                                            ("mapping", jstr(&m.mapping)),
                                        ])
                                    })
                                    .collect(),
                            ),
                        ),
                        ("emitters", jstrs(&u.emitters)),
                    ])
                })
                .collect(),
        );
        let mapping_for = Json::Object(
            units
                .iter()
                .map(|u| {
                    let per_area = areas
                        .iter()
                        .map(|a| {
                            let v = u.mapping_for(a).map(jstr).unwrap_or(Json::Null);
                            (a.clone(), v)
                        })
                        .collect();
                    (u.unit_id.clone(), Json::Object(per_area))
                })
                .collect(),
        );
        let default_units = Json::Object(
            areas
                .iter()
                .map(|a| (a.clone(), jstrs(&spec_default_units(&units, a))))
                .collect(),
        );
        let section_units = Json::Object(
            str_list(kase.get("sections"))
                .iter()
                .map(|p| {
                    (
                        p.clone(),
                        doc.units(p).map(|s| jstr(s)).unwrap_or(Json::Null),
                    )
                })
                .collect(),
        );
        let got = obj(vec![
            ("units", units_json),
            ("mappingFor", mapping_for),
            ("defaultUnits", default_units),
            ("sectionUnits", section_units),
        ]);
        let want = kase.get("expect").unwrap_or(&Json::Null);
        c.check(
            &tag,
            json_eq(&got, want),
            &format!("got {:?} want {:?}", got, want),
        );
    }
}

/// The canonical typed-value reading (decision tspubnondart20 (a), the
/// TypeScript runtime's reading), replayed from corpus/typed_value_cases.json:
/// what each numeric type reads the input as, written back by its formatter
/// (null when refused), and whether the text is readable for each type. A case
/// without a `num` key is not checked for num.
fn test_typed_values(c: &mut Checker) {
    use tom_som_rust_runtime::spec_typed_values::{
        som_format_double, som_format_int, som_format_num, som_parse_double, som_parse_int,
        som_parse_num, som_typed_text_readable,
    };
    let table = read_json("typed_value_cases.json");
    let cases = table
        .get("cases")
        .and_then(|v| v.as_array())
        .expect("cases");
    let want = |c: &Json, key: &str| -> Option<String> {
        c.get(key).and_then(|v| v.as_str()).map(str::to_string)
    };
    for case in cases {
        let input = case.str_or("input");
        let name = format!("typedValues[{:?}]", input);
        let got_int = som_parse_int(Some(&input)).map(|n| som_format_int(Some(n)));
        let got_double = som_parse_double(Some(&input)).map(|d| som_format_double(Some(d)));
        let want_int = want(case, "int");
        let want_double = want(case, "double");
        c.check(
            &format!("{}.int", name),
            got_int == want_int,
            &format!("{:?} != {:?}", got_int, want_int),
        );
        c.check(
            &format!("{}.double", name),
            got_double == want_double,
            &format!("{:?} != {:?}", got_double, want_double),
        );
        if case.get("num").is_some() {
            let got_num = som_parse_num(Some(&input)).map(|n| som_format_num(Some(n)));
            let want_num = want(case, "num");
            c.check(
                &format!("{}.num", name),
                got_num == want_num,
                &format!("{:?} != {:?}", got_num, want_num),
            );
        }
        let readable = case.get("readable").expect("readable");
        for (key, ty) in [("int", "int"), ("double", "double"), ("num", "num?")] {
            let expected = readable.bool_or(key);
            let got = som_typed_text_readable(Some(ty), Some(&input));
            c.check(
                &format!("{}.readable.{}", name, key),
                got == expected,
                &format!("{}", got),
            );
        }
    }
}

/// `impact_walk_cases.json`: per case the walk of every document root, the
/// level over the case's listing, tests and code folders, the current document
/// files of the listing and the Markdown table (the TypeScript runner's
/// `testImpactWalk`).
fn test_impact_walk(c: &mut Checker) {
    let table = read_json("impact_walk_cases.json");
    let folders = |v: Option<&Json>| -> Option<Vec<SpecImpactFolder>> {
        v.and_then(|j| j.as_array()).map(|a| {
            a.iter()
                .map(|f| SpecImpactFolder {
                    path: f.str_or("path"),
                    present: f.bool_or("present"),
                })
                .collect()
        })
    };
    for kase in cases(&table, "cases") {
        let name = kase.str_or("name");
        let model_json = kase.get("model").expect("model");
        let model = match model_json.as_str() {
            Some(file) => SpecModel::from_json(&read_json(file)),
            None => SpecModel::from_json(model_json),
        };
        let mut documents = HashMap::new();
        for (ty, state) in kase
            .get("documents")
            .and_then(|d| d.as_object())
            .unwrap_or(&[])
        {
            let state = match state.as_str() {
                Some(file) => read_json(file),
                None => state.clone(),
            };
            documents.insert(ty.clone(), doc_from_state(&DocumentJson::from_json(&state)));
        }
        let walk = match spec_impact_walk(&model, &documents) {
            Ok(walk) => walk,
            Err(e) => {
                c.check(&format!("impactWalk[{}]", name), false, &e);
                continue;
            }
        };
        let listing = str_list(kase.get("listing"));
        let level = spec_impact_level(
            &model,
            &walk,
            &listing,
            folders(kase.get("tests")),
            folders(kase.get("code")),
        );
        let expect = kase.get("expect").unwrap_or(&Json::Null);
        let null = Json::Null;
        let got_walk = Json::Array(walk.iter().map(|w| w.to_json()).collect());
        let got_level = level.to_json();
        let got_files = Json::Array(
            spec_impact_document_files(&listing)
                .into_iter()
                .map(Json::Str)
                .collect(),
        );
        for (key, got) in [
            ("walk", &got_walk),
            ("level", &got_level),
            ("documentFiles", &got_files),
        ] {
            let want = expect.get(key).unwrap_or(&null);
            c.check(
                &format!("impactWalk[{}].{}", name, key),
                json_eq(got, want),
                &format!("got {:?} want {:?}", got, want),
            );
        }
        let markdown = spec_impact_walk_markdown(&walk, Some(&level));
        let want_markdown = expect
            .get("markdown")
            .and_then(|m| m.as_str())
            .unwrap_or("");
        c.check(
            &format!("impactWalk[{}].markdown", name),
            markdown == want_markdown,
            &byte_diff("markdown", &markdown, want_markdown),
        );
    }
}
