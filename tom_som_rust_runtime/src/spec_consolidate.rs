//! `spec_consolidate` — the consolidation of a major
//! (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ): what its released
//! releases delivered, read from their release documents' delivery records
//! (`DLR`), the one place delivery is recorded. A port of the Dart reference
//! `release/spec_consolidate.dart`.
//!
//! [`consolidate`] is pure: it takes the releases as read ([`SpecRelease`],
//! each with the set holding its release's Blueprint copy) and answers a
//! [`SpecConsolidation`]. Finding the folders and writing the report are the
//! caller's (`tomspecs :spec-consolidate`).

use std::collections::HashMap;

use crate::json::Json;
use crate::spec_document_set::SpecDocumentSet;
use crate::spec_release::{SpecChangeItem, SpecChangeItemRef, SpecRelease};
use crate::spec_release_checks::{
    release_registry_ids, SPEC_FEATURE_REGISTRY, SPEC_REQUIREMENT_REGISTRIES, SPEC_STAGE_REGISTRY,
};
use crate::spec_release_folder::{
    compare_release_versions, SPEC_FINISHED_DEPENDENCY_CHANGE_STATUSES,
};

/// Why a consolidation reports a release or an item, in the order findings
/// are sorted.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub enum SpecConsolidationFindingCode {
    /// A delivery record names an item delivered while its release is not
    /// `released`.
    DeliveredWithoutRelease,
    /// One feature or change item delivered by two releases of one line, a
    /// replay excepted.
    DeliveredTwice,
    /// A release given whose `PRM` is not `released`: its content left out.
    NotReleased,
    /// A release whose base is neither among the releases given nor the
    /// major's first release.
    BaseMissing,
}

impl SpecConsolidationFindingCode {
    /// The code's name as the corpus writes it.
    pub fn name(self) -> &'static str {
        match self {
            SpecConsolidationFindingCode::DeliveredWithoutRelease => "deliveredWithoutRelease",
            SpecConsolidationFindingCode::DeliveredTwice => "deliveredTwice",
            SpecConsolidationFindingCode::NotReleased => "notReleased",
            SpecConsolidationFindingCode::BaseMissing => "baseMissing",
        }
    }
}

/// One finding of a consolidation.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecConsolidationFinding {
    /// Why.
    pub code: SpecConsolidationFindingCode,
    /// The release it concerns (`<product>@<version>`).
    pub release: String,
    /// Its release document's name.
    pub document: String,
    /// What it concerns: an item, a feature, a version.
    pub concerns: Option<String>,
    /// In words.
    pub message: String,
}

impl SpecConsolidationFinding {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("code".into(), Json::Str(self.code.name().into())),
            ("release".into(), Json::Str(self.release.clone())),
            ("document".into(), Json::Str(self.document.clone())),
            ("concerns".into(), opt(&self.concerns)),
            ("message".into(), Json::Str(self.message.clone())),
        ])
    }
}

/// What delivered one feature, requirement or stage.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecConsolidatedEntry {
    /// Its id (`FPE-ITEM-1`, `FRE-REQU-2`, `STAGE-STAG-1`).
    pub id: String,
    /// The version of the release that delivered it first, or `None`.
    pub delivered_by: Option<String>,
    /// Every release that delivered it, in version order.
    pub delivered_in: Vec<String>,
    /// The releases that switched it off (features only), in version order.
    pub switched_off_in: Vec<String>,
    /// Whether the major plans it.
    pub planned: bool,
}

impl SpecConsolidatedEntry {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("id".into(), Json::Str(self.id.clone())),
            ("deliveredBy".into(), opt(&self.delivered_by)),
            ("deliveredIn".into(), strs(&self.delivered_in)),
            ("switchedOffIn".into(), strs(&self.switched_off_in)),
            ("planned".into(), Json::Bool(self.planned)),
        ])
    }
}

/// One change item of the major: `<version>:CHI-ITEM-<n>`, at its original
/// release.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecConsolidatedItem {
    /// `<version>:CHI-ITEM-<n>`.
    pub item: String,
    /// The version of the release whose change set holds it.
    pub release: String,
    /// Its title as that change set holds it.
    pub title: Option<String>,
    /// Its status as that change set holds it.
    pub status: Option<String>,
    /// Whether a delivery record says it was delivered.
    pub delivered: bool,
    /// The releases that delivered it, in version order.
    pub delivered_in: Vec<String>,
    /// The lines (`<major>.<minor>`) it was delivered on.
    pub lines: Vec<String>,
    /// The items replaying it, in version order.
    pub replayed_by: Vec<String>,
    /// The item it replays, for a replay.
    pub replaces: Option<String>,
}

impl SpecConsolidatedItem {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("item".into(), Json::Str(self.item.clone())),
            ("release".into(), Json::Str(self.release.clone())),
            ("title".into(), opt(&self.title)),
            ("status".into(), opt(&self.status)),
            ("replaces".into(), opt(&self.replaces)),
            ("delivered".into(), Json::Bool(self.delivered)),
            ("deliveredIn".into(), strs(&self.delivered_in)),
            ("lines".into(), strs(&self.lines)),
            ("replayedBy".into(), strs(&self.replayed_by)),
        ])
    }
}

/// What a major planned and did not deliver.
#[derive(Debug, Clone, PartialEq, Default)]
pub struct SpecNotDelivered {
    /// Change items `taken` or later whose delivery record does not say
    /// delivered: `{item, title, status, recorded}`.
    pub items: Vec<Json>,
    /// Features switched off and delivered by no release: `{feature,
    /// release, dependency}`.
    pub switched_off: Vec<Json>,
    /// Stages planned and delivered by no release.
    pub stages: Vec<String>,
}

impl SpecNotDelivered {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("items".into(), Json::Array(self.items.clone())),
            ("switchedOff".into(), Json::Array(self.switched_off.clone())),
            ("stages".into(), strs(&self.stages)),
        ])
    }
}

/// What [`consolidate`] answers.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecConsolidation {
    /// The product.
    pub product: Option<String>,
    /// The major, from the released releases' versions; `None` when none
    /// was released.
    pub major: Option<i64>,
    /// The released releases consolidated, in version order.
    pub releases: Vec<String>,
    /// The releases left out (not released), by their document's name.
    pub left_out: Vec<String>,
    /// Per feature: what delivered it.
    pub features: Vec<SpecConsolidatedEntry>,
    /// Per requirement: what delivered it.
    pub requirements: Vec<SpecConsolidatedEntry>,
    /// Per stage: what delivered it.
    pub stages: Vec<SpecConsolidatedEntry>,
    /// Per change item of the releases, at its original release.
    pub items: Vec<SpecConsolidatedItem>,
    /// What was planned and not delivered.
    pub not_delivered: SpecNotDelivered,
    /// The dependency changes open in the newest released `PRM`: `{release,
    /// id, title, status, provider}`.
    pub open_dependency_changes: Vec<Json>,
    /// The findings, by code, release and what they concern.
    pub findings: Vec<SpecConsolidationFinding>,
}

impl SpecConsolidation {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        let entries =
            |v: &[SpecConsolidatedEntry]| Json::Array(v.iter().map(|e| e.to_json()).collect());
        Json::Object(vec![
            ("product".into(), opt(&self.product)),
            (
                "major".into(),
                self.major.map(Json::Int).unwrap_or(Json::Null),
            ),
            ("releases".into(), strs(&self.releases)),
            ("leftOut".into(), strs(&self.left_out)),
            ("features".into(), entries(&self.features)),
            ("requirements".into(), entries(&self.requirements)),
            ("stages".into(), entries(&self.stages)),
            (
                "items".into(),
                Json::Array(self.items.iter().map(|i| i.to_json()).collect()),
            ),
            ("notDelivered".into(), self.not_delivered.to_json()),
            (
                "openDependencyChanges".into(),
                Json::Array(self.open_dependency_changes.clone()),
            ),
            (
                "findings".into(),
                Json::Array(self.findings.iter().map(|f| f.to_json()).collect()),
            ),
        ])
    }
}

/// The change item statuses from `taken` on: the item was planned into the
/// release's work.
pub const SPEC_TAKEN_ITEM_STATUSES: [&str; 4] = ["taken", "specified", "realized", "delivered"];

/// The line of `version`: `<major>.<minor>`, or `None` for no version.
pub fn release_minor_line(version: Option<&str>) -> Option<String> {
    let v = version?;
    let mut parts = v.splitn(3, '.');
    let major = parts.next()?;
    let minor = parts.next()?;
    parts.next()?;
    let digits = |s: &str| !s.is_empty() && s.bytes().all(|c| c.is_ascii_digit());
    (digits(major) && digits(minor)).then(|| format!("{}.{}", major, minor))
}

fn major_of(version: Option<&str>) -> Option<i64> {
    let v = version?;
    let dot = v.find('.')?;
    let m = &v[..dot];
    if m.is_empty() || !m.bytes().all(|c| c.is_ascii_digit()) {
        return None;
    }
    m.parse().ok()
}

fn opt(v: &Option<String>) -> Json {
    v.clone().map(Json::Str).unwrap_or(Json::Null)
}

fn strs(v: &[String]) -> Json {
    Json::Array(v.iter().map(|s| Json::Str(s.clone())).collect())
}

fn push_new(into: &mut Vec<String>, v: &str) {
    if !into.iter().any(|x| x == v) {
        into.push(v.to_string());
    }
}

struct Item<'r> {
    key: String,
    release: String,
    title: Option<String>,
    status: Option<String>,
    replaces: Option<String>,
    own: Option<&'r SpecChangeItem>,
    delivering: Vec<String>,
    via_replay: Vec<String>,
    replayed_by: Vec<String>,
}

/// The items by key, in the order first named.
struct Items<'r> {
    order: Vec<String>,
    by_key: HashMap<String, Item<'r>>,
}

impl<'r> Items<'r> {
    fn item(&mut self, key: &str) -> &mut Item<'r> {
        if !self.by_key.contains_key(key) {
            self.order.push(key.to_string());
            self.by_key.insert(
                key.to_string(),
                Item {
                    key: key.to_string(),
                    release: key.split(':').next().unwrap_or("").to_string(),
                    title: None,
                    status: None,
                    replaces: None,
                    own: None,
                    delivering: Vec::new(),
                    via_replay: Vec::new(),
                    replayed_by: Vec::new(),
                },
            );
        }
        self.by_key.get_mut(key).unwrap()
    }
}

/// What the released releases among `releases` — the releases of one major,
/// each read from the set holding its `PRM` and its release's Blueprint copy
/// — delivered (`tom_specs_release_cycles.md` §RCY-PRM-DLV): per feature,
/// requirement and stage the release that delivered it first and every one
/// that did; per change item, at its original release, its status, whether
/// it was delivered and the releases and lines it was delivered on; what was
/// planned and not delivered; the dependency changes open in the newest
/// released `PRM`; and the findings `deliveredWithoutRelease`,
/// `deliveredTwice`, `notReleased`, `baseMissing`.
pub fn consolidate(releases: &[(&SpecRelease, &SpecDocumentSet<'_>)]) -> SpecConsolidation {
    use SpecConsolidationFindingCode as C;
    let mut findings: Vec<SpecConsolidationFinding> = Vec::new();
    let mut released: Vec<(&SpecRelease, &SpecDocumentSet<'_>)> = Vec::new();
    let mut left_out: Vec<String> = Vec::new();
    let finding = |code, r: &SpecRelease, message: String, concerns: Option<String>| {
        SpecConsolidationFinding {
            code,
            release: r.label(),
            document: r.prm_name.clone(),
            concerns,
            message,
        }
    };
    for (r, set) in releases {
        if r.release.status.as_deref() == Some("released") {
            released.push((r, set));
            continue;
        }
        left_out.push(r.prm_name.clone());
        findings.push(finding(
            C::NotReleased,
            r,
            format!(
                "{} is {}, not released: its content is left out",
                r.label(),
                r.release.status.as_deref().unwrap_or("without a status")
            ),
            r.release.version.clone(),
        ));
        for d in &r.delivery_record.items {
            if d.delivered != Some(true) {
                continue;
            }
            let what = d.change_item.clone().unwrap_or_else(|| d.id.clone());
            findings.push(finding(
                C::DeliveredWithoutRelease,
                r,
                format!(
                    "the delivery record of {} names {} delivered, but the release is not \
                     released",
                    r.label(),
                    what
                ),
                Some(what.clone()),
            ));
        }
    }
    released.sort_by(|a, b| {
        compare_release_versions(
            a.0.release.version.as_deref().unwrap_or(""),
            b.0.release.version.as_deref().unwrap_or(""),
        )
        .cmp(&0)
    });
    let version_of = |r: &SpecRelease| r.release.version.clone().unwrap_or_default();
    let versions: Vec<String> = released.iter().map(|(r, _)| version_of(r)).collect();
    let all_versions: Vec<Option<String>> = releases
        .iter()
        .map(|(r, _)| r.release.version.clone())
        .collect();

    // baseMissing: every release after the major's first needs its base.
    for (r, _) in released.iter().skip(1) {
        let base = r.release.base.clone();
        if let Some(b) = base.as_deref().filter(|b| !b.is_empty()) {
            if all_versions.iter().any(|v| v.as_deref() == Some(b)) {
                continue;
            }
        }
        findings.push(finding(
            C::BaseMissing,
            r,
            format!(
                "the base {} of {} is not among the releases given, and {} is not the major's \
                 first",
                match base.as_deref() {
                    None | Some("") => "(none)",
                    Some(b) => b,
                },
                r.label(),
                r.label()
            ),
            base.clone(),
        ));
    }

    // The change items, at their original release.
    let mut items = Items {
        order: Vec::new(),
        by_key: HashMap::new(),
    };
    for (r, _) in &released {
        let v = version_of(r);
        for i in &r.change_items {
            let key = format!("{}:{}", v, i.id);
            let rep = SpecChangeItemRef::parse(i.replaces.as_deref().unwrap_or(""))
                .filter(|rep| rep.version.is_some());
            {
                let it = items.item(&key);
                it.title = i.title.clone();
                it.status = i.status.clone();
                it.own = Some(i);
                if let Some(rep) = &rep {
                    it.replaces = Some(rep.to_string());
                }
            }
            if let Some(rep) = rep {
                let rk = rep.to_string();
                push_new(&mut items.item(&rk).replayed_by, &key);
            }
        }
    }
    // Deliveries: (item key, delivering version, via a replay).
    let mut deliveries: Vec<(String, String, bool)> = Vec::new();
    for (r, _) in &released {
        let v = version_of(r);
        for d in &r.delivery_record.items {
            if d.delivered != Some(true) {
                continue;
            }
            let Some(rf) = SpecChangeItemRef::parse(d.change_item.as_deref().unwrap_or("")) else {
                continue;
            };
            let key = match &rf.version {
                None => format!("{}:{}", v, rf.id),
                Some(_) => rf.to_string(),
            };
            let it = items.item(&key);
            if let Some(rv) = &rf.version {
                if it.delivering.contains(rv)
                    && release_minor_line(Some(rv)) != release_minor_line(Some(&v))
                {
                    continue;
                }
            }
            push_new(&mut it.delivering, &v);
            let replaces = it.replaces.clone();
            deliveries.push((key, v.clone(), replaces.is_some()));
            if let Some(rep) = replaces {
                let target = items.item(&rep);
                push_new(&mut target.delivering, &v);
                push_new(&mut target.via_replay, &v);
            }
        }
    }
    let by_version = |version: &str| -> &SpecRelease {
        released
            .iter()
            .find(|(x, _)| x.release.version.as_deref() == Some(version))
            .map(|(x, _)| *x)
            .expect("a released release")
    };
    // deliveredTwice for items: two releases of one line, a replay excepted.
    for key in &items.order {
        let it = &items.by_key[key];
        let mut by_line: Vec<(String, Vec<String>)> = Vec::new();
        for v in &it.delivering {
            if it.via_replay.contains(v) {
                continue;
            }
            let line = release_minor_line(Some(v)).unwrap_or_else(|| v.clone());
            match by_line.iter_mut().find(|(l, _)| *l == line) {
                Some((_, vs)) => vs.push(v.clone()),
                None => by_line.push((line, vec![v.clone()])),
            }
        }
        for (line, vs) in &by_line {
            if vs.len() < 2 {
                continue;
            }
            let r = by_version(&vs[1]);
            findings.push(finding(
                C::DeliveredTwice,
                r,
                format!(
                    "{} is delivered by {}, two releases of line {}",
                    it.key,
                    vs.join(" and "),
                    line
                ),
                Some(it.key.clone()),
            ));
        }
    }

    // Features, requirements, stages.
    let newest = released.last().copied();
    let declared: HashMap<String, Vec<String>> = match newest {
        Some((r, set)) => match r.blueprint(set) {
            Some(bp) => release_registry_ids(set.model, &[bp]),
            None => HashMap::new(),
        },
        None => HashMap::new(),
    };
    let declared_of = |registries: &[&str]| -> Vec<String> {
        registries
            .iter()
            .flat_map(|g| declared.get(*g).cloned().unwrap_or_default())
            .collect()
    };
    let mut feature_ids = declared_of(&SPEC_FEATURE_REGISTRY);
    let mut requirement_ids = declared_of(&SPEC_REQUIREMENT_REGISTRIES);
    let mut stage_ids = declared_of(&SPEC_STAGE_REGISTRY);
    for (r, _) in &released {
        for i in &r.change_items {
            for f in &i.features {
                push_new(&mut feature_ids, f);
            }
            for q in &i.requirements {
                push_new(&mut requirement_ids, q);
            }
            for s in &i.stages {
                push_new(&mut stage_ids, s);
            }
        }
    }

    // Per release: what it delivered, and whether only through replays.
    let mut feature_by: Vec<(String, Vec<(String, bool)>)> = Vec::new();
    let mut requirement_by: HashMap<String, Vec<String>> = HashMap::new();
    let mut stage_by: HashMap<String, Vec<String>> = HashMap::new();
    let mut switched_off: HashMap<String, Vec<(usize, usize)>> = HashMap::new();
    for (ri, (r, _)) in released.iter().enumerate() {
        let v = version_of(r);
        let off: Vec<&str> = r
            .delivery_record
            .switched_off
            .iter()
            .filter_map(|s| s.feature.as_deref())
            .collect();
        for (si, s) in r.delivery_record.switched_off.iter().enumerate() {
            if let Some(f) = &s.feature {
                switched_off.entry(f.clone()).or_default().push((ri, si));
            }
        }
        let mut feature = |f: &str, replay: bool| {
            if off.contains(&f) {
                return;
            }
            let by = match feature_by.iter_mut().position(|(k, _)| k == f) {
                Some(p) => &mut feature_by[p].1,
                None => {
                    feature_by.push((f.to_string(), Vec::new()));
                    &mut feature_by.last_mut().unwrap().1
                }
            };
            match by.iter_mut().find(|(k, _)| *k == v) {
                Some(slot) => slot.1 = slot.1 && replay,
                None => by.push((v.clone(), replay)),
            }
        };
        for (key, dv, replay) in &deliveries {
            if *dv != v {
                continue;
            }
            let Some(own) = items.by_key.get(key).and_then(|i| i.own) else {
                continue;
            };
            for f in &own.features {
                feature(f, *replay);
            }
            for q in &own.requirements {
                push_new(requirement_by.entry(q.clone()).or_default(), &v);
            }
        }
        for s in &r.delivery_record.feature_status {
            if let (Some(f), Some("Delivered")) = (&s.feature, s.status.as_deref()) {
                feature(f, false);
            }
        }
        for s in &r.delivery_record.stages_delivered {
            push_new(stage_by.entry(s.clone()).or_default(), &v);
        }
    }
    // deliveredTwice for features.
    for (f, by) in &feature_by {
        let mut by_line: Vec<(String, Vec<String>)> = Vec::new();
        for v in &versions {
            match by.iter().find(|(k, _)| k == v) {
                Some((_, false)) => {}
                _ => continue,
            }
            let line = release_minor_line(Some(v)).unwrap_or_else(|| v.clone());
            match by_line.iter_mut().find(|(l, _)| *l == line) {
                Some((_, vs)) => vs.push(v.clone()),
                None => by_line.push((line, vec![v.clone()])),
            }
        }
        for (line, vs) in &by_line {
            if vs.len() < 2 {
                continue;
            }
            let r = by_version(&vs[1]);
            findings.push(finding(
                C::DeliveredTwice,
                r,
                format!(
                    "feature {} is delivered by {}, two releases of line {}",
                    f,
                    vs.join(" and "),
                    line
                ),
                Some(f.clone()),
            ));
        }
    }

    let ordered = |vs: &[String]| -> Vec<String> {
        versions
            .iter()
            .filter(|v| vs.contains(v))
            .cloned()
            .collect()
    };
    let feature_decl = declared_of(&SPEC_FEATURE_REGISTRY);
    let features: Vec<SpecConsolidatedEntry> = feature_ids
        .iter()
        .map(|f| {
            let delivered: Vec<String> = feature_by
                .iter()
                .find(|(k, _)| k == f)
                .map(|(_, by)| by.iter().map(|(v, _)| v.clone()).collect())
                .unwrap_or_default();
            let ins = ordered(&delivered);
            let off_in: Vec<String> = released
                .iter()
                .filter(|(r, _)| {
                    r.delivery_record
                        .switched_off
                        .iter()
                        .any(|s| s.feature.as_deref() == Some(f.as_str()))
                })
                .map(|(r, _)| version_of(r))
                .collect();
            SpecConsolidatedEntry {
                id: f.clone(),
                delivered_by: ins.first().cloned(),
                delivered_in: ins.clone(),
                switched_off_in: ordered(&off_in),
                planned: feature_decl.contains(f)
                    || released
                        .iter()
                        .any(|(r, _)| r.change_items.iter().any(|i| i.features.contains(f))),
            }
        })
        .collect();
    let requirements: Vec<SpecConsolidatedEntry> = requirement_ids
        .iter()
        .map(|q| {
            let ins = ordered(requirement_by.get(q).map(Vec::as_slice).unwrap_or(&[]));
            SpecConsolidatedEntry {
                id: q.clone(),
                delivered_by: ins.first().cloned(),
                delivered_in: ins,
                switched_off_in: Vec::new(),
                planned: true,
            }
        })
        .collect();
    for (r, _) in &released {
        for s in &r.delivery_record.stages_delivered {
            push_new(&mut stage_ids, s);
        }
    }
    let mut stage_planned = declared_of(&SPEC_STAGE_REGISTRY);
    for (r, _) in &released {
        for i in &r.change_items {
            for s in &i.stages {
                push_new(&mut stage_planned, s);
            }
        }
    }
    let stages: Vec<SpecConsolidatedEntry> = stage_ids
        .iter()
        .map(|s| {
            let ins = ordered(stage_by.get(s).map(Vec::as_slice).unwrap_or(&[]));
            SpecConsolidatedEntry {
                id: s.clone(),
                delivered_by: ins.first().cloned(),
                delivered_in: ins,
                switched_off_in: Vec::new(),
                planned: stage_planned.contains(s),
            }
        })
        .collect();

    // The items, in release order then by their order in the change set.
    let mut keys = items.order.clone();
    keys.sort_by(|a, b| {
        let va = a.split(':').next().unwrap_or("");
        let vb = b.split(':').next().unwrap_or("");
        compare_release_versions(va, vb)
            .cmp(&0)
            .then_with(|| item_number(a).cmp(&item_number(b)))
    });
    let mut item_list = Vec::new();
    for k in &keys {
        let it = &items.by_key[k];
        let mut ins: Vec<String> = versions
            .iter()
            .filter(|v| it.delivering.contains(v))
            .cloned()
            .collect();
        for v in &it.delivering {
            if !versions.contains(v) {
                ins.push(v.clone());
            }
        }
        let mut lines = Vec::new();
        for v in &ins {
            if let Some(l) = release_minor_line(Some(v)) {
                push_new(&mut lines, &l);
            }
        }
        let mut replayed_by = it.replayed_by.clone();
        replayed_by.sort_by(|a, b| {
            compare_release_versions(
                a.split(':').next().unwrap_or(""),
                b.split(':').next().unwrap_or(""),
            )
            .cmp(&0)
        });
        item_list.push(SpecConsolidatedItem {
            item: k.clone(),
            release: it.release.clone(),
            title: it.title.clone(),
            status: it.status.clone(),
            replaces: it.replaces.clone(),
            delivered: !ins.is_empty(),
            delivered_in: ins,
            lines,
            replayed_by,
        });
    }

    // What was planned and not delivered.
    let mut not_items = Vec::new();
    for (r, _) in &released {
        let v = version_of(r);
        for i in &r.change_items {
            if !i
                .status
                .as_deref()
                .is_some_and(|s| SPEC_TAKEN_ITEM_STATUSES.contains(&s))
            {
                continue;
            }
            let key = format!("{}:{}", v, i.id);
            if items.by_key[&key].delivering.contains(&v) {
                continue;
            }
            let recorded = r.delivery_record.items.iter().any(|d| {
                d.change_item.as_deref() == Some(i.id.as_str())
                    || d.change_item.as_deref() == Some(key.as_str())
            });
            not_items.push(Json::Object(vec![
                ("item".into(), Json::Str(key)),
                ("title".into(), opt(&i.title)),
                ("status".into(), opt(&i.status)),
                ("recorded".into(), Json::Bool(recorded)),
            ]));
        }
    }
    let mut not_switched = Vec::new();
    for e in &features {
        if e.delivered_by.is_some() {
            continue;
        }
        for (ri, si) in switched_off.get(&e.id).cloned().unwrap_or_default() {
            let r = released[ri].0;
            let s = &r.delivery_record.switched_off[si];
            not_switched.push(Json::Object(vec![
                ("feature".into(), Json::Str(e.id.clone())),
                ("release".into(), opt(&r.release.version)),
                ("dependency".into(), opt(&s.dependency)),
            ]));
        }
    }
    let not_stages: Vec<String> = stages
        .iter()
        .filter(|e| e.planned && e.delivered_by.is_none())
        .map(|e| e.id.clone())
        .collect();

    let mut open = Vec::new();
    if let Some((n, _)) = newest {
        for d in &n.dependency_changes {
            if d.status
                .as_deref()
                .is_some_and(|s| SPEC_FINISHED_DEPENDENCY_CHANGE_STATUSES.contains(&s))
            {
                continue;
            }
            open.push(Json::Object(vec![
                ("release".into(), opt(&n.release.version)),
                ("id".into(), Json::Str(d.id.clone())),
                ("title".into(), opt(&d.title)),
                ("status".into(), opt(&d.status)),
                ("provider".into(), opt(&d.provider)),
            ]));
        }
    }

    findings.sort_by(|a, b| {
        a.code
            .cmp(&b.code)
            .then_with(|| a.release.cmp(&b.release))
            .then_with(|| {
                a.concerns
                    .as_deref()
                    .unwrap_or("")
                    .cmp(b.concerns.as_deref().unwrap_or(""))
            })
    });
    let product = match released.first() {
        Some((r, _)) => r.release.product.clone(),
        None => releases
            .first()
            .and_then(|(r, _)| r.release.product.clone()),
    };
    SpecConsolidation {
        product,
        major: major_of(versions.first().map(String::as_str)),
        releases: versions.clone(),
        left_out,
        features,
        requirements,
        stages,
        items: item_list,
        not_delivered: SpecNotDelivered {
            items: not_items,
            switched_off: not_switched,
            stages: not_stages,
        },
        open_dependency_changes: open,
        findings,
    }
}

fn item_number(key: &str) -> i64 {
    let digits: String = key
        .chars()
        .rev()
        .take_while(|c| c.is_ascii_digit())
        .collect::<Vec<_>>()
        .into_iter()
        .rev()
        .collect();
    digits.parse().unwrap_or(0)
}
