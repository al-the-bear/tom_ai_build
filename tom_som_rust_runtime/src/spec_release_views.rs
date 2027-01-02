//! Release views and traces — the port of the Dart reference's
//! `spec_release_views.dart`: what a release's documents say for that
//! release, its notes, and the trace from a change item to its sections (the
//! heading change ids, `tom_specs_release_cycles.md` §RCY-MRK-HDG), CodeSpecs
//! areas, code and tests.
//!
//! * [`release_view_features`] and [`release_view`]: the documents filtered
//!   by the features (`FPE`) the release delivers — the items of other
//!   features marked as later (or deferred) or left out.
//! * [`release_notes`]: the change set, what was delivered, and the summary
//!   of the base-to-release diff ([`SpecDiff`]).
//! * [`spec_trace`]: from a change item (or a section) to the sections whose
//!   heading change ids name it, the areas and IR documents they route to,
//!   the code citing them and the tests mapped to them, with the trace strip.
//!
//! All are pure: reading the folders, routing the sections and writing the
//! files are the caller's (`tomspecs :spec-release-view`,
//! `:spec-release-notes`, `:spec-trace`).

use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};

use crate::json::Json;
use crate::spec_change_items::parse_change_item;
use crate::spec_diff::{SpecDiff, SpecDiffChangeKind};
use crate::spec_document::{DocumentJson, ListJson, SpecDocument};
use crate::spec_document_set::SpecDocumentSet;
use crate::spec_impact_set::SpecImpactTestMapping;
use crate::spec_major_baseline::{spec_item_id_of, test_mappings_of_backlinks};
use crate::spec_release::{SpecChangeItem, SpecRelease};

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------

/// Whether `path` is `at` or below it; below a list are its items
/// (`<list>-<n>`) and what they hold.
fn at_or_below(path: &str, at: &str) -> bool {
    if path == at || path.starts_with(&format!("{}/", at)) {
        return true;
    }
    let Some(rest) = path.strip_prefix(&format!("{}-", at)) else {
        return false;
    };
    let digits = rest.bytes().take_while(|b| b.is_ascii_digit()).count();
    digits > 0 && (digits == rest.len() || rest.as_bytes()[digits] == b'/')
}

/// The change item statuses whose features a release does not deliver.
pub const RELEASE_VIEW_EXCLUDED_STATUSES: [&str; 2] = ["dropped", "moved"];

fn split(v: Option<&String>) -> Vec<String> {
    v.map(|s| s.as_str())
        .unwrap_or("")
        .split(',')
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_string)
        .collect()
}

/// Every list item of `doc` with its id, in path order.
fn items_of(doc: &SpecDocument) -> Vec<(String, String)> {
    let mut lists = doc.list_paths();
    lists.sort_by(|a, b| by_order(a, b));
    let mut out = Vec::new();
    for list in &lists {
        for item in doc.list_items(list) {
            let id = spec_item_id_of(doc, &item);
            out.push((item, id));
        }
    }
    out.sort_by(|a, b| by_order(&a.0, &b.0));
    out
}

/// `<stem>-<n>` split, or `None`.
fn numbered(seg: &str) -> Option<(&str, u64)> {
    let dash = seg.rfind('-')?;
    let digits = &seg[dash + 1..];
    if digits.is_empty() || !digits.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    Some((&seg[..dash], digits.parse().ok()?))
}

/// Paths compared segment by segment, a list item's number numerically.
fn by_order(a: &str, b: &str) -> std::cmp::Ordering {
    let x: Vec<&str> = a.split('/').collect();
    let y: Vec<&str> = b.split('/').collect();
    for i in 0..x.len().min(y.len()) {
        if x[i] == y[i] {
            continue;
        }
        if let (Some((sx, nx)), Some((sy, ny))) = (numbered(x[i]), numbered(y[i])) {
            if sx == sy {
                return nx.cmp(&ny);
            }
        }
        return x[i].cmp(y[i]);
    }
    x.len().cmp(&y.len())
}

// ---------------------------------------------------------------------------
// The release view
// ---------------------------------------------------------------------------

/// What the view does with an item of a feature the release does not deliver.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum SpecReleaseViewLater {
    /// Shown, its headline marked `(later)` or `(deferred)`.
    #[default]
    Marked,
    /// Left out.
    Omitted,
}

impl SpecReleaseViewLater {
    /// The name (`marked`, `omitted`).
    pub fn name(self) -> &'static str {
        match self {
            SpecReleaseViewLater::Marked => "marked",
            SpecReleaseViewLater::Omitted => "omitted",
        }
    }

    /// The value named `name`.
    pub fn by_name(name: &str) -> Option<SpecReleaseViewLater> {
        match name {
            "marked" => Some(SpecReleaseViewLater::Marked),
            "omitted" => Some(SpecReleaseViewLater::Omitted),
            _ => None,
        }
    }
}

/// How an item stands in the release view.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecReleaseViewState {
    /// It belongs to a feature the release delivers.
    Release,
    /// It belongs only to features of later stages.
    Later,
    /// It belongs only to features whose prioritization status is `Deferred`.
    Deferred,
}

impl SpecReleaseViewState {
    /// The name (`release`, `later`, `deferred`).
    pub fn name(self) -> &'static str {
        match self {
            SpecReleaseViewState::Release => "release",
            SpecReleaseViewState::Later => "later",
            SpecReleaseViewState::Deferred => "deferred",
        }
    }
}

fn jstr(v: &str) -> Json {
    Json::Str(v.to_string())
}

fn jopt(v: Option<&str>) -> Json {
    v.map(jstr).unwrap_or(Json::Null)
}

fn jstrs(v: &[String]) -> Json {
    Json::Array(v.iter().map(|s| jstr(s)).collect())
}

fn jobj(kv: Vec<(&str, Json)>) -> Json {
    Json::Object(kv.into_iter().map(|(k, v)| (k.to_string(), v)).collect())
}

/// One item the view judged: an item that belongs to features.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecReleaseViewItem {
    /// The document's name.
    pub document: String,
    /// The item's path.
    pub path: String,
    /// The item's id.
    pub id: String,
    /// The features it belongs to.
    pub features: Vec<String>,
    /// How it stands.
    pub state: SpecReleaseViewState,
}

impl SpecReleaseViewItem {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        jobj(vec![
            ("document", jstr(&self.document)),
            ("path", jstr(&self.path)),
            ("id", jstr(&self.id)),
            ("features", jstrs(&self.features)),
            ("state", jstr(self.state.name())),
        ])
    }
}

/// What [`release_view`] answers.
#[derive(Debug, Clone)]
pub struct SpecReleaseView {
    /// The features the release delivers, sorted.
    pub features: Vec<String>,
    /// The features deferred, sorted.
    pub deferred: Vec<String>,
    /// What is done with the others.
    pub later: SpecReleaseViewLater,
    /// The path the view is restricted to, when one.
    pub path: Option<String>,
    /// Every item judged, by document then path.
    pub items: Vec<SpecReleaseViewItem>,
    /// The filtered documents, by name.
    pub documents: BTreeMap<String, SpecDocument>,
}

impl SpecReleaseView {
    /// The canonical JSON form (the documents' values are not part of it).
    pub fn to_json(&self) -> Json {
        jobj(vec![
            ("features", jstrs(&self.features)),
            ("deferred", jstrs(&self.deferred)),
            ("later", jstr(self.later.name())),
            ("path", jopt(self.path.as_deref())),
            (
                "items",
                Json::Array(self.items.iter().map(|i| i.to_json()).collect()),
            ),
        ])
    }
}

/// The features `release` delivers: those its change items link (an item
/// `dropped` or `moved` delivers none), and for an initial development also
/// the features the stages it targets include (a stage's `includedFeatures`
/// in the release's Blueprint copy, the stages named by its items). `set`
/// is the document set `release` was read from.
pub fn release_view_features(release: &SpecRelease, set: &SpecDocumentSet<'_>) -> Vec<String> {
    let mut out: BTreeSet<String> = BTreeSet::new();
    let mut stages: HashSet<String> = HashSet::new();
    for i in &release.change_items {
        if RELEASE_VIEW_EXCLUDED_STATUSES.contains(&i.status.as_deref().unwrap_or("")) {
            continue;
        }
        out.extend(i.features.iter().cloned());
        stages.extend(i.stages.iter().cloned());
    }
    if release.release.kind.as_deref() == Some("initial") {
        if let Some(blueprint) = release.blueprint(set) {
            for (item, id) in items_of(blueprint) {
                if !stages.contains(&id) {
                    continue;
                }
                for form in blueprint.form_paths() {
                    if !at_or_below(&form, &item) {
                        continue;
                    }
                    out.extend(split(blueprint.form_field(&form, "includedFeatures")));
                }
            }
        }
    }
    out.into_iter().collect()
}

/// The features an item belongs to: its own id when it is an entry of the
/// feature register (`FPE-…-LST`), else the features its form names in
/// `featureId`.
fn features_of(doc: &SpecDocument, item: &str, id: &str) -> Vec<String> {
    let list = item.rsplit('/').next().unwrap_or("");
    if list.starts_with("FPE-") {
        return vec![id.to_string()];
    }
    split(doc.form_field(&format!("{}/content", item), "featureId"))
}

/// The deferred features of `documents`: entries of the feature register
/// holding `prioritizationStatus: Deferred` at or below their path.
fn deferred_features(documents: &BTreeMap<String, SpecDocument>) -> BTreeSet<String> {
    let mut out = BTreeSet::new();
    for (_, doc) in documents {
        for (item, id) in items_of(doc) {
            if !item.rsplit('/').next().unwrap_or("").starts_with("FPE-") {
                continue;
            }
            for form in doc.form_paths() {
                if at_or_below(&form, &item)
                    && doc
                        .form_field(&form, "prioritizationStatus")
                        .map(|s| s.trim())
                        == Some("Deferred")
                {
                    out.insert(id.clone());
                }
            }
        }
    }
    out
}

/// `doc` cut to the values at or below `path` (and the lists on the way,
/// holding only the item on it).
fn restrict(doc: &SpecDocument, path: &str) -> SpecDocument {
    let json = doc.to_json();
    let keep = |k: &String| at_or_below(k, path);
    let mut out = DocumentJson {
        content: json.content.into_iter().filter(|(k, _)| keep(k)).collect(),
        forms: json.forms.into_iter().filter(|(k, _)| keep(k)).collect(),
        lists: Default::default(),
        headlines: json
            .headlines
            .into_iter()
            .filter(|(k, _)| keep(k))
            .collect(),
        code_specs: json
            .code_specs
            .into_iter()
            .filter(|(k, _)| keep(k))
            .collect(),
        units: json.units.into_iter().filter(|(k, _)| keep(k)).collect(),
        changes: json.changes.into_iter().filter(|(k, _)| keep(k)).collect(),
    };
    for (key, spec) in json.lists {
        if keep(&key) {
            out.lists.insert(key, spec);
        } else if path.starts_with(&format!("{}-", key)) {
            let items: Vec<String> = spec
                .items
                .iter()
                .filter(|i| at_or_below(path, i))
                .cloned()
                .collect();
            if items.is_empty() {
                continue;
            }
            let ids = spec
                .ids
                .iter()
                .filter(|(k, _)| items.contains(k))
                .map(|(k, v)| (k.clone(), v.clone()))
                .collect();
            out.lists.insert(
                key,
                ListJson {
                    seq: spec.seq,
                    items,
                    ids,
                },
            );
        }
    }
    let mut d = SpecDocument::new();
    d.load_json(&out);
    d
}

/// The view of `documents` (by name) for a release delivering `features`:
/// every item that belongs to features (an entry of the feature register, or
/// an item naming one in `featureId`) is judged — `release` when one of its
/// features is delivered, else `deferred` when all of them are deferred,
/// else `later`. With [`SpecReleaseViewLater::Marked`] a later or deferred
/// item keeps its place and its headline gets ` (later)` / ` (deferred)`;
/// with `Omitted` it is removed. `path` restricts the view to that subtree (a
/// document whose values hold none of it is left out). The documents given
/// are not changed.
pub fn release_view(
    documents: &BTreeMap<String, SpecDocument>,
    features: &[String],
    later: SpecReleaseViewLater,
    path: Option<&str>,
) -> SpecReleaseView {
    let delivered: BTreeSet<String> = features.iter().cloned().collect();
    let deferred = deferred_features(documents);
    let mut items = Vec::new();
    let mut out: BTreeMap<String, SpecDocument> = BTreeMap::new();
    for (name, original) in documents {
        let mut doc = SpecDocument::new();
        doc.load_json(&original.to_json());
        if let Some(p) = path {
            if !doc.has_values_under(p) {
                continue;
            }
            doc = restrict(&doc, p);
        }
        let mut judged: Vec<(String, SpecReleaseViewState)> = Vec::new();
        for (item, id) in items_of(&doc) {
            let fs = features_of(&doc, &item, &id);
            if fs.is_empty() {
                continue;
            }
            let state = if fs.iter().any(|f| delivered.contains(f)) {
                SpecReleaseViewState::Release
            } else if fs.iter().all(|f| deferred.contains(f)) {
                SpecReleaseViewState::Deferred
            } else {
                SpecReleaseViewState::Later
            };
            items.push(SpecReleaseViewItem {
                document: name.clone(),
                path: item.clone(),
                id,
                features: fs,
                state,
            });
            judged.push((item, state));
        }
        // Deepest first, so a removed outer item does not take an inner
        // one's path with it before it is judged.
        for (item, state) in judged.iter().rev() {
            if *state == SpecReleaseViewState::Release {
                continue;
            }
            if later == SpecReleaseViewLater::Omitted {
                if doc.list_items(&list_of(item)).contains(item) {
                    doc.remove_list_item(item);
                }
            } else {
                let h = doc.headline(item).cloned().unwrap_or_default();
                let base = if h.is_empty() {
                    spec_item_id_of(&doc, item)
                } else {
                    h
                };
                doc.set_headline(item, &format!("{} ({})", base, state.name()));
            }
        }
        out.insert(name.clone(), doc);
    }
    SpecReleaseView {
        features: delivered.into_iter().collect(),
        deferred: deferred.into_iter().collect(),
        later,
        path: path.map(str::to_string),
        items,
        documents: out,
    }
}

fn list_of(item: &str) -> String {
    match numbered(item) {
        Some((list, _)) => list.to_string(),
        None => item.to_string(),
    }
}

// ---------------------------------------------------------------------------
// The release notes
// ---------------------------------------------------------------------------

/// One change item of the notes.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecReleaseNoteItem {
    /// Its id.
    pub id: String,
    /// Its title, as written.
    pub title: Option<String>,
    /// Its category, as written.
    pub category: Option<String>,
    /// Its status, as written.
    pub status: Option<String>,
    /// Whether the delivery record says it was delivered; `None` when the
    /// release is not released.
    pub delivered: Option<bool>,
}

impl SpecReleaseNoteItem {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        jobj(vec![
            ("id", jstr(&self.id)),
            ("title", jopt(self.title.as_deref())),
            ("category", jopt(self.category.as_deref())),
            ("status", jopt(self.status.as_deref())),
            (
                "delivered",
                self.delivered.map(Json::Bool).unwrap_or(Json::Null),
            ),
        ])
    }
}

/// One document of the diff summary.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecReleaseNoteDocument {
    /// The document.
    pub document: String,
    /// Its root.
    pub root: String,
    /// The changes counted by kind (`added`, `removed`, `moved`, `changed`).
    pub counts: Vec<(String, usize)>,
    /// The sections changed, in the diff's order, each once.
    pub sections: Vec<String>,
}

impl SpecReleaseNoteDocument {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        jobj(vec![
            ("document", jstr(&self.document)),
            ("root", jstr(&self.root)),
            (
                "counts",
                Json::Object(
                    self.counts
                        .iter()
                        .map(|(k, v)| (k.clone(), Json::Int(*v as i64)))
                        .collect(),
                ),
            ),
            ("sections", jstrs(&self.sections)),
        ])
    }
}

/// What [`release_notes`] answers.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecReleaseNotes {
    /// The release's product.
    pub product: Option<String>,
    /// Its version.
    pub version: Option<String>,
    /// Its kind.
    pub kind: Option<String>,
    /// Its status.
    pub status: Option<String>,
    /// Its base.
    pub base: Option<String>,
    /// The change set.
    pub items: Vec<SpecReleaseNoteItem>,
    /// Whether the release is released, so the delivery record counts.
    pub released: bool,
    /// The diff summary per document; `None` for an initial development.
    pub diff: Option<Vec<SpecReleaseNoteDocument>>,
}

impl SpecReleaseNotes {
    /// The items delivered.
    pub fn delivered(&self) -> Vec<&SpecReleaseNoteItem> {
        self.items
            .iter()
            .filter(|i| i.delivered == Some(true))
            .collect()
    }

    /// The items not delivered (released only).
    pub fn not_delivered(&self) -> Vec<&SpecReleaseNoteItem> {
        self.items
            .iter()
            .filter(|i| self.released && i.delivered != Some(true))
            .collect()
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        jobj(vec![
            ("product", jopt(self.product.as_deref())),
            ("version", jopt(self.version.as_deref())),
            ("kind", jopt(self.kind.as_deref())),
            ("status", jopt(self.status.as_deref())),
            ("base", jopt(self.base.as_deref())),
            ("released", Json::Bool(self.released)),
            (
                "items",
                Json::Array(self.items.iter().map(|i| i.to_json()).collect()),
            ),
            (
                "delivered",
                Json::Array(self.delivered().iter().map(|i| jstr(&i.id)).collect()),
            ),
            (
                "notDelivered",
                Json::Array(self.not_delivered().iter().map(|i| jstr(&i.id)).collect()),
            ),
            (
                "diff",
                match &self.diff {
                    None => Json::Null,
                    Some(d) => Json::Array(d.iter().map(|x| x.to_json()).collect()),
                },
            ),
        ])
    }
}

/// The notes of `release`: its change set (title, category, status); once
/// it is released, what its delivery record says was delivered and what
/// not; and, given `diff` (the base-to-release [`SpecDiff`]), per document
/// the changes counted by kind and the sections changed. An initial
/// development has no base: the notes list the change set only.
pub fn release_notes(release: &SpecRelease, diff: Option<&SpecDiff>) -> SpecReleaseNotes {
    let part = &release.release;
    let released = part.status.as_deref() == Some("released");
    let mut record: HashMap<String, Option<bool>> = HashMap::new();
    for d in &release.delivery_record.items {
        if let Some(ci) = &d.change_item {
            record.insert(ci.clone(), d.delivered);
        }
    }
    let items = release
        .change_items
        .iter()
        .map(|i| SpecReleaseNoteItem {
            id: i.id.clone(),
            title: i.title.clone(),
            category: i.category.clone(),
            status: i.status.clone(),
            delivered: if released {
                Some(record.get(&i.id).copied().flatten().unwrap_or(false))
            } else {
                None
            },
        })
        .collect();
    let diff = match diff {
        Some(diff) if part.kind.as_deref() != Some("initial") => Some(
            diff.documents
                .iter()
                .map(|d| {
                    let mut sections: Vec<String> = Vec::new();
                    for c in &d.changes {
                        if !sections.contains(&c.section) {
                            sections.push(c.section.clone());
                        }
                    }
                    SpecReleaseNoteDocument {
                        document: d.document.clone(),
                        root: d.root.clone(),
                        counts: SpecDiffChangeKind::ALL
                            .iter()
                            .map(|k| {
                                (
                                    k.name().to_string(),
                                    d.changes.iter().filter(|c| c.kind == *k).count(),
                                )
                            })
                            .collect(),
                        sections,
                    }
                })
                .collect(),
        ),
        _ => None,
    };
    SpecReleaseNotes {
        product: part.product.clone(),
        version: part.version.clone(),
        kind: part.kind.clone(),
        status: part.status.clone(),
        base: part.base.clone(),
        items,
        released,
        diff,
    }
}

// ---------------------------------------------------------------------------
// The trace
// ---------------------------------------------------------------------------

/// A state of the trace strip.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecTraceState {
    /// The column holds.
    Yes,
    /// It does not.
    No,
    /// The release is not at the phase that produces it.
    NotApplicable,
    /// The input it is read from was not given.
    NotAvailable,
}

impl SpecTraceState {
    /// The name (`yes`, `no`, `notApplicable`, `notAvailable`).
    pub fn name(self) -> &'static str {
        match self {
            SpecTraceState::Yes => "yes",
            SpecTraceState::No => "no",
            SpecTraceState::NotApplicable => "notApplicable",
            SpecTraceState::NotAvailable => "notAvailable",
        }
    }
}

/// One section's routing to a CodeSpecs area.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecTraceRoute {
    /// The path of the routed node.
    pub path: String,
    /// The area code.
    pub area: String,
    /// The area's IR document.
    pub ir_document: String,
}

impl SpecTraceRoute {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        jobj(vec![
            ("path", jstr(&self.path)),
            ("area", jstr(&self.area)),
            ("irDocument", jstr(&self.ir_document)),
        ])
    }
}

/// One extract entry as the trace reads it.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecTraceExtractEntry {
    /// The area code.
    pub area: String,
    /// The entry's path.
    pub path: String,
    /// Its section id.
    pub section_id: String,
}

/// One test of the release's last recorded run and its result.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecTraceRun {
    /// The test.
    pub test: String,
    /// Its result (`pass` or `fail`).
    pub result: String,
}

/// One section the trace reached.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecTraceSection {
    /// The document.
    pub document: String,
    /// The section's path.
    pub path: String,
    /// Its section id.
    pub section_id: String,
    /// Its headline, when stored.
    pub headline: Option<String>,
    /// The change items its heading names.
    pub change_items: Vec<String>,
}

impl SpecTraceSection {
    /// The canonical JSON form; `history` is the input of
    /// `:spec-section-history`.
    pub fn to_json(&self) -> Json {
        jobj(vec![
            ("document", jstr(&self.document)),
            ("path", jstr(&self.path)),
            ("sectionId", jstr(&self.section_id)),
            ("headline", jopt(self.headline.as_deref())),
            ("changeItems", jstrs(&self.change_items)),
            (
                "history",
                jobj(vec![
                    ("section", jstr(&self.path)),
                    ("document", jstr(&self.document)),
                ]),
            ),
        ])
    }
}

/// The columns of the trace strip, in order.
pub const TRACE_STRIP_COLUMNS: [&str; 5] =
    ["specified", "codeSpecs", "test", "implemented", "verified"];

/// What [`spec_trace`] answers.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecTrace {
    /// The change item traced.
    pub item: Option<String>,
    /// The section traced.
    pub section: Option<String>,
    /// The sections reached.
    pub sections: Vec<SpecTraceSection>,
    /// The items the sections name.
    pub items: Vec<String>,
    /// The areas and IR documents (`None`: routing not given).
    pub areas: Option<Vec<SpecTraceRoute>>,
    /// The extract entries' areas reached (`None`: extracts not given).
    pub extract_areas: Option<Vec<String>>,
    /// The code citing the sections (`None`: back-links not given).
    pub code: Option<Vec<String>>,
    /// The tests mapped to the sections (`None`: test map not given).
    pub tests: Option<Vec<String>>,
    /// The trace strip, in [`TRACE_STRIP_COLUMNS`] order.
    pub strip: Vec<(String, SpecTraceState)>,
}

impl SpecTrace {
    /// The canonical JSON form; a column whose input was not given is
    /// `notAvailable`.
    pub fn to_json(&self) -> Json {
        let na = || jstr("notAvailable");
        jobj(vec![
            ("item", jopt(self.item.as_deref())),
            ("section", jopt(self.section.as_deref())),
            (
                "sections",
                Json::Array(self.sections.iter().map(|s| s.to_json()).collect()),
            ),
            ("items", jstrs(&self.items)),
            (
                "areas",
                match &self.areas {
                    None => na(),
                    Some(a) => Json::Array(a.iter().map(|r| r.to_json()).collect()),
                },
            ),
            (
                "extractAreas",
                self.extract_areas.as_deref().map_or_else(na, jstrs),
            ),
            ("code", self.code.as_deref().map_or_else(na, jstrs)),
            ("tests", self.tests.as_deref().map_or_else(na, jstrs)),
            (
                "strip",
                Json::Object(
                    self.strip
                        .iter()
                        .map(|(k, v)| (k.clone(), jstr(v.name())))
                        .collect(),
                ),
            ),
        ])
    }
}

/// The inputs of [`spec_trace`] beside the documents and what is traced.
#[derive(Debug, Clone, Default)]
pub struct SpecTraceInputs<'a> {
    /// The release's change set.
    pub change_items: &'a [SpecChangeItem],
    /// The routes of the sections to CodeSpecs areas (`None`: not given).
    pub routes: Option<&'a [SpecTraceRoute]>,
    /// The extract entries (`None`: not given).
    pub extracts: Option<&'a [SpecTraceExtractEntry]>,
    /// The `codespecs-backlinks` index (`None`: not given).
    pub backlinks: Option<&'a Json>,
    /// The test map (`None`: not given).
    pub tests: Option<&'a [SpecImpactTestMapping]>,
    /// The release's last recorded run (`None`: not given).
    pub runs: Option<&'a [SpecTraceRun]>,
    /// The release's phase.
    pub phase: Option<i64>,
}

/// The trace of `item` (a change item, own or qualified) or of `section` (a
/// document path) over `documents` (by name) — exactly one of them: the
/// sections whose heading change ids name the item (from a section: the
/// section itself, its items being the change ids of its heading and the
/// headings below it), the areas the routes send them to, the extract
/// entries' areas, the code citing them (`codespecs-backlinks`), the tests
/// mapped to them, and the trace strip (`specified`, `codeSpecs`, `test`,
/// `implemented`, `verified`; a column whose input is not given is
/// `notAvailable`, a column of a later phase `notApplicable`). Errs when not
/// exactly one of `item` and `section` is given.
pub fn spec_trace(
    documents: &BTreeMap<String, SpecDocument>,
    item: Option<&str>,
    section: Option<&str>,
    inputs: &SpecTraceInputs<'_>,
) -> Result<SpecTrace, String> {
    if item.is_none() == section.is_none() {
        return Err("give either item or section".to_string());
    }
    let mut sections: Vec<SpecTraceSection> = Vec::new();
    let mut items: BTreeSet<String> = BTreeSet::new();
    for (name, doc) in documents {
        let mut paths = doc.changes_paths();
        paths.sort_by(|a, b| by_order(a, b));
        if let Some(item) = item {
            for p in &paths {
                let ids = doc.changes(p).unwrap_or_default();
                if !ids.iter().any(|i| i == item) {
                    continue;
                }
                sections.push(trace_section(doc, name, p, ids));
                items.insert(item.to_string());
            }
        } else if let Some(section) = section {
            if doc.has_values_under(section) || paths.iter().any(|p| at_or_below(p, section)) {
                let own = doc.changes(section).unwrap_or_default();
                sections.push(trace_section(doc, name, section, own));
                for p in &paths {
                    if at_or_below(p, section) {
                        items.extend(doc.changes(p).unwrap_or_default());
                    }
                }
            }
        }
    }
    let at: Vec<String> = sections.iter().map(|s| s.path.clone()).collect();
    let reached = |p: &str| at.iter().any(|a| at_or_below(p, a));

    // The ids at or below the sections: their own, their items', extracts'.
    let mut ids: HashSet<String> = sections.iter().map(|s| s.section_id.clone()).collect();
    for s in &sections {
        if let Some(doc) = documents.get(&s.document) {
            for (path, id) in items_of(doc) {
                if at_or_below(&path, &s.path) {
                    ids.insert(id);
                }
            }
        }
    }
    let entries: Option<Vec<&SpecTraceExtractEntry>> = inputs
        .extracts
        .map(|e| e.iter().filter(|x| reached(&x.path)).collect());
    if let Some(entries) = &entries {
        for e in entries {
            ids.insert(e.section_id.clone());
        }
    }

    let areas = inputs.routes.map(|routes| {
        let mut seen: HashSet<String> = HashSet::new();
        let mut out: Vec<SpecTraceRoute> = routes
            .iter()
            .filter(|r| reached(&r.path))
            .filter(|r| seen.insert(format!("{} {}", r.area, r.ir_document)))
            .cloned()
            .collect();
        out.sort_by(|a, b| a.area.cmp(&b.area));
        out
    });
    let extract_areas = entries.as_ref().map(|entries| {
        let set: BTreeSet<String> = entries.iter().map(|e| e.area.clone()).collect();
        set.into_iter().collect::<Vec<_>>()
    });
    let code: Option<Vec<String>> = inputs.backlinks.map(|b| {
        test_mappings_of_backlinks(b)
            .into_iter()
            .filter(|m| m.sections.iter().any(|s| ids.contains(s)))
            .map(|m| m.test)
            .collect()
    });
    let mapped: Option<Vec<String>> = inputs.tests.map(|tests| {
        tests
            .iter()
            .filter(|t| t.sections.iter().any(|s| ids.contains(s) || reached(s)))
            .map(|t| t.test.clone())
            .collect()
    });

    let yes_no = |b: bool| {
        if b {
            SpecTraceState::Yes
        } else {
            SpecTraceState::No
        }
    };
    let gated = |from: i64, given: bool, holds: bool| {
        if inputs.phase.is_some_and(|p| p < from) {
            SpecTraceState::NotApplicable
        } else if !given {
            SpecTraceState::NotAvailable
        } else {
            yes_no(holds)
        }
    };

    let own = item.and_then(parse_change_item);
    let change_item = match &own {
        Some(o) if o.version.is_empty() => inputs.change_items.iter().find(|i| i.id == o.id),
        _ => None,
    };
    let defect = change_item.is_some_and(|c| c.category.as_deref() == Some("fDefect"));
    let evidence = change_item
        .and_then(|c| c.defect.as_ref())
        .map(|d| d.evidence.as_slice())
        .unwrap_or(&[]);
    let red_green = defect
        && evidence
            .iter()
            .any(|e| e.side.as_deref() == Some("base") && e.result.as_deref() == Some("fail"))
        && evidence
            .iter()
            .any(|e| e.side.as_deref() == Some("release") && e.result.as_deref() == Some("pass"));
    let verified = || {
        if inputs.phase.is_some_and(|p| p < 6) {
            return SpecTraceState::NotApplicable;
        }
        if red_green {
            return SpecTraceState::Yes;
        }
        let (Some(runs), Some(mapped)) = (inputs.runs, &mapped) else {
            return if defect {
                SpecTraceState::No
            } else {
                SpecTraceState::NotAvailable
            };
        };
        if mapped.is_empty() {
            return SpecTraceState::No;
        }
        let mut result: HashMap<&str, &str> = HashMap::new();
        for r in runs {
            result.insert(&r.test, &r.result);
        }
        yes_no(
            mapped
                .iter()
                .all(|t| result.get(t.as_str()).copied() == Some("pass")),
        )
    };

    let strip = vec![
        ("specified".to_string(), yes_no(!sections.is_empty())),
        (
            "codeSpecs".to_string(),
            gated(
                4,
                entries.is_some(),
                entries.as_ref().is_some_and(|e| !e.is_empty()),
            ),
        ),
        (
            "test".to_string(),
            gated(
                5,
                mapped.is_some(),
                mapped.as_ref().is_some_and(|m| !m.is_empty()),
            ),
        ),
        (
            "implemented".to_string(),
            gated(
                6,
                code.is_some(),
                code.as_ref().is_some_and(|c| !c.is_empty()),
            ),
        ),
        ("verified".to_string(), verified()),
    ];
    Ok(SpecTrace {
        item: item.map(str::to_string),
        section: section.map(str::to_string),
        sections,
        items: items.into_iter().collect(),
        areas,
        extract_areas,
        code,
        tests: mapped,
        strip,
    })
}

fn trace_section(doc: &SpecDocument, name: &str, path: &str, ids: Vec<String>) -> SpecTraceSection {
    let last = path.rsplit('/').next().unwrap_or(path);
    let numbered_path = numbered(path).is_some();
    SpecTraceSection {
        document: name.to_string(),
        path: path.to_string(),
        section_id: if numbered_path {
            spec_item_id_of(doc, path)
        } else {
            last.to_string()
        },
        headline: doc.headline(path).cloned(),
        change_items: ids,
    }
}
