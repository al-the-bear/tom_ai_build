//! Two versions of one TomSpecs document compared value by value
//! (`tom_specs_release_cycles.md` §RCY-MRK-RND; the change report format,
//! `tom_specs_change_report.md`) — the port of the Dart reference's
//! `spec_version_compare.dart`.
//!
//! [`compare_spec_versions`] works per document and per section, never on the
//! whole document's text: content values, form fields by name, headlines,
//! `codeSpec` and `units`, list items matched by their section id, and
//! embedded values (SOM §11.3 rule 7) by their entries' item key. Every
//! change is `added`, `removed` or `changed`. The round end and the semantic
//! diff build on its result.

use std::collections::{BTreeSet, HashMap, HashSet};
use std::rc::Rc;

use crate::json::Json;
use crate::spec_change_marks::spec_change_section_of;
use crate::spec_document::SpecDocument;
use crate::spec_embedded::{parse_embedded_yaml, SpecEmbeddedContent};
use crate::spec_embedded_api::{is_embedded_rendition_text, spec_embedded_content_at};
use crate::spec_json_schema::{dart_to_string, SpecSchemaResolver};
use crate::spec_meta::{SomMetaNode, SomMetaTree};
use crate::spec_meta_bridge::build_som_meta_tree;
use crate::spec_model::SpecModel;
use crate::spec_reflection::SpecReflection;
use crate::spec_review_annotations::{
    apply_inline_marks_text, release_clean_text, remove_annotation_blocks_text,
    K_SPEC_HEADLINE_FIELD,
};
use crate::spec_section_id::effective_list_item_section_id;
use crate::spec_value_markdown::{spec_normalize_value_markdown, spec_value_is_markdown};

/// How [`compare_spec_versions`] reads a value before it compares it.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecCompareView {
    /// As the release has it: every release change mark accepted, every
    /// review mark rejected, the comment, question and conflict blocks
    /// removed (SOM §11.9.3, §11.9.5).
    Release,
    /// As written: marks and annotation blocks are part of the text.
    Raw,
}

impl SpecCompareView {
    /// The view's name (`release`, `raw`).
    pub fn name(self) -> &'static str {
        match self {
            SpecCompareView::Release => "release",
            SpecCompareView::Raw => "raw",
        }
    }

    /// The view named `name`.
    pub fn by_name(name: &str) -> Option<SpecCompareView> {
        match name {
            "release" => Some(SpecCompareView::Release),
            "raw" => Some(SpecCompareView::Raw),
            _ => None,
        }
    }
}

/// What happened to a value, an item or a list.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecVersionChangeKind {
    /// It is in the later version only.
    Added,
    /// It is in the earlier version only.
    Removed,
    /// It is in both, different.
    Changed,
}

impl SpecVersionChangeKind {
    /// The kind's name.
    pub fn name(self) -> &'static str {
        match self {
            SpecVersionChangeKind::Added => "added",
            SpecVersionChangeKind::Removed => "removed",
            SpecVersionChangeKind::Changed => "changed",
        }
    }
}

/// What a [`SpecVersionChange`] is about, in the order changes sort by.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub enum SpecVersionValueKind {
    /// A content or scalar leaf; an embedded value too.
    Content,
    /// A form field, by its name.
    FormField,
    /// A stored headline.
    Headline,
    /// A section's `codeSpec` routing marker.
    CodeSpec,
    /// A section's generation units.
    Units,
    /// A list item, added or removed with everything under it.
    Item,
    /// A list item kept whose section id changed (a rename).
    ItemId,
    /// A list whose items kept in both versions stand in another order.
    Order,
}

impl SpecVersionValueKind {
    /// The kind's name.
    pub fn name(self) -> &'static str {
        match self {
            SpecVersionValueKind::Content => "content",
            SpecVersionValueKind::FormField => "formField",
            SpecVersionValueKind::Headline => "headline",
            SpecVersionValueKind::CodeSpec => "codeSpec",
            SpecVersionValueKind::Units => "units",
            SpecVersionValueKind::Item => "item",
            SpecVersionValueKind::ItemId => "itemId",
            SpecVersionValueKind::Order => "order",
        }
    }
}

/// One change of an embedded value (SOM §11.3 rule 7), by the item key of
/// its entry.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecEmbeddedChange {
    /// What happened.
    pub kind: SpecVersionChangeKind,
    /// The entry's item-key value (`DEP-2`), or `None` when the value is no
    /// list keyed by an item key.
    pub key: Option<String>,
    /// The JSON Pointer of the place inside the entry (or the value): `""`
    /// for the whole entry.
    pub pointer: String,
    /// The value before; `Json::Null` when added.
    pub old_value: Json,
    /// The value after; `Json::Null` when removed.
    pub new_value: Json,
}

impl SpecEmbeddedChange {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("kind".into(), Json::Str(self.kind.name().into())),
            ("key".into(), opt_str(self.key.as_deref())),
            ("pointer".into(), Json::Str(self.pointer.clone())),
            ("old".into(), self.old_value.clone()),
            ("new".into(), self.new_value.clone()),
        ])
    }
}

/// One change between two versions of a document.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecVersionChange {
    /// What happened.
    pub kind: SpecVersionChangeKind,
    /// What it is about.
    pub what: SpecVersionValueKind,
    /// The value's path in the later version (the earlier one for a removal).
    pub path: String,
    /// The same place's path in the earlier version, `None` when added.
    pub from_path: Option<String>,
    /// A form field's name; `@headline`, `@codeSpec`, `@units`; `None` else.
    pub field: Option<String>,
    /// The section the change belongs to (SOM §11.2).
    pub section: String,
    /// For an item or an item id: the item's section id.
    pub section_id: Option<String>,
    /// The text before as written (`None` when added).
    pub old_value: Option<String>,
    /// The text after as written (`None` when removed).
    pub new_value: Option<String>,
    /// For an embedded value: its changes by entry.
    pub embedded: Option<Vec<SpecEmbeddedChange>>,
}

impl SpecVersionChange {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("kind".into(), Json::Str(self.kind.name().into())),
            ("what".into(), Json::Str(self.what.name().into())),
            ("path".into(), Json::Str(self.path.clone())),
            ("fromPath".into(), opt_str(self.from_path.as_deref())),
            ("field".into(), opt_str(self.field.as_deref())),
            ("section".into(), Json::Str(self.section.clone())),
            ("sectionId".into(), opt_str(self.section_id.as_deref())),
            ("old".into(), opt_str(self.old_value.as_deref())),
            ("new".into(), opt_str(self.new_value.as_deref())),
            (
                "embedded".into(),
                match &self.embedded {
                    None => Json::Null,
                    Some(e) => Json::Array(e.iter().map(|x| x.to_json()).collect()),
                },
            ),
        ])
    }
}

/// What [`compare_spec_versions`] answers.
#[derive(Debug, Clone, PartialEq, Default)]
pub struct SpecVersionComparison {
    /// Every change, ordered by path, then the kind of value, then the field.
    pub changes: Vec<SpecVersionChange>,
    /// The items matched in both versions whose path differs: earlier path →
    /// later path, by the earlier path.
    pub renamed: Vec<(String, String)>,
}

impl SpecVersionComparison {
    /// Whether the two versions are equal (as the view reads them).
    pub fn is_empty(&self) -> bool {
        self.changes.is_empty()
    }

    /// The later path of the earlier path `old`, when the item was renamed.
    pub fn renamed_to(&self, old: &str) -> Option<&str> {
        self.renamed
            .iter()
            .find(|(k, _)| k == old)
            .map(|(_, v)| v.as_str())
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            (
                "changes".into(),
                Json::Array(self.changes.iter().map(|c| c.to_json()).collect()),
            ),
            (
                "renamed".into(),
                Json::Object(
                    self.renamed
                        .iter()
                        .map(|(k, v)| (k.clone(), Json::Str(v.clone())))
                        .collect(),
                ),
            ),
        ])
    }
}

fn opt_str(v: Option<&str>) -> Json {
    v.map(|s| Json::Str(s.to_string())).unwrap_or(Json::Null)
}

/// `value` read as `view` reads it ([`SpecCompareView`]).
pub fn spec_compare_view_text(value: &str, view: SpecCompareView) -> String {
    match view {
        SpecCompareView::Raw => value.to_string(),
        SpecCompareView::Release => {
            if value.contains('{') || value.contains('>') {
                release_clean_text(&remove_annotation_blocks_text(value))
            } else {
                value.to_string()
            }
        }
    }
}

/// `value` as the round began: every inline mark rejected and every
/// comment, question and conflict block removed.
pub fn spec_round_original_text(value: &str) -> String {
    if value.contains('{') || value.contains('>') {
        apply_inline_marks_text(&remove_annotation_blocks_text(value), false)
    } else {
        value.to_string()
    }
}

pub(crate) fn is_under(path: &str, prefix: &str) -> bool {
    path == prefix
        || (path.len() > prefix.len()
            && path.starts_with(prefix)
            && path.as_bytes()[prefix.len()] == b'/')
}

/// Which store a value kind reads.
fn read_store(what: SpecVersionValueKind, d: &SpecDocument, p: &str) -> Option<String> {
    match what {
        SpecVersionValueKind::Content => d.content(p).cloned(),
        SpecVersionValueKind::Headline => d.headline(p).cloned(),
        SpecVersionValueKind::CodeSpec => d.code_spec(p).cloned(),
        SpecVersionValueKind::Units => d.units(p).cloned(),
        _ => None,
    }
}

struct Cmp<'a> {
    from: &'a SpecDocument,
    to: &'a SpecDocument,
    model: Option<&'a SpecModel>,
    view: SpecCompareView,
    reflection: Option<SpecReflection<'a>>,
    embedded_defs: HashMap<String, Option<SpecEmbeddedContent>>,
    inverse: Vec<(String, String)>,
    forward: Vec<(String, String)>,
    kept: HashSet<String>,
    added: Vec<String>,
    old_items_all: HashSet<String>,
    changes: Vec<SpecVersionChange>,
}

impl<'a> Cmp<'a> {
    fn old_of(&self, p: &str) -> String {
        renamed_path(&self.inverse, p)
    }

    fn new_of(&self, p: &str) -> String {
        renamed_path(&self.forward, p)
    }

    fn under_added(&self, p: &str) -> bool {
        self.added.iter().any(|a| is_under(p, a))
    }

    /// Whether every item an earlier path lies under is kept.
    fn live_old(&self, old: &str) -> bool {
        let mut prefix = String::new();
        for s in old.split('/') {
            if prefix.is_empty() {
                prefix = s.to_string();
            } else {
                prefix.push('/');
                prefix.push_str(s);
            }
            if self.old_items_all.contains(&prefix) && !self.kept.contains(&prefix) {
                return false;
            }
        }
        true
    }

    fn embedded_at(&mut self, p: &str) -> Option<SpecEmbeddedContent> {
        let model = self.model?;
        self.embedded_defs
            .entry(p.to_string())
            .or_insert_with(|| spec_embedded_content_at(model, p))
            .clone()
    }

    fn markdown(&self, p: &str, field: Option<&str>) -> bool {
        match &self.reflection {
            Some(r) => spec_value_is_markdown(r, p, field),
            None => false,
        }
    }

    #[allow(clippy::too_many_arguments)]
    fn value(
        &mut self,
        what: SpecVersionValueKind,
        p: &str,
        field: Option<&str>,
        a: Option<String>,
        b: Option<String>,
        old: &str,
    ) {
        let na = a.unwrap_or_default();
        let nb = b.unwrap_or_default();
        let textual = matches!(
            what,
            SpecVersionValueKind::Content
                | SpecVersionValueKind::FormField
                | SpecVersionValueKind::Headline
        );
        let va = if textual {
            spec_compare_view_text(&na, self.view)
        } else {
            na.clone()
        };
        let vb = if textual {
            spec_compare_view_text(&nb, self.view)
        } else {
            nb.clone()
        };
        let def = if what == SpecVersionValueKind::Content {
            self.embedded_at(p)
        } else {
            None
        };
        let mut embedded: Option<Vec<SpecEmbeddedChange>> = None;
        if let Some(def) = &def {
            if !va.is_empty() && !vb.is_empty() {
                if let (Some(pa), Some(pb)) = (read_embedded(&va), read_embedded(&vb)) {
                    let e = diff_embedded_values(&pb, &pa, def.item_key.as_deref());
                    if e.is_empty() {
                        return;
                    }
                    embedded = Some(e);
                }
            }
        }
        if embedded.is_none() && va == vb {
            return;
        }
        if embedded.is_none()
            && what != SpecVersionValueKind::Headline
            && textual
            && self.markdown(p, field)
            && spec_normalize_value_markdown(&va) == spec_normalize_value_markdown(&vb)
        {
            return;
        }
        let kind = if nb.is_empty() {
            SpecVersionChangeKind::Added
        } else if na.is_empty() {
            SpecVersionChangeKind::Removed
        } else {
            SpecVersionChangeKind::Changed
        };
        let at = if kind == SpecVersionChangeKind::Removed {
            old.to_string()
        } else {
            p.to_string()
        };
        let section = match what {
            SpecVersionValueKind::Content | SpecVersionValueKind::FormField => {
                spec_change_section_of(&at)
            }
            _ => at.clone(),
        };
        self.changes.push(SpecVersionChange {
            kind,
            what,
            path: at,
            from_path: if kind == SpecVersionChangeKind::Added {
                None
            } else {
                Some(old.to_string())
            },
            field: field.map(str::to_string),
            section,
            section_id: None,
            old_value: if nb.is_empty() { None } else { Some(nb) },
            new_value: if na.is_empty() { None } else { Some(na) },
            embedded,
        });
    }

    fn store(
        &mut self,
        what: SpecVersionValueKind,
        mut new_paths: Vec<String>,
        mut old_paths: Vec<String>,
        field: Option<&str>,
    ) {
        let mut seen: HashSet<String> = HashSet::new();
        new_paths.sort();
        for p in &new_paths {
            if self.under_added(p) {
                continue;
            }
            let o = self.old_of(p);
            seen.insert(o.clone());
            let a = read_store(what, self.to, p);
            let b = read_store(what, self.from, &o);
            self.value(what, p, field, a, b, &o);
        }
        old_paths.sort();
        for o in &old_paths {
            if seen.contains(o) || !self.live_old(o) {
                continue;
            }
            let p = self.new_of(o);
            if !read_store(what, self.to, &p).unwrap_or_default().is_empty() {
                continue;
            }
            let b = read_store(what, self.from, o);
            self.value(what, &p, field, None, b, o);
        }
    }
}

/// `from` and `to`, two versions of one document, compared value by value
/// (`tom_specs_release_cycles.md` §RCY-MRK-RND): list items matched by their
/// section id (stored, else positional), then by path; the values of the
/// items both hold and of every other section compared one by one; embedded
/// values (`model` given) compared as data by entry. `view` reads each text
/// before it is compared; the change keeps both texts as written. `schemas`
/// is not needed to compare.
pub fn compare_spec_versions(
    from: &SpecDocument,
    to: &SpecDocument,
    model: Option<&SpecModel>,
    view: SpecCompareView,
    _schemas: Option<&SpecSchemaResolver>,
) -> SpecVersionComparison {
    let mut ids = ItemIds::new(model);
    let mut old_items_all = HashSet::new();
    for l in from.list_paths() {
        for i in from.list_items(&l) {
            old_items_all.insert(i);
        }
    }
    let mut x = Cmp {
        from,
        to,
        model,
        view,
        reflection: model.map(SpecReflection::new),
        embedded_defs: HashMap::new(),
        inverse: Vec::new(),
        forward: Vec::new(),
        kept: HashSet::new(),
        added: Vec::new(),
        old_items_all,
        changes: Vec::new(),
    };

    // --- the items ---------------------------------------------------------
    let mut lists = to.list_paths();
    lists.sort_by(|a, b| by_depth(a, b));
    for list in &lists {
        if x.under_added(list) {
            continue;
        }
        let old_list = x.old_of(list);
        let old_items = from.list_items(&old_list);
        let new_items = to.list_items(list);
        let mut by_id: HashMap<String, String> = HashMap::new();
        for (i, o) in old_items.iter().enumerate() {
            if let Some(id) = ids.of(from, &old_list, o, i + 1) {
                by_id.entry(id).or_insert_with(|| o.clone());
            }
        }
        let mut matched: HashMap<String, String> = HashMap::new();
        let mut claimed: HashSet<String> = HashSet::new();
        for (i, n) in new_items.iter().enumerate() {
            let id = ids.of(to, list, n, i + 1);
            if let Some(o) = id.and_then(|id| by_id.get(&id).cloned()) {
                if claimed.insert(o.clone()) {
                    matched.insert(n.clone(), o);
                }
            }
        }
        for n in &new_items {
            if matched.contains_key(n) {
                continue;
            }
            let o = x.old_of(n);
            if old_items.contains(&o) && claimed.insert(o.clone()) {
                matched.insert(n.clone(), o);
            }
        }
        let mut common: Vec<String> = Vec::new();
        for (i, item) in new_items.iter().enumerate() {
            let Some(o) = matched.get(item).cloned() else {
                x.added.push(item.clone());
                let sid = ids.of(to, list, item, i + 1);
                x.changes.push(SpecVersionChange {
                    kind: SpecVersionChangeKind::Added,
                    what: SpecVersionValueKind::Item,
                    path: item.clone(),
                    from_path: None,
                    field: None,
                    section: item.clone(),
                    section_id: sid,
                    old_value: None,
                    new_value: None,
                    embedded: None,
                });
                continue;
            };
            x.kept.insert(o.clone());
            common.push(item.clone());
            if o != *item {
                x.inverse.push((item.clone(), o.clone()));
                x.forward.push((o.clone(), item.clone()));
            }
            let oi = old_items.iter().position(|v| *v == o).map_or(0, |k| k + 1);
            let old_id = ids.of(from, &old_list, &o, oi);
            let new_id = ids.of(to, list, item, i + 1);
            if old_id != new_id {
                x.changes.push(SpecVersionChange {
                    kind: SpecVersionChangeKind::Changed,
                    what: SpecVersionValueKind::ItemId,
                    path: item.clone(),
                    from_path: Some(o.clone()),
                    field: None,
                    section: item.clone(),
                    section_id: new_id.clone(),
                    old_value: old_id,
                    new_value: new_id,
                    embedded: None,
                });
            }
        }
        // The order of the items both versions hold.
        let old_order: Vec<String> = old_items
            .iter()
            .filter(|o| claimed.contains(*o))
            .cloned()
            .collect();
        let new_order: Vec<String> = common.iter().map(|n| matched[n].clone()).collect();
        if old_order != new_order {
            let old_text: Vec<String> = old_order
                .iter()
                .map(|o| {
                    let k = old_items.iter().position(|v| v == o).map_or(0, |k| k + 1);
                    ids.of(from, &old_list, o, k).unwrap_or_else(|| o.clone())
                })
                .collect();
            let new_text: Vec<String> = common
                .iter()
                .map(|n| {
                    let k = new_items.iter().position(|v| v == n).map_or(0, |k| k + 1);
                    ids.of(to, list, n, k).unwrap_or_else(|| n.clone())
                })
                .collect();
            x.changes.push(SpecVersionChange {
                kind: SpecVersionChangeKind::Changed,
                what: SpecVersionValueKind::Order,
                path: list.clone(),
                from_path: Some(old_list.clone()),
                field: None,
                section: list.clone(),
                section_id: None,
                old_value: Some(old_text.join(",")),
                new_value: Some(new_text.join(",")),
                embedded: None,
            });
        }
    }

    // The removed items: the outermost of each removed subtree.
    let mut removed_items: Vec<String> = Vec::new();
    let mut old_lists = from.list_paths();
    old_lists.sort_by(|a, b| by_depth(a, b));
    for list in &old_lists {
        if !x.live_old(list) {
            continue;
        }
        let items = from.list_items(list);
        for (i, item) in items.iter().enumerate() {
            if x.kept.contains(item) {
                continue;
            }
            if removed_items.iter().any(|r| is_under(item, r)) {
                continue;
            }
            removed_items.push(item.clone());
            let sid = ids.of(from, list, item, i + 1);
            x.changes.push(SpecVersionChange {
                kind: SpecVersionChangeKind::Removed,
                what: SpecVersionValueKind::Item,
                path: item.clone(),
                from_path: Some(item.clone()),
                field: None,
                section: item.clone(),
                section_id: sid,
                old_value: None,
                new_value: None,
                embedded: None,
            });
        }
    }

    // --- the values --------------------------------------------------------
    x.store(
        SpecVersionValueKind::Content,
        to.content_paths(),
        from.content_paths(),
        None,
    );
    // Form fields: every field of every form path either version holds.
    let mut form_paths: BTreeSet<String> = to.form_paths().into_iter().collect();
    for o in from.form_paths() {
        if x.live_old(&o) {
            form_paths.insert(x.new_of(&o));
        }
    }
    let mut form_fields: Vec<(String, String)> = Vec::new();
    for p in &form_paths {
        if x.under_added(p) {
            continue;
        }
        let mut names: BTreeSet<String> = to.form_field_names(p).into_iter().collect();
        for f in from.form_field_names(&x.old_of(p)) {
            names.insert(f);
        }
        for f in names {
            form_fields.push((p.clone(), f));
        }
    }
    form_fields.sort();
    for (p, f) in &form_fields {
        let o = x.old_of(p);
        let a = to.form_field(p, f).cloned();
        let b = from.form_field(&o, f).cloned();
        x.value(SpecVersionValueKind::FormField, p, Some(f), a, b, &o);
    }
    x.store(
        SpecVersionValueKind::Headline,
        to.headline_paths(),
        from.headline_paths(),
        Some(K_SPEC_HEADLINE_FIELD),
    );
    x.store(
        SpecVersionValueKind::CodeSpec,
        to.code_spec_paths(),
        from.code_spec_paths(),
        Some("@codeSpec"),
    );
    x.store(
        SpecVersionValueKind::Units,
        to.units_paths(),
        from.units_paths(),
        Some("@units"),
    );

    let mut changes = x.changes;
    changes.sort_by(|a, b| {
        a.path.cmp(&b.path).then(a.what.cmp(&b.what)).then_with(|| {
            a.field
                .as_deref()
                .unwrap_or("")
                .cmp(b.field.as_deref().unwrap_or(""))
        })
    });
    let mut renamed = x.forward;
    renamed.sort();
    SpecVersionComparison { changes, renamed }
}

/// Two embedded values (the JSON data model) compared as data: with
/// `item_key`, two lists whose entries are matched by that key, else the two
/// values compared place by place from the top.
pub fn diff_embedded_values(
    from: &Json,
    to: &Json,
    item_key: Option<&str>,
) -> Vec<SpecEmbeddedChange> {
    let mut out = Vec::new();
    if let (Some(key), Json::Array(from), Json::Array(to)) = (item_key, from, to) {
        let key_of = |e: &Json| -> Option<String> {
            match e {
                Json::Object(_) => e.get(key).map(key_text),
                _ => None,
            }
        };
        let mut old_by_key: HashMap<String, usize> = HashMap::new();
        let mut old_keyless: Vec<usize> = Vec::new();
        for (i, e) in from.iter().enumerate() {
            match key_of(e) {
                Some(k) if !old_by_key.contains_key(&k) => {
                    old_by_key.insert(k, i);
                }
                _ => old_keyless.push(i),
            }
        }
        let mut matched: HashSet<usize> = HashSet::new();
        let mut keyless = 0usize;
        let mut new_seen: HashSet<String> = HashSet::new();
        for e in to {
            let mut k = key_of(e);
            let o: Option<usize>;
            match &k {
                Some(kk) if new_seen.insert(kk.clone()) => {
                    o = old_by_key.get(kk).copied();
                }
                _ => {
                    k = None;
                    o = old_keyless.get(keyless).copied();
                    keyless += 1;
                }
            }
            let Some(o) = o else {
                out.push(SpecEmbeddedChange {
                    kind: SpecVersionChangeKind::Added,
                    key: k,
                    pointer: String::new(),
                    old_value: Json::Null,
                    new_value: e.clone(),
                });
                continue;
            };
            matched.insert(o);
            diff_place(&from[o], e, "", k.as_deref(), &mut out);
        }
        for (i, e) in from.iter().enumerate() {
            if matched.contains(&i) {
                continue;
            }
            out.push(SpecEmbeddedChange {
                kind: SpecVersionChangeKind::Removed,
                key: key_of(e),
                pointer: String::new(),
                old_value: e.clone(),
                new_value: Json::Null,
            });
        }
        return out;
    }
    diff_place(from, to, "", None, &mut out);
    out
}

fn diff_place(
    from: &Json,
    to: &Json,
    pointer: &str,
    key: Option<&str>,
    out: &mut Vec<SpecEmbeddedChange>,
) {
    if let (Json::Object(f), Json::Object(t)) = (from, to) {
        for (k, v) in t {
            let p = format!("{}/{}", pointer, escape_pointer(k));
            match f.iter().find(|(fk, _)| fk == k) {
                None => out.push(SpecEmbeddedChange {
                    kind: SpecVersionChangeKind::Added,
                    key: key.map(str::to_string),
                    pointer: p,
                    old_value: Json::Null,
                    new_value: v.clone(),
                }),
                Some((_, fv)) => diff_place(fv, v, &p, key, out),
            }
        }
        for (k, v) in f {
            if t.iter().any(|(tk, _)| tk == k) {
                continue;
            }
            out.push(SpecEmbeddedChange {
                kind: SpecVersionChangeKind::Removed,
                key: key.map(str::to_string),
                pointer: format!("{}/{}", pointer, escape_pointer(k)),
                old_value: v.clone(),
                new_value: Json::Null,
            });
        }
        return;
    }
    if !embedded_values_equal(from, to) {
        out.push(SpecEmbeddedChange {
            kind: SpecVersionChangeKind::Changed,
            key: key.map(str::to_string),
            pointer: pointer.to_string(),
            old_value: from.clone(),
            new_value: to.clone(),
        });
    }
}

/// JSON equality of two embedded values: numbers by value, lists item by
/// item, mappings by key set and value (key order ignored).
pub fn embedded_values_equal(a: &Json, b: &Json) -> bool {
    match (a, b) {
        (Json::Int(x), Json::Float(y)) | (Json::Float(y), Json::Int(x)) => (*x as f64) == *y,
        (Json::Array(x), Json::Array(y)) => {
            x.len() == y.len() && x.iter().zip(y).all(|(p, q)| embedded_values_equal(p, q))
        }
        (Json::Object(x), Json::Object(y)) => {
            x.len() == y.len()
                && x.iter().all(|(k, v)| {
                    y.iter()
                        .any(|(k2, v2)| k == k2 && embedded_values_equal(v, v2))
                })
        }
        _ => a == b,
    }
}

/// The text of an item-key value: a string as it is, any other scalar as
/// Dart writes it.
fn key_text(v: &Json) -> String {
    dart_to_string(v)
}

fn escape_pointer(key: &str) -> String {
    key.replace('~', "~0").replace('/', "~1")
}

/// The embedded text `text` read, or `None` when it is rendition text or
/// does not read.
fn read_embedded(text: &str) -> Option<Json> {
    if is_embedded_rendition_text(text) {
        return None;
    }
    let parsed = parse_embedded_yaml(text);
    if parsed.ok() {
        Some(parsed.value)
    } else {
        None
    }
}

/// `path` carried through `renamed` by its longest renamed prefix.
pub(crate) fn renamed_path(renamed: &[(String, String)], path: &str) -> String {
    if renamed.is_empty() {
        return path.to_string();
    }
    let mut best: Option<&(String, String)> = None;
    for r in renamed {
        if is_under(path, &r.0) && best.is_none_or(|b| r.0.len() > b.0.len()) {
            best = Some(r);
        }
    }
    match best {
        None => path.to_string(),
        Some((old, new)) => format!("{}{}", new, &path[old.len()..]),
    }
}

fn by_depth(a: &str, b: &str) -> std::cmp::Ordering {
    let da = a.matches('/').count();
    let db = b.matches('/').count();
    da.cmp(&db).then_with(|| a.cmp(b))
}

/// The section id of the list item `item_path` of `doc` (a document of
/// `model`): its stored id, else the one its list's pattern gives its
/// position; `None` when the path names no list item of the model.
pub fn spec_list_item_section_id(
    model: &SpecModel,
    doc: &SpecDocument,
    item_path: &str,
) -> Option<String> {
    let (list, n) = split_item_path(item_path)?;
    ItemIds::new(Some(model)).of(doc, list, item_path, n)
}

/// `<list>-<n>` split into the list and the position.
fn split_item_path(item_path: &str) -> Option<(&str, usize)> {
    let dash = item_path.rfind('-')?;
    let digits = &item_path[dash + 1..];
    if digits.is_empty() || !digits.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    Some((&item_path[..dash], digits.parse().ok()?))
}

/// The list an item path `<list>-<n>` belongs to, or `None`.
pub fn spec_list_of_item(item_path: &str) -> Option<String> {
    split_item_path(item_path).map(|(l, _)| l.to_string())
}

/// The section ids of list items: stored, else the positional id the list's
/// `@SectionIdPattern` gives, else none.
pub(crate) struct ItemIds<'a> {
    model: Option<&'a SpecModel>,
    refl: Option<SpecReflection<'a>>,
    trees: HashMap<String, Rc<SomMetaTree>>,
    nodes: HashMap<String, Option<Rc<SomMetaNode>>>,
}

impl<'a> ItemIds<'a> {
    pub(crate) fn new(model: Option<&'a SpecModel>) -> ItemIds<'a> {
        ItemIds {
            model,
            refl: model.map(SpecReflection::new),
            trees: HashMap::new(),
            nodes: HashMap::new(),
        }
    }

    pub(crate) fn of(
        &mut self,
        doc: &SpecDocument,
        list: &str,
        item: &str,
        position: usize,
    ) -> Option<String> {
        if let Some(stored) = doc.item_section_id(item) {
            return Some(stored.clone());
        }
        let node = self.node(list)?;
        let mut pattern = node.section_id_pattern.clone();
        if pattern.is_empty() {
            if let Some(e) = &node.element_node {
                pattern = e.section_id_pattern.clone();
            }
        }
        let stem = if node.member_name.is_empty() {
            node.segment().to_string()
        } else {
            node.member_name.clone()
        };
        Some(effective_list_item_section_id(
            None, &pattern, position, &stem,
        ))
    }

    fn node(&mut self, list: &str) -> Option<Rc<SomMetaNode>> {
        if let Some(n) = self.nodes.get(list) {
            return n.clone();
        }
        let found = (|| {
            let model = self.model?;
            let root = self
                .refl
                .as_ref()?
                .root_for_segment(list.split('/').next().unwrap_or(""))?;
            let ty = root.type_.clone();
            if !self.trees.contains_key(&ty) {
                let tree = build_som_meta_tree(model, &ty).ok()?;
                self.trees.insert(ty.clone(), Rc::new(tree));
            }
            self.trees[&ty].by_path(list)
        })();
        self.nodes.insert(list.to_string(), found.clone());
        found
    }
}
