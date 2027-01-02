//! The specification's open scope in the candidates group
//! (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs
//! :spec-candidates-sync`): the plan that keeps a product's candidates group
//! level with the Solution Blueprint's deferred features and the features of
//! its stage plan that are not delivered yet. A port of the Dart runtime's
//! `spec_candidates_sync.dart`; the conformance tier
//! `candidates_sync_cases.json` holds the ports to one outcome.
//!
//! The sync computes; it writes nothing. The plan (format
//! `candidates-sync-plan/1.0`) is applied by the extension through its todo
//! writers (`tomAi_syncSpecTodos`).
//!
//! - **What becomes a candidate:** every deferred feature (`DFSCP`), and every
//!   feature of the stage plan (`FPE` with a target stage) whose target stage
//!   no released `PRM` delivered, that no released `PRM` delivered and that no
//!   release in work has in its scope: its delivery record lists the feature
//!   with another status than `Not in this release`.
//! - **A deferred feature that is a feature of the register** (its `feature`
//!   names it) is no candidate of its own while the feature is one: the
//!   feature's candidate carries the deferred item's text; delivered or in a
//!   release in work, it follows the feature. Linked to a feature outside the
//!   stage plan, it stays a candidate.
//! - **Groups:** one group per stage holding its features, one group for all
//!   deferred features, both inside the product's candidates group.
//! - **One way for the content:** a changed feature updates its candidate's
//!   title and description. A candidate with `change_item`, or inside a group
//!   with one, is taken and never touched.
//! - **Removed or delivered:** the candidate is cancelled with a note, never
//!   deleted.
//! - **Blocked:** the dependency changes of the product's releases (the
//!   `PRM`s' `DEPCH` entries, a withdrawn release's left out) that name a
//!   feature in `neededBy.features`, its target stage in `neededBy.stages`
//!   or a deferred item in `neededBy.deferred` block its candidate: the
//!   entry's generated todos (`generated`) that are still open go into
//!   `blocked_by`; an entry that names it but has no generated todo yet is
//!   the finding `unfiledDependency`.

use std::collections::{BTreeSet, HashMap, HashSet};

use crate::json::Json;
use crate::spec_dep_check::SpecDepTodo;
use crate::spec_document::SpecDocument;
use crate::spec_model::SpecModel;
use crate::spec_reflection::SpecReflection;
use crate::spec_release::{
    split_release_list, SpecRelease, SPEC_RELEASE_BLUEPRINT_ROOT_SECTION_ID,
};
use crate::spec_section_id::effective_list_item_section_id;

/// The plan's format id.
pub const K_CANDIDATES_SYNC_PLAN_FORMAT: &str = "candidates-sync-plan";

/// The plan's format version.
pub const K_CANDIDATES_SYNC_PLAN_VERSION: &str = "1.0";

/// The `$id` of the plan's JSON Schema (bundled with `tomspecs`).
pub const K_CANDIDATES_SYNC_PLAN_SCHEMA_ID: &str = "https://raw.githubusercontent.com/al-the-bear/\
tom_binaries/main/schemas/candidates-sync-plan/1.0/candidates-sync-plan.schema.json";

/// The candidate flow every synced candidate runs, `candidate@<product>`.
pub const K_CANDIDATE_FLOW: &str = "candidate";

/// The candidate flow's status a synced candidate is written at.
pub const K_CANDIDATE_FLOW_ACCEPTED: &str = "accepted";

/// The category of a synced candidate: a planned or deferred feature.
pub const K_CANDIDATE_CATEGORY_FEATURE: &str = "C";

/// The todo statuses at which a candidate is no longer the sync's to manage.
pub const K_CANDIDATE_CLOSED_STATUSES: [&str; 2] = ["cancelled", "completed"];

const FEATURE: &str = "FPE";
const STAGE: &str = "STAGE";
const DEFERRED: &str = "DFSCP";

/// The plan: the groups to make sure of, the candidates to create, update,
/// move and cancel, and what the sync could not resolve. Every list holds
/// JSON objects in the shape of the schema `candidates-sync-plan/1.0`.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecCandidatesSyncPlan {
    /// The product's quest.
    pub quest: String,
    /// The product.
    pub product: String,
    /// The Blueprint as a candidate's `source` names it.
    pub blueprint: String,
    /// The id stem of the todos it files ([`candidates_sync_id_stem`]).
    pub id_stem: String,
    /// The product's candidates group, `<quest>/<id>`; `None` when it has
    /// none yet.
    pub candidates_group: Option<String>,
    /// The released releases whose delivery records were read.
    pub releases: Vec<String>,
    /// The groups to make sure of (`candidates`, a stage's, the deferred).
    pub ensure_groups: Vec<Json>,
    /// Candidates to create.
    pub create: Vec<Json>,
    /// Fields to set on existing candidates and groups.
    pub update: Vec<Json>,
    /// Candidates and groups to move into another group.
    pub move_: Vec<Json>,
    /// Candidates and groups to cancel.
    pub cancel: Vec<Json>,
    /// What the sync could not resolve (`code`, `item`, `todo`, `detail`).
    pub findings: Vec<Json>,
}

impl SpecCandidatesSyncPlan {
    /// Whether the plan changes nothing: the candidates group is level.
    pub fn is_empty(&self) -> bool {
        self.ensure_groups.is_empty()
            && self.create.is_empty()
            && self.update.is_empty()
            && self.move_.is_empty()
            && self.cancel.is_empty()
    }

    /// The plan file's JSON (`candidates-sync-plan/1.0`).
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("format", s(K_CANDIDATES_SYNC_PLAN_FORMAT)),
            ("formatVersion", s(K_CANDIDATES_SYNC_PLAN_VERSION)),
            ("quest", s(&self.quest)),
            ("product", s(&self.product)),
            ("blueprint", s(&self.blueprint)),
            ("idStem", s(&self.id_stem)),
            ("candidatesGroup", opt(self.candidates_group.as_deref())),
            ("releases", strs(&self.releases)),
            ("ensureGroups", Json::Array(self.ensure_groups.clone())),
            ("create", Json::Array(self.create.clone())),
            ("update", Json::Array(self.update.clone())),
            ("move", Json::Array(self.move_.clone())),
            ("cancel", Json::Array(self.cancel.clone())),
            ("findings", Json::Array(self.findings.clone())),
        ])
    }
}

/// The id stem of the candidates the sync files for `product`: the product
/// without a leading `tom_` and without other characters than letters and
/// digits, then `cand` (`tom_uam` → `uamcand`).
pub fn candidates_sync_id_stem(product: &str) -> String {
    let p = product.strip_prefix("tom_").unwrap_or(product);
    let kept: String = p
        .chars()
        .filter(|c| c.is_ascii_lowercase() || c.is_ascii_digit())
        .collect();
    format!("{}cand", kept)
}

/// The file synced candidates and their groups are created in.
pub fn candidates_file_of(quest: &str) -> String {
    format!("candidates.{}.todo.yaml", quest)
}

/// The options of [`plan_candidates_sync`].
#[derive(Debug, Clone, Default)]
pub struct CandidatesSyncOptions<'a> {
    /// The product's quest; every candidate is created there.
    pub quest: String,
    /// The product.
    pub product: String,
    /// The Blueprint as a candidate's `source` names it.
    pub blueprint_source: String,
    /// The product's releases: those with status `released` count for the
    /// stages and features they delivered, those in work for their scope,
    /// and every one not withdrawn for its dependency changes.
    pub releases: Vec<&'a SpecRelease>,
    /// The snapshot of the quests' todos.
    pub todos: Vec<SpecDepTodo>,
}

/// Plans the sync of the product's candidates group with `blueprint`.
pub fn plan_candidates_sync(
    blueprint: &SpecDocument,
    model: &SpecModel,
    options: &CandidatesSyncOptions<'_>,
) -> SpecCandidatesSyncPlan {
    Sync::new(blueprint, model, options).run()
}

struct Item {
    kind: &'static str,
    id: String,
    path: String,
    list_id: String,
}

#[derive(Clone)]
struct Wanted {
    kind: &'static str,
    id: String,
    title: String,
    description: Option<String>,
    group: String,
    /// The dependency changes that need it, in the order found.
    dependencies: Vec<Need>,
}

/// A dependency change that needs a candidate: the entry as the findings
/// name it (`<product>@<version>#DEP-<n>`) and the todos filed for it.
#[derive(Clone)]
struct Need {
    label: String,
    todos: Vec<String>,
}

/// `a` then `b`, each label once, in the order found.
fn merged_needs(a: &[Need], b: &[Need]) -> Vec<Need> {
    let mut out: Vec<Need> = Vec::new();
    for n in a.iter().chain(b) {
        if !out.iter().any(|o| o.label == n.label) {
            out.push(n.clone());
        }
    }
    out
}

struct Sync<'a> {
    doc: &'a SpecDocument,
    model: &'a SpecModel,
    quest: String,
    product: String,
    bp: String,
    releases: &'a [&'a SpecRelease],
    todos: &'a [SpecDepTodo],
    file: String,
    stem: String,
    by_ref: HashMap<String, &'a SpecDepTodo>,
    parent_of: HashMap<String, String>,
    ensure_groups: Vec<Json>,
    create: Vec<Json>,
    update: Vec<Json>,
    move_: Vec<Json>,
    cancel: Vec<Json>,
    findings: Vec<Json>,
}

/// The todos the sync owns, by the Blueprint id their `source` names, in
/// the order the ids are first met.
type Owned<'a> = Vec<(String, Vec<&'a SpecDepTodo>)>;

fn owned_of<'o, 'a>(owned: &'o Owned<'a>, id: &str) -> &'o [&'a SpecDepTodo] {
    owned
        .iter()
        .find(|(k, _)| k == id)
        .map(|(_, l)| l.as_slice())
        .unwrap_or(&[])
}

fn put_if_absent(m: &mut HashMap<String, String>, k: &str, v: &str) {
    m.entry(k.to_string()).or_insert_with(|| v.to_string());
}

fn is_closed(status: &Option<String>) -> bool {
    K_CANDIDATE_CLOSED_STATUSES.contains(&status.as_deref().unwrap_or(""))
}

impl<'a> Sync<'a> {
    fn new(doc: &'a SpecDocument, model: &'a SpecModel, o: &'a CandidatesSyncOptions<'a>) -> Self {
        Sync {
            doc,
            model,
            quest: o.quest.clone(),
            product: o.product.clone(),
            bp: o.blueprint_source.clone(),
            releases: &o.releases,
            todos: &o.todos,
            file: candidates_file_of(&o.quest),
            stem: candidates_sync_id_stem(&o.product),
            by_ref: HashMap::new(),
            parent_of: HashMap::new(),
            ensure_groups: Vec::new(),
            create: Vec::new(),
            update: Vec::new(),
            move_: Vec::new(),
            cancel: Vec::new(),
            findings: Vec::new(),
        }
    }

    fn source(&self, id: &str) -> String {
        format!("tomspecs:{}#{}", self.bp, id)
    }

    fn run(mut self) -> SpecCandidatesSyncPlan {
        let todos = self.todos;
        for t in todos {
            self.by_ref.insert(t.ref_.clone(), t);
        }
        for t in todos {
            if t.deleted {
                continue;
            }
            for member in &t.members {
                let m = member_ref(t, member);
                self.parent_of.entry(m).or_insert_with(|| t.ref_.clone());
            }
        }

        // --- The Blueprint.
        let items = self.items();
        let stages: Vec<&Item> = items.iter().filter(|i| i.kind == STAGE).collect();
        let stage_ids: HashSet<&str> = stages.iter().map(|s| s.id.as_str()).collect();
        let features: Vec<&Item> = items.iter().filter(|i| i.kind == FEATURE).collect();
        let deferred: Vec<&Item> = items.iter().filter(|i| i.kind == DEFERRED).collect();

        // --- What the released releases delivered.
        let mut used: Vec<String> = Vec::new();
        let mut delivered_stages: HashMap<String, String> = HashMap::new();
        let mut delivered_features: HashMap<String, String> = HashMap::new();
        for r in self.releases {
            if r.release.status.as_deref() != Some("released")
                || r.release.product.as_deref() != Some(self.product.as_str())
            {
                continue;
            }
            let label = r.label();
            used.push(label.clone());
            for st in &r.delivery_record.stages_delivered {
                put_if_absent(&mut delivered_stages, st, &label);
            }
            for f in &r.delivery_record.feature_status {
                if let Some(feature) = &f.feature {
                    if f.status.as_deref().map(str::to_lowercase).as_deref() == Some("delivered") {
                        put_if_absent(&mut delivered_features, feature, &label);
                    }
                }
            }
            let mut delivered_items: HashSet<&str> = HashSet::new();
            for i in &r.delivery_record.items {
                if i.delivered == Some(true) {
                    if let Some(ci) = &i.change_item {
                        delivered_items.insert(ci);
                    }
                }
            }
            for i in &r.change_items {
                if i.status.as_deref() != Some("delivered")
                    && !delivered_items.contains(i.id.as_str())
                {
                    continue;
                }
                for f in &i.features {
                    put_if_absent(&mut delivered_features, f, &label);
                }
            }
        }
        // What a release in work has in its scope: every feature its delivery
        // record lists with another status than `Not in this release`.
        let mut in_work_features: HashMap<String, String> = HashMap::new();
        for r in self.releases {
            if r.release.status.as_deref() != Some("inWork")
                || r.release.product.as_deref() != Some(self.product.as_str())
            {
                continue;
            }
            for f in &r.delivery_record.feature_status {
                let status: String = f
                    .status
                    .as_deref()
                    .unwrap_or("")
                    .to_lowercase()
                    .chars()
                    .filter(|c| c.is_ascii_lowercase())
                    .collect();
                if let Some(feature) = &f.feature {
                    if !status.is_empty() && status != "notinthisrelease" {
                        put_if_absent(&mut in_work_features, feature, &r.label());
                    }
                }
            }
        }

        // --- The dependency changes of the product's releases, by what they
        // name in `neededBy`.
        let mut needs_feature: HashMap<String, Vec<Need>> = HashMap::new();
        let mut needs_stage: HashMap<String, Vec<Need>> = HashMap::new();
        let mut needs_deferred: HashMap<String, Vec<Need>> = HashMap::new();
        for r in self.releases {
            if r.release.status.as_deref() == Some("withdrawn")
                || r.release.product.as_deref() != Some(self.product.as_str())
            {
                continue;
            }
            let label = r.label();
            for d in &r.dependency_changes {
                let n = Need {
                    label: format!("{}#{}", label, d.id),
                    todos: d.generated.iter().filter_map(|g| g.todo.clone()).collect(),
                };
                for f in &d.needed_by_features {
                    needs_feature.entry(f.clone()).or_default().push(n.clone());
                }
                for st in &d.needed_by_stages {
                    needs_stage.entry(st.clone()).or_default().push(n.clone());
                }
                for x in &d.needed_by_deferred {
                    needs_deferred.entry(x.clone()).or_default().push(n.clone());
                }
            }
        }
        let none: Vec<Need> = Vec::new();

        // --- The candidates the specification asks for, and why the others
        // are not.
        let mut wanted: Vec<Wanted> = Vec::new();
        let mut not_wanted: HashMap<String, String> = HashMap::new();
        let mut stage_titles: HashMap<String, String> = HashMap::new();
        let mut included_in: HashMap<String, String> = HashMap::new();
        for st in &stages {
            let title = self
                .doc
                .headline(&st.path)
                .cloned()
                .or_else(|| self.field(&st.path, "name"))
                .unwrap_or_else(|| st.id.clone());
            stage_titles.insert(st.id.clone(), title);
            for f in split_release_list(&self.field(&st.path, "includedFeatures")) {
                put_if_absent(&mut included_in, &f, &st.id);
            }
        }
        for f in &features {
            let target = self
                .field(&f.path, "targetStage")
                .or_else(|| included_in.get(&f.id).cloned());
            let Some(target) = target else {
                not_wanted.insert(f.id.clone(), "it is no longer in the stage plan".into());
                continue;
            };
            let stage_delivered = delivered_stages.get(&target);
            let feature_delivered = delivered_features.get(&f.id);
            if let Some(by) = feature_delivered.or(stage_delivered) {
                not_wanted.insert(f.id.clone(), format!("it was delivered by {}", by));
                continue;
            }
            if let Some(in_work) = in_work_features.get(&f.id) {
                not_wanted.insert(
                    f.id.clone(),
                    format!("it is in the scope of {}, in work", in_work),
                );
                continue;
            }
            if !stage_ids.contains(target.as_str()) {
                self.finding(
                    "unknownStage",
                    &format!(
                        "the target stage {} names no stage of the stage plan",
                        target
                    ),
                    Some(&f.id),
                    None,
                );
            }
            wanted.push(Wanted {
                kind: "feature",
                id: f.id.clone(),
                title: self
                    .doc
                    .headline(&f.path)
                    .cloned()
                    .or_else(|| self.field(&f.path, "name"))
                    .unwrap_or_else(|| f.id.clone()),
                description: self.field(&f.path, "featureDescription"),
                group: format!("stage/{}", target),
                dependencies: merged_needs(
                    needs_feature.get(&f.id).unwrap_or(&none),
                    needs_stage.get(&target).unwrap_or(&none),
                ),
            });
        }
        let feature_ids: HashSet<&str> = features.iter().map(|f| f.id.as_str()).collect();
        for d in &deferred {
            if let Some(delivered) = delivered_features.get(&d.id) {
                not_wanted.insert(d.id.clone(), format!("it was delivered by {}", delivered));
                continue;
            }
            let text = self.field(&d.path, "itemDescription");
            let linked = self.field(&d.path, "feature");
            match &linked {
                Some(l) if !feature_ids.contains(l.as_str()) => {
                    self.finding(
                        "unknownFeature",
                        &format!("the deferred item names {}, no feature of the register", l),
                        Some(&d.id),
                        None,
                    );
                }
                Some(l) => {
                    if let Some(i) = wanted.iter().position(|w| &w.id == l) {
                        // One candidate: the feature's, carrying the deferred
                        // item.
                        let w = wanted[i].clone();
                        let deferred_text = self.deferred_description(&d.path, &text);
                        let mut parts: Vec<String> = Vec::new();
                        if let Some(desc) = &w.description {
                            parts.push(desc.clone());
                        }
                        if let Some(dt) = deferred_text {
                            parts.push(format!("Deferred item {}: {}", d.id, dt));
                        }
                        let dependencies = merged_needs(
                            &w.dependencies,
                            needs_deferred.get(&d.id).unwrap_or(&none),
                        );
                        wanted[i] = Wanted {
                            kind: w.kind,
                            id: w.id.clone(),
                            title: w.title.clone(),
                            description: Some(parts.join("\n\n")),
                            group: w.group.clone(),
                            dependencies,
                        };
                        not_wanted.insert(
                            d.id.clone(),
                            format!("it is the feature {}, whose candidate it is", l),
                        );
                        continue;
                    }
                    if let Some(why) = not_wanted.get(l).cloned() {
                        if !why.starts_with("it is no longer") {
                            not_wanted
                                .insert(d.id.clone(), format!("it is the feature {}: {}", l, why));
                            continue;
                        }
                    }
                }
                None => {}
            }
            let title = self
                .doc
                .headline(&d.path)
                .cloned()
                .or_else(|| {
                    text.as_ref()
                        .map(|t| t.split('\n').next().unwrap_or("").trim().to_string())
                })
                .unwrap_or_else(|| d.id.clone());
            wanted.push(Wanted {
                kind: "deferred",
                id: d.id.clone(),
                title,
                description: self.deferred_description(&d.path, &text),
                group: "deferred".into(),
                dependencies: needs_deferred.get(&d.id).cloned().unwrap_or_default(),
            });
        }
        let deferred_list_id: String = deferred
            .first()
            .map(|d| d.list_id.clone())
            .unwrap_or_default();

        // --- The todos the sync owns: this product's, filed from a Blueprint.
        let mut owned: Owned<'a> = Vec::new();
        for t in todos {
            if t.deleted
                || t.quest() != self.quest
                || t.product.as_deref() != Some(self.product.as_str())
            {
                continue;
            }
            let Some(id) = fragment_of(&t.source) else {
                continue;
            };
            match owned.iter_mut().find(|(k, _)| *k == id) {
                Some((_, l)) => l.push(t),
                None => owned.push((id, vec![t])),
            }
        }
        for (_, l) in owned.iter_mut() {
            l.sort_by(|a, b| a.ref_.cmp(&b.ref_));
        }

        let mut candidates_group: Option<String> = None;
        let mut sorted: Vec<&SpecDepTodo> = todos.iter().collect();
        sorted.sort_by(|a, b| a.ref_.cmp(&b.ref_));
        for t in sorted {
            if t.deleted
                || t.group_kind.as_deref() != Some("candidates")
                || t.product.as_deref() != Some(self.product.as_str())
            {
                continue;
            }
            if is_closed(&t.status) {
                continue;
            }
            candidates_group = Some(t.ref_.clone());
            break;
        }

        // --- The groups.
        let mut group_refs: HashMap<String, String> = HashMap::new();
        let mut groups_needed: Vec<String> = Vec::new();
        let mut managed: Vec<(Wanted, Option<&'a SpecDepTodo>)> = Vec::new();
        for w in &wanted {
            let (live, taken) = self.find(&owned, &w.id);
            if taken {
                continue;
            }
            managed.push((w.clone(), live));
            if !groups_needed.contains(&w.group) {
                groups_needed.push(w.group.clone());
            }
        }
        let candidates_key = candidates_group
            .clone()
            .unwrap_or_else(|| "candidates".to_string());
        if candidates_group.is_none() && !managed.is_empty() {
            self.ensure_groups.push(obj(vec![
                ("key", s("candidates")),
                ("kind", s("candidates")),
                ("quest", s(&self.quest)),
                ("file", s(&self.file)),
                ("stem", s(&self.stem)),
                ("title", s(&format!("Candidates of {}", self.product))),
                ("product", s(&self.product)),
            ]));
        }
        let mut ordered_groups: Vec<String> = Vec::new();
        for st in &stages {
            let key = format!("stage/{}", st.id);
            if groups_needed.contains(&key) {
                ordered_groups.push(key);
            }
        }
        for g in &groups_needed {
            if let Some(id) = g.strip_prefix("stage/") {
                if !stage_ids.contains(id) {
                    ordered_groups.push(g.clone());
                }
            }
        }
        if groups_needed.iter().any(|g| g == "deferred") {
            ordered_groups.push("deferred".into());
        }
        for key in &ordered_groups {
            let is_deferred = key == "deferred";
            let id = if is_deferred {
                deferred_list_id.clone()
            } else {
                key["stage/".len()..].to_string()
            };
            let title = if is_deferred {
                "Deferred features".to_string()
            } else {
                format!(
                    "Stage {}",
                    stage_titles.get(&id).cloned().unwrap_or_else(|| id.clone())
                )
            };
            let description = if is_deferred {
                "The deferred features of the Solution Blueprint.".to_string()
            } else {
                format!(
                    "The open features of stage {} of the Solution Blueprint.",
                    id
                )
            };
            let (live, _) = self.find(&owned, &id);
            if let Some(live) = live {
                group_refs.insert(key.clone(), live.ref_.clone());
                let source = self.source(&id);
                self.update_todo(
                    live,
                    vec![
                        ("title", s(&title)),
                        ("description", s(&description)),
                        ("source", s(&source)),
                    ],
                    &id,
                );
                if self.parent_of.get(&live.ref_) != candidates_group.as_ref() {
                    self.move_todo(live, &candidates_key, &id);
                }
                continue;
            }
            group_refs.insert(key.clone(), key.clone());
            let source = self.source(&id);
            self.ensure_groups.push(obj(vec![
                ("key", s(key)),
                ("kind", s(if is_deferred { "deferred" } else { "stage" })),
                ("quest", s(&self.quest)),
                ("file", s(&self.file)),
                ("stem", s(&self.stem)),
                ("title", s(&title)),
                ("description", s(&description)),
                ("source", s(&source)),
                ("product", s(&self.product)),
                ("group", s(&candidates_key)),
            ]));
        }

        // --- The candidates.
        for (w, live) in &managed {
            let blockers = self.blockers(w);
            let group = group_refs.get(&w.group).cloned().unwrap_or_default();
            let Some(live) = live else {
                let mut c = vec![
                    ("key", s(&format!("{}/{}", w.kind, w.id))),
                    ("kind", s(w.kind)),
                    ("item", s(&w.id)),
                    ("quest", s(&self.quest)),
                    ("file", s(&self.file)),
                    ("stem", s(&self.stem)),
                    ("title", s(&w.title)),
                ];
                if let Some(desc) = &w.description {
                    c.push(("description", s(desc)));
                }
                c.push(("source", s(&self.source(&w.id))));
                c.push(("product", s(&self.product)));
                c.push(("category", s(K_CANDIDATE_CATEGORY_FEATURE)));
                c.push(("group", s(&group)));
                c.push((
                    "status",
                    s(if blockers.is_empty() {
                        "not-started"
                    } else {
                        "blocked"
                    }),
                ));
                if !blockers.is_empty() {
                    c.push(("blocked_by", strs(&blockers)));
                }
                c.push((
                    "processes",
                    Json::Array(vec![obj(vec![
                        ("process", s(K_CANDIDATE_FLOW)),
                        ("owner", s(&self.product)),
                        ("status", s(K_CANDIDATE_FLOW_ACCEPTED)),
                    ])]),
                ));
                self.create.push(obj(c));
                continue;
            };
            let mut fields = vec![
                ("title", s(&w.title)),
                ("description", opt(w.description.as_deref())),
                ("source", s(&self.source(&w.id))),
            ];
            let mut had: Vec<String> = live.blocked_by.iter().map(|b| self.local(b)).collect();
            had.sort();
            if had != blockers {
                fields.push(("blocked_by", strs(&blockers)));
            }
            let status = live.status.as_deref();
            if !blockers.is_empty() && status == Some("not-started") {
                fields.push(("status", s("blocked")));
            } else if blockers.is_empty() && status == Some("blocked") {
                fields.push(("status", s("not-started")));
            }
            self.update_todo(live, fields, &w.id);
            if self.parent_of.get(&live.ref_) != Some(&group) {
                self.move_todo(live, &group, &w.id);
            }
        }

        // --- What the specification no longer asks for.
        let mut wanted_ids: HashSet<String> = managed.iter().map(|(w, _)| w.id.clone()).collect();
        for g in &ordered_groups {
            wanted_ids.insert(if g == "deferred" {
                deferred_list_id.clone()
            } else {
                g["stage/".len()..].to_string()
            });
        }
        let mut cancelled: HashSet<String> = HashSet::new();
        let mut left_over: Vec<&SpecDepTodo> = Vec::new();
        for (id, list) in &owned {
            if wanted_ids.contains(id) {
                continue;
            }
            for t in list {
                if self.is_taken(t) || is_closed(&t.status) {
                    continue;
                }
                if t.status.as_deref() == Some("group") {
                    left_over.push(*t);
                    continue;
                }
                cancelled.insert(t.ref_.clone());
                let note = match not_wanted.get(id) {
                    Some(why) => format!("Cancelled by the candidates sync: {}.", why),
                    None => {
                        "Cancelled by the candidates sync: it was removed from the specification."
                            .to_string()
                    }
                };
                self.cancel.push(obj(vec![
                    ("todo", s(&t.ref_)),
                    ("quest", s(&self.quest)),
                    ("file", s(t.file.as_deref().unwrap_or(&self.file))),
                    ("source", opt(t.source.as_deref())),
                    ("kind", s("candidate")),
                    ("item", s(id)),
                    ("note", s(&note)),
                ]));
            }
        }
        for g in left_over {
            let open = g.members.iter().map(|m| member_ref(g, m)).any(|m| {
                if cancelled.contains(&m) {
                    return false;
                }
                if self
                    .move_
                    .iter()
                    .any(|x| x.get("todo").and_then(|v| v.as_str()) == Some(m.as_str()))
                {
                    return false;
                }
                match self.by_ref.get(&m) {
                    Some(t) => !t.deleted && !is_closed(&t.status),
                    None => false,
                }
            });
            if open {
                continue;
            }
            let id = fragment_of(&g.source).unwrap_or_default();
            self.cancel.push(obj(vec![
                ("todo", s(&g.ref_)),
                ("quest", s(&self.quest)),
                ("file", s(g.file.as_deref().unwrap_or(&self.file))),
                ("source", opt(g.source.as_deref())),
                ("kind", s("group")),
                ("item", s(&id)),
                (
                    "note",
                    s(&format!(
                        "Cancelled by the candidates sync: no open feature of {} is left.",
                        id
                    )),
                ),
            ]));
        }

        let todo_of = |x: &Json| -> String {
            x.get("todo")
                .and_then(|v| v.as_str())
                .unwrap_or("")
                .to_string()
        };
        self.update.sort_by_key(|x| todo_of(x));
        self.move_.sort_by_key(|x| todo_of(x));
        self.cancel.sort_by_key(|x| todo_of(x));
        SpecCandidatesSyncPlan {
            quest: self.quest,
            product: self.product,
            blueprint: self.bp,
            id_stem: self.stem,
            candidates_group,
            releases: used,
            ensure_groups: self.ensure_groups,
            create: self.create,
            update: self.update,
            move_: self.move_,
            cancel: self.cancel,
            findings: self.findings,
        }
    }

    /// The live candidate of `id` among the owned todos, and whether one is
    /// taken (a change item, or completed); a second live one is a finding.
    fn find(&mut self, owned: &Owned<'a>, id: &str) -> (Option<&'a SpecDepTodo>, bool) {
        let mut live: Option<&'a SpecDepTodo> = None;
        let mut taken = false;
        for t in owned_of(owned, id) {
            let t: &'a SpecDepTodo = *t;
            if t.status.as_deref() == Some("cancelled") {
                continue;
            }
            if self.is_taken(t) || t.status.as_deref() == Some("completed") {
                taken = true;
                continue;
            }
            match live {
                None => live = Some(t),
                Some(l) => {
                    let detail = format!(
                        "{} is a second candidate of {} beside {}; only {} is kept level",
                        t.ref_, id, l.ref_, l.ref_
                    );
                    self.finding("duplicateCandidate", &detail, Some(id), Some(&t.ref_));
                }
            }
        }
        (if taken { None } else { live }, taken)
    }

    /// The feature register, stage plan and deferred list of the Blueprint
    /// root, in document order.
    fn items(&self) -> Vec<Item> {
        let refl = SpecReflection::new(self.model);
        let mut out = Vec::new();
        let mut list_paths = self.doc.list_paths();
        list_paths.sort();
        let prefix = format!("{}/", SPEC_RELEASE_BLUEPRINT_ROOT_SECTION_ID);
        for list_path in &list_paths {
            // The Blueprint's own lists; a file holding another root too (a
            // detail document's copy) never doubles a feature.
            if !list_path.starts_with(&prefix) {
                continue;
            }
            let field = refl.resolve(list_path).and_then(|r| r.field);
            let items = self.doc.list_items(list_path);
            let list_id = list_path.rsplit('/').next().unwrap_or("").to_string();
            for (i, item) in items.iter().enumerate() {
                let kind = refl
                    .resolve(item)
                    .and_then(|r| r.target_class)
                    .map(|c| c.section_id);
                let kind: &'static str = match kind.as_deref() {
                    Some(FEATURE) => FEATURE,
                    Some(STAGE) => STAGE,
                    Some(DEFERRED) => DEFERRED,
                    _ => continue,
                };
                let id = effective_list_item_section_id(
                    self.doc.item_section_id(item).map(String::as_str),
                    field.as_ref().map_or("", |f| f.section_id_pattern.as_str()),
                    i + 1,
                    field.as_ref().map_or(list_id.as_str(), |f| f.name.as_str()),
                );
                out.push(Item {
                    kind,
                    id,
                    path: item.clone(),
                    list_id: list_id.clone(),
                });
            }
        }
        out
    }

    /// The first non-empty value of the form field `name` in a form of the
    /// item at `item` (not in a nested list item).
    fn field(&self, item: &str, name: &str) -> Option<String> {
        let prefix = format!("{}/", item);
        let mut forms: Vec<String> = self
            .doc
            .form_paths()
            .into_iter()
            .filter(|f| {
                f.starts_with(&prefix) && !f[prefix.len()..].split('/').any(is_list_item_segment)
            })
            .collect();
        forms.sort();
        for f in &forms {
            if let Some(v) = self.doc.form_field(f, name) {
                let v = v.trim();
                if !v.is_empty() {
                    return Some(v.to_string());
                }
            }
        }
        None
    }

    fn deferred_description(&self, path: &str, text: &Option<String>) -> Option<String> {
        let mut lines: Vec<String> = Vec::new();
        if let Some(t) = text {
            lines.push(t.clone());
        }
        if let Some(v) = self.field(path, "targetPhase") {
            lines.push(format!("Target phase: {}", v));
        }
        if let Some(v) = self.field(path, "deferralReason") {
            lines.push(format!("Deferral reason: {}", v));
        }
        if lines.is_empty() {
            None
        } else {
            Some(lines.join("\n\n"))
        }
    }

    /// The open generated todos of the dependency changes that need `w`, as
    /// `blocked_by` names them; an entry no todo was filed for yet is a
    /// finding. A generated todo the snapshot does not hold blocks nothing
    /// (the dependency check reports it).
    fn blockers(&mut self, w: &Wanted) -> Vec<String> {
        let mut out: BTreeSet<String> = BTreeSet::new();
        for dep in &w.dependencies {
            if dep.todos.is_empty() {
                self.finding(
                    "unfiledDependency",
                    &format!(
                        "the dependency change {} has no generated todo yet",
                        dep.label
                    ),
                    Some(&w.id),
                    None,
                );
                continue;
            }
            for r in &dep.todos {
                let Some(t) = self.by_ref.get(r).copied() else {
                    continue;
                };
                if t.deleted || is_closed(&t.status) {
                    continue;
                }
                out.insert(self.local(&t.ref_));
            }
        }
        out.into_iter().collect()
    }

    fn local(&self, r: &str) -> String {
        match r.strip_prefix(&format!("{}/", self.quest)) {
            Some(rest) => rest.to_string(),
            None => r.to_string(),
        }
    }

    fn is_taken(&self, t: &SpecDepTodo) -> bool {
        let mut seen: HashSet<&str> = HashSet::new();
        let mut at: Option<&SpecDepTodo> = Some(t);
        while let Some(cur) = at {
            if !seen.insert(cur.ref_.as_str()) {
                break;
            }
            if cur.change_item.is_some() {
                return true;
            }
            at = self
                .parent_of
                .get(&cur.ref_)
                .and_then(|p| self.by_ref.get(p).copied());
        }
        false
    }

    fn update_todo(&mut self, t: &SpecDepTodo, wanted_fields: Vec<(&str, Json)>, id: &str) {
        let mut changed: Vec<(&str, Json)> = Vec::new();
        for (key, value) in wanted_fields {
            let had = match key {
                "title" => &t.title,
                "description" => &t.description,
                "source" => &t.source,
                "status" => &t.status,
                _ => &None,
            };
            let same = match (&value, had) {
                (Json::Null, None) => true,
                (Json::Str(v), Some(h)) => v == h,
                _ => false,
            };
            if key == "blocked_by" || key == "status" || !same {
                changed.push((key, value));
            }
        }
        if changed.is_empty() {
            return;
        }
        let source = self.source(id);
        self.update.push(obj(vec![
            ("todo", s(&t.ref_)),
            ("quest", s(&self.quest)),
            ("file", s(t.file.as_deref().unwrap_or(&self.file))),
            ("source", s(&source)),
            ("item", s(id)),
            ("fields", obj(changed)),
        ]));
    }

    fn move_todo(&mut self, t: &SpecDepTodo, to: &str, id: &str) {
        let source = self.source(id);
        let from = opt(self.parent_of.get(&t.ref_).map(String::as_str));
        self.move_.push(obj(vec![
            ("todo", s(&t.ref_)),
            ("quest", s(&self.quest)),
            ("file", s(t.file.as_deref().unwrap_or(&self.file))),
            ("source", s(&source)),
            ("item", s(id)),
            ("from", from),
            ("to", s(to)),
        ]));
    }

    fn finding(&mut self, code: &str, detail: &str, item: Option<&str>, todo: Option<&str>) {
        let mut f = vec![("code", s(code))];
        if let Some(i) = item {
            f.push(("item", s(i)));
        }
        if let Some(t) = todo {
            f.push(("todo", s(t)));
        }
        f.push(("detail", s(detail)));
        let f = obj(f);
        if self.findings.iter().any(|x| same_flat(x, &f)) {
            return;
        }
        self.findings.push(f);
    }
}

/// The Blueprint id a candidate's `source` (`tomspecs:<file>#<id>`) names;
/// `None` for no such source and for a dependency change (`DEP-<n>`).
fn fragment_of(source: &Option<String>) -> Option<String> {
    let src = source.as_deref()?;
    if !src.starts_with("tomspecs:") {
        return None;
    }
    let hash = src.rfind('#')?;
    let id = &src[hash + 1..];
    if id.is_empty() || is_dep_entry(id) {
        None
    } else {
        Some(id.to_string())
    }
}

/// Whether `id` is a dependency change's id, `DEP-<n>` (`n` from 1, no
/// leading zero).
fn is_dep_entry(id: &str) -> bool {
    let Some(n) = id.strip_prefix("DEP-") else {
        return false;
    };
    !n.is_empty() && !n.starts_with('0') && n.bytes().all(|b| b.is_ascii_digit())
}

/// Whether the path segment `seg` is a list item (`...-LST-<n>`).
fn is_list_item_segment(seg: &str) -> bool {
    let digits = seg.len() - seg.trim_end_matches(|c: char| c.is_ascii_digit()).len();
    digits > 0 && seg[..seg.len() - digits].ends_with("-LST-")
}

/// A member `m` of the group `g` as `<quest>/<id>`: a todo file names a
/// member of the group's own quest by its id alone.
fn member_ref(g: &SpecDepTodo, m: &str) -> String {
    if m.contains('/') {
        m.to_string()
    } else {
        format!("{}/{}", g.quest(), m)
    }
}

fn same_flat(a: &Json, b: &Json) -> bool {
    match (a, b) {
        (Json::Object(x), Json::Object(y)) => {
            x.len() == y.len() && x.iter().all(|(k, v)| b.get(k) == Some(v))
        }
        _ => false,
    }
}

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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn id_stem_and_file() {
        assert_eq!(candidates_sync_id_stem("tom_uam"), "uamcand");
        assert_eq!(candidates_sync_id_stem("my_app2"), "myapp2cand");
        assert_eq!(
            candidates_file_of("tom_uam"),
            "candidates.tom_uam.todo.yaml"
        );
    }

    #[test]
    fn fragments_and_segments() {
        let src = |v: &str| Some(v.to_string());
        assert_eq!(
            fragment_of(&src("tomspecs:a.yaml#FPE-ITEM-2")).as_deref(),
            Some("FPE-ITEM-2")
        );
        assert_eq!(fragment_of(&src("tomspecs:a.yaml#DEP-3")), None);
        assert_eq!(
            fragment_of(&src("tomspecs:a.yaml#DEP-03")).as_deref(),
            Some("DEP-03")
        );
        assert_eq!(fragment_of(&src("tomspecs:a.yaml#")), None);
        assert_eq!(fragment_of(&src("other:a.yaml#X")), None);
        assert!(is_list_item_segment("FPE-ITEM-LST-12"));
        assert!(!is_list_item_segment("FPE-ITEM-LST-"));
        assert!(!is_list_item_segment("content"));
    }

    #[test]
    fn empty_plan() {
        let plan = SpecCandidatesSyncPlan {
            quest: "q".into(),
            product: "p".into(),
            blueprint: "b".into(),
            id_stem: "pcand".into(),
            candidates_group: None,
            releases: Vec::new(),
            ensure_groups: Vec::new(),
            create: Vec::new(),
            update: Vec::new(),
            move_: Vec::new(),
            cancel: Vec::new(),
            findings: vec![s("x")],
        };
        assert!(plan.is_empty());
    }
}
