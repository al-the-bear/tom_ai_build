//! A release's change report (BP-9, `tom_specs_release_cycles.md`
//! §RCY-MRK-REP) — the port of the Dart reference's
//! `spec_release_report.dart`: the round reports in the order given, the
//! base-to-release report ([`base_to_release_report`]), the completeness
//! check (`escapedChange`) and the index (`change-report/1.1`, `kind:
//! release`). Finding the reports and writing the files are the caller's.

use std::collections::HashSet;

use crate::json::Json;
use crate::spec_diff::{spec_diff, SpecDiff, SpecDiffOptions, SpecDiffRefusal};
use crate::spec_document::SpecDocument;
use crate::spec_json_schema::SpecSchemaResolver;
use crate::spec_model::SpecModel;
use crate::spec_round_end::{
    base_to_release_report, SpecRoundChange, SpecRoundEnd, SpecRoundEndRefusal,
    K_CHANGE_REPORT_PLANNING_DOC_SPEC,
};
use crate::spec_section_history::{
    SpecChangeReport, SpecSectionHistoryRefusal, SpecSectionHistoryRefusalCode,
};

/// The DocSpecs schema of a release's change report index.
pub const K_RELEASE_REPORT_INDEX_DOC_SPEC: &str = "change-report/1.1";

fn is_release_fact(path: &str) -> bool {
    path == "PRM/release" || path.starts_with("PRM/release/")
}

/// A change from the base that no round report covers (`escapedChange`).
#[derive(Debug, Clone, PartialEq)]
pub struct SpecEscapedChange {
    /// The change of the base-to-release report.
    pub change: SpecRoundChange,
}

impl SpecEscapedChange {
    /// The message naming it.
    pub fn message(&self) -> String {
        let c = &self.change.change;
        format!(
            "the {} {} at {}{} in {} is in no round report",
            c.kind.name(),
            c.what.name(),
            c.path,
            match &c.field {
                None => String::new(),
                Some(f) => format!(" ({})", f),
            },
            self.change.document
        )
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        let c = &self.change.change;
        Json::Object(vec![
            ("code".into(), Json::Str("escapedChange".into())),
            ("document".into(), Json::Str(self.change.document.clone())),
            ("path".into(), Json::Str(c.path.clone())),
            (
                "field".into(),
                c.field.clone().map_or(Json::Null, Json::Str),
            ),
            ("kind".into(), Json::Str(c.kind.name().into())),
            ("what".into(), Json::Str(c.what.name().into())),
            ("message".into(), Json::Str(self.message())),
        ])
    }
}

/// A part of the generated artefacts the report covers.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecReleaseArtefactPart {
    /// The part (`extracts`, `ir`, ...).
    pub part: String,
    /// Whether it was given.
    pub given: bool,
    /// What it holds, or why it is missing.
    pub summary: String,
}

impl SpecReleaseArtefactPart {
    /// A part.
    pub fn new(part: &str, given: bool, summary: &str) -> SpecReleaseArtefactPart {
        SpecReleaseArtefactPart {
            part: part.to_string(),
            given,
            summary: summary.to_string(),
        }
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("part".into(), Json::Str(self.part.clone())),
            ("given".into(), Json::Bool(self.given)),
            ("summary".into(), Json::Str(self.summary.clone())),
        ])
    }
}

/// What [`release_report`] answers.
#[derive(Debug, Clone)]
pub struct SpecReleaseReport {
    /// The round reports as files: their names in the report
    /// (`rounds/<nn>_<round>.change-report.md`) and their texts.
    pub rounds: Vec<(String, String)>,
    /// The base-to-release report.
    pub base_to_release: SpecRoundEnd,
    /// The semantic diff of the base and the release.
    pub diff: SpecDiff,
    /// The changes from the base no round report covers.
    pub escaped: Vec<SpecEscapedChange>,
    /// Whether the completeness was checked (not for an initial development).
    pub checked: bool,
    /// The parts of the generated artefacts.
    pub artefacts: Vec<SpecReleaseArtefactPart>,
    /// The index (`change-report/1.1`).
    pub index: String,
    /// The documents not covered (no YAML of record).
    pub not_covered: Vec<String>,
}

impl SpecReleaseReport {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        let b = &self.base_to_release;
        let mut summary = vec![
            ("changes".to_string(), Json::Int(b.changes.len() as i64)),
            ("sections".to_string(), Json::Int(b.sections.len() as i64)),
            (
                "unattributed".to_string(),
                Json::Int(b.unattributed_count() as i64),
            ),
        ];
        if !b.planning_writes.is_empty() {
            summary.push((
                "planningWrites".to_string(),
                Json::Int(b.planning_writes.len() as i64),
            ));
        }
        let mut out: Vec<(String, Json)> = vec![
            ("release".into(), b.release_json()),
            (
                "rounds".into(),
                Json::Array(
                    self.rounds
                        .iter()
                        .map(|(f, _)| Json::Str(f.clone()))
                        .collect(),
                ),
            ),
            ("baseToRelease".into(), Json::Object(summary)),
            (
                "diff".into(),
                Json::Object(
                    self.diff
                        .counts()
                        .into_iter()
                        .map(|(k, v)| (k, Json::Int(v as i64)))
                        .collect(),
                ),
            ),
            (
                "completeness".into(),
                Json::Object(vec![
                    ("checked".into(), Json::Bool(self.checked)),
                    (
                        "escaped".into(),
                        Json::Array(self.escaped.iter().map(|e| e.to_json()).collect()),
                    ),
                ]),
            ),
            (
                "artefacts".into(),
                Json::Array(self.artefacts.iter().map(|a| a.to_json()).collect()),
            ),
        ];
        if !self.not_covered.is_empty() {
            out.push((
                "notCovered".into(),
                Json::Array(
                    self.not_covered
                        .iter()
                        .map(|s| Json::Str(s.clone()))
                        .collect(),
                ),
            ));
        }
        Json::Object(out)
    }
}

/// Why [`release_report`] writes no report.
#[derive(Debug, Clone, PartialEq)]
pub enum SpecReleaseReportError {
    /// A round report does not read or is no round report.
    Report(SpecSectionHistoryRefusal),
    /// The base or the release does not form a document set.
    RoundEnd(SpecRoundEndRefusal),
    /// The diff refused the documents.
    Diff(SpecDiffRefusal),
}

impl SpecReleaseReportError {
    /// The refusal's code.
    pub fn code(&self) -> &'static str {
        match self {
            SpecReleaseReportError::Report(r) => r.code.name(),
            SpecReleaseReportError::RoundEnd(r) => r.code.name(),
            SpecReleaseReportError::Diff(r) => r.code.name(),
        }
    }

    /// The refusal's message.
    pub fn message(&self) -> &str {
        match self {
            SpecReleaseReportError::Report(r) => &r.message,
            SpecReleaseReportError::RoundEnd(r) => &r.message,
            SpecReleaseReportError::Diff(r) => &r.message,
        }
    }
}

/// The inputs of [`release_report`] beside the model and the documents.
#[derive(Debug, Clone)]
pub struct SpecReleaseReportOptions<'a> {
    /// The product.
    pub product: &'a str,
    /// The release's version.
    pub version: &'a str,
    /// The release's kind.
    pub kind: Option<&'a str>,
    /// The base release's version.
    pub base_version: Option<&'a str>,
    /// The parts of the generated artefacts.
    pub artefacts: Vec<SpecReleaseArtefactPart>,
    /// The resolver of the schemas.
    pub schemas: Option<&'a SpecSchemaResolver>,
    /// The documents not covered (no YAML of record).
    pub not_covered: Vec<String>,
}

/// A release's change report: the round reports `rounds` (name and text, in
/// order; each must be a round report), the base-to-release report of
/// `release` against `base` (`None`: an initial development, compared
/// against nothing), the completeness check (every change from the base
/// covered by a round report by its document, path and field, or by its
/// section-id chain; not checked for an initial development) and the index.
pub fn release_report(
    model: &SpecModel,
    rounds: &[(String, String)],
    base: Option<Vec<(String, SpecDocument)>>,
    release: Vec<(String, SpecDocument)>,
    options: &SpecReleaseReportOptions<'_>,
) -> Result<SpecReleaseReport, SpecReleaseReportError> {
    // 1. The round reports.
    let mut read: Vec<SpecChangeReport> = Vec::new();
    let mut files: Vec<(String, String)> = Vec::new();
    for (name, text) in rounds {
        let r = SpecChangeReport::read(text, name, options.schemas)
            .map_err(SpecReleaseReportError::Report)?;
        if r.kind() != "round" {
            return Err(SpecReleaseReportError::Report(SpecSectionHistoryRefusal {
                code: SpecSectionHistoryRefusalCode::NotRound,
                concerns: Some(name.clone()),
                message: format!("{} is a {} report, not a round report", name, r.kind()),
            }));
        }
        let round = r.round().unwrap_or("null").to_string();
        read.push(r);
        files.push((
            format!("rounds/{:0>2}_{}.change-report.md", read.len(), round),
            text.clone(),
        ));
    }

    // 2. Base to release.
    let initial = base.is_none();
    let base_docs = base.unwrap_or_default();
    let written = base_to_release_report(
        model,
        base_docs.clone(),
        release.clone(),
        options.product,
        options.version,
        options.kind,
        options.base_version,
        options.schemas,
    )
    .map_err(SpecReleaseReportError::RoundEnd)?;
    let stamp = if written.planning_writes.is_empty() {
        K_RELEASE_REPORT_INDEX_DOC_SPEC
    } else {
        K_CHANGE_REPORT_PLANNING_DOC_SPEC
    };
    let b2r = stamped(written, stamp);
    let diff = spec_diff(
        model,
        base_docs,
        release,
        &SpecDiffOptions {
            from_label: options.base_version.unwrap_or("(empty)"),
            to_label: options.version,
            schemas: options.schemas,
            ..SpecDiffOptions::default()
        },
    )
    .map_err(SpecReleaseReportError::Diff)?;

    // 3. Completeness.
    let mut escaped: Vec<SpecEscapedChange> = Vec::new();
    if !initial {
        let mut covered: HashSet<String> = HashSet::new();
        let text = |v: Option<&Json>| -> String {
            match v {
                None | Some(Json::Null) => "null".to_string(),
                Some(Json::Str(s)) => s.clone(),
                Some(other) => crate::spec_json_schema::spec_json_encode(other),
            }
        };
        for r in &read {
            for c in r.changes() {
                for key in ["path", "fromPath"] {
                    if let Some(Json::Str(path)) = c.get(key) {
                        covered.insert(format!(
                            "{}\u{0}{}\u{0}{}",
                            text(c.get("document")),
                            path,
                            text(c.get("field"))
                        ));
                    }
                }
                if let Some(k) = id_key(
                    &text(c.get("document")),
                    c.get("chain").and_then(|x| x.as_str()),
                    c.get("section").and_then(|x| x.as_str()),
                    c.get("path").and_then(|x| x.as_str()),
                    &text(c.get("field")),
                ) {
                    covered.insert(k);
                }
            }
        }
        for c in &b2r.changes {
            if is_release_fact(&c.change.path) {
                continue;
            }
            let field = c.change.field.as_deref().unwrap_or("null");
            let by_id = id_key(
                &c.document,
                Some(&c.chain),
                Some(&c.change.section),
                Some(&c.change.path),
                field,
            );
            let mut paths = vec![c.change.path.as_str()];
            if let Some(f) = &c.change.from_path {
                paths.push(f);
            }
            let hit = paths
                .iter()
                .any(|p| covered.contains(&format!("{}\u{0}{}\u{0}{}", c.document, p, field)))
                || by_id.is_some_and(|k| covered.contains(&k));
            if !hit {
                escaped.push(SpecEscapedChange { change: c.clone() });
            }
        }
    }

    // 4. The index.
    let product = options.product;
    let version = options.version;
    let mut b = String::new();
    let mut w = |s: &str| {
        b.push_str(s);
        b.push('\n');
    };
    w(&format!("<!-- docspec: {} -->", stamp));
    w(&format!(
        "# <!--[CHANGE-REPORT]--> Change Report release: {} {}",
        product, version
    ));
    w("");
    w("## <!--[REPORT]--> Report");
    w("");
    w("Kind: release");
    w(&format!("Product: {}", product));
    w(&format!("Version: {}", version));
    w(&format!(
        "Base: {}",
        options
            .base_version
            .unwrap_or(if initial { "-" } else { "?" })
    ));
    w(&format!(
        "Documents: {}",
        if b2r.documents.is_empty() {
            "-".to_string()
        } else {
            b2r.documents.join(", ")
        }
    ));
    w(&format!(
        "Summary: {} round report(s), {} change(s) from the base in {} section(s), {}{}",
        files.len(),
        b2r.changes.len(),
        b2r.sections.len(),
        if initial {
            "not checked (initial development)".to_string()
        } else {
            format!("{} escaped", escaped.len())
        },
        if options.not_covered.is_empty() {
            String::new()
        } else {
            format!(
                "; not covered, no YAML of record: {}",
                options.not_covered.join(", ")
            )
        }
    ));
    w("");
    w("## <!--[FILES]--> Files");
    w("");
    w("The files of the report, in order.");
    w("");
    for (k, r) in read.iter().enumerate() {
        w(&format!(
            "- [{f}]({f}): {}{}, {} → {}, {} change(s){}",
            r.round().unwrap_or("null"),
            match r.step() {
                None => String::new(),
                Some(s) => format!(", step {}", s),
            },
            r.from_commit().unwrap_or("null"),
            r.to_commit().unwrap_or("null"),
            r.changes().len(),
            planning_note(r.planning_writes().len()),
            f = files[k].0
        ));
    }
    let count = |name: &str| {
        diff.counts()
            .into_iter()
            .find(|(k, _)| k == name)
            .map_or(0, |(_, v)| v)
    };
    w(&format!(
        "- [base-to-release.change-report.md](base-to-release.change-report.md): {} → {}, {} \
         change(s) ({} added, {} removed, {} moved, {} changed){}",
        options.base_version.unwrap_or("nothing"),
        version,
        b2r.changes.len(),
        count("added"),
        count("removed"),
        count("moved"),
        count("changed"),
        planning_note(b2r.planning_writes.len())
    ));
    w("- [generated-artefacts.md](generated-artefacts.md): the generated artefacts");
    w("");
    w("## <!--[COMPLETENESS]--> Completeness");
    w("");
    if initial {
        w(
            "Not checked: an initial development has no base, and its documents were written \
           before its first round.",
        );
    } else if escaped.is_empty() {
        w(&format!(
            "Every change from the base is covered by a round report ({} change(s)).",
            b2r.changes.len()
        ));
    } else {
        w(&format!(
            "{} of {} change(s) from the base are in no round report (escapedChange):",
            escaped.len(),
            b2r.changes.len()
        ));
        w("");
        for e in &escaped {
            w(&format!("- {}", e.message()));
        }
    }
    w("");
    w("## <!--[ARTEFACTS]--> Generated Artefacts");
    w("");
    if options.artefacts.is_empty() {
        w("No part of the generated artefacts was given.");
    } else {
        w("What `generated-artefacts.md` covers:");
        w("");
        for a in &options.artefacts {
            w(&format!(
                "- {}: {}",
                a.part,
                if a.given {
                    a.summary.clone()
                } else {
                    format!("not given — {}", a.summary)
                }
            ));
        }
    }

    Ok(SpecReleaseReport {
        rounds: files,
        base_to_release: b2r,
        diff,
        escaped,
        checked: !initial,
        artefacts: options.artefacts.clone(),
        index: b,
        not_covered: options.not_covered.clone(),
    })
}

fn id_key(
    document: &str,
    chain: Option<&str>,
    section: Option<&str>,
    path: Option<&str>,
    field: &str,
) -> Option<String> {
    let chain = chain.filter(|c| !c.is_empty())?;
    let section = section?;
    let path = path?;
    if path != section && !(path.starts_with(section) && path[section.len()..].starts_with('/')) {
        return None;
    }
    Some(format!(
        "{}\u{1}{}\u{1}{}\u{1}{}",
        document,
        chain,
        &path[section.len()..],
        field
    ))
}

/// `r` with its report's DocSpecs stamp replaced by `doc_spec`.
fn stamped(mut r: SpecRoundEnd, doc_spec: &str) -> SpecRoundEnd {
    const PREFIX: &str = "<!-- docspec: change-report/";
    if let Some(rest) = r.report.strip_prefix(PREFIX) {
        let n = rest
            .bytes()
            .take_while(|b| b.is_ascii_digit() || *b == b'.')
            .count();
        if n > 0 && rest[n..].starts_with(" -->") {
            r.report = format!("<!-- docspec: {} -->{}", doc_spec, &rest[n + 4..]);
        }
    }
    r
}

fn planning_note(n: usize) -> String {
    if n == 0 {
        String::new()
    } else {
        format!(", {} planning write(s)", n)
    }
}
