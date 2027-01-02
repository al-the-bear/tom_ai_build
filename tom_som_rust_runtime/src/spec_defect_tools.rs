//! `spec_defect_tools` — the document side of the defect tools
//! (`tom_specs_release_cycles.md` §RCY-DEF-CLA, §RCY-DEF-RED). A port of the
//! Dart `spec_defect_tools.dart` (and the TypeScript `spec_defect_tools.ts`).
//!
//! Every criterion and example of a document set, with its section id, the
//! item it belongs to and its `origin` — a criterion or example with an origin
//! is a **clarification**. The places counted are the examples-and-criteria
//! facet (`FACRIT`, `FAEXM`) and the places that count as it: a requirement's
//! acceptance criteria (`ACE`) and test cases (`RQTSC`), a business rule's
//! examples (`RULEXM`), an interface's test scenarios (`INTESC`). Joining them
//! with the tests (`tomspecs :spec-derivation-check`, `:spec-suite-check`) is
//! the caller's.

use std::collections::BTreeMap;

use crate::json::Json;
use crate::spec_document::SpecDocument;
use crate::spec_major_baseline::{by_document_order, spec_item_id_of};

/// The lists whose items are criteria or examples, by list section id, with
/// the kind each item is.
pub const CRITERION_LISTS: [(&str, &str); 6] = [
    ("FACRIT-CRIT-LST", "criterion"),
    ("FAEXM-EXAM-LST", "example"),
    ("ACE-CRIT-LST", "criterion"),
    ("RQTSC-TEST-LST", "testCase"),
    ("RULEXM-EXAM-LST", "example"),
    ("INTESC-TEST-LST", "scenario"),
];

/// One criterion or example.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecCriterion {
    /// The document's name.
    pub document: String,
    /// The entry's path.
    pub path: String,
    /// The entry's section id.
    pub section_id: String,
    /// What it is: `criterion`, `example`, `testCase` or `scenario`.
    pub kind: String,
    /// The item it belongs to (the root's segment for an entry directly
    /// under the root).
    pub item: String,
    pub item_id: String,
    /// Its origin (`<version>:CHI-ITEM-<n>`), `None` when it has none.
    pub origin: Option<String>,
}

impl SpecCriterion {
    /// Whether it is a clarification: it carries an origin.
    pub fn is_clarification(&self) -> bool {
        self.origin.is_some()
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        let s = |v: &str| Json::Str(v.to_string());
        Json::Object(vec![
            ("document".to_string(), s(&self.document)),
            ("path".to_string(), s(&self.path)),
            ("sectionId".to_string(), s(&self.section_id)),
            ("kind".to_string(), s(&self.kind)),
            ("item".to_string(), s(&self.item)),
            ("itemId".to_string(), s(&self.item_id)),
            (
                "origin".to_string(),
                self.origin.as_deref().map(s).unwrap_or(Json::Null),
            ),
        ])
    }
}

fn criterion_kind(list_id: &str) -> Option<&'static str> {
    CRITERION_LISTS
        .iter()
        .find(|(id, _)| *id == list_id)
        .map(|(_, k)| *k)
}

fn ends_numbered(segment: &str) -> bool {
    segment
        .rfind('-')
        .map(|d| &segment[d + 1..])
        .is_some_and(|n| !n.is_empty() && n.bytes().all(|b| b.is_ascii_digit()))
}

/// Every criterion and example of `documents` (by name), by document name
/// then document order: each item of a list [`CRITERION_LISTS`] names, with
/// the nearest list item above it as its item and the `origin` its form holds.
pub fn spec_criteria(documents: &BTreeMap<String, SpecDocument>) -> Vec<SpecCriterion> {
    let mut out = Vec::new();
    for (name, doc) in documents {
        let last = |l: &str| l.rsplit('/').next().unwrap_or(l).to_string();
        let mut lists: Vec<String> = doc
            .list_paths()
            .into_iter()
            .filter(|l| criterion_kind(&last(l)).is_some())
            .collect();
        lists.sort_by(|a, b| by_document_order(a, b));
        for list in lists {
            let kind = criterion_kind(&last(&list)).unwrap_or("");
            let segments: Vec<&str> = list.split('/').collect();
            let mut item = segments[0].to_string();
            let mut i = segments.len() as isize - 2;
            while i > 0 {
                if ends_numbered(segments[i as usize]) {
                    item = segments[..=i as usize].join("/");
                    break;
                }
                i -= 1;
            }
            for entry in doc.list_items(&list) {
                let origin = doc
                    .form_field(&format!("{}/content", entry), "origin")
                    .map(|o| o.trim().to_string())
                    .unwrap_or_default();
                out.push(SpecCriterion {
                    document: name.clone(),
                    section_id: spec_item_id_of(doc, &entry),
                    path: entry,
                    kind: kind.to_string(),
                    item_id: if item.contains('/') {
                        spec_item_id_of(doc, &item)
                    } else {
                        item.clone()
                    },
                    item: item.clone(),
                    origin: if origin.is_empty() {
                        None
                    } else {
                        Some(origin)
                    },
                });
            }
        }
    }
    out
}
