//! `spec_change_marks` — the write path of a release in work (SOM §11.9.3,
//! *Release change marks*; SOM §11.2, the heading change ids `changes`): the
//! section a changed value belongs to ([`spec_change_section_of`]), a
//! document as the release has it so far ([`spec_release_view`]), the one
//! writer every writer of a release goes through ([`SpecChangeWriter`]),
//! whether a write is marked at all ([`spec_change_mode_of`]) and the
//! release a `PRM` records ([`spec_release_of_prm`]).
//!
//! Every value [`SpecChangeWriter`] writes is marked against the value's
//! round original with the context's change items ([`change_mark_text`]),
//! and every section it changes accumulates the items in its heading change
//! ids — the section a value belongs to and no parent. Structural writes: a
//! new list item gets the items in its own heading's change ids and its
//! values are written plain; a removed list item puts them on the heading of
//! its list; a moved or renamed item keeps its ids and gets the items. The
//! document-set operations run plain on the release's view of a document
//! ([`spec_release_view`]) and hand the result to
//! [`SpecChangeWriter::adopt`].
//!
//! Rust holds the document apart from the writer: every operation takes the
//! document it writes (`&mut SpecDocument`), so an editor or a review that
//! owns the document can carry a writer beside it. A port of the Dart
//! reference `release/spec_change_marks.dart` by way of the Go runtime.

use std::collections::{HashMap, HashSet};

use crate::json::Json;
use crate::spec_change_items::changes_problem;
use crate::spec_document::{SpecDocument, SpecListItemMove};
use crate::spec_document_set::{
    rename_id, SpecDocumentSet, SpecDocumentSetError, SpecRenameChange,
};
use crate::spec_embedded::parse_embedded_yaml;
use crate::spec_embedded_api::{
    embedded_canonical_text, embedded_key_string, embedded_schema_view, is_embedded_rendition_text,
    spec_embedded_content_at, write_embedded_yaml, SpecEmbeddedException,
};
use crate::spec_json_schema::{SpecSchemaResolver, SpecSchemaView};
use crate::spec_model::SpecModel;
use crate::spec_reflection::SpecReflection;
use crate::spec_release::{read_spec_release, SpecRelease};
use crate::spec_review_annotations::{
    accept_release_changes_text, change_mark_text, has_release_change_marks, is_review_member_id,
    normalize_review_time, release_clean_text, system_review_time, SpecChangeMarkedText,
    SpecReviewAnnotationError, K_SPEC_HEADLINE_FIELD,
};
use crate::spec_value_markdown::spec_value_is_markdown;

/// What a release write is attributed to: the active change items, and the
/// author and time of its attribution tokens (SOM §11.9.3).
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct SpecChangeContext {
    /// The change items the write serves, as named.
    pub change_items: Vec<String>,
    /// The review member the marks are attributed to; `""` for none.
    pub author: String,
    /// The change time the marks record; `""` for the writer's clock.
    pub at: String,
}

impl SpecChangeContext {
    /// The canonical JSON form: `{changeItems, author, at}`.
    pub fn to_json(&self) -> Json {
        let opt = |s: &str| {
            if s.is_empty() {
                Json::Null
            } else {
                Json::Str(s.to_string())
            }
        };
        Json::Object(vec![
            (
                "changeItems".to_string(),
                Json::Array(
                    self.change_items
                        .iter()
                        .map(|i| Json::Str(i.clone()))
                        .collect(),
                ),
            ),
            ("author".to_string(), opt(&self.author)),
            ("at".to_string(), opt(&self.at)),
        ])
    }
}

/// Whether the writes of a release are marked ([`spec_change_mode_of`]).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecChangeMode {
    /// Values written as given: no release, a release not in work, the
    /// initial development, a release without a change set, or a released
    /// one written with `allow_released`.
    Plain,
    /// Values written as release change marks naming the context's change
    /// items, and the sections changed accumulate them in their heading
    /// change ids.
    Marked,
}

impl SpecChangeMode {
    /// `plain` or `marked`.
    pub fn name(self) -> &'static str {
        match self {
            SpecChangeMode::Plain => "plain",
            SpecChangeMode::Marked => "marked",
        }
    }
}

/// Why a write of a release is refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecChangeRefusalCode {
    /// `releasedFolder`: the release is `released` or `withdrawn`; its folder
    /// is closed to writes unless the caller passes `allow_released`.
    ReleasedFolder,
    /// `noActiveChangeItems`: the release is in work and marks its changes,
    /// but the write names no change item.
    NoActiveChangeItems,
    /// `changeItemInvalid`: a change item of the write is neither
    /// `CHI-ITEM-<n>` nor `<version>:CHI-ITEM-<n>`, or is named twice.
    ChangeItemInvalid,
    /// `reviewMarkInTheWay`: the write would change a passage a reviewer's
    /// proposal holds.
    ReviewMarkInTheWay,
}

impl SpecChangeRefusalCode {
    /// The code's name (`releasedFolder`, …).
    pub fn name(self) -> &'static str {
        match self {
            SpecChangeRefusalCode::ReleasedFolder => "releasedFolder",
            SpecChangeRefusalCode::NoActiveChangeItems => "noActiveChangeItems",
            SpecChangeRefusalCode::ChangeItemInvalid => "changeItemInvalid",
            SpecChangeRefusalCode::ReviewMarkInTheWay => "reviewMarkInTheWay",
        }
    }
}

/// A write of a release refused; nothing was written (SOM §11.9.3).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecChangeRefusal {
    /// Why.
    pub code: SpecChangeRefusalCode,
    /// What went wrong.
    pub message: String,
    /// The value's document path; `None` for none.
    pub path: Option<String>,
    /// The value's field (a form field or the headline); `None` for none.
    pub field: Option<String>,
}

impl SpecChangeRefusal {
    fn new(code: SpecChangeRefusalCode, message: impl Into<String>) -> SpecChangeRefusal {
        SpecChangeRefusal {
            code,
            message: message.into(),
            path: None,
            field: None,
        }
    }

    /// The canonical JSON form: `{code, path, field, message}`.
    pub fn to_json(&self) -> Json {
        let opt = |s: &Option<String>| s.clone().map(Json::Str).unwrap_or(Json::Null);
        Json::Object(vec![
            ("code".to_string(), Json::Str(self.code.name().to_string())),
            ("path".to_string(), opt(&self.path)),
            ("field".to_string(), opt(&self.field)),
            ("message".to_string(), Json::Str(self.message.clone())),
        ])
    }
}

impl std::fmt::Display for SpecChangeRefusal {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}", self.message)
    }
}

impl std::error::Error for SpecChangeRefusal {}

/// Why an operation of the write path of a release did not write.
#[derive(Debug, Clone, PartialEq)]
pub enum SpecChangeError {
    /// The write path refused it ([`SpecChangeRefusal`]).
    Refusal(SpecChangeRefusal),
    /// An embedded member refused the value ([`SpecEmbeddedException`]).
    Embedded(SpecEmbeddedException),
    /// A review operation refused it.
    Annotation(SpecReviewAnnotationError),
    /// Any other error, by its message.
    Other(String),
}

impl std::fmt::Display for SpecChangeError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            SpecChangeError::Refusal(r) => write!(f, "{}", r.message),
            SpecChangeError::Embedded(e) => write!(f, "{}", e.message),
            SpecChangeError::Annotation(a) => write!(f, "{}", a.message),
            SpecChangeError::Other(m) => write!(f, "{}", m),
        }
    }
}

impl std::error::Error for SpecChangeError {}

impl From<SpecChangeRefusal> for SpecChangeError {
    fn from(r: SpecChangeRefusal) -> Self {
        SpecChangeError::Refusal(r)
    }
}

impl From<SpecEmbeddedException> for SpecChangeError {
    fn from(e: SpecEmbeddedException) -> Self {
        SpecChangeError::Embedded(e)
    }
}

fn is_under(path: &str, prefix: &str) -> bool {
    path == prefix || (path.starts_with(prefix) && path[prefix.len()..].starts_with('/'))
}

/// The list an item path `<list>-<n>` belongs to; `None` when it is none.
fn list_of(item_path: &str) -> Option<&str> {
    let dash = item_path.rfind('-')?;
    let digits = &item_path[dash + 1..];
    (!digits.is_empty() && digits.bytes().all(|b| b.is_ascii_digit())).then(|| &item_path[..dash])
}

fn sorted(v: Vec<String>) -> Vec<String> {
    let mut out = v;
    out.sort();
    out.dedup();
    out
}

/// A copy of `doc`'s stores (unbound).
fn copy_of(doc: &SpecDocument) -> SpecDocument {
    let mut out = SpecDocument::new();
    out.load_json(&doc.to_json());
    out.model_version = doc.model_version.clone();
    out
}

/// `path` after `renamed`: the longest old item path it equals or lies
/// beneath is replaced.
fn renamed_path(renamed: &[(String, String)], path: &str) -> String {
    let best = renamed
        .iter()
        .enumerate()
        .filter(|(_, (from, _))| is_under(path, from))
        .max_by(|(i, a), (j, b)| a.0.len().cmp(&b.0.len()).then(j.cmp(i)))
        .map(|(i, _)| i);
    match best {
        Some(i) => format!("{}{}", renamed[i].1, &path[renamed[i].0.len()..]),
        None => path.to_string(),
    }
}

/// Sets `key` to `value` in the ordered pairs `m` (replacing in place).
fn put_pair(m: &mut Vec<(String, String)>, key: &str, value: &str) {
    match m.iter_mut().find(|(k, _)| k == key) {
        Some(slot) => slot.1 = value.to_string(),
        None => m.push((key.to_string(), value.to_string())),
    }
}

/// The section the value at `value_path` belongs to (SOM §11.2): a body
/// (`…/content`) belongs to its parent; any other value is a section of its
/// own.
pub fn spec_change_section_of(value_path: &str) -> String {
    match value_path.rfind('/') {
        Some(slash) if slash > 0 && &value_path[slash + 1..] == "content" => {
            value_path[..slash].to_string()
        }
        _ => value_path.to_string(),
    }
}

/// The section a value at `path` / `field` (`None` for content) belongs to:
/// a headline's is its own.
pub fn spec_change_section_of_field(path: &str, field: Option<&str>) -> String {
    if field == Some(K_SPEC_HEADLINE_FIELD) {
        return path.to_string();
    }
    spec_change_section_of(path)
}

/// A copy of `document` as the release has it so far: every release change
/// mark accepted, in content, form fields and headlines; the review marks
/// left as written. An embedded member of `model` (when given) is written
/// canonically again. What an operation that does not know release change
/// marks runs on before its result is adopted. The copy is unbound.
pub fn spec_release_view(
    document: &SpecDocument,
    model: Option<&SpecModel>,
    schemas: Option<&SpecSchemaResolver>,
) -> SpecDocument {
    let mut view = copy_of(document);
    for p in view.content_paths() {
        let v = view.content_or(&p);
        if !has_release_change_marks(&v) {
            continue;
        }
        let mut t = accept_release_changes_text(&v);
        if let Some(model) = model {
            if let Some(c) = embedded_canonical_text(model, &p, &t, schemas) {
                t = c;
            }
        }
        view.set_content_raw(&p, &t);
    }
    for p in view.form_paths() {
        for f in view.form_field_names(&p) {
            let v = view.form_field_or(&p, &f);
            if has_release_change_marks(&v) {
                view.set_form_field(&p, &f, &accept_release_changes_text(&v));
            }
        }
    }
    for p in view.headline_paths() {
        let v = view.headline_or(&p);
        if has_release_change_marks(&v) {
            view.set_headline(&p, &accept_release_changes_text(&v));
        }
    }
    view
}

/// The release's view of every document of a set, as it is before an
/// operation runs (`befores`, by name), and a set of copies of them the
/// operation runs on (`views`).
pub struct SpecReleaseViews<'m> {
    /// The release view of each document, by name, in set order.
    pub befores: Vec<(String, SpecDocument)>,
    /// A set of copies of the views.
    pub views: SpecDocumentSet<'m>,
}

impl SpecReleaseViews<'_> {
    /// The release view of the document `name` before the operation.
    pub fn before(&self, name: &str) -> Option<&SpecDocument> {
        self.befores.iter().find(|(n, _)| n == name).map(|(_, d)| d)
    }
}

/// The release views of `set`.
pub fn spec_release_views_of<'m>(
    set: &SpecDocumentSet<'m>,
) -> Result<SpecReleaseViews<'m>, SpecDocumentSetError> {
    let befores: Vec<(String, SpecDocument)> = set
        .names()
        .into_iter()
        .map(|n| {
            let view = spec_release_view(
                set.get(&n).expect("a named document"),
                Some(set.model),
                None,
            );
            (n, view)
        })
        .collect();
    let copies = befores
        .iter()
        .map(|(n, d)| (n.clone(), copy_of(d)))
        .collect();
    let views = SpecDocumentSet::new(set.model, copies)?;
    Ok(SpecReleaseViews { befores, views })
}

/// The one write path of a release in work. It holds what the writes are
/// attributed to and the list items it added; every operation takes the
/// document it writes.
#[derive(Debug, Clone)]
pub struct SpecChangeWriter<'m> {
    context: SpecChangeContext,
    model: Option<&'m SpecModel>,
    schemas: Option<&'m SpecSchemaResolver>,
    changed_at: String,
    added: Vec<String>,
}

impl<'m> SpecChangeWriter<'m> {
    /// A writer attributing its writes to `context`; `model`, `schemas` and
    /// `clock` may be `None` (`clock`: the time when the context names none;
    /// `None` the system clock). Refused with a [`SpecChangeRefusal`]
    /// (`noActiveChangeItems` when the context names no change item,
    /// `changeItemInvalid` when an item is not one or is named twice); an
    /// error too when the author is not a member id or the time is invalid.
    pub fn new(
        context: SpecChangeContext,
        model: Option<&'m SpecModel>,
        schemas: Option<&'m SpecSchemaResolver>,
        clock: Option<&dyn Fn() -> String>,
    ) -> Result<SpecChangeWriter<'m>, SpecChangeError> {
        let changed_at = if !context.at.is_empty() {
            normalize_review_time(&context.at).map_err(SpecChangeError::Annotation)?
        } else if let Some(clock) = clock {
            clock()
        } else {
            system_review_time()
        };
        if context.change_items.is_empty() {
            return Err(SpecChangeRefusal::new(
                SpecChangeRefusalCode::NoActiveChangeItems,
                "the release marks its changes, and the write names no change item",
            )
            .into());
        }
        let problem = changes_problem(&context.change_items);
        if !problem.is_empty() {
            return Err(SpecChangeRefusal::new(
                SpecChangeRefusalCode::ChangeItemInvalid,
                format!(
                    "the change items of the write are not a list of change items: {}",
                    problem
                ),
            )
            .into());
        }
        if !context.author.is_empty() && !is_review_member_id(&context.author) {
            return Err(SpecChangeError::Other("is not a member id".to_string()));
        }
        Ok(SpecChangeWriter {
            context,
            model,
            schemas,
            changed_at,
            added: Vec::new(),
        })
    }

    /// What the writes are attributed to.
    pub fn context(&self) -> &SpecChangeContext {
        &self.context
    }

    /// The document's model; `None` when not given.
    pub fn model(&self) -> Option<&'m SpecModel> {
        self.model
    }

    /// The change time the marks record.
    pub fn changed_at(&self) -> &str {
        &self.changed_at
    }

    /// Adds the context's change items to the heading change ids of the
    /// section `section_path` of `doc` (SOM §11.2): first-written order, no
    /// item twice.
    pub fn record_change(&self, doc: &mut SpecDocument, section_path: &str) {
        let mut ids = doc.changes(section_path).unwrap_or_default();
        let mut grew = false;
        for item in &self.context.change_items {
            if !ids.contains(item) {
                ids.push(item.clone());
                grew = true;
            }
        }
        if grew {
            doc.set_changes(section_path, &ids);
        }
    }

    fn is_new(&self, path: &str) -> bool {
        self.added.iter().any(|a| is_under(path, a))
    }

    fn is_embedded(&self, path: &str, field: Option<&str>) -> bool {
        field.is_none()
            && self
                .model
                .is_some_and(|m| spec_embedded_content_at(m, path).is_some())
    }

    fn is_markdown(&self, path: &str, field: Option<&str>) -> bool {
        self.model
            .is_some_and(|m| spec_value_is_markdown(&SpecReflection::new(m), path, field))
    }

    fn get(doc: &SpecDocument, path: &str, field: Option<&str>) -> String {
        match field {
            Some(K_SPEC_HEADLINE_FIELD) => doc.headline_or(path),
            None => doc.content_or(path),
            Some(f) => doc.form_field_or(path, f),
        }
    }

    fn set(
        doc: &mut SpecDocument,
        path: &str,
        field: Option<&str>,
        value: &str,
    ) -> Result<(), SpecChangeError> {
        match field {
            Some(K_SPEC_HEADLINE_FIELD) => doc.set_headline(path, value),
            None => doc.try_set_content(path, value)?,
            Some(f) => doc.set_form_field(path, f, value),
        }
        Ok(())
    }

    fn mark(
        &self,
        path: &str,
        field: Option<&str>,
        current: &str,
        text: &str,
    ) -> Result<SpecChangeMarkedText, SpecChangeError> {
        let r = change_mark_text(
            current,
            text,
            &self.context.change_items,
            &self.context.author,
            &self.changed_at,
            self.is_markdown(path, field),
        );
        if let Some(mark) = &r.refused_mark {
            let place = match field {
                Some(f) => format!("{} / {}", path, f),
                None => path.to_string(),
            };
            let mut refusal = SpecChangeRefusal::new(
                SpecChangeRefusalCode::ReviewMarkInTheWay,
                format!(
                    "the change at {} touches the proposal {}; decide it first, or change the \
                     text beside it",
                    place, mark
                ),
            );
            refusal.path = Some(path.to_string());
            refusal.field = field.map(str::to_string);
            return Err(refusal.into());
        }
        Ok(r)
    }

    /// Writes `text` at `path` / `field` (`None` for content,
    /// [`K_SPEC_HEADLINE_FIELD`] for the headline) of `doc` as release change
    /// marks against the value's round original, and adds the items to its
    /// section's heading change ids when it changed. A value under a list
    /// item this writer added is written plain. An embedded member (with the
    /// model) is read as YAML and written through
    /// [`set_embedded`](Self::set_embedded). Refused with a
    /// [`SpecChangeRefusal`] (`reviewMarkInTheWay`).
    pub fn set_value(
        &mut self,
        doc: &mut SpecDocument,
        path: &str,
        field: Option<&str>,
        text: &str,
    ) -> Result<SpecChangeMarkedText, SpecChangeError> {
        let current = Self::get(doc, path, field);
        if self.is_new(path) {
            Self::set(doc, path, field, text)?;
            return Ok(SpecChangeMarkedText {
                text: Self::get(doc, path, field),
                exact: true,
                changed: current != text,
                refused_mark: None,
            });
        }
        if self.is_embedded(path, field) && !text.is_empty() {
            let parsed = parse_embedded_yaml(text);
            if parsed.ok() {
                self.set_embedded(doc, path, &parsed.value)?;
                let now = Self::get(doc, path, field);
                let changed = now != current;
                return Ok(SpecChangeMarkedText {
                    text: now,
                    exact: true,
                    changed,
                    refused_mark: None,
                });
            }
        }
        let r = self.mark(path, field, &current, text)?;
        if r.changed {
            Self::set(doc, path, field, &r.text)?;
            self.record_change(doc, &spec_change_section_of_field(path, field));
        }
        Ok(r)
    }

    /// [`set_value`](Self::set_value) of a content value.
    pub fn set_content(
        &mut self,
        doc: &mut SpecDocument,
        path: &str,
        text: &str,
    ) -> Result<SpecChangeMarkedText, SpecChangeError> {
        self.set_value(doc, path, None, text)
    }

    /// [`set_value`](Self::set_value) of a form field.
    pub fn set_form_field(
        &mut self,
        doc: &mut SpecDocument,
        path: &str,
        field: &str,
        text: &str,
    ) -> Result<SpecChangeMarkedText, SpecChangeError> {
        self.set_value(doc, path, Some(field), text)
    }

    /// [`set_value`](Self::set_value) of a headline.
    pub fn set_headline(
        &mut self,
        doc: &mut SpecDocument,
        path: &str,
        text: &str,
    ) -> Result<SpecChangeMarkedText, SpecChangeError> {
        self.set_value(doc, path, Some(K_SPEC_HEADLINE_FIELD), text)
    }

    /// Marks the value at `path` / `field`, already written, as a change
    /// against `earlier` (its round original).
    pub fn mark_against(
        &mut self,
        doc: &mut SpecDocument,
        path: &str,
        field: Option<&str>,
        earlier: &str,
    ) -> Result<SpecChangeMarkedText, SpecChangeError> {
        let current = Self::get(doc, path, field);
        let clean = release_clean_text(&current);
        let r = self.mark(path, field, earlier, &clean)?;
        // No change: the value is its clean text — the earlier text itself,
        // or, for a Markdown value that only differs from it in form, the
        // text as written.
        let text = if r.changed { r.text.clone() } else { clean };
        if text != current {
            Self::set(doc, path, field, &text)?;
            self.record_change(doc, &spec_change_section_of_field(path, field));
        }
        let changed = text != current;
        Ok(SpecChangeMarkedText {
            text,
            exact: r.exact,
            changed,
            refused_mark: None,
        })
    }

    /// Writes `value` (the JSON data model) at the embedded member `path` of
    /// `doc` as [`SpecDocument::set_embedded`] does, with the changes to its
    /// prose strings (a string whose schema declares `contentMediaType:
    /// text/markdown`) written as release change marks inside the string;
    /// every other changed key is written as given and recorded only through
    /// the heading change ids of the member's section. Needs the model.
    pub fn set_embedded(
        &mut self,
        doc: &mut SpecDocument,
        path: &str,
        value: &Json,
    ) -> Result<(), SpecChangeError> {
        let model = self.model.ok_or_else(|| {
            SpecChangeError::Other(format!("the change writer needs the model for {}", path))
        })?;
        let def = spec_embedded_content_at(model, path);
        let current = doc.content_or(path);
        let Some(def) = def.filter(|_| !self.is_new(path)) else {
            doc.set_embedded(path, value, model, self.schemas)?;
            return Ok(());
        };
        let mut old: Option<Json> = None;
        if !current.is_empty() && !is_embedded_rendition_text(&current) {
            let parsed = parse_embedded_yaml(&current);
            if parsed.ok() {
                old = Some(parsed.value);
            }
        }
        let default_resolver;
        let resolver = match self.schemas {
            Some(s) => s,
            None => {
                default_resolver = SpecSchemaResolver::default();
                &default_resolver
            }
        };
        let view = embedded_schema_view(Some(&def), resolver);
        let merged = match old {
            Some(old) if old != Json::Null => self.merge_embedded(
                path,
                &old,
                value,
                view.as_ref(),
                def.item_key.as_deref().unwrap_or(""),
            )?,
            _ => value.clone(),
        };
        doc.set_embedded(path, &merged, model, self.schemas)?;
        if doc.content_or(path) != current {
            self.record_change(doc, &spec_change_section_of(path));
        }
        Ok(())
    }

    fn merge_embedded(
        &self,
        path: &str,
        old: &Json,
        neu: &Json,
        view: Option<&SpecSchemaView>,
        item_key: &str,
    ) -> Result<Json, SpecChangeError> {
        match neu {
            Json::Str(n) => {
                let old_string = matches!(old, Json::Str(_));
                if view.is_some_and(|v| v.is_prose()) && (*old == Json::Null || old_string) {
                    let o = match old {
                        Json::Str(s) => s.as_str(),
                        _ => "",
                    };
                    let r = self.mark(path, None, o, n)?;
                    return Ok(Json::Str(r.text));
                }
                Ok(neu.clone())
            }
            Json::Object(pairs) => {
                let Json::Object(_) = old else {
                    return Ok(neu.clone());
                };
                let mut out = Vec::with_capacity(pairs.len());
                for (k, v) in pairs {
                    let child = view.and_then(|vw| vw.child(k));
                    let o = old.get(k).cloned().unwrap_or(Json::Null);
                    out.push((
                        k.clone(),
                        self.merge_embedded(path, &o, v, child.as_ref(), "")?,
                    ));
                }
                Ok(Json::Object(out))
            }
            Json::Array(items) => {
                let Json::Array(o) = old else {
                    return Ok(neu.clone());
                };
                let item_view = view.and_then(|vw| vw.items());
                let mut out = Vec::with_capacity(items.len());
                for (i, item) in items.iter().enumerate() {
                    let key = if item_key.is_empty() {
                        None
                    } else {
                        match item {
                            Json::Object(_) => item.get(item_key),
                            _ => None,
                        }
                    };
                    let found: Option<&Json> = match key {
                        Some(key) => o.iter().find(|x| {
                            matches!(x, Json::Object(_))
                                && embedded_key_string(x.get(item_key).unwrap_or(&Json::Null))
                                    == embedded_key_string(key)
                        }),
                        None if item_key.is_empty() && i < o.len() => Some(&o[i]),
                        None => None,
                    };
                    match found {
                        Some(m) if *m != Json::Null => {
                            out.push(self.merge_embedded(path, m, item, item_view.as_ref(), "")?)
                        }
                        _ => out.push(item.clone()),
                    }
                }
                Ok(Json::Array(out))
            }
            _ => Ok(neu.clone()),
        }
    }

    /// Adds an item to the list at `list_path` of `doc` (with `section_id`
    /// when given): the item gets the change items in its own heading's
    /// change ids, and the values written under it afterwards are plain.
    pub fn add_list_item(
        &mut self,
        doc: &mut SpecDocument,
        list_path: &str,
        section_id: Option<&str>,
    ) -> Result<String, SpecChangeError> {
        let item = match section_id.filter(|s| !s.is_empty()) {
            Some(id) => doc
                .add_list_item_with_section_id(list_path, id)
                .map_err(|e| SpecChangeError::Other(e.to_string()))?,
            None => doc.add_list_item(list_path),
        };
        self.added.push(item.clone());
        self.record_change(doc, &item);
        Ok(item)
    }

    /// Removes the list item at `item_path` of `doc`: its list's heading gets
    /// the change items, unless the list itself lies under an item this
    /// writer added.
    pub fn remove_list_item(&mut self, doc: &mut SpecDocument, item_path: &str) -> bool {
        let list = list_of(item_path).map(str::to_string);
        if !doc.remove_list_item(item_path) {
            return false;
        }
        self.added.retain(|a| !is_under(a, item_path));
        if let Some(list) = list {
            if !self.is_new(&list) {
                self.record_change(doc, &list);
            }
        }
        true
    }

    /// Moves the list item ([`SpecDocument::move_list_item`]): it keeps its
    /// heading change ids and gets the change items.
    pub fn move_list_item(
        &mut self,
        doc: &mut SpecDocument,
        model: &SpecModel,
        item_path: &str,
        to_index: i64,
        to_list: Option<&str>,
    ) -> Result<SpecListItemMove, SpecChangeError> {
        let mv = doc
            .move_list_item(model, item_path, to_index, to_list)
            .map_err(|e| SpecChangeError::Other(e.to_string()))?;
        let before = std::mem::take(&mut self.added);
        for a in before {
            let r = renamed_path(&mv.renamed, &a);
            if !self.added.contains(&r) {
                self.added.push(r);
            }
        }
        if !self.is_new(&mv.path) {
            self.record_change(doc, &mv.path);
        }
        Ok(mv)
    }

    /// Renames the list item at `item_path` of `doc` to `section_id`: it
    /// keeps its heading change ids and gets the change items.
    pub fn set_item_section_id(
        &mut self,
        doc: &mut SpecDocument,
        item_path: &str,
        section_id: &str,
    ) -> Result<(), SpecChangeError> {
        let before = doc.item_section_id(item_path).cloned();
        doc.set_item_section_id(item_path, section_id)
            .map_err(|e| SpecChangeError::Other(e.to_string()))?;
        if before.as_deref() != Some(section_id) && !self.is_new(item_path) {
            self.record_change(doc, item_path);
        }
        Ok(())
    }

    /// Clears the section at `path` of `doc`: every list item beneath it
    /// removed, every value beneath it written empty as a deletion, its
    /// `codeSpec` and `units` cleared with the change items on their
    /// sections. The heading change ids stay. All or nothing (a refusal,
    /// nothing cleared).
    pub fn clear_section(
        &mut self,
        doc: &mut SpecDocument,
        path: &str,
    ) -> Result<(), SpecChangeError> {
        let before = doc.to_json();
        let was = self.added.clone();
        if let Err(e) = self.do_clear_section(doc, path) {
            let binding = doc.embedded_binding();
            doc.set_embedded_binding(None);
            doc.load_json(&before);
            doc.set_embedded_binding(binding);
            self.added = was;
            return Err(e);
        }
        Ok(())
    }

    fn do_clear_section(
        &mut self,
        doc: &mut SpecDocument,
        path: &str,
    ) -> Result<(), SpecChangeError> {
        let mut lists: Vec<String> = sorted(doc.list_paths())
            .into_iter()
            .filter(|l| is_under(l, path))
            .collect();
        lists.sort_by_key(|l| l.len());
        for list in lists {
            for item in doc.list_items(&list) {
                self.remove_list_item(doc, &item);
            }
        }
        for p in sorted(doc.content_paths()) {
            if is_under(&p, path) {
                self.set_value(doc, &p, None, "")?;
            }
        }
        for p in sorted(doc.form_paths()) {
            if !is_under(&p, path) {
                continue;
            }
            for f in sorted(doc.form_field_names(&p)) {
                self.set_value(doc, &p, Some(&f), "")?;
            }
        }
        for p in sorted(doc.headline_paths()) {
            if is_under(&p, path) {
                self.set_value(doc, &p, Some(K_SPEC_HEADLINE_FIELD), "")?;
            }
        }
        for p in sorted(doc.code_spec_paths()) {
            if !is_under(&p, path) {
                continue;
            }
            doc.set_code_spec(&p, "");
            if !self.is_new(&p) {
                self.record_change(doc, &p);
            }
        }
        for p in sorted(doc.units_paths()) {
            if !is_under(&p, path) {
                continue;
            }
            doc.set_units(&p, "");
            if !self.is_new(&p) {
                self.record_change(doc, &p);
            }
        }
        Ok(())
    }

    #[allow(clippy::too_many_arguments)]
    fn adopt_value(
        &self,
        doc: &mut SpecDocument,
        p: &str,
        field: Option<&str>,
        a: &str,
        v: &str,
        o: &str,
        new_here: bool,
        changed_sections: &mut Vec<String>,
    ) -> Result<(), SpecChangeError> {
        if new_here {
            return Ok(());
        }
        if a == v {
            return Self::set(doc, p, field, o);
        }
        if field.is_none() && self.is_embedded(p, field) && !a.is_empty() {
            let old_parsed = (!o.is_empty()).then(|| parse_embedded_yaml(o));
            let new_parsed = parse_embedded_yaml(a);
            let def = self.model.and_then(|m| spec_embedded_content_at(m, p));
            if new_parsed.ok() && old_parsed.as_ref().is_none_or(|x| x.ok()) {
                let default_resolver;
                let resolver = match self.schemas {
                    Some(s) => s,
                    None => {
                        default_resolver = SpecSchemaResolver::default();
                        &default_resolver
                    }
                };
                let schema = embedded_schema_view(def.as_ref(), resolver);
                let merged = match &old_parsed {
                    Some(old) => {
                        let item_key = def
                            .as_ref()
                            .and_then(|d| d.item_key.clone())
                            .unwrap_or_default();
                        self.merge_embedded(
                            p,
                            &old.value,
                            &new_parsed.value,
                            schema.as_ref(),
                            &item_key,
                        )?
                    }
                    None => new_parsed.value.clone(),
                };
                Self::set(doc, p, None, &write_embedded_yaml(&merged, schema.as_ref()))?;
                changed_sections.push(spec_change_section_of(p));
                return Ok(());
            }
        }
        let r = self.mark(p, field, o, a)?;
        Self::set(doc, p, field, &r.text)?;
        if r.changed {
            changed_sections.push(spec_change_section_of_field(p, field));
        }
        Ok(())
    }

    /// Writes `after` — what an operation made of `view`, this document's
    /// release view as it was before the operation — into `doc` as release
    /// change marks. `renamed` maps the item paths the operation renumbered,
    /// old → new. All or nothing (a [`SpecChangeRefusal`]
    /// `reviewMarkInTheWay`; the document is left as it was).
    pub fn adopt(
        &mut self,
        doc: &mut SpecDocument,
        after: &SpecDocument,
        view: &SpecDocument,
        renamed: &HashMap<String, String>,
    ) -> Result<(), SpecChangeError> {
        let original = copy_of(doc);
        let mut inverse: Vec<(String, String)> = Vec::new();
        let mut forward: Vec<(String, String)> = Vec::new();
        let mut keys: Vec<&String> = renamed.keys().collect();
        keys.sort();
        for k in keys {
            put_pair(&mut inverse, &renamed[k], k);
            forward.push((k.clone(), renamed[k].clone()));
        }
        let fresh = view.is_empty();

        let mut kept: HashSet<String> = HashSet::new();
        let mut added_items: Vec<String> = Vec::new();
        let mut renamed_ids: Vec<String> = Vec::new();
        let mut lists = after.list_paths();
        lists.sort_by(|a, b| {
            let (sa, sb) = (a.matches('/').count(), b.matches('/').count());
            sa.cmp(&sb).then(a.cmp(b))
        });
        for list in &lists {
            let old_items = view.list_items(&renamed_path(&inverse, list));
            let mut by_id: HashMap<String, String> = HashMap::new();
            for o in &old_items {
                if let Some(id) = view.item_section_id(o) {
                    by_id.entry(id.clone()).or_insert_with(|| o.clone());
                }
            }
            let items = after.list_items(list);
            let mut matched: HashMap<String, String> = HashMap::new();
            let mut claimed: HashSet<String> = HashSet::new();
            for item in &items {
                let Some(id) = after.item_section_id(item) else {
                    continue;
                };
                if let Some(o) = by_id.get(id) {
                    if !claimed.contains(o) {
                        claimed.insert(o.clone());
                        matched.insert(item.clone(), o.clone());
                    }
                }
            }
            for item in &items {
                if matched.contains_key(item) {
                    continue;
                }
                let o = renamed_path(&inverse, item);
                if old_items.contains(&o) && !claimed.contains(&o) {
                    claimed.insert(o.clone());
                    matched.insert(item.clone(), o);
                }
            }
            for item in &items {
                let Some(o) = matched.get(item) else {
                    added_items.push(item.clone());
                    continue;
                };
                kept.insert(o.clone());
                if *o != renamed_path(&inverse, item) {
                    put_pair(&mut inverse, item, o);
                    put_pair(&mut forward, o, item);
                }
                if after.item_section_id(item) != view.item_section_id(o) {
                    renamed_ids.push(item.clone());
                }
            }
        }
        let is_new_here = |p: &str| fresh || added_items.iter().any(|a| is_under(p, a));
        let live_old = |old: &str| {
            let mut prefix = String::new();
            for s in old.split('/') {
                if prefix.is_empty() {
                    prefix = s.to_string();
                } else {
                    prefix = format!("{}/{}", prefix, s);
                }
                if let Some(list) = list_of(&prefix) {
                    if view.list_items(list).contains(&prefix) && !kept.contains(&prefix) {
                        return false;
                    }
                }
            }
            true
        };

        let binding = doc.embedded_binding();
        doc.set_embedded_binding(None);
        doc.load_json(&after.to_json());
        let mut changed_sections: Vec<String> = Vec::new();
        let result = (|| -> Result<(), SpecChangeError> {
            for p in sorted(after.content_paths()) {
                let old = renamed_path(&inverse, &p);
                self.adopt_value(
                    doc,
                    &p,
                    None,
                    &after.content_or(&p),
                    &view.content_or(&old),
                    &original.content_or(&old),
                    is_new_here(&p),
                    &mut changed_sections,
                )?;
            }
            for p in sorted(after.form_paths()) {
                let old = renamed_path(&inverse, &p);
                for f in sorted(after.form_field_names(&p)) {
                    self.adopt_value(
                        doc,
                        &p,
                        Some(&f),
                        &after.form_field_or(&p, &f),
                        &view.form_field_or(&old, &f),
                        &original.form_field_or(&old, &f),
                        is_new_here(&p),
                        &mut changed_sections,
                    )?;
                }
            }
            for p in sorted(after.headline_paths()) {
                let old = renamed_path(&inverse, &p);
                self.adopt_value(
                    doc,
                    &p,
                    Some(K_SPEC_HEADLINE_FIELD),
                    &after.headline_or(&p),
                    &view.headline_or(&old),
                    &original.headline_or(&old),
                    is_new_here(&p),
                    &mut changed_sections,
                )?;
            }
            for old in sorted(view.content_paths()) {
                let p = renamed_path(&forward, &old);
                if !live_old(&old) || after.content(&p).is_some() {
                    continue;
                }
                self.adopt_value(
                    doc,
                    &p,
                    None,
                    "",
                    &view.content_or(&old),
                    &original.content_or(&old),
                    is_new_here(&p),
                    &mut changed_sections,
                )?;
            }
            for old in sorted(view.form_paths()) {
                let p = renamed_path(&forward, &old);
                if !live_old(&old) {
                    continue;
                }
                for f in sorted(view.form_field_names(&old)) {
                    if after.form_field(&p, &f).is_some() {
                        continue;
                    }
                    self.adopt_value(
                        doc,
                        &p,
                        Some(&f),
                        "",
                        &view.form_field_or(&old, &f),
                        &original.form_field_or(&old, &f),
                        is_new_here(&p),
                        &mut changed_sections,
                    )?;
                }
            }
            for old in sorted(view.headline_paths()) {
                let p = renamed_path(&forward, &old);
                if !live_old(&old) || after.headline(&p).is_some() {
                    continue;
                }
                self.adopt_value(
                    doc,
                    &p,
                    Some(K_SPEC_HEADLINE_FIELD),
                    "",
                    &view.headline_or(&old),
                    &original.headline_or(&old),
                    is_new_here(&p),
                    &mut changed_sections,
                )?;
            }
            Ok(())
        })();
        if let Err(e) = result {
            doc.load_json(&original.to_json());
            doc.set_embedded_binding(binding);
            return Err(e);
        }
        doc.set_embedded_binding(binding);

        if fresh {
            let mut roots: Vec<String> = after
                .content_paths()
                .into_iter()
                .chain(after.form_paths())
                .chain(after.list_paths())
                .chain(after.headline_paths())
                .map(|p| match p.find('/') {
                    Some(slash) => p[..slash].to_string(),
                    None => p,
                })
                .collect();
            roots.sort();
            roots.dedup();
            for r in roots {
                self.record_change(doc, &r);
            }
            return Ok(());
        }
        for s in &changed_sections {
            self.record_change(doc, s);
        }
        for item in &added_items {
            if let Some(list) = list_of(item) {
                if is_new_here(list) {
                    continue;
                }
            }
            self.record_change(doc, item);
        }
        for list in sorted(view.list_paths()) {
            if !live_old(&list) {
                continue;
            }
            let removed = view.list_items(&list).iter().any(|i| !kept.contains(i));
            if removed {
                self.record_change(doc, &renamed_path(&forward, &list));
            }
        }
        for item in &renamed_ids {
            self.record_change(doc, item);
        }
        let mut places: Vec<String> = after.code_spec_paths();
        places.extend(after.units_paths());
        for old in view.code_spec_paths() {
            if live_old(&old) {
                places.push(renamed_path(&forward, &old));
            }
        }
        for old in view.units_paths() {
            if live_old(&old) {
                places.push(renamed_path(&forward, &old));
            }
        }
        for p in sorted(places) {
            if is_new_here(&p) {
                continue;
            }
            let old = renamed_path(&inverse, &p);
            if after.code_spec(&p) != view.code_spec(&old) || after.units(&p) != view.units(&old) {
                self.record_change(doc, &p);
            }
        }
        Ok(())
    }
}

/// [`rename_id`] in a release in work (`context`, SOM §11.9.3 *Release change
/// marks*; `None`: `rename_id` plainly): the rename runs on the release's
/// view of each document and every value it changes is written as release
/// change marks of the context's items; the renamed element keeps its
/// heading change ids and gets the items.
pub fn rename_id_in_release(
    set: &mut SpecDocumentSet<'_>,
    from: &str,
    to: &str,
    context: Option<&SpecChangeContext>,
) -> Result<Vec<SpecRenameChange>, SpecChangeError> {
    let Some(context) = context else {
        return rename_id(set, from, to).map_err(|e| SpecChangeError::Other(e.message));
    };
    let model = set.model;
    let mut views =
        spec_release_views_of(set).map_err(|e| SpecChangeError::Other(e.message.clone()))?;
    let result =
        rename_id(&mut views.views, from, to).map_err(|e| SpecChangeError::Other(e.message))?;
    let mut names: Vec<String> = Vec::new();
    for x in &result {
        if !names.contains(&x.document) {
            names.push(x.document.clone());
        }
    }
    for name in names {
        let before = views.before(&name).cloned().unwrap_or_default();
        let after = views.views.get(&name).cloned().unwrap_or_default();
        let mut writer = SpecChangeWriter::new(context.clone(), Some(model), None, None)?;
        let doc = set
            .get_mut(&name)
            .ok_or_else(|| SpecChangeError::Other(format!("no document {}", name)))?;
        writer.adopt(doc, &after, &before, &HashMap::new())?;
    }
    Ok(result)
}

// ---------------------------------------------------------------------------
// The mode
// ---------------------------------------------------------------------------

/// Whether the writes in `release` are marked: no release → plain; status
/// `released` or `withdrawn` → refused (a [`SpecChangeRefusal`]
/// `releasedFolder`) unless `allow_released`, then plain; status `inWork`,
/// kind not `initial`, and a change set with an item → marked; anything else
/// → plain.
pub fn spec_change_mode_of(
    release: Option<&SpecRelease>,
    allow_released: bool,
) -> Result<SpecChangeMode, SpecChangeRefusal> {
    let Some(release) = release else {
        return Ok(SpecChangeMode::Plain);
    };
    let status = release.release.status.as_deref();
    if let Some(s @ ("released" | "withdrawn")) = status {
        if allow_released {
            return Ok(SpecChangeMode::Plain);
        }
        return Err(SpecChangeRefusal::new(
            SpecChangeRefusalCode::ReleasedFolder,
            format!(
                "the release {} is {}: its documents are not written (pass allowReleased to \
                 write them anyway)",
                release.label(),
                s
            ),
        ));
    }
    let kind = release.release.kind.as_deref();
    if status == Some("inWork") && kind != Some("initial") && !release.change_items.is_empty() {
        return Ok(SpecChangeMode::Marked);
    }
    Ok(SpecChangeMode::Plain)
}

/// The release the release document `prm` of `model` records, read on its
/// own ([`read_spec_release`] of a set holding only it); `None` when `prm` is
/// no `PRM`.
pub fn spec_release_of_prm(
    model: &SpecModel,
    prm: &SpecDocument,
) -> Result<Option<SpecRelease>, String> {
    let set = SpecDocumentSet::new(model, vec![("prm.tomspecs.yaml".to_string(), copy_of(prm))])
        .map_err(|e| e.message)?;
    read_spec_release(&set)
}

/// The writer of a document in `release`: `None` when its writes are plain
/// ([`spec_change_mode_of`]), else a writer for `context`. Refused with a
/// [`SpecChangeRefusal`] (`releasedFolder`, and `noActiveChangeItems` when
/// the release marks its writes and `context` is `None`).
pub fn spec_change_writer_for_release<'m>(
    release: Option<&SpecRelease>,
    context: Option<&SpecChangeContext>,
    allow_released: bool,
    model: Option<&'m SpecModel>,
    schemas: Option<&'m SpecSchemaResolver>,
) -> Result<Option<SpecChangeWriter<'m>>, SpecChangeError> {
    let mode = spec_change_mode_of(release, allow_released)?;
    if mode == SpecChangeMode::Plain {
        return Ok(None);
    }
    let Some(context) = context else {
        return Err(SpecChangeRefusal::new(
            SpecChangeRefusalCode::NoActiveChangeItems,
            format!(
                "the release {} is in work and marks its changes; name the change items the \
                 write serves",
                release.map(|r| r.label()).unwrap_or_default()
            ),
        )
        .into());
    };
    SpecChangeWriter::new(context.clone(), model, schemas, None).map(Some)
}
