//! `spec_three_way_merge` — the three-way merge of two versions of a
//! specification document against their common base
//! (`tom_specs_release_cycles.md` §RCY-PAR-TAK, a take-in and a merge of
//! lines): [`merge_three_way`], and [`split_into_fragments`].
//!
//! Built on the team review merge's engine ([`crate::spec_review_merge`]):
//! paths canonical by section id, the homes of blocks, text and typed values,
//! items copied whole and compared whole, moves found by the longest common
//! subsequence and the conflict block of SOM §11.9.8 — where the review merge
//! writes each copy's change as an attributed mark, the three-way merge takes
//! a change as written: it merges specifications, not reviews.

use std::collections::{HashMap, HashSet};
use std::rc::Rc;

use crate::json::Json;
use crate::spec_document::{DocumentJson, SpecDocument};
use crate::spec_embedded::{parse_embedded_yaml, SpecEmbeddedContent};
use crate::spec_embedded_api::{
    embedded_canonical_text, is_embedded_rendition_text, spec_embedded_content_at,
    write_embedded_yaml,
};
use crate::spec_json_schema::spec_json_encode;
use crate::spec_model::{SpecModel, SPEC_FIELD_KIND_CONTENT};
use crate::spec_paths::spec_parent_path;
use crate::spec_reflection::SpecReflection;
use crate::spec_review_annotations::{
    format_conflict_block, review_pieces, SpecConflictAlternative,
};
use crate::spec_review_merge::{
    block_home, class_field, copy_item, is_text, is_under, item_signature, moved_ids, root_of,
    CanonicalPaths,
};

// ---------------------------------------------------------------------------
// Options, report and result.
// ---------------------------------------------------------------------------

/// The options of [`merge_three_way`].
#[derive(Debug, Clone)]
pub struct SpecThreeWayOptions<'m> {
    /// The model both sides are read with.
    pub model: &'m SpecModel,
    /// The name the conflict blocks give our side (a member id: lowercase
    /// letters, digits and `_`). Default `ours`.
    pub ours_label: String,
    /// The name the conflict blocks give their side. Default `theirs`.
    pub theirs_label: String,
    /// Only their changes at or below this document path (of ours) are
    /// taken; everywhere else ours stands. `None`: the whole document.
    pub path: Option<String>,
    /// How a text is read when the three are compared (a release's change
    /// marks accepted, for a take-in); the values are written as each side
    /// holds them. `None`: as written.
    pub view: Option<fn(&str) -> String>,
    /// What a value both sides changed differently keeps beside its block:
    /// the base's (false, the default) or ours (true: a take-in keeps the
    /// release's own change, marks and all).
    pub conflict_keeps_ours: bool,
    /// Whether heading change ids are merged as sets (the default); false
    /// keeps ours (a take-in writes its own, qualified).
    pub merge_change_ids: bool,
}

impl<'m> SpecThreeWayOptions<'m> {
    /// The default options over `model`.
    pub fn new(model: &'m SpecModel) -> SpecThreeWayOptions<'m> {
        SpecThreeWayOptions {
            model,
            ours_label: "ours".to_string(),
            theirs_label: "theirs".to_string(),
            path: None,
            view: None,
            conflict_keeps_ours: false,
            merge_change_ids: true,
        }
    }
}

fn js(v: &str) -> Json {
    Json::Str(v.to_string())
}

fn js_opt(v: &Option<String>) -> Json {
    v.as_deref().map(js).unwrap_or(Json::Null)
}

fn obj(pairs: Vec<(&str, Json)>) -> Json {
    Json::Object(pairs.into_iter().map(|(k, v)| (k.to_string(), v)).collect())
}

/// One conflict of a three-way merge, written as the conflict block `id`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecThreeWayConflict {
    /// The block's id, `X-<n>`.
    pub id: String,
    /// The block's topic: `Conflicting changes`, `Value changed`,
    /// `Item removed`, `Item moved` or `Headline changed`.
    pub topic: String,
    /// The value's path (a structural conflict: the item's).
    pub path: String,
    /// The form field, `codeSpec` or `units`, or `None`.
    pub field: Option<String>,
    /// The unit's index among the value's paragraphs; `None` for a whole
    /// value.
    pub paragraph: Option<usize>,
    /// The base's text, as the block names it.
    pub base: String,
    /// Our text.
    pub ours: String,
    /// Their text.
    pub theirs: String,
}

impl SpecThreeWayConflict {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("id", js(&self.id)),
            ("topic", js(&self.topic)),
            ("path", js(&self.path)),
            ("field", js_opt(&self.field)),
            (
                "paragraph",
                self.paragraph
                    .map(|p| Json::Int(p as i64))
                    .unwrap_or(Json::Null),
            ),
            ("base", js(&self.base)),
            ("ours", js(&self.ours)),
            ("theirs", js(&self.theirs)),
        ])
    }
}

/// A value or item a three-way merge took: from which side (`ours`,
/// `theirs`, or `both` alike) and how (`added`, `removed`, `changed`,
/// `moved`).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecThreeWayChange {
    /// Its path in the merged document (a removed item: in the base).
    pub path: String,
    /// The form field, `headline`, `codeSpec`, `units` or `changes`, or
    /// `None` for a content value or an item.
    pub field: Option<String>,
    /// `ours`, `theirs` or `both`.
    pub from: String,
    /// `added`, `removed`, `changed` or `moved`.
    pub kind: String,
}

impl SpecThreeWayChange {
    fn new(path: &str, field: Option<&str>, from: &str, kind: &str) -> SpecThreeWayChange {
        SpecThreeWayChange {
            path: path.to_string(),
            field: field.map(str::to_string),
            from: from.to_string(),
            kind: kind.to_string(),
        }
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("path", js(&self.path)),
            ("field", js_opt(&self.field)),
            ("from", js(&self.from)),
            ("kind", js(&self.kind)),
        ])
    }
}

/// Their item taken under a new id ([`SpecThreeWayReport::renamed`]).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecThreeWayRename {
    /// The id both sides gave their (different) items.
    pub from: String,
    /// The id their item has in the merged document.
    pub to: String,
    /// Its path in the merged document.
    pub path: String,
}

impl SpecThreeWayRename {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("from", js(&self.from)),
            ("to", js(&self.to)),
            ("path", js(&self.path)),
        ])
    }
}

/// What [`merge_three_way`] did.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct SpecThreeWayReport {
    /// The values changed on one side, or alike on both, and taken.
    pub merged: Vec<SpecThreeWayChange>,
    /// The conflicts, in the order their blocks were written.
    pub conflicts: Vec<SpecThreeWayConflict>,
    /// The items added (and taken).
    pub added: Vec<SpecThreeWayChange>,
    /// The items removed (and taken).
    pub removed: Vec<SpecThreeWayChange>,
    /// The items moved (and taken).
    pub moved: Vec<SpecThreeWayChange>,
    /// Their items taken under a new id: both sides added an item to one
    /// list under the same id, with different content, so theirs is added
    /// beside ours, not merged into it.
    pub renamed: Vec<SpecThreeWayRename>,
}

impl SpecThreeWayReport {
    /// The canonical JSON form (`renamed` only when not empty).
    pub fn to_json(&self) -> Json {
        let changes =
            |l: &[SpecThreeWayChange]| Json::Array(l.iter().map(|x| x.to_json()).collect());
        let mut pairs = vec![
            ("merged", changes(&self.merged)),
            (
                "conflicts",
                Json::Array(self.conflicts.iter().map(|x| x.to_json()).collect()),
            ),
            ("added", changes(&self.added)),
            ("removed", changes(&self.removed)),
            ("moved", changes(&self.moved)),
        ];
        if !self.renamed.is_empty() {
            pairs.push((
                "renamed",
                Json::Array(self.renamed.iter().map(|x| x.to_json()).collect()),
            ));
        }
        obj(pairs)
    }
}

/// What [`merge_three_way`] answers.
#[derive(Debug, Clone)]
pub struct SpecThreeWayResult {
    /// The merged document: ours with their changes taken and the conflicts
    /// written as blocks.
    pub merged: SpecDocument,
    /// What the merge did.
    pub report: SpecThreeWayReport,
}

impl SpecThreeWayResult {
    /// Whether the merge left no conflict.
    pub fn clean(&self) -> bool {
        self.report.conflicts.is_empty()
    }
}

/// Merges two versions of one document, `ours` and `theirs`, against their
/// common `base` (`tom_specs_release_cycles.md` §RCY-PAR-TAK), per section
/// and per value — never as one text. None of the three is written; the
/// result is ours with their changes taken:
///
/// - **Structure.** List items are matched by section id. An item added on
///   one side is taken; added on both with different content, theirs is
///   taken beside ours under a new id. An item removed on one side and
///   unchanged on the other is removed; removed on one side and changed on
///   the other is kept, with an `Item removed` block. An item moved on one
///   side — within its list, or to another list, keeping its id — is moved;
///   moved differently on both, it stays where ours put it, with an
///   `Item moved` block; moved and changed, both are applied.
/// - **Values.** A value changed on one side is taken from it; changed alike
///   on both, taken once; changed differently, the base value stays,
///   followed by a conflict block: a content value paragraph by paragraph
///   (whole when the paragraph counts differ), a form field or a typed value
///   with `Value changed`, a headline with `Headline changed`.
/// - **Embedded values** (SOM §11.3) are merged as data: a keyed list's
///   entries by the item key, a mapping's entries by key; a place changed
///   differently keeps the base's, and one block at the nearest ancestor's
///   content offers the three whole values.
/// - **Marks** stay as each side wrote them; heading change ids are merged
///   as sets.
///
/// Conflict blocks are numbered after the highest `X-<n>` of ours.
pub fn merge_three_way(
    base: &SpecDocument,
    ours: &SpecDocument,
    theirs: &SpecDocument,
    options: &SpecThreeWayOptions<'_>,
) -> SpecThreeWayResult {
    ThreeWay::new(base, ours, theirs, options).run()
}

/// `merged` (a document assembled from `fragments`, each holding part of
/// it) cut back into its fragments: every value goes to the fragment that
/// holds it, or its nearest ancestor — by section id, so an item a merge
/// added or moved goes with its list — and to the first fragment when none
/// does. `model` resolves the paths. Answers the fragments in the order
/// given.
pub fn split_into_fragments(
    model: &SpecModel,
    merged: &SpecDocument,
    fragments: &[(String, SpecDocument)],
) -> Vec<(String, SpecDocument)> {
    let refl = SpecReflection::new(model);
    let mut owner: HashMap<String, String> = HashMap::new();
    for (name, doc) in fragments {
        let canon = CanonicalPaths::new(doc, &refl);
        for p in all_paths(doc) {
            owner.entry(canon.of(&p)).or_insert_with(|| name.clone());
        }
    }
    let first = fragments.first().map(|f| f.0.clone()).unwrap_or_default();
    let canon = CanonicalPaths::new(merged, &refl);
    let owner_of = |path: &str| -> String {
        let c = canon.of(path);
        let segs: Vec<&str> = c.split('/').collect();
        for k in (1..=segs.len()).rev() {
            if let Some(o) = owner.get(&segs[..k].join("/")) {
                return o.clone();
            }
        }
        first.clone()
    };
    let json = merged.to_json();
    let names: Vec<&String> = fragments.iter().map(|(n, _)| n).collect();
    let mut out: Vec<DocumentJson> = vec![DocumentJson::default(); names.len()];
    let at = |name: &str| -> usize {
        names
            .iter()
            .position(|n| *n == name)
            .expect("a fragment of the merge")
    };
    for (p, v) in &json.content {
        out[at(&owner_of(p))].content.insert(p.clone(), v.clone());
    }
    for (p, fields) in &json.forms {
        for (f, v) in fields {
            let fragment = owner
                .get(&format!("{}\u{0}{}", canon.of(p), f))
                .cloned()
                .unwrap_or_else(|| owner_of(p));
            out[at(&fragment)]
                .forms
                .entry(p.clone())
                .or_default()
                .insert(f.clone(), v.clone());
        }
    }
    for (p, l) in &json.lists {
        out[at(&owner_of(p))].lists.insert(p.clone(), l.clone());
    }
    for (p, v) in &json.headlines {
        out[at(&owner_of(p))].headlines.insert(p.clone(), v.clone());
    }
    for (p, v) in &json.code_specs {
        out[at(&owner_of(p))]
            .code_specs
            .insert(p.clone(), v.clone());
    }
    for (p, v) in &json.units {
        out[at(&owner_of(p))].units.insert(p.clone(), v.clone());
    }
    for (p, v) in &json.changes {
        out[at(&owner_of(p))].changes.insert(p.clone(), v.clone());
    }
    let out: Vec<(String, DocumentJson)> = names.into_iter().cloned().zip(out).collect();
    out.into_iter()
        .map(|(n, j)| {
            let mut d = SpecDocument::new();
            d.load_json(&j);
            (n, d)
        })
        .collect()
}

/// Every path a document holds a value or a list at.
fn all_paths(d: &SpecDocument) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    out.extend(d.content_paths());
    out.extend(d.form_paths());
    out.extend(d.headline_paths());
    out.extend(d.code_spec_paths());
    out.extend(d.units_paths());
    out.extend(d.changes_paths());
    for l in d.list_paths() {
        let items = d.list_items(&l);
        out.push(l);
        out.extend(items);
    }
    out
}

/// A copy of `doc` through its JSON form (no embedded binding, no stamp).
pub(crate) fn copy_document(doc: &SpecDocument) -> SpecDocument {
    let mut out = SpecDocument::new();
    out.load_json(&doc.to_json());
    out
}

// ---------------------------------------------------------------------------
// One side of a merge.
// ---------------------------------------------------------------------------

/// One document of a three-way merge, with its paths canonical and an item's
/// identity: its section id when the document holds it once, so an item
/// moved to another list is still the same item.
pub(crate) struct Side<'d> {
    pub(crate) doc: &'d SpecDocument,
    pub(crate) canon: CanonicalPaths,
    /// Section id → canonical item path, for ids the document holds once.
    pub(crate) by_id: HashMap<String, String>,
}

impl<'d> Side<'d> {
    pub(crate) fn new(doc: &'d SpecDocument, refl: &SpecReflection) -> Side<'d> {
        let canon = CanonicalPaths::new(doc, refl);
        let mut seen: HashMap<String, usize> = HashMap::new();
        let mut by_id: HashMap<String, String> = HashMap::new();
        for l in doc.list_paths() {
            for item in doc.list_items(&l) {
                let id = canon.id_of(&item);
                *seen.entry(id.clone()).or_insert(0) += 1;
                by_id.insert(id, canon.of(&item));
            }
        }
        by_id.retain(|id, _| seen[id] <= 1);
        Side { doc, canon, by_id }
    }

    /// The canonical item paths of the list at canonical `list`, in order;
    /// `None` when the document lacks the list's parent.
    fn items(&self, list: &str) -> Option<Vec<String>> {
        let p = self.canon.path_of(list)?;
        Some(
            self.doc
                .list_items(&p)
                .iter()
                .map(|i| self.canon.of(i))
                .collect(),
        )
    }
}

/// The section id of a canonical item path (`<list>#<id>`).
fn id_of_canonical(item: &str) -> &str {
    &item[item.rfind('#').map_or(0, |i| i + 1)..]
}

/// The canonical list of a canonical item path.
fn list_of_canonical(item: &str) -> &str {
    &item[..item.rfind('#').unwrap_or(0)]
}

/// Whether `path` lies at or under any of `items`.
pub(crate) fn under_any<'s>(path: &str, items: impl IntoIterator<Item = &'s String>) -> bool {
    items.into_iter().any(|a| is_under(path, a))
}

/// The matches of `#([^/]+)` in `c`: (end, id).
fn hash_ids(c: &str) -> Vec<(usize, &str)> {
    let b = c.as_bytes();
    let mut out = Vec::new();
    let mut i = 0;
    while i < b.len() {
        if b[i] == b'#' {
            let mut j = i + 1;
            while j < b.len() && b[j] != b'/' {
                j += 1;
            }
            if j > i + 1 {
                out.push((j, &c[i + 1..j]));
                i = j;
                continue;
            }
        }
        i += 1;
    }
    out
}

/// Whether the strings `a` and `b` are in UTF-16 code unit order (Dart's).
fn utf16_cmp(a: &str, b: &str) -> std::cmp::Ordering {
    a.encode_utf16().cmp(b.encode_utf16())
}

// ---------------------------------------------------------------------------
// The merge.
// ---------------------------------------------------------------------------

struct ThreeWay<'a, 'm> {
    o: &'a SpecThreeWayOptions<'m>,
    refl: SpecReflection<'m>,
    merged: SpecDocument,
    b: Rc<Side<'a>>,
    us: Rc<Side<'a>>,
    th: Rc<Side<'a>>,
    report: SpecThreeWayReport,
    next_conflict: Option<u64>,
    /// Blocks to append to a content value, by its path, in order.
    appends: Vec<(String, Vec<String>)>,
    /// Items both sides added under one id with different content.
    colliding: Vec<String>,
    /// Their ids given a new one, old → new.
    renames: Vec<(String, String)>,
    /// The merged paths of the items taken from them.
    from_theirs: Vec<String>,
    kept_removed_by_us: Vec<String>,
    kept_removed_by_them: Vec<String>,
    scope: Option<String>,
}

impl<'a, 'm> ThreeWay<'a, 'm> {
    fn new(
        base: &'a SpecDocument,
        ours: &'a SpecDocument,
        theirs: &'a SpecDocument,
        o: &'a SpecThreeWayOptions<'m>,
    ) -> ThreeWay<'a, 'm> {
        let refl = SpecReflection::new(o.model);
        let b = Rc::new(Side::new(base, &refl));
        let us = Rc::new(Side::new(ours, &refl));
        let th = Rc::new(Side::new(theirs, &refl));
        let mut t = ThreeWay {
            o,
            merged: copy_document(ours),
            refl,
            b,
            us,
            th,
            report: SpecThreeWayReport::default(),
            next_conflict: None,
            appends: Vec::new(),
            colliding: Vec::new(),
            renames: Vec::new(),
            from_theirs: Vec::new(),
            kept_removed_by_us: Vec::new(),
            kept_removed_by_them: Vec::new(),
            scope: None,
        };
        let us = t.us.clone();
        t.scope = o.path.as_ref().map(|p| t.identity(&us, p));
        t
    }

    /// The canonical form of `path` in `side`: an item the base holds once
    /// is named by the base's canonical path wherever the side holds it.
    fn identity(&self, side: &Side, path: &str) -> String {
        let c = side.canon.of(path);
        for (end, id) in hash_ids(&c).into_iter().rev() {
            let (Some(there), Some(own)) = (self.b.by_id.get(id), side.by_id.get(id)) else {
                continue;
            };
            if c[..end] != **own {
                continue;
            }
            return format!("{}{}", there, &c[end..]);
        }
        c
    }

    /// Whether their change at canonical `node` is taken (`path` option).
    fn in_scope(&self, node: &str) -> bool {
        match &self.scope {
            None => true,
            Some(s) => is_under(node, s) || is_under(s, node),
        }
    }

    /// The merged document's path for an identity, or `None` when the merged
    /// document lacks one of its items.
    fn merged_path(&self, node: &str) -> Option<String> {
        let side = Side::new(&self.merged, &self.refl);
        let segs: Vec<&str> = node.split('/').collect();
        for k in (1..=segs.len()).rev() {
            let seg = segs[k - 1];
            let Some(h) = seg.rfind('#') else {
                continue;
            };
            let id = &seg[h + 1..];
            if id.is_empty() {
                continue;
            }
            let prefix = segs[..k].join("/");
            let here = side.by_id.get(id);
            let Some(item) = side
                .canon
                .path_of(here.map_or(prefix.as_str(), |s| s.as_str()))
            else {
                continue;
            };
            let rest = segs[k..].join("/");
            if rest.contains('#') {
                return None;
            }
            return Some(if rest.is_empty() {
                item
            } else {
                format!("{}/{}", item, rest)
            });
        }
        (!node.contains('#')).then(|| node.to_string())
    }

    #[allow(clippy::too_many_arguments)]
    fn conflict(
        &mut self,
        topic: &str,
        text: &str,
        base: &str,
        ours: &str,
        theirs: &str,
        path: &str,
        field: Option<&str>,
        paragraph: Option<usize>,
    ) -> String {
        let n = match self.next_conflict {
            Some(n) => n,
            None => highest_conflict_id(&self.merged),
        } + 1;
        self.next_conflict = Some(n);
        let id = format!("X-{}", n);
        self.report.conflicts.push(SpecThreeWayConflict {
            id: id.clone(),
            topic: topic.to_string(),
            path: path.to_string(),
            field: field.map(str::to_string),
            paragraph,
            base: base.to_string(),
            ours: ours.to_string(),
            theirs: theirs.to_string(),
        });
        format_conflict_block(
            &id,
            topic,
            text,
            base,
            &[
                SpecConflictAlternative {
                    letter: "a".to_string(),
                    members: vec![self.o.ours_label.clone()],
                    text: ours.to_string(),
                },
                SpecConflictAlternative {
                    letter: "b".to_string(),
                    members: vec![self.o.theirs_label.clone()],
                    text: theirs.to_string(),
                },
            ],
        )
        .join("\n")
    }

    fn append(&mut self, home: String, block: String) {
        match self.appends.iter_mut().find(|(h, _)| *h == home) {
            Some((_, blocks)) => blocks.push(block),
            None => self.appends.push((home, vec![block])),
        }
    }

    /// Where a block about the node at merged `path` goes.
    fn home_of(&self, path: &str) -> String {
        block_home(&self.merged, &self.refl, path, true).unwrap_or_else(|| self.root_content())
    }

    /// Where a block about a value that cannot hold it goes: the content of
    /// the nearest ancestor of the value's own section.
    fn outside_of(&self, path: &str) -> String {
        block_home(&self.merged, &self.refl, &spec_parent_path(path), false)
            .unwrap_or_else(|| self.root_content())
    }

    fn root_content(&self) -> String {
        let root = root_of(&self.merged, &self.refl).unwrap_or_default();
        let cls = self
            .refl
            .root_for_segment(&root)
            .and_then(|r| self.refl.class_named(&r.type_));
        let content = class_field(cls, "content", SPEC_FIELD_KIND_CONTENT);
        format!(
            "{}/{}",
            root,
            content.map_or("content".to_string(), |f| self.refl.field_segment(f))
        )
    }

    fn run(mut self) -> SpecThreeWayResult {
        self.structure();
        self.values();
        self.apply_renames();
        for (path, blocks) in std::mem::take(&mut self.appends) {
            let value = self.merged.content_or(&path);
            let mut parts: Vec<String> = Vec::new();
            if !value.is_empty() {
                parts.push(value);
            }
            parts.extend(blocks);
            self.merged.set_content(&path, &parts.join("\n\n"));
        }
        SpecThreeWayResult {
            merged: self.merged,
            report: self.report,
        }
    }

    // -----------------------------------------------------------------------
    // Structure: items added, removed and moved.
    // -----------------------------------------------------------------------

    /// Where `side` holds base item `item` (a base canonical path): its
    /// canonical item path there, or `None` when it removed it.
    fn where_in(&self, side: &Side, item: &str) -> Option<String> {
        let id = id_of_canonical(item);
        if self.b.by_id.get(id).map(String::as_str) == Some(item) {
            return side.by_id.get(id).cloned();
        }
        side.canon.path_of(item).map(|_| item.to_string())
    }

    /// The identity of the list `side` holds its item `at` (canonical) in.
    fn list_identity(&self, side: &Side, at: &str) -> String {
        let list = side
            .canon
            .path_of(list_of_canonical(at))
            .expect("the list of an item");
        self.identity(side, &list)
    }

    fn structure(&mut self) {
        let (b, us, th) = (self.b.clone(), self.us.clone(), self.th.clone());
        let mut base_items: Vec<String> = Vec::new();
        for l in b.doc.list_paths() {
            for i in b.doc.list_items(&l) {
                base_items.push(b.canon.of(&i));
            }
        }
        base_items.sort_by_key(|x| x.split('#').count());
        let mut gone: Vec<String> = Vec::new();
        for item in &base_items {
            if under_any(item, &gone) {
                continue;
            }
            let base_list = list_of_canonical(item).to_string();
            let in_ours = self.where_in(&us, item);
            let scoped = self.in_scope(item);
            let in_theirs = if scoped {
                self.where_in(&th, item)
            } else {
                in_ours.clone()
            };
            let their_side = if scoped { th.clone() } else { us.clone() };
            let base_path = b.canon.path_of(item).expect("a base item");
            let base_sig = item_signature(b.doc, &base_path);
            let changed = |s: &Side, at: &Option<String>| -> bool {
                at.as_ref().is_some_and(|at| {
                    item_signature(s.doc, &s.canon.path_of(at).expect("an item")) != base_sig
                })
            };
            let list_o = in_ours.as_ref().map(|x| self.list_identity(&us, x));
            let list_t = in_theirs
                .as_ref()
                .map(|x| self.list_identity(&their_side, x));
            let is_base = |l: &Option<String>| l.as_deref() == Some(base_list.as_str());
            match (&in_ours, &in_theirs) {
                (None, None) => {
                    self.report
                        .removed
                        .push(SpecThreeWayChange::new(&base_path, None, "both", "removed"));
                    gone.push(item.clone());
                }
                (Some(_), None) => {
                    let at = self.merged_path(item).expect("our item in the merge");
                    if changed(&us, &in_ours) || !is_base(&list_o) {
                        self.kept_removed_by_them.push(item.clone());
                        let home = self.home_of(&at);
                        let ours = if !is_base(&list_o) {
                            "moved"
                        } else {
                            "changed"
                        };
                        let block = self.conflict(
                            "Item removed",
                            &at,
                            "kept",
                            ours,
                            "removed",
                            &at,
                            None,
                            None,
                        );
                        self.append(home, block);
                    } else {
                        self.merged.remove_list_item(&at);
                        self.report.removed.push(SpecThreeWayChange::new(
                            &base_path, None, "theirs", "removed",
                        ));
                        gone.push(item.clone());
                    }
                }
                (None, Some(in_t)) => {
                    if changed(&th, &in_theirs) || !is_base(&list_t) {
                        if let Some(added) = self.insert_from_theirs(in_t, th.doc, None, None) {
                            self.kept_removed_by_us.push(item.clone());
                            let home = self.home_of(&added);
                            let theirs = if !is_base(&list_t) {
                                "moved"
                            } else {
                                "changed"
                            };
                            let block = self.conflict(
                                "Item removed",
                                &added,
                                "kept",
                                "removed",
                                theirs,
                                &added,
                                None,
                                None,
                            );
                            self.append(home, block);
                        }
                    } else {
                        self.report
                            .removed
                            .push(SpecThreeWayChange::new(&base_path, None, "ours", "removed"));
                        gone.push(item.clone());
                    }
                }
                (Some(_), Some(in_t)) => {
                    if list_o != list_t {
                        if is_base(&list_o) {
                            self.move_to_list(item, in_t);
                        } else if !is_base(&list_t) {
                            let at = self.merged_path(item).expect("our item in the merge");
                            let home = self.home_of(&at);
                            let block = self.conflict(
                                "Item moved",
                                &at,
                                &format!("in {}", base_list),
                                &format!("moved to {}", list_o.as_deref().unwrap_or("")),
                                &format!("moved to {}", list_t.as_deref().unwrap_or("")),
                                &at,
                                None,
                                None,
                            );
                            self.append(home, block);
                        } else {
                            let at = self.merged_path(item).expect("our item in the merge");
                            self.report
                                .moved
                                .push(SpecThreeWayChange::new(&at, None, "ours", "moved"));
                        }
                    } else if !is_base(&list_o) {
                        let at = self.merged_path(item).expect("our item in the merge");
                        self.report
                            .moved
                            .push(SpecThreeWayChange::new(&at, None, "both", "moved"));
                    }
                }
            }
        }

        // Items added; order within each base list.
        let mut lists: Vec<String> = Vec::new();
        for l in th.doc.list_paths() {
            let c = th.canon.of(&l);
            if !lists.contains(&c) {
                lists.push(c);
            }
        }
        lists.sort_by_key(|x| x.split('#').count());
        for list in &lists {
            self.added_items(list);
        }
        for l in b.doc.list_paths() {
            self.order(&b.canon.of(&l));
        }
        let mut their_ids: HashSet<String> = HashSet::new();
        for l in th.doc.list_paths() {
            for i in th.doc.list_items(&l) {
                their_ids.insert(self.identity(&th, &i));
            }
        }
        for l in us.doc.list_paths() {
            for i in us.doc.list_items(&l) {
                let id = us.canon.id_of(&i);
                if b.by_id.contains_key(&id) || b.canon.path_of(&us.canon.of(&i)).is_some() {
                    continue;
                }
                let added: Vec<String> = self
                    .report
                    .added
                    .iter()
                    .map(|a| us.canon.of(&a.path))
                    .collect();
                if under_any(&us.canon.of(&i), &added) {
                    continue;
                }
                let ident = self.identity(&us, &i);
                let Some(at) = self.merged_path(&ident) else {
                    continue;
                };
                let from = if their_ids.contains(&ident) {
                    "both"
                } else {
                    "ours"
                };
                self.report
                    .added
                    .push(SpecThreeWayChange::new(&at, None, from, "added"));
            }
        }
    }

    /// Adds item `item` of `src` (canonical in theirs) to its merged list,
    /// after the item that precedes it in theirs, with everything under it
    /// as `src` holds it at `src_path` (default: `item` in theirs); answers
    /// its merged path, or `None` when the merged document lacks the list's
    /// parent.
    fn insert_from_theirs(
        &mut self,
        item: &str,
        src: &SpecDocument,
        src_path: Option<&str>,
        section_id: Option<&str>,
    ) -> Option<String> {
        let th = self.th.clone();
        let list = list_of_canonical(item);
        let list_in_theirs = th.canon.path_of(list).expect("their list");
        let list_path = self.merged_path(&self.identity(&th, &list_in_theirs))?;
        let theirs_items = th.items(list).expect("their list items");
        let k = theirs_items
            .iter()
            .position(|x| x == item)
            .unwrap_or(theirs_items.len());
        let ids = self.merged.list_items(&list_path);
        let mut anchor: Option<String> = None;
        for p in theirs_items[..k].iter().rev() {
            let their_path = th.canon.path_of(p).expect("their item");
            if let Some(at) = self.merged_path(&self.identity(&th, &their_path)) {
                if ids.contains(&at) {
                    anchor = Some(at);
                    break;
                }
            }
        }
        let at = anchor.map_or(0, |a| ids.iter().position(|x| *x == a).unwrap_or(0) + 1);
        let mut path = self
            .merged
            .add_list_item_with_section_id(&list_path, section_id.unwrap_or(id_of_canonical(item)))
            .unwrap_or_else(|e| panic!("{}", e));
        if at < ids.len() {
            path = self
                .merged
                .move_list_item(self.o.model, &path, at as i64, None)
                .unwrap_or_else(|e| panic!("{:?}", e))
                .path;
        }
        let from = match src_path {
            Some(p) => p.to_string(),
            None => th.canon.path_of(item).expect("their item"),
        };
        copy_item(src, &from, &mut self.merged, &path, None, &self.refl)
            .unwrap_or_else(|e| panic!("{}", e));
        self.from_theirs.push(path.clone());
        Some(path)
    }

    /// Moves the merged item of base item `item` to the list they moved it
    /// to, as ours holds it: their value changes come with the values.
    fn move_to_list(&mut self, item: &str, theirs_item: &str) {
        let from = self.merged_path(item).expect("our item in the merge");
        let snapshot = copy_document(&self.merged);
        self.merged.remove_list_item(&from);
        match self.insert_from_theirs(theirs_item, &snapshot, Some(&from), None) {
            None => self.merged.load_json(&snapshot.to_json()),
            Some(to) => self
                .report
                .moved
                .push(SpecThreeWayChange::new(&to, None, "theirs", "moved")),
        }
    }

    /// Takes the items they added to `list` (canonical).
    fn added_items(&mut self, list: &str) {
        if !self.in_scope(list) {
            return;
        }
        let (b, us, th) = (self.b.clone(), self.us.clone(), self.th.clone());
        let Some(theirs) = th.items(list) else {
            return;
        };
        let ours = us.items(list);
        for item in &theirs {
            let id = id_of_canonical(item).to_string();
            if b.by_id.contains_key(&id) || b.canon.path_of(item).is_some() {
                continue;
            }
            let their_sig = item_signature(th.doc, &th.canon.path_of(item).expect("their item"));
            if ours.as_ref().is_some_and(|o| o.contains(item)) {
                let our_sig = item_signature(us.doc, &us.canon.path_of(item).expect("our item"));
                if our_sig == their_sig {
                    continue;
                }
                let fresh = self.fresh_id(&id);
                if let Some(at) = self.insert_from_theirs(item, th.doc, None, Some(&fresh)) {
                    self.colliding.push(item.clone());
                    match self.renames.iter_mut().find(|(k, _)| *k == id) {
                        Some(r) => r.1 = fresh.clone(),
                        None => self.renames.push((id.clone(), fresh.clone())),
                    }
                    self.report
                        .added
                        .push(SpecThreeWayChange::new(&at, None, "theirs", "added"));
                    self.report.renamed.push(SpecThreeWayRename {
                        from: id.clone(),
                        to: fresh,
                        path: at,
                    });
                }
                continue;
            }
            if let Some(elsewhere) = us.by_id.get(&id) {
                let sig = item_signature(us.doc, &us.canon.path_of(elsewhere).expect("our item"));
                if sig == their_sig {
                    continue;
                }
            }
            if let Some(at) = self.insert_from_theirs(item, th.doc, None, None) {
                self.report
                    .added
                    .push(SpecThreeWayChange::new(&at, None, "theirs", "added"));
            }
        }
    }

    /// Applies their moves within the base list `list` (canonical).
    fn order(&mut self, list: &str) {
        if !self.in_scope(list) {
            return;
        }
        let (b, us, th) = (self.b.clone(), self.us.clone(), self.th.clone());
        let list_path = self.merged_path(list);
        let base_ids = b.items(list);
        let (Some(list_path), Some(base_ids)) = (list_path, base_ids) else {
            return;
        };
        let kept = |s: &Side| -> Vec<String> {
            s.items(list)
                .unwrap_or_default()
                .into_iter()
                .filter(|i| base_ids.contains(i))
                .collect()
        };
        let (ok, tk) = (kept(&us), kept(&th));
        let kept_base: Vec<String> = base_ids
            .iter()
            .filter(|i| ok.contains(i) && tk.contains(i))
            .cloned()
            .collect();
        let ok2: Vec<String> = ok
            .iter()
            .filter(|i| kept_base.contains(i))
            .cloned()
            .collect();
        let tk2: Vec<String> = tk
            .iter()
            .filter(|i| kept_base.contains(i))
            .cloned()
            .collect();
        let moved_o = moved_ids(&kept_base, &ok2);
        let moved_t = moved_ids(&kept_base, &tk2);
        for id in &moved_o {
            if !moved_t.contains(id) {
                let at = self.merged_path(id).expect("a kept item");
                self.report
                    .moved
                    .push(SpecThreeWayChange::new(&at, None, "ours", "moved"));
            }
        }
        let pos = |l: &[String], id: &String| l.iter().position(|x| x == id).unwrap_or(0);
        for id in &tk2 {
            if !moved_t.contains(id) {
                continue;
            }
            let at = self.merged_path(id).expect("a kept item");
            if moved_o.contains(id) {
                let before = |l: &[String]| -> Option<String> {
                    let k = pos(l, id);
                    (k != 0).then(|| l[k - 1].clone())
                };
                if before(&ok2) == before(&tk2) {
                    self.report
                        .moved
                        .push(SpecThreeWayChange::new(&at, None, "both", "moved"));
                    continue;
                }
                let home = self.home_of(&at);
                let block = self.conflict(
                    "Item moved",
                    &at,
                    &format!("position {}", pos(&kept_base, id) + 1),
                    &format!("moved to position {}", pos(&ok2, id) + 1),
                    &format!("moved to position {}", pos(&tk2, id) + 1),
                    &at,
                    None,
                    None,
                );
                self.append(home, block);
                continue;
            }
            // Theirs alone moved it: after its predecessor in theirs.
            let k = pos(&tk2, id);
            let items = self.merged.list_items(&list_path);
            let mut to = 0usize;
            for p in tk2[..k].iter().rev() {
                if let Some(pp) = self.merged_path(p) {
                    if pp != at && items.contains(&pp) {
                        let mut without = items.clone();
                        if let Some(i) = without.iter().position(|x| *x == at) {
                            without.remove(i);
                        }
                        to = without.iter().position(|x| *x == pp).map_or(0, |i| i + 1);
                        break;
                    }
                }
            }
            self.merged
                .move_list_item(self.o.model, &at, to as i64, None)
                .unwrap_or_else(|e| panic!("{:?}", e));
            let now = self.merged_path(id).expect("a kept item");
            self.report
                .moved
                .push(SpecThreeWayChange::new(&now, None, "theirs", "moved"));
        }
    }

    // -----------------------------------------------------------------------
    // Values.
    // -----------------------------------------------------------------------

    fn read(&self, s: &Side) -> HashMap<String, String> {
        let d = s.doc;
        let mut out = HashMap::new();
        let key = |kind: &str, path: &str, field: Option<&str>| {
            format!(
                "{}\u{0}{}\u{0}{}",
                kind,
                self.identity(s, path),
                field.unwrap_or("")
            )
        };
        for p in d.content_paths() {
            out.insert(key("c", &p, None), d.content_or(&p));
        }
        for p in d.form_paths() {
            for f in d.form_field_names(&p) {
                out.insert(key("f", &p, Some(&f)), d.form_field_or(&p, &f));
            }
        }
        for p in d.headline_paths() {
            out.insert(key("h", &p, None), d.headline_or(&p));
        }
        for p in d.code_spec_paths() {
            out.insert(key("s", &p, None), d.code_spec_or(&p));
        }
        for p in d.units_paths() {
            out.insert(key("u", &p, None), d.units_or(&p));
        }
        for p in d.changes_paths() {
            out.insert(
                key("x", &p, None),
                d.changes(&p).unwrap_or_default().join(","),
            );
        }
        out
    }

    fn values(&mut self) {
        let (b, us, th) = (self.b.clone(), self.us.clone(), self.th.clone());
        let bv = self.read(&b);
        let ov = self.read(&us);
        let tv = self.read(&th);
        let mut keys: Vec<String> = bv
            .keys()
            .chain(ov.keys())
            .chain(tv.keys())
            .cloned()
            .collect::<HashSet<_>>()
            .into_iter()
            .collect();
        keys.sort_by(|a, b| utf16_cmp(a, b));
        let kind_of = |from: &Option<String>, to: &Option<String>| {
            if from.is_none() {
                "added"
            } else if to.is_none() {
                "removed"
            } else {
                "changed"
            }
        };
        for k in &keys {
            let parts: Vec<&str> = k.split('\u{0}').collect();
            let (kind, node) = (parts[0], parts[1]);
            let field = (!parts[2].is_empty()).then(|| parts[2].to_string());
            let raw_base = bv.get(k).cloned();
            let mut raw_ours = ov.get(k).cloned();
            let mut raw_theirs = if self.in_scope(node) {
                tv.get(k).cloned()
            } else {
                raw_ours.clone()
            };
            let by_them = under_any(node, &self.kept_removed_by_them);
            let by_us = under_any(node, &self.kept_removed_by_us);
            let colliding = under_any(node, &self.colliding);
            if by_them {
                raw_theirs = raw_ours.clone();
            }
            if by_us {
                raw_ours = raw_theirs.clone();
            }
            if colliding {
                raw_theirs = raw_ours.clone();
            }
            if kind == "x" && !self.o.merge_change_ids {
                continue;
            }
            let view = self.o.view;
            let seen = |v: &Option<String>| -> Option<String> {
                match (v, view) {
                    (Some(v), Some(f)) if kind != "x" => Some(f(v)),
                    _ => v.clone(),
                }
            };
            let (base, ours, theirs) = (seen(&raw_base), seen(&raw_ours), seen(&raw_theirs));
            let label: Option<String> = match kind {
                "h" => Some("headline".to_string()),
                "s" => Some("codeSpec".to_string()),
                "u" => Some("units".to_string()),
                "x" => Some("changes".to_string()),
                _ => field.clone(),
            };
            let Some(path) = self.merged_path(node) else {
                continue;
            };
            if ours == theirs {
                if ours != base {
                    let from = if by_them || colliding {
                        "ours"
                    } else if by_us {
                        "theirs"
                    } else {
                        "both"
                    };
                    self.report.merged.push(SpecThreeWayChange::new(
                        &path,
                        label.as_deref(),
                        from,
                        kind_of(&base, &ours),
                    ));
                }
                continue;
            }
            if theirs == base {
                self.report.merged.push(SpecThreeWayChange::new(
                    &path,
                    label.as_deref(),
                    "ours",
                    kind_of(&base, &ours),
                ));
                continue;
            }
            if kind == "x" {
                self.merge_changes(&path, &base, &ours, &theirs);
                continue;
            }
            if kind == "f" && ours != base && self.is_derived(&path, field.as_deref().unwrap_or(""))
            {
                self.report.merged.push(SpecThreeWayChange::new(
                    &path,
                    label.as_deref(),
                    "ours",
                    kind_of(&base, &ours),
                ));
                continue;
            }
            if ours == base {
                self.put(kind, &path, field.as_deref(), &raw_theirs);
                self.report.merged.push(SpecThreeWayChange::new(
                    &path,
                    label.as_deref(),
                    "theirs",
                    kind_of(&base, &theirs),
                ));
                continue;
            }
            // Both changed, differently: the base (or ours) stays, and a block.
            let kept = if self.o.conflict_keeps_ours {
                raw_ours.clone()
            } else {
                raw_base.clone()
            };
            self.put(kind, &path, field.as_deref(), &kept);
            let (bs, os, ts) = (
                base.clone().unwrap_or_default(),
                ours.clone().unwrap_or_default(),
                theirs.clone().unwrap_or_default(),
            );
            match kind {
                "c" => self.merge_content(
                    &path,
                    &raw_base.unwrap_or_default(),
                    &raw_ours.unwrap_or_default(),
                    &raw_theirs.unwrap_or_default(),
                ),
                "f" => {
                    let f = field.clone().unwrap_or_default();
                    let topic = if is_text(&self.refl, &path, Some(&f)) {
                        "Conflicting changes"
                    } else {
                        "Value changed"
                    };
                    let block = self.conflict(
                        topic,
                        &format!("{} {}", path, f),
                        &bs,
                        &os,
                        &ts,
                        &path,
                        Some(&f),
                        None,
                    );
                    self.append(path.clone(), block);
                }
                "h" => {
                    let home = self.home_of(&path);
                    let block = self.conflict(
                        "Headline changed",
                        &path,
                        &bs,
                        &os,
                        &ts,
                        &path,
                        Some("headline"),
                        None,
                    );
                    self.append(home, block);
                }
                _ => {
                    let home = self.home_of(&path);
                    let l = label.clone().unwrap_or_default();
                    let block = self.conflict(
                        "Value changed",
                        &format!("{} {}", path, l),
                        &bs,
                        &os,
                        &ts,
                        &path,
                        Some(&l),
                        None,
                    );
                    self.append(home, block);
                }
            }
        }
    }

    /// Whether `field` of the form at `path` is derived (`derivedFrom`).
    fn is_derived(&self, path: &str, field: &str) -> bool {
        let Some(f) = self.refl.resolve(path).and_then(|r| r.field) else {
            return false;
        };
        f.form_fields
            .iter()
            .find(|x| x.name == field)
            .is_some_and(|x| x.derived_from.is_some())
    }

    /// A new id for their item that collided with ours on `id`: the same
    /// stem, numbered above every id of that stem in the merged document, in
    /// theirs and in the base.
    fn fresh_id(&self, id: &str) -> String {
        let stem = id.trim_end_matches(|c: char| c.is_ascii_digit());
        let number = |x: &str| -> Option<u64> {
            let rest = x.strip_prefix(stem)?;
            if rest.is_empty() || !rest.chars().all(|c| c.is_ascii_digit()) {
                return None;
            }
            rest.parse().ok()
        };
        let mut top = 0u64;
        for d in [&self.merged, self.th.doc, self.b.doc] {
            let side = Side::new(d, &self.refl);
            for l in d.list_paths() {
                for i in d.list_items(&l) {
                    if let Some(n) = number(&side.canon.id_of(&i)) {
                        top = top.max(n);
                    }
                }
            }
        }
        for (_, used) in &self.renames {
            if let Some(n) = number(used) {
                top = top.max(n);
            }
        }
        format!("{}{}", stem, top + 1)
    }

    /// Carries the renames into the values of the items taken from them: an
    /// id they gave a new one is named by its new id where their items name
    /// it.
    fn apply_renames(&mut self) {
        if self.renames.is_empty() {
            return;
        }
        let mut ids: Vec<(String, String)> = self.renames.clone();
        ids.sort_by_key(|x| std::cmp::Reverse(x.0.len()));
        let rename = |v: &str| -> String { rename_tokens(v, &ids) };
        let taken = |p: &str, from: &[String]| from.iter().any(|t| p == t || is_under(p, t));
        for p in self.merged.content_paths() {
            if !taken(&p, &self.from_theirs) {
                continue;
            }
            let v = self.merged.content_or(&p);
            let r = rename(&v);
            if r != v {
                self.merged.set_content(&p, &r);
            }
        }
        for p in self.merged.form_paths() {
            if !taken(&p, &self.from_theirs) {
                continue;
            }
            for f in self.merged.form_field_names(&p) {
                let v = self.merged.form_field_or(&p, &f);
                let r = rename(&v);
                if r != v {
                    self.merged.set_form_field(&p, &f, &r);
                }
            }
        }
    }

    fn put(&mut self, kind: &str, path: &str, field: Option<&str>, value: &Option<String>) {
        let v = value.clone().unwrap_or_default();
        match kind {
            "c" => self.merged.set_content(path, &v),
            "f" => self.merged.set_form_field(path, field.unwrap_or(""), &v),
            "h" => self.merged.set_headline(path, &v),
            "s" => self.merged.set_code_spec(path, &v),
            "u" => self.merged.set_units(path, &v),
            _ => {}
        }
    }

    /// Heading change ids, merged as sets: an id one side removed is
    /// removed, an id one side added is added.
    fn merge_changes(
        &mut self,
        path: &str,
        base: &Option<String>,
        ours: &Option<String>,
        theirs: &Option<String>,
    ) {
        let split = |v: &Option<String>| -> Vec<String> {
            match v {
                Some(v) if !v.is_empty() => v.split(',').map(str::to_string).collect(),
                _ => Vec::new(),
            }
        };
        let (b0, o0, t0) = (split(base), split(ours), split(theirs));
        let mut out: Vec<String> = o0
            .iter()
            .filter(|x| !b0.contains(x) || t0.contains(x))
            .cloned()
            .collect();
        out.extend(
            t0.iter()
                .filter(|x| !b0.contains(x) && !o0.contains(x))
                .cloned(),
        );
        self.merged.set_changes(path, &out);
        self.report.merged.push(SpecThreeWayChange::new(
            path,
            Some("changes"),
            "both",
            "changed",
        ));
    }

    /// A content value both sides changed: an embedded value as data, a
    /// typed leaf as a value, a text paragraph by paragraph.
    fn merge_content(&mut self, path: &str, base: &str, ours: &str, theirs: &str) {
        if let Some(def) = spec_embedded_content_at(self.o.model, path) {
            if self.merge_embedded(path, &def, base, ours, theirs) {
                return;
            }
        }
        if !is_text(&self.refl, path, None) {
            let home = self.outside_of(path);
            let block = self.conflict("Value changed", path, base, ours, theirs, path, None, None);
            self.append(home, block);
            return;
        }
        let view = self.o.view;
        let seen = |v: &str| -> String { view.map_or(v.to_string(), |f| f(v)) };
        let units =
            |v: &str| -> Vec<String> { review_pieces(v).into_iter().map(|p| p.text).collect() };
        let (bu, ou, tu) = (units(&seen(base)), units(&seen(ours)), units(&seen(theirs)));
        let (rb, ro, rt) = (units(base), units(ours), units(theirs));
        let aligned = rb.len() == bu.len() && ro.len() == ou.len() && rt.len() == tu.len();
        if !aligned || bu.len() != ou.len() || bu.len() != tu.len() {
            let kept = if self.o.conflict_keeps_ours {
                ours
            } else {
                base
            };
            let block = self.conflict(
                "Conflicting changes",
                path,
                base,
                ours,
                theirs,
                path,
                None,
                None,
            );
            let mut parts: Vec<String> = Vec::new();
            if !kept.is_empty() {
                parts.push(kept.to_string());
            }
            parts.push(block);
            self.merged.set_content(path, &parts.join("\n\n"));
            return;
        }
        let mut out: Vec<String> = Vec::new();
        for u in 0..bu.len() {
            if ou[u] == tu[u] || tu[u] == bu[u] {
                out.push(ro[u].clone());
            } else if ou[u] == bu[u] {
                out.push(rt[u].clone());
            } else {
                out.push(if self.o.conflict_keeps_ours {
                    ro[u].clone()
                } else {
                    rb[u].clone()
                });
                let block = self.conflict(
                    "Conflicting changes",
                    &format!("{}, paragraph {}", path, u),
                    &rb[u],
                    &ro[u],
                    &rt[u],
                    path,
                    None,
                    Some(u),
                );
                out.push(block);
            }
        }
        self.merged.set_content(path, &out.join("\n\n"));
        self.report
            .merged
            .push(SpecThreeWayChange::new(path, None, "both", "changed"));
    }

    /// An embedded value both sides changed, merged as data; false when one
    /// of the three does not read as YAML.
    fn merge_embedded(
        &mut self,
        path: &str,
        def: &SpecEmbeddedContent,
        base: &str,
        ours: &str,
        theirs: &str,
    ) -> bool {
        let view = self.o.view;
        // `None`: the text does not read; `Some(Null)`: no value.
        let data = |raw: &str| -> Option<Json> {
            let v = view.map_or(raw.to_string(), |f| f(raw));
            if v.is_empty() {
                return Some(Json::Null);
            }
            if is_embedded_rendition_text(&v) {
                return None;
            }
            let p = parse_embedded_yaml(&v);
            if p.ok() {
                Some(p.value)
            } else {
                None
            }
        };
        let (Some(bd), Some(od), Some(td)) = (data(base), data(ours), data(theirs)) else {
            return false;
        };
        let key = def.item_key.as_deref();
        let mut places: Vec<String> = Vec::new();
        let with_base = merge_data(&bd, &od, &td, key, "", &mut places, "base");
        let model = self.o.model;
        let text = |v: &Json| -> String {
            if *v == Json::Null {
                return String::new();
            }
            let yaml = write_embedded_yaml(v, None).trim_end().to_string();
            embedded_canonical_text(model, path, &yaml, None).unwrap_or(yaml)
        };
        if places.is_empty() {
            self.merged.set_content(path, &text(&with_base));
            self.report
                .merged
                .push(SpecThreeWayChange::new(path, None, "both", "changed"));
            return true;
        }
        let with_ours = merge_data(&bd, &od, &td, key, "", &mut Vec::new(), "ours");
        let with_theirs = merge_data(&bd, &od, &td, key, "", &mut Vec::new(), "theirs");
        let kept = if self.o.conflict_keeps_ours {
            ours.to_string()
        } else {
            text(&with_base)
        };
        self.merged.set_content(path, &kept);
        let home = self.outside_of(path);
        let block = self.conflict(
            "Conflicting changes",
            path,
            &text(&with_base),
            &text(&with_ours),
            &text(&with_theirs),
            path,
            None,
            None,
        );
        self.append(home, block);
        true
    }
}

/// `v` with every whole token of `ids` (old → new, the longest first)
/// replaced by its new id: a token is not preceded or followed by a letter,
/// digit, `_` or `-`.
fn rename_tokens(v: &str, ids: &[(String, String)]) -> String {
    let is_word = |c: char| c.is_ascii_alphanumeric() || c == '_' || c == '-';
    let mut out = String::with_capacity(v.len());
    let mut i = 0;
    let mut prev: Option<char> = None;
    'outer: while i < v.len() {
        if !prev.is_some_and(is_word) {
            for (old, new) in ids {
                if v[i..].starts_with(old.as_str()) {
                    let next = v[i + old.len()..].chars().next();
                    if !next.is_some_and(is_word) {
                        out.push_str(new);
                        i += old.len();
                        prev = old.chars().last();
                        continue 'outer;
                    }
                }
            }
        }
        let c = v[i..].chars().next().unwrap_or_default();
        out.push(c);
        prev = Some(c);
        i += c.len_utf8();
    }
    out
}

/// A JSON value as Dart's string interpolation prints it (an entry's key).
fn key_text(v: &Json) -> String {
    match v {
        Json::Str(s) => s.clone(),
        Json::Null => "null".to_string(),
        Json::Bool(b) => b.to_string(),
        other => spec_json_encode(other),
    }
}

fn entries(v: &Json) -> &[(String, Json)] {
    match v {
        Json::Object(pairs) => pairs,
        _ => &[],
    }
}

fn entry<'j>(v: &'j Json, k: &str) -> Option<&'j Json> {
    entries(v).iter().find(|(x, _)| x == k).map(|(_, v)| v)
}

/// `ours` and `theirs` (JSON data) merged against `base`: a keyed list's
/// entries by `item_key`, a mapping's entries by key, any other value whole.
/// A place both changed differently takes `prefer`'s value (`base`, `ours`
/// or `theirs`) and is added to `places` as its pointer.
fn merge_data(
    base: &Json,
    ours: &Json,
    theirs: &Json,
    item_key: Option<&str>,
    at: &str,
    places: &mut Vec<String>,
    prefer: &str,
) -> Json {
    let j = spec_json_encode;
    if j(ours) == j(theirs) || j(theirs) == j(base) {
        return ours.clone();
    }
    if j(ours) == j(base) {
        return theirs.clone();
    }
    let pick = |b: &Json, o: &Json, t: &Json| -> Json {
        match prefer {
            "ours" => o.clone(),
            "theirs" => t.clone(),
            _ => b.clone(),
        }
    };
    let is_map = |v: &Json| matches!(v, Json::Object(_));
    let is_list = |v: &Json| matches!(v, Json::Array(_));
    if is_map(ours) && is_map(theirs) && (*base == Json::Null || is_map(base)) {
        let mut keys: Vec<&String> = Vec::new();
        for (k, _) in entries(ours).iter().chain(entries(theirs)) {
            if !keys.contains(&k) {
                keys.push(k);
            }
        }
        let null = Json::Null;
        let mut out: Vec<(String, Json)> = Vec::new();
        for k in keys {
            let in_o = entry(ours, k);
            let in_t = entry(theirs, k);
            let in_b = entry(base, k);
            let v = merge_data(
                in_b.unwrap_or(&null),
                in_o.unwrap_or(&null),
                in_t.unwrap_or(&null),
                None,
                &format!("{}/{}", at, k),
                places,
                prefer,
            );
            let b_val = in_b.unwrap_or(&null);
            let removed =
                (in_o.is_none() && in_b.is_some() && j(in_t.unwrap_or(&null)) == j(b_val))
                    || (in_t.is_none() && in_b.is_some() && j(in_o.unwrap_or(&null)) == j(b_val));
            if !removed && v != Json::Null {
                out.push((k.clone(), v));
            }
        }
        return Json::Object(out);
    }
    if let Some(item_key) = item_key {
        if is_list(ours) && is_list(theirs) && (*base == Json::Null || is_list(base)) {
            let key_of = |e: &Json| -> Option<String> { entry(e, item_key).map(key_text) };
            let items = |v: &Json| -> Vec<Json> {
                match v {
                    Json::Array(a) => a.clone(),
                    _ => Vec::new(),
                }
            };
            let mut lists = vec![items(ours), items(theirs)];
            if is_list(base) {
                lists.push(items(base));
            }
            if lists.iter().any(|l| l.iter().any(|e| key_of(e).is_none())) {
                places.push(at.to_string());
                return pick(base, ours, theirs);
            }
            let by_key = |l: &[Json]| -> Vec<(String, Json)> {
                let mut out: Vec<(String, Json)> = Vec::new();
                for e in l {
                    let k = key_of(e).unwrap_or_default();
                    match out.iter_mut().find(|(x, _)| *x == k) {
                        Some(slot) => slot.1 = e.clone(),
                        None => out.push((k, e.clone())),
                    }
                }
                out
            };
            let b = by_key(&items(base));
            let o = by_key(&lists[0]);
            let t = by_key(&lists[1]);
            let get = |m: &[(String, Json)], k: &str| -> Option<Json> {
                m.iter().find(|(x, _)| x == k).map(|(_, v)| v.clone())
            };
            let mut order: Vec<String> = o.iter().map(|(k, _)| k.clone()).collect();
            for (k, _) in &t {
                if get(&o, k).is_none() {
                    order.push(k.clone());
                }
            }
            let mut out: Vec<Json> = Vec::new();
            for k in &order {
                let (ov, tv, bv) = (get(&o, k), get(&t, k), get(&b, k));
                let null = Json::Null;
                let (ovr, tvr, bvr) = (
                    ov.as_ref().unwrap_or(&null),
                    tv.as_ref().unwrap_or(&null),
                    bv.as_ref().unwrap_or(&null),
                );
                if bv.is_some() && ov.is_none() && j(tvr) == j(bvr) {
                    continue;
                }
                if bv.is_some() && tv.is_none() && j(ovr) == j(bvr) {
                    continue;
                }
                if bv.is_some() && (ov.is_none() || tv.is_none()) {
                    // Removed on one side, changed on the other.
                    places.push(format!("{}/{}", at, k));
                    let v = pick(bvr, ovr, tvr);
                    if v != Json::Null {
                        out.push(v);
                    }
                    continue;
                }
                out.push(merge_data(
                    bvr,
                    ovr,
                    tvr,
                    None,
                    &format!("{}/{}", at, k),
                    places,
                    prefer,
                ));
            }
            return Json::Array(out);
        }
    }
    places.push(at.to_string());
    pick(base, ours, theirs)
}

/// The highest `X-<n>` of the conflict blocks `doc` holds already.
fn highest_conflict_id(doc: &SpecDocument) -> u64 {
    let mut n = 0u64;
    for p in doc.content_paths() {
        let v = doc.content_or(&p);
        let mut rest = v.as_str();
        while let Some(i) = rest.find("**X-") {
            rest = &rest[i + 4..];
            let digits: String = rest.chars().take_while(|c| c.is_ascii_digit()).collect();
            if let Ok(k) = digits.parse::<u64>() {
                n = n.max(k);
            }
        }
    }
    n
}
