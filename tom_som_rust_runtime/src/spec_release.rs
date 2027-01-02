//! `spec_release` — the release document `PRM`
//! (`D14ProductReleaseManagement`) read into one model with the release's
//! working copy of the Solution Blueprint (`tom_specs_model_rules.md` §2.7;
//! `tom_specs_release_cycles.md` §RCY-PRM-CHK).
//!
//! [`read_spec_release`] finds the two in a [`SpecDocumentSet`] and answers
//! typed views of the `PRM`'s parts: the release, its change set, its
//! providers, dependency changes, synchronization points, impact set
//! reference and delivery record. Every value is read as written — enum
//! values as their names (`inWork`, `fDefect`), dates as their text — so a
//! view says what the document holds and the checks
//! ([`release_checks`](crate::release_checks)) say what is wrong with it.
//! Navigation follows the model's member names, so the views read any model
//! that declares the `PRM`'s classes. Optional values are `Option`s (`None`:
//! not set); the JSON forms are the corpus's, key order included.
//!
//! A [`SpecRelease`] holds what it read, not the set: the checks take the set
//! beside it. A port of the Dart reference `release/spec_release.dart` by way
//! of the Go runtime.

use std::collections::BTreeMap;

use crate::json::Json;
use crate::spec_change_items::parse_change_item;
use crate::spec_document::SpecDocument;
use crate::spec_document_set::SpecDocumentSet;
use crate::spec_document_yaml::{format_yaml_float, js_json_string};
use crate::spec_embedded_api::spec_embedded;
use crate::spec_meta::SomMetaNode;
use crate::spec_meta_bridge::build_som_meta_tree;
use crate::spec_section_id::effective_list_item_section_id;

// --- JSON helpers -------------------------------------------------------------

pub(crate) fn rel_js(v: &Option<String>) -> String {
    match v {
        Some(s) => js_json_string(s),
        None => "null".to_string(),
    }
}

fn rel_jb(v: &Option<bool>) -> String {
    match v {
        Some(true) => "true".to_string(),
        Some(false) => "false".to_string(),
        None => "null".to_string(),
    }
}

fn rel_jl(v: &[String]) -> String {
    format!(
        "[{}]",
        v.iter()
            .map(|s| js_json_string(s))
            .collect::<Vec<_>>()
            .join(",")
    )
}

fn rel_jo<T>(v: &[T], f: impl Fn(&T) -> String) -> String {
    format!("[{}]", v.iter().map(f).collect::<Vec<_>>().join(","))
}

fn js(s: &str) -> String {
    js_json_string(s)
}

fn is_release_space(c: char) -> bool {
    matches!(c, ' ' | '\t' | '\n' | '\r' | '\u{0c}' | '\u{0b}')
}

// --- the records --------------------------------------------------------------

/// A release taken in (`REL.takenIn`).
#[derive(Debug, Clone, PartialEq)]
pub struct SpecTakenInRelease {
    pub path: String,
    pub id: String,
    pub version: Option<String>,
    pub date: Option<String>,
}

impl SpecTakenInRelease {
    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"path\":{},\"id\":{},\"version\":{},\"date\":{}}}",
            js(&self.path),
            js(&self.id),
            rel_js(&self.version),
            rel_js(&self.date)
        )
    }
}

/// A release replayed (`REL.replays`).
#[derive(Debug, Clone, PartialEq)]
pub struct SpecReplayedRelease {
    pub path: String,
    pub id: String,
    pub version: Option<String>,
}

impl SpecReplayedRelease {
    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"path\":{},\"id\":{},\"version\":{}}}",
            js(&self.path),
            js(&self.id),
            rel_js(&self.version)
        )
    }
}

/// A replay the release owes (`REL.owedReplays`).
#[derive(Debug, Clone, PartialEq)]
pub struct SpecOwedReplay {
    pub path: String,
    pub id: String,
    pub version: Option<String>,
    pub date: Option<String>,
}

impl SpecOwedReplay {
    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"path\":{},\"id\":{},\"version\":{},\"date\":{}}}",
            js(&self.path),
            js(&self.id),
            rel_js(&self.version),
            rel_js(&self.date)
        )
    }
}

/// The `REL` part: the release itself. `path` is its form's path.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct SpecReleasePart {
    pub path: String,
    pub product: Option<String>,
    pub version: Option<String>,
    pub kind: Option<String>,
    pub line: Option<String>,
    pub release_path: Option<String>,
    pub status: Option<String>,
    pub base: Option<String>,
    pub planned_start: Option<String>,
    pub actual_start: Option<String>,
    pub planned_release: Option<String>,
    pub actual_release: Option<String>,
    pub tag: Option<String>,
    pub next_review: Option<String>,
    pub taken_in: Vec<SpecTakenInRelease>,
    pub replays: Vec<SpecReplayedRelease>,
    pub owed_replays: Vec<SpecOwedReplay>,
}

impl SpecReleasePart {
    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"path\":{},\"product\":{},\"version\":{},\"kind\":{},\"line\":{},\
             \"releasePath\":{},\"status\":{},\"base\":{},\"plannedStart\":{},\
             \"actualStart\":{},\"plannedRelease\":{},\"actualRelease\":{},\"tag\":{},\
             \"nextReview\":{},\"takenIn\":{},\"replays\":{},\"owedReplays\":{}}}",
            js(&self.path),
            rel_js(&self.product),
            rel_js(&self.version),
            rel_js(&self.kind),
            rel_js(&self.line),
            rel_js(&self.release_path),
            rel_js(&self.status),
            rel_js(&self.base),
            rel_js(&self.planned_start),
            rel_js(&self.actual_start),
            rel_js(&self.planned_release),
            rel_js(&self.actual_release),
            rel_js(&self.tag),
            rel_js(&self.next_review),
            rel_jo(&self.taken_in, |x| x.to_json()),
            rel_jo(&self.replays, |x| x.to_json()),
            rel_jo(&self.owed_replays, |x| x.to_json())
        )
    }
}

/// One run of a category F item's evidence.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct SpecEvidenceRun {
    pub path: String,
    pub id: String,
    pub side: Option<String>,
    pub commit: Option<String>,
    pub date: Option<String>,
    pub result: Option<String>,
    pub record: Option<String>,
}

impl SpecEvidenceRun {
    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"path\":{},\"id\":{},\"side\":{},\"commit\":{},\"date\":{},\"result\":{},\
             \"record\":{}}}",
            js(&self.path),
            js(&self.id),
            rel_js(&self.side),
            rel_js(&self.commit),
            rel_js(&self.date),
            rel_js(&self.result),
            rel_js(&self.record)
        )
    }
}

/// A place where the same gap was closed.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecGapClosure {
    pub path: String,
    pub id: String,
    pub place: Option<String>,
    pub closed_by: Option<String>,
}

impl SpecGapClosure {
    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"path\":{},\"id\":{},\"place\":{},\"closedBy\":{}}}",
            js(&self.path),
            js(&self.id),
            rel_js(&self.place),
            rel_js(&self.closed_by)
        )
    }
}

/// A category F item's defect detail.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct SpecDefectDetail {
    pub path: String,
    pub root_cause: Option<String>,
    pub escape_note: Option<String>,
    pub clarifications: Vec<String>,
    pub regression_tests: Vec<String>,
    pub evidence: Vec<SpecEvidenceRun>,
    pub same_gap_elsewhere: Vec<SpecGapClosure>,
}

impl SpecDefectDetail {
    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"path\":{},\"rootCause\":{},\"clarifications\":{},\"regressionTests\":{},\
             \"escapeNote\":{},\"evidence\":{},\"sameGapElsewhere\":{}}}",
            js(&self.path),
            rel_js(&self.root_cause),
            rel_jl(&self.clarifications),
            rel_jl(&self.regression_tests),
            rel_js(&self.escape_note),
            rel_jo(&self.evidence, |x| x.to_json()),
            rel_jo(&self.same_gap_elsewhere, |x| x.to_json())
        )
    }
}

/// An item of the change set (`CHI-ITEM-<n>`).
#[derive(Debug, Clone, Default, PartialEq)]
pub struct SpecChangeItem {
    pub path: String,
    pub id: String,
    pub title: Option<String>,
    pub category: Option<String>,
    pub todo: Option<String>,
    pub source: Option<String>,
    pub status: Option<String>,
    pub status_reason: Option<String>,
    pub replaces: Option<String>,
    pub features: Vec<String>,
    pub requirements: Vec<String>,
    pub stages: Vec<String>,
    pub intended_effect: Option<String>,
    pub exclusions: Option<String>,
    pub user_visible_outcome: Option<String>,
    /// The item's defect detail; `None` when it holds none.
    pub defect: Option<SpecDefectDetail>,
}

impl SpecChangeItem {
    /// The path of the item's form.
    pub fn form_path(&self) -> String {
        format!("{}/content", self.path)
    }

    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"path\":{},\"id\":{},\"title\":{},\"category\":{},\"todo\":{},\"source\":{},\
             \"features\":{},\"requirements\":{},\"stages\":{},\"status\":{},\
             \"statusReason\":{},\"replaces\":{},\"intendedEffect\":{},\"exclusions\":{},\
             \"userVisibleOutcome\":{},\"defect\":{}}}",
            js(&self.path),
            js(&self.id),
            rel_js(&self.title),
            rel_js(&self.category),
            rel_js(&self.todo),
            rel_js(&self.source),
            rel_jl(&self.features),
            rel_jl(&self.requirements),
            rel_jl(&self.stages),
            rel_js(&self.status),
            rel_js(&self.status_reason),
            rel_js(&self.replaces),
            rel_js(&self.intended_effect),
            rel_js(&self.exclusions),
            rel_js(&self.user_visible_outcome),
            self.defect
                .as_ref()
                .map_or_else(|| "null".to_string(), |d| d.to_json())
        )
    }
}

/// A provider of the release.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecProvider {
    pub path: String,
    pub id: String,
    pub name: Option<String>,
    pub kind: Option<String>,
    pub quest: Option<String>,
    pub repository: Option<String>,
    pub fork_or_organisation: Option<String>,
    pub spec_root: Option<String>,
    pub flow: Option<String>,
}

impl SpecProvider {
    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"path\":{},\"id\":{},\"name\":{},\"kind\":{},\"quest\":{},\"repository\":{},\
             \"forkOrOrganisation\":{},\"specRoot\":{},\"flow\":{}}}",
            js(&self.path),
            js(&self.id),
            rel_js(&self.name),
            rel_js(&self.kind),
            rel_js(&self.quest),
            rel_js(&self.repository),
            rel_js(&self.fork_or_organisation),
            rel_js(&self.spec_root),
            rel_js(&self.flow)
        )
    }
}

/// A todo a dependency change filed (`spec.generated`).
#[derive(Debug, Clone, PartialEq)]
pub struct SpecGeneratedTodo {
    pub todo: Option<String>,
    pub flow: Option<String>,
    pub flow_status: Option<String>,
    pub status: Option<String>,
}

impl SpecGeneratedTodo {
    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"todo\":{},\"flow\":{},\"flowStatus\":{},\"status\":{}}}",
            rel_js(&self.todo),
            rel_js(&self.flow),
            rel_js(&self.flow_status),
            rel_js(&self.status)
        )
    }
}

/// One dependency change, an entry of the embedded list `DEPCH`. `path` is
/// the embedded list's content leaf.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecDependencyChange {
    pub path: String,
    pub id: String,
    pub title: Option<String>,
    pub status: Option<String>,
    pub due: Option<String>,
    pub provider: Option<String>,
    pub form: Option<String>,
    pub interface_path: Option<String>,
    pub needed_by_change_items: Vec<String>,
    pub needed_by_features: Vec<String>,
    pub needed_by_stages: Vec<String>,
    /// `spec.neededBy.deferred` (dependency change 1.5): the Blueprint's
    /// deferred scope items (`DFSCP-…`) that wait for the change.
    pub needed_by_deferred: Vec<String>,
    pub by_contract: Option<String>,
    pub by_implementation: Option<String>,
    pub needed_by_release: Option<String>,
    pub state: Option<String>,
    pub planned_availability: Option<String>,
    pub provider_release: Option<String>,
    pub provider_release_status: Option<String>,
    pub change_items: Vec<String>,
    pub generated: Vec<SpecGeneratedTodo>,
    /// The entry as read.
    pub entry: Json,
}

impl SpecDependencyChange {
    /// `<path>#<id>`, the entry's address.
    pub fn address(&self) -> String {
        format!("{}#{}", self.path, self.id)
    }

    /// The product of `spec.neededBy.release` (`<product>@<version>`), or
    /// `None`.
    pub fn needed_by_product(&self) -> Option<String> {
        let r = self.needed_by_release.as_ref()?;
        r.find('@').map(|at| r[..at].to_string())
    }

    /// The version of `spec.neededBy.release`, or `None`.
    pub fn needed_by_version(&self) -> Option<String> {
        let r = self.needed_by_release.as_ref()?;
        Some(match r.find('@') {
            Some(at) => r[at + 1..].to_string(),
            None => r.clone(),
        })
    }

    /// Whether a later release (another version than `version`) needs it.
    pub fn needed_by_other_release(&self, version: Option<&str>) -> bool {
        match self.needed_by_version() {
            Some(v) if !v.is_empty() => version != Some(v.as_str()),
            _ => false,
        }
    }

    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"id\":{},\"title\":{},\"status\":{},\"due\":{},\"provider\":{},\"form\":{},\
             \"interface\":{},\"neededBy\":{{\"changeItems\":{},\"features\":{},\"stages\":{},\
             \"deferred\":{},\"byContract\":{},\"byImplementation\":{},\"release\":{}}},\"state\":{},\
             \"plannedAvailability\":{},\"providerRelease\":{},\"providerReleaseStatus\":{},\
             \"changeItems\":{},\"generated\":{}}}",
            js(&self.id),
            rel_js(&self.title),
            rel_js(&self.status),
            rel_js(&self.due),
            rel_js(&self.provider),
            rel_js(&self.form),
            rel_js(&self.interface_path),
            rel_jl(&self.needed_by_change_items),
            rel_jl(&self.needed_by_features),
            rel_jl(&self.needed_by_stages),
            rel_jl(&self.needed_by_deferred),
            rel_js(&self.by_contract),
            rel_js(&self.by_implementation),
            rel_js(&self.needed_by_release),
            rel_js(&self.state),
            rel_js(&self.planned_availability),
            rel_js(&self.provider_release),
            rel_js(&self.provider_release_status),
            rel_jl(&self.change_items),
            rel_jo(&self.generated, |x| x.to_json())
        )
    }
}

/// A synchronization point with a partner product.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecSyncPoint {
    pub path: String,
    pub id: String,
    pub partner_product: Option<String>,
    pub partner_release: Option<String>,
    pub position: Option<String>,
    pub state: Option<String>,
    pub agreed_date: Option<String>,
    pub decision: Option<String>,
    pub shared_sections: Vec<String>,
    /// The path of the shared sections' reference form; `None` when the
    /// model declares none.
    pub shared_sections_path: Option<String>,
}

impl SpecSyncPoint {
    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"path\":{},\"id\":{},\"partnerProduct\":{},\"partnerRelease\":{},\
             \"position\":{},\"state\":{},\"agreedDate\":{},\"decision\":{},\
             \"sharedSections\":{}}}",
            js(&self.path),
            js(&self.id),
            rel_js(&self.partner_product),
            rel_js(&self.partner_release),
            rel_js(&self.position),
            rel_js(&self.state),
            rel_js(&self.agreed_date),
            rel_js(&self.decision),
            rel_jl(&self.shared_sections)
        )
    }
}

/// An entry of the delivery record.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecDeliveredItem {
    pub path: String,
    pub id: String,
    pub change_item: Option<String>,
    pub delivered: Option<bool>,
    pub released: Option<bool>,
    pub acceptance_passed: Option<bool>,
    pub dependencies_in_production: Option<bool>,
    pub enabled_for_users: Option<bool>,
    pub documentation_updated: Option<bool>,
}

impl SpecDeliveredItem {
    /// The conditions of a delivered item, by name, in order; each `None`
    /// when not recorded.
    pub fn conditions(&self) -> Vec<(&'static str, Option<bool>)> {
        vec![
            ("released", self.released),
            ("acceptancePassed", self.acceptance_passed),
            ("dependenciesInProduction", self.dependencies_in_production),
            ("enabledForUsers", self.enabled_for_users),
            ("documentationUpdated", self.documentation_updated),
        ]
    }

    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        let mut out = format!(
            "{{\"path\":{},\"id\":{},\"changeItem\":{},\"delivered\":{}",
            js(&self.path),
            js(&self.id),
            rel_js(&self.change_item),
            rel_jb(&self.delivered)
        );
        for (name, value) in self.conditions() {
            out.push_str(&format!(",\"{}\":{}", name, rel_jb(&value)));
        }
        out.push('}');
        out
    }
}

/// A feature switched off.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecSwitchedOffFeature {
    pub path: String,
    pub id: String,
    pub feature: Option<String>,
    pub dependency: Option<String>,
}

impl SpecSwitchedOffFeature {
    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"path\":{},\"id\":{},\"feature\":{},\"dependency\":{}}}",
            js(&self.path),
            js(&self.id),
            rel_js(&self.feature),
            rel_js(&self.dependency)
        )
    }
}

/// A feature's status.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecFeatureStatus {
    pub path: String,
    pub id: String,
    pub feature: Option<String>,
    pub status: Option<String>,
}

impl SpecFeatureStatus {
    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"path\":{},\"id\":{},\"feature\":{},\"status\":{}}}",
            js(&self.path),
            js(&self.id),
            rel_js(&self.feature),
            rel_js(&self.status)
        )
    }
}

/// The delivery record.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct SpecDeliveryRecord {
    pub path: String,
    /// Whether the record holds any value.
    pub present: bool,
    pub stages_delivered: Vec<String>,
    pub change_report: Option<String>,
    pub items: Vec<SpecDeliveredItem>,
    pub switched_off: Vec<SpecSwitchedOffFeature>,
    pub feature_status: Vec<SpecFeatureStatus>,
}

impl SpecDeliveryRecord {
    /// The path of the record's form.
    pub fn form_path(&self) -> String {
        format!("{}/content", self.path)
    }

    /// The record's compact JSON form.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"path\":{},\"present\":{},\"stagesDelivered\":{},\"changeReport\":{},\
             \"items\":{},\"switchedOff\":{},\"featureStatus\":{}}}",
            js(&self.path),
            self.present,
            rel_jl(&self.stages_delivered),
            rel_js(&self.change_report),
            rel_jo(&self.items, |x| x.to_json()),
            rel_jo(&self.switched_off, |x| x.to_json()),
            rel_jo(&self.feature_status, |x| x.to_json())
        )
    }
}

/// A change item as a heading's change ids or an `origin` name it: `version`
/// is set for `<version>:CHI-ITEM-<n>`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecChangeItemRef {
    pub version: Option<String>,
    pub id: String,
}

impl SpecChangeItemRef {
    /// Reads `text` as a change item; `None` when it names none.
    pub fn parse(text: &str) -> Option<SpecChangeItemRef> {
        let n = parse_change_item(text)?;
        Some(SpecChangeItemRef {
            version: (!n.version.is_empty()).then_some(n.version),
            id: n.id,
        })
    }

    /// Whether the reference names a version.
    pub fn qualified(&self) -> bool {
        self.version.is_some()
    }
}

impl std::fmt::Display for SpecChangeItemRef {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match &self.version {
            Some(v) => write!(f, "{}:{}", v, self.id),
            None => write!(f, "{}", self.id),
        }
    }
}

/// A comma-separated value as its items, trimmed, empty ones dropped.
pub fn split_release_list(value: &Option<String>) -> Vec<String> {
    match value {
        None => Vec::new(),
        Some(v) => v
            .split(',')
            .map(|p| p.trim_matches(is_release_space))
            .filter(|t| !t.is_empty())
            .map(str::to_string)
            .collect(),
    }
}

// --- the release --------------------------------------------------------------

/// The section id of the release document's root.
pub const SPEC_RELEASE_PRM_ROOT_SECTION_ID: &str = "PRM";
/// The section id of the Solution Blueprint's root.
pub const SPEC_RELEASE_BLUEPRINT_ROOT_SECTION_ID: &str = "SBP";

/// A release read from its set ([`read_spec_release`]).
#[derive(Debug, Clone, Default, PartialEq)]
pub struct SpecRelease {
    /// The name of the `PRM` document in the set.
    pub prm_name: String,
    /// The name of the Blueprint document in the set; `None` when none.
    pub blueprint_name: Option<String>,
    /// The `REL` part.
    pub release: SpecReleasePart,
    /// The items of the change set, in list order.
    pub change_items: Vec<SpecChangeItem>,
    /// The path of the change set list.
    pub change_set_path: String,
    /// The release's providers.
    pub providers: Vec<SpecProvider>,
    /// The entries of the embedded list `DEPCH`.
    pub dependency_changes: Vec<SpecDependencyChange>,
    /// The embedded list's content leaf.
    pub dependency_changes_path: String,
    /// Why the embedded dependency change list did not read (a
    /// [`SpecEmbeddedException`](crate::SpecEmbeddedException) code); `None`
    /// when it read or holds nothing.
    pub dependency_changes_error: Option<String>,
    /// The synchronization points.
    pub sync_points: Vec<SpecSyncPoint>,
    /// The path of the impact set reference's form.
    pub impact_set_path: String,
    /// The impact set's path; `None` when not set.
    pub impact_set: Option<String>,
    /// The delivery record.
    pub delivery_record: SpecDeliveryRecord,
}

impl SpecRelease {
    /// The `PRM` document of `set`.
    pub fn prm<'s>(&self, set: &'s SpecDocumentSet<'_>) -> Option<&'s SpecDocument> {
        set.get(&self.prm_name)
    }

    /// The Blueprint document of `set`, or `None`.
    pub fn blueprint<'s>(&self, set: &'s SpecDocumentSet<'_>) -> Option<&'s SpecDocument> {
        self.blueprint_name.as_ref().and_then(|n| set.get(n))
    }

    /// The change item `id`, or `None`.
    pub fn item(&self, id: &str) -> Option<&SpecChangeItem> {
        self.change_items.iter().find(|i| i.id == id)
    }

    /// `<product>@<version>`, the release's name in a product's line.
    pub fn label(&self) -> String {
        format!(
            "{}@{}",
            self.release.product.as_deref().unwrap_or("?"),
            self.release.version.as_deref().unwrap_or("?")
        )
    }

    /// The canonical JSON form the corpus compares.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"prm\":{},\"blueprint\":{},\"release\":{},\"changeSet\":{},\"changeItems\":{},\
             \"providers\":{},\"dependencyChanges\":{},\"dependencyChangesError\":{},\
             \"syncPoints\":{},\"impactSet\":{},\"deliveryRecord\":{}}}",
            js(&self.prm_name),
            rel_js(&self.blueprint_name),
            self.release.to_json(),
            js(&self.change_set_path),
            rel_jo(&self.change_items, |x| x.to_json()),
            rel_jo(&self.providers, |x| x.to_json()),
            rel_jo(&self.dependency_changes, |x| x.to_json()),
            rel_js(&self.dependency_changes_error),
            rel_jo(&self.sync_points, |x| x.to_json()),
            rel_js(&self.impact_set),
            self.delivery_record.to_json()
        )
    }
}

/// Reads the release of `set`: its `PRM` document (root section id `PRM`)
/// and its Blueprint (`SBP`). A set without a `PRM` answers `None`. An error
/// when the meta tree of the `PRM`'s root does not build.
pub fn read_spec_release(set: &SpecDocumentSet<'_>) -> Result<Option<SpecRelease>, String> {
    let Some(prm_name) = set.name_of(SPEC_RELEASE_PRM_ROOT_SECTION_ID) else {
        return Ok(None);
    };
    let mut out = SpecRelease {
        prm_name: prm_name.clone(),
        blueprint_name: set.name_of(SPEC_RELEASE_BLUEPRINT_ROOT_SECTION_ID),
        ..SpecRelease::default()
    };
    let tree = build_som_meta_tree(set.model, &set.root_of(&prm_name))?;
    let doc = set.get(&prm_name).expect("the PRM document");
    Reader { doc }.read(&tree.root, &mut out);
    Ok(Some(out))
}

// --- the reader ---------------------------------------------------------------

fn join(path: &str, node: Option<&SomMetaNode>) -> String {
    match node {
        Some(n) => format!("{}/{}", path, n.segment()),
        None => path.to_string(),
    }
}

fn bool_of(v: &Option<String>) -> Option<bool> {
    match v.as_deref() {
        Some("true") => Some(true),
        Some("false") => Some(false),
        _ => None,
    }
}

/// A scalar of the parsed YAML as text: a string as it is, a whole number
/// without a fraction, `true` / `false`.
fn scalar(v: Option<&Json>) -> Option<String> {
    match v? {
        Json::Str(s) => Some(s.clone()),
        Json::Bool(b) => Some(b.to_string()),
        Json::Int(n) => Some(n.to_string()),
        Json::Float(f) => Some(if f.is_nan() {
            "NaN".to_string()
        } else if f.is_infinite() {
            if *f > 0.0 { "Infinity" } else { "-Infinity" }.to_string()
        } else if *f == f.round() && f.abs() < 1e18 {
            (*f as i64).to_string()
        } else {
            format_yaml_float(*f)
        }),
        _ => None,
    }
}

fn get<'j>(m: Option<&'j Json>, key: &str) -> Option<&'j Json> {
    match m? {
        j @ Json::Object(_) => j.get(key),
        _ => None,
    }
}

fn strs(v: Option<&Json>) -> Vec<String> {
    match v {
        Some(Json::Array(items)) => items.iter().filter_map(|x| scalar(Some(x))).collect(),
        _ => Vec::new(),
    }
}

fn dependency_change(path: &str, entry: &Json) -> SpecDependencyChange {
    let e = Some(entry);
    let spec = get(e, "spec");
    let needed_by = get(spec, "neededBy");
    let mut generated = Vec::new();
    if let Some(Json::Array(list)) = get(spec, "generated") {
        for g in list {
            if !matches!(g, Json::Object(_)) {
                continue;
            }
            let g = Some(g);
            generated.push(SpecGeneratedTodo {
                todo: scalar(get(g, "todo")),
                flow: scalar(get(g, "flow")),
                flow_status: scalar(get(g, "flowStatus")),
                status: scalar(get(g, "status")),
            });
        }
    }
    SpecDependencyChange {
        path: path.to_string(),
        id: scalar(get(e, "id")).unwrap_or_default(),
        title: scalar(get(e, "title")),
        status: scalar(get(e, "status")),
        due: scalar(get(e, "due")),
        provider: scalar(get(spec, "provider")),
        form: scalar(get(spec, "form")),
        interface_path: scalar(get(spec, "interface")),
        needed_by_change_items: strs(get(needed_by, "changeItems")),
        needed_by_features: strs(get(needed_by, "features")),
        needed_by_stages: strs(get(needed_by, "stages")),
        needed_by_deferred: strs(get(needed_by, "deferred")),
        by_contract: scalar(get(needed_by, "byContract")),
        by_implementation: scalar(get(needed_by, "byImplementation")),
        needed_by_release: scalar(get(needed_by, "release")),
        state: scalar(get(spec, "state")),
        planned_availability: scalar(get(spec, "plannedAvailability")),
        provider_release: scalar(get(spec, "providerRelease")),
        provider_release_status: scalar(get(spec, "providerReleaseStatus")),
        change_items: strs(get(spec, "changeItems")),
        generated,
        entry: entry.clone(),
    }
}

/// An item of a list: its path, its effective section id, its form's values.
struct Item {
    path: String,
    id: String,
    form: BTreeMap<String, String>,
}

impl Item {
    fn f(&self, key: &str) -> Option<String> {
        self.form.get(key).cloned()
    }
}

struct Reader<'d> {
    doc: &'d SpecDocument,
}

impl Reader<'_> {
    /// The values of the class-level form of the section node at `path`.
    fn form(&self, path: &str, node: Option<&SomMetaNode>) -> BTreeMap<String, String> {
        let seg = node
            .and_then(|n| n.child_by_member("content"))
            .map_or_else(|| "content".to_string(), |f| f.segment().to_string());
        let form_path = format!("{}/{}", path, seg);
        self.doc
            .form_field_names(&form_path)
            .into_iter()
            .map(|name| {
                let v = self.doc.form_field_or(&form_path, &name);
                (name, v)
            })
            .collect()
    }

    /// The items of the list member `member` of `owner` at `owner_path`.
    fn items(&self, owner_path: &str, owner: Option<&SomMetaNode>, member: &str) -> Vec<Item> {
        let Some(list) = owner.and_then(|o| o.child_by_member(member)) else {
            return Vec::new();
        };
        let list_path = join(owner_path, Some(list));
        let mut pattern = list.section_id_pattern.clone();
        if pattern.is_empty() {
            if let Some(e) = &list.element_node {
                pattern = e.section_id_pattern.clone();
            }
        }
        let stem = if list.member_name.is_empty() {
            list.segment().to_string()
        } else {
            list.member_name.clone()
        };
        self.doc
            .list_items(&list_path)
            .into_iter()
            .enumerate()
            .map(|(i, item)| {
                let stored = self.doc.item_section_id(&item).cloned();
                Item {
                    id: effective_list_item_section_id(stored.as_deref(), &pattern, i + 1, &stem),
                    form: self.form(&item, list.element_node.as_deref()),
                    path: item,
                }
            })
            .collect()
    }

    fn headline(&self, path: &str) -> Option<String> {
        self.doc.headline(path).cloned()
    }

    fn form_field(&self, path: &str, name: &str) -> Option<String> {
        self.doc.form_field(path, name).cloned()
    }

    fn read(&self, root: &SomMetaNode, out: &mut SpecRelease) {
        let root_path = root.segment().to_string();

        let rel = root.child_by_member("release").map(|n| n.as_ref());
        let rel_path = join(&root_path, rel);
        let rel_form = Item {
            path: rel_path.clone(),
            id: String::new(),
            form: self.form(&rel_path, rel),
        };
        let part = &mut out.release;
        part.path = format!("{}/content", rel_path);
        part.product = rel_form.f("product");
        part.version = rel_form.f("version");
        part.kind = rel_form.f("kind");
        part.line = rel_form.f("line");
        part.release_path = rel_form.f("path");
        part.status = rel_form.f("status");
        part.base = rel_form.f("base");
        part.planned_start = rel_form.f("plannedStart");
        part.actual_start = rel_form.f("actualStart");
        part.planned_release = rel_form.f("plannedRelease");
        part.actual_release = rel_form.f("actualRelease");
        part.tag = rel_form.f("tag");
        part.next_review = rel_form.f("nextReview");
        part.taken_in = self
            .items(&rel_path, rel, "takenIn")
            .into_iter()
            .map(|i| SpecTakenInRelease {
                version: i.f("version"),
                date: i.f("date"),
                path: i.path,
                id: i.id,
            })
            .collect();
        part.replays = self
            .items(&rel_path, rel, "replays")
            .into_iter()
            .map(|i| SpecReplayedRelease {
                version: i.f("version"),
                path: i.path,
                id: i.id,
            })
            .collect();
        part.owed_replays = self
            .items(&rel_path, rel, "owedReplays")
            .into_iter()
            .map(|i| SpecOwedReplay {
                version: i.f("version"),
                date: i.f("date"),
                path: i.path,
                id: i.id,
            })
            .collect();

        let change_set = root.child_by_member("changeSet").map(|n| n.as_ref());
        let element = change_set.and_then(|c| c.element_node.as_deref());
        let defect_node = element
            .and_then(|e| e.child_by_member("defectDetail"))
            .map(|n| n.as_ref());
        for v in self.items(&root_path, Some(root), "changeSet") {
            let defect_path = join(&v.path, defect_node);
            let mut defect = None;
            if defect_node.is_some() && self.doc.has_values_under(&defect_path) {
                let df = Item {
                    path: defect_path.clone(),
                    id: String::new(),
                    form: self.form(&defect_path, defect_node),
                };
                defect = Some(SpecDefectDetail {
                    path: defect_path.clone(),
                    root_cause: df.f("rootCause"),
                    escape_note: df.f("escapeNote"),
                    clarifications: split_release_list(&df.f("clarifications")),
                    regression_tests: split_release_list(&df.f("regressionTests")),
                    evidence: self
                        .items(&defect_path, defect_node, "evidence")
                        .into_iter()
                        .map(|e| SpecEvidenceRun {
                            side: e.f("side"),
                            commit: e.f("commit"),
                            date: e.f("date"),
                            result: e.f("result"),
                            record: e.f("path"),
                            path: e.path,
                            id: e.id,
                        })
                        .collect(),
                    same_gap_elsewhere: self
                        .items(&defect_path, defect_node, "sameGapElsewhere")
                        .into_iter()
                        .map(|g| SpecGapClosure {
                            place: g.f("place"),
                            closed_by: g.f("closedBy"),
                            path: g.path,
                            id: g.id,
                        })
                        .collect(),
                });
            }
            out.change_items.push(SpecChangeItem {
                title: self.headline(&v.path),
                category: v.f("category"),
                todo: v.f("todo"),
                source: v.f("source"),
                status: v.f("status"),
                status_reason: v.f("statusReason"),
                replaces: v.f("replaces"),
                features: split_release_list(&v.f("features")),
                requirements: split_release_list(&v.f("requirements")),
                stages: split_release_list(&v.f("stages")),
                intended_effect: v.f("intendedEffect"),
                exclusions: v.f("exclusions"),
                user_visible_outcome: v.f("userVisibleOutcome"),
                defect,
                path: v.path,
                id: v.id,
            });
        }
        out.change_set_path = join(&root_path, change_set);

        out.providers = self
            .items(&root_path, Some(root), "providers")
            .into_iter()
            .map(|v| SpecProvider {
                name: self.headline(&v.path),
                kind: v.f("kind"),
                quest: v.f("quest"),
                repository: v.f("repository"),
                fork_or_organisation: v.f("forkOrOrganisation"),
                spec_root: v.f("specRoot"),
                flow: v.f("flow"),
                path: v.path,
                id: v.id,
            })
            .collect();

        let sync_node = root.child_by_member("synchronizationPoints");
        let shared = sync_node
            .and_then(|s| s.element_node.as_ref())
            .and_then(|e| e.child_by_member("sharedSections"))
            .map(|n| n.as_ref());
        for v in self.items(&root_path, Some(root), "synchronizationPoints") {
            let mut s = SpecSyncPoint {
                partner_product: v.f("partnerProduct"),
                partner_release: v.f("partnerRelease"),
                position: v.f("position"),
                state: v.f("state"),
                agreed_date: v.f("agreedDate"),
                decision: v.f("decision"),
                shared_sections: Vec::new(),
                shared_sections_path: None,
                path: v.path.clone(),
                id: v.id.clone(),
            };
            if shared.is_some() {
                let sp = join(&v.path, shared);
                s.shared_sections = split_release_list(&self.form_field(&sp, "refs"));
                s.shared_sections_path = Some(sp);
            }
            out.sync_points.push(s);
        }

        let dep_node = root
            .child_by_member("dependencyChanges")
            .map(|n| n.as_ref());
        out.dependency_changes_path = format!("{}/content", join(&root_path, dep_node));
        match spec_embedded(self.doc, &out.dependency_changes_path) {
            Err(e) => out.dependency_changes_error = Some(e.code),
            Ok(Some(Json::Array(list))) => {
                for e in &list {
                    if matches!(e, Json::Object(_)) {
                        out.dependency_changes
                            .push(dependency_change(&out.dependency_changes_path, e));
                    }
                }
            }
            Ok(_) => {}
        }

        let impact_node = root.child_by_member("impactSet").map(|n| n.as_ref());
        out.impact_set_path = format!("{}/content", join(&root_path, impact_node));
        out.impact_set = self.form_field(&out.impact_set_path, "path");

        let dlr_node = root.child_by_member("deliveryRecord").map(|n| n.as_ref());
        let dlr_path = join(&root_path, dlr_node);
        let dlr_form = Item {
            path: dlr_path.clone(),
            id: String::new(),
            form: self.form(&dlr_path, dlr_node),
        };
        let dlr = &mut out.delivery_record;
        dlr.path = dlr_path.clone();
        dlr.present = self.doc.has_values_under(&dlr_path);
        dlr.stages_delivered = split_release_list(&dlr_form.f("stagesDelivered"));
        dlr.change_report = dlr_form.f("changeReport");
        dlr.items = self
            .items(&dlr_path, dlr_node, "items")
            .into_iter()
            .map(|v| SpecDeliveredItem {
                change_item: v.f("changeItem"),
                delivered: bool_of(&v.f("delivered")),
                released: bool_of(&v.f("released")),
                acceptance_passed: bool_of(&v.f("acceptancePassed")),
                dependencies_in_production: bool_of(&v.f("dependenciesInProduction")),
                enabled_for_users: bool_of(&v.f("enabledForUsers")),
                documentation_updated: bool_of(&v.f("documentationUpdated")),
                path: v.path,
                id: v.id,
            })
            .collect();
        dlr.switched_off = self
            .items(&dlr_path, dlr_node, "switchedOff")
            .into_iter()
            .map(|v| SpecSwitchedOffFeature {
                feature: v.f("feature"),
                dependency: v.f("dependency"),
                path: v.path,
                id: v.id,
            })
            .collect();
        dlr.feature_status = self
            .items(&dlr_path, dlr_node, "featureStatus")
            .into_iter()
            .map(|v| SpecFeatureStatus {
                feature: v.f("feature"),
                status: v.f("status"),
                path: v.path,
                id: v.id,
            })
            .collect();
    }
}
