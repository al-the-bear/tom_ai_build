//! `spec_major_baseline` — the history reset at a major
//! (`tom_specs_release_cycles.md` §RCY-MAJ) and the clarification merge that
//! follows it (§RCY-DEF-MRG). A port of the Dart `spec_major_baseline.dart`
//! (and the TypeScript `spec_major_baseline.ts`).
//!
//! * [`major_baseline`] writes the **baseline entry** into each document's
//!   revision history (`RVENT`) — the release the major starts from, its tag,
//!   the previous major's delivery record — and **drops the previous major's
//!   revision entries**, each only after its revision (`changeId`) is
//!   confirmed reachable at the previous major's tag. It never writes change
//!   marks.
//! * [`clarification_worklist`] lists, per item that holds clarifications (a
//!   criterion or example with an `origin`), the item's main text, each
//!   clarification with its mapped tests, and the clarifications that
//!   overlap; [`check_clarifications`] checks the documents after the merge
//!   against it.
//!
//! All three are pure: the git check is the caller's (`reachable`), and so
//! are reading and writing the files (`tomspecs :spec-major-baseline`).

use std::cmp::Ordering;
use std::collections::{BTreeMap, HashMap};

use crate::json::Json;
use crate::spec_derive_fields::{derive_fields, SpecDeriveOptions};
use crate::spec_document::SpecDocument;
use crate::spec_impact_set::{dart_text, SpecImpactTestMapping};
use crate::spec_list_order::{spec_renamed_path, spec_renumber_lists};
use crate::spec_model::{SpecModel, SpecRoot};
use crate::spec_place::spec_section_positions;
use crate::spec_reflection::SpecReflection;
use crate::spec_release::SpecReleasePart;
use crate::spec_section_id::effective_list_item_section_id;

/// The stem of a baseline entry's section id: `RVENT-REVS-BASELINE-<major>`.
pub const BASELINE_ENTRY_STEM: &str = "RVENT-REVS-BASELINE-";

/// The section id of the baseline entry of `major`.
pub fn baseline_entry_id(major: i64) -> String {
    format!("{}{}", BASELINE_ENTRY_STEM, major)
}

/// Why [`major_baseline`] refuses.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecMajorBaselineRefusalCode {
    /// The new major's release is released already: its history is final.
    ReleaseReleased,
    /// The new release is not of kind `major`.
    NotMajor,
    /// The previous major's last release is not released.
    PreviousNotReleased,
    /// The previous major's last release has no tag.
    PreviousNoTag,
    /// A revision entry to be dropped is not reachable at the previous
    /// major's tag (or names no revision): the whole write is refused.
    UnreachableRevision,
}

impl SpecMajorBaselineRefusalCode {
    /// The portable name.
    pub fn name(&self) -> &'static str {
        match self {
            SpecMajorBaselineRefusalCode::ReleaseReleased => "releaseReleased",
            SpecMajorBaselineRefusalCode::NotMajor => "notMajor",
            SpecMajorBaselineRefusalCode::PreviousNotReleased => "previousNotReleased",
            SpecMajorBaselineRefusalCode::PreviousNoTag => "previousNoTag",
            SpecMajorBaselineRefusalCode::UnreachableRevision => "unreachableRevision",
        }
    }
}

/// A refused baseline: nothing is written.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecMajorBaselineRefusal {
    pub code: SpecMajorBaselineRefusalCode,
    pub message: String,
    /// What it concerns, when one thing: a version (or the tag).
    pub concerns: Option<String>,
    /// With `unreachableRevision`: every entry that is not reachable.
    pub entries: Vec<SpecDroppedRevision>,
}

impl SpecMajorBaselineRefusal {
    fn new(code: SpecMajorBaselineRefusalCode, message: String, concerns: &str) -> Self {
        SpecMajorBaselineRefusal {
            code,
            message,
            concerns: Some(concerns.to_string()),
            entries: Vec::new(),
        }
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("code", js(self.code.name())),
            ("concerns", opt(&self.concerns)),
            ("message", js(&self.message)),
            (
                "entries",
                Json::Array(self.entries.iter().map(|e| e.to_json()).collect()),
            ),
        ])
    }
}

impl std::fmt::Display for SpecMajorBaselineRefusal {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}: {}", self.code.name(), self.message)
    }
}

/// A revision entry the baseline drops.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecDroppedRevision {
    /// The document's name (its file name).
    pub document: String,
    pub path: String,
    pub id: String,
    pub version: Option<String>,
    pub date: Option<String>,
    pub change_id: Option<String>,
    /// Whether its revision is reachable at the previous major's tag.
    pub reachable: bool,
}

impl SpecDroppedRevision {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("document", js(&self.document)),
            ("path", js(&self.path)),
            ("id", js(&self.id)),
            ("version", opt(&self.version)),
            ("date", opt(&self.date)),
            ("changeId", opt(&self.change_id)),
            ("reachable", Json::Bool(self.reachable)),
        ])
    }
}

/// What [`major_baseline`] does to one document.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecBaselineStatus {
    /// The baseline entry written, the previous entries dropped.
    Written,
    /// The document has the baseline entry of this major already.
    Unchanged,
    /// The document's root has no revision history.
    NoRevisionHistory,
}

impl SpecBaselineStatus {
    /// The portable name.
    pub fn name(&self) -> &'static str {
        match self {
            SpecBaselineStatus::Written => "written",
            SpecBaselineStatus::Unchanged => "unchanged",
            SpecBaselineStatus::NoRevisionHistory => "noRevisionHistory",
        }
    }
}

/// The baseline of one document.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecBaselineDocument {
    pub name: String,
    pub status: SpecBaselineStatus,
    /// The revision list's path, `None` without one.
    pub list: Option<String>,
    /// The baseline entry's path after the write (or as found).
    pub entry: Option<String>,
    /// The entry's author.
    pub author: Option<String>,
    /// The entries dropped.
    pub dropped: Vec<SpecDroppedRevision>,
}

impl SpecBaselineDocument {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("name", js(&self.name)),
            ("status", js(self.status.name())),
            ("list", opt(&self.list)),
            ("entry", opt(&self.entry)),
            ("author", opt(&self.author)),
            (
                "dropped",
                Json::Array(self.dropped.iter().map(|d| d.to_json()).collect()),
            ),
        ])
    }
}

/// What [`major_baseline`] answers.
#[derive(Debug, Clone)]
pub struct SpecMajorBaseline {
    /// The new major.
    pub major: i64,
    /// The new release's version.
    pub release: String,
    /// The previous major's last release's version.
    pub previous: String,
    /// The previous major's tag.
    pub tag: String,
    /// The reference to the previous major's delivery record.
    pub delivery_record: String,
    pub entry_id: String,
    pub version: String,
    pub date: String,
    pub summary: String,
    pub change_id: String,
    /// Per document, in name order.
    pub documents: Vec<SpecBaselineDocument>,
    /// The documents written, by name (only those with status `written`).
    pub written: BTreeMap<String, SpecDocument>,
}

impl SpecMajorBaseline {
    /// The entries dropped, over every document.
    pub fn dropped_count(&self) -> usize {
        self.documents.iter().map(|d| d.dropped.len()).sum()
    }

    /// The canonical JSON form (the documents' values are not part of it).
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("major", Json::Int(self.major)),
            ("release", js(&self.release)),
            ("previous", js(&self.previous)),
            ("tag", js(&self.tag)),
            ("deliveryRecord", js(&self.delivery_record)),
            (
                "entry",
                obj(vec![
                    ("id", js(&self.entry_id)),
                    ("version", js(&self.version)),
                    ("date", js(&self.date)),
                    ("summary", js(&self.summary)),
                    ("changeId", js(&self.change_id)),
                ]),
            ),
            (
                "documents",
                Json::Array(self.documents.iter().map(|d| d.to_json()).collect()),
            ),
        ])
    }
}

/// The major of `version` (its first number), `None` when it has none.
pub fn release_major_of(version: Option<&str>) -> Option<i64> {
    let v = version.unwrap_or("").trim_start();
    let digits: String = v.chars().take_while(|c| c.is_ascii_digit()).collect();
    if digits.is_empty() {
        return None;
    }
    digits.parse().ok()
}

fn root_of<'m>(model: &'m SpecModel, doc: &SpecDocument) -> Option<&'m SpecRoot> {
    doc.root_to_export(model, None).ok()
}

/// The path of the revision list (`RVENT` entries) of `doc`'s root, `None`
/// when the root has none.
pub fn revision_list_path(model: &SpecModel, doc: &SpecDocument) -> Option<String> {
    let root = root_of(model, doc)?;
    let refl = SpecReflection::new(model);
    for p in spec_section_positions(&refl, &root.type_) {
        let member = match (p.is_member, p.member) {
            (true, Some(m)) if m.kind == "list" => m,
            _ => continue,
        };
        if p.path.contains("-*") {
            continue;
        }
        if refl
            .class_named(&member.element_type)
            .map(|c| c.section_id.as_str())
            != Some("RVENT")
        {
            continue;
        }
        return Some(p.path);
    }
    None
}

/// The path of the document header (`DOCHD`) of the root, `None` without.
fn header_path(model: &SpecModel, root: &SpecRoot) -> Option<String> {
    let refl = SpecReflection::new(model);
    for p in spec_section_positions(&refl, &root.type_) {
        if p.is_member || p.path.contains("-*") {
            continue;
        }
        if refl
            .class_named(&p.class_name)
            .map(|c| c.section_id.as_str())
            == Some("DOCHD")
        {
            return Some(p.path);
        }
    }
    None
}

/// `s` split as `^(.*)-(\d+)$`: the stem and the number.
fn numbered(s: &str) -> Option<(&str, &str)> {
    let dash = s.rfind('-')?;
    let n = &s[dash + 1..];
    if n.is_empty() || !n.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    Some((&s[..dash], n))
}

/// Whether `s` ends in `-LST-<digits>`.
fn ends_list_item(s: &str) -> bool {
    numbered(s).is_some_and(|(stem, _)| stem.ends_with("-LST"))
}

/// The id a list item is identified by: its stored id, else the positional
/// id its list's pattern gives (`<stem>-LST-<n>` → `<stem>-<n>`).
pub fn spec_item_id_of(doc: &SpecDocument, item_path: &str) -> String {
    if let Some(stored) = doc.item_section_id(item_path) {
        return stored.clone();
    }
    let last = item_path.rsplit('/').next().unwrap_or(item_path);
    let (list, n) = match numbered(last) {
        Some(x) => x,
        None => return last.to_string(),
    };
    let pattern = if list.ends_with("-LST") {
        format!("{}xxx", &list[..list.len() - 3])
    } else {
        String::new()
    };
    let position: usize = n.parse().unwrap_or(0);
    effective_list_item_section_id(None, &pattern, position, list)
}

fn copy_of(doc: &SpecDocument) -> SpecDocument {
    let mut copy = SpecDocument::new();
    copy.load_json(&doc.to_json());
    copy
}

fn non_empty(v: Option<&String>) -> Option<String> {
    v.filter(|s| !s.is_empty()).cloned()
}

/// The inputs of [`major_baseline`] beside the model and the documents.
pub struct SpecMajorBaselineInputs<'a> {
    /// The major's release.
    pub release: &'a SpecReleasePart,
    /// The last release of the previous major.
    pub previous: &'a SpecReleasePart,
    /// Whether a revision is reachable at the previous major's tag (the git
    /// check, the caller's).
    pub reachable: &'a dyn Fn(&str) -> bool,
    pub delivery_record: &'a str,
    pub date: &'a str,
    /// The entry's author; `None`: the newest dropped entry's.
    pub author: Option<&'a str>,
}

/// The baseline the major release starts with (`tom_specs_release_cycles.md`
/// §RCY-MAJ) over `documents` (by name, the release document included): see
/// the Dart reference `majorBaseline`. Refused (nothing written) when the
/// release is released or not of kind `major`, the previous release is not
/// released or has no tag, or an entry to be dropped is not reachable at the
/// tag. No change mark is written.
pub fn major_baseline(
    model: &SpecModel,
    documents: &BTreeMap<String, SpecDocument>,
    inputs: &SpecMajorBaselineInputs<'_>,
) -> Result<SpecMajorBaseline, SpecMajorBaselineRefusal> {
    use SpecMajorBaselineRefusalCode as C;
    let release = inputs.release;
    let previous = inputs.previous;
    let version = release.version.clone().unwrap_or_default();
    if release.status.as_deref() == Some("released") {
        return Err(SpecMajorBaselineRefusal::new(
            C::ReleaseReleased,
            format!("the release {} is released; its history is final", version),
            &version,
        ));
    }
    let major = release_major_of(Some(&version));
    let major = match major {
        Some(m) if release.kind.as_deref() == Some("major") => m,
        _ => {
            return Err(SpecMajorBaselineRefusal::new(
                C::NotMajor,
                format!(
                    "the release {} is of kind {}, not major: only a major starts clean",
                    version,
                    release.kind.as_deref().unwrap_or("(none)")
                ),
                &version,
            ))
        }
    };
    let prev = previous.version.clone().unwrap_or_default();
    if previous.status.as_deref() != Some("released") {
        return Err(SpecMajorBaselineRefusal::new(
            C::PreviousNotReleased,
            format!(
                "the previous release {} is {}, not released",
                prev,
                previous.status.as_deref().unwrap_or("without a status")
            ),
            &prev,
        ));
    }
    let tag = previous.tag.as_deref().unwrap_or("").trim().to_string();
    if tag.is_empty() {
        return Err(SpecMajorBaselineRefusal::new(
            C::PreviousNoTag,
            format!(
                "the previous release {} has no tag: the dropped entries are confirmed at it",
                prev
            ),
            &prev,
        ));
    }

    let entry_id = baseline_entry_id(major);
    let pm = release_major_of(Some(&prev))
        .map(|m| m.to_string())
        .unwrap_or_else(|| "?".to_string());
    let summary = format!(
        "Baseline of major {}: it starts from {} (tag {}). The delivery record of major {}: {}. \
         The revision entries of major {} are kept in git at {}.",
        major, prev, tag, pm, inputs.delivery_record, pm, tag
    );

    // What each document holds, and what would be dropped.
    struct Plan {
        list: Option<String>,
        dropped: Vec<SpecDroppedRevision>,
        done: bool,
    }
    let mut plans: Vec<(String, Plan)> = Vec::new();
    let mut unreachable: Vec<SpecDroppedRevision> = Vec::new();
    let mut reached: HashMap<String, bool> = HashMap::new();
    for (name, doc) in documents {
        let list = match revision_list_path(model, doc) {
            Some(l) => l,
            None => {
                plans.push((
                    name.clone(),
                    Plan {
                        list: None,
                        dropped: Vec::new(),
                        done: false,
                    },
                ));
                continue;
            }
        };
        let items = doc.list_items(&list);
        if items.iter().any(|i| spec_item_id_of(doc, i) == entry_id) {
            plans.push((
                name.clone(),
                Plan {
                    list: Some(list),
                    dropped: Vec::new(),
                    done: true,
                },
            ));
            continue;
        }
        let mut dropped = Vec::new();
        for item in &items {
            let field = |f: &str| non_empty(doc.form_field(&format!("{}/content", item), f));
            let change = field("changeId").map(|c| c.trim().to_string());
            let ok = match &change {
                Some(c) if !c.is_empty() => *reached
                    .entry(c.clone())
                    .or_insert_with(|| (inputs.reachable)(c)),
                _ => false,
            };
            let d = SpecDroppedRevision {
                document: name.clone(),
                path: item.clone(),
                id: spec_item_id_of(doc, item),
                version: field("version"),
                date: field("date"),
                change_id: change,
                reachable: ok,
            };
            if !ok {
                unreachable.push(d.clone());
            }
            dropped.push(d);
        }
        plans.push((
            name.clone(),
            Plan {
                list: Some(list),
                dropped,
                done: false,
            },
        ));
    }
    if !unreachable.is_empty() {
        let n = unreachable.len();
        let listed: Vec<String> = unreachable
            .iter()
            .map(|u| {
                format!(
                    "{} {} ({})",
                    u.document,
                    u.id,
                    u.change_id.as_deref().unwrap_or("no revision")
                )
            })
            .collect();
        return Err(SpecMajorBaselineRefusal {
            code: C::UnreachableRevision,
            message: format!(
                "{} revision entr{} not reachable at {}: {}",
                n,
                if n == 1 { "y is" } else { "ies are" },
                tag,
                listed.join(", ")
            ),
            concerns: Some(tag.clone()),
            entries: unreachable,
        });
    }

    // The write, on copies.
    let mut results = Vec::new();
    let mut written = BTreeMap::new();
    for (name, plan) in plans {
        let doc = &documents[&name];
        let list = match plan.list {
            None => {
                results.push(SpecBaselineDocument {
                    name,
                    status: SpecBaselineStatus::NoRevisionHistory,
                    list: None,
                    entry: None,
                    author: None,
                    dropped: Vec::new(),
                });
                continue;
            }
            Some(l) => l,
        };
        if plan.done {
            let entry = doc
                .list_items(&list)
                .into_iter()
                .find(|i| spec_item_id_of(doc, i) == entry_id);
            let author = entry
                .as_ref()
                .and_then(|e| doc.form_field(&format!("{}/content", e), "author"))
                .cloned();
            results.push(SpecBaselineDocument {
                name,
                status: SpecBaselineStatus::Unchanged,
                list: Some(list),
                entry,
                author,
                dropped: Vec::new(),
            });
            continue;
        }
        let mut copy = copy_of(doc);
        let newest = plan
            .dropped
            .last()
            .and_then(|d| copy.form_field(&format!("{}/content", d.path), "author"))
            .cloned();
        let given = inputs.author.unwrap_or("").trim();
        let by = if !given.is_empty() {
            given.to_string()
        } else if !newest.as_deref().unwrap_or("").trim().is_empty() {
            newest.as_deref().unwrap_or("").trim().to_string()
        } else {
            "release_master".to_string()
        };
        for d in &plan.dropped {
            copy.remove_list_item(&d.path);
        }
        let mut entry = match copy.add_list_item_with_section_id(&list, &entry_id) {
            Ok(e) => e,
            Err(_) => copy.add_list_item(&list),
        };
        for (f, v) in [
            ("version", version.as_str()),
            ("date", inputs.date),
            ("author", by.as_str()),
            ("summary", summary.as_str()),
            ("changeId", tag.as_str()),
        ] {
            copy.set_form_field(&format!("{}/content", entry), f, v);
        }
        let renamed = spec_renumber_lists(model, &mut copy, &HashMap::new());
        entry = spec_renamed_path(&renamed, &entry);
        let header = root_of(model, &copy).and_then(|r| header_path(model, r));
        if let Some(h) = header {
            let options = SpecDeriveOptions {
                marked: false,
                scope: Some(vec![h]),
                ..SpecDeriveOptions::default()
            };
            derive_fields(model, &mut copy, &options);
        }
        written.insert(name.clone(), copy);
        results.push(SpecBaselineDocument {
            name,
            status: SpecBaselineStatus::Written,
            list: Some(list),
            entry: Some(entry),
            author: Some(by),
            dropped: plan.dropped,
        });
    }
    Ok(SpecMajorBaseline {
        major,
        release: version.clone(),
        previous: prev,
        tag: tag.clone(),
        delivery_record: inputs.delivery_record.to_string(),
        entry_id,
        version,
        date: inputs.date.to_string(),
        summary,
        change_id: tag,
        documents: results,
        written,
    })
}

// ---------------------------------------------------------------------------
// The clarification merge
// ---------------------------------------------------------------------------

/// The `format` of a clarification worklist's data.
pub const CLARIFICATION_WORKLIST_FORMAT: &str = "clarification-worklist";

/// Its `formatVersion`.
pub const CLARIFICATION_WORKLIST_FORMAT_VERSION: i64 = 1;

/// One clarification: a criterion or example with an `origin`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecClarification {
    pub path: String,
    pub section_id: String,
    /// What it is: `criterion`, `example`, else its list's stem.
    pub kind: String,
    /// Its origin, `<version>:CHI-ITEM-<n>`.
    pub origin: String,
    /// Its form's values, by field (origin included), fields in name order.
    pub fields: Vec<(String, String)>,
    /// The tests mapped to it.
    pub tests: Vec<String>,
}

impl SpecClarification {
    /// The canonical JSON form, as the worklist holds it.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("sectionId", js(&self.section_id)),
            ("path", js(&self.path)),
            ("kind", js(&self.kind)),
            ("origin", js(&self.origin)),
            ("fields", pairs(&self.fields)),
            ("tests", jss(&self.tests)),
            ("decision", js("fold")),
            ("reason", js("")),
        ])
    }
}

/// An item that holds clarifications.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecClarificationItem {
    pub document: String,
    /// The item's path and section id (the root's segment for a facet
    /// directly under the root).
    pub path: String,
    pub section_id: String,
    pub headline: Option<String>,
    /// Its main text: its own form's values, or `content` for a text.
    pub main_text: Vec<(String, String)>,
    /// Its clarifications, in document order.
    pub clarifications: Vec<SpecClarification>,
    /// The clarifications that overlap (same item, same `when`), by section
    /// id; each group has two or more.
    pub overlaps: Vec<Vec<String>>,
}

impl SpecClarificationItem {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("document", js(&self.document)),
            ("path", js(&self.path)),
            ("sectionId", js(&self.section_id)),
            ("headline", opt(&self.headline)),
            ("mainText", pairs(&self.main_text)),
            (
                "clarifications",
                Json::Array(self.clarifications.iter().map(|c| c.to_json()).collect()),
            ),
            (
                "overlaps",
                Json::Array(self.overlaps.iter().map(|g| jss(g)).collect()),
            ),
        ])
    }
}

/// The worklist of the clarification merge.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecClarificationWorklist {
    /// The items, by document then document order.
    pub items: Vec<SpecClarificationItem>,
    /// The change item of the major the merge is written under, when named.
    pub change_item: Option<String>,
}

impl SpecClarificationWorklist {
    /// The clarifications over every item.
    pub fn clarification_count(&self) -> usize {
        self.items.iter().map(|i| i.clarifications.len()).sum()
    }

    /// The canonical JSON form: the worklist's data.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("format", js(CLARIFICATION_WORKLIST_FORMAT)),
            (
                "formatVersion",
                Json::Int(CLARIFICATION_WORKLIST_FORMAT_VERSION),
            ),
            ("changeItem", opt(&self.change_item)),
            (
                "items",
                Json::Array(self.items.iter().map(|i| i.to_json()).collect()),
            ),
        ])
    }
}

/// The test mapping a back-link index (`codespecs-backlinks`) gives: one
/// mapping per declaration citing section ids, named
/// `<package>/<file>#<name>`, its sections its `@DocSpec` tokens and the
/// tokens it cites.
pub fn test_mappings_of_backlinks(backlinks: &Json) -> Vec<SpecImpactTestMapping> {
    let mut out = Vec::new();
    let declarations = backlinks
        .get("declarations")
        .and_then(|d| d.as_array())
        .unwrap_or(&[]);
    for d in declarations {
        if !matches!(d, Json::Object(_)) {
            continue;
        }
        let mut sections: Vec<String> = Vec::new();
        for r in d.get("docSpec").and_then(|x| x.as_array()).unwrap_or(&[]) {
            if let Some(Json::Str(t)) = r.get("token") {
                sections.push(t.clone());
            }
        }
        for t in d.get("tokens").and_then(|x| x.as_array()).unwrap_or(&[]) {
            if let Json::Str(t) = t {
                if !sections.contains(t) {
                    sections.push(t.clone());
                }
            }
        }
        if sections.is_empty() {
            continue;
        }
        let part = |k: &str| text_or(d.get(k), "");
        out.push(SpecImpactTestMapping {
            test: format!("{}/{}#{}", part("package"), part("file"), part("name")),
            sections,
        });
    }
    out
}

fn maps(t: &SpecImpactTestMapping, path: &str, section_id: &str) -> bool {
    t.sections.iter().any(|s| {
        s == section_id || s == path || (s.starts_with(path) && s[path.len()..].starts_with('/'))
    })
}

/// The item a clarification at `item_path` belongs to: the nearest list item
/// above its list, else the root.
fn owner_of(item_path: &str) -> String {
    let segments: Vec<&str> = item_path.split('/').collect();
    let mut i = segments.len() as isize - 2;
    while i > 0 {
        if ends_list_item(segments[i as usize]) {
            return segments[..=i as usize].join("/");
        }
        i -= 1;
    }
    segments[0].to_string()
}

fn form_of(doc: &SpecDocument, form_path: &str) -> Vec<(String, String)> {
    let mut names = doc.form_field_names(form_path);
    names.sort();
    names
        .into_iter()
        .filter_map(|f| {
            let v = doc.form_field(form_path, &f)?.clone();
            if v.is_empty() {
                None
            } else {
                Some((f, v))
            }
        })
        .collect()
}

fn main_text_of(doc: &SpecDocument, item: &str) -> Vec<(String, String)> {
    let form = form_of(doc, &format!("{}/content", item));
    if !form.is_empty() {
        return form;
    }
    let text = doc
        .content(&format!("{}/content", item))
        .cloned()
        .unwrap_or_default();
    if text.is_empty() {
        Vec::new()
    } else {
        vec![("content".to_string(), text)]
    }
}

fn kind_of(clarification_path: &str) -> String {
    let last = clarification_path
        .rsplit('/')
        .next()
        .unwrap_or(clarification_path);
    let list = match numbered(last) {
        Some((stem, _)) if stem.ends_with("-LST") => &stem[..stem.len() - 4],
        _ => last,
    };
    let stem = list.split('-').next().unwrap_or("");
    match stem {
        "FACRIT" | "ACCRI" => "criterion".to_string(),
        "FAEXM" | "RULEX" => "example".to_string(),
        _ => stem.to_string(),
    }
}

/// Paths compared segment by segment, a list item's number numerically, so
/// `X-LST-10` follows `X-LST-9`.
pub(crate) fn by_document_order(a: &str, b: &str) -> Ordering {
    let x: Vec<&str> = a.split('/').collect();
    let y: Vec<&str> = b.split('/').collect();
    for i in 0..x.len().min(y.len()) {
        if x[i] == y[i] {
            continue;
        }
        if let (Some((sx, nx)), Some((sy, ny))) = (numbered(x[i]), numbered(y[i])) {
            if sx == sy {
                return compare_numbers(nx, ny);
            }
        }
        return x[i].cmp(y[i]);
    }
    x.len().cmp(&y.len())
}

fn compare_numbers(a: &str, b: &str) -> Ordering {
    let a = a.trim_start_matches('0');
    let b = b.trim_start_matches('0');
    a.len().cmp(&b.len()).then_with(|| a.cmp(b))
}

/// Every clarification of `doc`, by the item it belongs to (in first-seen
/// order), in document order.
fn clarifications_of(
    doc: &SpecDocument,
    tests: &[SpecImpactTestMapping],
) -> Vec<(String, Vec<SpecClarification>)> {
    let mut out: Vec<(String, Vec<SpecClarification>)> = Vec::new();
    let mut forms = doc.form_paths();
    forms.sort_by(|a, b| by_document_order(a, b));
    for form in forms {
        let item = match form.strip_suffix("/content") {
            Some(i) => i.to_string(),
            None => continue,
        };
        let origin = doc
            .form_field(&form, "origin")
            .map(|o| o.trim().to_string())
            .unwrap_or_default();
        if origin.is_empty() {
            continue;
        }
        if numbered(&item).is_none() {
            continue;
        }
        let id = spec_item_id_of(doc, &item);
        let c = SpecClarification {
            path: item.clone(),
            section_id: id.clone(),
            kind: kind_of(&item),
            origin,
            fields: form_of(doc, &form),
            tests: tests
                .iter()
                .filter(|t| maps(t, &item, &id))
                .map(|t| t.test.clone())
                .collect(),
        };
        let owner = owner_of(&item);
        match out.iter_mut().find(|(o, _)| *o == owner) {
            Some(slot) => slot.1.push(c),
            None => out.push((owner, vec![c])),
        }
    }
    out
}

/// The worklist of the clarification merge over `documents` (by name): per
/// item that holds clarifications, its path, section id, headline and main
/// text, each clarification with its section id, kind, `origin`, values and
/// the tests `tests` maps to it (by its section id or its path), and the
/// clarifications that overlap: same item, same non-empty `when`.
/// `change_item` names the change item of the major the merge is written
/// under.
pub fn clarification_worklist(
    documents: &BTreeMap<String, SpecDocument>,
    tests: &[SpecImpactTestMapping],
    change_item: Option<&str>,
) -> SpecClarificationWorklist {
    let mut items = Vec::new();
    for (name, doc) in documents {
        let mut by_item = clarifications_of(doc, tests);
        by_item.sort_by(|a, b| by_document_order(&a.0, &b.0));
        for (owner, cs) in by_item {
            let mut by_when: Vec<(String, Vec<String>)> = Vec::new();
            for c in &cs {
                let when = c
                    .fields
                    .iter()
                    .find(|(k, _)| k == "when")
                    .map(|(_, v)| v.trim().to_string())
                    .unwrap_or_default();
                if when.is_empty() {
                    continue;
                }
                match by_when.iter_mut().find(|(w, _)| *w == when) {
                    Some(slot) => slot.1.push(c.section_id.clone()),
                    None => by_when.push((when, vec![c.section_id.clone()])),
                }
            }
            let is_root = !owner.contains('/');
            items.push(SpecClarificationItem {
                document: name.clone(),
                section_id: if is_root {
                    owner.clone()
                } else {
                    spec_item_id_of(doc, &owner)
                },
                headline: doc.headline(&owner).cloned(),
                main_text: if is_root {
                    Vec::new()
                } else {
                    main_text_of(doc, &owner)
                },
                path: owner,
                clarifications: cs,
                overlaps: by_when
                    .into_iter()
                    .filter(|(_, g)| g.len() > 1)
                    .map(|(_, g)| g)
                    .collect(),
            });
        }
    }
    SpecClarificationWorklist {
        items,
        change_item: change_item.map(str::to_string),
    }
}

/// What [`check_clarifications`] finds.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecClarificationFindingCode {
    /// A test the worklist maps to a clarification is mapped to no existing
    /// section id any more.
    ClarificationTestUnmapped,
    /// A clarification is neither folded, combined into an overlapping one,
    /// nor listed as kept with a reason.
    ClarificationNotFolded,
}

impl SpecClarificationFindingCode {
    /// The portable name.
    pub fn name(&self) -> &'static str {
        match self {
            SpecClarificationFindingCode::ClarificationTestUnmapped => "clarificationTestUnmapped",
            SpecClarificationFindingCode::ClarificationNotFolded => "clarificationNotFolded",
        }
    }
}

/// One finding of [`check_clarifications`].
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecClarificationFinding {
    pub code: SpecClarificationFindingCode,
    pub document: String,
    pub section_id: String,
    /// The test, for `clarificationTestUnmapped`.
    pub test: Option<String>,
    pub message: String,
}

impl SpecClarificationFinding {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("code", js(self.code.name())),
            ("document", js(&self.document)),
            ("sectionId", js(&self.section_id)),
            ("test", opt(&self.test)),
            ("message", js(&self.message)),
        ])
    }
}

/// How one clarification of the worklist stands after the merge.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecClarificationOutcome {
    /// Its entry kept (section id and origin), its item's main text rewritten.
    Folded,
    /// Its entry gone into an overlapping clarification that is kept.
    Combined,
    /// Listed as kept, with a reason.
    Kept,
    /// None of these: a finding.
    NotFolded,
}

impl SpecClarificationOutcome {
    /// The portable name.
    pub fn name(&self) -> &'static str {
        match self {
            SpecClarificationOutcome::Folded => "folded",
            SpecClarificationOutcome::Combined => "combined",
            SpecClarificationOutcome::Kept => "kept",
            SpecClarificationOutcome::NotFolded => "notFolded",
        }
    }
}

/// What [`check_clarifications`] answers.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecClarificationCheck {
    /// Per clarification of the worklist (document, section id, outcome).
    pub outcomes: Vec<(String, String, SpecClarificationOutcome)>,
    /// The findings; the merge passes without any.
    pub findings: Vec<SpecClarificationFinding>,
}

impl SpecClarificationCheck {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            (
                "clarifications",
                Json::Array(
                    self.outcomes
                        .iter()
                        .map(|(d, id, o)| {
                            obj(vec![
                                ("document", js(d)),
                                ("sectionId", js(id)),
                                ("outcome", js(o.name())),
                            ])
                        })
                        .collect(),
                ),
            ),
            (
                "findings",
                Json::Array(self.findings.iter().map(|f| f.to_json()).collect()),
            ),
        ])
    }
}

/// Every list item of `doc` by its section id (the first, in path order).
fn items_by_id(doc: &SpecDocument) -> Vec<(String, String)> {
    let mut out: Vec<(String, String)> = Vec::new();
    let mut lists = doc.list_paths();
    lists.sort_by(|a, b| by_document_order(a, b));
    for list in lists {
        for item in doc.list_items(&list) {
            let id = spec_item_id_of(doc, &item);
            if !out.iter().any(|(i, _)| *i == id) {
                out.push((id, item));
            }
        }
    }
    out
}

/// The documents after the clarification merge against `worklist` (the
/// worklist's data as [`SpecClarificationWorklist::to_json`] wrote it and the
/// author edited it), with `tests` the test mapping as it is now: every test
/// mapped to a clarification must still resolve (`clarificationTestUnmapped`),
/// and every clarification must be folded, combined or kept with a reason
/// (`clarificationNotFolded` otherwise).
pub fn check_clarifications(
    documents: &BTreeMap<String, SpecDocument>,
    worklist: &Json,
    tests: &[SpecImpactTestMapping],
) -> SpecClarificationCheck {
    use SpecClarificationOutcome as O;
    let mut outcomes = Vec::new();
    let mut findings = Vec::new();
    let index: BTreeMap<&String, Vec<(String, String)>> =
        documents.iter().map(|(k, d)| (k, items_by_id(d))).collect();
    let resolves = |s: &str| {
        index.values().any(|m| {
            m.iter().any(|(id, p)| {
                id == s || p == s || (s.starts_with(p.as_str()) && s[p.len()..].starts_with('/'))
            })
        }) || documents.values().any(|d| d.has_values_under(s))
    };
    let empty: Vec<(String, String)> = Vec::new();

    for it in worklist
        .get("items")
        .and_then(|x| x.as_array())
        .unwrap_or(&[])
    {
        if !matches!(it, Json::Object(_)) {
            continue;
        }
        let name = text_or(it.get("document"), "");
        let doc = documents.get(&name);
        let ids = index.get(&name).unwrap_or(&empty);
        let id_path = |id: &str| ids.iter().find(|(i, _)| i == id).map(|(_, p)| p.clone());
        let item_id = text_or(it.get("sectionId"), "");
        let item_path = if item_id.contains('-') {
            id_path(&item_id)
        } else {
            Some(item_id.clone())
        };
        let before: Vec<(String, String)> = match it.get("mainText") {
            Some(Json::Object(m)) => m.iter().map(|(k, v)| (k.clone(), dart_text(v))).collect(),
            _ => Vec::new(),
        };
        let after = match (doc, &item_path) {
            (Some(d), Some(p)) if p.contains('/') => Some(main_text_of(d, p)),
            (Some(_), Some(_)) => Some(Vec::new()),
            _ => None,
        };
        let rewritten = after.as_ref().is_some_and(|after| {
            after.len() != before.len()
                || after.iter().any(|(k, v)| {
                    before.iter().find(|(bk, _)| bk == k).map(|(_, bv)| bv) != Some(v)
                })
        });
        let groups: Vec<Vec<String>> = it
            .get("overlaps")
            .and_then(|x| x.as_array())
            .unwrap_or(&[])
            .iter()
            .filter_map(|g| g.as_array().map(|g| g.iter().map(dart_text).collect()))
            .collect();
        let origin_at = |p: &str| {
            doc.and_then(|d| d.form_field(&format!("{}/content", p), "origin"))
                .map(|o| o.trim().to_string())
                .unwrap_or_default()
        };
        let present =
            |id: &str| doc.is_some() && id_path(id).is_some_and(|p| !origin_at(&p).is_empty());

        for c in it
            .get("clarifications")
            .and_then(|x| x.as_array())
            .unwrap_or(&[])
        {
            if !matches!(c, Json::Object(_)) {
                continue;
            }
            let id = text_or(c.get("sectionId"), "");
            let origin = text_or(c.get("origin"), "").trim().to_string();
            let decision = text_or(c.get("decision"), "fold").trim().to_string();
            let reason = text_or(c.get("reason"), "").trim().to_string();

            // The tests mapped to it.
            for t in c.get("tests").and_then(|x| x.as_array()).unwrap_or(&[]) {
                let t = dart_text(t);
                let mapping = tests.iter().find(|m| m.test == t);
                if mapping.is_none_or(|m| !m.sections.iter().any(|s| resolves(s))) {
                    let message = match mapping {
                        None => format!("the test {} of {} is mapped to nothing any more", t, id),
                        Some(m) => format!(
                            "the test {} of {} is mapped to {}, none of which the documents hold",
                            t,
                            id,
                            m.sections.join(", ")
                        ),
                    };
                    findings.push(SpecClarificationFinding {
                        code: SpecClarificationFindingCode::ClarificationTestUnmapped,
                        document: name.clone(),
                        section_id: id.clone(),
                        test: Some(t.clone()),
                        message,
                    });
                }
            }

            // Its outcome.
            let mut why: Option<String> = None;
            let outcome = if decision == "kept" {
                if reason.is_empty() {
                    why = Some(format!("{} is listed as kept without a reason", id));
                    O::NotFolded
                } else {
                    O::Kept
                }
            } else if let (Some(_), Some(p)) = (doc, id_path(&id)) {
                let now = origin_at(&p);
                if now != origin {
                    why = Some(format!(
                        "{} lost its origin {} (now {})",
                        id,
                        origin,
                        if now.is_empty() { "none" } else { &now }
                    ));
                    O::NotFolded
                } else if !rewritten {
                    why = Some(format!(
                        "the main text of {} is not rewritten around {}; fold it, or list it as \
                         kept with a reason",
                        item_id, id
                    ));
                    O::NotFolded
                } else {
                    O::Folded
                }
            } else if groups
                .iter()
                .any(|g| g.contains(&id) && g.iter().any(|x| present(x)))
            {
                O::Combined
            } else {
                why = Some(format!(
                    "{} is gone, and no overlapping clarification it was combined into is kept",
                    id
                ));
                O::NotFolded
            };
            outcomes.push((name.clone(), id.clone(), outcome));
            if let Some(why) = why {
                findings.push(SpecClarificationFinding {
                    code: SpecClarificationFindingCode::ClarificationNotFolded,
                    document: name.clone(),
                    section_id: id,
                    test: None,
                    message: why,
                });
            }
        }
    }
    SpecClarificationCheck { outcomes, findings }
}

// --- JSON helpers -------------------------------------------------------------

fn obj(kv: Vec<(&str, Json)>) -> Json {
    Json::Object(kv.into_iter().map(|(k, v)| (k.to_string(), v)).collect())
}

fn js(s: &str) -> Json {
    Json::Str(s.to_string())
}

fn jss(items: &[String]) -> Json {
    Json::Array(items.iter().map(|s| js(s)).collect())
}

fn opt(v: &Option<String>) -> Json {
    v.as_deref().map(js).unwrap_or(Json::Null)
}

fn pairs(kv: &[(String, String)]) -> Json {
    Json::Object(kv.iter().map(|(k, v)| (k.clone(), js(v))).collect())
}

/// `v` as Dart's `'${v ?? default}'` writes it.
fn text_or(v: Option<&Json>, default: &str) -> String {
    match v {
        None | Some(Json::Null) => default.to_string(),
        Some(v) => dart_text(v),
    }
}
