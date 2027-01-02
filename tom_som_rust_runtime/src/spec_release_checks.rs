//! `spec_release_checks` — the checks of a release's `PRM` together with its
//! set (`tom_specs_model_rules.md` §2.7, the seven checks;
//! `tom_specs_release_cycles.md` §RCY-PRM-CHK).
//!
//! [`release_checks`] runs the checks one release can decide alone:
//! references, categories, blocked features, heading change ids, defect
//! details and delivery. [`release_line_findings`] runs the one that needs a
//! product's other releases: version, base and the releases in work per
//! line. A port of the Dart reference `release/spec_release_checks.dart` by
//! way of the Go runtime.

use std::collections::{HashMap, HashSet};

use crate::spec_change_items::is_release_version;
use crate::spec_document::SpecDocument;
use crate::spec_document_set::SpecDocumentSet;
use crate::spec_document_yaml::js_json_string;
use crate::spec_model::SpecModel;
use crate::spec_reflection::SpecReflection;
use crate::spec_release::{
    read_spec_release, rel_js, SpecChangeItem, SpecChangeItemRef, SpecDependencyChange,
    SpecRelease, SpecReleasePart,
};
use crate::spec_section_id::effective_list_item_section_id;

/// Which check found a finding; findings sort by it in the order the
/// variants are declared.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum SpecReleaseFindingCode {
    /// `prmReference`: a reference names nothing it may name.
    PrmReference,
    /// `prmCategory`: the release kind does not take an item's category.
    PrmCategory,
    /// `prmBlockedFeature`: a feature needs a dependency change still
    /// unavailable.
    PrmBlockedFeature,
    /// `prmUnnamedChange`: a heading change id names no item.
    PrmUnnamedChange,
    /// `prmUnchangedItem`: a changed item no heading names.
    PrmUnchangedItem,
    /// `prmDefectDetail`: a category F item's defect detail lacks a part.
    PrmDefectDetail,
    /// `prmClarificationOrigin`: a clarification origin names no category F
    /// item.
    PrmClarificationOrigin,
    /// `prmDelivery`: the delivery record disagrees with the change set or
    /// the status.
    PrmDelivery,
    /// `prmVersion`: a version is not unique in its product.
    PrmVersion,
    /// `prmBase`: a base is no released release of the product.
    PrmBase,
    /// `prmLineInWork`: a line has more than one release that is not an
    /// emergency in work.
    PrmLineInWork,
}

impl SpecReleaseFindingCode {
    /// The code's name (`prmReference`, …).
    pub fn name(self) -> &'static str {
        match self {
            SpecReleaseFindingCode::PrmReference => "prmReference",
            SpecReleaseFindingCode::PrmCategory => "prmCategory",
            SpecReleaseFindingCode::PrmBlockedFeature => "prmBlockedFeature",
            SpecReleaseFindingCode::PrmUnnamedChange => "prmUnnamedChange",
            SpecReleaseFindingCode::PrmUnchangedItem => "prmUnchangedItem",
            SpecReleaseFindingCode::PrmDefectDetail => "prmDefectDetail",
            SpecReleaseFindingCode::PrmClarificationOrigin => "prmClarificationOrigin",
            SpecReleaseFindingCode::PrmDelivery => "prmDelivery",
            SpecReleaseFindingCode::PrmVersion => "prmVersion",
            SpecReleaseFindingCode::PrmBase => "prmBase",
            SpecReleaseFindingCode::PrmLineInWork => "prmLineInWork",
        }
    }
}

/// One finding of the release checks.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecReleaseFinding {
    pub code: SpecReleaseFindingCode,
    /// The `PRM`'s name.
    pub document: String,
    pub path: String,
    pub message: String,
    /// Severity `info`, else `finding`.
    pub info: bool,
    pub field: Option<String>,
    pub concerns: Option<String>,
}

impl SpecReleaseFinding {
    /// `finding` or `info`.
    pub fn severity(&self) -> &'static str {
        if self.info {
            "info"
        } else {
            "finding"
        }
    }

    /// `{code, severity, document, path, field, concerns, message}`.
    pub fn to_json(&self) -> String {
        format!(
            "{{\"code\":\"{}\",\"severity\":\"{}\",\"document\":{},\"path\":{},\"field\":{},\
             \"concerns\":{},\"message\":{}}}",
            self.code.name(),
            self.severity(),
            js_json_string(&self.document),
            js_json_string(&self.path),
            rel_js(&self.field),
            rel_js(&self.concerns),
            js_json_string(&self.message)
        )
    }
}

/// The release kinds, in the model's order (`ReleaseKind`).
pub const SPEC_RELEASE_KINDS: [&str; 5] = ["initial", "emergency", "patch", "minor", "major"];

/// The change categories A to F, in the model's order (`ChangeCategory`).
pub const SPEC_CHANGE_CATEGORIES: [&str; 6] = [
    "aRequest",
    "bInternal",
    "cFeature",
    "dFix",
    "eCoreIdea",
    "fDefect",
];

/// Which categories each release kind takes (`tom_specs_release_cycles.md`
/// §RCY-MOD-KND), in the model's order, each with its condition (`yes`,
/// `urgent`, `fixSized` or `notBlocked`). The initial development accepts no
/// category. (Dart's `kReleaseCategoryTable`.)
pub const RELEASE_CATEGORY_TABLE: [(&str, &[(&str, &str)]); 5] = [
    ("initial", &[]),
    ("emergency", &[("dFix", "urgent"), ("fDefect", "urgent")]),
    (
        "patch",
        &[
            ("aRequest", "fixSized"),
            ("dFix", "yes"),
            ("fDefect", "yes"),
        ],
    ),
    (
        "minor",
        &[
            ("aRequest", "yes"),
            ("bInternal", "yes"),
            ("cFeature", "notBlocked"),
            ("dFix", "yes"),
            ("fDefect", "yes"),
        ],
    ),
    (
        "major",
        &[
            ("aRequest", "yes"),
            ("bInternal", "yes"),
            ("cFeature", "yes"),
            ("dFix", "yes"),
            ("eCoreIdea", "yes"),
            ("fDefect", "yes"),
        ],
    ),
];

/// The condition on which a release of `kind` takes an item of `category`;
/// `None` when it does not take it.
pub fn release_category_condition(kind: &str, category: &str) -> Option<&'static str> {
    RELEASE_CATEGORY_TABLE
        .iter()
        .find(|(k, _)| *k == kind)
        .and_then(|(_, cells)| cells.iter().find(|(c, _)| *c == category))
        .map(|(_, condition)| *condition)
}

/// [`RELEASE_CATEGORY_TABLE`] as compact JSON.
pub fn release_category_table_json() -> String {
    let rows: Vec<String> = RELEASE_CATEGORY_TABLE
        .iter()
        .map(|(kind, cells)| {
            let cells: Vec<String> = cells
                .iter()
                .map(|(c, cond)| format!("{}:{}", js_json_string(c), js_json_string(cond)))
                .collect();
            format!("{}:{{{}}}", js_json_string(kind), cells.join(","))
        })
        .collect();
    format!("{{{}}}", rows.join(","))
}

fn has_kind(kind: &str) -> bool {
    SPEC_RELEASE_KINDS.contains(&kind)
}

/// The ids the list entries of `documents` declare, by the section id of
/// their element class (`FPE`, `FRE`, `STAGE`, …): each entry's stored id,
/// else its positional one, in list order (lists sorted by path).
pub fn release_registry_ids(
    model: &SpecModel,
    documents: &[&SpecDocument],
) -> HashMap<String, Vec<String>> {
    let refl = SpecReflection::new(model);
    let mut ids: HashMap<String, Vec<String>> = HashMap::new();
    for d in documents {
        for list_path in d.list_paths() {
            let (pattern, stem) = match refl.resolve(&list_path).and_then(|r| r.field) {
                Some(f) => (f.section_id_pattern.clone(), f.name.clone()),
                None => (
                    String::new(),
                    list_path[list_path.rfind('/').map_or(0, |i| i + 1)..].to_string(),
                ),
            };
            for (i, item) in d.list_items(&list_path).iter().enumerate() {
                let Some(section_id) = refl
                    .resolve(item)
                    .and_then(|r| r.target_class)
                    .map(|c| c.section_id)
                    .filter(|s| !s.is_empty())
                else {
                    continue;
                };
                let stored = d.item_section_id(item).map(String::as_str);
                let id = effective_list_item_section_id(stored, &pattern, i + 1, &stem);
                let entry = ids.entry(section_id).or_default();
                if !entry.contains(&id) {
                    entry.push(id);
                }
            }
        }
    }
    ids
}

/// The checks of the release of `set` (`tom_specs_model_rules.md` §2.7,
/// checks 1 to 5 and 7). A set without a `PRM` answers no finding.
/// `at_gate`: the defect details are complete at a gate, so a missing part is
/// a finding; before it, an info entry. Sorted by code, then path, field,
/// concerns and message. An error when the release does not read
/// ([`read_spec_release`]).
pub fn release_checks(
    set: &SpecDocumentSet<'_>,
    at_gate: bool,
) -> Result<Vec<SpecReleaseFinding>, String> {
    match read_spec_release(set)? {
        None => Ok(Vec::new()),
        Some(release) => Ok(release_findings(&release, set, at_gate)),
    }
}

/// [`release_checks`] of a release already read from `set`.
pub fn release_findings(
    release: &SpecRelease,
    set: &SpecDocumentSet<'_>,
    at_gate: bool,
) -> Vec<SpecReleaseFinding> {
    let mut c = Checks {
        r: release,
        set,
        at_gate,
        out: Vec::new(),
        declared_ids: None,
    };
    c.references();
    c.categories();
    c.blocked_features();
    c.change_ids();
    c.defects();
    c.delivery();
    sort_release_findings(c.out)
}

/// Sorts `findings` into the order [`release_checks`] answers them (stable).
pub fn sort_release_findings(mut findings: Vec<SpecReleaseFinding>) -> Vec<SpecReleaseFinding> {
    findings.sort_by(|a, b| {
        a.code
            .cmp(&b.code)
            .then_with(|| a.path.cmp(&b.path))
            .then_with(|| {
                a.field
                    .as_deref()
                    .unwrap_or("")
                    .cmp(b.field.as_deref().unwrap_or(""))
            })
            .then_with(|| {
                a.concerns
                    .as_deref()
                    .unwrap_or("")
                    .cmp(b.concerns.as_deref().unwrap_or(""))
            })
            .then_with(|| a.message.cmp(&b.message))
    });
    findings
}

/// The line of a release: its `line`, else `<major>.x` of its version, else
/// `""`.
pub fn release_line_of(release: &SpecReleasePart) -> String {
    if let Some(l) = release.line.as_ref().filter(|l| !l.is_empty()) {
        return l.clone();
    }
    let version = release.version.as_deref().unwrap_or("");
    match version.find('.') {
        Some(dot) if dot > 0 => format!("{}.x", &version[..dot]),
        _ => String::new(),
    }
}

/// The `YYYY-MM-DD` an ISO 8601 date or date-time starts with.
fn date_of(v: Option<&str>) -> Option<&str> {
    let v = v?;
    let b = v.as_bytes();
    let digits =
        |r: std::ops::Range<usize>| r.clone().all(|i| b.get(i).is_some_and(u8::is_ascii_digit));
    (b.len() >= 10 && digits(0..4) && b[4] == b'-' && digits(5..7) && b[7] == b'-' && digits(8..10))
        .then(|| &v[..10])
}

/// Whether the dependency change `d` is available for a release planned for
/// `planned_release`: every todo it filed is completed, or it is due on or
/// before the planned date.
pub fn dependency_change_available(
    d: &SpecDependencyChange,
    planned_release: Option<&str>,
) -> bool {
    if !d.generated.is_empty()
        && d.generated
            .iter()
            .all(|g| g.status.as_deref() == Some("completed"))
    {
        return true;
    }
    let due_text = d.planned_availability.as_deref().or(d.due.as_deref());
    match (date_of(due_text), date_of(planned_release)) {
        (Some(due), Some(planned)) => due <= planned,
        _ => false,
    }
}

/// Check 6 over a product's releases: every version unique in its product
/// (`prmVersion`), every base a released release of the product (`prmBase`),
/// at most one release that is not an emergency in work per line
/// (`prmLineInWork`). In the order given.
pub fn release_line_findings(releases: &[&SpecRelease]) -> Vec<SpecReleaseFinding> {
    let mut out = Vec::new();
    let mut seen: HashMap<String, &SpecRelease> = HashMap::new();
    let mut in_work: HashMap<String, &SpecRelease> = HashMap::new();
    let finding =
        |code, document: &str, path: &str, message: String, field: &str, concerns: &str| {
            SpecReleaseFinding {
                code,
                document: document.to_string(),
                path: path.to_string(),
                message,
                info: false,
                field: Some(field.to_string()),
                concerns: Some(concerns.to_string()),
            }
        };
    for r in releases {
        let rel = &r.release;
        let product = rel.product.as_deref().unwrap_or("");
        if let Some(version) = rel.version.as_deref().filter(|v| !v.is_empty()) {
            let key = format!("{}@{}", product, version);
            match seen.get(&key) {
                Some(other) => out.push(finding(
                    SpecReleaseFindingCode::PrmVersion,
                    &r.prm_name,
                    &rel.path,
                    format!(
                        "version {} of {} is the version of {} too",
                        version, product, other.prm_name
                    ),
                    "version",
                    &other.prm_name,
                )),
                None => {
                    seen.insert(key, r);
                }
            }
        }
        if let Some(base) = rel.base.as_deref().filter(|b| !b.is_empty()) {
            if rel.kind.as_deref() != Some("initial") {
                let found = releases
                    .iter()
                    .find(|o| o.release.product == rel.product && o.release.version == rel.base);
                match found {
                    None => out.push(finding(
                        SpecReleaseFindingCode::PrmBase,
                        &r.prm_name,
                        &rel.path,
                        format!("the base {} is no release of {}", base, product),
                        "base",
                        base,
                    )),
                    Some(f) if f.release.status.as_deref() != Some("released") => {
                        let status = f.release.status.as_deref().unwrap_or("without a status");
                        out.push(finding(
                            SpecReleaseFindingCode::PrmBase,
                            &r.prm_name,
                            &rel.path,
                            format!("the base {} is {}, not released", base, status),
                            "base",
                            &f.prm_name,
                        ));
                    }
                    Some(_) => {}
                }
            }
        }
        if rel.status.as_deref() == Some("inWork") && rel.kind.as_deref() != Some("emergency") {
            let line = release_line_of(rel);
            let key = format!("{}@{}", product, line);
            match in_work.get(&key) {
                Some(other) => out.push(finding(
                    SpecReleaseFindingCode::PrmLineInWork,
                    &r.prm_name,
                    &rel.path,
                    format!(
                        "line {} of {} has {} in work already; one release that is not an \
                         emergency is in work per line",
                        line, product, other.prm_name
                    ),
                    "status",
                    &other.prm_name,
                )),
                None => {
                    in_work.insert(key, r);
                }
            }
        }
    }
    out
}

// --- helpers ------------------------------------------------------------------

const CHANGED_ITEM_STATUSES: [&str; 3] = ["specified", "realized", "delivered"];
const LEFT_ITEM_STATUSES: [&str; 2] = ["dropped", "moved"];
const CODE_ONLY_ROOT_CAUSES: [&str; 2] = ["f1TestNotDerived", "f2TestWrong"];
const FEATURE_REGISTRY: [&str; 1] = ["FPE"];
const REQUIREMENT_REGISTRIES: [&str; 4] = ["FRE", "TERQ", "SECRQ", "ORRQ"];
const STAGE_REGISTRY: [&str; 1] = ["STAGE"];
const DEFERRED_REGISTRY: [&str; 1] = ["DFSCP"];

/// The change item statuses from `specified` on (Dart's
/// `kChangedItemStatuses`).
pub const SPEC_CHANGED_ITEM_STATUSES: [&str; 3] = CHANGED_ITEM_STATUSES;

/// The change item statuses of an item left out of the change set (Dart's
/// `kLeftItemStatuses`).
pub const SPEC_LEFT_ITEM_STATUSES: [&str; 2] = LEFT_ITEM_STATUSES;

/// The registry of the features, by the section id of its class (Dart's
/// `kFeatureRegistry`).
pub const SPEC_FEATURE_REGISTRY: [&str; 1] = FEATURE_REGISTRY;

/// The registries of the requirements (Dart's `kRequirementRegistries`).
pub const SPEC_REQUIREMENT_REGISTRIES: [&str; 4] = REQUIREMENT_REGISTRIES;

/// The registry of the stages (Dart's `kStageRegistry`).
pub const SPEC_STAGE_REGISTRY: [&str; 1] = STAGE_REGISTRY;

/// The deferred scope register of the Blueprint (Dart's
/// `kDeferredRegistry`).
pub const SPEC_DEFERRED_REGISTRY: [&str; 1] = DEFERRED_REGISTRY;
const SHARED_SECTION_REGISTRY: [&str; 1] = ["SHSEC"];

fn in_list(v: &[&str], s: Option<&str>) -> bool {
    s.is_some_and(|s| v.contains(&s))
}

fn is_empty(s: &Option<String>) -> bool {
    s.as_deref().is_none_or(str::is_empty)
}

fn is(s: &Option<String>, v: &str) -> bool {
    s.as_deref() == Some(v)
}

fn one(v: &Option<String>) -> Vec<String> {
    match v {
        Some(s) if !s.is_empty() => vec![s.clone()],
        _ => Vec::new(),
    }
}

fn some(s: &str) -> Option<String> {
    Some(s.to_string())
}

fn trim_check(s: &str) -> &str {
    s.trim_matches([' ', '\t', '\n', '\r'])
}

/// One run of the checks of a release.
struct Checks<'a, 's, 'm> {
    r: &'a SpecRelease,
    set: &'s SpecDocumentSet<'m>,
    at_gate: bool,
    out: Vec<SpecReleaseFinding>,
    declared_ids: Option<HashMap<String, Vec<String>>>,
}

impl<'a, 's, 'm> Checks<'a, 's, 'm> {
    fn add(
        &mut self,
        code: SpecReleaseFindingCode,
        path: &str,
        message: String,
        field: Option<String>,
        concerns: Option<String>,
        info: bool,
    ) {
        self.out.push(SpecReleaseFinding {
            code,
            document: self.r.prm_name.clone(),
            path: path.to_string(),
            message,
            info,
            field,
            concerns,
        });
    }

    fn taken(&self) -> Vec<&'a SpecChangeItem> {
        let r: &'a SpecRelease = self.r;
        r.change_items
            .iter()
            .filter(|i| !in_list(&LEFT_ITEM_STATUSES, i.status.as_deref()))
            .collect()
    }

    fn item_ids(&self) -> HashSet<String> {
        self.r.change_items.iter().map(|i| i.id.clone()).collect()
    }

    /// The set's documents but the `PRM`, in set order.
    fn spec_documents(&self) -> Vec<&'s SpecDocument> {
        let set: &'s SpecDocumentSet<'m> = self.set;
        set.names()
            .iter()
            .filter(|n| **n != self.r.prm_name)
            .filter_map(|n| set.get(n))
            .collect()
    }

    fn declared(&mut self) -> &HashMap<String, Vec<String>> {
        if self.declared_ids.is_none() {
            let docs = self.spec_documents();
            let ids = release_registry_ids(self.set.model, &docs);
            self.declared_ids = Some(ids);
        }
        self.declared_ids.as_ref().expect("declared")
    }

    // --- 1. References ---

    fn registry(
        &mut self,
        blueprint_checked: bool,
        path: &str,
        field: &str,
        ids: &[String],
        registries: &[&str],
        what: &str,
    ) {
        if !blueprint_checked {
            return;
        }
        for id in ids {
            let found = {
                let declared = self.declared();
                registries
                    .iter()
                    .any(|g| declared.get(*g).is_some_and(|v| v.contains(id)))
            };
            if found {
                continue;
            }
            self.add(
                SpecReleaseFindingCode::PrmReference,
                path,
                format!(
                    "{} {} is declared by no entry of {} in the set",
                    what,
                    id,
                    registries.join(", ")
                ),
                some(field),
                some(id),
                false,
            );
        }
    }

    fn item(
        &mut self,
        ids: &HashSet<String>,
        path: &str,
        field: &str,
        id: &Option<String>,
        what: &str,
    ) {
        let Some(id) = id.as_ref().filter(|i| !i.is_empty()) else {
            return;
        };
        if ids.contains(id) {
            return;
        }
        self.add(
            SpecReleaseFindingCode::PrmReference,
            path,
            format!("{} {} is no item of the change set", what, id),
            some(field),
            Some(id.clone()),
            false,
        );
    }

    fn provider(
        &mut self,
        provider_ids: &HashSet<String>,
        path: &str,
        field: &str,
        id: &Option<String>,
    ) {
        let Some(id) = id.as_ref().filter(|i| !i.is_empty()) else {
            return;
        };
        if provider_ids.contains(id) {
            return;
        }
        self.add(
            SpecReleaseFindingCode::PrmReference,
            path,
            format!("provider {} is no provider of the release", id),
            some(field),
            Some(id.clone()),
            false,
        );
    }

    fn version(&mut self, path: &str, field: &str, version: &Option<String>, what: &str) {
        let Some(v) = version.as_ref().filter(|v| !v.is_empty()) else {
            return;
        };
        if is_release_version(v) {
            return;
        }
        self.add(
            SpecReleaseFindingCode::PrmReference,
            path,
            format!(
                "{} \"{}\" is no release version (major.minor.patch)",
                what, v
            ),
            some(field),
            Some(v.clone()),
            false,
        );
    }

    fn needed_by_release(&mut self, at: &str, d: &SpecDependencyChange, product: &Option<String>) {
        const FIELD: &str = "spec.neededBy.release";
        if let (Some(named), Some(product)) = (d.needed_by_product(), product) {
            if named != *product {
                self.add(
                    SpecReleaseFindingCode::PrmReference,
                    at,
                    format!(
                        "the release {} that needs the dependency change is one of {}, not of {}",
                        d.needed_by_release.as_deref().unwrap_or(""),
                        named,
                        product
                    ),
                    some(FIELD),
                    d.needed_by_release.clone(),
                    false,
                );
            }
        }
        self.version(
            at,
            FIELD,
            &d.needed_by_version(),
            "the release that needs it",
        );
    }

    fn interface_ref(&mut self, at: &str, path: &Option<String>) {
        let Some(path) = path.as_ref().filter(|p| !p.is_empty()) else {
            return;
        };
        let root = match path.find('/') {
            Some(slash) => &path[..slash],
            None => path.as_str(),
        };
        let known = self.set.model.roots.iter().any(|x| x.section_id == root);
        let name = if known { self.set.name_of(root) } else { None };
        let field = some("spec.interface");
        if known && name.is_none() {
            self.add(
                SpecReleaseFindingCode::PrmReference,
                at,
                format!(
                    "the interface {} is in a {} document the set does not hold; it is not checked",
                    path, root
                ),
                field,
                Some(path.clone()),
                true,
            );
            return;
        }
        if let Some(name) = &name {
            if self.set.get(name).is_some_and(|d| d.has_values_under(path)) {
                return;
            }
        }
        let message = match &name {
            Some(name) => format!("the interface {} holds nothing in {}", path, name),
            None => format!("the interface {} names no document root of the model", path),
        };
        self.add(
            SpecReleaseFindingCode::PrmReference,
            at,
            message,
            field,
            Some(path.clone()),
            false,
        );
    }

    fn references(&mut self) {
        let r = self.r;
        let rel = &r.release;
        if is(&rel.kind, "initial") {
            if let Some(base) = rel.base.as_ref().filter(|b| !b.is_empty()) {
                self.add(
                    SpecReleaseFindingCode::PrmReference,
                    &rel.path,
                    format!(
                        "the initial development has no base release, but names {}",
                        base
                    ),
                    some("base"),
                    Some(base.clone()),
                    false,
                );
            }
        } else if is_empty(&rel.base) {
            self.add(
                SpecReleaseFindingCode::PrmReference,
                &rel.path,
                "a release that is not the initial development names its base release".to_string(),
                some("base"),
                None,
                false,
            );
        } else {
            self.version(&rel.path, "base", &rel.base, "the base release");
        }
        for t in &rel.taken_in {
            self.version(
                &format!("{}/content", t.path),
                "version",
                &t.version,
                "a release taken in",
            );
        }
        for p in &rel.replays {
            self.version(
                &format!("{}/content", p.path),
                "version",
                &p.version,
                "a replayed release",
            );
        }

        let blueprint_checked = r.blueprint_name.is_some();
        if !blueprint_checked {
            let root_path = match r.change_set_path.find('/') {
                Some(slash) => r.change_set_path[..slash].to_string(),
                None => r.change_set_path.clone(),
            };
            self.add(
                SpecReleaseFindingCode::PrmReference,
                &root_path,
                "the set holds no Solution Blueprint: the references into it (features, \
                 requirements, stages, shared sections) are not checked"
                    .to_string(),
                None,
                None,
                true,
            );
        }

        let ids = self.item_ids();
        let replayed: HashSet<String> = rel
            .replays
            .iter()
            .filter_map(|p| p.version.clone())
            .collect();
        for i in &r.change_items {
            let fp = i.form_path();
            self.registry(
                blueprint_checked,
                &fp,
                "features",
                &i.features,
                &FEATURE_REGISTRY,
                "feature",
            );
            self.registry(
                blueprint_checked,
                &fp,
                "requirements",
                &i.requirements,
                &REQUIREMENT_REGISTRIES,
                "requirement",
            );
            self.registry(
                blueprint_checked,
                &fp,
                "stages",
                &i.stages,
                &STAGE_REGISTRY,
                "stage",
            );
            if let Some(replaces) = i.replaces.as_ref().filter(|s| !s.is_empty()) {
                match SpecChangeItemRef::parse(replaces) {
                    Some(reference) if reference.qualified() => {
                        let v = reference.version.clone().unwrap_or_default();
                        if !replayed.contains(&v) {
                            self.add(
                                SpecReleaseFindingCode::PrmReference,
                                &fp,
                                format!(
                                    "replaces {}, but {} is no release this release replays",
                                    replaces, v
                                ),
                                some("replaces"),
                                Some(replaces.clone()),
                                false,
                            );
                        }
                    }
                    _ => self.add(
                        SpecReleaseFindingCode::PrmReference,
                        &fp,
                        format!(
                            "replaces \"{}\" is no item of a replayed release, <version>:CHI-ITEM-<n>",
                            replaces
                        ),
                        some("replaces"),
                        Some(replaces.clone()),
                        false,
                    ),
                }
            }
            if let Some(d) = &i.defect {
                for g in &d.same_gap_elsewhere {
                    self.item(
                        &ids,
                        &format!("{}/content", g.path),
                        "closedBy",
                        &g.closed_by,
                        "the closing item",
                    );
                }
            }
        }

        let provider_ids: HashSet<String> = r.providers.iter().map(|p| p.id.clone()).collect();
        for s in &r.sync_points {
            self.provider(
                &provider_ids,
                &format!("{}/content", s.path),
                "partnerProduct",
                &s.partner_product,
            );
            if let Some(sp) = &s.shared_sections_path {
                self.registry(
                    blueprint_checked,
                    sp,
                    "refs",
                    &s.shared_sections,
                    &SHARED_SECTION_REGISTRY,
                    "shared section",
                );
            }
        }

        for d in &r.dependency_changes {
            let at = d.address();
            self.provider(&provider_ids, &at, "spec.provider", &d.provider);
            self.interface_ref(&at, &d.interface_path);
            let later = d.needed_by_other_release(rel.version.as_deref());
            if d.needed_by_release.is_some() {
                self.needed_by_release(&at, d, &rel.product);
            }
            // A later release's change items are that release's, not this one's.
            if !later {
                for id in &d.needed_by_change_items {
                    self.item(
                        &ids,
                        &at,
                        "spec.neededBy.changeItems",
                        &Some(id.clone()),
                        "the change item",
                    );
                }
            }
            self.registry(
                blueprint_checked,
                &at,
                "spec.neededBy.features",
                &d.needed_by_features,
                &FEATURE_REGISTRY,
                "feature",
            );
            self.registry(
                blueprint_checked,
                &at,
                "spec.neededBy.stages",
                &d.needed_by_stages,
                &STAGE_REGISTRY,
                "stage",
            );
            self.registry(
                blueprint_checked,
                &at,
                "spec.neededBy.deferred",
                &d.needed_by_deferred,
                &DEFERRED_REGISTRY,
                "deferred item",
            );
            // As Dart interpolates it: a missing product or version reads `null`.
            let own = format!(
                "{}@{}#",
                rel.product.as_deref().unwrap_or("null"),
                rel.version.as_deref().unwrap_or("null")
            );
            for q in &d.change_items {
                if let Some(rest) = q.strip_prefix(&own) {
                    self.item(
                        &ids,
                        &at,
                        "spec.changeItems",
                        &Some(rest.to_string()),
                        "the change item",
                    );
                }
            }
        }

        let dlr = &r.delivery_record;
        self.registry(
            blueprint_checked,
            &dlr.form_path(),
            "stagesDelivered",
            &dlr.stages_delivered,
            &STAGE_REGISTRY,
            "stage",
        );
        for e in &dlr.items {
            self.item(
                &ids,
                &format!("{}/content", e.path),
                "changeItem",
                &e.change_item,
                "the change item",
            );
        }
        for s in &dlr.switched_off {
            self.registry(
                blueprint_checked,
                &format!("{}/content", s.path),
                "feature",
                &one(&s.feature),
                &FEATURE_REGISTRY,
                "feature",
            );
        }
        for f in &dlr.feature_status {
            self.registry(
                blueprint_checked,
                &format!("{}/content", f.path),
                "feature",
                &one(&f.feature),
                &FEATURE_REGISTRY,
                "feature",
            );
        }
    }

    // --- 2. Categories ---

    fn categories(&mut self) {
        let r = self.r;
        let kind = r.release.kind.as_deref();
        let Some(kind) = kind.filter(|k| has_kind(k)) else {
            let message = match kind {
                Some(k) => format!(
                    "the kind \"{}\" is no release kind ({})",
                    k,
                    SPEC_RELEASE_KINDS.join(", ")
                ),
                None => "the release has no kind, so no category can be checked".to_string(),
            };
            self.add(
                SpecReleaseFindingCode::PrmCategory,
                &r.release.path,
                message,
                some("kind"),
                r.release.kind.clone(),
                false,
            );
            return;
        };
        for i in self.taken() {
            let category = i.category.as_deref();
            let Some(category) = category.filter(|c| SPEC_CHANGE_CATEGORIES.contains(c)) else {
                let message = match &i.category {
                    Some(c) => format!(
                        "{} has the category \"{}\", which is none of {}",
                        i.id,
                        c,
                        SPEC_CHANGE_CATEGORIES.join(", ")
                    ),
                    None => format!("{} has no category", i.id),
                };
                self.add(
                    SpecReleaseFindingCode::PrmCategory,
                    &i.form_path(),
                    message,
                    some("category"),
                    i.category.clone(),
                    false,
                );
                continue;
            };
            match release_category_condition(kind, category) {
                None => {
                    let message = if kind == "initial" {
                        format!(
                            "the initial development has no change set; {} ({}) is not taken",
                            i.id, category
                        )
                    } else {
                        let article = if kind == "emergency" { "an" } else { "a" };
                        format!(
                            "{} {} release takes no {} item ({})",
                            article, kind, category, i.id
                        )
                    };
                    self.add(
                        SpecReleaseFindingCode::PrmCategory,
                        &i.form_path(),
                        message,
                        some("category"),
                        i.category.clone(),
                        false,
                    );
                }
                Some("urgent") => self.add(
                    SpecReleaseFindingCode::PrmCategory,
                    &i.form_path(),
                    format!(
                        "an emergency takes {} ({}) only when it is urgent: confirmed by a person \
                         in the planning review",
                        i.id, category
                    ),
                    some("category"),
                    i.category.clone(),
                    true,
                ),
                Some("fixSized") => self.add(
                    SpecReleaseFindingCode::PrmCategory,
                    &i.form_path(),
                    format!(
                        "a patch takes {} ({}) only when it is fix-sized: confirmed by a person in \
                         the planning review",
                        i.id, category
                    ),
                    some("category"),
                    i.category.clone(),
                    true,
                ),
                Some(_) => {}
            }
        }
    }

    // --- 3. Blocked features ---

    fn blocked_features(&mut self) {
        let r = self.r;
        let planned = r.release.planned_release.as_deref();
        for i in self.taken() {
            if !is(&i.category, "cFeature") {
                continue;
            }
            for f in &i.features {
                for d in &r.dependency_changes {
                    if !d.needed_by_features.contains(f) || dependency_change_available(d, planned)
                    {
                        continue;
                    }
                    self.add(
                        SpecReleaseFindingCode::PrmBlockedFeature,
                        &i.form_path(),
                        format!(
                            "feature {} of {} needs {}, which is still unavailable for this release",
                            f, i.id, d.id
                        ),
                        some("features"),
                        Some(d.address()),
                        false,
                    );
                }
            }
        }
    }

    // --- 4. Heading change ids ---

    fn change_ids(&mut self) {
        let r = self.r;
        let ids = self.item_ids();
        let taken_in: HashSet<String> = r
            .release
            .taken_in
            .iter()
            .filter_map(|t| t.version.clone())
            .collect();
        let mut named: HashSet<String> = HashSet::new();
        for name in self.set.names() {
            let Some(d) = self.set.get(&name) else {
                continue;
            };
            for path in d.changes_paths() {
                for text in d.changes(&path).unwrap_or_default() {
                    let Some(reference) = SpecChangeItemRef::parse(&text) else {
                        continue; // changesMalformed, the instance tier's
                    };
                    if !reference.qualified() {
                        named.insert(reference.id.clone());
                        if ids.contains(&reference.id) {
                            continue;
                        }
                        self.add(
                            SpecReleaseFindingCode::PrmUnnamedChange,
                            &r.change_set_path,
                            format!(
                                "the heading change id {} names no item of the change set",
                                reference.id
                            ),
                            None,
                            Some(path.clone()),
                            false,
                        );
                    } else {
                        let version = reference.version.clone().unwrap_or_default();
                        if !taken_in.contains(&version) {
                            self.add(
                                SpecReleaseFindingCode::PrmUnnamedChange,
                                &r.release.path,
                                format!(
                                    "the heading change id {} names release {}, which is not taken in",
                                    reference, version
                                ),
                                some("takenIn"),
                                Some(path.clone()),
                                false,
                            );
                        }
                    }
                }
            }
        }
        for i in &r.change_items {
            if !in_list(&CHANGED_ITEM_STATUSES, i.status.as_deref()) || named.contains(&i.id) {
                continue;
            }
            if is(&i.category, "fDefect")
                && i.defect
                    .as_ref()
                    .is_some_and(|d| in_list(&CODE_ONLY_ROOT_CAUSES, d.root_cause.as_deref()))
            {
                continue;
            }
            self.add(
                SpecReleaseFindingCode::PrmUnchangedItem,
                &i.path,
                format!(
                    "{} is {} but no heading names it among its change ids",
                    i.id,
                    i.status.as_deref().unwrap_or("")
                ),
                None,
                None,
                false,
            );
        }
    }

    // --- 5. Defect details ---

    fn missing(&mut self, i: &SpecChangeItem, at: &str, field: &str, what: &str) {
        let suffix = if self.at_gate {
            ""
        } else {
            " yet (a gate requires it)"
        };
        let info = !self.at_gate;
        self.add(
            SpecReleaseFindingCode::PrmDefectDetail,
            at,
            format!("{} has no {}{}", i.id, what, suffix),
            some(field),
            None,
            info,
        );
    }

    fn defects(&mut self) {
        let r = self.r;
        for i in self.taken() {
            if !is(&i.category, "fDefect") {
                continue;
            }
            let d = i.defect.as_ref();
            let at = d.map_or_else(|| format!("{}/defectDetail", i.path), |d| d.path.clone());
            if d.is_none_or(|d| is_empty(&d.root_cause)) {
                self.missing(i, &at, "rootCause", "root cause");
            }
            if d.is_none_or(|d| d.clarifications.is_empty()) {
                self.missing(i, &at, "clarifications", "clarification");
            }
            if d.is_none_or(|d| d.regression_tests.is_empty()) {
                self.missing(i, &at, "regressionTests", "regression test");
            }
            let (mut red, mut green) = (false, false);
            if let Some(d) = d {
                for e in &d.evidence {
                    red = red || (is(&e.side, "base") && is(&e.result, "fail"));
                    green = green || (is(&e.side, "release") && is(&e.result, "pass"));
                }
            }
            if !red {
                self.missing(
                    i,
                    &at,
                    "evidence",
                    "red run on the base (a base run that fails)",
                );
            }
            if !green {
                self.missing(
                    i,
                    &at,
                    "evidence",
                    "green run on the release (a release run that passes)",
                );
            }
            if d.is_none_or(|d| is_empty(&d.escape_note)) {
                self.missing(i, &at, "escapeNote", "escape note");
            }
        }

        let Some(version) = r.release.version.as_ref().filter(|v| !v.is_empty()) else {
            return;
        };
        let mut found: Vec<(String, String)> = Vec::new();
        for d in self.spec_documents() {
            for path in d.form_paths() {
                let Some(raw) = d.form_field(&path, "origin") else {
                    continue;
                };
                let origin = trim_check(raw);
                if !origin.is_empty() {
                    found.push((path, origin.to_string()));
                }
            }
        }
        for (path, origin) in found {
            let Some(reference) = SpecChangeItemRef::parse(&origin) else {
                continue;
            };
            if reference.version.as_ref() != Some(version) {
                continue;
            }
            let it = r.item(&reference.id);
            if it.is_some_and(|it| is(&it.category, "fDefect")) {
                continue;
            }
            let message = match it {
                Some(_) => format!(
                    "the clarification origin {} names {}, which is no category F item",
                    origin, reference.id
                ),
                None => format!(
                    "the clarification origin {} names no item of the change set",
                    origin
                ),
            };
            self.add(
                SpecReleaseFindingCode::PrmClarificationOrigin,
                &r.change_set_path,
                message,
                some("origin"),
                Some(path),
                false,
            );
        }
    }

    // --- 7. Delivery ---

    fn delivery(&mut self) {
        let r = self.r;
        let dlr = &r.delivery_record;
        for e in &dlr.items {
            if e.delivered != Some(true) {
                continue;
            }
            for (name, value) in e.conditions() {
                if value == Some(true) {
                    continue;
                }
                let state = if value.is_some() {
                    "is false"
                } else {
                    "is not recorded"
                };
                let who = e.change_item.clone().unwrap_or_else(|| e.id.clone());
                self.add(
                    SpecReleaseFindingCode::PrmDelivery,
                    &format!("{}/content", e.path),
                    format!("{} is recorded delivered, but {} {}", who, name, state),
                    some(name),
                    e.change_item.clone(),
                    false,
                );
            }
        }
        for i in &r.change_items {
            if !is(&i.status, "delivered") {
                continue;
            }
            let entry = dlr
                .items
                .iter()
                .find(|x| x.change_item.as_deref() == Some(i.id.as_str()));
            match entry {
                None => self.add(
                    SpecReleaseFindingCode::PrmDelivery,
                    &i.form_path(),
                    format!(
                        "{} is delivered, but the delivery record holds no entry for it",
                        i.id
                    ),
                    some("status"),
                    None,
                    false,
                ),
                Some(entry) if entry.delivered != Some(true) => self.add(
                    SpecReleaseFindingCode::PrmDelivery,
                    &i.form_path(),
                    format!(
                        "{} is delivered, but its delivery record entry says it is not",
                        i.id
                    ),
                    some("status"),
                    Some(entry.path.clone()),
                    false,
                ),
                Some(_) => {}
            }
        }
        if is(&r.release.status, "released") {
            if !dlr.present {
                self.add(
                    SpecReleaseFindingCode::PrmDelivery,
                    &dlr.path,
                    "the release is released, but has no delivery record".to_string(),
                    None,
                    None,
                    false,
                );
            }
            if is_empty(&dlr.change_report) {
                self.add(
                    SpecReleaseFindingCode::PrmDelivery,
                    &dlr.form_path(),
                    "the release is released, but its delivery record names no release change \
                     report"
                        .to_string(),
                    some("changeReport"),
                    None,
                    false,
                );
            }
        }
    }
}
