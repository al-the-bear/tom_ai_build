//! The semantic diff of two specification versions (RC-T1,
//! `tom_specs_release_cycles.md`) — the port of the Dart reference's
//! `spec_diff.dart`: two document sets compared document by document and
//! section by section, built on [`compare_spec_versions`].
//!
//! [`spec_diff`] is pure: it takes both sides as documents (each a list of
//! file name and document; the files of one root are fragments of one
//! document) and answers every change by document path — `added`, `removed`,
//! `moved`, `changed` — with the old and new value, a word diff for text,
//! embedded values by entry and the heading change ids of the changed
//! section beside it. [`spec_diff_markdown`] writes the report.

use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};

use crate::json::Json;
use crate::spec_change_marks::spec_change_section_of;
use crate::spec_document::SpecDocument;
use crate::spec_document_set::SpecDocumentSet;
use crate::spec_embedded_api::write_embedded_yaml;
use crate::spec_json_schema::SpecSchemaResolver;
use crate::spec_model::SpecModel;
use crate::spec_reflection::SpecReflection;
use crate::spec_review_annotations::{
    apply_inline_marks_text, mark_change_text, remove_annotation_blocks_text,
};
use crate::spec_version_compare::{
    compare_spec_versions, is_under, SpecCompareView, SpecVersionChange, SpecVersionChangeKind,
    SpecVersionValueKind,
};

/// How the inline marks of both sides are read before they are compared.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum SpecDiffMarks {
    /// Every mark accepted and every block removed.
    #[default]
    Accept,
    /// Every mark rejected and every block removed.
    Reject,
    /// As written.
    Keep,
}

impl SpecDiffMarks {
    /// The mode named `name` (`accept`, `reject`, `keep`).
    pub fn by_name(name: &str) -> Option<SpecDiffMarks> {
        match name {
            "accept" => Some(SpecDiffMarks::Accept),
            "reject" => Some(SpecDiffMarks::Reject),
            "keep" => Some(SpecDiffMarks::Keep),
            _ => None,
        }
    }

    /// The mode's name.
    pub fn name(self) -> &'static str {
        match self {
            SpecDiffMarks::Accept => "accept",
            SpecDiffMarks::Reject => "reject",
            SpecDiffMarks::Keep => "keep",
        }
    }
}

/// What happened at a place.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecDiffChangeKind {
    /// Only the later side holds it.
    Added,
    /// Only the earlier side holds it.
    Removed,
    /// A list item standing at another path (matched by its section id).
    Moved,
    /// Both hold it, different.
    Changed,
}

impl SpecDiffChangeKind {
    /// Every kind, in order.
    pub const ALL: [SpecDiffChangeKind; 4] = [
        SpecDiffChangeKind::Added,
        SpecDiffChangeKind::Removed,
        SpecDiffChangeKind::Moved,
        SpecDiffChangeKind::Changed,
    ];

    /// The kind's name.
    pub fn name(self) -> &'static str {
        match self {
            SpecDiffChangeKind::Added => "added",
            SpecDiffChangeKind::Removed => "removed",
            SpecDiffChangeKind::Moved => "moved",
            SpecDiffChangeKind::Changed => "changed",
        }
    }

    fn of(kind: SpecVersionChangeKind) -> SpecDiffChangeKind {
        match kind {
            SpecVersionChangeKind::Added => SpecDiffChangeKind::Added,
            SpecVersionChangeKind::Removed => SpecDiffChangeKind::Removed,
            SpecVersionChangeKind::Changed => SpecDiffChangeKind::Changed,
        }
    }
}

/// Why two sides are not compared.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecDiffRefusalCode {
    /// The earlier side's documents do not form a document set.
    FromDocuments,
    /// The later side's documents do not form a document set.
    ToDocuments,
}

impl SpecDiffRefusalCode {
    /// The code's name.
    pub fn name(self) -> &'static str {
        match self {
            SpecDiffRefusalCode::FromDocuments => "fromDocuments",
            SpecDiffRefusalCode::ToDocuments => "toDocuments",
        }
    }
}

/// Two sides [`spec_diff`] does not compare.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecDiffRefusal {
    /// Why.
    pub code: SpecDiffRefusalCode,
    /// The refusal of the document set (its JSON form), or `Json::Null`.
    pub set: Json,
    /// What is wrong, in words.
    pub message: String,
}

impl SpecDiffRefusal {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("code".into(), Json::Str(self.code.name().into())),
            ("set".into(), self.set.clone()),
            ("message".into(), Json::Str(self.message.clone())),
        ])
    }
}

impl std::fmt::Display for SpecDiffRefusal {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "SpecDiffRefusal({}): {}", self.code.name(), self.message)
    }
}

/// One change of the diff.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecDiffChange {
    /// The place: a value's path, an item's path (its later one for a move).
    pub path: String,
    /// What happened.
    pub kind: SpecDiffChangeKind,
    /// A form field's name; `@headline`, `@codeSpec`, `@units`,
    /// `@sectionId`; for an embedded value `#<key><pointer>` or the pointer.
    pub field: Option<String>,
    /// For a move: the earlier path.
    pub from: Option<String>,
    /// For a move: the later path.
    pub to: Option<String>,
    /// The value before (`Json::Null` when added).
    pub old_value: Json,
    /// The value after (`Json::Null` when removed).
    pub new_value: Json,
    /// For a changed text: the later text with its differences marked.
    pub text_diff: Option<String>,
    /// The heading change ids of the section the change belongs to.
    pub change_ids: Option<Vec<String>>,
    /// The section the change belongs to (its group in the report).
    pub section: String,
}

impl SpecDiffChange {
    fn new(path: &str, kind: SpecDiffChangeKind, section: &str) -> SpecDiffChange {
        SpecDiffChange {
            path: path.to_string(),
            kind,
            field: None,
            from: None,
            to: None,
            old_value: Json::Null,
            new_value: Json::Null,
            text_diff: None,
            change_ids: None,
            section: section.to_string(),
        }
    }

    /// The canonical JSON form: `path` and `kind`, then each other key that
    /// has a value.
    pub fn to_json(&self) -> Json {
        let mut o: Vec<(String, Json)> = vec![
            ("path".into(), Json::Str(self.path.clone())),
            ("kind".into(), Json::Str(self.kind.name().into())),
        ];
        if let Some(f) = &self.field {
            o.push(("field".into(), Json::Str(f.clone())));
        }
        if let Some(f) = &self.from {
            o.push(("from".into(), Json::Str(f.clone())));
        }
        if let Some(t) = &self.to {
            o.push(("to".into(), Json::Str(t.clone())));
        }
        if self.old_value != Json::Null {
            o.push(("old".into(), self.old_value.clone()));
        }
        if self.new_value != Json::Null {
            o.push(("new".into(), self.new_value.clone()));
        }
        if let Some(t) = &self.text_diff {
            o.push(("textDiff".into(), Json::Str(t.clone())));
        }
        if let Some(ids) = &self.change_ids {
            o.push((
                "changeIds".into(),
                Json::Array(ids.iter().map(|i| Json::Str(i.clone())).collect()),
            ));
        }
        Json::Object(o)
    }
}

/// One document of the diff.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecDiffDocument {
    /// Its name: the first fragment's file name (the later side's).
    pub document: String,
    /// Its root's section id (`SBP`).
    pub root: String,
    /// Its changes, by path.
    pub changes: Vec<SpecDiffChange>,
}

impl SpecDiffDocument {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("document".into(), Json::Str(self.document.clone())),
            ("root".into(), Json::Str(self.root.clone())),
            (
                "changes".into(),
                Json::Array(self.changes.iter().map(|c| c.to_json()).collect()),
            ),
        ])
    }
}

/// What [`spec_diff`] answers.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecDiff {
    /// The earlier side, as named.
    pub from: String,
    /// The later side, as named.
    pub to: String,
    /// Every document either side holds, the later side's first.
    pub documents: Vec<SpecDiffDocument>,
}

impl SpecDiff {
    /// How many changes of each kind (`added`, `removed`, `moved`,
    /// `changed`), and in all (`total`).
    pub fn counts(&self) -> Vec<(String, usize)> {
        let mut c: Vec<(String, usize)> = SpecDiffChangeKind::ALL
            .iter()
            .map(|k| (k.name().to_string(), 0))
            .collect();
        let mut total = 0;
        for d in &self.documents {
            for ch in &d.changes {
                if let Some(slot) = c.iter_mut().find(|(k, _)| k == ch.kind.name()) {
                    slot.1 += 1;
                }
                total += 1;
            }
        }
        c.push(("total".into(), total));
        c
    }

    fn count(&self, name: &str) -> usize {
        self.counts()
            .into_iter()
            .find(|(k, _)| k == name)
            .map_or(0, |(_, v)| v)
    }

    /// Whether the two sides are equal.
    pub fn is_empty(&self) -> bool {
        self.documents.iter().all(|d| d.changes.is_empty())
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("from".into(), Json::Str(self.from.clone())),
            ("to".into(), Json::Str(self.to.clone())),
            (
                "documents".into(),
                Json::Array(self.documents.iter().map(|d| d.to_json()).collect()),
            ),
            (
                "counts".into(),
                Json::Object(
                    self.counts()
                        .into_iter()
                        .map(|(k, v)| (k, Json::Int(v as i64)))
                        .collect(),
                ),
            ),
        ])
    }
}

/// The options of [`spec_diff`].
#[derive(Debug, Clone, Copy)]
pub struct SpecDiffOptions<'a> {
    /// The earlier side's name (default `from`).
    pub from_label: &'a str,
    /// The later side's name (default `to`).
    pub to_label: &'a str,
    /// How the inline marks are read (default accept).
    pub marks: SpecDiffMarks,
    /// Keeps the changes at or below this document path.
    pub path: Option<&'a str>,
    /// The resolver of the embedded members' schemas.
    pub schemas: Option<&'a SpecSchemaResolver>,
}

impl Default for SpecDiffOptions<'_> {
    fn default() -> Self {
        SpecDiffOptions {
            from_label: "from",
            to_label: "to",
            marks: SpecDiffMarks::Accept,
            path: None,
            schemas: None,
        }
    }
}

/// The semantic diff of `from` and `to` (each a list of file name and
/// document; the files of one root are fragments of one document, assembled
/// first — refused `fromDocuments` / `toDocuments`): documents matched by
/// their root; each side's inline marks read as `marks` says; each pair
/// compared value by value ([`compare_spec_versions`]), items of one side
/// only added / removed, items standing at another path moved (also to
/// another list by their stored section id), a renamed item's section id
/// changed (`@sectionId`); `path` keeps the changes at or below a document
/// path; beside each change the heading change ids of its section.
pub fn spec_diff(
    model: &SpecModel,
    from: Vec<(String, SpecDocument)>,
    to: Vec<(String, SpecDocument)>,
    options: &SpecDiffOptions<'_>,
) -> Result<SpecDiff, SpecDiffRefusal> {
    let assemble = |docs: Vec<(String, SpecDocument)>, code: SpecDiffRefusalCode| {
        SpecDocumentSet::from_fragments(model, docs).map_err(|e| SpecDiffRefusal {
            code,
            set: e.to_json(),
            message: format!(
                "the {} documents do not form a set: {}",
                if code == SpecDiffRefusalCode::FromDocuments {
                    options.from_label
                } else {
                    options.to_label
                },
                e.message
            ),
        })
    };
    let from_set = assemble(from, SpecDiffRefusalCode::FromDocuments)?;
    let to_set = assemble(to, SpecDiffRefusalCode::ToDocuments)?;
    let refl = SpecReflection::new(model);
    let empty = SpecDocument::new();
    let mut pairs: Vec<(String, String, &SpecDocument, &SpecDocument)> = Vec::new();
    for name in to_set.names() {
        let root = to_set.root_of(&name);
        let before = match from_set.name_of(&root) {
            None => &empty,
            Some(old) => from_set.get(&old).unwrap_or(&empty),
        };
        let after = to_set.get(&name).unwrap_or(&empty);
        pairs.push((name, root, before, after));
    }
    for name in from_set.names() {
        let root = from_set.root_of(&name);
        if to_set.name_of(&root).is_some() {
            continue;
        }
        let before = from_set.get(&name).unwrap_or(&empty);
        pairs.push((name, root, before, &empty));
    }

    let mut documents = Vec::new();
    for (name, root_type, before, after) in pairs {
        let a = resolved(before, options.marks);
        let b = resolved(after, options.marks);
        let changes = diff_document(model, &a, &b, options.schemas);
        let kept: Vec<SpecDiffChange> = match options.path {
            None => changes,
            Some(p) => changes
                .into_iter()
                .filter(|c| {
                    is_under(&c.path, p) || c.from.as_deref().is_some_and(|f| is_under(f, p))
                })
                .collect(),
        };
        let root = match model.root_by_type(&root_type) {
            Ok(r) => refl.root_segment(r),
            Err(_) => root_type.clone(),
        };
        documents.push(SpecDiffDocument {
            document: name,
            root,
            changes: kept,
        });
    }
    Ok(SpecDiff {
        from: options.from_label.to_string(),
        to: options.to_label.to_string(),
        documents,
    })
}

/// A copy of `doc` with every text read as `marks` says.
fn resolved(doc: &SpecDocument, marks: SpecDiffMarks) -> SpecDocument {
    if marks == SpecDiffMarks::Keep {
        return doc.clone();
    }
    let accept = marks == SpecDiffMarks::Accept;
    let read = |v: &str| -> String {
        if v.contains('{') || v.contains('>') {
            apply_inline_marks_text(&remove_annotation_blocks_text(v), accept)
        } else {
            v.to_string()
        }
    };
    let mut copy = SpecDocument::new();
    copy.load_json(&doc.to_json());
    for p in copy.content_paths() {
        let v = read(&copy.content_or(&p));
        copy.set_content(&p, &v);
    }
    for p in copy.form_paths() {
        for f in copy.form_field_names(&p) {
            let v = read(&copy.form_field_or(&p, &f));
            copy.set_form_field(&p, &f, &v);
        }
    }
    for p in copy.headline_paths() {
        let v = read(&copy.headline_or(&p));
        copy.set_headline(&p, &v);
    }
    copy
}

fn change_ids(d: &SpecDocument, section: &str) -> Option<Vec<String>> {
    match d.changes(section) {
        Some(v) if !v.is_empty() => Some(v),
        _ => None,
    }
}

/// One value change of the comparison as diff changes.
fn emit_value(
    out: &mut Vec<SpecDiffChange>,
    a: &SpecDocument,
    b: &SpecDocument,
    c: &SpecVersionChange,
    at: Option<&str>,
    section: Option<&str>,
) {
    let p = at.unwrap_or(&c.path);
    let s = section.unwrap_or(&c.section);
    let removed = c.kind == SpecVersionChangeKind::Removed;
    let ids = change_ids(if removed { a } else { b }, s);
    if let Some(entries) = &c.embedded {
        if !entries.is_empty() {
            for e in entries {
                let mut ch = SpecDiffChange::new(p, SpecDiffChangeKind::of(e.kind), s);
                ch.field = Some(match &e.key {
                    None => e.pointer.clone(),
                    Some(k) => format!("#{}{}", k, e.pointer),
                });
                ch.old_value = e.old_value.clone();
                ch.new_value = e.new_value.clone();
                ch.change_ids = ids.clone();
                out.push(ch);
            }
            return;
        }
    }
    let text = matches!(
        c.what,
        SpecVersionValueKind::Content
            | SpecVersionValueKind::FormField
            | SpecVersionValueKind::Headline
    );
    let mut ch = SpecDiffChange::new(p, SpecDiffChangeKind::of(c.kind), s);
    ch.field = c.field.clone();
    ch.old_value = c.old_value.clone().map_or(Json::Null, Json::Str);
    ch.new_value = c.new_value.clone().map_or(Json::Null, Json::Str);
    if text && c.kind == SpecVersionChangeKind::Changed {
        if let (Some(o), Some(n)) = (&c.old_value, &c.new_value) {
            ch.text_diff = Some(mark_change_text(o, n).text);
        }
    }
    ch.change_ids = ids;
    out.push(ch);
}

/// The changes of `b` against `a`, one document's two versions.
fn diff_document(
    model: &SpecModel,
    a: &SpecDocument,
    b: &SpecDocument,
    schemas: Option<&SpecSchemaResolver>,
) -> Vec<SpecDiffChange> {
    let cmp = compare_spec_versions(a, b, Some(model), SpecCompareView::Raw, schemas);
    let mut out: Vec<SpecDiffChange> = Vec::new();

    // Items of one side only whose stored section id the other side holds
    // elsewhere: moved to another list.
    let mut added: HashMap<String, &SpecVersionChange> = HashMap::new();
    let mut removed: HashMap<String, &SpecVersionChange> = HashMap::new();
    let mut added_twice: HashSet<String> = HashSet::new();
    let mut removed_twice: HashSet<String> = HashSet::new();
    let item_id = |c: &SpecVersionChange| -> Option<String> {
        if c.kind == SpecVersionChangeKind::Added {
            b.item_section_id(&c.path).cloned()
        } else {
            a.item_section_id(&c.path).cloned()
        }
    };
    for c in &cmp.changes {
        if c.what != SpecVersionValueKind::Item {
            continue;
        }
        let Some(id) = item_id(c) else { continue };
        let (map, twice) = if c.kind == SpecVersionChangeKind::Added {
            (&mut added, &mut added_twice)
        } else {
            (&mut removed, &mut removed_twice)
        };
        if map.contains_key(&id) {
            twice.insert(id.clone());
        }
        map.insert(id, c);
    }
    let cross_moved: HashSet<String> = added
        .keys()
        .filter(|id| {
            removed.contains_key(*id) && !added_twice.contains(*id) && !removed_twice.contains(*id)
        })
        .cloned()
        .collect();

    for c in &cmp.changes {
        match c.what {
            SpecVersionValueKind::Order => continue,
            SpecVersionValueKind::Item => {
                let id = item_id(c);
                if let Some(id) = id.filter(|id| cross_moved.contains(id)) {
                    if c.kind == SpecVersionChangeKind::Removed {
                        continue;
                    }
                    let old = removed[&id].path.clone();
                    let mut ch = SpecDiffChange::new(&c.path, SpecDiffChangeKind::Moved, &c.path);
                    ch.from = Some(old.clone());
                    ch.to = Some(c.path.clone());
                    ch.change_ids = change_ids(b, &c.path);
                    out.push(ch);
                    for (vc, at, section) in subtree(a, &old, b, &c.path) {
                        emit_value(&mut out, a, b, &vc, Some(&at), Some(&section));
                    }
                    continue;
                }
                let mut ch =
                    SpecDiffChange::new(&c.path, SpecDiffChangeKind::of(c.kind), &c.section);
                ch.change_ids = change_ids(
                    if c.kind == SpecVersionChangeKind::Removed {
                        a
                    } else {
                        b
                    },
                    &c.section,
                );
                out.push(ch);
            }
            SpecVersionValueKind::ItemId => {
                let mut ch = SpecDiffChange::new(&c.path, SpecDiffChangeKind::Changed, &c.section);
                ch.field = Some("@sectionId".into());
                ch.old_value = c.old_value.clone().map_or(Json::Null, Json::Str);
                ch.new_value = c.new_value.clone().map_or(Json::Null, Json::Str);
                ch.change_ids = change_ids(b, &c.section);
                out.push(ch);
            }
            _ => emit_value(&mut out, a, b, c, None, None),
        }
    }

    // Items standing at another path in the same list; an item moved only
    // because the item holding it moved is not listed again.
    let renamed = &cmp.renamed;
    for (o, n) in renamed {
        if o == n {
            continue;
        }
        let mut parent: Option<&(String, String)> = None;
        for r in renamed {
            if r.0 != *o
                && o.starts_with(&format!("{}/", r.0))
                && parent.is_none_or(|p| r.0.len() > p.0.len())
            {
                parent = Some(r);
            }
        }
        if let Some((pk, pv)) = parent {
            if format!("{}{}", pv, &o[pk.len()..]) == *n {
                continue;
            }
        }
        let mut ch = SpecDiffChange::new(n, SpecDiffChangeKind::Moved, n);
        ch.from = Some(o.clone());
        ch.to = Some(n.clone());
        ch.change_ids = change_ids(b, n);
        out.push(ch);
    }

    // By path; on the same path in the order they were found (stable).
    out.sort_by(|x, y| x.path.cmp(&y.path));
    out
}

/// The values under `old_item` of `a` compared with those under `new_item`
/// of `b` by their place inside the item: each change with its later path
/// (the earlier one for a removal) and its section.
fn subtree(
    a: &SpecDocument,
    old_item: &str,
    b: &SpecDocument,
    new_item: &str,
) -> Vec<(SpecVersionChange, String, String)> {
    type Entry = (SpecVersionValueKind, String, Option<String>, String);
    fn values(d: &SpecDocument, item: &str) -> BTreeMap<String, Entry> {
        let mut m: BTreeMap<String, Entry> = BTreeMap::new();
        let rel = |p: &str| p[item.len()..].to_string();
        for p in d.content_paths() {
            if !is_under(&p, item) {
                continue;
            }
            let v = d.content_or(&p);
            if v.is_empty() {
                continue;
            }
            m.insert(
                format!("c{}", rel(&p)),
                (SpecVersionValueKind::Content, p.clone(), None, v),
            );
        }
        for p in d.form_paths() {
            if !is_under(&p, item) {
                continue;
            }
            for f in d.form_field_names(&p) {
                let v = d.form_field_or(&p, &f);
                if v.is_empty() {
                    continue;
                }
                m.insert(
                    format!("f{}\u{0}{}", rel(&p), f),
                    (SpecVersionValueKind::FormField, p.clone(), Some(f), v),
                );
            }
        }
        let others: [(char, SpecVersionValueKind, &str); 3] = [
            ('h', SpecVersionValueKind::Headline, "@headline"),
            ('s', SpecVersionValueKind::CodeSpec, "@codeSpec"),
            ('u', SpecVersionValueKind::Units, "@units"),
        ];
        for (tag, what, field) in others {
            let paths = match what {
                SpecVersionValueKind::Headline => d.headline_paths(),
                SpecVersionValueKind::CodeSpec => d.code_spec_paths(),
                _ => d.units_paths(),
            };
            for p in paths {
                if !is_under(&p, item) {
                    continue;
                }
                let v = match what {
                    SpecVersionValueKind::Headline => d.headline_or(&p),
                    SpecVersionValueKind::CodeSpec => d.code_spec_or(&p),
                    _ => d.units_or(&p),
                };
                if v.is_empty() {
                    continue;
                }
                m.insert(
                    format!("{}{}", tag, rel(&p)),
                    (what, p.clone(), Some(field.to_string()), v),
                );
            }
        }
        m
    }

    let before = values(a, old_item);
    let after = values(b, new_item);
    let keys: BTreeSet<&String> = before.keys().chain(after.keys()).collect();
    let mut out = Vec::new();
    for k in keys {
        let x = before.get(k);
        let y = after.get(k);
        if let (Some(x), Some(y)) = (x, y) {
            if x.3 == y.3 {
                continue;
            }
        }
        let kind = if x.is_none() {
            SpecVersionChangeKind::Added
        } else if y.is_none() {
            SpecVersionChangeKind::Removed
        } else {
            SpecVersionChangeKind::Changed
        };
        let e = y.or(x).expect("one side holds it");
        let at = e.1.clone();
        let section = spec_change_section_of(&at);
        let group = match e.0 {
            SpecVersionValueKind::Headline
            | SpecVersionValueKind::CodeSpec
            | SpecVersionValueKind::Units => at.clone(),
            _ => section.clone(),
        };
        out.push((
            SpecVersionChange {
                kind,
                what: e.0,
                path: at.clone(),
                from_path: x.map(|x| x.1.clone()),
                field: e.2.clone(),
                section,
                section_id: None,
                old_value: x.map(|x| x.3.clone()),
                new_value: y.map(|y| y.3.clone()),
                embedded: None,
            },
            at,
            group,
        ));
    }
    out
}

// ---------------------------------------------------------------------------
// The report
// ---------------------------------------------------------------------------

/// `diff` as a Markdown report: a header with the two sides and the counts,
/// then per document and per section its changes, each with its old and new
/// value and its text diff.
pub fn spec_diff_markdown(diff: &SpecDiff) -> String {
    let mut b = String::new();
    b.push_str("# Specification Diff\n\n");
    b.push_str(&format!("From: {}\n", diff.from));
    b.push_str(&format!("To: {}\n", diff.to));
    b.push_str(&format!(
        "Summary: {} change(s): {} added, {} removed, {} moved, {} changed\n",
        diff.count("total"),
        diff.count("added"),
        diff.count("removed"),
        diff.count("moved"),
        diff.count("changed")
    ));
    for d in &diff.documents {
        b.push_str(&format!("\n## {} ({})\n\n", d.document, d.root));
        if d.changes.is_empty() {
            b.push_str("No change.\n");
            continue;
        }
        let mut sections: Vec<(String, Vec<&SpecDiffChange>)> = Vec::new();
        for c in &d.changes {
            match sections.iter_mut().find(|(s, _)| *s == c.section) {
                Some(slot) => slot.1.push(c),
                None => sections.push((c.section.clone(), vec![c])),
            }
        }
        let mut first = true;
        for (section, changes) in &sections {
            if !first {
                b.push('\n');
            }
            first = false;
            b.push_str(&format!("### `{}`\n", section));
            if let Some(ids) = &changes[0].change_ids {
                b.push_str(&format!("\nChange ids: {}\n", ids.join(", ")));
            }
            for c in changes {
                b.push_str(&format!("\n- {}\n", describe(c)));
                if c.old_value != Json::Null {
                    b.push_str(&format!("{}\n", value_line("Old", &c.old_value)));
                }
                if c.new_value != Json::Null {
                    b.push_str(&format!("{}\n", value_line("New", &c.new_value)));
                }
                if let Some(t) = &c.text_diff {
                    b.push_str(&format!("{}\n", value_line("Diff", &Json::Str(t.clone()))));
                }
            }
        }
    }
    b
}

fn describe(c: &SpecDiffChange) -> String {
    let place = match &c.field {
        None => format!("`{}`", c.path),
        Some(f) => format!("`{}` `{}`", c.path, f),
    };
    match c.kind {
        SpecDiffChangeKind::Moved => format!(
            "**moved** `{}` → `{}`",
            c.from.as_deref().unwrap_or("null"),
            c.to.as_deref().unwrap_or("null")
        ),
        k => format!("**{}** {}", k.name(), place),
    }
}

/// A value under a change: one line inline, several lines fenced.
fn value_line(label: &str, value: &Json) -> String {
    let text = match value {
        Json::Str(s) => s.clone(),
        other => write_embedded_yaml(other, None).trim_end().to_string(),
    };
    if !text.contains('\n') {
        return format!("  - {}: {}", label, text);
    }
    let mut longest = 0;
    for line in text.split('\n') {
        let t = line.trim_start();
        let n = t.chars().take_while(|c| *c == '`').count();
        if n > longest {
            longest = n;
        }
    }
    let fence = "`".repeat(if longest + 1 < 3 { 3 } else { longest + 1 });
    let body: Vec<String> = text
        .split('\n')
        .map(|l| {
            if l.is_empty() {
                String::new()
            } else {
                format!("    {}", l)
            }
        })
        .collect();
    format!(
        "  - {}:\n\n    {}text\n{}\n    {}",
        label,
        fence,
        body.join("\n"),
        fence
    )
}
