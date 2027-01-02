//! `spec_change_set` — the change set of a release written: change items
//! added, taken, removed, dropped and moved in its `PRM`
//! (`tom_specs_release_cycles.md` §RCY-MOD, the planning of a release). A
//! port of the Dart reference `release/spec_change_set.dart`.
//!
//! [`apply_change_set_ops`] is the `PRM` half of a change item: the
//! extension's planning tool writes the todo half (`change_item` on the
//! todo). It is planning state, not a specification change: no change marks
//! and no heading change ids are written.

use std::collections::HashMap;

use crate::json::Json;
use crate::spec_change_items::is_release_version;
use crate::spec_document::SpecDocument;
use crate::spec_document_set::SpecDocumentSet;
use crate::spec_json_schema::spec_json_encode;
use crate::spec_model::SpecModel;
use crate::spec_release::{read_spec_release, split_release_list, SpecChangeItem, SpecRelease};
use crate::spec_release_checks::{
    dependency_change_available, release_category_condition, release_registry_ids,
    SPEC_CHANGED_ITEM_STATUSES, SPEC_CHANGE_CATEGORIES, SPEC_FEATURE_REGISTRY,
    SPEC_REQUIREMENT_REGISTRIES, SPEC_STAGE_REGISTRY,
};

/// Why an operation of [`apply_change_set_ops`] is refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum SpecChangeSetRefusalCode {
    /// The operation does not read: an unknown `op`, a missing or malformed
    /// field.
    InvalidOp,
    /// The release is `released` or `withdrawn`.
    ReleaseClosed,
    /// The release is the initial development, which has no change set.
    InitialDevelopment,
    /// The release's kind does not take the category.
    KindRefusesCategory,
    /// A category C item links a feature a dependency change still blocks.
    FeatureBlocked,
    /// The todo is named by an item of the change set already.
    TodoInSet,
    /// The item's status does not allow the operation.
    WrongStatus,
    /// No item of the change set has the id.
    UnknownItem,
    /// A link is no feature, requirement or stage, or (with the Blueprint)
    /// one no entry declares.
    UnknownLink,
}

impl SpecChangeSetRefusalCode {
    /// The code's name as the corpus writes it.
    pub fn name(self) -> &'static str {
        use SpecChangeSetRefusalCode::*;
        match self {
            InvalidOp => "invalidOp",
            ReleaseClosed => "releaseClosed",
            InitialDevelopment => "initialDevelopment",
            KindRefusesCategory => "kindRefusesCategory",
            FeatureBlocked => "featureBlocked",
            TodoInSet => "todoInSet",
            WrongStatus => "wrongStatus",
            UnknownItem => "unknownItem",
            UnknownLink => "unknownLink",
        }
    }
}

/// A whole call refused: the document holds no release (`prmInvalid`).
#[derive(Debug, Clone, PartialEq)]
pub struct SpecChangeSetError {
    /// Why.
    pub message: String,
}

impl SpecChangeSetError {
    /// The canonical JSON form: `{code: prmInvalid, message}`.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("code".into(), Json::Str("prmInvalid".into())),
            ("message".into(), Json::Str(self.message.clone())),
        ])
    }
}

impl std::fmt::Display for SpecChangeSetError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "prmInvalid: {}", self.message)
    }
}

impl std::error::Error for SpecChangeSetError {}

/// The categories as the operations write them, A to F, and the model's
/// names they stand for.
pub const SPEC_CHANGE_CATEGORY_LETTERS: [(&str, &str); 6] = [
    ("A", "aRequest"),
    ("B", "bInternal"),
    ("C", "cFeature"),
    ("D", "dFix"),
    ("E", "eCoreIdea"),
    ("F", "fDefect"),
];

/// The sources a change item comes from (`ChangeSource`).
pub const SPEC_CHANGE_SOURCES: [&str; 5] = ["request", "issue", "feature", "stage", "team"];

/// The link prefixes and the form field each goes to.
pub const SPEC_CHANGE_LINK_FIELDS: [(&str, &str); 6] = [
    ("FPE-", "features"),
    ("FRE-", "requirements"),
    ("TERQ-", "requirements"),
    ("SECRQ-", "requirements"),
    ("ORRQ-", "requirements"),
    ("STAGE-", "stages"),
];

/// The statuses an item may be `remove`d in.
pub const SPEC_REMOVABLE_ITEM_STATUSES: [&str; 2] = ["proposed", "taken"];

/// One operation on a change set (`{op: add, todo: …}`). `op` is `add`,
/// `take`, `remove`, `drop` or `move`; the other fields are those the
/// operation reads.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct SpecChangeSetOp {
    /// The operation.
    pub op: String,
    /// `take`, `remove`, `drop`, `move`: the item, `CHI-ITEM-<n>`.
    pub item: Option<String>,
    /// `add`: the todo, `<quest>/<id>`.
    pub todo: Option<String>,
    /// `add`: the category, `A` to `F` (or the model's name).
    pub category: Option<String>,
    /// `add`: the item's title (its headline).
    pub title: Option<String>,
    /// `add`: where the item came from ([`SPEC_CHANGE_SOURCES`]).
    pub source: Option<String>,
    /// `add`: the features, requirements and stages it concerns.
    pub links: Vec<String>,
    /// `add`: `proposed` (the default) or `taken`.
    pub status: Option<String>,
    /// `drop`, `move`: why.
    pub reason: Option<String>,
    /// `move`: the release it moves to.
    pub to: Option<String>,
}

fn json_text(v: &Json) -> String {
    match v {
        Json::Str(s) => s.clone(),
        other => spec_json_encode(other),
    }
}

impl SpecChangeSetOp {
    /// `json` read as an operation. Values are taken as written; what does
    /// not fit is refused when the operation is applied (`invalidOp`).
    pub fn from_json(json: &Json) -> SpecChangeSetOp {
        let s = |k: &str| match json.get(k) {
            None | Some(Json::Null) => None,
            Some(v) => Some(json_text(v)),
        };
        let links = match json.get("links") {
            Some(Json::Array(items)) => items.iter().map(json_text).collect(),
            None | Some(Json::Null) => Vec::new(),
            Some(other) => split_release_list(&Some(json_text(other))),
        };
        SpecChangeSetOp {
            op: s("op").unwrap_or_default(),
            item: s("item"),
            todo: s("todo"),
            category: s("category"),
            title: s("title"),
            source: s("source"),
            links,
            status: s("status"),
            reason: s("reason"),
            to: s("to"),
        }
    }

    /// The canonical JSON form (absent fields left out).
    pub fn to_json(&self) -> Json {
        let mut out = vec![("op".to_string(), Json::Str(self.op.clone()))];
        let mut put = |k: &str, v: &Option<String>| {
            if let Some(v) = v {
                out.push((k.to_string(), Json::Str(v.clone())));
            }
        };
        put("item", &self.item);
        put("todo", &self.todo);
        put("category", &self.category);
        put("title", &self.title);
        put("source", &self.source);
        if !self.links.is_empty() {
            out.push((
                "links".into(),
                Json::Array(self.links.iter().map(|l| Json::Str(l.clone())).collect()),
            ));
        }
        let mut put = |k: &str, v: &Option<String>| {
            if let Some(v) = v {
                out.push((k.to_string(), Json::Str(v.clone())));
            }
        };
        put("status", &self.status);
        put("reason", &self.reason);
        put("to", &self.to);
        Json::Object(out)
    }
}

/// What one operation did, or why it was refused.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecChangeSetOpResult {
    /// The operation's position in the list, from 0.
    pub index: usize,
    /// The operation.
    pub op: String,
    /// The item it wrote or concerned, when there is one.
    pub item: Option<String>,
    /// The item's status after the operation (`removed` for a `remove`);
    /// `None` when it was refused.
    pub status: Option<String>,
    /// What the planning review confirms: `fixSized`, `urgent`.
    pub confirm: Vec<String>,
    /// Why it was refused, or `None`.
    pub refused: Option<SpecChangeSetRefusalCode>,
    /// The refusal in words, or `None`.
    pub message: Option<String>,
}

impl SpecChangeSetOpResult {
    fn done(index: usize, op: &str, item: &str, status: &str, confirm: Vec<String>) -> Self {
        SpecChangeSetOpResult {
            index,
            op: op.to_string(),
            item: Some(item.to_string()),
            status: Some(status.to_string()),
            confirm,
            refused: None,
            message: None,
        }
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        let opt = |v: &Option<String>| v.clone().map(Json::Str).unwrap_or(Json::Null);
        Json::Object(vec![
            ("index".into(), Json::Int(self.index as i64)),
            ("op".into(), Json::Str(self.op.clone())),
            ("item".into(), opt(&self.item)),
            ("status".into(), opt(&self.status)),
            (
                "confirm".into(),
                Json::Array(self.confirm.iter().map(|c| Json::Str(c.clone())).collect()),
            ),
            (
                "refused".into(),
                match self.refused {
                    None => Json::Null,
                    Some(code) => Json::Object(vec![
                        ("code".into(), Json::Str(code.name().into())),
                        ("message".into(), opt(&self.message)),
                    ]),
                },
            ),
        ])
    }
}

/// What [`apply_change_set_ops`] answers.
#[derive(Debug, Clone)]
pub struct SpecChangeSetResult {
    /// Every operation's result, in order.
    pub ops: Vec<SpecChangeSetOpResult>,
    /// The new `PRM` when every operation was applied; `None` when one was
    /// refused (nothing is written then).
    pub prm: Option<SpecDocument>,
    /// `run` with a Blueprint, else `notRun`.
    pub feature_check: String,
}

impl SpecChangeSetResult {
    /// Whether every operation was applied.
    pub fn applied(&self) -> bool {
        self.prm.is_some()
    }

    /// The refused operations.
    pub fn refusals(&self) -> Vec<&SpecChangeSetOpResult> {
        self.ops.iter().filter(|o| o.refused.is_some()).collect()
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("applied".into(), Json::Bool(self.applied())),
            ("featureCheck".into(), Json::Str(self.feature_check.clone())),
            (
                "ops".into(),
                Json::Array(self.ops.iter().map(|o| o.to_json()).collect()),
            ),
        ])
    }
}

struct Refuse {
    code: SpecChangeSetRefusalCode,
    message: String,
    item: Option<String>,
}

fn refuse(code: SpecChangeSetRefusalCode, message: String) -> Refuse {
    Refuse {
        code,
        message,
        item: None,
    }
}

fn refuse_item(code: SpecChangeSetRefusalCode, message: String, item: &str) -> Refuse {
    Refuse {
        code,
        message,
        item: Some(item.to_string()),
    }
}

fn status_or(s: &Option<String>) -> &str {
    s.as_deref().unwrap_or("without a status")
}

/// Applies `ops` to the change set of the release document `prm`, in order
/// and all or nothing: every operation is checked against the change set as
/// the operations before it left it; when one is refused, the others are
/// still checked and no document is answered. `prm` itself is never
/// changed.
///
/// `add` writes a new item with the next number after the highest id of the
/// change set (`CHI-ITEM-<n>`); `take` sets a `proposed` item `taken`;
/// `remove` deletes a `proposed` or `taken` item; `drop` and `move` set an
/// item from `specified` on `dropped` or `moved` with its reason. Every
/// operation is refused on a closed release and on the initial development.
/// With `blueprint`, links are resolved against its registries and a C
/// item's features against the `PRM`'s dependency changes; without it only
/// the links' prefixes are checked (`featureCheck` `notRun`).
///
/// An error when `prm` holds no release.
pub fn apply_change_set_ops(
    model: &SpecModel,
    prm: &SpecDocument,
    ops: &[SpecChangeSetOp],
    blueprint: Option<&SpecDocument>,
) -> Result<SpecChangeSetResult, SpecChangeSetError> {
    let mut work = SpecDocument::new();
    work.load_json(&prm.to_json());

    let read = |work: &SpecDocument| -> Result<SpecRelease, SpecChangeSetError> {
        let mut docs = vec![("prm.tomspecs.yaml".to_string(), work.clone())];
        if let Some(b) = blueprint {
            docs.push(("sbp.tomspecs.yaml".to_string(), b.clone()));
        }
        let set = SpecDocumentSet::new(model, docs).map_err(|e| SpecChangeSetError {
            message: format!("the documents do not form a set: {}", e),
        })?;
        match read_spec_release(&set) {
            Ok(Some(r)) => Ok(r),
            _ => Err(SpecChangeSetError {
                message: "the release document holds no release (PRM)".into(),
            }),
        }
    };

    let declared: HashMap<String, Vec<String>> = match blueprint {
        None => HashMap::new(),
        Some(b) => release_registry_ids(model, &[b]),
    };

    read(&work)?;
    let mut results = Vec::new();
    let mut refused = false;
    for (index, o) in ops.iter().enumerate() {
        let release = read(&work)?;
        match apply_one(
            o,
            index,
            &release,
            &mut work,
            &declared,
            blueprint.is_some(),
        ) {
            Ok(r) => results.push(r),
            Err(r) => {
                refused = true;
                results.push(SpecChangeSetOpResult {
                    index,
                    op: o.op.clone(),
                    item: r.item.or_else(|| o.item.clone()),
                    status: None,
                    confirm: Vec::new(),
                    refused: Some(r.code),
                    message: Some(r.message),
                });
            }
        }
    }
    Ok(SpecChangeSetResult {
        ops: results,
        prm: if refused { None } else { Some(work) },
        feature_check: if blueprint.is_none() { "notRun" } else { "run" }.into(),
    })
}

fn apply_one(
    o: &SpecChangeSetOp,
    index: usize,
    release: &SpecRelease,
    work: &mut SpecDocument,
    declared: &HashMap<String, Vec<String>>,
    check_features: bool,
) -> Result<SpecChangeSetOpResult, Refuse> {
    use SpecChangeSetRefusalCode as C;
    let rel = &release.release;
    let status = rel.status.as_deref();
    if status == Some("released") || status == Some("withdrawn") {
        return Err(refuse(
            C::ReleaseClosed,
            format!(
                "the release {} is {}: its change set is closed",
                rel.version.as_deref().unwrap_or(""),
                status.unwrap_or("")
            ),
        ));
    }
    if rel.kind.as_deref() == Some("initial") {
        return Err(refuse(
            C::InitialDevelopment,
            "the initial development has no change set".into(),
        ));
    }
    let item = || -> Result<&SpecChangeItem, Refuse> {
        let id = o.item.as_deref().unwrap_or("");
        if id.is_empty() {
            return Err(refuse(C::InvalidOp, format!("{} names no item", o.op)));
        }
        release
            .change_items
            .iter()
            .find(|i| i.id == id)
            .ok_or_else(|| {
                refuse_item(
                    C::UnknownItem,
                    format!("no item of the change set is {}", id),
                    id,
                )
            })
    };

    match o.op.as_str() {
        "add" => add(o, index, release, work, declared, check_features),
        "take" => {
            let i = item()?;
            if i.status.as_deref() != Some("proposed") {
                return Err(refuse_item(
                    C::WrongStatus,
                    format!(
                        "{} is {}; only a proposed item is taken",
                        i.id,
                        status_or(&i.status)
                    ),
                    &i.id,
                ));
            }
            work.set_form_field(&i.form_path(), "status", "taken");
            Ok(SpecChangeSetOpResult::done(
                index,
                &o.op,
                &i.id,
                "taken",
                confirm(rel.kind.as_deref(), i.category.as_deref()),
            ))
        }
        "remove" => {
            let i = item()?;
            if !in_list(&SPEC_REMOVABLE_ITEM_STATUSES, &i.status) {
                return Err(refuse_item(
                    C::WrongStatus,
                    format!(
                        "{} is {}; only a proposed or taken item is removed (drop or move it \
                         instead)",
                        i.id,
                        status_or(&i.status)
                    ),
                    &i.id,
                ));
            }
            work.remove_list_item(&i.path);
            Ok(SpecChangeSetOpResult::done(
                index,
                &o.op,
                &i.id,
                "removed",
                Vec::new(),
            ))
        }
        "drop" | "move" => {
            let i = item()?;
            let reason = o.reason.as_deref().unwrap_or("").trim().to_string();
            if reason.is_empty() {
                return Err(refuse_item(
                    C::InvalidOp,
                    format!("{} of {} gives no reason", o.op, i.id),
                    &i.id,
                ));
            }
            let to = o.to.as_deref().unwrap_or("").trim().to_string();
            if o.op == "move" && !is_release_version(&to) {
                return Err(refuse_item(
                    C::InvalidOp,
                    format!(
                        "move of {} names no release version to move to ({})",
                        i.id,
                        if to.is_empty() {
                            "none".to_string()
                        } else {
                            format!("\"{}\"", to)
                        }
                    ),
                    &i.id,
                ));
            }
            if !in_list(&SPEC_CHANGED_ITEM_STATUSES, &i.status) {
                return Err(refuse_item(
                    C::WrongStatus,
                    format!(
                        "{} is {}; only an item from specified on is {}{}",
                        i.id,
                        status_or(&i.status),
                        if o.op == "drop" { "dropped" } else { "moved" },
                        if in_list(&SPEC_REMOVABLE_ITEM_STATUSES, &i.status) {
                            " (remove it instead)"
                        } else {
                            ""
                        }
                    ),
                    &i.id,
                ));
            }
            let status = if o.op == "drop" { "dropped" } else { "moved" };
            let form = i.form_path();
            work.set_form_field(&form, "status", status);
            let why = if o.op == "move" {
                format!("to {}: {}", to, reason)
            } else {
                reason
            };
            work.set_form_field(&form, "statusReason", &why);
            Ok(SpecChangeSetOpResult::done(
                index,
                &o.op,
                &i.id,
                status,
                Vec::new(),
            ))
        }
        _ => Err(Refuse {
            code: C::InvalidOp,
            message: format!(
                "\"{}\" is no operation (add, take, remove, drop, move)",
                o.op
            ),
            item: o.item.clone(),
        }),
    }
}

fn in_list(list: &[&str], v: &Option<String>) -> bool {
    v.as_deref().is_some_and(|v| list.contains(&v))
}

/// What the planning review confirms for an item of `category` in a release
/// of `kind`.
fn confirm(kind: Option<&str>, category: Option<&str>) -> Vec<String> {
    let mut out = Vec::new();
    if kind == Some("patch") && category == Some("aRequest") {
        out.push("fixSized".to_string());
    }
    if kind == Some("emergency") {
        out.push("urgent".to_string());
    }
    out
}

/// Whether `todo` is `<quest>/<id>`: two parts without `/` or white space.
fn is_todo_ref(todo: &str) -> bool {
    let parts: Vec<&str> = todo.split('/').collect();
    parts.len() == 2
        && parts
            .iter()
            .all(|p| !p.is_empty() && !p.chars().any(char::is_whitespace))
}

fn add(
    o: &SpecChangeSetOp,
    index: usize,
    release: &SpecRelease,
    work: &mut SpecDocument,
    declared: &HashMap<String, Vec<String>>,
    check_features: bool,
) -> Result<SpecChangeSetOpResult, Refuse> {
    use SpecChangeSetRefusalCode as C;
    let todo = o.todo.as_deref().unwrap_or("").trim().to_string();
    if !is_todo_ref(&todo) {
        return Err(refuse(
            C::InvalidOp,
            format!(
                "add names no todo as <quest>/<id> ({})",
                if todo.is_empty() {
                    "none".to_string()
                } else {
                    format!("\"{}\"", todo)
                }
            ),
        ));
    }
    let title = o.title.as_deref().unwrap_or("").trim().to_string();
    if title.is_empty() || title.contains('\n') {
        return Err(refuse(
            C::InvalidOp,
            format!("add of {} gives no title on one line", todo),
        ));
    }
    let written = o.category.as_deref().unwrap_or("").trim().to_string();
    let category = SPEC_CHANGE_CATEGORY_LETTERS
        .iter()
        .find(|(l, _)| *l == written)
        .map(|(_, c)| c.to_string())
        .or_else(|| {
            SPEC_CHANGE_CATEGORIES
                .contains(&written.as_str())
                .then(|| written.clone())
        });
    let Some(category) = category else {
        return Err(refuse(
            C::InvalidOp,
            format!(
                "add of {} gives no category A to F ({})",
                todo,
                if written.is_empty() {
                    "none".to_string()
                } else {
                    format!("\"{}\"", written)
                }
            ),
        ));
    };
    let source = o.source.as_deref().map(|s| s.trim().to_string());
    if let Some(s) = &source {
        if !SPEC_CHANGE_SOURCES.contains(&s.as_str()) {
            return Err(refuse(
                C::InvalidOp,
                format!(
                    "the source \"{}\" is none of {}",
                    s,
                    SPEC_CHANGE_SOURCES.join(", ")
                ),
            ));
        }
    }
    let status = o
        .status
        .as_deref()
        .map(|s| s.trim().to_string())
        .unwrap_or_else(|| "proposed".into());
    if status != "proposed" && status != "taken" {
        return Err(refuse(
            C::InvalidOp,
            format!("an item is added proposed or taken, not \"{}\"", status),
        ));
    }

    let kind = release.release.kind.clone().unwrap_or_default();
    if release_category_condition(&kind, &category).is_none() {
        return Err(refuse(
            C::KindRefusesCategory,
            format!(
                "{} {} release takes no {} item",
                if kind == "emergency" { "an" } else { "a" },
                kind,
                category
            ),
        ));
    }
    for i in &release.change_items {
        if i.todo.as_deref() == Some(todo.as_str()) {
            return Err(refuse_item(
                C::TodoInSet,
                format!("the todo {} is {} of the change set already", todo, i.id),
                &i.id,
            ));
        }
    }

    let registry = |field: &str| -> &'static [&'static str] {
        match field {
            "features" => &SPEC_FEATURE_REGISTRY,
            "requirements" => &SPEC_REQUIREMENT_REGISTRIES,
            _ => &SPEC_STAGE_REGISTRY,
        }
    };
    let mut by_field: Vec<(&str, Vec<String>)> = vec![
        ("features", Vec::new()),
        ("requirements", Vec::new()),
        ("stages", Vec::new()),
    ];
    for raw in &o.links {
        let link = raw.trim().to_string();
        let Some(field) = SPEC_CHANGE_LINK_FIELDS
            .iter()
            .find(|(p, _)| link.starts_with(p))
            .map(|(_, f)| *f)
        else {
            return Err(refuse(
                C::UnknownLink,
                format!(
                    "the link \"{}\" is no feature (FPE-), requirement (FRE-, TERQ-, SECRQ-, \
                     ORRQ-) or stage (STAGE-)",
                    link
                ),
            ));
        };
        let groups = registry(field);
        if check_features
            && !groups
                .iter()
                .any(|g| declared.get(*g).is_some_and(|ids| ids.contains(&link)))
        {
            return Err(refuse(
                C::UnknownLink,
                format!(
                    "the link {} is declared by no entry of {} in the Blueprint",
                    link,
                    groups.join(", ")
                ),
            ));
        }
        let slot = &mut by_field.iter_mut().find(|(f, _)| *f == field).unwrap().1;
        if !slot.contains(&link) {
            slot.push(link);
        }
    }
    if check_features && category == "cFeature" {
        let planned = release.release.planned_release.as_deref();
        for f in &by_field[0].1 {
            for d in &release.dependency_changes {
                if !d.needed_by_features.contains(f) {
                    continue;
                }
                if dependency_change_available(d, planned) {
                    continue;
                }
                return Err(refuse(
                    C::FeatureBlocked,
                    format!(
                        "feature {} needs {}, which is still unavailable for this release",
                        f, d.id
                    ),
                ));
            }
        }
    }

    let mut highest = 0u64;
    for i in &release.change_items {
        if let Some(n) = i.id.strip_prefix("CHI-ITEM-") {
            if !n.is_empty() && !n.starts_with('0') && n.bytes().all(|c| c.is_ascii_digit()) {
                if let Ok(n) = n.parse::<u64>() {
                    highest = highest.max(n);
                }
            }
        }
    }
    let id = format!("CHI-ITEM-{}", highest + 1);
    let path = work
        .add_list_item_with_section_id(&release.change_set_path, &id)
        .unwrap_or_else(|_| work.add_list_item(&release.change_set_path));
    let form = format!("{}/content", path);
    work.set_headline(&path, &title);
    work.set_form_field(&form, "category", &category);
    work.set_form_field(&form, "todo", &todo);
    if let Some(s) = &source {
        work.set_form_field(&form, "source", s);
    }
    for (key, value) in &by_field {
        if !value.is_empty() {
            work.set_form_field(&form, key, &value.join(", "));
        }
    }
    work.set_form_field(&form, "status", &status);
    Ok(SpecChangeSetOpResult::done(
        index,
        &o.op,
        &id,
        &status,
        confirm(Some(&kind), Some(&category)),
    ))
}
