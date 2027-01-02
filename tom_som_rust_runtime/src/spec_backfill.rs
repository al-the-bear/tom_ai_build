//! `spec_backfill` — [`backfill`]: the accepted end state of the Phase 3
//! documents, carried into the Blueprint (DP-part-operations-2). A port of
//! `tom_som_dart_runtime/lib/src/spec_backfill.dart` (a `part of`
//! `spec_document_set.dart` there; and the TypeScript, JavaScript, Python, Go
//! and Java `spec_backfill` modules); it reads the comparison internals of
//! [`SpecSetCheck`].

use std::collections::{HashMap, HashSet};

use crate::json::Json;
use crate::spec_derive_fields::{
    derive_fields, spec_add_item, spec_get_value, spec_set_value, SpecDeriveOptions,
};
use crate::spec_document::SpecDocument;
use crate::spec_document_set::{
    pair_scope, set_jobj, set_jstr, SpecDocumentSet, SpecSetCheck, SpecSetFound, SpecSyncCode,
    SpecSyncFinding, SpecSyncHolder, SpecSyncPlace, SpecSyncResolution,
};
use crate::spec_links_validator::spec_link_ids;
use crate::spec_list_order::{spec_item_id, spec_renamed_path, spec_renumber_lists};
use crate::spec_model::SPEC_FIELD_KIND_LIST;
use crate::spec_place::spec_section_positions;
use crate::spec_review_annotations::spec_review_annotation_list;

/// Why [`backfill`] refuses a set.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum SpecBackfillErrorCode {
    /// A document holds an inline mark or an annotation block.
    SetHasMarks,
    /// The set has no Blueprint.
    NoBlueprint,
    /// The write path of a release in work refused the write
    /// ([`SpecBackfillOptions::changes`]).
    ChangeRefused,
}

impl SpecBackfillErrorCode {
    /// The code's name as the corpus writes it (`setHasMarks`,
    /// `noBlueprint`).
    pub fn name(self) -> &'static str {
        match self {
            SpecBackfillErrorCode::SetHasMarks => "setHasMarks",
            SpecBackfillErrorCode::NoBlueprint => "noBlueprint",
            SpecBackfillErrorCode::ChangeRefused => "changeRefused",
        }
    }
}

/// The kind of a [`SpecBackfillChange`].
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum SpecBackfillChangeKind {
    /// A value written or cleared.
    Value,
    /// An element added.
    ElementAdded,
    /// An element removed.
    ElementRemoved,
    /// The history entry.
    Revision,
    /// A derived place rewritten.
    Derived,
}

impl SpecBackfillChangeKind {
    /// The kind's name as the corpus writes it.
    pub fn name(self) -> &'static str {
        match self {
            SpecBackfillChangeKind::Value => "value",
            SpecBackfillChangeKind::ElementAdded => "elementAdded",
            SpecBackfillChangeKind::ElementRemoved => "elementRemoved",
            SpecBackfillChangeKind::Revision => "revision",
            SpecBackfillChangeKind::Derived => "derived",
        }
    }
}

/// Why [`backfill`] left a finding.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum SpecBackfillLeftReason {
    /// The Blueprint holds the value: the agent corrects the Phase 3
    /// document.
    HeldHere,
    /// Under `subset`, not carried in.
    MayBeAdded,
    /// The finding's own resolution (`agent`, `info`).
    Resolution(SpecSyncResolution),
}

impl SpecBackfillLeftReason {
    /// The reason's name as the corpus writes it (`heldHere`, `mayBeAdded`,
    /// or the resolution's name).
    pub fn name(self) -> &'static str {
        match self {
            SpecBackfillLeftReason::HeldHere => "heldHere",
            SpecBackfillLeftReason::MayBeAdded => "mayBeAdded",
            SpecBackfillLeftReason::Resolution(r) => r.name(),
        }
    }
}

/// Why [`backfill`] refuses a set.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecBackfillError {
    /// Why.
    pub code: SpecBackfillErrorCode,
    /// The places holding marks, in document order.
    pub places: Vec<SpecSyncPlace>,
    /// The prose for the reader.
    pub message: String,
}

impl SpecBackfillError {
    /// The canonical JSON form (no message).
    pub fn to_json(&self) -> Json {
        set_jobj(vec![
            ("code", set_jstr(self.code.name())),
            (
                "places",
                Json::Array(self.places.iter().map(SpecSyncPlace::to_json).collect()),
            ),
        ])
    }
}

impl std::fmt::Display for SpecBackfillError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "SpecBackfillError({}): {}",
            self.code.name(),
            self.message
        )
    }
}

impl std::error::Error for SpecBackfillError {}

/// One place [`backfill`] wrote in the Blueprint.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecBackfillChange {
    /// The pair the change belongs to; empty for the revision entry and the
    /// derived places written after it.
    pub pair: String,
    /// What was written.
    pub kind: SpecBackfillChangeKind,
    /// The value's path, or the element's.
    pub path: String,
    /// The form field (`K_SPEC_HEADLINE_FIELD` for a headline), `""` for
    /// content and elements.
    pub field: String,
    /// The value before (for an element, its id before).
    pub old_value: String,
    /// The value after (for an element, its id after).
    pub new_value: String,
}

impl SpecBackfillChange {
    fn new(pair: &str, kind: SpecBackfillChangeKind, path: &str) -> SpecBackfillChange {
        SpecBackfillChange {
            pair: pair.to_string(),
            kind,
            path: path.to_string(),
            field: String::new(),
            old_value: String::new(),
            new_value: String::new(),
        }
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        let mut out = vec![
            ("pair", set_jstr(&self.pair)),
            ("kind", set_jstr(self.kind.name())),
            ("path", set_jstr(&self.path)),
            ("old", set_jstr(&self.old_value)),
            ("new", set_jstr(&self.new_value)),
        ];
        if !self.field.is_empty() {
            out.push(("field", set_jstr(&self.field)));
        }
        set_jobj(out)
    }
}

/// A finding [`backfill`] left, with the reason.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecBackfillLeft {
    /// The finding.
    pub finding: SpecSyncFinding,
    /// Why it was left.
    pub reason: SpecBackfillLeftReason,
}

impl SpecBackfillLeft {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        set_jobj(vec![
            ("finding", self.finding.to_json()),
            ("reason", set_jstr(self.reason.name())),
        ])
    }
}

/// What [`backfill`] did.
#[derive(Debug, Clone)]
pub struct SpecBackfillResult {
    /// The Blueprint written: the set's own (as the set now holds it), or the
    /// copy a dry run wrote.
    pub blueprint: SpecDocument,
    /// Every place written, in the order written.
    pub changes: Vec<SpecBackfillChange>,
    /// Every finding in scope it did not resolve, with the reason.
    pub left: Vec<SpecBackfillLeft>,
    /// The list items the closing derivation renumbered, old path → new
    /// (empty: none). Not part of the JSON form.
    pub renamed: HashMap<String, String>,
}

impl SpecBackfillResult {
    /// The canonical JSON form (the Blueprint as its stores).
    pub fn to_json(&self) -> Json {
        set_jobj(vec![
            (
                "changes",
                Json::Array(
                    self.changes
                        .iter()
                        .map(SpecBackfillChange::to_json)
                        .collect(),
                ),
            ),
            (
                "left",
                Json::Array(self.left.iter().map(SpecBackfillLeft::to_json).collect()),
            ),
            ("blueprint", self.blueprint.to_json().to_json()),
        ])
    }
}

/// The options of [`backfill`].
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct SpecBackfillOptions {
    /// `Some`: keeps those pairs (by section id) only.
    pub pairs: Option<Vec<String>>,
    /// Non-empty: keeps the findings at or below this Blueprint path.
    pub path: String,
    /// Writes a copy of the Blueprint; the set's own is left alone.
    pub dry_run: bool,
    /// The revision entry's author, `""` for `backfill`.
    pub author: String,
    /// The revision entry's date, `""` for today (UTC).
    pub date: String,
    /// A release in work (SOM §11.9.3, *Release change marks*), or `None`:
    /// the run works on the release's view of the set, and what it writes
    /// into the Blueprint is written as release change marks of the
    /// context's items
    /// ([`SpecChangeWriter::adopt`](crate::SpecChangeWriter::adopt)).
    pub changes: Option<crate::spec_change_marks::SpecChangeContext>,
}

/// Carries the end state of the Phase 3 documents into the Blueprint, as
/// plain values (DP-part-operations-2): for every shared place whose holder is
/// the Phase 3 document, the holder's value — a differing or missing value
/// written, a value the Phase 3 document emptied cleared, an element only in
/// the Phase 3 document added (with its stored section id, after its nearest
/// preceding neighbour the Blueprint holds, or first), an element only in the
/// Blueprint removed (DP-part-operations-3).
///
/// It leaves `detailOnly` places, a `heldHere` place the documents disagree
/// on, an element that under `subset` may be added, and every finding across
/// two documents: each is listed in [`SpecBackfillResult::left`] with the
/// reason.
///
/// It refuses a set holding any inline mark or annotation block
/// ([`SpecBackfillError`], `setHasMarks`, the places named). It writes only
/// the Blueprint; when it changed anything it adds one entry to the
/// Blueprint's revision history (the `RVENT` list) naming the pairs, and
/// rewrites the Blueprint's derived places (`derive_fields`, plain). A second
/// run right after the first writes nothing.
///
/// The Phase 3 documents are compared as derived: each a copy with its
/// derived places derived and its `inverseOf` ends completed across the set
/// (an end whose other end another Phase 3 document holds gets the id that
/// end names), as the Blueprint, which holds both ends in one document,
/// derives them after the write. The documents themselves are not changed;
/// the links across two documents are still listed as left, read in the
/// documents as they are.
pub fn backfill(
    set: &mut SpecDocumentSet<'_>,
    options: &SpecBackfillOptions,
) -> Result<SpecBackfillResult, SpecBackfillError> {
    if let Some(context) = &options.changes {
        return backfill_in_release(set, options, context);
    }
    let scope = pair_scope(options.pairs.as_deref());
    let mut renamed: HashMap<String, String> = HashMap::new();
    let bp_name = set.name_of(&set.blueprint_root).ok_or(SpecBackfillError {
        code: SpecBackfillErrorCode::NoBlueprint,
        places: Vec::new(),
        message: "the set holds no Blueprint".to_string(),
    })?;
    let refl = set.refl();

    // No review in progress.
    let mut marked: Vec<SpecSyncPlace> = Vec::new();
    for name in set.names() {
        let doc = match set.get(&name) {
            Some(d) => d,
            None => continue,
        };
        let root_type = set.root_of(&name);
        let root = refl
            .model
            .roots
            .iter()
            .find(|r| r.type_ == root_type)
            .map(|r| refl.root_segment(r))
            .unwrap_or_default();
        let mut seen: HashSet<String> = HashSet::new();
        for a in spec_review_annotation_list(doc) {
            let field = a.field.clone().unwrap_or_default();
            if !seen.insert(format!("{}#{}", a.path, field)) {
                continue;
            }
            marked.push(SpecSyncPlace {
                document: Some(name.clone()),
                root: root.clone(),
                path: a.path.clone(),
                field,
                value: None,
                pending_marks: false,
            });
        }
    }
    if !marked.is_empty() {
        return Err(SpecBackfillError {
            code: SpecBackfillErrorCode::SetHasMarks,
            message: format!(
                "the set holds {} value(s) with inline marks or annotation blocks; backfill carries the end state of an accepted review, so decide them first",
                marked.len()
            ),
            places: marked,
        });
    }

    let mut target = SpecDocument::new();
    target.load_json(
        &set.get(&bp_name)
            .map(SpecDocument::to_json)
            .unwrap_or_default(),
    );
    let changes;
    let mut left = Vec::new();
    {
        // The Blueprint is compared with the Phase 3 documents as derived: the
        // Blueprint's own derivation, run after the write, would otherwise put
        // back what the comparison removed, and every run would undo the one
        // before.
        // The run's date: the revision entry's day, and the date every
        // derivation of the run writes into the ids it generates.
        let date = if options.date.is_empty() {
            spec_today()
        } else {
            options.date.clone()
        };
        let derived = derived_phase3(set, &bp_name, &date);
        let mut c = SpecSetCheck::new(&derived);
        let mut index = 0;
        for p in derived.pairs() {
            if scope.as_ref().is_none_or(|s| s.contains(&p.section_id)) {
                c.compare_pair(p, index);
            }
            index += 1;
        }
        c.compare_link_rows(scope.as_ref(), index);
        index += 1;
        // The links across two documents are the agent's; they are listed as
        // left, read in the documents as they are.
        let mut cross = SpecSetCheck::new(set);
        cross.cross_checks(scope.as_ref(), index);
        c.out.append(&mut cross.out);
        c.out.sort_by(|a, b| {
            a.order
                .cmp(&b.order)
                .then_with(|| a.key.cmp(&b.key))
                .then_with(|| a.finding.code.index().cmp(&b.finding.code.index()))
        });

        let in_scope = |f: &SpecSyncFinding| {
            options.path.is_empty()
                || f.blueprint.path == options.path
                || f.blueprint.path.starts_with(&format!("{}/", options.path))
        };

        // The Blueprint before the run: an id a derived list loses because the
        // run removed its row follows the rows; any other stays and is
        // reported.
        let mut baseline = SpecDocument::new();
        baseline.load_json(&target.to_json());
        let mut w = Backfiller {
            set: &derived,
            doc: &mut target,
            name: bp_name.clone(),
            changes: Vec::new(),
            pairs: HashSet::new(),
        };
        let mut apply: Vec<&SpecSetFound> = Vec::new();
        for o in &c.out {
            let f = &o.finding;
            if !in_scope(f) {
                continue;
            }
            if f.resolution == SpecSyncResolution::Backfill {
                apply.push(o);
                continue;
            }
            let reason = if f.holder == SpecSyncHolder::Blueprint {
                SpecBackfillLeftReason::HeldHere
            } else if f.code == SpecSyncCode::SharedElementMayBeAdded {
                SpecBackfillLeftReason::MayBeAdded
            } else {
                SpecBackfillLeftReason::Resolution(f.resolution)
            };
            left.push(SpecBackfillLeft {
                finding: f.clone(),
                reason,
            });
        }
        w.apply(&apply);
        if !w.changes.is_empty() {
            let author = if options.author.is_empty() {
                None
            } else {
                Some(options.author.as_str())
            };
            w.revision_entry(author, &date);
            // The rows were just levelled from the document that holds them:
            // no row is proposed for a derived reference list, and only the
            // ids whose rows the run removed leave it. The derivation stays
            // inside the pairs / path.
            let path = if options.path.is_empty() {
                None
            } else {
                Some(options.path.as_str())
            };
            let derived = derive_fields(
                set.model,
                w.doc,
                &SpecDeriveOptions {
                    at: date.clone(),
                    propose_unbacked_rows: false,
                    baseline: Some(baseline),
                    scope: backfill_scope(set, scope.as_ref(), path),
                    ..SpecDeriveOptions::default()
                },
            );
            // derive_fields ends with the lists numbered positionally: the
            // changes made before it name the paths the document holds now.
            w.rename_changes(&derived.renamed);
            renamed = derived.renamed.clone();
            for d in derived.changes {
                w.changes.push(SpecBackfillChange {
                    pair: String::new(),
                    kind: SpecBackfillChangeKind::Derived,
                    path: d.path,
                    field: d.field,
                    old_value: d.old_value,
                    new_value: d.new_value,
                });
            }
        }
        changes = w.changes;
    }
    if !options.dry_run {
        set.replace(&bp_name, target.clone());
    }
    Ok(SpecBackfillResult {
        blueprint: target,
        changes,
        left,
        renamed,
    })
}

/// [`backfill`] with [`SpecBackfillOptions::changes`]: the run works on the
/// release's view of the set, and what it writes into the Blueprint is
/// written as release change marks
/// ([`SpecChangeWriter::adopt`](crate::SpecChangeWriter::adopt)).
fn backfill_in_release(
    set: &mut SpecDocumentSet<'_>,
    options: &SpecBackfillOptions,
    context: &crate::spec_change_marks::SpecChangeContext,
) -> Result<SpecBackfillResult, SpecBackfillError> {
    let refused = |message: String| SpecBackfillError {
        code: SpecBackfillErrorCode::ChangeRefused,
        places: Vec::new(),
        message,
    };
    let model = set.model;
    let bp = set.name_of(&set.blueprint_root);
    let mut views =
        crate::spec_change_marks::spec_release_views_of(set).map_err(|e| refused(e.message))?;
    let plain = SpecBackfillOptions {
        changes: None,
        dry_run: false,
        ..options.clone()
    };
    let r = backfill(&mut views.views, &plain)?;
    let mut target = match &bp {
        Some(name) => set.get(name).cloned().unwrap_or_default(),
        None => SpecDocument::new(),
    };
    if !r.changes.is_empty() {
        if let Some(name) = &bp {
            let before = views.before(name).cloned().unwrap_or_default();
            let mut writer = crate::spec_change_marks::SpecChangeWriter::new(
                context.clone(),
                Some(model),
                None,
                None,
            )
            .map_err(|e| refused(e.to_string()))?;
            writer
                .adopt(&mut target, &r.blueprint, &before, &r.renamed)
                .map_err(|e| refused(e.to_string()))?;
        }
    }
    if let (false, Some(name)) = (options.dry_run, &bp) {
        set.replace(name, target.clone());
    }
    let mut out = SpecDocument::new();
    out.load_json(&target.to_json());
    Ok(SpecBackfillResult {
        blueprint: out,
        changes: r.changes,
        left: r.left,
        renamed: r.renamed,
    })
}

/// `set` with each Phase 3 document replaced by a derived copy
/// (`derive_fields`, plain) whose `inverseOf` ends are also completed across
/// the set: an end whose other end is held in another Phase 3 document gets
/// the id that end names, as the Blueprint, holding both ends in one
/// document, derives it. The documents of `set` are not changed; the
/// Blueprint is copied as it is. Derived on `day`, the run's date: a row a
/// derivation adds carries a generated id with its date code.
fn derived_phase3<'m>(set: &SpecDocumentSet<'m>, bp_name: &str, day: &str) -> SpecDocumentSet<'m> {
    let names = set.names();
    let documents: Vec<(String, SpecDocument)> = names
        .iter()
        .filter_map(|n| {
            set.get(n).map(|d| {
                let mut copy = SpecDocument::new();
                copy.load_json(&d.to_json());
                (n.clone(), copy)
            })
        })
        .collect();
    let mut derived =
        SpecDocumentSet::new(set.model, documents).expect("the set's own documents form a set");
    let derive = |derived: &mut SpecDocumentSet<'m>| {
        for n in &names {
            if n == bp_name {
                continue;
            }
            if let Some(doc) = derived.get_mut(n) {
                derive_fields(
                    set.model,
                    doc,
                    &SpecDeriveOptions {
                        at: day.to_string(),
                        ..SpecDeriveOptions::default()
                    },
                );
            }
        }
    };
    derive(&mut derived);
    // Each round adds the ids an end names back; a round that adds nothing
    // ends it. An added id can make a derivation inside its document, so each
    // round derives again. The rounds are bounded by the ids the set names.
    loop {
        let ends: Vec<SpecSyncPlace> = {
            let mut check = SpecSetCheck::new(&derived);
            check.cross_checks(None, 0);
            check
                .out
                .into_iter()
                .filter(|o| o.finding.code == SpecSyncCode::CrossInverseMissing)
                .map(|o| o.finding.detail)
                .collect()
        };
        let refl = derived.refl();
        let mut added = false;
        for d in ends {
            let document = match &d.document {
                Some(n) if n != bp_name && !d.field.is_empty() => n.clone(),
                _ => continue,
            };
            let value = match &d.value {
                Some(v) => v.clone(),
                None => continue,
            };
            // Written where the end resolves to its form field, as inside one
            // document; an end whose entry holds no such place is the agent's.
            let multiple = match refl.resolve(&d.path).and_then(|r| r.field).and_then(|f| {
                f.form_fields
                    .iter()
                    .find(|x| x.name == d.field)
                    .map(|x| x.multiple)
            }) {
                Some(m) => m,
                None => continue,
            };
            let doc = match derived.get_mut(&document) {
                Some(doc) => doc,
                None => continue,
            };
            let mut ids = spec_link_ids(&doc.form_field_or(&d.path, &d.field));
            if ids.contains(&value) {
                continue;
            }
            // A single-reference end already naming another id is not
            // written: a second id would break it.
            if !ids.is_empty() && !multiple {
                continue;
            }
            ids.push(value);
            doc.set_form_field(&d.path, &d.field, &ids.join(", "));
            added = true;
        }
        if !added {
            return derived;
        }
        derive(&mut derived);
    }
}

/// Today's date (UTC) as `YYYY-MM-DD`.
fn spec_today() -> String {
    let secs = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0);
    let (y, m, d) = crate::spec_section_id::civil_from_days(secs.div_euclid(86_400));
    format!("{:04}-{:02}-{:02}", y, m, d)
}

struct Backfiller<'w, 'm> {
    set: &'w SpecDocumentSet<'m>,
    doc: &'w mut SpecDocument,
    name: String,
    changes: Vec<SpecBackfillChange>,
    pairs: HashSet<String>,
}

/// The ids to add to one reference field.
struct BackfillIds {
    pair: String,
    add: Vec<String>,
}

fn backfill_rel(key: &str) -> &str {
    let body = &key[2..];
    match body.find('#') {
        Some(h) => &body[..h],
        None => body,
    }
}

fn list_of_item(item: &str) -> &str {
    &item[..item.rfind('-').unwrap_or(item.len())]
}

impl Backfiller<'_, '_> {
    fn write(&mut self, pair: &str, path: &str, field: &str, value: &str) {
        let old = spec_get_value(self.doc, path, field);
        if old.trim() == value.trim() {
            return;
        }
        spec_set_value(self.doc, path, field, value);
        self.pairs.insert(pair.to_string());
        self.changes.push(SpecBackfillChange {
            pair: pair.to_string(),
            kind: SpecBackfillChangeKind::Value,
            path: path.to_string(),
            field: field.to_string(),
            old_value: old,
            new_value: value.to_string(),
        });
    }

    fn id_of(&self, item: &str) -> String {
        spec_item_id(&self.set.refl(), self.doc, item)
    }

    /// The link rows: a converse the Phase 3 row says at least as much as
    /// goes, a row held only at the other end comes in with every value the
    /// Phase 3 row holds, and a row held at both ends takes the Phase 3 type
    /// and text. A row at neither end, or one saying more here, is the
    /// agent's and never reaches this.
    fn apply_link_rows(&mut self, found: &[&SpecSetFound]) {
        for o in found {
            let f = &o.finding;
            if f.code != SpecSyncCode::SharedLinkRowConverse
                && f.code != SpecSyncCode::SharedLinkRowOnlyInBlueprint
            {
                continue;
            }
            if !self.doc.remove_list_item(&f.blueprint.path) {
                continue;
            }
            self.pairs.insert(f.pair.clone());
            let mut ch = SpecBackfillChange::new(
                &f.pair,
                SpecBackfillChangeKind::ElementRemoved,
                &f.blueprint.path,
            );
            ch.old_value = f.blueprint.value_or().to_string();
            self.changes.push(ch);
        }
        for o in found {
            let f = &o.finding;
            if f.code != SpecSyncCode::SharedLinkRowDiffers {
                continue;
            }
            self.write(
                &f.pair,
                &f.blueprint.path,
                &f.blueprint.field,
                f.detail.value_or(),
            );
        }
        for o in found {
            let f = &o.finding;
            if f.code != SpecSyncCode::SharedLinkRowMissing {
                continue;
            }
            let set = self.set;
            let source = match f.detail.document.as_deref().and_then(|n| set.get(n)) {
                Some(s) => s,
                None => continue,
            };
            let row = f.detail.path.clone();
            let item = self.doc.add_list_item(&f.blueprint.path);
            self.pairs.insert(f.pair.clone());
            let mut ch =
                SpecBackfillChange::new(&f.pair, SpecBackfillChangeKind::ElementAdded, &item);
            ch.new_value = f.detail.value_or().to_string();
            self.changes.push(ch);
            let row_prefix = format!("{}/", row);
            let under = |p: &str| p == row || p.starts_with(&row_prefix);
            for p in source.form_paths() {
                if !under(&p) {
                    continue;
                }
                for field in source.form_field_names(&p) {
                    let v = source.form_field_or(&p, &field);
                    if !v.is_empty() {
                        self.doc.set_form_field(
                            &format!("{}{}", item, &p[row.len()..]),
                            &field,
                            &v,
                        );
                    }
                }
            }
            for p in source.content_paths() {
                if !under(&p) {
                    continue;
                }
                let v = source.content_or(&p);
                if !v.is_empty() {
                    self.doc
                        .set_content(&format!("{}{}", item, &p[row.len()..]), &v);
                }
            }
            for p in source.headline_paths() {
                if !under(&p) {
                    continue;
                }
                let v = source.headline_or(&p);
                if !v.is_empty() {
                    self.doc
                        .set_headline(&format!("{}{}", item, &p[row.len()..]), &v);
                }
            }
        }
    }

    fn apply(&mut self, found: &[&SpecSetFound]) {
        self.apply_link_rows(found);

        // Content only the Blueprint holds is the agent's (resolution `agent`):
        // nothing tells whether the Phase 3 document removed it or the
        // Blueprint gained it later, so no run removes or clears it.

        // 1. Values, and the ids of reference fields.
        let mut ids: HashMap<String, BackfillIds> = HashMap::new();
        let mut id_keys: Vec<String> = Vec::new();
        for o in found {
            let f = &o.finding;
            if o.key.starts_with("i:") {
                continue;
            }
            let field = f.blueprint.field.clone();
            match f.code {
                SpecSyncCode::SharedValueDiffers
                | SpecSyncCode::SharedValueDiffersInWhitespace
                | SpecSyncCode::SharedValueDiffersInNotation
                | SpecSyncCode::SharedValueMissing => {
                    let value =
                        o.d.as_ref()
                            .and_then(|d| d.values.get(&o.key))
                            .map(|v| v.value.clone())
                            .unwrap_or_default();
                    self.write(&f.pair, &f.blueprint.path, &field, &value);
                }
                SpecSyncCode::SharedElementMissing => {
                    let key = format!("{}#{}", f.blueprint.path, field);
                    if !ids.contains_key(&key) {
                        id_keys.push(key.clone());
                    }
                    let e = ids.entry(key).or_insert_with(|| BackfillIds {
                        pair: f.pair.clone(),
                        add: Vec::new(),
                    });
                    let x = f.detail.value_or();
                    if !e.add.iter().any(|y| y == x) {
                        e.add.push(x.to_string());
                    }
                }
                _ => {}
            }
        }
        for key in &id_keys {
            let e = &ids[key];
            let hash = key.rfind('#').unwrap_or(key.len());
            let (p, field) = (&key[..hash], &key[hash + 1..]);
            let mut now: Vec<String> = Vec::new();
            for s in spec_get_value(self.doc, p, field).split(',') {
                let t = s.trim();
                if !t.is_empty() {
                    now.push(t.to_string());
                }
            }
            for x in &e.add {
                if !now.contains(x) {
                    now.push(x.clone());
                }
            }
            let pair = e.pair.clone();
            self.write(&pair, p, field, &now.join(", "));
        }

        // 2. Elements only in the Phase 3 document come in, each with every
        // value the pair shares beneath it, then take their place.
        let mut additions: Vec<(String, String, Vec<String>)> = Vec::new(); // list, id, order
        for o in found {
            if o.finding.code != SpecSyncCode::SharedElementMissing || !o.key.starts_with("i:") {
                continue;
            }
            let d = match &o.d {
                Some(d) => d,
                None => continue,
            };
            let rel = &o.key[2..];
            let id = &rel[rel.rfind('[').map_or(0, |b| b + 1)..rel.len() - 1];
            let lst = o.finding.blueprint.path.clone();
            let detail_item = d.items.get(rel).cloned().unwrap_or_default();
            let item = spec_add_item(self.doc, &lst, Some(id));
            self.pairs.insert(o.finding.pair.clone());
            let mut ch = SpecBackfillChange::new(
                &o.finding.pair,
                SpecBackfillChangeKind::ElementAdded,
                &item,
            );
            ch.new_value = id.to_string();
            self.changes.push(ch);
            // Nested elements first (shortest key first), then the values.
            let mut mapped: Vec<(String, String)> = vec![(detail_item.clone(), item.clone())];
            let rel_prefix = format!("{}/", rel);
            let mut nested: Vec<&String> = d
                .item_keys
                .iter()
                .filter(|k| k.starts_with(&rel_prefix))
                .collect();
            nested.sort_by_key(|k| k.len());
            let best = |mapped: &[(String, String)], d_path: &str, inclusive: bool| {
                mapped
                    .iter()
                    .filter(|(from, _)| {
                        (inclusive && d_path == from)
                            || (d_path.starts_with(from.as_str())
                                && d_path[from.len()..].starts_with('/'))
                    })
                    .max_by_key(|(from, _)| from.len())
                    .cloned()
            };
            for k in nested {
                let d_path = d.items[k].clone();
                let (parent_from, parent_to) = match best(&mapped, &d_path, false) {
                    Some(x) => x,
                    None => continue,
                };
                let seg = &d_path[parent_from.len() + 1..];
                let nested_id = &k[k.rfind('[').map_or(0, |b| b + 1)..k.len() - 1];
                let new_item = spec_add_item(
                    self.doc,
                    &format!("{}/{}", parent_to, list_of_item(seg)),
                    Some(nested_id),
                );
                mapped.push((d_path, new_item));
            }
            for (k, v) in &d.values {
                let r = backfill_rel(k);
                if r != rel && !r.starts_with(&rel_prefix) {
                    continue;
                }
                let target = match best(&mapped, &v.path, true) {
                    Some((from, to)) => format!("{}{}", to, &v.path[from.len()..]),
                    None => continue,
                };
                if v.value.is_empty() {
                    continue;
                }
                spec_set_value(self.doc, &target, &v.field, &v.value);
            }
            // The detail list's order, by id.
            let refl = self.set.refl();
            let order: Vec<String> = match o
                .finding
                .detail
                .document
                .as_deref()
                .and_then(|n| self.set.get(n))
            {
                Some(detail_doc) => detail_doc
                    .list_items(list_of_item(&detail_item))
                    .iter()
                    .map(|it| spec_item_id(&refl, detail_doc, it))
                    .collect(),
                None => Vec::new(),
            };
            additions.push((lst, id.to_string(), order));
        }
        // Each list takes its new elements in one reorder: an element goes
        // after its nearest preceding neighbour (in the Phase 3 order) the
        // Blueprint holds, or first.
        let mut by_list: HashMap<String, Vec<(String, Vec<String>)>> = HashMap::new();
        let mut list_order: Vec<String> = Vec::new();
        for (lst, id, order) in additions {
            if !by_list.contains_key(&lst) {
                list_order.push(lst.clone());
            }
            by_list.entry(lst).or_default().push((id, order));
        }
        let mut orders: HashMap<String, Vec<String>> = HashMap::new();
        for lst in &list_order {
            let entries = &by_list[lst];
            let new_ids: HashSet<&str> = entries.iter().map(|(id, _)| id.as_str()).collect();
            let items = self.doc.list_items(lst);
            let mut order_now: Vec<String> = items
                .iter()
                .filter(|i| !new_ids.contains(self.id_of(i).as_str()))
                .cloned()
                .collect();
            for (id, order) in entries {
                let item = items
                    .iter()
                    .find(|i| self.id_of(i) == *id)
                    .cloned()
                    .unwrap_or_default();
                let before: &[String] = match order.iter().position(|x| x == id) {
                    Some(at) => &order[..at],
                    None if !order.is_empty() => &order[..order.len() - 1],
                    None => &[],
                };
                let mut at = 0;
                for b in before.iter().rev() {
                    if let Some(k) = order_now.iter().position(|x| self.id_of(x) == *b) {
                        at = k + 1;
                        break;
                    }
                }
                order_now.insert(at, item);
            }
            orders.insert(lst.clone(), order_now);
        }
        // The lists numbered positionally; each change is reported at the place
        // it took.
        let renamed = spec_renumber_lists(self.set.model, self.doc, &orders);
        self.rename_changes(&renamed);
    }

    /// `changes` carried through `renamed` (old item path → new).
    fn rename_changes(&mut self, renamed: &HashMap<String, String>) {
        if renamed.is_empty() {
            return;
        }
        for c in &mut self.changes {
            c.path = spec_renamed_path(renamed, &c.path);
        }
    }

    /// One entry in the Blueprint's revision history naming the pairs: the
    /// history entry of the run, its summary naming the backfill. Its author
    /// is `author` when the caller names one, else the newest entry's: the
    /// document's author stays the document's (the header's is derived from
    /// the history).
    fn revision_entry(&mut self, author: Option<&str>, date: &str) {
        let refl = self.set.refl();
        let mut lst = String::new();
        for p in spec_section_positions(&refl, &self.set.blueprint_root) {
            let member = match p.member {
                Some(m) if p.is_member && m.kind == SPEC_FIELD_KIND_LIST => m,
                _ => continue,
            };
            if p.path.contains("-*") {
                continue;
            }
            if refl
                .class_named(&member.element_type)
                .is_none_or(|el| el.section_id != "RVENT")
            {
                continue;
            }
            lst = p.path.clone();
            break;
        }
        if lst.is_empty() {
            return;
        }
        let items = self.doc.list_items(&lst);
        let last = items
            .last()
            .map(|i| self.doc.form_field_or(&format!("{}/content", i), "version"))
            .unwrap_or_default();
        let version = spec_backfill_bump(&last);
        let last_author = items
            .last()
            .map(|i| {
                self.doc
                    .form_field_or(&format!("{}/content", i), "author")
                    .trim()
                    .to_string()
            })
            .unwrap_or_default();
        let author = author.unwrap_or(last_author.as_str()).to_string();
        let item = self.doc.add_list_item(&lst);
        let mut names: Vec<String> = Vec::new();
        for p in self.set.pairs() {
            if self.pairs.contains(&p.section_id) && !names.contains(&p.section_id) {
                names.push(p.section_id.clone());
            }
        }
        let others: Vec<String> = self
            .set
            .names()
            .into_iter()
            .filter(|n| *n != self.name)
            .collect();
        let summary = format!(
            "Backfilled from {}: {}",
            others.join(", "),
            names.join(", ")
        );
        let form = format!("{}/content", item);
        for (field, value) in [
            ("version", version.as_str()),
            ("date", date),
            ("author", author.as_str()),
            ("summary", summary.as_str()),
        ] {
            self.doc.set_form_field(&form, field, value);
        }
        let mut ch = SpecBackfillChange::new("", SpecBackfillChangeKind::Revision, &item);
        ch.new_value = version;
        self.changes.push(ch);
    }
}

/// The Blueprint paths a run over `pairs` and `path` may write: the selected
/// pairs' Blueprint anchors, cut to `path`; `None`: everywhere.
fn backfill_scope(
    set: &SpecDocumentSet,
    pairs: Option<&HashSet<String>>,
    path: Option<&str>,
) -> Option<Vec<String>> {
    let pairs = match pairs {
        Some(p) => p,
        None => return path.map(|p| vec![p.to_string()]),
    };
    let under = |p: &str, of: &str| p == of || p.starts_with(&format!("{}/", of));
    let mut out = Vec::new();
    for p in set.pairs() {
        if !pairs.contains(&p.section_id) {
            continue;
        }
        match path {
            None => out.push(p.blueprint_anchor.clone()),
            Some(path) if under(&p.blueprint_anchor, path) => out.push(p.blueprint_anchor.clone()),
            Some(path) if under(path, &p.blueprint_anchor) => out.push(path.to_string()),
            Some(_) => {}
        }
    }
    Some(out)
}

/// The version after `v`: its last number raised by one (`1.2` → `1.3`), `1`
/// when it is empty, `<v>.1` when it holds no number.
pub fn spec_backfill_bump(v: &str) -> String {
    let b = v.as_bytes();
    let end = match b.iter().rposition(u8::is_ascii_digit) {
        Some(i) => i + 1,
        None => {
            return if v.is_empty() {
                "1".to_string()
            } else {
                format!("{}.1", v)
            }
        }
    };
    let mut start = end;
    while start > 0 && b[start - 1].is_ascii_digit() {
        start -= 1;
    }
    match v[start..end].parse::<u64>() {
        Ok(n) => format!("{}{}{}", &v[..start], n + 1, &v[end..]),
        Err(_) => format!("{}.1", v),
    }
}
