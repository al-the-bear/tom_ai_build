//! The dependency update (`tom_specs_release_cycles.md` §RCY-DEP-UPD;
//! `tomspecs :spec-dep-update`) — the port of the Dart reference's
//! `spec_dep_update.dart`: what is to be filed for the release document
//! `PRM`'s dependency changes, the back-sync of the todos already filed, the
//! double check, the planning state written into the entries, and the
//! proposals for a person.
//!
//! The update computes; it writes nothing but the `PRM`'s dependency changes,
//! and those only through [`SpecDepUpdateResult::write_to`]. The todo side is
//! a plan ([`SpecDepUpdatePlan`], format `dependency-update-plan/1.0`) the
//! extension applies through its todo writers, and its record of what it
//! created comes back through [`apply_dependency_update`].
//!
//! Like [`check_dependencies`] it reads no file: the todos are a
//! [`SpecDepTodo`] snapshot, the interface extracts and the provider
//! releases' statuses are given by the caller, so it runs alike in every
//! runtime. The conformance tier `dep_update_cases.json` holds the ports to
//! one outcome.

use std::collections::{BTreeSet, HashMap, HashSet};

use crate::json::Json;
use crate::spec_dep_check::{
    check_dependencies, SpecDepCheckCode, SpecDepCheckOptions, SpecDepCheckResult, SpecDepTodo,
    SpecDepTodoProcess, SPEC_DEP_FRAGMENT_MEDIA_TYPE,
};
use crate::spec_document::SpecDocument;
use crate::spec_document_set::SpecDocumentSet;
use crate::spec_embedded::SpecEmbeddedContent;
use crate::spec_json_schema::SpecSchemaResolver;
use crate::spec_model::SpecModel;
use crate::spec_release::{
    read_spec_release, split_release_list, SpecDependencyChange, SpecGeneratedTodo, SpecProvider,
    SpecRelease,
};
use crate::spec_release_checks::SPEC_LEFT_ITEM_STATUSES;
use crate::spec_version_compare::SpecEmbeddedChange;

/// The plan's format id.
pub const K_DEP_UPDATE_PLAN_FORMAT: &str = "dependency-update-plan";

/// The plan's format version.
pub const K_DEP_UPDATE_PLAN_VERSION: &str = "1.0";

/// The `$id` of the plan's JSON Schema (bundled with `tomspecs`).
pub const K_DEP_UPDATE_PLAN_SCHEMA_ID: &str = "https://raw.githubusercontent.com/al-the-bear/\
tom_binaries/main/schemas/dependency-update-plan/1.0/dependency-update-plan.schema.json";

/// The format id of the extension's record of what it created.
pub const K_DEP_UPDATE_APPLIED_FORMAT: &str = "dependency-update-applied";

/// The owner's tracking flow, `tracking@<owner quest>`, on every filed todo.
pub const K_DEP_TRACKING_FLOW: &str = "tracking";

/// The events every filed todo raises the dependency update on, as
/// `(when, action)` ([`dep_update_on_event`] is its JSON).
pub const K_DEP_UPDATE_ON_EVENT: [(&str, &str); 3] = [
    ("status", "dependency_update"),
    ("flow", "dependency_update"),
    ("member_added", "dependency_update"),
];

/// [`K_DEP_UPDATE_ON_EVENT`] as the `on_event` list of a filed todo.
pub fn dep_update_on_event() -> Json {
    Json::Array(
        K_DEP_UPDATE_ON_EVENT
            .iter()
            .map(|(when, action)| obj(vec![("when", s(when)), ("action", s(action))]))
            .collect(),
    )
}

/// The media type of the release document's dependency changes (`DEPCH`).
pub const K_DEP_CHANGES_MEDIA_TYPE: &str = "application/vnd.tom.tomspecs.dependency-changes+yaml";

/// The places of a dependency change entry the dependency update writes on
/// its own (planning state, dependency change 1.2), as JSON Pointers into the
/// entry. A change confined to them is a planning write, never a change of
/// the specification ([`spec_planning_writes`]).
pub const K_DEP_PLANNING_PLACES: [&str; 5] = [
    "/spec/generated",
    "/spec/state",
    "/spec/plannedAvailability",
    "/spec/providerRelease",
    "/spec/providerReleaseStatus",
];

/// The planning writes among `changes`, the changes of an embedded value of
/// the content `def` ([`diff_embedded_values`](crate::diff_embedded_values)):
/// by index, the changes of every entry of the dependency changes (media
/// type [`K_DEP_CHANGES_MEDIA_TYPE`]) whose changes are all at or below a
/// [`K_DEP_PLANNING_PLACES`] place — the entry's other fields unchanged. An
/// entry added or removed whole, or one with any other change, contributes
/// none. Empty for any other value. The round end lists them apart.
pub fn spec_planning_writes(
    def: Option<&SpecEmbeddedContent>,
    changes: &[SpecEmbeddedChange],
) -> BTreeSet<usize> {
    let Some(def) = def else {
        return BTreeSet::new();
    };
    if def.media_type.as_deref() != Some(K_DEP_CHANGES_MEDIA_TYPE) {
        return BTreeSet::new();
    }
    let at_place = |pointer: &str| {
        K_DEP_PLANNING_PLACES.iter().any(|p| {
            pointer == *p || (pointer.starts_with(p) && pointer[p.len()..].starts_with('/'))
        })
    };
    let mut by_entry: Vec<(String, Vec<usize>)> = Vec::new();
    let mut mixed: BTreeSet<String> = BTreeSet::new();
    for (i, c) in changes.iter().enumerate() {
        let Some(key) = &c.key else { continue };
        match by_entry.iter_mut().find(|(k, _)| k == key) {
            Some(slot) => slot.1.push(i),
            None => by_entry.push((key.clone(), vec![i])),
        }
        if !at_place(&c.pointer) {
            mixed.insert(key.clone());
        }
    }
    by_entry
        .into_iter()
        .filter(|(k, _)| !mixed.contains(k))
        .flat_map(|(_, v)| v)
        .collect()
}

/// The entry states (`spec.state`, dependency change 1.2), in the order the
/// update derives them.
pub const K_DEP_ENTRY_STATES: [&str; 8] = [
    "to-file",
    "filed",
    "accepted",
    "agreed",
    "in-work",
    "available",
    "refused",
    "withdrawn",
];

/// The entry states at which the interface is agreed: a feature needing only
/// such entries is takeable.
pub const K_DEP_AGREED_STATES: [&str; 3] = ["agreed", "in-work", "available"];

/// The tracking flow's status for an entry state (`tracking.flow.yaml`:
/// filed, accepted, in-work, delivered, refused, withdrawn), as
/// `(state, status)`. `to-file` has none: nothing is filed to track.
pub const K_DEP_TRACKING_STATUS_OF_STATE: [(&str, &str); 7] = [
    ("filed", "filed"),
    ("accepted", "accepted"),
    ("agreed", "accepted"),
    ("in-work", "in-work"),
    ("available", "delivered"),
    ("refused", "refused"),
    ("withdrawn", "withdrawn"),
];

/// The tracking status of the entry state `state`
/// ([`K_DEP_TRACKING_STATUS_OF_STATE`]), or `None`.
pub fn dep_tracking_status_of_state(state: &str) -> Option<&'static str> {
    K_DEP_TRACKING_STATUS_OF_STATE
        .iter()
        .find(|(k, _)| *k == state)
        .map(|(_, v)| *v)
}

/// The tracking flow of a group shared by several entries, from the tracking
/// statuses of the entries its members serve: `withdrawn` when every entry
/// is, `refused` when every one left is refused, `delivered` when every one
/// left has ended, `in-work` while one is in work or delivered, `accepted`
/// when one is accepted, else `filed`; `None` for none (left alone).
pub fn dep_group_tracking_status<S: AsRef<str>>(statuses: &[S]) -> Option<&'static str> {
    if statuses.is_empty() {
        return None;
    }
    let open: Vec<&str> = statuses
        .iter()
        .map(|s| s.as_ref())
        .filter(|s| *s != "withdrawn")
        .collect();
    if open.is_empty() {
        return Some("withdrawn");
    }
    if open.iter().all(|s| *s == "refused") {
        return Some("refused");
    }
    if open.iter().all(|s| *s == "delivered" || *s == "refused") {
        return Some("delivered");
    }
    if open.iter().any(|s| *s == "in-work" || *s == "delivered") {
        return Some("in-work");
    }
    if open.contains(&"accepted") {
        return Some("accepted");
    }
    Some("filed")
}

/// The flow statuses that refuse a filed todo.
pub const K_DEP_REFUSED_FLOW_STATUSES: [&str; 2] = ["refused", "rejected"];

/// The negotiation's end statuses whose interface is a proposal.
pub const K_DEP_NEGOTIATION_OUTCOMES: [&str; 2] = ["agreed", "modified"];

/// The kind of a proposal for a person.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum SpecDepProposalKind {
    /// The provider edited the body (`depBodyDrift` theirs, both or
    /// unknown): its interface is proposed for our integration
    /// specification.
    InterfaceChanged,
    /// A negotiation ended `agreed` or `modified` with an interface that
    /// differs from ours: the agreed interface is proposed as ours.
    NegotiationOutcome,
    /// Our interface section changed since the body was filed
    /// (`depBodyDrift` ours): the refreshed body is proposed to the provider.
    BodyRefresh,
    /// The provider added a member to a filed group (`depAddedTodo`).
    MemberAdded,
    /// A filed todo was deleted (`depRefDeleted`): refile it, or mark the
    /// entry refused.
    TodoDeleted,
}

impl SpecDepProposalKind {
    /// Every kind, in declaration order.
    pub const ALL: [SpecDepProposalKind; 5] = [
        SpecDepProposalKind::InterfaceChanged,
        SpecDepProposalKind::NegotiationOutcome,
        SpecDepProposalKind::BodyRefresh,
        SpecDepProposalKind::MemberAdded,
        SpecDepProposalKind::TodoDeleted,
    ];

    /// The kind's name, as the plan writes it.
    pub fn name(self) -> &'static str {
        match self {
            SpecDepProposalKind::InterfaceChanged => "interfaceChanged",
            SpecDepProposalKind::NegotiationOutcome => "negotiationOutcome",
            SpecDepProposalKind::BodyRefresh => "bodyRefresh",
            SpecDepProposalKind::MemberAdded => "memberAdded",
            SpecDepProposalKind::TodoDeleted => "todoDeleted",
        }
    }

    /// The kind named `name`, or `None`.
    pub fn from_name(name: &str) -> Option<SpecDepProposalKind> {
        Self::ALL.iter().copied().find(|k| k.name() == name)
    }
}

/// The update refused, nothing written: the `PRM`'s dependency changes do
/// not read (`embeddedParse`, `embeddedMissing`) or are no list
/// (`embeddedSchema`), or the applied record does not fit the plan
/// (`appliedInvalid`).
#[derive(Debug, Clone, PartialEq)]
pub struct SpecDepUpdateRefusal {
    /// The refusal's code.
    pub code: String,
    /// Prose for the reader.
    pub message: String,
}

impl SpecDepUpdateRefusal {
    fn new(code: &str, message: String) -> SpecDepUpdateRefusal {
        SpecDepUpdateRefusal {
            code: code.to_string(),
            message,
        }
    }
}

impl std::fmt::Display for SpecDepUpdateRefusal {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "SpecDepUpdateRefusal({}): {}", self.code, self.message)
    }
}

impl std::error::Error for SpecDepUpdateRefusal {}

/// The plan: what the extension applies on the todo side, what the update
/// derived, and what it wrote into the `PRM`. Every list holds JSON objects
/// in the shape of the schema `dependency-update-plan/1.0`.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecDepUpdatePlan {
    /// The release, `<product>@<version>`.
    pub release: String,
    /// The `PRM` as a `source` names it.
    pub prm: String,
    /// The owner's quest.
    pub owner_quest: String,
    /// The id stem of the todos it files ([`dep_update_id_stem`]).
    pub id_stem: String,
    /// Todos to create.
    pub create: Vec<Json>,
    /// Fields to set on existing todos.
    pub update: Vec<Json>,
    /// Reference todos to place in other quests.
    pub place: Vec<Json>,
    /// Proposals for a person ([`SpecDepProposalKind`]).
    pub proposals: Vec<Json>,
    /// Messages to other quests' quest masters.
    pub messages: Vec<Json>,
    /// The takeable features and ready stages, never written.
    pub derived: Json,
    /// What this run wrote into the `PRM` (`entry`, `field`, `old`, `new`).
    pub prm_writes: Vec<Json>,
    /// The double check after the writes.
    pub check: SpecDepCheckResult,
}

impl SpecDepUpdatePlan {
    /// The plan file's JSON (`dependency-update-plan/1.0`).
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("format", s(K_DEP_UPDATE_PLAN_FORMAT)),
            ("formatVersion", s(K_DEP_UPDATE_PLAN_VERSION)),
            ("release", s(&self.release)),
            ("prm", s(&self.prm)),
            ("ownerQuest", s(&self.owner_quest)),
            ("idStem", s(&self.id_stem)),
            ("create", Json::Array(self.create.clone())),
            ("update", Json::Array(self.update.clone())),
            ("place", Json::Array(self.place.clone())),
            ("proposals", Json::Array(self.proposals.clone())),
            ("messages", Json::Array(self.messages.clone())),
            ("derived", self.derived.clone()),
            ("prmWrites", Json::Array(self.prm_writes.clone())),
            ("check", self.check.to_json()),
        ])
    }
}

/// What [`plan_dependency_update`] and [`apply_dependency_update`] answer:
/// the plan and the dependency changes as they are to be written.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecDepUpdateResult {
    /// The plan.
    pub plan: SpecDepUpdatePlan,
    /// The `DEPCH` value to write: every entry, the planning state brought
    /// in.
    pub entries: Vec<Json>,
    /// The path of the dependency changes' embedded member.
    pub path: String,
}

impl SpecDepUpdateResult {
    /// Whether the run changes the `PRM`.
    pub fn changes_prm(&self) -> bool {
        !self.plan.prm_writes.is_empty()
    }

    /// Writes [`entries`](Self::entries) into `prm` (the release's `PRM`)
    /// with `set_embedded`: canonical YAML, no change marks. Nothing is
    /// written when nothing changed.
    pub fn write_to(
        &self,
        prm: &mut SpecDocument,
        model: &SpecModel,
        schemas: Option<&SpecSchemaResolver>,
    ) -> Result<(), crate::SpecEmbeddedException> {
        if !self.changes_prm() {
            return Ok(());
        }
        prm.set_embedded(
            &self.path,
            &Json::Array(self.entries.clone()),
            model,
            schemas,
        )
    }
}

/// The id stem of the todos the update files for `release`: the product
/// without a leading `tom_` and without underscores, `dep`, and the
/// version's digits (`tom_uam@1.1.0` → `uamdep110`).
pub fn dep_update_id_stem(release: &SpecRelease) -> String {
    let mut product = release
        .release
        .product
        .clone()
        .unwrap_or_else(|| "product".to_string());
    if let Some(rest) = product.strip_prefix("tom_") {
        product = rest.to_string();
    }
    let product: String = product
        .chars()
        .filter(|c| c.is_ascii_lowercase() || c.is_ascii_digit())
        .collect();
    let digits: String = release
        .release
        .version
        .as_deref()
        .unwrap_or("")
        .chars()
        .filter(|c| c.is_ascii_digit())
        .collect();
    format!("{}dep{}", product, digits)
}

/// The options of [`plan_dependency_update`] and [`apply_dependency_update`].
#[derive(Debug, Clone, Default)]
pub struct SpecDepUpdateOptions<'a> {
    /// The todo snapshot.
    pub todos: Vec<SpecDepTodo>,
    /// The owning product's quest; every todo is created there.
    pub owner_quest: String,
    /// The `PRM` as a `source` names it
    /// (`<product-folder>/releases/<version>/<file>`); its last segment is
    /// the check's `prm_file`.
    pub prm_source: String,
    /// The current interface extract of each entry (`DEP-<n>` → fragment
    /// text, [`SPEC_DEP_FRAGMENT_MEDIA_TYPE`]): the body of what is filed and
    /// the `ours` side of a proposal.
    pub interface_bodies: HashMap<String, String>,
    /// The status (`ReleaseStatus`) of a TomSpecs provider's release in its
    /// `PRM`, by `<product>@<version>`.
    pub provider_releases: HashMap<String, String>,
    /// The date of our phases (`phase4` → `YYYY-MM-DD`) a filed todo's `due`
    /// is taken from (`byContract`, `byImplementation`); a phase without a
    /// date files no `due`.
    pub phase_dates: HashMap<String, String>,
    /// The check's: the todo files that did not parse.
    pub unreadable: Vec<String>,
    /// The check's: the product's other open `PRM`s.
    pub other_releases: Vec<&'a SpecRelease>,
    /// The check's: the entry ids absent at `--since`.
    pub excused_entries: HashSet<String>,
    /// The check's: the gate the check runs before.
    pub gate: Option<String>,
    /// The check's: the integration specification at a commit, by commit.
    pub integration_at: HashMap<String, SpecDocument>,
}

/// Plans the dependency update of `release` (read from `set`) against the
/// todos of `options` (`tom_specs_release_cycles.md` §RCY-DEP-BAC,
/// §RCY-DEP-UPD). Refused with a [`SpecDepUpdateRefusal`] when the
/// dependency changes do not read.
pub fn plan_dependency_update(
    release: &SpecRelease,
    set: &SpecDocumentSet<'_>,
    options: &SpecDepUpdateOptions<'_>,
) -> Result<SpecDepUpdateResult, SpecDepUpdateRefusal> {
    refuse_unreadable(release, set)?;
    let mut u = Update::new(release, set, options, Vec::new());
    let entries = u.back_sync();
    u.file_todos();
    u.finish(entries)
}

/// Writes the extension's record of what it created (`applied`, format
/// `dependency-update-applied`: `created`, each `{key, entry, todo, flow?,
/// flowStatus?, status?}`) into the entries' `generated`, then back-syncs
/// and re-checks as [`plan_dependency_update`] does; the plan's `create` and
/// `place` are then empty for what was applied. Refused: `appliedInvalid`
/// for a record of another format or naming an entry the `PRM` lacks, and
/// what [`plan_dependency_update`] refuses.
pub fn apply_dependency_update(
    release: &SpecRelease,
    set: &SpecDocumentSet<'_>,
    applied: &Json,
    options: &SpecDepUpdateOptions<'_>,
) -> Result<SpecDepUpdateResult, SpecDepUpdateRefusal> {
    refuse_unreadable(release, set)?;
    if applied.get("format").and_then(|v| v.as_str()) != Some(K_DEP_UPDATE_APPLIED_FORMAT) {
        return Err(SpecDepUpdateRefusal::new(
            "appliedInvalid",
            format!(
                "the applied record is no {} record",
                K_DEP_UPDATE_APPLIED_FORMAT
            ),
        ));
    }
    let ids: HashSet<&str> = release
        .dependency_changes
        .iter()
        .map(|d| d.id.as_str())
        .collect();
    let mut by_entry: Vec<(String, Vec<Json>)> = Vec::new();
    let created: &[Json] = applied
        .get("created")
        .and_then(|v| v.as_array())
        .unwrap_or(&[]);
    for c in created {
        let entry = c.get("entry").and_then(|v| v.as_str());
        let todo = c.get("todo").and_then(|v| v.as_str());
        let (Json::Object(_), Some(entry), Some(todo)) = (c, entry, todo) else {
            return Err(SpecDepUpdateRefusal::new(
                "appliedInvalid",
                "every created todo names its entry and its todo".to_string(),
            ));
        };
        if !ids.contains(entry) {
            return Err(SpecDepUpdateRefusal::new(
                "appliedInvalid",
                format!(
                    "the applied record names {}, which the PRM does not have",
                    entry
                ),
            ));
        }
        let mut item = obj(vec![("todo", s(todo))]);
        for k in ["flow", "flowStatus", "status"] {
            match c.get(k) {
                None | Some(Json::Null) => {}
                Some(v) => oset(&mut item, k, v.clone()),
            }
        }
        match by_entry.iter_mut().find(|(k, _)| k == entry) {
            Some(slot) => slot.1.push(item),
            None => by_entry.push((entry.to_string(), vec![item])),
        }
    }
    let mut u = Update::new(release, set, options, by_entry);
    let entries = u.back_sync();
    u.file_todos();
    u.finish(entries)
}

fn refuse_unreadable(
    release: &SpecRelease,
    set: &SpecDocumentSet<'_>,
) -> Result<(), SpecDepUpdateRefusal> {
    if let Some(error) = &release.dependency_changes_error {
        return Err(SpecDepUpdateRefusal::new(
            error,
            format!(
                "the dependency changes ({}) do not read as YAML; nothing is written until a \
                 person repairs the block",
                release.dependency_changes_path
            ),
        ));
    }
    // A block that reads, but as no list, holds no entry the update could
    // rewrite without losing what a person wrote there.
    let path = &release.dependency_changes_path;
    let Some(prm) = release.prm(set) else {
        return Ok(());
    };
    match prm.content(path) {
        None => return Ok(()),
        Some(text) if text.trim().is_empty() => return Ok(()),
        Some(_) => {}
    }
    if let Ok(Some(Json::Array(_))) = prm.embedded(path) {
        return Ok(());
    }
    Err(SpecDepUpdateRefusal::new(
        "embeddedSchema",
        format!(
            "the dependency changes ({}) are no list of entries; nothing is written until a \
             person repairs the block",
            path
        ),
    ))
}

// --- JSON helpers -------------------------------------------------------------

fn obj(kv: Vec<(&str, Json)>) -> Json {
    Json::Object(kv.into_iter().map(|(k, v)| (k.to_string(), v)).collect())
}

fn s(v: &str) -> Json {
    Json::Str(v.to_string())
}

fn opt(v: Option<&str>) -> Json {
    v.map(s).unwrap_or(Json::Null)
}

fn strs(v: &[String]) -> Json {
    Json::Array(v.iter().map(|x| s(x)).collect())
}

/// Sets `key` of the object `o` (in place, appended when new).
fn oset(o: &mut Json, key: &str, value: Json) {
    if let Json::Object(pairs) = o {
        match pairs.iter_mut().find(|(k, _)| k == key) {
            Some(slot) => slot.1 = value,
            None => pairs.push((key.to_string(), value)),
        }
    }
}

fn oremove(o: &mut Json, key: &str) {
    if let Json::Object(pairs) = o {
        pairs.retain(|(k, _)| k != key);
    }
}

fn ostr<'j>(o: &'j Json, key: &str) -> Option<&'j str> {
    o.get(key).and_then(|v| v.as_str())
}

/// `a` and `b` the same value, key order aside and numbers by value.
fn same(a: &Json, b: &Json) -> bool {
    match (a, b) {
        (Json::Int(x), Json::Float(y)) | (Json::Float(y), Json::Int(x)) => (*x as f64) == *y,
        (Json::Array(x), Json::Array(y)) => {
            x.len() == y.len() && x.iter().zip(y).all(|(p, q)| same(p, q))
        }
        (Json::Object(x), Json::Object(y)) => {
            x.len() == y.len()
                && x.iter()
                    .all(|(k, v)| y.iter().any(|(k2, v2)| k == k2 && same(v, v2)))
        }
        _ => a == b,
    }
}

/// `v` as JavaScript's `String(v)` prints a string member.
fn text_of(v: &Json) -> String {
    match v {
        Json::Str(x) => x.clone(),
        Json::Null => "null".to_string(),
        Json::Bool(b) => b.to_string(),
        other => crate::spec_json_encode(other),
    }
}

/// The phase number in `phase4`, `beforePhase4`; `beforeRelease` is 9.
fn phase_no(v: Option<&str>) -> Option<u32> {
    let v = v?;
    if v == "beforeRelease" {
        return Some(9);
    }
    v.bytes()
        .find(|c| (b'1'..=b'9').contains(c))
        .map(|c| (c - b'0') as u32)
}

/// Whether `v` is a `YYYY-MM-DD` date, and nothing else.
fn is_date(v: &str) -> bool {
    let b = v.as_bytes();
    b.len() == 10
        && b.iter().enumerate().all(|(i, c)| match i {
            4 | 7 => *c == b'-',
            _ => c.is_ascii_digit(),
        })
}

/// An ordered map by string key, in insertion order.
fn omap_get<'v, V>(m: &'v [(String, V)], key: &str) -> Option<&'v V> {
    m.iter().find(|(k, _)| k == key).map(|(_, v)| v)
}

fn omap_set<V>(m: &mut Vec<(String, V)>, key: &str, value: V) {
    match m.iter_mut().find(|(k, _)| k == key) {
        Some(slot) => slot.1 = value,
        None => m.push((key.to_string(), value)),
    }
}

/// The named parts of a todo to create ([`Update::todo`]).
#[derive(Default)]
struct TodoParts {
    flows: Vec<Json>,
    body: bool,
    user_action: bool,
    due: Option<String>,
    remind: Option<Json>,
    reminders: Option<Json>,
    group: Option<String>,
    category: Option<&'static str>,
    optional: bool,
    primary: bool,
}

struct Update<'x, 's, 'm> {
    r: &'x SpecRelease,
    set: &'s SpecDocumentSet<'m>,
    o: &'x SpecDepUpdateOptions<'x>,
    applied: Vec<(String, Vec<Json>)>,
    /// The todos by ref, in first-seen order; a live record wins over a
    /// deleted one of the same ref.
    todos: Vec<&'x SpecDepTodo>,
    index: HashMap<String, usize>,
    stem: String,

    create: Vec<Json>,
    update: Vec<Json>,
    place: Vec<Json>,
    messages: Vec<Json>,
    writes: Vec<Json>,
    /// The state each entry was derived to, by id.
    states: HashMap<String, String>,
    /// The generated items each entry holds after the back-sync, by id.
    generated: Vec<(String, Vec<Json>)>,
    /// The todos an entry gains or gives up because each is attributed to
    /// its own entry ([`Update::place_members`]).
    place_in: Vec<(String, Vec<String>)>,
    place_out: HashMap<String, HashSet<String>>,
    /// The live groups the entries list, each with the first entry listing
    /// it.
    groups_listed: Vec<(String, String)>,
}

impl<'x, 's, 'm> Update<'x, 's, 'm> {
    fn new(
        r: &'x SpecRelease,
        set: &'s SpecDocumentSet<'m>,
        o: &'x SpecDepUpdateOptions<'x>,
        applied: Vec<(String, Vec<Json>)>,
    ) -> Self {
        let mut todos: Vec<&'x SpecDepTodo> = Vec::new();
        let mut index: HashMap<String, usize> = HashMap::new();
        for t in &o.todos {
            match index.get(&t.ref_) {
                None => {
                    index.insert(t.ref_.clone(), todos.len());
                    todos.push(t);
                }
                Some(&i) => {
                    if todos[i].deleted && !t.deleted {
                        todos[i] = t;
                    }
                }
            }
        }
        Update {
            r,
            set,
            o,
            applied,
            todos,
            index,
            stem: dep_update_id_stem(r),
            create: Vec::new(),
            update: Vec::new(),
            place: Vec::new(),
            messages: Vec::new(),
            writes: Vec::new(),
            states: HashMap::new(),
            generated: Vec::new(),
            place_in: Vec::new(),
            place_out: HashMap::new(),
            groups_listed: Vec::new(),
        }
    }

    fn by_ref(&self, r: &str) -> Option<&'x SpecDepTodo> {
        self.index.get(r).map(|&i| self.todos[i])
    }

    fn prm_file(&self) -> String {
        self.o
            .prm_source
            .rsplit('/')
            .next()
            .unwrap_or("")
            .to_string()
    }

    fn owner_file(&self) -> String {
        format!("todos.{}.todo.yaml", self.o.owner_quest)
    }

    fn source_of(&self, d: &SpecDependencyChange) -> String {
        format!("tomspecs:{}#{}", self.o.prm_source, d.id)
    }

    fn provider_of(&self, d: &SpecDependencyChange) -> Option<&'x SpecProvider> {
        self.r
            .providers
            .iter()
            .find(|p| Some(&p.id) == d.provider.as_ref())
    }

    fn live(t: Option<&SpecDepTodo>) -> Option<&SpecDepTodo> {
        t.filter(|t| !t.deleted)
    }

    fn todo_of(&self, i: &Json) -> Option<&'x SpecDepTodo> {
        ostr(i, "todo").and_then(|r| self.by_ref(r))
    }

    fn live_todo_of(&self, i: &Json) -> Option<&'x SpecDepTodo> {
        self.todo_of(i).filter(|t| !t.deleted)
    }

    // --- Back-sync ---------------------------------------------------------

    fn back_sync(&mut self) -> Vec<Json> {
        self.place_members();
        let r = self.r;
        let mut out = Vec::new();
        for d in &r.dependency_changes {
            let mut entry = match &d.entry {
                e @ Json::Object(_) => e.clone(),
                _ => Json::Object(Vec::new()),
            };
            let mut spec = match entry.get("spec") {
                Some(o @ Json::Object(_)) => o.clone(),
                _ => Json::Object(Vec::new()),
            };

            let gone = self.place_out.get(&d.id).cloned().unwrap_or_default();
            let mut items: Vec<Json> = d
                .generated
                .iter()
                .filter(|g| !gone.contains(g.todo.as_deref().unwrap_or("")))
                .map(item_of)
                .collect();
            if let Some(applied) = omap_get(&self.applied, &d.id) {
                for a in applied {
                    if items.iter().any(|i| i.get("todo") == a.get("todo")) {
                        continue;
                    }
                    items.push(a.clone());
                }
            }
            if let Some(refs) = omap_get(&self.place_in, &d.id) {
                for r in refs {
                    if items.iter().any(|i| ostr(i, "todo") == Some(r.as_str())) {
                        continue;
                    }
                    items.push(obj(vec![("todo", s(r))]));
                }
            }
            for i in items.iter_mut() {
                let Some(t) = self.live_todo_of(i) else {
                    continue;
                };
                if let Some(st) = &t.status {
                    oset(i, "status", s(st));
                }
                let flow = ostr(i, "flow").map(str::to_string);
                if let Some(p) = flow.and_then(|f| process(t, &f)) {
                    if let Some(ps) = &p.status {
                        oset(i, "flowStatus", s(ps));
                    }
                }
            }
            // The schema's key order: todo, flow, flowStatus, status.
            let items: Vec<Json> = items
                .iter()
                .map(|i| {
                    let mut o = Vec::new();
                    for k in ["todo", "flow", "flowStatus", "status"] {
                        match i.get(k) {
                            None | Some(Json::Null) => {}
                            Some(v) => o.push((k.to_string(), v.clone())),
                        }
                    }
                    Json::Object(o)
                })
                .collect();
            omap_set(&mut self.generated, &d.id, items.clone());

            let provider = self.provider_of(d);
            let work = work_items(d, &items);
            let due = self.planned_availability(&work);
            let mut provider_release: Option<String> = None;
            let mut provider_status: Option<String> = None;
            let candidate_todo = if d.form.as_deref() != Some("candidate") || work.is_empty() {
                None
            } else {
                self.live_todo_of(&work[0])
            };
            if let Some(t) = candidate_todo {
                if let Some(ci) = &t.change_item {
                    if let Some(hash) = ci.find('#').filter(|h| *h > 0) {
                        let pr = ci[..hash].to_string();
                        // A release whose PRM was not read keeps the status
                        // recorded.
                        provider_status = match self.o.provider_releases.get(&pr) {
                            Some(st) => Some(st.clone()),
                            None if Some(&pr) == d.provider_release.as_ref() => {
                                d.provider_release_status.clone()
                            }
                            None => None,
                        };
                        provider_release = Some(pr);
                    }
                }
            }
            let state = self.state(d, &items, &work, provider_status.as_deref());
            self.states.insert(d.id.clone(), state.clone());

            let generated = if items.is_empty() {
                Json::Null
            } else {
                Json::Array(items.clone())
            };
            self.set_spec(d, &mut spec, "generated", generated);
            self.set_spec(d, &mut spec, "state", s(&state));
            let planned = due.or_else(|| d.planned_availability.clone());
            self.set_spec(d, &mut spec, "plannedAvailability", opt(planned.as_deref()));
            // A deleted candidate keeps what was recorded.
            if candidate_todo.is_some() {
                self.set_spec(
                    d,
                    &mut spec,
                    "providerRelease",
                    opt(provider_release.as_deref()),
                );
                self.set_spec(
                    d,
                    &mut spec,
                    "providerReleaseStatus",
                    opt(provider_status.as_deref()),
                );
            }
            oset(&mut entry, "spec", spec);
            out.push(entry);

            self.tracking_updates(d, &items, &state, provider);
        }
        self.group_tracking();
        out
    }

    // --- Placing added members ----------------------------------------------

    fn is_group(t: Option<&SpecDepTodo>, item_status: Option<&str>) -> bool {
        t.and_then(|t| t.status.as_deref()).or(item_status) == Some("group")
    }

    fn entry_of_own_source(&self, source: Option<&str>) -> Option<String> {
        self.r
            .dependency_changes
            .iter()
            .find(|d| source == Some(self.source_of(d).as_str()))
            .map(|d| d.id.clone())
    }

    /// The entry todo `t` serves: its source, the todo whose work filed it,
    /// the one entry its links name.
    fn attribute(&self, t: &SpecDepTodo, anchors: &HashMap<String, String>) -> Option<String> {
        if let Some(source) = &t.source {
            if source.starts_with("tomspecs:") {
                return self.entry_of_own_source(Some(source));
            }
        }
        if let Some(by) = t
            .filed_by_todo
            .as_ref()
            .and_then(|f| anchors.get(&ref_in(t.quest(), f)))
        {
            return Some(by.clone());
        }
        let mut linked: Vec<&String> = Vec::new();
        for l in t.blocked_by.iter().chain(t.dependencies.iter()) {
            if let Some(e) = anchors.get(&ref_in(t.quest(), l)) {
                if !linked.contains(&e) {
                    linked.push(e);
                }
            }
        }
        if linked.len() == 1 {
            Some(linked[0].clone())
        } else {
            None
        }
    }

    /// Attributes every todo the entries hold or their groups comprise to
    /// its own entry.
    fn place_members(&mut self) {
        let mut anchors: HashMap<String, String> = HashMap::new();
        let mut listed_in: HashMap<String, String> = HashMap::new();
        let mut candidates: Vec<String> = Vec::new();
        let candidate = |c: &mut Vec<String>, r: String| {
            if !c.contains(&r) {
                c.push(r);
            }
        };
        let r = self.r;
        for d in &r.dependency_changes {
            for g in &d.generated {
                let Some(rf) = &g.todo else { continue };
                listed_in.entry(rf.clone()).or_insert_with(|| d.id.clone());
                let Some(t) = Self::live(self.by_ref(rf)) else {
                    continue;
                };
                if Self::is_group(Some(t), g.status.as_deref()) {
                    if omap_get(&self.groups_listed, rf).is_none() {
                        self.groups_listed.push((rf.clone(), d.id.clone()));
                    }
                    for m in &t.members {
                        candidate(&mut candidates, ref_in(t.quest(), m));
                    }
                } else if t.source.as_deref() == Some(self.source_of(d).as_str()) {
                    anchors.insert(rf.clone(), d.id.clone());
                } else {
                    candidate(&mut candidates, rf.clone());
                }
            }
        }
        let mut attributed: HashMap<String, String> = HashMap::new();
        let mut changed = true;
        while changed {
            changed = false;
            for rf in &candidates {
                if attributed.contains_key(rf) || anchors.contains_key(rf) {
                    continue;
                }
                let Some(t) = Self::live(self.by_ref(rf)) else {
                    continue;
                };
                if Self::is_group(Some(t), None) {
                    continue;
                }
                let mut known = anchors.clone();
                known.extend(attributed.iter().map(|(k, v)| (k.clone(), v.clone())));
                let Some(entry) = self.attribute(t, &known) else {
                    continue;
                };
                attributed.insert(rf.clone(), entry);
                changed = true;
            }
        }
        for rf in &candidates {
            let Some(entry) = attributed.get(rf) else {
                continue;
            };
            let listed = listed_in.get(rf);
            if listed == Some(entry) {
                continue;
            }
            if let Some(listed) = listed {
                self.place_out
                    .entry(listed.clone())
                    .or_default()
                    .insert(rf.clone());
            }
            match self.place_in.iter_mut().find(|(k, _)| k == entry) {
                Some(slot) => slot.1.push(rf.clone()),
                None => self.place_in.push((entry.clone(), vec![rf.clone()])),
            }
        }
    }

    /// The tracking flow of every group the entries list, from the entries
    /// its members serve.
    fn group_tracking(&mut self) {
        let owner = self.o.owner_quest.clone();
        for (rf, listing) in self.groups_listed.clone() {
            let g = self.by_ref(&rf).expect("a listed group");
            let members: HashSet<String> = g.members.iter().map(|m| ref_in(g.quest(), m)).collect();
            let mut entries: Vec<&String> = Vec::new();
            for (id, items) in &self.generated {
                if items.iter().any(|i| {
                    let t = ostr(i, "todo");
                    t != Some(rf.as_str()) && t.is_some_and(|t| members.contains(t))
                }) {
                    entries.push(id);
                }
            }
            let mut statuses: Vec<&str> = Vec::new();
            let listing_only = [&listing];
            let over: Vec<&String> = if entries.is_empty() {
                listing_only.to_vec()
            } else {
                entries
            };
            for e in over {
                if let Some(st) = self
                    .states
                    .get(e)
                    .and_then(|st| dep_tracking_status_of_state(st))
                {
                    statuses.push(st);
                }
            }
            let Some(status) = dep_group_tracking_status(&statuses) else {
                continue;
            };
            let tracking = process(g, &format!("{}@{}", K_DEP_TRACKING_FLOW, owner));
            if tracking.and_then(|p| p.status.as_deref()) == Some(status) {
                continue;
            }
            self.update.push(obj(vec![
                ("entry", s(&listing)),
                ("todo", s(&rf)),
                ("quest", s(g.quest())),
                ("file", s(&format!("todos.{}.todo.yaml", g.quest()))),
                ("fields", tracking_fields(&owner, status)),
            ]));
        }
    }

    /// The live group the entries list that comprises `todo`, or `None`.
    fn group_of(&self, todo: Option<&str>) -> Option<String> {
        for (rf, _) in &self.groups_listed {
            let g = self.by_ref(rf).expect("a listed group");
            if g.members
                .iter()
                .any(|m| Some(ref_in(g.quest(), m).as_str()) == todo)
            {
                return Some(rf.clone());
            }
        }
        None
    }

    fn planned_availability(&self, work: &[Json]) -> Option<String> {
        let mut latest: Option<String> = None;
        for i in work {
            let Some(due) = self.live_todo_of(i).and_then(|t| t.due.as_ref()) else {
                continue;
            };
            if !is_date(due) {
                continue;
            }
            if latest.as_ref().is_none_or(|l| due > l) {
                latest = Some(due.clone());
            }
        }
        latest
    }

    fn state(
        &self,
        d: &SpecDependencyChange,
        items: &[Json],
        work: &[Json],
        provider_status: Option<&str>,
    ) -> String {
        if d.status.as_deref() == Some("cancelled") {
            return "withdrawn".into();
        }
        if items.is_empty() {
            return "to-file".into();
        }
        let todos: Vec<&SpecDepTodo> = work.iter().filter_map(|i| self.live_todo_of(i)).collect();
        if todos.is_empty() {
            return d.state.clone().unwrap_or_else(|| "filed".into());
        }
        let flows: Vec<String> = work
            .iter()
            .filter_map(|i| match i.get("flowStatus") {
                None | Some(Json::Null) => None,
                Some(v) => Some(text_of(v)),
            })
            .collect();
        let status_is =
            |t: &SpecDepTodo, v: &[&str]| t.status.as_deref().is_some_and(|x| v.contains(&x));
        if todos.iter().any(|t| status_is(t, &["failed", "cancelled"]))
            || flows
                .iter()
                .any(|f| K_DEP_REFUSED_FLOW_STATUSES.contains(&f.as_str()))
        {
            return "refused".into();
        }
        let candidate = d.form.as_deref() == Some("candidate");
        let available = if candidate {
            provider_status == Some("released")
        } else {
            todos.iter().all(|t| status_is(t, &["completed"]))
        };
        if available {
            return "available".into();
        }
        // Only a change or our fork's change is worked in the todo itself.
        let worked = matches!(d.form.as_deref(), Some("change") | Some("fork"));
        let in_work = if candidate {
            provider_status == Some("inWork")
        } else {
            worked
                && todos
                    .iter()
                    .any(|t| status_is(t, &["in-progress", "completed"]))
        };
        if in_work {
            return "in-work".into();
        }
        let agreed = if candidate {
            provider_status.is_some()
        } else {
            flows.iter().any(|f| f == "agreed")
        };
        if agreed {
            return "agreed".into();
        }
        if flows.iter().any(|f| f == "accepted") {
            return "accepted".into();
        }
        "filed".into()
    }

    fn set_spec(&mut self, d: &SpecDependencyChange, spec: &mut Json, key: &str, value: Json) {
        let old = spec.get(key).cloned().unwrap_or(Json::Null);
        if same(&old, &value) {
            return;
        }
        if value == Json::Null {
            oremove(spec, key);
        } else {
            oset(spec, key, value.clone());
        }
        self.writes.push(obj(vec![
            ("entry", s(&d.id)),
            ("field", s(&format!("spec.{}", key))),
            ("old", old),
            ("new", value),
        ]));
    }

    fn tracking_updates(
        &mut self,
        d: &SpecDependencyChange,
        items: &[Json],
        state: &str,
        provider: Option<&SpecProvider>,
    ) {
        let owner = self.o.owner_quest.clone();
        let mut told = false;
        for i in items {
            let rf = ostr(i, "todo").map(str::to_string).unwrap_or_default();
            let Some(t) = Self::live(self.by_ref(&rf)) else {
                continue;
            };
            if Self::is_group(Some(t), None) {
                continue;
            }
            let mut fields = Json::Object(Vec::new());
            let tracking = process(t, &format!("{}@{}", K_DEP_TRACKING_FLOW, owner));
            if let Some(status) = dep_tracking_status_of_state(state) {
                if tracking.and_then(|p| p.status.as_deref()) != Some(status) {
                    oset(
                        &mut fields,
                        "processes",
                        Json::Array(vec![obj(vec![
                            ("process", s(K_DEP_TRACKING_FLOW)),
                            ("owner", s(&owner)),
                            ("status", s(status)),
                        ])]),
                    );
                }
            }
            let source = self.source_of(d);
            let placed_here = t.source.is_none()
                && omap_get(&self.place_in, &d.id).is_some_and(|v| v.contains(&rf));
            if t.source.as_deref() != Some(source.as_str())
                && (self.moved_here(t.source.as_deref()) || placed_here)
            {
                oset(&mut fields, "source", s(&source));
            }
            if fields.as_object().is_some_and(|f| f.is_empty()) {
                continue;
            }
            self.update.push(obj(vec![
                ("entry", s(&d.id)),
                ("todo", s(&rf)),
                ("quest", s(t.quest())),
                ("file", s(&format!("todos.{}.todo.yaml", t.quest()))),
                ("fields", fields),
            ]));
            if state == "withdrawn" && !told {
                if let Some(quest) = provider.and_then(|p| p.quest.as_ref()) {
                    told = true;
                    let what = d.title.clone().unwrap_or_else(|| {
                        d.interface_path.clone().unwrap_or_else(|| "null".into())
                    });
                    self.messages.push(obj(vec![
                        ("entry", s(&d.id)),
                        ("to", s("questMaster")),
                        ("quest", s(quest)),
                        (
                            "text",
                            s(&format!(
                                "{} withdrew its dependency change {} ({}); the todos filed \
                                 for it are no longer needed by {}.",
                                self.r.label(),
                                d.id,
                                what,
                                self.r.label()
                            )),
                        ),
                    ]));
                }
            }
        }
    }

    fn moved_here(&self, source: Option<&str>) -> bool {
        let Some(source) = source else { return false };
        let Some(rest) = source.strip_prefix("tomspecs:") else {
            return false;
        };
        let Some(hash) = rest.rfind('#') else {
            return false;
        };
        let file = &rest[..hash];
        let here: Vec<&str> = self.o.prm_source.split("/releases/").collect();
        let there: Vec<&str> = file.split("/releases/").collect();
        here.len() == 2 && there.len() == 2 && here[0] == there[0] && file != self.o.prm_source
    }

    // --- Filing ------------------------------------------------------------

    fn file_todos(&mut self) {
        let r = self.r;
        let mut groups: Vec<(String, String)> = Vec::new();
        for d in &r.dependency_changes {
            if d.status.as_deref() == Some("cancelled") || d.form.as_deref() != Some("change") {
                continue;
            }
            let key = d.provider.clone().unwrap_or_default();
            for i in omap_get(&self.generated, &d.id)
                .cloned()
                .unwrap_or_default()
            {
                if ostr(&i, "status") == Some("group")
                    && self.live_todo_of(&i).is_some()
                    && omap_get(&groups, &key).is_none()
                {
                    groups.push((key.clone(), ostr(&i, "todo").unwrap_or("").to_string()));
                }
            }
        }
        for d in &r.dependency_changes {
            if d.status.as_deref() == Some("cancelled") {
                continue;
            }
            if omap_get(&self.generated, &d.id).is_some_and(|g| !g.is_empty()) {
                continue;
            }
            let provider = self.provider_of(d);
            match d.form.as_deref() {
                Some("candidate") => self.candidate(d, provider),
                Some("change") => self.change(d, provider, &mut groups),
                Some("fork") => self.fork(d),
                Some("negotiation") => self.negotiation(d, provider),
                Some("product") => self.product(d, provider),
                _ => {}
            }
        }
    }

    fn name(p: Option<&SpecProvider>) -> String {
        match p {
            Some(p) => p.name.clone().unwrap_or_else(|| p.id.clone()),
            None => "the provider".into(),
        }
    }

    /// The date `phase` of this release's phase plan: `None` for an entry a
    /// later release needs, whose phases are that release's.
    fn due_of(&self, d: &SpecDependencyChange, phase: Option<&str>) -> Option<String> {
        if d.needed_by_other_release(self.r.release.version.as_deref()) {
            return None;
        }
        let n = phase_no(phase)?;
        self.o.phase_dates.get(&format!("phase{}", n)).cloned()
    }

    fn title_of(d: &SpecDependencyChange) -> String {
        d.title.clone().unwrap_or_else(|| d.id.clone())
    }

    fn todo(&self, d: &SpecDependencyChange, role: &str, title: &str, p: TodoParts) -> Json {
        let body = if p.body {
            self.o.interface_bodies.get(&d.id).cloned()
        } else {
            None
        };
        let mut out = obj(vec![
            ("key", s(&format!("{}/{}", d.id, role))),
            ("entry", s(&d.id)),
            ("role", s(role)),
            ("quest", s(&self.o.owner_quest)),
            ("file", s(&self.owner_file())),
            ("stem", s(&self.stem)),
            ("title", s(title)),
        ]);
        if let Some(description) = ostr(&d.entry, "description") {
            oset(&mut out, "description", s(description));
        }
        if let Some(b) = body {
            oset(&mut out, "body", s(&b));
            oset(&mut out, "body_type", s(SPEC_DEP_FRAGMENT_MEDIA_TYPE));
        }
        oset(&mut out, "source", s(&self.source_of(d)));
        if let Some(c) = p.category {
            oset(&mut out, "category", s(c));
        }
        if p.user_action {
            oset(&mut out, "user_action", Json::Bool(true));
        }
        if let Some(due) = p.due {
            oset(&mut out, "due", s(&due));
        }
        if let Some(remind) = p.remind {
            oset(&mut out, "remind", remind);
        }
        if let Some(reminders) = p.reminders {
            oset(&mut out, "reminders", reminders);
        }
        if let Some(group) = p.group {
            oset(&mut out, "group", s(&group));
        }
        if p.optional {
            oset(&mut out, "optional", Json::Bool(true));
        }
        if p.primary {
            oset(&mut out, "primary", Json::Bool(true));
        }
        let mut processes = vec![obj(vec![
            ("process", s(K_DEP_TRACKING_FLOW)),
            ("owner", s(&self.o.owner_quest)),
        ])];
        processes.extend(p.flows);
        oset(&mut out, "processes", Json::Array(processes));
        oset(&mut out, "on_event", dep_update_on_event());
        out
    }

    fn candidate(&mut self, d: &SpecDependencyChange, p: Option<&SpecProvider>) {
        let quest = p.and_then(|p| p.quest.clone());
        let flow_id = p
            .and_then(|p| p.flow.clone())
            .unwrap_or_else(|| "candidate".into());
        let todo = self.todo(
            d,
            "candidate",
            &Self::title_of(d),
            TodoParts {
                body: true,
                category: Some("A"),
                due: self.due_of(d, d.by_contract.as_deref()),
                primary: true,
                flows: vec![flow(&flow_id, quest.as_deref())],
                ..TodoParts::default()
            },
        );
        let key = todo.get("key").cloned().unwrap_or(Json::Null);
        self.create.push(todo);
        self.place.push(obj(vec![
            ("entry", s(&d.id)),
            ("kind", s("candidatesGroup")),
            ("target", key),
            ("quest", opt(quest.as_deref())),
            (
                "file",
                opt(quest
                    .as_ref()
                    .map(|q| format!("todos.{}.todo.yaml", q))
                    .as_deref()),
            ),
            ("provider", opt(d.provider.as_deref())),
            (
                "detail",
                s(&format!(
                    "a reference todo to the candidate in the candidates group of {}, through \
                     its candidates write path",
                    Self::name(p)
                )),
            ),
        ]));
    }

    fn change(
        &mut self,
        d: &SpecDependencyChange,
        p: Option<&SpecProvider>,
        groups: &mut Vec<(String, String)>,
    ) {
        let key = d.provider.clone().unwrap_or_default();
        let group = match omap_get(groups, &key) {
            Some(g) => g.clone(),
            None => {
                let group = format!("group/{}", key);
                groups.push((key.clone(), group.clone()));
                let mut points: Vec<(usize, &crate::spec_release::SpecSyncPoint)> = self
                    .r
                    .sync_points
                    .iter()
                    .filter(|sp| sp.partner_product == d.provider)
                    .enumerate()
                    .collect();
                points.sort_by(|(ia, a), (ib, b)| {
                    let pa = phase_no(a.position.as_deref()).unwrap_or(9);
                    let pb = phase_no(b.position.as_deref()).unwrap_or(9);
                    pa.cmp(&pb).then(ia.cmp(ib))
                });
                let phases: Vec<Json> = points
                    .iter()
                    .map(|(_, sp)| {
                        obj(vec![
                            ("moment", s(&sp.id)),
                            ("position", opt(sp.position.as_deref())),
                            ("members", Json::Array(Vec::new())),
                        ])
                    })
                    .collect();
                self.create.push(obj(vec![
                    ("key", s(&group)),
                    ("entry", s(&d.id)),
                    ("role", s("group")),
                    ("quest", s(&self.o.owner_quest)),
                    ("file", s(&self.owner_file())),
                    ("stem", s(&self.stem)),
                    (
                        "title",
                        s(&format!(
                            "Dependency changes of {} at {}",
                            self.r.label(),
                            Self::name(p)
                        )),
                    ),
                    ("status", s("group")),
                    ("source", s(&self.source_of(d))),
                    ("members", Json::Array(Vec::new())),
                    ("phases", Json::Array(phases)),
                    (
                        "processes",
                        Json::Array(vec![obj(vec![
                            ("process", s(K_DEP_TRACKING_FLOW)),
                            ("owner", s(&self.o.owner_quest)),
                        ])]),
                    ),
                    ("on_event", dep_update_on_event()),
                ]));
                let quest = p.and_then(|p| p.quest.clone());
                self.place.push(obj(vec![
                    ("entry", s(&d.id)),
                    ("kind", s("questMaster")),
                    ("target", s(&group)),
                    ("quest", opt(quest.as_deref())),
                    (
                        "file",
                        opt(quest
                            .as_ref()
                            .map(|q| format!("todos.{}.todo.yaml", q))
                            .as_deref()),
                    ),
                    ("provider", opt(d.provider.as_deref())),
                    (
                        "detail",
                        s(&format!(
                            "a reference todo to the group in the quest of {}, delivered as a \
                             request to its quest master, who places it in its own lane",
                            Self::name(p)
                        )),
                    ),
                ]));
                group
            }
        };
        let flows = match p {
            Some(p) if p.flow.is_some() => {
                vec![flow(p.flow.as_deref().unwrap_or(""), p.quest.as_deref())]
            }
            _ => Vec::new(),
        };
        let member = self.todo(
            d,
            "change",
            &Self::title_of(d),
            TodoParts {
                body: true,
                group: Some(group.clone()),
                due: self.due_of(d, d.by_implementation.as_deref()),
                primary: true,
                flows,
                ..TodoParts::default()
            },
        );
        let member_key = ostr(&member, "key").unwrap_or("").to_string();
        self.create.push(member);
        let contract = phase_no(d.by_contract.as_deref()).unwrap_or(4);
        for c in self.create.iter_mut() {
            if ostr(c, "key") != Some(group.as_str()) {
                continue;
            }
            if let Some(Json::Array(members)) = obj_get_mut(c, "members") {
                members.push(s(&member_key));
            }
            let Some(Json::Array(phases)) = obj_get_mut(c, "phases") else {
                continue;
            };
            if phases.is_empty() {
                continue;
            }
            let at = phases
                .iter()
                .position(|ph| phase_no(ostr(ph, "position")).unwrap_or(9) >= contract)
                .unwrap_or(phases.len() - 1);
            if let Some(Json::Array(members)) = obj_get_mut(&mut phases[at], "members") {
                members.push(s(&member_key));
            }
        }
    }

    fn fork(&mut self, d: &SpecDependencyChange) {
        let title = Self::title_of(d);
        let due = self.due_of(d, d.by_implementation.as_deref());
        let change = self.todo(
            d,
            "change",
            &title,
            TodoParts {
                body: true,
                primary: true,
                due: due.clone(),
                ..TodoParts::default()
            },
        );
        self.create.push(change);
        let pull = self.todo(
            d,
            "pullRequest",
            &format!("File the pull request upstream: {}", title),
            TodoParts {
                user_action: true,
                flows: vec![obj(vec![
                    ("process", s("pull-request")),
                    ("owner", s(&self.o.owner_quest)),
                ])],
                ..TodoParts::default()
            },
        );
        self.create.push(pull);
        let dated = due.is_some();
        let recheck = self.todo(
            d,
            "recheck",
            &format!("Re-check what upstream did: {}", title),
            TodoParts {
                due,
                reminders: if dated {
                    Some(Json::Array(vec![obj(vec![
                        ("before", s("P7D")),
                        ("time", s("09:00")),
                    ])]))
                } else {
                    None
                },
                remind: if dated {
                    None
                } else {
                    Some(obj(vec![("rule", s("weekly"))]))
                },
                ..TodoParts::default()
            },
        );
        self.create.push(recheck);
    }

    fn negotiation(&mut self, d: &SpecDependencyChange, p: Option<&SpecProvider>) {
        let todo = self.todo(
            d,
            "negotiation",
            &format!("Negotiate with {}: {}", Self::name(p), Self::title_of(d)),
            TodoParts {
                body: true,
                user_action: true,
                primary: true,
                due: self.due_of(d, d.by_contract.as_deref()),
                flows: vec![obj(vec![
                    ("process", s("negotiation")),
                    ("owner", s(&self.o.owner_quest)),
                ])],
                ..TodoParts::default()
            },
        );
        self.create.push(todo);
    }

    fn product(&mut self, d: &SpecDependencyChange, p: Option<&SpecProvider>) {
        let watch = self.todo(
            d,
            "watch",
            &format!(
                "Watch the releases of {}: {}",
                Self::name(p),
                Self::title_of(d)
            ),
            TodoParts {
                primary: true,
                remind: Some(obj(vec![("rule", s("monthly"))])),
                ..TodoParts::default()
            },
        );
        self.create.push(watch);
        let request = self.todo(
            d,
            "request",
            &format!("Ask {}: {}", Self::name(p), Self::title_of(d)),
            TodoParts {
                body: true,
                user_action: true,
                optional: true,
                ..TodoParts::default()
            },
        );
        self.create.push(request);
    }

    // --- The check, the proposals, the derived ------------------------------

    fn finish(self, entries: Vec<Json>) -> Result<SpecDepUpdateResult, SpecDepUpdateRefusal> {
        let rebuilt = if self.writes.is_empty() {
            None
        } else {
            Some(self.reread(&entries)?)
        };
        let (after, after_set) = match &rebuilt {
            Some((set, release)) => (release, set),
            None => (self.r, self.set),
        };
        let todos: Vec<SpecDepTodo> = self.todos.iter().map(|t| (*t).clone()).collect();
        let options = SpecDepCheckOptions {
            unreadable: self.o.unreadable.clone(),
            other_releases: self.o.other_releases.clone(),
            excused_entries: self.o.excused_entries.clone(),
            gate: self.o.gate.clone(),
            prm_file: Some(self.prm_file()),
            integration_at: self.o.integration_at.clone(),
        };
        let check = check_dependencies(after, after_set, &todos, &options);
        let proposals = self.proposals(&check);
        let derived = self.derived();
        let plan = SpecDepUpdatePlan {
            release: self.r.label(),
            prm: self.o.prm_source.clone(),
            owner_quest: self.o.owner_quest.clone(),
            id_stem: self.stem.clone(),
            create: self.create,
            update: self.update,
            place: self.place,
            proposals,
            messages: self.messages,
            derived,
            prm_writes: self.writes,
            check,
        };
        Ok(SpecDepUpdateResult {
            plan,
            entries,
            path: self.r.dependency_changes_path.clone(),
        })
    }

    /// The release with `entries` written into a copy of its `PRM`, with its
    /// set.
    fn reread(
        &self,
        entries: &[Json],
    ) -> Result<(SpecDocumentSet<'m>, SpecRelease), SpecDepUpdateRefusal> {
        let refused = |code: &str, message: String| SpecDepUpdateRefusal::new(code, message);
        let mut prm = self
            .r
            .prm(self.set)
            .cloned()
            .ok_or_else(|| refused("prmInvalid", "the set holds no PRM".into()))?;
        prm.set_embedded(
            &self.r.dependency_changes_path,
            &Json::Array(entries.to_vec()),
            self.set.model,
            None,
        )
        .map_err(|e| refused(&e.code, e.message))?;
        let mut docs = Vec::new();
        for n in self.set.names() {
            let doc = if n == self.r.prm_name {
                prm.clone()
            } else {
                self.set.get(&n).cloned().unwrap_or_default()
            };
            docs.push((n, doc));
        }
        let set = SpecDocumentSet::new(self.set.model, docs)
            .map_err(|e| refused("setRefused", e.message))?;
        let release = read_spec_release(&set)
            .map_err(|e| refused("prmInvalid", e))?
            .ok_or_else(|| refused("prmInvalid", "the set holds no PRM".into()))?;
        Ok((set, release))
    }

    fn proposals(&self, check: &SpecDepCheckResult) -> Vec<Json> {
        let mut out = Vec::new();
        for f in &check.findings {
            let t = f.todo.as_deref().and_then(|r| self.by_ref(r));
            match f.code {
                SpecDepCheckCode::DepBodyDrift => {
                    let ours = f
                        .entry
                        .as_ref()
                        .and_then(|e| self.o.interface_bodies.get(e))
                        .cloned();
                    let negotiation = t.is_some_and(|t| {
                        t.processes.iter().any(|p| {
                            p.process == "negotiation"
                                && p.status
                                    .as_deref()
                                    .is_some_and(|st| K_DEP_NEGOTIATION_OUTCOMES.contains(&st))
                        })
                    });
                    let kind = if f.side.as_deref() == Some("ours") {
                        SpecDepProposalKind::BodyRefresh
                    } else if negotiation {
                        SpecDepProposalKind::NegotiationOutcome
                    } else {
                        SpecDepProposalKind::InterfaceChanged
                    };
                    let options = if kind == SpecDepProposalKind::BodyRefresh {
                        ["send", "keep"]
                    } else {
                        ["adopt", "keep"]
                    };
                    out.push(obj(vec![
                        ("kind", s(kind.name())),
                        ("entry", opt(f.entry.as_deref())),
                        ("todo", opt(f.todo.as_deref())),
                        ("concerns", s("text")),
                        ("side", opt(f.side.as_deref())),
                        ("ours", opt(ours.as_deref())),
                        ("theirs", opt(t.and_then(|t| t.body.as_deref()))),
                        (
                            "options",
                            Json::Array(options.iter().map(|o| s(o)).collect()),
                        ),
                        ("detail", s(&f.detail)),
                    ]));
                }
                SpecDepCheckCode::DepAddedTodo => {
                    out.push(obj(vec![
                        ("kind", s(SpecDepProposalKind::MemberAdded.name())),
                        ("entry", opt(f.entry.as_deref())),
                        ("todo", opt(f.todo.as_deref())),
                        ("group", opt(self.group_of(f.todo.as_deref()).as_deref())),
                        ("concerns", s("todo")),
                        ("ours", Json::Null),
                        ("theirs", opt(f.todo.as_deref())),
                        (
                            "options",
                            Json::Array(vec![s("newEntry"), s("addToEntry"), s("ignore")]),
                        ),
                        ("detail", s(&f.detail)),
                    ]));
                }
                SpecDepCheckCode::DepRefDeleted => {
                    out.push(obj(vec![
                        ("kind", s(SpecDepProposalKind::TodoDeleted.name())),
                        ("entry", opt(f.entry.as_deref())),
                        ("todo", opt(f.todo.as_deref())),
                        ("concerns", s("todo")),
                        ("ours", opt(f.todo.as_deref())),
                        ("theirs", Json::Null),
                        ("options", Json::Array(vec![s("refile"), s("markRefused")])),
                        ("detail", s(&f.detail)),
                    ]));
                }
                _ => {}
            }
        }
        out
    }

    fn derived(&self) -> Json {
        let agreed = |e: &str| {
            self.states
                .get(e)
                .is_some_and(|st| K_DEP_AGREED_STATES.contains(&st.as_str()))
        };
        let active: Vec<&SpecDependencyChange> = self
            .r
            .dependency_changes
            .iter()
            .filter(|d| self.states.get(&d.id).map(String::as_str) != Some("withdrawn"))
            .collect();
        let left = |status: &Option<String>| {
            status
                .as_deref()
                .is_some_and(|st| SPEC_LEFT_ITEM_STATUSES.contains(&st))
        };
        let mut item_features: Vec<(String, Vec<String>)> = Vec::new();
        for i in &self.r.change_items {
            if !left(&i.status) {
                omap_set(&mut item_features, &i.id, i.features.clone());
            }
        }
        let mut needs: Vec<(String, Vec<String>)> = Vec::new();
        let need = |needs: &mut Vec<(String, Vec<String>)>, feature: &str, entry: &str| match needs
            .iter_mut()
            .find(|(k, _)| k == feature)
        {
            Some(slot) => {
                if !slot.1.iter().any(|e| e == entry) {
                    slot.1.push(entry.to_string());
                }
            }
            None => needs.push((feature.to_string(), vec![entry.to_string()])),
        };
        for d in &active {
            for f in &d.needed_by_features {
                need(&mut needs, f, &d.id);
            }
            for c in &d.needed_by_change_items {
                let local = c.rsplit('#').next().unwrap_or(c);
                if let Some(fs) = omap_get(&item_features, local) {
                    for f in fs {
                        need(&mut needs, f, &d.id);
                    }
                }
            }
        }
        for (_, fs) in &item_features {
            for f in fs {
                if omap_get(&needs, f).is_none() {
                    needs.push((f.clone(), Vec::new()));
                }
            }
        }
        let mut feature_names: Vec<&String> = needs.iter().map(|(k, _)| k).collect();
        feature_names.sort();
        let mut takeable: HashSet<String> = HashSet::new();
        let features: Vec<Json> = feature_names
            .iter()
            .map(|f| {
                let es = omap_get(&needs, f).cloned().unwrap_or_default();
                let all = es.iter().all(|e| agreed(e));
                if all {
                    takeable.insert((*f).clone());
                }
                let waiting: Vec<String> = es.iter().filter(|e| !agreed(e)).cloned().collect();
                obj(vec![
                    ("feature", s(f)),
                    ("takeable", Json::Bool(all)),
                    ("entries", strs(&es)),
                    ("waitingFor", strs(&waiting)),
                ])
            })
            .collect();

        let add = |m: &mut Vec<(String, Vec<String>)>, stage: &str, v: &str| match m
            .iter_mut()
            .find(|(k, _)| k == stage)
        {
            Some(slot) => {
                if !slot.1.iter().any(|x| x == v) {
                    slot.1.push(v.to_string());
                }
            }
            None => m.push((stage.to_string(), vec![v.to_string()])),
        };
        let ensure = |m: &mut Vec<(String, Vec<String>)>, stage: &str| {
            if omap_get(m, stage).is_none() {
                m.push((stage.to_string(), Vec::new()));
            }
        };
        let mut stage_features: Vec<(String, Vec<String>)> = Vec::new();
        let mut stage_entries: Vec<(String, Vec<String>)> = Vec::new();
        for i in &self.r.change_items {
            if left(&i.status) {
                continue;
            }
            for st in &i.stages {
                ensure(&mut stage_features, st);
                for f in &i.features {
                    add(&mut stage_features, st, f);
                }
            }
        }
        if let Some(bp) = self.r.blueprint(self.set) {
            for form in bp.form_paths() {
                let Some((item, number)) = stage_item_of(&form) else {
                    continue;
                };
                let id = bp
                    .item_section_id(&item)
                    .cloned()
                    .unwrap_or_else(|| format!("STAGE-STAG-{}", number));
                let Some(included) = bp.form_field(&form, "includedFeatures") else {
                    continue;
                };
                for f in split_release_list(&Some(included.clone())) {
                    add(&mut stage_features, &id, &f);
                }
            }
        }
        for d in &active {
            for st in &d.needed_by_stages {
                add(&mut stage_entries, st, &d.id);
                ensure(&mut stage_features, st);
            }
        }
        let mut stage_names: Vec<&String> = stage_features.iter().map(|(k, _)| k).collect();
        stage_names.sort();
        let stages: Vec<Json> = stage_names
            .iter()
            .map(|st| {
                let mut fs = omap_get(&stage_features, st).cloned().unwrap_or_default();
                fs.sort();
                let es = omap_get(&stage_entries, st).cloned().unwrap_or_default();
                let mut waiting: Vec<String> = fs
                    .iter()
                    .filter(|f| !takeable.contains(*f) && omap_get(&needs, f).is_some())
                    .cloned()
                    .collect();
                let entries: Vec<String> = es.iter().filter(|e| !agreed(e)).cloned().collect();
                let ready = waiting.is_empty() && entries.is_empty();
                waiting.extend(entries);
                obj(vec![
                    ("stage", s(st)),
                    ("ready", Json::Bool(ready)),
                    ("features", strs(&fs)),
                    ("waitingFor", strs(&waiting)),
                ])
            })
            .collect();
        obj(vec![
            ("features", Json::Array(features)),
            ("stages", Json::Array(stages)),
        ])
    }
}

/// The stage item a form path lies in (its first `/STAGE-STAG-LST-<n>`
/// segment, followed by `/` or the end) and the item's number.
fn stage_item_of(form: &str) -> Option<(String, String)> {
    const MARK: &str = "/STAGE-STAG-LST-";
    let mut from = 0;
    while let Some(i) = form[from..].find(MARK) {
        let start = from + i + MARK.len();
        let digits: String = form[start..]
            .chars()
            .take_while(|c| c.is_ascii_digit())
            .collect();
        let end = start + digits.len();
        if !digits.is_empty() && (end == form.len() || form[end..].starts_with('/')) {
            return Some((form[..end].to_string(), digits));
        }
        from = from + i + 1;
    }
    None
}

fn obj_get_mut<'j>(o: &'j mut Json, key: &str) -> Option<&'j mut Json> {
    match o {
        Json::Object(pairs) => pairs.iter_mut().find(|(k, _)| k == key).map(|(_, v)| v),
        _ => None,
    }
}

/// `id` as a ref of `quest`: `<quest>/<id>`, or `id` when it has a quest.
fn ref_in(quest: &str, id: &str) -> String {
    if id.contains('/') {
        id.to_string()
    } else {
        format!("{}/{}", quest, id)
    }
}

fn item_of(g: &SpecGeneratedTodo) -> Json {
    let mut o = Json::Object(Vec::new());
    for (k, v) in [
        ("todo", &g.todo),
        ("flow", &g.flow),
        ("flowStatus", &g.flow_status),
        ("status", &g.status),
    ] {
        if let Some(v) = v {
            oset(&mut o, k, s(v));
        }
    }
    o
}

/// The last process entry of `t` for `flow` (`<process>` or
/// `<process>@<owner>`, an entry without an owner being the todo's quest's).
fn process<'t>(t: &'t SpecDepTodo, flow: &str) -> Option<&'t SpecDepTodoProcess> {
    let (process, owner) = match flow.find('@') {
        Some(at) => (&flow[..at], Some(&flow[at + 1..])),
        None => (flow, None),
    };
    t.processes.iter().rev().find(|p| {
        p.process == process && owner.is_none_or(|o| p.owner.as_deref().unwrap_or(t.quest()) == o)
    })
}

fn work_items(d: &SpecDependencyChange, items: &[Json]) -> Vec<Json> {
    let work: Vec<Json> = items
        .iter()
        .filter(|i| ostr(i, "status") != Some("group"))
        .cloned()
        .collect();
    if d.form.as_deref() == Some("change") || work.is_empty() {
        return work;
    }
    vec![work[0].clone()]
}

fn flow(process: &str, owner: Option<&str>) -> Json {
    match owner {
        None => obj(vec![("process", s(process))]),
        Some(o) => obj(vec![("process", s(process)), ("owner", s(o))]),
    }
}

fn tracking_fields(owner: &str, status: &str) -> Json {
    obj(vec![(
        "processes",
        Json::Array(vec![obj(vec![
            ("process", s(K_DEP_TRACKING_FLOW)),
            ("owner", s(owner)),
            ("status", s(status)),
        ])]),
    )])
}
