//! The cross-product check over shared sections (`tom_specs_model_rules.md`
//! §9.7.1, `tom_specs_release_cycles.md` §RCY-SYN-CHK) — the port of the
//! Dart reference's `spec_sync_check.dart`: two products that share an
//! interface each hold it in their own specification, declared one interface
//! by an entry of each side's shared sections register (`SHSEC`).
//!
//! [`sync_check`] is pure: it takes both sides' document sets and the agreed
//! versions as data and answers one verdict per shared section. Reading the
//! release folders and the agreed extracts, and writing the agreed versions,
//! are the caller's (`tomspecs :spec-sync-check`, `:spec-sync-agree`).

use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};

use crate::json::Json;
use crate::spec_document::SpecDocument;
use crate::spec_document_set::SpecDocumentSet;
use crate::spec_model::SpecModel;
use crate::spec_paths::{spec_path_segments, split_list_item_segment};
use crate::spec_reflection::SpecReflection;
use crate::spec_section_id::effective_list_item_section_id;
use crate::spec_version_compare::{spec_compare_view_text, SpecCompareView};

/// The verdict on one shared section.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecSyncVerdict {
    /// Both copies agree with the agreed version (under `subset`: our copy
    /// is contained in the partner's).
    Equal,
    /// Only our copy differs from the agreed version: the partner follows.
    ChangedHere,
    /// Only the partner's copy differs from the agreed version: we follow.
    ChangedThere,
    /// Both copies differ from the agreed version, and differently; without
    /// an agreed version, the two copies differ.
    Conflict,
    /// Declared on one side only, not paired, or a path that holds nothing.
    OneSided,
    /// The comparable values agree, but a place exists in one side's model
    /// version only.
    NotComparable,
    /// The partner's document set was not given or not readable.
    PartnerUnavailable,
}

impl SpecSyncVerdict {
    /// Every verdict, in order.
    pub const ALL: [SpecSyncVerdict; 7] = [
        SpecSyncVerdict::Equal,
        SpecSyncVerdict::ChangedHere,
        SpecSyncVerdict::ChangedThere,
        SpecSyncVerdict::Conflict,
        SpecSyncVerdict::OneSided,
        SpecSyncVerdict::NotComparable,
        SpecSyncVerdict::PartnerUnavailable,
    ];

    /// The verdict's name.
    pub fn name(self) -> &'static str {
        match self {
            SpecSyncVerdict::Equal => "equal",
            SpecSyncVerdict::ChangedHere => "changedHere",
            SpecSyncVerdict::ChangedThere => "changedThere",
            SpecSyncVerdict::Conflict => "conflict",
            SpecSyncVerdict::OneSided => "oneSided",
            SpecSyncVerdict::NotComparable => "notComparable",
            SpecSyncVerdict::PartnerUnavailable => "partnerUnavailable",
        }
    }

    /// The verdict named `name`.
    pub fn by_name(name: &str) -> Option<SpecSyncVerdict> {
        SpecSyncVerdict::ALL.into_iter().find(|v| v.name() == name)
    }
}

/// The verdicts that are no difference: [`SpecSyncResult::clean`] holds when
/// every section has one of them.
pub const K_SYNC_CLEAN_VERDICTS: [SpecSyncVerdict; 2] =
    [SpecSyncVerdict::Equal, SpecSyncVerdict::NotComparable];

/// The section id of the Solution Blueprint's root, which holds the
/// register.
pub const K_BLUEPRINT_SECTION_ID: &str = "SBP";

/// The section id of the shared sections register's list.
pub const K_SHARED_SECTIONS_LIST_ID: &str = "SHSEC-SHAR-LST";

fn opt(v: Option<&str>) -> Json {
    v.map(|s| Json::Str(s.to_string())).unwrap_or(Json::Null)
}

fn strs(v: &[String]) -> Json {
    Json::Array(v.iter().map(|s| Json::Str(s.clone())).collect())
}

/// One entry of a shared sections register (`SHSEC`).
#[derive(Debug, Clone, PartialEq)]
pub struct SpecSharedSection {
    /// The entry's path.
    pub path: String,
    /// The entry's id (`SHSEC-SHAR-<n>`).
    pub id: String,
    /// The share's name: the entry's headline.
    pub name: Option<String>,
    /// The form's `localSection`.
    pub local_section: Option<String>,
    /// The form's `partnerProduct`.
    pub partner_product: Option<String>,
    /// The form's `partnerSection`.
    pub partner_section: Option<String>,
    /// The form's `role`.
    pub role: Option<String>,
    /// `equal` (the default when empty) or `subset`.
    pub relation: String,
    /// The release whose agreed extract holds the last agreed state.
    pub agreed_version: Option<String>,
}

impl SpecSharedSection {
    /// The path of the entry's form.
    pub fn form_path(&self) -> String {
        format!("{}/content", self.path)
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("path".into(), Json::Str(self.path.clone())),
            ("id".into(), Json::Str(self.id.clone())),
            ("name".into(), opt(self.name.as_deref())),
            ("localSection".into(), opt(self.local_section.as_deref())),
            (
                "partnerProduct".into(),
                opt(self.partner_product.as_deref()),
            ),
            (
                "partnerSection".into(),
                opt(self.partner_section.as_deref()),
            ),
            ("relation".into(), Json::Str(self.relation.clone())),
            ("role".into(), opt(self.role.as_deref())),
            ("agreedVersion".into(), opt(self.agreed_version.as_deref())),
        ])
    }
}

/// The shared sections register of `set`: every entry of every
/// `SHSEC-SHAR-LST` list of its documents (the Blueprint first), each id
/// once, in list order.
pub fn shared_sections_of(set: &SpecDocumentSet<'_>) -> Vec<SpecSharedSection> {
    let mut out = Vec::new();
    let mut seen: HashSet<String> = HashSet::new();
    let blueprint = set.name_of(K_BLUEPRINT_SECTION_ID);
    let mut names: Vec<String> = blueprint.iter().cloned().collect();
    for n in set.names() {
        if Some(&n) != blueprint.as_ref() {
            names.push(n);
        }
    }
    for name in &names {
        let Some(doc) = set.get(name) else { continue };
        let mut lists: Vec<String> = doc
            .list_paths()
            .into_iter()
            .filter(|l| {
                spec_path_segments(l).last().map(String::as_str) == Some(K_SHARED_SECTIONS_LIST_ID)
            })
            .collect();
        lists.sort();
        for list in &lists {
            let items = doc.list_items(list);
            for (i, item) in items.iter().enumerate() {
                let id = effective_list_item_section_id(
                    doc.item_section_id(item).map(String::as_str),
                    "SHSEC-SHAR-xxx",
                    i + 1,
                    "sharedSections",
                );
                if !seen.insert(id.clone()) {
                    continue;
                }
                let f = |field: &str| -> Option<String> {
                    let v = doc.form_field(&format!("{}/content", item), field)?.trim();
                    if v.is_empty() {
                        None
                    } else {
                        Some(v.to_string())
                    }
                };
                out.push(SpecSharedSection {
                    path: item.clone(),
                    id,
                    name: doc.headline(item).cloned(),
                    local_section: f("localSection"),
                    partner_product: f("partnerProduct"),
                    partner_section: f("partnerSection"),
                    role: f("role"),
                    relation: f("relation").unwrap_or_else(|| "equal".to_string()),
                    agreed_version: f("agreedVersion"),
                });
            }
        }
    }
    out
}

/// One side of a check: a product and its document set, read with its own
/// model.
pub struct SpecSyncSide<'m> {
    /// The product's id, as the other side's register names it.
    pub product: String,
    /// The product's documents.
    pub set: SpecDocumentSet<'m>,
    /// The model version stamp its documents were read with, when known.
    pub model_version: Option<String>,
}

impl<'m> SpecSyncSide<'m> {
    /// A side of `product` with the documents `set`.
    pub fn new(product: &str, set: SpecDocumentSet<'m>) -> SpecSyncSide<'m> {
        SpecSyncSide {
            product: product.to_string(),
            set,
            model_version: None,
        }
    }

    /// The side's model.
    pub fn model(&self) -> &'m SpecModel {
        self.set.model
    }
}

/// The agreed version of one shared section: a fragment holding the section
/// at `path`, read with `model` (`None`: our side's).
pub struct SpecSyncAgreed<'m> {
    /// The fragment's document.
    pub document: SpecDocument,
    /// The section's path in it.
    pub path: String,
    /// The model it was read with; `None`: our side's.
    pub model: Option<&'m SpecModel>,
}

/// One difference of a shared section: a value at `path` (relative to the
/// section), `old` and `new_value` (`None`: absent on that side).
#[derive(Debug, Clone, PartialEq)]
pub struct SpecSyncDiffEntry {
    /// The value's place, relative to the section.
    pub path: String,
    /// The value before; `None` where absent.
    pub old: Option<String>,
    /// The value after; `None` where absent.
    pub new_value: Option<String>,
}

impl SpecSyncDiffEntry {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("path".into(), Json::Str(self.path.clone())),
            ("old".into(), opt(self.old.as_deref())),
            ("new".into(), opt(self.new_value.as_deref())),
        ])
    }
}

/// The verdict on one shared section.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecSyncSectionResult {
    /// The register entry's id on the side that declares it.
    pub section: String,
    /// `ours` or `partner`.
    pub side: String,
    /// The section's path in ours.
    pub our_path: Option<String>,
    /// The section's path in the partner's specification.
    pub partner_path: Option<String>,
    /// The relation as declared: `equal` or `subset`.
    pub relation: String,
    /// Our role as declared: `provider` or `consumer`.
    pub role: Option<String>,
    /// The verdict.
    pub verdict: SpecSyncVerdict,
    /// Why, for `oneSided`, `notComparable` and `partnerUnavailable`.
    pub reason: Option<String>,
    /// The differences.
    pub entries: Vec<SpecSyncDiffEntry>,
    /// The places only one side's model version has.
    pub not_comparable: Vec<String>,
    /// The change items the section's headings name on our side.
    pub our_change_items: Vec<String>,
    /// The change items the section's headings name on the partner's side.
    pub partner_change_items: Vec<String>,
    /// Whether an agreed version was compared with.
    pub agreed: bool,
}

impl SpecSyncSectionResult {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("section".into(), Json::Str(self.section.clone())),
            ("side".into(), Json::Str(self.side.clone())),
            ("ourPath".into(), opt(self.our_path.as_deref())),
            ("partnerPath".into(), opt(self.partner_path.as_deref())),
            ("relation".into(), Json::Str(self.relation.clone())),
            ("role".into(), opt(self.role.as_deref())),
            ("verdict".into(), Json::Str(self.verdict.name().into())),
            ("reason".into(), opt(self.reason.as_deref())),
            ("agreed".into(), Json::Bool(self.agreed)),
            (
                "entries".into(),
                Json::Array(self.entries.iter().map(|e| e.to_json()).collect()),
            ),
            ("notComparable".into(), strs(&self.not_comparable)),
            ("ourChangeItems".into(), strs(&self.our_change_items)),
            (
                "partnerChangeItems".into(),
                strs(&self.partner_change_items),
            ),
        ])
    }
}

/// What [`sync_check`] answers.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecSyncResult {
    /// Our product.
    pub product: String,
    /// The partner's product.
    pub partner_product: String,
    /// Whether the partner's documents were given.
    pub partner_available: bool,
    /// One result per shared section: ours in register order, then the ones
    /// only the partner declares.
    pub sections: Vec<SpecSyncSectionResult>,
}

impl SpecSyncResult {
    /// Whether every section is `equal` or `notComparable`.
    pub fn clean(&self) -> bool {
        self.sections
            .iter()
            .all(|s| K_SYNC_CLEAN_VERDICTS.contains(&s.verdict))
    }

    /// The number of sections per verdict, every verdict named.
    pub fn counts(&self) -> Vec<(String, usize)> {
        SpecSyncVerdict::ALL
            .iter()
            .map(|v| {
                (
                    v.name().to_string(),
                    self.sections.iter().filter(|s| s.verdict == *v).count(),
                )
            })
            .collect()
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("product".into(), Json::Str(self.product.clone())),
            (
                "partnerProduct".into(),
                Json::Str(self.partner_product.clone()),
            ),
            (
                "partnerAvailable".into(),
                Json::Bool(self.partner_available),
            ),
            ("clean".into(), Json::Bool(self.clean())),
            (
                "counts".into(),
                Json::Object(
                    self.counts()
                        .into_iter()
                        .map(|(k, v)| (k, Json::Int(v as i64)))
                        .collect(),
                ),
            ),
            (
                "sections".into(),
                Json::Array(self.sections.iter().map(|s| s.to_json()).collect()),
            ),
        ])
    }
}

/// Checks the shared sections `ours` declares with `partner_product` against
/// the partner's copies (`partner`; `None`: not given or not readable) and
/// the agreed versions (`agreed`, by our register entry's id)
/// (`tom_specs_release_cycles.md` §RCY-SYN-CHK): each of our entries paired
/// with the partner's entry with the two paths crossed (one provider, one
/// consumer); the two copies compared value by value, list items by stored
/// section id, derived places left out, texts as the release has them; with
/// an agreed version each copy compared with it. `only` (a synchronization
/// point's sections) keeps only those of our entries and leaves out the
/// partner's unpaired ones.
pub fn sync_check(
    ours: &SpecSyncSide<'_>,
    partner: Option<&SpecSyncSide<'_>>,
    partner_product: &str,
    agreed: &HashMap<String, SpecSyncAgreed<'_>>,
    only: Option<&[String]>,
) -> SpecSyncResult {
    let mine: Vec<SpecSharedSection> = shared_sections_of(&ours.set)
        .into_iter()
        .filter(|e| {
            e.partner_product.as_deref() == Some(partner_product)
                && only.is_none_or(|o| o.contains(&e.id))
        })
        .collect();
    let mut sections = Vec::new();
    let Some(partner) = partner else {
        for e in &mine {
            sections.push(SpecSyncSectionResult {
                section: e.id.clone(),
                side: "ours".into(),
                our_path: e.local_section.clone(),
                partner_path: e.partner_section.clone(),
                relation: e.relation.clone(),
                role: e.role.clone(),
                verdict: SpecSyncVerdict::PartnerUnavailable,
                reason: Some(format!(
                    "the documents of {} were not given or are not readable",
                    partner_product
                )),
                entries: Vec::new(),
                not_comparable: Vec::new(),
                our_change_items: Vec::new(),
                partner_change_items: Vec::new(),
                agreed: agreed.contains_key(&e.id),
            });
        }
        return SpecSyncResult {
            product: ours.product.clone(),
            partner_product: partner_product.to_string(),
            partner_available: false,
            sections,
        };
    };

    let theirs: Vec<SpecSharedSection> = shared_sections_of(&partner.set)
        .into_iter()
        .filter(|e| e.partner_product.as_deref() == Some(ours.product.as_str()))
        .collect();
    let mut paired: HashSet<String> = HashSet::new();
    for e in &mine {
        let matched = theirs.iter().find(|t| {
            !paired.contains(&t.id)
                && same_place(
                    &partner.set,
                    t.local_section.as_deref(),
                    e.partner_section.as_deref(),
                )
                && same_place(
                    &ours.set,
                    t.partner_section.as_deref(),
                    e.local_section.as_deref(),
                )
        });
        if let Some(m) = matched {
            paired.insert(m.id.clone());
        }
        sections.push(check_one(ours, partner, e, matched, agreed.get(&e.id)));
    }
    if only.is_none() {
        for t in &theirs {
            if paired.contains(&t.id) {
                continue;
            }
            sections.push(SpecSyncSectionResult {
                section: t.id.clone(),
                side: "partner".into(),
                our_path: t.partner_section.clone(),
                partner_path: t.local_section.clone(),
                relation: t.relation.clone(),
                role: other_role(t.role.as_deref()),
                verdict: SpecSyncVerdict::OneSided,
                reason: Some(format!(
                    "{} declares {}; {} declares no share of {} with it",
                    partner_product,
                    t.id,
                    ours.product,
                    t.partner_section.as_deref().unwrap_or("(no path)")
                )),
                entries: Vec::new(),
                not_comparable: Vec::new(),
                our_change_items: Vec::new(),
                partner_change_items: Vec::new(),
                agreed: false,
            });
        }
    }
    SpecSyncResult {
        product: ours.product.clone(),
        partner_product: partner_product.to_string(),
        partner_available: true,
        sections,
    }
}

fn other_role(role: Option<&str>) -> Option<String> {
    match role {
        Some("provider") => Some("consumer".into()),
        Some("consumer") => Some("provider".into()),
        _ => None,
    }
}

fn check_one(
    ours: &SpecSyncSide<'_>,
    partner: &SpecSyncSide<'_>,
    e: &SpecSharedSection,
    matched: Option<&SpecSharedSection>,
    agreed: Option<&SpecSyncAgreed<'_>>,
) -> SpecSyncSectionResult {
    let result = |verdict: SpecSyncVerdict,
                  reason: Option<String>,
                  entries: Vec<SpecSyncDiffEntry>,
                  not_comparable: Vec<String>,
                  our_items: Vec<String>,
                  partner_items: Vec<String>| SpecSyncSectionResult {
        section: e.id.clone(),
        side: "ours".into(),
        our_path: e.local_section.clone(),
        partner_path: e.partner_section.clone(),
        relation: e.relation.clone(),
        role: e.role.clone(),
        verdict,
        reason,
        entries,
        not_comparable,
        our_change_items: our_items,
        partner_change_items: partner_items,
        agreed: agreed.is_some(),
    };
    let one_sided = |reason: String| {
        result(
            SpecSyncVerdict::OneSided,
            Some(reason),
            vec![],
            vec![],
            vec![],
            vec![],
        )
    };

    let Some(m) = matched else {
        return one_sided(format!(
            "{} declares no share of {} with {}",
            partner.product,
            e.partner_section.as_deref().unwrap_or("(no path)"),
            ours.product
        ));
    };
    let roles: HashSet<Option<&str>> = [e.role.as_deref(), m.role.as_deref()].into_iter().collect();
    if roles.len() != 2 || !roles.contains(&Some("provider")) || !roles.contains(&Some("consumer"))
    {
        return one_sided(format!(
            "the two declarations do not pair a provider with a consumer ({}, {}): each consumer is checked against the provider only",
            e.role.as_deref().unwrap_or("-"),
            m.role.as_deref().unwrap_or("-")
        ));
    }
    let Some(our_at) = resolve_shared_section(&ours.set, e.local_section.as_deref()) else {
        return one_sided(format!(
            "{} holds nothing in {}",
            e.local_section.as_deref().unwrap_or("(no path)"),
            ours.product
        ));
    };
    let Some(their_at) = resolve_shared_section(&partner.set, e.partner_section.as_deref()) else {
        return one_sided(format!(
            "{} holds nothing in {}",
            e.partner_section.as_deref().unwrap_or("(no path)"),
            partner.product
        ));
    };
    let our_doc = ours.set.get(&our_at.document).expect("resolved document");
    let their_doc = partner
        .set
        .get(&their_at.document)
        .expect("resolved document");
    let mut o = shared_section_values(ours.model(), our_doc, &our_at.path);
    let mut t = shared_section_values(partner.model(), their_doc, &their_at.path);
    let our_items = change_items(our_doc, &our_at.path);
    let partner_items = change_items(their_doc, &their_at.path);
    let subset = e.relation == "subset";

    // The places one side's model does not have: never a difference.
    let mut not_comparable: BTreeSet<String> = BTreeSet::new();
    let mut comparable_only =
        |side: &mut BTreeMap<String, String>, other: &SpecModel, other_section: &str| {
            let keys: Vec<String> = side.keys().cloned().collect();
            for key in keys {
                if !place_exists(other, other_section, &key) {
                    not_comparable.insert(key.clone());
                    side.remove(&key);
                }
            }
        };
    comparable_only(&mut o, partner.model(), &their_at.path);
    comparable_only(&mut t, ours.model(), &our_at.path);
    let mut a: Option<BTreeMap<String, String>> = None;
    if let Some(ag) = agreed {
        let mut values =
            shared_section_values(ag.model.unwrap_or(ours.model()), &ag.document, &ag.path);
        let keys: Vec<String> = values.keys().cloned().collect();
        for key in keys {
            if !place_exists(ours.model(), &our_at.path, &key)
                || !place_exists(partner.model(), &their_at.path, &key)
            {
                not_comparable.insert(key.clone());
                values.remove(&key);
            }
        }
        a = Some(values);
    }
    let nc: Vec<String> = not_comparable.into_iter().collect();
    let settled = |nc: &[String]| {
        if nc.is_empty() {
            SpecSyncVerdict::Equal
        } else {
            SpecSyncVerdict::NotComparable
        }
    };

    let (entries, verdict) = match &a {
        None => {
            let entries = diff(&o, &t, subset);
            let v = if entries.is_empty() {
                settled(&nc)
            } else {
                SpecSyncVerdict::Conflict
            };
            (entries, v)
        }
        Some(a) => {
            let here = diff(a, &o, false);
            let there = diff(a, &t, subset);
            if here.is_empty() && there.is_empty() {
                (Vec::new(), settled(&nc))
            } else if there.is_empty() {
                (here, SpecSyncVerdict::ChangedHere)
            } else if here.is_empty() {
                (there, SpecSyncVerdict::ChangedThere)
            } else {
                let between = diff(&o, &t, subset);
                let v = if between.is_empty() {
                    settled(&nc)
                } else {
                    SpecSyncVerdict::Conflict
                };
                (between, v)
            }
        }
    };
    let reason = if verdict == SpecSyncVerdict::NotComparable {
        Some(format!(
            "places one model version has only: {}",
            nc.join(", ")
        ))
    } else {
        None
    };
    result(verdict, reason, entries, nc, our_items, partner_items)
}

/// The differences of `to` from `from`, sorted by place. Under `subset` only
/// the places `from` holds count.
fn diff(
    from: &BTreeMap<String, String>,
    to: &BTreeMap<String, String>,
    subset: bool,
) -> Vec<SpecSyncDiffEntry> {
    let mut keys: BTreeSet<&String> = from.keys().collect();
    if !subset {
        keys.extend(to.keys());
    }
    let mut out = Vec::new();
    for k in keys {
        let x = from.get(k);
        let y = to.get(k);
        if x != y {
            out.push(SpecSyncDiffEntry {
                path: k.clone(),
                old: x.cloned(),
                new_value: y.cloned(),
            });
        }
    }
    out
}

/// Whether `a` and `b` name one place of `set`.
fn same_place(set: &SpecDocumentSet<'_>, a: Option<&str>, b: Option<&str>) -> bool {
    let (Some(a), Some(b)) = (a, b) else {
        return false;
    };
    if a == b {
        return true;
    }
    match (
        resolve_shared_section(set, Some(a)),
        resolve_shared_section(set, Some(b)),
    ) {
        (Some(x), Some(y)) => x == y,
        _ => false,
    }
}

/// A section of a document set: the document's name and the section's
/// storage path.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecResolvedSection {
    /// The name of the document holding it.
    pub document: String,
    /// Its path as the document stores it (list items by position).
    pub path: String,
}

/// The section `path` names in `set`, or `None` when no document holds
/// values under it. A segment may name a list item by its position or by
/// its section id (stored or positional).
pub fn resolve_shared_section(
    set: &SpecDocumentSet<'_>,
    path: Option<&str>,
) -> Option<SpecResolvedSection> {
    let path = path.filter(|p| !p.is_empty())?;
    let refl = SpecReflection::new(set.model);
    for n in set.names() {
        let Some(doc) = set.get(&n) else { continue };
        let segs = spec_path_segments(path);
        let mut cur = segs[0].clone();
        if !doc.has_values_under(&cur) {
            continue;
        }
        let mut ok = true;
        for seg in &segs[1..] {
            let cand = format!("{}/{}", cur, seg);
            if refl.resolve(&cand).is_some() && doc.has_values_under(&cand) {
                cur = cand;
                continue;
            }
            let mut found: Option<String> = None;
            let prefix = format!("{}/", cur);
            for l in doc.list_paths() {
                if !l.starts_with(&prefix) || l[prefix.len()..].contains('/') {
                    continue;
                }
                let items = doc.list_items(&l);
                let pattern = refl
                    .resolve(&l)
                    .and_then(|r| r.field)
                    .map(|f| f.section_id_pattern)
                    .unwrap_or_default();
                let stem = spec_path_segments(&l).last().cloned().unwrap_or_default();
                for (i, item) in items.iter().enumerate() {
                    let id = effective_list_item_section_id(
                        doc.item_section_id(item).map(String::as_str),
                        &pattern,
                        i + 1,
                        &stem,
                    );
                    if id == *seg {
                        found = Some(item.clone());
                        break;
                    }
                }
                if found.is_some() {
                    break;
                }
            }
            match found {
                None => {
                    ok = false;
                    break;
                }
                Some(f) => cur = f,
            }
        }
        if ok && doc.has_values_under(&cur) {
            return Some(SpecResolvedSection {
                document: n,
                path: cur,
            });
        }
    }
    None
}

/// The heading change ids at and below `path`, sorted, each once.
fn change_items(doc: &SpecDocument, path: &str) -> Vec<String> {
    let mut out: BTreeSet<String> = BTreeSet::new();
    for p in doc.changes_paths() {
        if p == path || p.starts_with(&format!("{}/", path)) || item_of(&p, path) {
            for c in doc.changes(&p).unwrap_or_default() {
                if !c.is_empty() {
                    out.insert(c);
                }
            }
        }
    }
    out.into_iter().collect()
}

/// Whether `p` is a list item `<path>-<n>` or lies under one.
fn item_of(p: &str, path: &str) -> bool {
    let Some(rest) = p.strip_prefix(path).and_then(|r| r.strip_prefix('-')) else {
        return false;
    };
    let digits = rest.bytes().take_while(|b| b.is_ascii_digit()).count();
    digits > 0 && (digits == rest.len() || rest.as_bytes()[digits] == b'/')
}

/// Whether the relative place `key` of a section at `section` exists in
/// `model`.
fn place_exists(model: &SpecModel, section: &str, key: &str) -> bool {
    let refl = SpecReflection::new(model);
    let Some(res) = refl.resolve(&place_path(section, key)) else {
        return false;
    };
    let Some(hash) = key.find('#') else {
        return true;
    };
    let name = &key[hash + 1..];
    res.field
        .is_some_and(|f| f.form_fields.iter().any(|x| x.name == name))
}

/// `s` with a trailing `[...]` replaced by `-1`.
fn item_segment(s: &str) -> String {
    if !s.ends_with(']') {
        return s.to_string();
    }
    let inner_end = s.len() - 1;
    let start = s[..inner_end].rfind(']').map_or(0, |q| q + 1);
    match s[start..inner_end].find('[') {
        Some(lb) => format!("{}-1", &s[..start + lb]),
        None => s.to_string(),
    }
}

/// The document path of `key` under `section`.
fn place_path(section: &str, key: &str) -> String {
    let mut k = key;
    if let Some(hash) = k.find('#') {
        k = &k[..hash];
    }
    if let Some(stripped) = k.strip_suffix("@headline") {
        k = stripped;
    }
    if let Some(stripped) = k.strip_suffix('/') {
        k = stripped;
    }
    let raw: Vec<&str> = k.split('/').filter(|s| !s.is_empty()).collect();
    let segs: Vec<String> = raw.iter().map(|s| item_segment(s)).collect();
    let own = spec_path_segments(section);
    let last = own.last().cloned().unwrap_or_default();
    if !raw.is_empty() && raw[0].starts_with(&format!("{}[", last)) {
        let mut parts: Vec<String> = own[..own.len() - 1].to_vec();
        parts.extend(segs);
        return parts.join("/");
    }
    let mut parts = vec![section.to_string()];
    parts.extend(segs);
    parts.join("/")
}

/// Every value of the section at `path` of `doc`, keyed relative to it: a
/// content leaf by its relative path, a form field `<form path>#<field>`, a
/// headline `<path>@headline`; a list item's segment written
/// `<list>[<section id>]`. Derived places are left out, empty values are
/// absent, texts are read as the release has them.
pub fn shared_section_values(
    model: &SpecModel,
    doc: &SpecDocument,
    path: &str,
) -> BTreeMap<String, String> {
    let refl = SpecReflection::new(model);
    let mut out = BTreeMap::new();
    let under = |p: &str| p == path || p.starts_with(&format!("{}/", path)) || item_of(p, path);
    let text = |v: &str| {
        spec_compare_view_text(v, SpecCompareView::Release)
            .trim()
            .to_string()
    };
    let mut key_cache: HashMap<String, String> = HashMap::new();
    let mut key = |p: &str| -> String {
        key_cache
            .entry(p.to_string())
            .or_insert_with(|| relative_key(doc, model, path, p))
            .clone()
    };

    for p in doc.content_paths() {
        if !under(&p) {
            continue;
        }
        let f = refl.resolve(&p).and_then(|r| r.field);
        if f.as_ref()
            .is_some_and(|f| f.derived_from().is_some() || f.summary_of().is_some())
        {
            continue;
        }
        let v = text(&doc.content_or(&p));
        if !v.is_empty() {
            out.insert(key(&p), v);
        }
    }
    for p in doc.form_paths() {
        if !under(&p) {
            continue;
        }
        let f = refl.resolve(&p).and_then(|r| r.field);
        if f.as_ref()
            .is_some_and(|f| f.derived_from().is_some() || f.summary_of().is_some())
        {
            continue;
        }
        for name in doc.form_field_names(&p) {
            let spec = f
                .as_ref()
                .and_then(|f| f.form_fields.iter().find(|x| x.name == name));
            if spec.is_some_and(|s| {
                s.derived_from.is_some() || s.inverse_of.is_some() || s.summary_of.is_some()
            }) {
                continue;
            }
            let v = text(&doc.form_field_or(&p, &name));
            if !v.is_empty() {
                out.insert(format!("{}#{}", key(&p), name), v);
            }
        }
    }
    for p in doc.headline_paths() {
        if !under(&p) {
            continue;
        }
        let v = doc.headline_or(&p).trim().to_string();
        if v.is_empty() {
            continue;
        }
        let k = key(&p);
        out.insert(
            if k.is_empty() {
                "@headline".to_string()
            } else {
                format!("{}@headline", k)
            },
            v,
        );
    }
    out
}

/// The key of `p` relative to `section`.
fn relative_key(doc: &SpecDocument, model: &SpecModel, section: &str, p: &str) -> String {
    let full = spec_path_segments(p);
    let own = spec_path_segments(section);
    let mut anchor = own.len();
    // A share of a whole list: its items stand beside the list's segment.
    if full.len() >= anchor && anchor > 0 && full[anchor - 1] != own[own.len() - 1] {
        anchor -= 1;
    }
    let mut out: Vec<String> = Vec::new();
    let mut prefix = full[..anchor.min(full.len())].join("/");
    for seg in full.iter().skip(anchor) {
        let split = split_list_item_segment(seg);
        let item_path = format!("{}/{}", prefix, seg);
        let mut written = false;
        if let Some(split) = &split {
            let list_path = format!("{}/{}", prefix, split.base);
            let items = doc.list_items(&list_path);
            if let Some(pos) = items.iter().position(|i| *i == item_path) {
                let pattern = SpecReflection::new(model)
                    .resolve(&list_path)
                    .and_then(|r| r.field)
                    .map(|f| f.section_id_pattern)
                    .unwrap_or_default();
                let id = effective_list_item_section_id(
                    doc.item_section_id(&item_path).map(String::as_str),
                    &pattern,
                    pos + 1,
                    &split.base,
                );
                out.push(format!("{}[{}]", split.base, id));
                written = true;
            }
        }
        if !written {
            out.push(seg.clone());
        }
        prefix = item_path;
    }
    out.join("/")
}

/// An extract: `document` holding the section at `path` and the
/// `referenced` entries of its own document, `fragments` the entries of the
/// other documents of the set, `external` the ids named but found in no
/// document.
#[derive(Debug, Clone)]
pub struct SpecSectionExtract {
    /// The extract's document.
    pub document: SpecDocument,
    /// The section's path.
    pub path: String,
    /// The paths of the referenced entries of the section's own document.
    pub referenced: Vec<String>,
    /// The ids referenced that no document holds an entry of.
    pub external: Vec<String>,
    /// A fragment per other document of the set holding referenced entries,
    /// in the set's order.
    pub fragments: Vec<SpecExtractFragment>,
}

/// A fragment of an extract (SOM §12.9): the document `name` of the set (its
/// root `root_type`) with only the `referenced` entries kept, in their own
/// model places.
#[derive(Debug, Clone)]
pub struct SpecExtractFragment {
    /// The document's name in the set.
    pub name: String,
    /// The root type the document populates.
    pub root_type: Option<String>,
    /// The document with only the referenced entries kept.
    pub document: SpecDocument,
    /// The paths of the referenced entries.
    pub referenced: Vec<String>,
}

/// The documents of an extract's text (SOM §12.9), in order: the text split
/// at each line that is `---` alone (a YAML document separator), each part
/// as written; a text without one is one document. The first is the
/// fragment of the section's own document, each later one a fragment of
/// another document of the set holding its referenced entries.
pub fn extract_body_documents(text: &str) -> Vec<String> {
    let mut parts: Vec<String> = Vec::new();
    let mut current = String::new();
    for line in text.split_inclusive('\n') {
        if line.strip_suffix('\n').unwrap_or(line) == "---" {
            parts.push(std::mem::take(&mut current));
        } else {
            current.push_str(line);
        }
    }
    parts.push(current);
    let mut out = vec![parts[0].clone()];
    out.extend(parts.into_iter().skip(1).filter(|p| !p.trim().is_empty()));
    out
}

/// The extract of the section at `path` of `doc` (`tom_specs_model_rules.md`
/// §9.7.1; SOM §12.9): a document holding the section's subtree and, one
/// level deep, the list entries of `doc` its reference fields name.
pub fn section_extract(model: &SpecModel, doc: &SpecDocument, path: &str) -> SpecSectionExtract {
    section_extract_in(model, doc, path, None)
}

/// [`section_extract`] with the release's documents: an id `doc` holds no
/// entry of is looked up in the other documents of `set` (`doc` itself,
/// when the set holds it, is passed over): the first document that holds it
/// gives the entry, the Blueprint looked in last, since a Phase 3 document
/// holds the full entry of an id the Blueprint summarises. Each document
/// that gives an entry becomes a fragment of its own
/// ([`SpecSectionExtract::fragments`], in the set's order): the document
/// with only those entries kept, in their own model places. The ids no
/// document holds are answered in [`SpecSectionExtract::external`].
pub fn section_extract_in(
    model: &SpecModel,
    doc: &SpecDocument,
    path: &str,
    set: Option<&SpecDocumentSet<'_>>,
) -> SpecSectionExtract {
    let refl = SpecReflection::new(model);

    // The ids the section's reference fields name.
    let mut ids: Vec<String> = Vec::new();
    for p in doc.form_paths() {
        if !extract_within(&p, path) {
            continue;
        }
        let Some(f) = refl.resolve(&p).and_then(|r| r.field) else {
            continue;
        };
        for spec in &f.form_fields {
            if spec.refers_to.is_empty() {
                continue;
            }
            let v = doc.form_field_or(&p, &spec.name);
            for id in v.split(',') {
                let t = id.trim().to_string();
                if !t.is_empty() && !ids.contains(&t) {
                    ids.push(t);
                }
            }
        }
    }
    let mut referenced: Vec<String> = Vec::new();
    let mut missing: Vec<String> = Vec::new();
    for id in &ids {
        match item_with_id(doc, model, id) {
            None => missing.push(id.clone()),
            Some(at) => {
                if !extract_within(&at, path) {
                    referenced.push(at);
                }
            }
        }
    }

    // The ids the section's own document does not hold, from the other
    // documents of the set.
    let names = set.map(|s| s.names()).unwrap_or_default();
    let mut others: Vec<String> = Vec::new();
    if let Some(s) = set {
        let is_doc = |n: &str| s.get(n).is_some_and(|d| std::ptr::eq(d, doc));
        let blueprint = s.name_of(&s.blueprint_root);
        for n in &names {
            if Some(n) != blueprint.as_ref() && !is_doc(n) {
                others.push(n.clone());
            }
        }
        if let Some(b) = blueprint {
            if !is_doc(&b) {
                others.push(b);
            }
        }
    }
    let mut found: HashMap<String, Vec<String>> = HashMap::new();
    let mut external: Vec<String> = Vec::new();
    for id in &missing {
        let holder = set.and_then(|s| {
            others.iter().find_map(|n| {
                let at = item_with_id(s.get(n)?, model, id)?;
                Some((n.clone(), at))
            })
        });
        match holder {
            Some((n, at)) => found.entry(n).or_default().push(at),
            None => external.push(id.clone()),
        }
    }
    let mut fragments: Vec<SpecExtractFragment> = Vec::new();
    if let Some(s) = set {
        for n in &names {
            let (Some(paths), Some(d)) = (found.get(n), s.get(n)) else {
                continue;
            };
            let root = s.root_of(n);
            fragments.push(SpecExtractFragment {
                name: n.clone(),
                root_type: (!root.is_empty()).then_some(root),
                document: keep_only(d, paths),
                referenced: paths.clone(),
            });
        }
    }

    let mut roots: Vec<String> = vec![path.to_string()];
    for r in &referenced {
        if !roots.contains(r) {
            roots.push(r.clone());
        }
    }
    SpecSectionExtract {
        document: keep_only(doc, &roots),
        path: path.to_string(),
        referenced,
        external,
        fragments,
    }
}

/// Whether `p` lies at or below `r` (or in an item of the list `r`).
fn extract_within(p: &str, r: &str) -> bool {
    p == r || p.starts_with(&format!("{}/", r)) || item_of(p, r)
}

/// A copy of `doc` holding only the subtrees at `roots` and the list
/// structure that holds them.
fn keep_only(doc: &SpecDocument, roots: &[String]) -> SpecDocument {
    let mut out = doc.clone();
    let keep = |p: &str| {
        roots
            .iter()
            .any(|r| extract_within(p, r) || r.starts_with(&format!("{}/", p)) || item_of(r, p))
    };

    // Keep the subtrees and the list structure that holds them; drop
    // everything else.
    for p in out.content_paths() {
        if !keep(&p) {
            out.set_content(&p, "");
        }
    }
    for p in out.form_paths() {
        if keep(&p) {
            continue;
        }
        for n in out.form_field_names(&p) {
            out.set_form_field(&p, &n, "");
        }
    }
    for p in out.headline_paths() {
        if !keep(&p) {
            out.set_headline(&p, "");
        }
    }
    for p in out.code_spec_paths() {
        if !keep(&p) {
            out.set_code_spec(&p, "");
        }
    }
    for p in out.units_paths() {
        if !keep(&p) {
            out.set_units(&p, "");
        }
    }
    for p in out.changes_paths() {
        if !keep(&p) {
            out.set_changes(&p, &[]);
        }
    }
    // Only the trailing items a list does not keep go.
    for l in out.list_paths() {
        let items = out.list_items(&l);
        for item in items.iter().rev() {
            if keep(item) || out.has_values_under(item) {
                break;
            }
            out.remove_list_item(item);
        }
    }
    out
}

/// `fragment`, an extract of the section at `path`, with each list item
/// along `path` at the position `path` names: each such item is found by the
/// stored section id `reference` holds at that position and moved there,
/// empty items standing in for the ones left out. Changes `fragment`.
pub fn align_extract(
    model: &SpecModel,
    fragment: &mut SpecDocument,
    reference: &SpecDocument,
    path: &str,
) {
    let mut prefix = String::new();
    for seg in spec_path_segments(path) {
        let target = if prefix.is_empty() {
            seg.clone()
        } else {
            format!("{}/{}", prefix, seg)
        };
        if let (Some(split), false) = (split_list_item_segment(&seg), prefix.is_empty()) {
            let list_path = format!("{}/{}", prefix, split.base);
            let items = fragment.list_items(&list_path);
            if let Some(id) = reference.item_section_id(&target) {
                let holds =
                    items.contains(&target) && fragment.item_section_id(&target) == Some(id);
                if !holds {
                    let at: Vec<&String> = items
                        .iter()
                        .filter(|i| fragment.item_section_id(i) == Some(id))
                        .collect();
                    if at.len() == 1 {
                        let item = at[0].clone();
                        let index = items.iter().position(|i| *i == item).unwrap_or(0) as i64;
                        if index < split.seq - 1 {
                            while (fragment.list_items(&list_path).len() as i64) < split.seq {
                                fragment.add_list_item(&list_path);
                            }
                            let _ = fragment.move_list_item(model, &item, split.seq - 1, None);
                        }
                    }
                }
            }
        }
        prefix = target;
    }
}

/// The path of the list item of `doc` whose effective section id is `id`.
fn item_with_id(doc: &SpecDocument, model: &SpecModel, id: &str) -> Option<String> {
    let refl = SpecReflection::new(model);
    for l in doc.list_paths() {
        let items = doc.list_items(&l);
        let mut pattern: Option<String> = None;
        for (i, item) in items.iter().enumerate() {
            let stored = doc.item_section_id(item);
            if stored.map(String::as_str) == Some(id) {
                return Some(item.clone());
            }
            if stored.is_some() {
                continue;
            }
            let pat = pattern
                .get_or_insert_with(|| {
                    refl.resolve(&l)
                        .and_then(|r| r.field)
                        .map(|f| f.section_id_pattern)
                        .unwrap_or_default()
                })
                .clone();
            let stem = spec_path_segments(&l).last().cloned().unwrap_or_default();
            let eff = effective_list_item_section_id(None, &pat, i + 1, &stem);
            if eff == id {
                return Some(item.clone());
            }
        }
    }
    None
}
