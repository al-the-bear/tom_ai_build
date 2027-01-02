//! One section's history through a release, read from the release's round
//! change reports (`tom_specs_release_cycles.md` §RCY-MRK-RND; the report
//! format, `tom_specs_change_report.md`) — the port of the Dart reference's
//! `spec_section_history.dart`.
//!
//! [`SpecChangeReport::read`] reads a round report: its embedded section
//! (checked against `change-report/1.1`) and its changed sections as they
//! stood and stand. [`section_history`] takes the reports of one release, in
//! round order, follows one section through them — by its path, and once
//! known by its section-id chain — and writes the history document.

use crate::json::Json;
use crate::spec_embedded::parse_embedded_yaml;
use crate::spec_json_schema::{SpecJsonSchemaChecker, SpecSchemaResolver};
use crate::spec_markdown_table::spec_markdown_table_row;
use crate::spec_review_annotations::{
    conflict_blocks_of, format_change_token, release_change_marks_of, release_clean_text,
    remove_annotation_blocks_text, SpecReleaseChangeMark,
};
use crate::spec_round_end::{heading_id, K_CHANGE_REPORT_SCHEMA_ID};

/// Why reports are not read, or no history is written from them.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecSectionHistoryRefusalCode {
    /// A report does not read.
    ReportInvalid,
    /// A report given is not a round report.
    NotRound,
    /// The reports are of more than one release.
    MixedReleases,
}

impl SpecSectionHistoryRefusalCode {
    /// The code's name.
    pub fn name(self) -> &'static str {
        match self {
            SpecSectionHistoryRefusalCode::ReportInvalid => "reportInvalid",
            SpecSectionHistoryRefusalCode::NotRound => "notRound",
            SpecSectionHistoryRefusalCode::MixedReleases => "mixedReleases",
        }
    }
}

/// Reports [`SpecChangeReport::read`] or [`section_history`] does not take.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecSectionHistoryRefusal {
    /// Why.
    pub code: SpecSectionHistoryRefusalCode,
    /// The report it concerns (its name), when one.
    pub concerns: Option<String>,
    /// What is wrong, in words.
    pub message: String,
}

impl SpecSectionHistoryRefusal {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("code".into(), Json::Str(self.code.name().into())),
            ("concerns".into(), opt_str(self.concerns.as_deref())),
            ("message".into(), Json::Str(self.message.clone())),
        ])
    }
}

impl std::fmt::Display for SpecSectionHistoryRefusal {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "SpecSectionHistoryRefusal({}): {}",
            self.code.name(),
            self.message
        )
    }
}

fn opt_str(v: Option<&str>) -> Json {
    v.map(|s| Json::Str(s.to_string())).unwrap_or(Json::Null)
}

/// One changed section of a change report (`CS-<n>`).
#[derive(Debug, Clone, PartialEq)]
pub struct SpecChangeReportSection {
    /// Its number in the report.
    pub number: i64,
    /// The document.
    pub document: String,
    /// The section's path.
    pub path: String,
    /// Its section-id chain.
    pub chain: String,
    /// Its part of the rendition at the round start.
    pub start: Option<String>,
    /// The same as it stood at the round's end.
    pub now: Option<String>,
}

impl SpecChangeReportSection {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("number".into(), Json::Int(self.number)),
            ("document".into(), Json::Str(self.document.clone())),
            ("path".into(), Json::Str(self.path.clone())),
            ("chain".into(), Json::Str(self.chain.clone())),
            ("start".into(), opt_str(self.start.as_deref())),
            ("now".into(), opt_str(self.now.as_deref())),
        ])
    }
}

/// A change report as [`SpecChangeReport::read`] reads it.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecChangeReport {
    /// What the report is called (its file).
    pub name: String,
    /// The embedded section's value.
    pub data: Json,
    /// The changed sections, in the report's order.
    pub sections: Vec<SpecChangeReportSection>,
}

fn json_str<'j>(v: &'j Json, key: &str) -> Option<&'j str> {
    v.get(key).and_then(|x| x.as_str())
}

impl SpecChangeReport {
    /// `round` or `base-to-release`.
    pub fn kind(&self) -> &str {
        json_str(&self.data, "kind").unwrap_or("")
    }

    /// The product of the release.
    pub fn product(&self) -> &str {
        json_str(&self.data, "product").unwrap_or("")
    }

    /// The release's version.
    pub fn version(&self) -> &str {
        json_str(&self.data, "version").unwrap_or("")
    }

    /// The round (`round-2`).
    pub fn round(&self) -> Option<&str> {
        json_str(&self.data, "round")
    }

    /// The review's step folder.
    pub fn step(&self) -> Option<&str> {
        json_str(&self.data, "step")
    }

    /// The commit the round started at.
    pub fn from_commit(&self) -> Option<&str> {
        json_str(&self.data, "fromCommit")
    }

    /// The commit the round ended at.
    pub fn to_commit(&self) -> Option<&str> {
        json_str(&self.data, "toCommit")
    }

    /// Every change entry, in the report's order.
    pub fn changes(&self) -> Vec<Json> {
        match self.data.get("changes") {
            Some(Json::Array(a)) => a.clone(),
            _ => Vec::new(),
        }
    }

    /// The dependency update's planning writes, in the report's order.
    pub fn planning_writes(&self) -> Vec<Json> {
        match self.data.get("planningWrites") {
            Some(Json::Array(a)) => a.clone(),
            _ => Vec::new(),
        }
    }

    /// Reads the change report `markdown`, called `name`; its embedded
    /// section is checked against `change-report.schema.json`, found by
    /// `schemas` (default: the bundled copies). Refused `reportInvalid`.
    pub fn read(
        markdown: &str,
        name: &str,
        schemas: Option<&SpecSchemaResolver>,
    ) -> Result<SpecChangeReport, SpecSectionHistoryRefusal> {
        let invalid = |why: String| SpecSectionHistoryRefusal {
            code: SpecSectionHistoryRefusalCode::ReportInvalid,
            concerns: Some(name.to_string()),
            message: format!("{}: {}", name, why),
        };
        let lines: Vec<&str> = markdown.split('\n').collect();

        let mut yaml: Option<String> = None;
        let mut in_changes = false;
        let mut sections: Vec<SpecChangeReportSection> = Vec::new();
        struct Open {
            number: String,
            title: String,
            document: Option<String>,
            path: Option<String>,
            start: Option<String>,
            now: Option<String>,
            part: Option<String>,
        }
        let mut cs: Option<Open> = None;
        let mut part: Option<String> = None;
        let finish = |cs: &mut Option<Open>,
                      sections: &mut Vec<SpecChangeReportSection>|
         -> Result<(), SpecSectionHistoryRefusal> {
            let Some(o) = cs.take() else { return Ok(()) };
            let (Some(document), Some(path)) = (o.document, o.path) else {
                return Err(invalid(format!(
                    "CS-{} names no Document or Path",
                    o.number
                )));
            };
            let prefix = format!("{}: ", document);
            sections.push(SpecChangeReportSection {
                number: o.number.parse().unwrap_or(0),
                chain: match o.title.strip_prefix(&prefix) {
                    Some(rest) => rest.to_string(),
                    None => o.title.clone(),
                },
                document,
                path,
                start: o.start,
                now: o.now,
            });
            let _ = o.part;
            Ok(())
        };

        let mut k = 0;
        while k < lines.len() {
            let line = lines[k];
            if let Some(fence) = fence_open(line) {
                let Some(close) = (k + 1..lines.len()).find(|i| lines[*i] == fence) else {
                    return Err(invalid(format!(
                        "the fenced block at line {} is not closed",
                        k + 1
                    )));
                };
                let text = lines[k + 1..close].join("\n");
                match (&mut cs, part.as_deref()) {
                    (Some(o), Some("START")) => o.start = Some(text),
                    (Some(o), Some("NOW")) => o.now = Some(text),
                    _ => {
                        if in_changes && yaml.is_none() {
                            yaml = Some(text);
                        }
                    }
                }
                part = None;
                k = close + 1;
                continue;
            }
            if line.starts_with("## <!--[CHANGES]-->") {
                finish(&mut cs, &mut sections)?;
                part = None;
                in_changes = true;
                k += 1;
                continue;
            }
            if let Some((number, title)) = section_heading(line) {
                finish(&mut cs, &mut sections)?;
                part = None;
                cs = Some(Open {
                    number,
                    title,
                    document: None,
                    path: None,
                    start: None,
                    now: None,
                    part: None,
                });
                k += 1;
                continue;
            }
            if let Some(p) = part_heading(line) {
                part = Some(p);
                k += 1;
                continue;
            }
            if line.starts_with('#') {
                finish(&mut cs, &mut sections)?;
                part = None;
                in_changes = false;
                k += 1;
                continue;
            }
            if let Some(o) = &mut cs {
                if let Some(d) = line.strip_prefix("Document: ") {
                    o.document = Some(d.to_string());
                } else if let Some(p) = line.strip_prefix("Path: ") {
                    o.path = Some(p.to_string());
                }
            }
            k += 1;
        }
        finish(&mut cs, &mut sections)?;

        let Some(yaml) = yaml else {
            return Err(invalid("it has no CHANGES section with a block".into()));
        };
        let parsed = parse_embedded_yaml(&yaml);
        if !parsed.errors.is_empty() || !matches!(parsed.value, Json::Object(_)) {
            return Err(invalid(
                "its CHANGES block does not read as a YAML map".into(),
            ));
        }
        let value = parsed.value;
        let default_resolver;
        let resolver = match schemas {
            Some(r) => r,
            None => {
                default_resolver = SpecSchemaResolver::default();
                &default_resolver
            }
        };
        let Some(schema) = resolver.resolve(K_CHANGE_REPORT_SCHEMA_ID) else {
            return Err(invalid(format!(
                "the schema {} is not found",
                K_CHANGE_REPORT_SCHEMA_ID
            )));
        };
        let result =
            SpecJsonSchemaChecker::new(resolver).check(&value, &schema, K_CHANGE_REPORT_SCHEMA_ID);
        if let Some(e) = result.errors.first() {
            return Err(invalid(format!(
                "its CHANGES block fails change-report/1.1 at {}: {}",
                if e.path.is_empty() { "/" } else { &e.path },
                e.message
            )));
        }
        Ok(SpecChangeReport {
            name: name.to_string(),
            data: value,
            sections,
        })
    }
}

/// `^(`{3,})([A-Za-z]*)$`: the fence of an opening line.
fn fence_open(line: &str) -> Option<String> {
    let n = line.bytes().take_while(|b| *b == b'`').count();
    if n < 3 {
        return None;
    }
    if !line[n..].bytes().all(|b| b.is_ascii_alphabetic()) {
        return None;
    }
    Some(line[..n].to_string())
}

/// `^### <!--\[CS-([0-9]+)\]--> (.*)$`.
fn section_heading(line: &str) -> Option<(String, String)> {
    let rest = line.strip_prefix("### <!--[CS-")?;
    let digits: String = rest.chars().take_while(|c| c.is_ascii_digit()).collect();
    if digits.is_empty() {
        return None;
    }
    let title = rest[digits.len()..].strip_prefix("]--> ")?;
    if title.contains(['\n', '\r', '\u{2028}', '\u{2029}']) {
        return None;
    }
    Some((digits, title.to_string()))
}

/// `^#### <!--\[(START|NOW)-[0-9]+\]-->`.
fn part_heading(line: &str) -> Option<String> {
    let rest = line.strip_prefix("#### <!--[")?;
    let (part, rest) = if let Some(r) = rest.strip_prefix("START-") {
        ("START", r)
    } else if let Some(r) = rest.strip_prefix("NOW-") {
        ("NOW", r)
    } else {
        return None;
    };
    let digits = rest.bytes().take_while(|b| b.is_ascii_digit()).count();
    if digits == 0 || !rest[digits..].starts_with("]-->") {
        return None;
    }
    Some(part.to_string())
}

/// One round of a section's history.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecSectionRound {
    /// The report it comes from.
    pub report: SpecChangeReport,
    /// The section as the report holds it.
    pub section: SpecChangeReportSection,
    /// The report's changes of the section, in the report's order.
    pub changes: Vec<Json>,
}

impl SpecSectionRound {
    /// The change items of its changes, in order, each once.
    pub fn change_items(&self) -> Vec<String> {
        let mut items: Vec<String> = Vec::new();
        for c in &self.changes {
            if let Some(Json::Array(list)) = c.get("changeItems") {
                for i in list.iter().filter_map(|x| x.as_str()) {
                    if !items.iter().any(|x| x == i) {
                        items.push(i.to_string());
                    }
                }
            }
        }
        items
    }

    /// How many of its changes were made without a mark.
    pub fn unattributed(&self) -> usize {
        self.changes
            .iter()
            .filter(|c| c.get("unattributed") == Some(&Json::Bool(true)))
            .count()
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("report".into(), Json::Str(self.report.name.clone())),
            ("round".into(), opt_str(self.report.round())),
            ("step".into(), opt_str(self.report.step())),
            ("fromCommit".into(), opt_str(self.report.from_commit())),
            ("toCommit".into(), opt_str(self.report.to_commit())),
            ("path".into(), Json::Str(self.section.path.clone())),
            ("chain".into(), Json::Str(self.section.chain.clone())),
            (
                "changeItems".into(),
                Json::Array(self.change_items().into_iter().map(Json::Str).collect()),
            ),
            ("unattributed".into(), Json::Int(self.unattributed() as i64)),
            ("added".into(), Json::Bool(self.section.start.is_none())),
            ("removed".into(), Json::Bool(self.section.now.is_none())),
        ])
    }
}

/// What [`section_history`] answers.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecSectionHistory {
    /// The section's path as asked.
    pub section: String,
    /// The document, when the rounds name one.
    pub document: Option<String>,
    /// The section's section-id chain (its latest).
    pub chain: Option<String>,
    /// The reports read, in order.
    pub reports: Vec<SpecChangeReport>,
    /// The rounds that changed the section, in order.
    pub rounds: Vec<SpecSectionRound>,
    /// The history document; `None` without history.
    pub markdown: Option<String>,
}

impl SpecSectionHistory {
    /// Whether any report holds the section.
    pub fn has_history(&self) -> bool {
        !self.rounds.is_empty()
    }

    /// The newest end commit of the reports read.
    pub fn newest_commit(&self) -> Option<&str> {
        self.reports.last().and_then(|r| r.to_commit())
    }

    /// The canonical JSON form (without the document's text).
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("section".into(), Json::Str(self.section.clone())),
            ("document".into(), opt_str(self.document.as_deref())),
            ("chain".into(), opt_str(self.chain.as_deref())),
            (
                "reports".into(),
                Json::Array(
                    self.reports
                        .iter()
                        .map(|r| Json::Str(r.name.clone()))
                        .collect(),
                ),
            ),
            ("newestCommit".into(), opt_str(self.newest_commit())),
            (
                "rounds".into(),
                Json::Array(self.rounds.iter().map(|r| r.to_json()).collect()),
            ),
            ("noHistory".into(), Json::Bool(!self.has_history())),
        ])
    }
}

/// The history of the section `section` (a document path) through the round
/// reports `reports` of one release, in round order: every report a round
/// report (`notRound`) of the same product and version (`mixedReleases`);
/// the section followed from the newest report back by its path, and once
/// known by its section-id chain (`chain` when given); `document` narrows it
/// to one document.
pub fn section_history(
    reports: Vec<SpecChangeReport>,
    section: &str,
    chain: Option<&str>,
    document: Option<&str>,
) -> Result<SpecSectionHistory, SpecSectionHistoryRefusal> {
    for r in &reports {
        if r.kind() != "round" {
            return Err(SpecSectionHistoryRefusal {
                code: SpecSectionHistoryRefusalCode::NotRound,
                concerns: Some(r.name.clone()),
                message: format!("{} is a {} report, not a round report", r.name, r.kind()),
            });
        }
    }
    if let Some(first) = reports.first() {
        for r in reports.iter().skip(1) {
            if r.product() != first.product() || r.version() != first.version() {
                return Err(SpecSectionHistoryRefusal {
                    code: SpecSectionHistoryRefusalCode::MixedReleases,
                    concerns: Some(r.name.clone()),
                    message: format!(
                        "{} is of {} {}, {} of {} {}: a history covers one release",
                        r.name,
                        r.product(),
                        r.version(),
                        first.name,
                        first.product(),
                        first.version()
                    ),
                });
            }
        }
    }

    let mut chains: Vec<String> = chain.map(|c| vec![c.to_string()]).unwrap_or_default();
    let add = |chains: &mut Vec<String>, c: String| {
        if !chains.contains(&c) {
            chains.push(c);
        }
    };
    let mut found: Vec<SpecSectionRound> = Vec::new();
    for r in reports.iter().rev() {
        let changes = r.changes();
        for s in &r.sections {
            if document.is_some_and(|d| s.document != d) {
                continue;
            }
            let hit = if chains.is_empty() {
                s.path == section
            } else {
                chains.contains(&s.chain)
            };
            if !hit {
                continue;
            }
            add(&mut chains, s.chain.clone());
            let own: Vec<Json> = changes
                .iter()
                .filter(|c| {
                    json_str(c, "document") == Some(s.document.as_str())
                        && json_str(c, "section") == Some(s.path.as_str())
                })
                .cloned()
                .collect();
            for c in &own {
                if json_str(c, "what") != Some("itemId") {
                    continue;
                }
                let mut segments: Vec<String> = s.chain.split(" > ").map(str::to_string).collect();
                let last = segments.last().cloned().unwrap_or_default();
                if c.get("new") == Some(&Json::Str(last)) {
                    if let Some(old) = json_str(c, "old") {
                        let n = segments.len();
                        segments[n - 1] = old.to_string();
                        add(&mut chains, segments.join(" > "));
                    }
                }
            }
            found.insert(
                0,
                SpecSectionRound {
                    report: r.clone(),
                    section: s.clone(),
                    changes: own,
                },
            );
            break;
        }
    }
    if found.is_empty() {
        return Ok(SpecSectionHistory {
            section: section.to_string(),
            document: document.map(str::to_string),
            chain: chain.map(str::to_string),
            reports,
            rounds: Vec::new(),
            markdown: None,
        });
    }
    let last = found.last().expect("a round").section.clone();
    let mut ids: Vec<String> = Vec::new();
    for c in &chains {
        let id = c.split(" > ").last().unwrap_or("").to_string();
        if !ids.contains(&id) {
            ids.push(id);
        }
    }
    let markdown = history(section, &last, &reports, &found, &ids);
    Ok(SpecSectionHistory {
        section: section.to_string(),
        document: Some(last.document.clone()),
        chain: Some(last.chain.clone()),
        reports,
        rounds: found,
        markdown: Some(markdown),
    })
}

// ---------------------------------------------------------------------------
// The document
// ---------------------------------------------------------------------------

fn history(
    section: &str,
    last: &SpecChangeReportSection,
    reports: &[SpecChangeReport],
    rounds: &[SpecSectionRound],
    ids: &[String],
) -> String {
    let first = &reports[0];
    let mut b = String::new();
    let mut w = |s: &str| {
        b.push_str(s);
        b.push('\n');
    };
    let round_of = |r: &SpecChangeReport| r.round().unwrap_or("null").to_string();
    w(&format!(
        "# <!--[SECTION-HISTORY]--> Section History: {}",
        last.chain
    ));
    w("");
    w(&format!("Product: {}", first.product()));
    w(&format!("Version: {}", first.version()));
    w(&format!("Document: {}", last.document));
    w(&format!("Section: {}", section));
    w(&format!("Chain: {}", last.chain));
    w(&format!(
        "Reports: {}",
        reports
            .iter()
            .map(|r| format!("{} ({})", round_of(r), r.name))
            .collect::<Vec<_>>()
            .join(", ")
    ));
    w(&format!(
        "NewestCommit: {}",
        reports.last().and_then(|r| r.to_commit()).unwrap_or("null")
    ));
    w(&format!(
        "Rounds: {}",
        rounds
            .iter()
            .map(|r| round_of(&r.report))
            .collect::<Vec<_>>()
            .join(", ")
    ));

    // Through the release.
    let base = rounds[0].section.start.clone();
    let last_round = rounds.last().expect("a round");
    let removed = last_round.section.now.is_none();
    let newest = last_round
        .section
        .now
        .clone()
        .or_else(|| last_round.section.start.clone())
        .unwrap_or_default();
    let mut marks: Vec<SpecReleaseChangeMark> = Vec::new();
    for r in rounds {
        marks.extend(release_change_marks_of(
            r.section.now.as_deref().unwrap_or(""),
        ));
    }
    let first_round = round_of(&rounds[0].report);
    w("");
    w("## <!--[THROUGH-RELEASE]--> Through the Release");
    w("");
    w(&if base.is_none() {
        format!(
            "The section did not exist at the release's base: it was added in {}. Every \
             change of the release is marked, each naming the change items of the round marks \
             it overlaps.",
            first_round
        )
    } else {
        format!(
            "The section as it stood at the release's base (the start of {}), every change \
             of the release marked, each naming the change items of the round marks it \
             overlaps.",
            first_round
        )
    });
    w("");
    w(marked_diff(
        &clean(base.as_deref().unwrap_or(""), ids),
        &clean(&newest, ids),
        &marks,
    )
    .trim_end());
    if removed {
        let items = last_round.change_items();
        w("");
        w(&format!(
            "Removed in {}{}{}.",
            round_of(&last_round.report),
            if items.is_empty() {
                String::new()
            } else {
                format!(" ({})", items.join(", "))
            },
            if last_round.unattributed() > 0 {
                ", unattributed"
            } else {
                ""
            }
        ));
    }
    let mut conflicts: Vec<String> = Vec::new();
    for r in rounds {
        for c in conflict_blocks_of(r.section.now.as_deref().unwrap_or("")) {
            if conflicts.contains(&c) {
                continue;
            }
            w("");
            w(&format!("Conflict recorded in {}:", round_of(&r.report)));
            w("");
            w(&c);
            conflicts.push(c);
        }
    }

    // Round by round.
    w("");
    w("## <!--[ROUNDS]--> Round by Round");
    for (k, r) in rounds.iter().enumerate() {
        let s = &r.section;
        let items = r.change_items();
        w("");
        w(&format!(
            "### <!--[ROUND-{}]--> {}",
            k + 1,
            round_of(&r.report)
        ));
        w("");
        w(&format!("Report: {}", r.report.name));
        if let Some(step) = r.report.step() {
            w(&format!("Step: {}", step));
        }
        w(&format!(
            "FromCommit: {}",
            r.report.from_commit().unwrap_or("null")
        ));
        w(&format!(
            "ToCommit: {}",
            r.report.to_commit().unwrap_or("null")
        ));
        w(&format!("Path: {}", s.path));
        w(&format!(
            "ChangeItems: {}",
            if items.is_empty() {
                "-".to_string()
            } else {
                items.join(", ")
            }
        ));
        w(&format!("Unattributed: {}", r.unattributed()));
        w(&format!(
            "Changes: {}",
            r.changes
                .iter()
                .map(describe)
                .collect::<Vec<_>>()
                .join("; ")
        ));
        w("");
        if s.start.is_none() {
            w("Added in this round.\n");
        }
        match &s.now {
            Some(now) => w(display(now).trim_end()),
            None => {
                w("Removed in this round; it stood:");
                w("");
                w(display(s.start.as_deref().unwrap_or("")).trim_end());
            }
        }
    }
    b
}

/// `v` as Dart's interpolation writes it.
fn dart_text(v: Option<&Json>) -> String {
    match v {
        None | Some(Json::Null) => "null".to_string(),
        Some(Json::Str(s)) => s.clone(),
        Some(Json::Bool(b)) => b.to_string(),
        Some(Json::Int(n)) => n.to_string(),
        Some(other) => crate::spec_json_schema::spec_json_encode(other),
    }
}

/// How a change entry reads in a round's `Changes:` field.
fn describe(c: &Json) -> String {
    let what = match c.get("what") {
        Some(Json::Str(w)) if w == "formField" => {
            format!("form field {}", dart_text(c.get("field")))
        }
        Some(Json::Str(w)) if w == "item" => {
            let id = match c.get("sectionId") {
                None | Some(Json::Null) => c.get("path"),
                x => x,
            };
            format!("item {}", dart_text(id))
        }
        Some(Json::Str(w)) if w == "itemId" => "section id".to_string(),
        Some(Json::Str(w)) => w.clone(),
        _ => String::new(),
    };
    let items: Vec<String> = match c.get("changeItems") {
        Some(Json::Array(a)) => a
            .iter()
            .filter_map(|x| x.as_str())
            .map(str::to_string)
            .collect(),
        _ => Vec::new(),
    };
    format!(
        "{} {}{}{}",
        dart_text(c.get("kind")),
        what,
        if items.is_empty() {
            String::new()
        } else {
            format!(" ({})", items.join(", "))
        },
        if c.get("unattributed") == Some(&Json::Bool(true)) {
            ", unattributed"
        } else {
            ""
        }
    )
}

fn is_line_terminator(c: char) -> bool {
    matches!(c, '\n' | '\r' | '\u{2028}' | '\u{2029}')
}

/// `^#+ (.*)$` or `^<div class="heading[0-9]+"[^>]*>(.*)</div>$`: the
/// heading text of a heading line.
fn heading_text(line: &str) -> Option<&str> {
    let hashes = line.bytes().take_while(|b| *b == b'#').count();
    if hashes > 0 {
        if let Some(rest) = line[hashes..].strip_prefix(' ') {
            if !rest.contains(is_line_terminator) {
                return Some(rest);
            }
        }
    }
    let rest = line.strip_prefix("<div class=\"heading")?;
    let digits = rest.bytes().take_while(|b| b.is_ascii_digit()).count();
    if digits == 0 {
        return None;
    }
    let rest = rest[digits..].strip_prefix('"')?;
    let gt = rest.find('>')?;
    let inner = &rest[gt + 1..];
    let inner = inner.strip_suffix("</div>")?;
    if inner.contains(is_line_terminator) {
        return None;
    }
    Some(inner)
}

/// `s` with every `<!--\[[^\]]*\][^>]*-->\s*` removed.
fn remove_key_values(s: &str) -> String {
    let mut out = String::new();
    let mut rest = s;
    loop {
        let Some(at) = rest.find("<!--[") else {
            out.push_str(rest);
            return out;
        };
        let after = &rest[at + 5..];
        let matched = after.find(']').and_then(|close| {
            let tail = &after[close + 1..];
            let gt = tail.find('>')?;
            if tail[..gt].ends_with("--") && gt >= 2 {
                Some(at + 5 + close + 1 + gt + 1)
            } else {
                None
            }
        });
        match matched {
            Some(end) => {
                out.push_str(&rest[..at]);
                let tail = &rest[end..];
                let ws: usize = tail
                    .chars()
                    .take_while(|c| c.is_whitespace())
                    .map(char::len_utf8)
                    .sum();
                rest = &tail[ws..];
            }
            None => {
                out.push_str(&rest[..at + 1]);
                rest = &rest[at + 1..];
            }
        }
    }
}

/// `s` with every `<a id="[^"]*"></a>\s?` removed.
fn remove_anchors(s: &str) -> String {
    let mut out = String::new();
    let mut rest = s;
    loop {
        let Some(at) = rest.find("<a id=\"") else {
            out.push_str(rest);
            return out;
        };
        let after = &rest[at + 7..];
        let matched = after.find('"').and_then(|q| {
            if after[q + 1..].starts_with("></a>") {
                Some(at + 7 + q + 1 + 5)
            } else {
                None
            }
        });
        match matched {
            Some(end) => {
                out.push_str(&rest[..at]);
                let tail = &rest[end..];
                let ws = tail
                    .chars()
                    .next()
                    .filter(|c| c.is_whitespace())
                    .map_or(0, char::len_utf8);
                rest = &tail[ws..];
            }
            None => {
                out.push_str(&rest[..at + 1]);
                rest = &rest[at + 1..];
            }
        }
    }
}

/// A section's part as the history shows it: its heading line a bold
/// `Heading:` line without its key-value region, every anchor removed.
fn display(part: &str) -> String {
    part.split('\n')
        .enumerate()
        .map(|(k, line)| {
            let mut line = line.to_string();
            if k == 0 {
                if let Some(h) = heading_text(&line) {
                    line = format!("**Heading:** {}", remove_key_values(h));
                }
            }
            remove_anchors(&line)
        })
        .collect::<Vec<_>>()
        .join("\n")
}

/// `part` as the release has it, shown — cut to the row of the section when
/// it is its list's part holding it as a table row.
fn clean(part: &str, ids: &[String]) -> String {
    let own = heading_id(part.split('\n').next().unwrap_or(""));
    let shown = display(&remove_annotation_blocks_text(&release_clean_text(part)));
    match own {
        None => shown,
        Some(o) if ids.contains(&o) => shown,
        Some(_) => row_view(&shown, ids).unwrap_or(shown),
    }
}

/// The cells of a table row: split at `|` not preceded by `\`, the outer
/// two dropped, each trimmed.
fn cells(row: &str) -> Vec<String> {
    let row = row.trim();
    let mut parts: Vec<String> = Vec::new();
    let mut cur = String::new();
    let mut prev: Option<char> = None;
    for c in row.chars() {
        if c == '|' && prev != Some('\\') {
            parts.push(std::mem::take(&mut cur));
        } else {
            cur.push(c);
        }
        prev = Some(c);
    }
    parts.push(cur);
    if parts.len() < 2 {
        return Vec::new();
    }
    parts[1..parts.len() - 1]
        .iter()
        .map(|c| c.trim().to_string())
        .collect()
}

fn row_view(shown: &str, ids: &[String]) -> Option<String> {
    let lines: Vec<&str> = shown.split('\n').collect();
    for k in 0..lines.len() {
        let line = lines[k];
        if !line.starts_with('|') {
            continue;
        }
        let cs = cells(line);
        if cs.is_empty() || !ids.contains(&cs[0]) {
            continue;
        }
        let mut h = k;
        while h > 0 && lines[h - 1].starts_with('|') {
            h -= 1;
        }
        if h + 1 >= k {
            return None;
        }
        let labels = cells(lines[h]);
        let mut b = format!(
            "**Heading:** {}\n\n| TomSpecField | Value |\n| --- | --- |",
            cs[0]
        );
        let mut c = 1;
        while c < cs.len() && c < labels.len() {
            b.push('\n');
            b.push_str(&spec_markdown_table_row(&[
                labels[c].as_str(),
                cs[c].as_str(),
            ]));
            c += 1;
        }
        return Some(b);
    }
    None
}

// ---------------------------------------------------------------------------
// The marked difference
// ---------------------------------------------------------------------------

/// The operations of a longest common subsequence of `a` and `b`.
fn lcs(a: &[String], b: &[String]) -> Vec<(char, String)> {
    let n = a.len();
    let m = b.len();
    let mut dp = vec![vec![0u32; m + 1]; n + 1];
    for i in (0..n).rev() {
        for j in (0..m).rev() {
            dp[i][j] = if a[i] == b[j] {
                dp[i + 1][j + 1] + 1
            } else {
                dp[i + 1][j].max(dp[i][j + 1])
            };
        }
    }
    let mut ops = Vec::new();
    let (mut i, mut j) = (0, 0);
    while i < n && j < m {
        if a[i] == b[j] {
            ops.push(('=', a[i].clone()));
            i += 1;
            j += 1;
        } else if dp[i + 1][j] >= dp[i][j + 1] {
            ops.push(('-', a[i].clone()));
            i += 1;
        } else {
            ops.push(('+', b[j].clone()));
            j += 1;
        }
    }
    while i < n {
        ops.push(('-', a[i].clone()));
        i += 1;
    }
    while j < m {
        ops.push(('+', b[j].clone()));
        j += 1;
    }
    ops
}

/// `ops` with every one-kind run that ends with the whitespace kept right
/// before it moved left, so the whitespace stays outside the mark.
fn slide(ops: Vec<(char, String)>) -> Vec<(char, String)> {
    let mut o = ops;
    let mut k: usize = 1;
    while k < o.len() {
        if o[k].0 == '=' || o[k - 1].0 != '=' {
            k += 1;
            continue;
        }
        let mut e = k;
        while e + 1 < o.len() && o[e + 1].0 == o[k].0 {
            e += 1;
        }
        while k >= 1 && o[k - 1].0 == '=' && o[k - 1].1.trim().is_empty() && o[e].1 == o[k - 1].1 {
            let kind = o[k].0;
            let t = o[k - 1].1.clone();
            let run: Vec<String> = (k..e).map(|i| o[i].1.clone()).collect();
            let mut repl = vec![(kind, t.clone())];
            repl.extend(run.into_iter().map(|r| (kind, r)));
            repl.push(('=', t));
            o.splice(k - 1..e + 1, repl);
            k -= 1;
            e -= 1;
        }
        k = e + 1;
    }
    o
}

/// `\s+|[A-Za-z0-9_]+|[^\sA-Za-z0-9_]`.
fn tokens(s: &str) -> Vec<String> {
    let word = |c: char| c.is_ascii_alphanumeric() || c == '_';
    let mut out: Vec<String> = Vec::new();
    let chars: Vec<char> = s.chars().collect();
    let mut i = 0;
    while i < chars.len() {
        let c = chars[i];
        let start = i;
        if c.is_whitespace() {
            while i < chars.len() && chars[i].is_whitespace() {
                i += 1;
            }
        } else if word(c) {
            while i < chars.len() && word(chars[i]) {
                i += 1;
            }
        } else {
            i += 1;
        }
        out.push(chars[start..i].iter().collect());
    }
    out
}

/// `newer` as `older` with every difference marked.
fn marked_diff(older: &str, newer: &str, marks: &[SpecReleaseChangeMark]) -> String {
    let a: Vec<String> = older.split('\n').map(str::to_string).collect();
    let b: Vec<String> = newer.split('\n').map(str::to_string).collect();
    let ops = lcs(&a, &b);
    let mut out: Vec<String> = Vec::new();
    let mut k = 0;
    while k < ops.len() {
        if ops[k].0 == '=' {
            out.push(ops[k].1.clone());
            k += 1;
            continue;
        }
        let mut gone: Vec<String> = Vec::new();
        let mut come: Vec<String> = Vec::new();
        while k < ops.len() && ops[k].0 != '=' {
            if ops[k].0 == '-' {
                gone.push(ops[k].1.clone());
            } else {
                come.push(ops[k].1.clone());
            }
            k += 1;
        }
        let paired = gone.len().min(come.len());
        for p in 0..paired {
            out.push(marked_line(&gone[p], &come[p], marks));
        }
        for g in gone.iter().skip(paired) {
            if !g.trim().is_empty() {
                out.push(mark(g, "", marks));
            }
        }
        for c in come.iter().skip(paired) {
            out.push(if c.trim().is_empty() {
                c.clone()
            } else {
                mark("", c, marks)
            });
        }
    }
    out.join("\n")
}

/// `newer` against `older`, one line, word by word.
fn marked_line(older: &str, newer: &str, marks: &[SpecReleaseChangeMark]) -> String {
    let ops = slide(lcs(&tokens(older), &tokens(newer)));
    let mut b = String::new();
    let mut k = 0;
    while k < ops.len() {
        if ops[k].0 == '=' {
            b.push_str(&ops[k].1);
            k += 1;
            continue;
        }
        let mut gone = String::new();
        let mut come = String::new();
        while k < ops.len() {
            let (op, t) = (&ops[k].0, &ops[k].1);
            if *op == '=' {
                let mut e = k;
                while e < ops.len() && ops[e].0 == '=' && ops[e].1.trim().is_empty() {
                    e += 1;
                }
                if e == k || e == ops.len() || ops[e].0 == '=' {
                    break;
                }
                for x in &ops[k..e] {
                    gone.push_str(&x.1);
                    come.push_str(&x.1);
                }
                k = e;
                continue;
            }
            if *op == '-' {
                gone.push_str(t);
            } else {
                come.push_str(t);
            }
            k += 1;
        }
        b.push_str(&mark(&gone, &come, marks));
    }
    b
}

/// The mark replacing `gone` by `come`, with the change items of the round
/// marks it overlaps.
fn mark(gone: &str, come: &str, marks: &[SpecReleaseChangeMark]) -> String {
    let words = |s: &str| -> Vec<String> {
        let mut out: Vec<String> = Vec::new();
        for t in tokens(s) {
            if !t.trim().is_empty() && !out.contains(&t) {
                out.push(t);
            }
        }
        out
    };
    let overlap = |a: &str, b: &str| {
        let x = words(a);
        let y = words(b);
        !x.is_empty()
            && !y.is_empty()
            && (x.iter().all(|w| y.contains(w)) || y.iter().all(|w| x.contains(w)))
    };
    let mut items: Vec<String> = Vec::new();
    for m in marks {
        if overlap(&m.removed, gone) || overlap(&m.added, come) {
            for i in &m.change_items {
                if !items.contains(i) {
                    items.push(i.clone());
                }
            }
        }
    }
    let text = if gone.is_empty() {
        format!("{{++{}++}}", come)
    } else if come.is_empty() {
        format!("{{--{}--}}", gone)
    } else {
        format!("{{~~{}~>{}~~}}", gone, come)
    };
    if items.is_empty() {
        text
    } else {
        format!("{}{}", text, format_change_token(&items))
    }
}
