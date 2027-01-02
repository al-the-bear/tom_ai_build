//! The end of a review round of a release (`tom_specs_release_cycles.md`
//! §RCY-MRK-RND; the change report format, `tom_specs_change_report.md`) —
//! the port of the Dart reference's `spec_round_end.dart`: the round change
//! report, then every release change mark removed.
//!
//! [`round_end`] is pure: it takes the release document `PRM`, the release's
//! documents as they were at the round start and as they are now (each a
//! list of file name and document; the files of one root are fragments), and
//! answers the round's changes with their change items and attribution, the
//! changed sections as they stood and stand, the report (a DocSpecs Markdown
//! document `change-report/1.0` with its embedded YAML section) and the
//! documents with their release change marks removed.
//! [`base_to_release_report`] compares a release with its base the same way.

use std::collections::{BTreeSet, HashMap};

use crate::json::Json;
use crate::spec_change_marks::{spec_change_section_of, spec_release_of_prm, spec_release_view};
use crate::spec_document::SpecDocument;
use crate::spec_document_markdown::{SpecDocumentMarkdown, SpecMarkdownRendition};
use crate::spec_document_set::SpecDocumentSet;
use crate::spec_embedded::{parse_embedded_yaml, SpecEmbeddedContent};
use crate::spec_embedded_api::{
    embedded_schema_view, embedded_yaml_fence, spec_embedded_content_at, spec_embedded_section_id,
    write_embedded_yaml,
};
use crate::spec_json_schema::{spec_json_encode, SpecSchemaResolver, SpecSchemaView};
use crate::spec_model::SpecModel;
use crate::spec_reflection::SpecReflection;
use crate::spec_release::SpecRelease;
use crate::spec_review_annotations::{
    has_release_change_marks, review_marks, K_SPEC_HEADLINE_FIELD,
};
use crate::spec_version_compare::{
    compare_spec_versions, diff_embedded_values, renamed_path, spec_list_item_section_id,
    spec_list_of_item, spec_round_original_text, SpecCompareView, SpecEmbeddedChange,
    SpecVersionChange, SpecVersionChangeKind, SpecVersionComparison, SpecVersionValueKind,
};

/// The DocSpecs schema of a change report (`<!-- docspec: … -->`).
pub const K_CHANGE_REPORT_DOC_SPEC: &str = "change-report/1.0";

/// The DocSpecs schema of a change report that lists the dependency update's
/// planning writes (its section `PLANNING`).
pub const K_CHANGE_REPORT_PLANNING_DOC_SPEC: &str = "change-report/1.2";

/// The `$id` of the JSON Schema of a change report's embedded section.
pub const K_CHANGE_REPORT_SCHEMA_ID: &str = "https://raw.githubusercontent.com/al-the-bear/\
tom_binaries/main/schemas/change-report/1.1/change-report.schema.json";

/// The media type of a change report's embedded section.
pub const K_CHANGE_REPORT_MEDIA_TYPE: &str = "application/vnd.tom.tomspecs.change-report+yaml";

/// The media type of the dependency changes (`DEPCH`).
const DEP_CHANGES_MEDIA_TYPE: &str = "application/vnd.tom.tomspecs.dependency-changes+yaml";

/// The places of a dependency change entry the dependency update writes on
/// its own (planning state), as JSON Pointers into the entry.
const DEP_PLANNING_PLACES: [&str; 5] = [
    "/spec/generated",
    "/spec/state",
    "/spec/plannedAvailability",
    "/spec/providerRelease",
    "/spec/providerReleaseStatus",
];

/// The planning writes among `changes`, the changes of an embedded value of
/// the content `def` ([`diff_embedded_values`]): by index, the changes of
/// every entry of the dependency changes whose changes are all at or below a
/// planning place. Empty for any other value (the Dart reference's
/// `specPlanningWrites` of `spec_dep_update.dart`).
pub fn spec_planning_writes(
    def: Option<&SpecEmbeddedContent>,
    changes: &[SpecEmbeddedChange],
) -> BTreeSet<usize> {
    let Some(def) = def else {
        return BTreeSet::new();
    };
    if def.media_type.as_deref() != Some(DEP_CHANGES_MEDIA_TYPE) {
        return BTreeSet::new();
    }
    let at_place = |pointer: &str| {
        DEP_PLANNING_PLACES.iter().any(|p| {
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

/// Why a round is not ended.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecRoundEndRefusalCode {
    /// The release document holds no release (`PRM`).
    PrmInvalid,
    /// The release is not in work.
    NotInWork,
    /// The documents at the round start do not form a document set.
    FromDocuments,
    /// The documents as they are now do not form a document set.
    ToDocuments,
}

impl SpecRoundEndRefusalCode {
    /// The code's name.
    pub fn name(self) -> &'static str {
        match self {
            SpecRoundEndRefusalCode::PrmInvalid => "prmInvalid",
            SpecRoundEndRefusalCode::NotInWork => "notInWork",
            SpecRoundEndRefusalCode::FromDocuments => "fromDocuments",
            SpecRoundEndRefusalCode::ToDocuments => "toDocuments",
        }
    }
}

/// A round [`round_end`] does not end; nothing is answered.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecRoundEndRefusal {
    /// Why.
    pub code: SpecRoundEndRefusalCode,
    /// What it concerns, when one thing (a release's label).
    pub concerns: Option<String>,
    /// The refusal of a document set (its JSON form), or `Json::Null`.
    pub set: Json,
    /// What is wrong, in words.
    pub message: String,
}

impl SpecRoundEndRefusal {
    fn new(code: SpecRoundEndRefusalCode, message: String) -> SpecRoundEndRefusal {
        SpecRoundEndRefusal {
            code,
            concerns: None,
            set: Json::Null,
            message,
        }
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("code".into(), Json::Str(self.code.name().into())),
            ("concerns".into(), opt_str(self.concerns.as_deref())),
            ("set".into(), self.set.clone()),
            ("message".into(), Json::Str(self.message.clone())),
        ])
    }
}

impl std::fmt::Display for SpecRoundEndRefusal {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "SpecRoundEndRefusal({}): {}",
            self.code.name(),
            self.message
        )
    }
}

fn opt_str(v: Option<&str>) -> Json {
    v.map(|s| Json::Str(s.to_string())).unwrap_or(Json::Null)
}

fn strs(v: &[String]) -> Json {
    Json::Array(v.iter().map(|s| Json::Str(s.clone())).collect())
}

fn obj(kv: Vec<(&str, Json)>) -> Json {
    Json::Object(kv.into_iter().map(|(k, v)| (k.to_string(), v)).collect())
}

/// The release a round of `prm` ends in: read and in work
/// (`prmInvalid`, `notInWork`, in that order).
pub fn spec_round_end_release(
    model: &SpecModel,
    prm: &SpecDocument,
) -> Result<SpecRelease, SpecRoundEndRefusal> {
    let release = spec_release_of_prm(model, prm).ok().flatten();
    let Some(release) = release else {
        return Err(SpecRoundEndRefusal::new(
            SpecRoundEndRefusalCode::PrmInvalid,
            "the release document holds no release (PRM)".into(),
        ));
    };
    if release.release.status.as_deref() != Some("inWork") {
        let label = release.label();
        return Err(SpecRoundEndRefusal {
            code: SpecRoundEndRefusalCode::NotInWork,
            concerns: Some(label.clone()),
            set: Json::Null,
            message: format!(
                "{} is {}, not in work: only a release in work ends review rounds",
                label,
                release
                    .release
                    .status
                    .as_deref()
                    .unwrap_or("without a status")
            ),
        });
    }
    Ok(release)
}

/// One change of the round: a [`SpecVersionChange`] of a document with its
/// attribution.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecRoundChange {
    /// The document (its set name).
    pub document: String,
    /// The change.
    pub change: SpecVersionChange,
    /// The section-id chain of the change's section (`SBP > REQS > FRE-REQU-1`).
    pub chain: String,
    /// The change items it serves.
    pub change_items: Vec<String>,
    /// Whether it was made without a mark.
    pub unattributed: bool,
    /// The section-id address of the embedded member, for its entries.
    pub embedded_section: Option<String>,
    /// The dependency update's planning writes among the embedded changes.
    pub planning: BTreeSet<usize>,
}

impl SpecRoundChange {
    /// The entry of the report's embedded section (`$defs/change`).
    pub fn to_report_entry(&self) -> Json {
        let c = &self.change;
        let mut out = vec![
            ("document", Json::Str(self.document.clone())),
            ("path", Json::Str(c.path.clone())),
            ("fromPath", opt_str(c.from_path.as_deref())),
            ("section", Json::Str(c.section.clone())),
            ("chain", Json::Str(self.chain.clone())),
            ("kind", Json::Str(c.kind.name().into())),
            ("what", Json::Str(c.what.name().into())),
            ("field", opt_str(c.field.as_deref())),
            ("sectionId", opt_str(c.section_id.as_deref())),
            ("changeItems", strs(&self.change_items)),
            ("unattributed", Json::Bool(self.unattributed)),
            ("old", opt_str(c.old_value.as_deref())),
            ("new", opt_str(c.new_value.as_deref())),
        ];
        if let Some(e) = &c.embedded {
            let entries = e
                .iter()
                .enumerate()
                .map(|(i, x)| {
                    let address = match (&x.key, &self.embedded_section) {
                        (Some(k), Some(s)) => Json::Str(SpecEmbeddedContent::entry_address(s, k)),
                        _ => Json::Null,
                    };
                    let mut o = vec![
                        ("kind", Json::Str(x.kind.name().into())),
                        ("key", opt_str(x.key.as_deref())),
                        ("address", address),
                        ("pointer", Json::Str(x.pointer.clone())),
                        ("old", x.old_value.clone()),
                        ("new", x.new_value.clone()),
                    ];
                    if self.planning.contains(&i) {
                        o.push(("planning", Json::Bool(true)));
                    }
                    obj(o)
                })
                .collect();
            out.push(("embedded", Json::Array(entries)));
        }
        obj(out)
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        self.to_report_entry()
    }
}

/// A section the round changed, as it stood and as it stands.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecRoundSection {
    /// Its number in the report (`CS-<n>`), from 1.
    pub number: usize,
    /// The document.
    pub document: String,
    /// The section's path.
    pub path: String,
    /// Its section-id chain.
    pub chain: String,
    /// The section's own part of the rendition at the round start.
    pub start: Option<String>,
    /// The same, as the section stands now.
    pub now: Option<String>,
    /// The changes of the section, by their index in [`SpecRoundEnd::changes`].
    pub changes: Vec<usize>,
}

impl SpecRoundSection {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("number", Json::Int(self.number as i64)),
            ("document", Json::Str(self.document.clone())),
            ("path", Json::Str(self.path.clone())),
            ("chain", Json::Str(self.chain.clone())),
            ("start", opt_str(self.start.as_deref())),
            ("now", opt_str(self.now.as_deref())),
            (
                "changes",
                Json::Array(self.changes.iter().map(|i| Json::Int(*i as i64)).collect()),
            ),
        ])
    }
}

/// A value whose release change marks [`round_end`] removed.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecRemovedMarks {
    /// The value's path.
    pub path: String,
    /// A form field's name, `@headline` for a headline, `None` for content.
    pub field: Option<String>,
}

impl SpecRemovedMarks {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("path", Json::Str(self.path.clone())),
            ("field", opt_str(self.field.as_deref())),
        ])
    }
}

/// One planning write of the dependency update.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecPlanningWrite {
    /// The document.
    pub document: String,
    /// The path of the embedded member.
    pub path: String,
    /// The member's section id (`DEPCH`), or `None`.
    pub section: Option<String>,
    /// The embedded change.
    pub change: SpecEmbeddedChange,
}

impl SpecPlanningWrite {
    /// The entry's address (`DEPCH#DEP-2`), or `None`.
    pub fn address(&self) -> Option<String> {
        match (&self.section, &self.change.key) {
            (Some(s), Some(k)) => Some(SpecEmbeddedContent::entry_address(s, k)),
            _ => None,
        }
    }

    /// The entry of the report's `planningWrites`.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("document", Json::Str(self.document.clone())),
            ("path", Json::Str(self.path.clone())),
            ("section", opt_str(self.section.as_deref())),
            ("key", opt_str(self.change.key.as_deref())),
            ("address", opt_str(self.address().as_deref())),
            ("pointer", Json::Str(self.change.pointer.clone())),
            ("kind", Json::Str(self.change.kind.name().into())),
            ("old", self.change.old_value.clone()),
            ("new", self.change.new_value.clone()),
        ])
    }
}

/// What [`round_end`] answers.
#[derive(Debug, Clone)]
pub struct SpecRoundEnd {
    /// The release part the report names: `product`, `version`, `kind`.
    pub release: Vec<(String, Option<String>)>,
    /// The round's name (`round-2`).
    pub round: String,
    /// The review's step, or `None`.
    pub step: Option<String>,
    /// The commit the round started at.
    pub from_commit: String,
    /// The commit it ends at.
    pub to_commit: String,
    /// The documents compared, by name.
    pub documents: Vec<String>,
    /// Every change, document by document.
    pub changes: Vec<SpecRoundChange>,
    /// The changed sections, in the order of their first change.
    pub sections: Vec<SpecRoundSection>,
    /// The dependency update's planning writes.
    pub planning_writes: Vec<SpecPlanningWrite>,
    /// The report's embedded value.
    pub data: Json,
    /// The report: a DocSpecs Markdown document, ending with a line break.
    pub report: String,
    /// The files whose release change marks were removed, with their
    /// documents (only files that held a mark).
    pub cleaned: Vec<(String, SpecDocument)>,
    /// Per file of `cleaned`, the values whose marks were removed.
    pub removed: Vec<(String, Vec<SpecRemovedMarks>)>,
}

impl SpecRoundEnd {
    /// How many changes were made without a mark.
    pub fn unattributed_count(&self) -> usize {
        self.changes.iter().filter(|c| c.unattributed).count()
    }

    /// The release part as a JSON object.
    pub fn release_json(&self) -> Json {
        Json::Object(
            self.release
                .iter()
                .map(|(k, v)| (k.clone(), opt_str(v.as_deref())))
                .collect(),
        )
    }

    /// The canonical JSON form (without the report's text and the documents).
    pub fn to_json(&self) -> Json {
        let mut out = vec![
            ("release", self.release_json()),
            ("round", Json::Str(self.round.clone())),
            ("step", opt_str(self.step.as_deref())),
            ("fromCommit", Json::Str(self.from_commit.clone())),
            ("toCommit", Json::Str(self.to_commit.clone())),
            ("documents", strs(&self.documents)),
            (
                "changes",
                Json::Array(self.changes.iter().map(|c| c.to_json()).collect()),
            ),
            (
                "sections",
                Json::Array(self.sections.iter().map(|s| s.to_json()).collect()),
            ),
        ];
        if !self.planning_writes.is_empty() {
            out.push((
                "planningWrites",
                Json::Array(self.planning_writes.iter().map(|w| w.to_json()).collect()),
            ));
        }
        out.push(("unattributed", Json::Int(self.unattributed_count() as i64)));
        out.push((
            "removed",
            Json::Object(
                self.removed
                    .iter()
                    .map(|(k, v)| {
                        (
                            k.clone(),
                            Json::Array(v.iter().map(|r| r.to_json()).collect()),
                        )
                    })
                    .collect(),
            ),
        ));
        obj(out)
    }
}

/// The inputs of [`round_end`] beside the model and the documents.
#[derive(Debug, Clone, Copy)]
pub struct SpecRoundEndOptions<'a> {
    /// The round's name (`round-2`).
    pub round: &'a str,
    /// The review's step, or `None`.
    pub step: Option<&'a str>,
    /// The commit the round started at.
    pub from_commit: &'a str,
    /// The commit it ends at.
    pub to_commit: &'a str,
    /// Only the report: no mark is removed.
    pub report_only: bool,
    /// The resolver of the embedded members' schemas (default: the bundled
    /// copies).
    pub schemas: Option<&'a SpecSchemaResolver>,
}

fn assemble<'m>(
    model: &'m SpecModel,
    docs: Vec<(String, SpecDocument)>,
    code: SpecRoundEndRefusalCode,
    what: &str,
) -> Result<SpecDocumentSet<'m>, SpecRoundEndRefusal> {
    SpecDocumentSet::from_fragments(model, docs).map_err(|e| SpecRoundEndRefusal {
        code,
        concerns: None,
        set: e.to_json(),
        message: format!(
            "the documents {} do not form a document set: {}",
            what, e.message
        ),
    })
}

/// Ends the round of the release `prm` (`tom_specs_release_cycles.md`
/// §RCY-MRK-RND): the release checked ([`spec_round_end_release`]); `from`
/// and `to` assembled per root and each document compared with its earlier
/// version; each change with its change items and attribution; the report;
/// unless `report_only`, every release change mark of `to`'s files accepted
/// ([`spec_release_view`]).
pub fn round_end(
    model: &SpecModel,
    prm: &SpecDocument,
    from: Vec<(String, SpecDocument)>,
    to: Vec<(String, SpecDocument)>,
    options: &SpecRoundEndOptions<'_>,
) -> Result<SpecRoundEnd, SpecRoundEndRefusal> {
    let release = spec_round_end_release(model, prm)?;
    let from_set = assemble(
        model,
        from,
        SpecRoundEndRefusalCode::FromDocuments,
        "at the round start",
    )?;
    let to_set = assemble(
        model,
        to.clone(),
        SpecRoundEndRefusalCode::ToDocuments,
        "now",
    )?;
    let default_resolver;
    let resolver = match options.schemas {
        Some(r) => r,
        None => {
            default_resolver = SpecSchemaResolver::default();
            &default_resolver
        }
    };
    let compared = compare_sets(
        model,
        resolver,
        &from_set,
        &to_set,
        release.release.kind.as_deref() != Some("initial"),
        false,
    );

    let mut cleaned = Vec::new();
    let mut removed = Vec::new();
    if !options.report_only {
        for (file, doc) in &to {
            let values = marked_values(doc);
            if values.is_empty() {
                continue;
            }
            let mut view = spec_release_view(doc, Some(model), Some(resolver));
            view.set_embedded_binding(doc.embedded_binding());
            cleaned.push((file.clone(), view));
            removed.push((file.clone(), values));
        }
    }

    let rel = &release.release;
    let release_part = vec![
        ("product".to_string(), rel.product.clone()),
        ("version".to_string(), rel.version.clone()),
        ("kind".to_string(), rel.kind.clone()),
    ];
    let mut data = vec![
        ("kind", Json::Str("round".into())),
        (
            "product",
            Json::Str(rel.product.clone().unwrap_or_default()),
        ),
        (
            "version",
            Json::Str(rel.version.clone().unwrap_or_default()),
        ),
        ("round", Json::Str(options.round.into())),
        ("step", opt_str(options.step)),
        ("fromCommit", Json::Str(options.from_commit.into())),
        ("toCommit", Json::Str(options.to_commit.into())),
    ];
    data.extend(data_tail(&compared));
    let data = obj(data);
    let report = report_text(
        &release_part,
        &ReportHead {
            kind: "round",
            base: None,
            round: Some(options.round),
            step: options.step,
            from_commit: Some(options.from_commit),
            to_commit: Some(options.to_commit),
        },
        &compared,
        &data,
    );
    Ok(SpecRoundEnd {
        release: release_part,
        round: options.round.to_string(),
        step: options.step.map(str::to_string),
        from_commit: options.from_commit.to_string(),
        to_commit: options.to_commit.to_string(),
        documents: compared.documents,
        changes: compared.changes,
        sections: compared.sections,
        planning_writes: compared.planning_writes,
        data,
        report,
        cleaned,
        removed,
    })
}

/// The `documents`, `summary`, `changes` and `planningWrites` of a report's
/// embedded value.
fn data_tail(c: &Compared) -> Vec<(&'static str, Json)> {
    let mut summary = vec![
        ("changes", Json::Int(c.changes.len() as i64)),
        ("sections", Json::Int(c.sections.len() as i64)),
        (
            "unattributed",
            Json::Int(c.changes.iter().filter(|x| x.unattributed).count() as i64),
        ),
    ];
    if !c.planning_writes.is_empty() {
        summary.push(("planningWrites", Json::Int(c.planning_writes.len() as i64)));
    }
    let mut out = vec![
        ("documents", strs(&c.documents)),
        ("summary", obj(summary)),
        (
            "changes",
            Json::Array(c.changes.iter().map(|x| x.to_report_entry()).collect()),
        ),
    ];
    if !c.planning_writes.is_empty() {
        out.push((
            "planningWrites",
            Json::Array(c.planning_writes.iter().map(|w| w.to_json()).collect()),
        ));
    }
    out
}

/// The base-to-release report of a release (`kind: base-to-release`): the
/// release's documents `release` compared with its base release's `base`
/// value by value, each change with the change items its section's heading
/// change ids name, unattributed when it names none (never in the initial
/// development). Refused `fromDocuments` for the base, `toDocuments` for
/// the release.
#[allow(clippy::too_many_arguments)]
pub fn base_to_release_report(
    model: &SpecModel,
    base: Vec<(String, SpecDocument)>,
    release: Vec<(String, SpecDocument)>,
    product: &str,
    version: &str,
    kind: Option<&str>,
    base_version: Option<&str>,
    schemas: Option<&SpecSchemaResolver>,
) -> Result<SpecRoundEnd, SpecRoundEndRefusal> {
    let from_set = assemble(
        model,
        base,
        SpecRoundEndRefusalCode::FromDocuments,
        "of the base",
    )?;
    let to_set = assemble(
        model,
        release,
        SpecRoundEndRefusalCode::ToDocuments,
        "of the release",
    )?;
    let default_resolver;
    let resolver = match schemas {
        Some(r) => r,
        None => {
            default_resolver = SpecSchemaResolver::default();
            &default_resolver
        }
    };
    let compared = compare_sets(
        model,
        resolver,
        &from_set,
        &to_set,
        kind != Some("initial"),
        true,
    );
    let release_part = vec![
        ("product".to_string(), Some(product.to_string())),
        ("version".to_string(), Some(version.to_string())),
        ("kind".to_string(), kind.map(str::to_string)),
    ];
    let mut data = vec![
        ("kind", Json::Str("base-to-release".into())),
        ("product", Json::Str(product.into())),
        ("version", Json::Str(version.into())),
    ];
    if let Some(b) = base_version {
        data.push(("base", Json::Str(b.into())));
    }
    data.extend(data_tail(&compared));
    let data = obj(data);
    let report = report_text(
        &release_part,
        &ReportHead {
            kind: "base-to-release",
            base: base_version,
            round: None,
            step: None,
            from_commit: None,
            to_commit: None,
        },
        &compared,
        &data,
    );
    Ok(SpecRoundEnd {
        release: release_part,
        round: "base-to-release".into(),
        step: None,
        from_commit: String::new(),
        to_commit: String::new(),
        documents: compared.documents,
        changes: compared.changes,
        sections: compared.sections,
        planning_writes: compared.planning_writes,
        data,
        report,
        cleaned: Vec::new(),
        removed: Vec::new(),
    })
}

struct Compared {
    documents: Vec<String>,
    changes: Vec<SpecRoundChange>,
    sections: Vec<SpecRoundSection>,
    planning_writes: Vec<SpecPlanningWrite>,
}

/// The changes and changed sections of `to_set` against `from_set`,
/// documents matched by root.
fn compare_sets(
    model: &SpecModel,
    resolver: &SpecSchemaResolver,
    from_set: &SpecDocumentSet<'_>,
    to_set: &SpecDocumentSet<'_>,
    attributing: bool,
    by_heading_ids: bool,
) -> Compared {
    let refl = SpecReflection::new(model);
    let empty = SpecDocument::new();
    let mut pairs: Vec<(String, String, &SpecDocument, &SpecDocument)> = Vec::new();
    for name in to_set.names() {
        let root = to_set.root_of(&name);
        let before = from_set
            .name_of(&root)
            .and_then(|o| from_set.get(&o))
            .unwrap_or(&empty);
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

    let mut changes: Vec<SpecRoundChange> = Vec::new();
    let mut sections: Vec<SpecRoundSection> = Vec::new();
    let mut planning_writes: Vec<SpecPlanningWrite> = Vec::new();
    for (name, root_type, before, after) in &pairs {
        let comparison = compare_spec_versions(
            before,
            after,
            Some(model),
            SpecCompareView::Release,
            Some(resolver),
        );
        if comparison.is_empty() {
            continue;
        }
        let Ok(root) = model.root_by_type(root_type) else {
            continue;
        };
        let render = |d: &SpecDocument| {
            if d.is_empty() {
                None
            } else {
                SpecDocumentMarkdown::new(model, d)
                    .export_root_with_map(root)
                    .ok()
            }
        };
        let from_chunks = Chunks::new(render(before), refl.root_segment(root));
        let to_chunks = Chunks::new(render(after), refl.root_segment(root));

        let mut by_section: HashMap<String, usize> = HashMap::new();
        for c in &comparison.changes {
            let removed = c.kind == SpecVersionChangeKind::Removed;
            let holder = if removed { *before } else { *after };
            let planning = match &c.embedded {
                None => BTreeSet::new(),
                Some(e) => {
                    spec_planning_writes(spec_embedded_content_at(model, &c.path).as_ref(), e)
                }
            };
            if !planning.is_empty() {
                let embedded = c.embedded.as_ref().expect("planning writes are embedded");
                let section = spec_embedded_section_id(model, holder, &c.path);
                for i in &planning {
                    planning_writes.push(SpecPlanningWrite {
                        document: name.clone(),
                        path: c.path.clone(),
                        section: Some(section.clone()),
                        change: embedded[*i].clone(),
                    });
                }
                if planning.len() == embedded.len() {
                    continue;
                }
            }
            let attribution = if by_heading_ids && is_value(c) {
                attribute_by_heading(c, holder)
            } else {
                attribute(model, resolver, c, after, &comparison.renamed)
            };
            let chunks = if removed { &from_chunks } else { &to_chunks };
            let chain = chunks.chain(&c.section, c.section_id.as_deref());
            let index = changes.len();
            changes.push(SpecRoundChange {
                document: name.clone(),
                change: c.clone(),
                chain: chain.clone(),
                change_items: attribution.0,
                unattributed: attributing && attribution.1,
                embedded_section: c
                    .embedded
                    .as_ref()
                    .map(|_| spec_embedded_section_id(model, holder, &c.path)),
                planning,
            });
            let key = c.section.clone();
            if let Some(at) = by_section.get(&key) {
                sections[*at].changes.push(index);
                continue;
            }
            by_section.insert(key.clone(), sections.len());
            let from_section = from_section_of(c);
            let is_item = c.what == SpecVersionValueKind::Item;
            let now_path = if removed {
                new_path(&comparison, &key)
            } else {
                key.clone()
            };
            let existed_before = !(is_item && c.kind == SpecVersionChangeKind::Added)
                && from_section
                    .as_deref()
                    .is_some_and(|f| before.has_values_under(f));
            let exists_now = !(is_item && removed) && after.has_values_under(&now_path);
            sections.push(SpecRoundSection {
                number: sections.len() + 1,
                document: name.clone(),
                path: key,
                chain,
                start: if existed_before {
                    from_chunks.chunk(from_section.as_deref().unwrap_or(""))
                } else {
                    None
                },
                now: if exists_now {
                    to_chunks.chunk(&now_path)
                } else {
                    None
                },
                changes: vec![index],
            });
        }
    }
    Compared {
        documents: pairs.iter().map(|p| p.0.clone()).collect(),
        changes,
        sections,
        planning_writes,
    }
}

/// The later path of the earlier path `path`.
fn new_path(comparison: &SpecVersionComparison, path: &str) -> String {
    renamed_path(&comparison.renamed, path)
}

/// The section of `c` in the earlier version; `None` when it has none there.
fn from_section_of(c: &SpecVersionChange) -> Option<String> {
    let from = c.from_path.as_deref()?;
    Some(match c.what {
        SpecVersionValueKind::Content | SpecVersionValueKind::FormField => {
            spec_change_section_of(from)
        }
        _ => from.to_string(),
    })
}

/// The values of `doc` holding a release change mark, in path order.
fn marked_values(doc: &SpecDocument) -> Vec<SpecRemovedMarks> {
    let mut out = Vec::new();
    let mut cps = doc.content_paths();
    cps.sort();
    for p in cps {
        if has_release_change_marks(&doc.content_or(&p)) {
            out.push(SpecRemovedMarks {
                path: p,
                field: None,
            });
        }
    }
    let mut fps = doc.form_paths();
    fps.sort();
    for p in fps {
        let mut names = doc.form_field_names(&p);
        names.sort();
        for f in names {
            if has_release_change_marks(&doc.form_field_or(&p, &f)) {
                out.push(SpecRemovedMarks {
                    path: p.clone(),
                    field: Some(f),
                });
            }
        }
    }
    let mut hps = doc.headline_paths();
    hps.sort();
    for p in hps {
        if has_release_change_marks(&doc.headline_or(&p)) {
            out.push(SpecRemovedMarks {
                path: p,
                field: Some(K_SPEC_HEADLINE_FIELD.to_string()),
            });
        }
    }
    out.sort_by(|a, b| {
        a.path.cmp(&b.path).then_with(|| {
            a.field
                .as_deref()
                .unwrap_or("")
                .cmp(b.field.as_deref().unwrap_or(""))
        })
    });
    out
}

/// The change items of `text`'s release change marks, in order, each once.
fn tokens(text: Option<&str>) -> Vec<String> {
    let Some(text) = text.filter(|t| t.contains("{#")) else {
        return Vec::new();
    };
    let mut out: Vec<String> = Vec::new();
    for m in review_marks(text) {
        if !m.release_change {
            continue;
        }
        for i in m.change_items {
            if !out.contains(&i) {
                out.push(i);
            }
        }
    }
    out
}

fn is_value(c: &SpecVersionChange) -> bool {
    matches!(
        c.what,
        SpecVersionValueKind::Content
            | SpecVersionValueKind::FormField
            | SpecVersionValueKind::Headline
    )
}

fn merged(a: &[String], b: &[String]) -> Vec<String> {
    let mut out = a.to_vec();
    for x in b {
        if !a.contains(x) {
            out.push(x.clone());
        }
    }
    out
}

/// A value change of a base-to-release report: the release change marks
/// still in it and the heading change ids of its section in `holder`.
fn attribute_by_heading(c: &SpecVersionChange, holder: &SpecDocument) -> (Vec<String>, bool) {
    let mut items = tokens(c.new_value.as_deref());
    for i in holder.changes(&c.section).unwrap_or_default() {
        if !items.contains(&i) {
            items.push(i);
        }
    }
    let none = items.is_empty();
    (items, none)
}

fn attribute(
    model: &SpecModel,
    resolver: &SpecSchemaResolver,
    c: &SpecVersionChange,
    after: &SpecDocument,
    renamed: &[(String, String)],
) -> (Vec<String>, bool) {
    let ids = |path: &str| after.changes(path).unwrap_or_default();
    match c.what {
        SpecVersionValueKind::Content
        | SpecVersionValueKind::FormField
        | SpecVersionValueKind::Headline => {
            let toks = tokens(c.new_value.as_deref());
            let def = if c.what == SpecVersionValueKind::Content {
                spec_embedded_content_at(model, &c.path)
            } else {
                None
            };
            let orig_new = spec_round_original_text(c.new_value.as_deref().unwrap_or(""));
            let orig_old = spec_round_original_text(c.old_value.as_deref().unwrap_or(""));
            if let Some(def) = &def {
                if !orig_new.is_empty() && !orig_old.is_empty() {
                    let pn = parse_embedded_yaml(&orig_new);
                    let po = parse_embedded_yaml(&orig_old);
                    if pn.ok() && po.ok() {
                        let all =
                            diff_embedded_values(&po.value, &pn.value, def.item_key.as_deref());
                        let planning = spec_planning_writes(Some(def), &all);
                        let rest: Vec<&SpecEmbeddedChange> = all
                            .iter()
                            .enumerate()
                            .filter(|(i, _)| !planning.contains(i))
                            .map(|(_, x)| x)
                            .collect();
                        let heading = ids(&c.section);
                        let items = merged(&toks, &heading);
                        if rest.is_empty() {
                            return (items, false);
                        }
                        let mut unmarked_prose = false;
                        let mut recorded_only = false;
                        for r in rest {
                            if r.kind == SpecVersionChangeKind::Changed
                                && matches!(r.old_value, Json::Str(_))
                                && matches!(r.new_value, Json::Str(_))
                                && is_prose_at(
                                    embedded_schema_view(Some(def), resolver),
                                    &r.pointer,
                                    def.item_key.is_some(),
                                )
                            {
                                unmarked_prose = true;
                            } else {
                                recorded_only = true;
                            }
                        }
                        return (
                            items,
                            unmarked_prose || (recorded_only && heading.is_empty()),
                        );
                    }
                }
            }
            let changed = orig_new != orig_old;
            (toks, changed)
        }
        SpecVersionValueKind::CodeSpec
        | SpecVersionValueKind::Units
        | SpecVersionValueKind::ItemId => {
            let items = ids(&c.section);
            let none = items.is_empty();
            (items, none)
        }
        SpecVersionValueKind::Item => {
            let items = if c.kind == SpecVersionChangeKind::Added {
                ids(&c.path)
            } else {
                match spec_list_of_item(&c.path) {
                    None => Vec::new(),
                    Some(list) => ids(&renamed_path(renamed, &list)),
                }
            };
            let none = items.is_empty();
            (items, none)
        }
        SpecVersionValueKind::Order => {
            let mut items = ids(&c.path);
            for i in after.list_items(&c.path) {
                items = merged(&items, &ids(&i));
            }
            let none = items.is_empty();
            (items, none)
        }
    }
}

/// Whether the place `pointer` of an embedded value (inside one entry when
/// `keyed`) is prose by its schema.
fn is_prose_at(view: Option<SpecSchemaView<'_>>, pointer: &str, keyed: bool) -> bool {
    let mut v = if keyed {
        view.and_then(|v| v.items())
    } else {
        view
    };
    if pointer.is_empty() {
        return false;
    }
    for raw in pointer[1..].split('/') {
        let key = raw.replace("~1", "/").replace("~0", "~");
        v = match v {
            None => return false,
            Some(x) => x.child(&key),
        };
        if v.is_none() {
            return false;
        }
    }
    v.is_some_and(|x| x.is_prose())
}

/// The section-id chain of the section `section` of `document` (a document
/// of `model`) as a round report names a changed section; `None` when no
/// root of `model` has `section`'s first segment.
pub fn spec_section_chain(
    model: &SpecModel,
    document: &SpecDocument,
    section: &str,
) -> Option<String> {
    let refl = SpecReflection::new(model);
    let root = refl.root_for_segment(section.split('/').next().unwrap_or(""))?;
    let view = if document.is_empty() {
        None
    } else {
        SpecDocumentMarkdown::new(model, document)
            .export_root_with_map(root)
            .ok()
    };
    Some(Chunks::new(view, refl.root_segment(root)).chain(
        section,
        spec_list_item_section_id(model, document, section).as_deref(),
    ))
}

/// A document's rendition cut into its sections' parts.
struct Chunks {
    rendition: Option<SpecMarkdownRendition>,
    root_segment: String,
    lines: Vec<String>,
    heading_lines: Vec<usize>,
}

impl Chunks {
    fn new(rendition: Option<SpecMarkdownRendition>, root_segment: String) -> Chunks {
        let lines = rendition
            .as_ref()
            .map(|r| r.markdown.split('\n').map(str::to_string).collect())
            .unwrap_or_default();
        let heading_lines = rendition
            .as_ref()
            .map(|r| r.heading_paths.keys().copied().collect())
            .unwrap_or_default();
        Chunks {
            rendition,
            root_segment,
            lines,
            heading_lines,
        }
    }

    fn line_of(&self, path: &str) -> usize {
        let Some(r) = &self.rendition else { return 0 };
        let mut best = 0;
        let mut best_len: i64 = -1;
        for l in &self.heading_lines {
            let hp = &r.heading_paths[l];
            if covers(hp, path) && hp.len() as i64 > best_len {
                best = *l;
                best_len = hp.len() as i64;
            }
        }
        best
    }

    fn chain(&self, path: &str, section_id: Option<&str>) -> String {
        let line = self.line_of(path);
        if line == 0 {
            return section_id.unwrap_or(&self.root_segment).to_string();
        }
        let r = self.rendition.as_ref().expect("a rendition");
        let mut ids: Vec<String> = Vec::new();
        let mut level = heading_level(&self.lines[line - 1]);
        ids.push(heading_id(&self.lines[line - 1]).unwrap_or_default());
        let mut l = line - 1;
        while l >= 1 && level > 1 {
            if r.heading_paths.contains_key(&l) {
                let lv = heading_level(&self.lines[l - 1]);
                if lv > 0 && lv < level {
                    ids.insert(0, heading_id(&self.lines[l - 1]).unwrap_or_default());
                    level = lv;
                }
            }
            l -= 1;
        }
        let own = &r.heading_paths[&line];
        if own != path {
            if let Some(s) = section_id {
                ids.push(s.to_string());
            }
        }
        ids.join(" > ")
    }

    fn chunk(&self, path: &str) -> Option<String> {
        let line = self.line_of(path);
        if line == 0 {
            return None;
        }
        let next = self.heading_lines.iter().copied().find(|l| *l > line);
        let end = match next {
            None => self.lines.len(),
            Some(n) => n - 1,
        };
        let mut part: Vec<&str> = self.lines[line - 1..end]
            .iter()
            .map(String::as_str)
            .collect();
        while part.last().is_some_and(|l| l.trim().is_empty()) {
            part.pop();
        }
        Some(part.join("\n"))
    }
}

/// Whether the heading of `heading` holds `path`: the path itself, a path
/// below it, or (a list's heading) one of its items and below.
fn covers(heading: &str, path: &str) -> bool {
    if path == heading || (path.starts_with(heading) && path[heading.len()..].starts_with('/')) {
        return true;
    }
    let Some(rest) = path.strip_prefix(heading).and_then(|r| r.strip_prefix('-')) else {
        return false;
    };
    let digits = rest.bytes().take_while(|b| b.is_ascii_digit()).count();
    digits > 0 && (digits == rest.len() || rest.as_bytes()[digits] == b'/')
}

/// The level of a heading line (`#…` or a styled div); 0 for none.
fn heading_level(line: &str) -> usize {
    let hashes = line.bytes().take_while(|b| *b == b'#').count();
    if hashes > 0 && line.as_bytes().get(hashes) == Some(&b' ') {
        return hashes;
    }
    if let Some(rest) = line.strip_prefix("<div class=\"heading") {
        let digits: String = rest.chars().take_while(|c| c.is_ascii_digit()).collect();
        if !digits.is_empty() && rest[digits.len()..].starts_with('"') {
            return digits.parse().unwrap_or(0);
        }
    }
    0
}

/// The id of a heading line's key-value region (`<!--[ID]`).
pub(crate) fn heading_id(line: &str) -> Option<String> {
    let start = line.find("<!--[")? + 5;
    let rest = &line[start..];
    let end = rest.find(']')?;
    if end == 0 {
        return None;
    }
    Some(rest[..end].to_string())
}

// ---------------------------------------------------------------------------
// The report
// ---------------------------------------------------------------------------

/// A fenced block of `language` around `text`.
fn fenced(language: &str, text: &str) -> String {
    let mut longest = 0;
    for line in text.split('\n') {
        let n = line.trim_start().bytes().take_while(|b| *b == b'`').count();
        longest = longest.max(n);
    }
    let fence = "`".repeat((longest + 1).max(3));
    format!("{}{}\n{}\n{}", fence, language, text, fence)
}

/// How a change reads in a section's `Changes:` field.
fn describe(rc: &SpecRoundChange) -> String {
    let c = &rc.change;
    let what = match c.what {
        SpecVersionValueKind::Content => "content".to_string(),
        SpecVersionValueKind::FormField => {
            format!("form field {}", c.field.as_deref().unwrap_or("null"))
        }
        SpecVersionValueKind::Headline => "headline".to_string(),
        SpecVersionValueKind::CodeSpec => "codeSpec".to_string(),
        SpecVersionValueKind::Units => "units".to_string(),
        SpecVersionValueKind::Item => {
            format!("item {}", c.section_id.as_deref().unwrap_or(&c.path))
        }
        SpecVersionValueKind::ItemId => "section id".to_string(),
        SpecVersionValueKind::Order => "order".to_string(),
    };
    let items = if rc.change_items.is_empty() {
        String::new()
    } else {
        format!(" ({})", rc.change_items.join(", "))
    };
    format!(
        "{} {}{}{}",
        c.kind.name(),
        what,
        items,
        if rc.unattributed {
            ", unattributed"
        } else {
            ""
        }
    )
}

struct ReportHead<'a> {
    kind: &'a str,
    base: Option<&'a str>,
    round: Option<&'a str>,
    step: Option<&'a str>,
    from_commit: Option<&'a str>,
    to_commit: Option<&'a str>,
}

fn release_field<'a>(release: &'a [(String, Option<String>)], key: &str) -> &'a str {
    release
        .iter()
        .find(|(k, _)| k == key)
        .and_then(|(_, v)| v.as_deref())
        .unwrap_or("")
}

fn report_text(
    release: &[(String, Option<String>)],
    head: &ReportHead<'_>,
    c: &Compared,
    data: &Json,
) -> String {
    let changes = &c.changes;
    let sections = &c.sections;
    let planning_writes = &c.planning_writes;
    let unattributed = changes.iter().filter(|x| x.unattributed).count();
    let is_round = head.kind == "round";
    let planning = !planning_writes.is_empty();
    let product = release_field(release, "product");
    let version = release_field(release, "version");
    let mut b = String::new();
    let mut w = |s: &str| {
        b.push_str(s);
        b.push('\n');
    };
    w(&format!(
        "<!-- docspec: {} -->",
        if planning {
            K_CHANGE_REPORT_PLANNING_DOC_SPEC
        } else {
            K_CHANGE_REPORT_DOC_SPEC
        }
    ));
    w(&format!(
        "# <!--[CHANGE-REPORT]--> Change Report {}: {} {}",
        if is_round {
            head.round.unwrap_or("null")
        } else {
            head.kind
        },
        product,
        version
    ));
    w("");
    w("## <!--[REPORT]--> Report");
    w("");
    w(&format!("Kind: {}", head.kind));
    w(&format!("Product: {}", product));
    w(&format!("Version: {}", version));
    if !is_round {
        w(&format!("Base: {}", head.base.unwrap_or("-")));
    }
    if let Some(r) = head.round {
        w(&format!("Round: {}", r));
    }
    if let Some(s) = head.step {
        w(&format!("Step: {}", s));
    }
    if let Some(f) = head.from_commit {
        w(&format!("FromCommit: {}", f));
    }
    if let Some(t) = head.to_commit {
        w(&format!("ToCommit: {}", t));
    }
    w(&format!(
        "Documents: {}",
        if c.documents.is_empty() {
            "-".to_string()
        } else {
            c.documents.join(", ")
        }
    ));
    w(&format!(
        "Summary: {} change(s) in {} section(s), {} unattributed{}",
        changes.len(),
        sections.len(),
        unattributed,
        if planning {
            format!(", {} planning write(s)", planning_writes.len())
        } else {
            String::new()
        }
    ));
    w("");
    w("## <!--[SECTIONS]--> Changed Sections");
    w("");
    w(if sections.is_empty() {
        if is_round {
            "The round changed no section."
        } else {
            "The release changed no section of its base."
        }
    } else if is_round {
        "Every section the round changed, as it stood at the round start and as it stands now, \
         with all its markers."
    } else {
        "Every section the release changed, as it stood in the base and as it stands in the \
         release, with its heading change ids."
    });
    for s in sections {
        let own: Vec<&SpecRoundChange> = s.changes.iter().map(|i| &changes[*i]).collect();
        let mut items: Vec<String> = Vec::new();
        for x in &own {
            for i in &x.change_items {
                if !items.contains(i) {
                    items.push(i.clone());
                }
            }
        }
        w("");
        w(&format!(
            "### <!--[CS-{}]--> {}: {}",
            s.number, s.document, s.chain
        ));
        w("");
        w(&format!("Document: {}", s.document));
        w(&format!("Path: {}", s.path));
        w(&format!(
            "ChangeItems: {}",
            if items.is_empty() {
                "-".to_string()
            } else {
                items.join(", ")
            }
        ));
        w(&format!(
            "Unattributed: {}",
            own.iter().filter(|x| x.unattributed).count()
        ));
        w(&format!(
            "Changes: {}",
            own.iter()
                .map(|x| describe(x))
                .collect::<Vec<_>>()
                .join("; ")
        ));
        if let Some(start) = &s.start {
            w("");
            w(&format!(
                "#### <!--[START-{}]--> {}",
                s.number,
                if is_round {
                    "At the Round Start"
                } else {
                    "In the Base"
                }
            ));
            w("");
            w(&fenced("markdown", start));
        }
        if let Some(now) = &s.now {
            w("");
            w(&format!(
                "#### <!--[NOW-{}]--> {}",
                s.number,
                if is_round { "Now" } else { "In the Release" }
            ));
            w("");
            w(&fenced("markdown", now));
        }
    }
    if planning {
        w("");
        w("## <!--[PLANNING]--> Planning Writes");
        w("");
        w(
            "The dependency update's planning writes, apart from the specification's changes: \
           never change marks, never unattributed.",
        );
        w("");
        for pw in planning_writes {
            let ch = &pw.change;
            w(&format!(
                "- {}: {} `{}` {}: {} → {}",
                pw.document,
                pw.address()
                    .or_else(|| ch.key.clone())
                    .unwrap_or_else(|| "null".into()),
                ch.pointer,
                ch.kind.name(),
                spec_json_encode(&ch.old_value),
                spec_json_encode(&ch.new_value)
            ));
        }
    }
    w("");
    w("## <!--[CHANGES]--> Changes");
    w("");
    w(&embedded_yaml_fence(&write_embedded_yaml(data, None)));
    b
}
