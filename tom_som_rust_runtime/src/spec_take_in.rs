//! `spec_take_in` — a take-in: another line's released release merged into a
//! release in work, as marked changes, up to the end of its Phase 3
//! (`tom_specs_release_cycles.md` §RCY-PAR-TAK): [`take_in`].
//!
//! Built on the three-way merge ([`merge_three_way`]): a value's section in
//! the released folder is found through the same paths canonical by section
//! id.

use std::collections::HashMap;

use crate::json::Json;
use crate::spec_change_marks::{
    spec_change_section_of_field, spec_release_of_prm, SpecChangeContext, SpecChangeWriter,
};
use crate::spec_document::SpecDocument;
use crate::spec_document_set::{sync_report, SpecDocumentSet};
use crate::spec_json_schema::SpecSchemaResolver;
use crate::spec_model::{SpecModel, SPEC_FIELD_KIND_FORM};
use crate::spec_paths::spec_parent_path;
use crate::spec_reflection::SpecReflection;
use crate::spec_release::{SpecReleasePart, SPEC_RELEASE_PRM_ROOT_SECTION_ID};
use crate::spec_release_folder::compare_release_versions;
use crate::spec_review_annotations::{release_clean_text, K_SPEC_HEADLINE_FIELD};
use crate::spec_review_merge::{class_field, is_text, is_under, CanonicalPaths};
use crate::spec_three_way_merge::{
    copy_document, merge_three_way, under_any, Side, SpecThreeWayOptions, SpecThreeWayReport,
};

/// Why [`take_in`] refuses.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecTakeInRefusalCode {
    /// The release is the initial development: it has no base, so nothing to
    /// take in against.
    NoBase,
    /// The release is past Phase 3: its results are replayed
    /// (`tomspecs :spec-replay`), not taken in.
    PastPhase3,
    /// The release taken in is not released.
    NotReleased,
    /// Results flow forward only: a patch or emergency into the minor in
    /// work of its line, the production line into the major in work.
    WrongDirection,
    /// The base given is not in the base chains of both releases.
    BaseMismatch,
    /// A document of the release does not hold a release (`PRM`), or the
    /// documents do not form a set.
    PrmInvalid,
}

impl SpecTakeInRefusalCode {
    /// The code's name, as the reference runtime writes it.
    pub fn name(self) -> &'static str {
        match self {
            SpecTakeInRefusalCode::NoBase => "noBase",
            SpecTakeInRefusalCode::PastPhase3 => "pastPhase3",
            SpecTakeInRefusalCode::NotReleased => "notReleased",
            SpecTakeInRefusalCode::WrongDirection => "wrongDirection",
            SpecTakeInRefusalCode::BaseMismatch => "baseMismatch",
            SpecTakeInRefusalCode::PrmInvalid => "prmInvalid",
        }
    }
}

/// A refused take-in: nothing is written.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecTakeInRefusal {
    /// Why.
    pub code: SpecTakeInRefusalCode,
    /// In words.
    pub message: String,
}

impl SpecTakeInRefusal {
    fn new(code: SpecTakeInRefusalCode, message: impl Into<String>) -> SpecTakeInRefusal {
        SpecTakeInRefusal {
            code,
            message: message.into(),
        }
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("code", js(self.code.name())),
            ("message", js(&self.message)),
        ])
    }
}

impl std::fmt::Display for SpecTakeInRefusal {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}: {}", self.code.name(), self.message)
    }
}

impl std::error::Error for SpecTakeInRefusal {}

/// One side of a take-in: its documents (one per root; fragments are the
/// caller's to assemble), by name, and its release document.
#[derive(Debug, Clone, Default)]
pub struct SpecTakeInSide {
    /// The documents, by name: one per root, the `PRM` aside.
    pub documents: Vec<(String, SpecDocument)>,
    /// The release document (`PRM`).
    pub prm: SpecDocument,
}

/// The further inputs of [`take_in`].
#[derive(Debug, Clone, Default)]
pub struct SpecTakeInOptions<'a> {
    /// The date the `PRM`'s `takenIn` entry records.
    pub date: String,
    /// The product's other release documents, the base chains are walked
    /// through.
    pub others: Vec<SpecDocument>,
    /// The release's impact set (its `written` and `reliedOn` rows), or
    /// `None`.
    pub impact: Option<Json>,
    /// The release's phase, or `None`.
    pub phase: Option<i64>,
    /// The review member the marks are attributed to, or `None`.
    pub author: Option<String>,
    /// The change time the marks record, or `None`.
    pub at: Option<String>,
    /// The resolver of the embedded members' schemas (`None`: the bundled
    /// copies).
    pub schemas: Option<&'a SpecSchemaResolver>,
}

/// A taken-in change written as release change marks.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecTakeInMark {
    /// The document's name.
    pub document: String,
    /// The value's path (an item: its path).
    pub path: String,
    /// The form field, `headline`, `codeSpec` or `units`; `None` for content
    /// or an item.
    pub field: Option<String>,
    /// `added`, `removed`, `changed` or `moved`.
    pub kind: String,
    /// The qualified items it is attributed to (`1.0.2:CHI-ITEM-1`); empty
    /// when the released folder names none for its section (written plain).
    pub items: Vec<String>,
}

impl SpecTakeInMark {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("document", js(&self.document)),
            ("path", js(&self.path)),
            ("field", self.field.as_deref().map(js).unwrap_or(Json::Null)),
            ("kind", js(&self.kind)),
            (
                "items",
                Json::Array(self.items.iter().map(|i| js(i)).collect()),
            ),
        ])
    }
}

/// A taken-in change that meets a section of the release's impact set.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecTakeInOverlap {
    /// The taken-in path.
    pub path: String,
    /// Its document root's section id.
    pub root: String,
    /// `written` or `reliedOn`: how the impact set lists the section.
    pub overlap: String,
    /// The impact set's section.
    pub section: String,
}

impl SpecTakeInOverlap {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("path", js(&self.path)),
            ("root", js(&self.root)),
            ("overlap", js(&self.overlap)),
            ("section", js(&self.section)),
        ])
    }
}

/// What [`take_in`] answers.
#[derive(Debug, Clone, Default)]
pub struct SpecTakeInResult {
    /// The version taken in.
    pub version: String,
    /// Whether the version was taken in already (nothing new; nothing
    /// written).
    pub already_taken_in: bool,
    /// The release's documents after the take-in, by name.
    pub documents: Vec<(String, SpecDocument)>,
    /// The `PRM` with the take-in recorded.
    pub prm: Option<SpecDocument>,
    /// The names of the documents the take-in changed.
    pub changed: Vec<String>,
    /// Per document, what the merge did.
    pub merges: Vec<(String, SpecThreeWayReport)>,
    /// The marks written.
    pub marks: Vec<SpecTakeInMark>,
    /// The document-set checks over the merged set ([`sync_report`]).
    pub checks: Option<Json>,
    /// Whether an impact set was given.
    pub impact_checked: bool,
    /// Every taken-in path (document, path).
    pub changed_paths: Vec<(String, String)>,
    /// The overlaps with the impact set.
    pub overlaps: Vec<SpecTakeInOverlap>,
}

impl SpecTakeInResult {
    /// The conflicts the take-in left, over every document.
    pub fn conflict_count(&self) -> usize {
        self.merges.iter().map(|(_, r)| r.conflicts.len()).sum()
    }

    /// The document named `name`, or `None`.
    pub fn document(&self, name: &str) -> Option<&SpecDocument> {
        self.documents
            .iter()
            .find(|(n, _)| n == name)
            .map(|(_, d)| d)
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("version", js(&self.version)),
            ("alreadyTakenIn", Json::Bool(self.already_taken_in)),
            (
                "changed",
                Json::Array(self.changed.iter().map(|c| js(c)).collect()),
            ),
            (
                "merges",
                Json::Object(
                    self.merges
                        .iter()
                        .map(|(k, v)| (k.clone(), v.to_json()))
                        .collect(),
                ),
            ),
            (
                "marks",
                Json::Array(self.marks.iter().map(|m| m.to_json()).collect()),
            ),
            ("conflicts", Json::Int(self.conflict_count() as i64)),
            ("checks", self.checks.clone().unwrap_or(Json::Null)),
            (
                "overlap",
                obj(vec![
                    ("impactChecked", Json::Bool(self.impact_checked)),
                    (
                        "changedPaths",
                        Json::Array(
                            self.changed_paths
                                .iter()
                                .map(|(d, p)| obj(vec![("document", js(d)), ("path", js(p))]))
                                .collect(),
                        ),
                    ),
                    (
                        "overlaps",
                        Json::Array(self.overlaps.iter().map(|o| o.to_json()).collect()),
                    ),
                ]),
            ),
        ])
    }
}

fn js(v: &str) -> Json {
    Json::Str(v.to_string())
}

fn obj(pairs: Vec<(&str, Json)>) -> Json {
    Json::Object(pairs.into_iter().map(|(k, v)| (k.to_string(), v)).collect())
}

fn text(v: &Option<String>) -> String {
    v.clone().unwrap_or_else(|| "null".to_string())
}

/// The release a `PRM` records, or a refusal naming `what`.
fn release_of_prm(
    model: &SpecModel,
    prm: &SpecDocument,
    what: &str,
) -> Result<SpecReleasePart, SpecTakeInRefusal> {
    match spec_release_of_prm(model, prm) {
        Ok(Some(r)) => Ok(r.release),
        _ => Err(SpecTakeInRefusal::new(
            SpecTakeInRefusalCode::PrmInvalid,
            format!("{} holds no release (PRM)", what),
        )),
    }
}

/// `(major, minor)` of a release version, or `None`.
fn major_minor(v: Option<&str>) -> Option<(u64, u64)> {
    let mut parts = v?.splitn(3, '.');
    let major = parts.next()?;
    let minor = parts.next()?;
    parts.next()?;
    let num = |s: &str| -> Option<u64> {
        (!s.is_empty() && s.chars().all(|c| c.is_ascii_digit()))
            .then(|| s.parse().ok())
            .flatten()
    };
    Some((num(major)?, num(minor)?))
}

/// Whether results may flow from release `from` into release `into`
/// (`tom_specs_release_cycles.md` §RCY-PAR-FWD): forward only — an earlier
/// patch or emergency of the same major into a minor in work, an emergency
/// of the same line into a patch in work, an earlier major's line into a
/// major in work.
pub fn take_in_flows_forward(from: &SpecReleasePart, into: &SpecReleasePart) -> bool {
    let (Some(f), Some(i)) = (
        major_minor(from.version.as_deref()),
        major_minor(into.version.as_deref()),
    ) else {
        return false;
    };
    if compare_release_versions(
        from.version.as_deref().unwrap_or(""),
        into.version.as_deref().unwrap_or(""),
    ) >= 0
    {
        return false;
    }
    let from_kind = from.kind.as_deref();
    match into.kind.as_deref() {
        Some("minor") => {
            f.0 == i.0 && (from_kind == Some("patch") || from_kind == Some("emergency"))
        }
        Some("patch") => f == i && from_kind == Some("emergency"),
        Some("major") => f.0 < i.0,
        _ => false,
    }
}

/// The list path of the item at `item` (`<list>-<n>`).
fn list_of_item(item: &str) -> String {
    match item.rfind('-') {
        Some(d) if d + 1 < item.len() && item[d + 1..].chars().all(|c| c.is_ascii_digit()) => {
            item[..d].to_string()
        }
        _ => item.to_string(),
    }
}

/// Whether `path` ends in `-<n>` (a list item).
fn is_item_path(path: &str) -> bool {
    list_of_item(path) != path
}

/// Whether `a` and `b` meet: one is the other, or lies under it — a list's
/// items (`<list>-<n>`) under the list.
fn meets(a: &str, b: &str) -> bool {
    fn under(x: &str, y: &str) -> bool {
        if x == y || x.starts_with(&format!("{}/", y)) {
            return true;
        }
        let Some(rest) = x.strip_prefix(y).and_then(|r| r.strip_prefix('-')) else {
            return false;
        };
        let digits = rest.chars().take_while(|c| c.is_ascii_digit()).count();
        digits > 0 && (rest.len() == digits || rest[digits..].starts_with('/'))
    }
    under(a, b) || under(b, a)
}

/// The path in a document (`canon`, `ids`) of the node at merged `path`.
fn path_in(
    merged: &CanonicalPaths,
    path: &str,
    canon: &CanonicalPaths,
    ids: &HashMap<String, String>,
) -> Option<String> {
    let c = merged.of(path);
    if let Some(direct) = canon.path_of(&c) {
        return Some(direct);
    }
    // `#([^/#]+)(/.*)?$`: the first `#` followed by an id that ends the
    // path or a segment.
    let b = c.as_bytes();
    let mut i = 0;
    while i < b.len() {
        if b[i] == b'#' {
            let mut j = i + 1;
            while j < b.len() && b[j] != b'/' && b[j] != b'#' {
                j += 1;
            }
            if j > i + 1 && (j == b.len() || b[j] == b'/') {
                let at = ids.get(&c[i + 1..j])?;
                let item = canon.path_of(at)?;
                return Some(format!("{}{}", item, &c[j..]));
            }
        }
        i += 1;
    }
    None
}

/// Takes the released release `from` into the release in work `release`,
/// against their common `base` (`tom_specs_release_cycles.md` §RCY-PAR-TAK):
///
/// 1. every document (per root, the `PRM` aside) is merged three-way
///    ([`merge_three_way`]), compared with the release's own change marks
///    accepted and keeping them, a value both changed differently keeping
///    the release's beside an `X-<n>` block;
/// 2. every change taken from `from` is written as release change marks
///    naming the qualified items of its section's heading change ids in
///    `from` (`1.0.2:CHI-ITEM-1`; an item `from` took in from a third
///    release keeps its own qualifier), and those items are added to the
///    heading change ids of its section; a section `from` names no item for
///    takes the nearest ancestor's, else the change is written plain;
/// 3. the `PRM`'s `takenIn` gets `{version, date, changeItems, how}`;
/// 4. the document-set checks ([`sync_report`]) run over the merged set;
/// 5. every taken-in path is set against the impact set — the overlap
///    report.
///
/// Refused ([`SpecTakeInRefusal`], nothing changed): `noBase`, `pastPhase3`,
/// `notReleased`, `wrongDirection`, `baseMismatch` (the base is not in both
/// base chains, walked through `others`), `prmInvalid`. A version taken in
/// already answers [`SpecTakeInResult::already_taken_in`].
pub fn take_in(
    model: &SpecModel,
    release: &SpecTakeInSide,
    from: &SpecTakeInSide,
    base: &SpecTakeInSide,
    options: &SpecTakeInOptions<'_>,
) -> Result<SpecTakeInResult, SpecTakeInRefusal> {
    use SpecTakeInRefusalCode as C;
    let rel = release_of_prm(model, &release.prm, "the release")?;
    let frm = release_of_prm(model, &from.prm, "the release taken in")?;
    let bas = release_of_prm(model, &base.prm, "the base")?;
    let version = frm.version.clone().unwrap_or_default();

    if rel.kind.as_deref() == Some("initial") {
        return Err(SpecTakeInRefusal::new(
            C::NoBase,
            "the initial development has no base release to take in against",
        ));
    }
    if let Some(phase) = options.phase.filter(|p| *p > 3) {
        return Err(SpecTakeInRefusal::new(
            C::PastPhase3,
            format!(
                "the release is in Phase {}, past Phase 3: replay {} with tomspecs :spec-replay \
                 instead",
                phase, version
            ),
        ));
    }
    if frm.status.as_deref() != Some("released") {
        return Err(SpecTakeInRefusal::new(
            C::NotReleased,
            format!(
                "{} is {}, not released",
                version,
                frm.status.as_deref().unwrap_or("without a status")
            ),
        ));
    }
    if !take_in_flows_forward(&frm, &rel) {
        return Err(SpecTakeInRefusal::new(
            C::WrongDirection,
            format!(
                "results flow forward only: {} {} does not flow into the {} {} (a patch or \
                 emergency into the minor of its major, the production line into the major)",
                text(&frm.kind),
                version,
                text(&rel.kind),
                text(&rel.version)
            ),
        ));
    }
    let mut by_version: HashMap<String, SpecReleasePart> = HashMap::new();
    let mut parts: Vec<SpecReleasePart> = Vec::new();
    for d in &options.others {
        parts.push(release_of_prm(model, d, "a release")?);
    }
    parts.extend([bas.clone(), frm.clone(), rel.clone()]);
    for p in parts {
        if let Some(v) = p.version.clone() {
            by_version.insert(v, p);
        }
    }
    let in_chain = |p: &SpecReleasePart| -> bool {
        let mut seen: Vec<String> = Vec::new();
        let mut b = p.base.clone();
        while let Some(v) = b.filter(|v| !v.is_empty() && !seen.contains(v)) {
            seen.push(v.clone());
            if Some(&v) == bas.version.as_ref() {
                return true;
            }
            b = by_version.get(&v).and_then(|x| x.base.clone());
        }
        false
    };
    if !in_chain(&rel) || !in_chain(&frm) {
        return Err(SpecTakeInRefusal::new(
            C::BaseMismatch,
            format!(
                "the base {} is not in the base chain of {}",
                text(&bas.version),
                if !in_chain(&rel) {
                    format!("the release {}", text(&rel.version))
                } else {
                    version.clone()
                }
            ),
        ));
    }
    if rel
        .taken_in
        .iter()
        .any(|t| t.version.as_deref() == Some(version.as_str()))
    {
        return Ok(SpecTakeInResult {
            version,
            already_taken_in: true,
            ..SpecTakeInResult::default()
        });
    }

    let refl = SpecReflection::new(model);
    let root_of = |d: &SpecDocument| -> String {
        model
            .roots
            .iter()
            .find(|r| d.has_values_under(&refl.root_segment(r)))
            .or(model.roots.first())
            .map(|r| r.type_.clone())
            .unwrap_or_default()
    };
    let by_root = |m: &[(String, SpecDocument)]| -> HashMap<String, (String, SpecDocument)> {
        m.iter()
            .map(|(k, v)| (root_of(v), (k.clone(), v.clone())))
            .collect()
    };
    let rb = by_root(&release.documents);
    let fb = by_root(&from.documents);
    let bb = by_root(&base.documents);

    let qualify = |item: &str| -> String {
        if item.contains(':') {
            item.to_string()
        } else {
            format!("{}:{}", version, item)
        }
    };
    let mut out: Vec<(String, SpecDocument)> = release.documents.clone();
    let mut changed: Vec<String> = Vec::new();
    let mut merges: Vec<(String, SpecThreeWayReport)> = Vec::new();
    let mut marks: Vec<SpecTakeInMark> = Vec::new();
    let mut paths: Vec<(String, String)> = Vec::new();
    let mut roots: Vec<String> = rb.keys().chain(fb.keys()).cloned().collect();
    roots.sort_by(|a, b| a.encode_utf16().cmp(b.encode_utf16()));
    roots.dedup();
    let empty = SpecDocument::new();
    let mut three_way = SpecThreeWayOptions::new(model);
    three_way.ours_label = "release".to_string();
    three_way.theirs_label = "take_in".to_string();
    three_way.view = Some(release_clean_text);
    three_way.conflict_keeps_ours = true;
    three_way.merge_change_ids = false;
    for root in &roots {
        let name = rb
            .get(root)
            .or_else(|| fb.get(root))
            .map(|x| x.0.clone())
            .unwrap_or_default();
        let ours = rb.get(root).map_or(&empty, |x| &x.1);
        let theirs = fb.get(root).map_or(&empty, |x| &x.1);
        let r = merge_three_way(
            bb.get(root).map_or(&empty, |x| &x.1),
            ours,
            theirs,
            &three_way,
        );
        let mut merged = r.merged;
        let report = r.report;
        let their_side = Side::new(theirs, &refl);
        let (their_canon, their_ids) = (&their_side.canon, &their_side.by_id);
        let our_side = Side::new(ours, &refl);
        let (ours_canon, ours_ids) = (&our_side.canon, &our_side.by_id);
        let mut merged_canon = CanonicalPaths::new(&merged, &refl);

        // The qualified items of the section at their `section` path, or its
        // nearest ancestor naming any.
        let items_at = |section: Option<String>| -> Vec<String> {
            let mut s = section;
            while let Some(cur) = s.filter(|x| !x.is_empty()) {
                if let Some(ids) = theirs.changes(&cur).filter(|x| !x.is_empty()) {
                    return ids.iter().map(|x| qualify(x)).collect();
                }
                let parent = if is_item_path(&cur) {
                    list_of_item(&cur)
                } else {
                    spec_parent_path(&cur)
                };
                if parent == cur {
                    break;
                }
                s = Some(parent);
            }
            Vec::new()
        };
        let writer = |items: &[String]| -> Option<SpecChangeWriter<'_>> {
            if items.is_empty() {
                return None;
            }
            Some(
                SpecChangeWriter::new(
                    SpecChangeContext {
                        change_items: items.to_vec(),
                        author: options.author.clone().unwrap_or_default(),
                        at: options.at.clone().unwrap_or_default(),
                    },
                    Some(model),
                    options.schemas,
                    None,
                )
                .unwrap_or_else(|e| panic!("the change writer of a take-in: {:?}", e)),
            )
        };

        // Items added from theirs: their heading change ids qualified.
        for a in report.added.iter().filter(|x| x.from == "theirs") {
            for p in merged.changes_paths() {
                if is_under(&p, &a.path) {
                    let q: Vec<String> = merged
                        .changes(&p)
                        .unwrap_or_default()
                        .iter()
                        .map(|x| qualify(x))
                        .collect();
                    merged.set_changes(&p, &q);
                }
            }
            let items = items_at(path_in(&merged_canon, &a.path, their_canon, their_ids));
            if let Some(w) = writer(&items) {
                w.record_change(&mut merged, &a.path);
            }
            marks.push(SpecTakeInMark {
                document: name.clone(),
                path: a.path.clone(),
                field: None,
                kind: "added".to_string(),
                items,
            });
            paths.push((name.clone(), a.path.clone()));
        }
        // Items removed or moved by theirs: recorded on the list or the item.
        for x in report.removed.iter().filter(|x| x.from == "theirs") {
            let list = list_of_item(&x.path);
            let items = items_at(Some(
                path_in(&merged_canon, &list, their_canon, their_ids)
                    .unwrap_or_else(|| list.clone()),
            ));
            let merged_ids = Side::new(&merged, &refl).by_id;
            let at = path_in(&merged_canon, &list, &merged_canon, &merged_ids)
                .unwrap_or_else(|| list.clone());
            if let Some(w) = writer(&items) {
                w.record_change(&mut merged, &at);
            }
            marks.push(SpecTakeInMark {
                document: name.clone(),
                path: x.path.clone(),
                field: None,
                kind: "removed".to_string(),
                items,
            });
            paths.push((name.clone(), x.path.clone()));
        }
        for x in report.moved.iter().filter(|x| x.from == "theirs") {
            let items = items_at(path_in(&merged_canon, &x.path, their_canon, their_ids));
            if let Some(w) = writer(&items) {
                w.record_change(&mut merged, &x.path);
            }
            marks.push(SpecTakeInMark {
                document: name.clone(),
                path: x.path.clone(),
                field: None,
                kind: "moved".to_string(),
                items,
            });
            paths.push((name.clone(), x.path.clone()));
        }
        merged_canon = CanonicalPaths::new(&merged, &refl);
        // Values taken from theirs: written as marks against the release's.
        let added: Vec<String> = report
            .added
            .iter()
            .filter(|a| a.from == "theirs")
            .map(|a| a.path.clone())
            .collect();
        for v in report.merged.iter().filter(|x| x.from == "theirs") {
            if under_any(&v.path, &added) {
                continue;
            }
            let field: Option<String> = match v.field.as_deref() {
                Some("headline") => Some(K_SPEC_HEADLINE_FIELD.to_string()),
                f => f.map(str::to_string),
            };
            let f = field.as_deref();
            let section = spec_change_section_of_field(&v.path, f);
            let items = items_at(path_in(&merged_canon, &section, their_canon, their_ids));
            marks.push(SpecTakeInMark {
                document: name.clone(),
                path: v.path.clone(),
                field: v.field.clone(),
                kind: v.kind.clone(),
                items: items.clone(),
            });
            paths.push((name.clone(), v.path.clone()));
            let Some(mut w) = writer(&items) else {
                continue;
            };
            if matches!(f, Some("codeSpec") | Some("units") | Some("changes")) {
                w.record_change(&mut merged, &section);
                continue;
            }
            let textual = f == Some(K_SPEC_HEADLINE_FIELD) || is_text(&refl, &v.path, f);
            if !textual {
                w.record_change(&mut merged, &section);
                continue;
            }
            let read = |d: &SpecDocument, p: Option<&str>| -> String {
                let Some(p) = p else {
                    return String::new();
                };
                match f {
                    Some(K_SPEC_HEADLINE_FIELD) => d.headline_or(p),
                    None => d.content_or(p),
                    Some(f) => d.form_field_or(p, f),
                }
            };
            let taken = read(&merged, Some(&v.path));
            let earlier = read(
                ours,
                path_in(&merged_canon, &v.path, ours_canon, ours_ids).as_deref(),
            );
            // Back to the release's value, then their value written over it.
            match f {
                Some(K_SPEC_HEADLINE_FIELD) => merged.set_headline(&v.path, &earlier),
                None => merged.set_content(&v.path, &earlier),
                Some(f) => merged.set_form_field(&v.path, f, &earlier),
            }
            w.set_value(&mut merged, &v.path, f, &taken)
                .unwrap_or_else(|e| panic!("a taken-in value at {}: {:?}", v.path, e));
        }
        merges.push((name.clone(), report));
        if merged.to_json() != ours.to_json() {
            match out.iter_mut().find(|(n, _)| *n == name) {
                Some(slot) => slot.1 = merged,
                None => out.push((name.clone(), merged)),
            }
            changed.push(name);
        }
    }

    // The take-in recorded in the PRM.
    let mut prm = copy_document(&release.prm);
    let kind_name = frm.kind.clone().unwrap_or_else(|| "release".to_string());
    let mut chars = kind_name.chars();
    let capitalised = match chars.next() {
        Some(c) => format!("{}{}", c.to_uppercase(), chars.as_str()),
        None => String::new(),
    };
    add_release_entry(
        model,
        &mut prm,
        "takenIn",
        &format!("{} {} taken in", capitalised, version),
        &[
            ("version", Some(version.clone())),
            ("date", Some(options.date.clone())),
            ("changeItems", items_of(&marks)),
            ("how", Some("tomspecs :spec-take-in".to_string())),
        ],
    );

    // The document-set checks over the merged set.
    let mut set_docs: Vec<(String, SpecDocument)> = out.clone();
    set_docs.push(("prm.tomspecs.yaml".to_string(), prm.clone()));
    let checks = match SpecDocumentSet::new(model, set_docs) {
        Ok(set) => sync_report(&set, None).to_json(),
        Err(e) => {
            return Err(SpecTakeInRefusal::new(
                C::PrmInvalid,
                format!("the merged documents do not form a set: {}", e),
            ))
        }
    };

    // The overlap with the impact set.
    let mut overlaps: Vec<SpecTakeInOverlap> = Vec::new();
    if let Some(impact) = &options.impact {
        for key in ["written", "reliedOn"] {
            let rows = match impact.get(key) {
                Some(Json::Array(rows)) => rows.clone(),
                _ => Vec::new(),
            };
            for row in rows {
                let Some(section) = row.get("path").and_then(|p| p.as_str()) else {
                    continue;
                };
                for (_, p) in &paths {
                    if meets(p, section) {
                        overlaps.push(SpecTakeInOverlap {
                            path: p.clone(),
                            root: p.split('/').next().unwrap_or("").to_string(),
                            overlap: key.to_string(),
                            section: section.to_string(),
                        });
                    }
                }
            }
        }
    }
    Ok(SpecTakeInResult {
        version,
        already_taken_in: false,
        documents: out,
        prm: Some(prm),
        changed,
        merges,
        marks,
        checks: Some(checks),
        impact_checked: options.impact.is_some(),
        changed_paths: paths,
        overlaps,
    })
}

/// The qualified items `marks` name, each once in the order they first
/// appear, comma-separated; `None` when they name none.
fn items_of(marks: &[SpecTakeInMark]) -> Option<String> {
    let mut items: Vec<&String> = Vec::new();
    for m in marks {
        for i in &m.items {
            if !items.contains(&i) {
                items.push(i);
            }
        }
    }
    (!items.is_empty()).then(|| {
        items
            .iter()
            .map(|s| s.as_str())
            .collect::<Vec<_>>()
            .join(", ")
    })
}

/// The path of the `PRM`'s release part list `member` (`takenIn`,
/// `replays`, `owedReplays`).
pub(crate) fn release_list(model: &SpecModel, member: &str) -> String {
    let refl = SpecReflection::new(model);
    let Some(root) = model
        .roots
        .iter()
        .find(|r| r.section_id == SPEC_RELEASE_PRM_ROOT_SECTION_ID)
    else {
        return format!("{}/release/{}", SPEC_RELEASE_PRM_ROOT_SECTION_ID, member);
    };
    let cls = refl.class_named(&root.type_);
    let release = cls.and_then(|c| c.field_named("release"));
    let rel_class = release.and_then(|f| refl.class_named(&f.type_));
    let list = rel_class.and_then(|c| c.field_named(member));
    [
        refl.root_segment(root),
        release.map_or("release".to_string(), |f| refl.field_segment(f)),
        list.map_or(member.to_string(), |f| refl.field_segment(f)),
    ]
    .join("/")
}

/// The form segment of an entry of the release part's list `member`.
pub(crate) fn release_entry_form(model: &SpecModel, member: &str) -> String {
    let refl = SpecReflection::new(model);
    let cls = model
        .roots
        .iter()
        .find(|r| r.section_id == SPEC_RELEASE_PRM_ROOT_SECTION_ID)
        .and_then(|r| refl.class_named(&r.type_));
    let rel_class = cls
        .and_then(|c| c.field_named("release"))
        .and_then(|f| refl.class_named(&f.type_));
    let entry = rel_class
        .and_then(|c| c.field_named(member))
        .and_then(|f| refl.class_named(&f.element_type));
    class_field(entry, "content", SPEC_FIELD_KIND_FORM)
        .map_or("content".to_string(), |f| refl.field_segment(f))
}

/// Adds an entry to the release part's list `member` of `prm`: its id the
/// next number of the list's pattern, its `headline`, its form `values` (a
/// `None` value left out). Answers the entry's path.
pub(crate) fn add_release_entry(
    model: &SpecModel,
    prm: &mut SpecDocument,
    member: &str,
    headline: &str,
    values: &[(&str, Option<String>)],
) -> String {
    let list_path = release_list(model, member);
    let pattern = SpecReflection::new(model)
        .resolve(&list_path)
        .and_then(|r| r.field)
        .map(|f| f.section_id_pattern)
        .filter(|p| !p.is_empty());
    let stem = match pattern {
        None => {
            let last = list_path.rsplit('/').next().unwrap_or("");
            last.strip_suffix("-LST").unwrap_or(last).to_string()
        }
        Some(p) => {
            let t = p.trim_end_matches('x');
            if t.len() < p.len() {
                t.strip_suffix('-').unwrap_or(t).to_string()
            } else {
                p
            }
        }
    };
    let items = prm.list_items(&list_path);
    let mut next = 1u64;
    for item in &items {
        let Some(id) = prm.item_section_id(item) else {
            continue;
        };
        let Some(n) = id
            .strip_prefix(&format!("{}-", stem))
            .filter(|n| !n.is_empty() && n.chars().all(|c| c.is_ascii_digit()))
            .and_then(|n| n.parse::<u64>().ok())
        else {
            continue;
        };
        if n >= next {
            next = n + 1;
        }
    }
    let count = items.len() as u64 + 1;
    if count > next {
        next = count;
    }
    let item = prm
        .add_list_item_with_section_id(&list_path, &format!("{}-{}", stem, next))
        .unwrap_or_else(|e| panic!("{}", e));
    prm.set_headline(&item, headline);
    let form = format!("{}/{}", item, release_entry_form(model, member));
    for (key, value) in values {
        if let Some(v) = value {
            prm.set_form_field(&form, key, v);
        }
    }
    item
}
