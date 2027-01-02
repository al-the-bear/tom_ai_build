//! The section-extract tier of the conformance corpus (SOM §12.9;
//! `tom_specs_model_rules.md` §9.7.1): `section_extract_in`. The case file
//! `section_extract_cases.json` (model `section_extract.meta.json`; documents
//! `section_extract/section_extract.iis.tomspecs.yaml` and the release tier's
//! Blueprint `release/release.sbp.tomspecs.yaml`) is built by the Dart
//! reference (`section_extract_case_runner.dart`) and replayed here as it
//! replays it.
//!
//! A case: `name`; `documents` (the set), `document` (the file holding the
//! section), `path`, `set` (whether the other documents are passed);
//! `expect` `{referenced, external, fragments: [{name, rootType,
//! referenced}], markdown: {document, fragments: {name: markdown}}}`.

use super::conformance_log::{get, gs, list, str_list, text};
use super::conformance_release::RelCtx;
use super::*;

use tom_som_rust_runtime::section_extract_in;

fn strings(v: &[String]) -> Json {
    Json::Array(v.iter().map(|s| Json::Str(s.clone())).collect())
}

fn render(x: &RelCtx, doc: &SpecDocument, root: Option<&str>) -> Json {
    Json::Str(
        doc.to_markdown(&x.model, root)
            .unwrap_or_else(|e| panic!("render: {}", e)),
    )
}

/// The outcome of the case `c`, as its `expect`.
fn run_case(x: &RelCtx, c: &Json) -> Json {
    let set = x.set(&str_list(get(Some(c), "documents")), None, None);
    let file = gs(c, "document");
    let name = file[file.rfind('/').map_or(0, |i| i + 1)..].to_string();
    let doc = set.get(&name).expect("the case's document");
    let with_set = matches!(get(Some(c), "set"), Some(Json::Bool(true)));
    let e = section_extract_in(
        &x.model,
        doc,
        &gs(c, "path"),
        if with_set { Some(&set) } else { None },
    );
    let root = set.root_of(&name);
    let root = (!root.is_empty()).then_some(root);
    Json::Object(vec![
        ("referenced".into(), strings(&e.referenced)),
        ("external".into(), strings(&e.external)),
        (
            "fragments".into(),
            Json::Array(
                e.fragments
                    .iter()
                    .map(|f| {
                        Json::Object(vec![
                            ("name".into(), Json::Str(f.name.clone())),
                            (
                                "rootType".into(),
                                f.root_type.clone().map_or(Json::Null, Json::Str),
                            ),
                            ("referenced".into(), strings(&f.referenced)),
                        ])
                    })
                    .collect(),
            ),
        ),
        (
            "markdown".into(),
            Json::Object(vec![
                ("document".into(), render(x, &e.document, root.as_deref())),
                (
                    "fragments".into(),
                    Json::Object(
                        e.fragments
                            .iter()
                            .map(|f| {
                                (
                                    f.name.clone(),
                                    render(x, &f.document, f.root_type.as_deref()),
                                )
                            })
                            .collect(),
                    ),
                ),
            ]),
        ),
    ])
}

/// Replays `section_extract_cases.json`.
pub(super) fn test_section_extract(c: &mut Checker) {
    let data = read_json("section_extract_cases.json");
    let x = RelCtx::new(SpecModel::from_json(&read_json(&data.str_or("model"))));
    let cases = list(data.get("cases"));
    c.check(
        "section_extract.cases",
        !cases.is_empty(),
        "the tier has no case",
    );
    for case in &cases {
        let name = format!("section_extract.{}", gs(case, "name"));
        let result = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| run_case(&x, case)));
        match result {
            Ok(outcome) => {
                let got = text(&outcome);
                let want = text(case.get("expect").unwrap_or(&Json::Null));
                c.check(&name, got == want, &format!("got {} want {}", got, want));
            }
            Err(e) => {
                let why = e
                    .downcast_ref::<String>()
                    .cloned()
                    .or_else(|| e.downcast_ref::<&str>().map(|s| s.to_string()))
                    .unwrap_or_default();
                c.check(&name, false, &format!("threw {}", why));
            }
        }
    }
}

const SBP_FILE: &str = "release/release.sbp.tomspecs.yaml";
const IIS_FILE: &str = "section_extract/section_extract.iis.tomspecs.yaml";
const IIS_NAME: &str = "section_extract.iis.tomspecs.yaml";
const LIST: &str = "IIS/externalInterfaces/EIE-INTE-LST";

/// The set lookup: an id the section's own document lacks comes from
/// another document as a fragment of its own, the Blueprint looked in last;
/// `external` keeps only the ids no document holds.
#[test]
fn section_extract_set_lookup() {
    let data = read_json("section_extract_cases.json");
    let x = RelCtx::new(SpecModel::from_json(&read_json(&data.str_or("model"))));
    let files = vec![SBP_FILE.to_string(), IIS_FILE.to_string()];
    let mut set = x.set(&files, None, None);
    let sbp = set.name_of(&set.blueprint_root).expect("the Blueprint");
    assert_eq!(set.names(), [sbp.clone(), IIS_NAME.to_string()]);

    // The own document: a copy, not the set's, whose second interface
    // carries another id, so `EIE-INTE-2` is not its own.
    let mut own = set.get(IIS_NAME).expect("the IIS").clone();
    own.set_item_section_id(&format!("{}-2", LIST), "EIE-INTE-OTHER")
        .expect("renamed");
    // The set's IIS holds `FPE-ITEM-1` too, beside the Blueprint.
    set.get_mut(IIS_NAME)
        .expect("the IIS")
        .set_item_section_id(&format!("{}-3", LIST), "FPE-ITEM-1")
        .expect("renamed");

    let e = section_extract_in(&x.model, &own, &format!("{}-1", LIST), Some(&set));
    assert!(e.referenced.is_empty());
    assert_eq!(e.external, ["ERR-EXPORT-LIMIT"]);
    // Both ids from the IIS of the set: the Blueprint, first in the set's
    // order, is looked in last and gives nothing.
    assert_eq!(e.fragments.len(), 1);
    let f = &e.fragments[0];
    assert_eq!(f.name, IIS_NAME);
    assert_eq!(
        f.root_type.as_deref(),
        Some("D07IntegrationInterfaceSpecification")
    );
    assert_eq!(f.referenced, [format!("{}-3", LIST), format!("{}-2", LIST)]);
    assert!(f
        .document
        .form_field_or(&format!("{}-1/EIE-USES", LIST), "features")
        .is_empty());

    // From the set's own IIS both ids are its own entries: no fragment, the
    // document itself passed over among the others.
    let iis = set.get(IIS_NAME).expect("the IIS");
    let e = section_extract_in(&x.model, iis, &format!("{}-1", LIST), Some(&set));
    assert_eq!(e.referenced, [format!("{}-3", LIST), format!("{}-2", LIST)]);
    assert!(e.fragments.is_empty());
    assert_eq!(e.external, ["ERR-EXPORT-LIMIT"]);

    // With the IIS of the set as it was read, the Blueprint gives
    // `FPE-ITEM-1`.
    let plain = x.set(&files, None, None);
    let iis = plain.get(IIS_NAME).expect("the IIS");
    let e = section_extract_in(&x.model, iis, &format!("{}-1", LIST), Some(&plain));
    assert_eq!(e.fragments.len(), 1);
    assert_eq!(e.fragments[0].name, sbp);
    assert_eq!(e.fragments[0].referenced, ["SBP/FPE-ITEM-LST-1"]);

    // Without the set every id the document lacks is external.
    let e = section_extract_in(&x.model, &own, &format!("{}-1", LIST), None);
    assert!(e.fragments.is_empty());
    assert_eq!(e.external, ["FPE-ITEM-1", "EIE-INTE-2", "ERR-EXPORT-LIMIT"]);
}

/// A body splits at each `---` line alone; later blank parts are left out.
#[test]
fn extract_body_documents_splits() {
    use tom_som_rust_runtime::extract_body_documents;
    assert_eq!(extract_body_documents("a: 1\n"), ["a: 1\n"]);
    assert_eq!(extract_body_documents(""), [""]);
    assert_eq!(
        extract_body_documents("a: 1\n---\nb: 2\n---\n"),
        ["a: 1\n", "b: 2\n"]
    );
    assert_eq!(
        extract_body_documents("---\na: 1\n--- x\n---\n  \n"),
        ["", "a: 1\n--- x\n"]
    );
    assert_eq!(extract_body_documents("a\n---"), ["a\n"]);
}
