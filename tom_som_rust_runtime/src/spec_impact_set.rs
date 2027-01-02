//! `spec_impact_set` — the impact set of a release's change set (RC-T4,
//! `tom_specs_release_cycles.md` §RCY-PTH-P0). A port of the Dart
//! `spec_impact_set.dart` (and the TypeScript `spec_impact_set.ts`).
//!
//! The impact walk's rows with the change analyst's verdicts, turned into the
//! sections a release **writes** and **relies on**, the CodeSpecs areas and IR
//! documents they route to, the tests mapped to them and the code citing
//! them — per change item and in total — with the size measure.
//!
//! The verdicts are given **per subtree**: a verdict on a path applies to
//! everything below it unless a deeper path overrides it, for the change items
//! it names (all of the file's when it names none). They live in the release
//! folder's `impact/verdicts.yaml` ([`SpecImpactVerdicts::read`]);
//! `impact/evaluation.md` is generated from them
//! ([`impact_evaluation_markdown`]).
//!
//! [`impact_set`] is pure: the walk, the verdicts, the area catalogue and —
//! where the release has reached them — the extracts, the back-link index and
//! the test mapping are given to it. Reading and writing files is the
//! caller's (`tomspecs :spec-impact-set`).

use crate::json::Json;
use crate::spec_codespecs_extract::{
    CodeSpecsArea, CodeSpecsAreaCatalog, CodeSpecsExtract, CodeSpecsRoutingVerdict,
};
use crate::spec_embedded::parse_embedded_yaml;
use crate::spec_impact_walk::{SpecImpactRootWalk, SpecImpactRow, SpecImpactRowKind};
use crate::spec_markdown_table::spec_markdown_table_row;

/// The format of the impact set file.
pub const IMPACT_SET_FORMAT: &str = "impact-set";

/// The impact set file's format version.
pub const IMPACT_SET_FORMAT_VERSION: i64 = 1;

/// A verdict of the change analyst.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecImpactVerdictKind {
    /// The change items write the section.
    Affected,
    /// The change items read the section without writing it.
    Needed,
    /// The change items do not touch the section.
    Unaffected,
}

impl SpecImpactVerdictKind {
    /// Every kind, in order.
    pub const ALL: [SpecImpactVerdictKind; 3] = [
        SpecImpactVerdictKind::Affected,
        SpecImpactVerdictKind::Needed,
        SpecImpactVerdictKind::Unaffected,
    ];

    /// The portable name.
    pub fn name(&self) -> &'static str {
        match self {
            SpecImpactVerdictKind::Affected => "affected",
            SpecImpactVerdictKind::Needed => "needed",
            SpecImpactVerdictKind::Unaffected => "unaffected",
        }
    }
}

/// Why verdicts or a test mapping are not read.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecImpactSetRefusalCode {
    /// The verdicts file does not read as the verdicts shape.
    VerdictsInvalid,
    /// The test mapping does not read as its shape.
    TestsMapInvalid,
}

impl SpecImpactSetRefusalCode {
    /// The portable name.
    pub fn name(&self) -> &'static str {
        match self {
            SpecImpactSetRefusalCode::VerdictsInvalid => "verdictsInvalid",
            SpecImpactSetRefusalCode::TestsMapInvalid => "testsMapInvalid",
        }
    }
}

/// Input [`SpecImpactVerdicts::read`] or [`read_impact_tests_map`] does not
/// take.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecImpactSetRefusal {
    pub code: SpecImpactSetRefusalCode,
    pub message: String,
}

impl SpecImpactSetRefusal {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("code", js(self.code.name())),
            ("message", js(&self.message)),
        ])
    }
}

impl std::fmt::Display for SpecImpactSetRefusal {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "SpecImpactSetRefusal({}): {}",
            self.code.name(),
            self.message
        )
    }
}

/// One verdict: a path and everything below it, for some change items.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecImpactVerdict {
    /// The document path the verdict is given on.
    pub path: String,
    /// The verdict as written; anything but `affected`, `needed`,
    /// `unaffected` is the finding `invalidVerdict`.
    pub verdict: String,
    /// The change items it is given for; `None`: every change item of the file.
    pub change_items: Option<Vec<String>>,
    /// Why, in words.
    pub reason: Option<String>,
}

impl SpecImpactVerdict {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        let mut o = vec![("path", js(&self.path)), ("verdict", js(&self.verdict))];
        if let Some(items) = &self.change_items {
            o.push(("changeItems", jss(items)));
        }
        if let Some(r) = &self.reason {
            o.push(("reason", js(r)));
        }
        obj(o)
    }
}

/// The change analyst's verdicts (`impact/verdicts.yaml`).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecImpactVerdicts {
    /// The change items judged, in order.
    pub change_items: Vec<String>,
    /// The verdicts, in the file's order.
    pub verdicts: Vec<SpecImpactVerdict>,
}

fn strings_of(v: Option<&Json>) -> Option<Vec<String>> {
    match v {
        None | Some(Json::Null) => Some(Vec::new()),
        Some(Json::Array(items)) => items
            .iter()
            .map(|e| e.as_str().map(str::to_string))
            .collect(),
        _ => None,
    }
}

fn parse_failure(errors: &[(String, Option<usize>)]) -> Option<String> {
    let (_, line) = errors.first()?;
    Some(match line {
        Some(l) => format!("the YAML does not parse at line {}", l),
        None => "the YAML does not parse".to_string(),
    })
}

impl SpecImpactVerdicts {
    /// The verdicts of the YAML `text`; refused `verdictsInvalid`.
    pub fn read(text: &str) -> Result<SpecImpactVerdicts, SpecImpactSetRefusal> {
        let invalid = |why: String| SpecImpactSetRefusal {
            code: SpecImpactSetRefusalCode::VerdictsInvalid,
            message: format!("the verdicts do not read: {}", why),
        };
        let parsed = parse_embedded_yaml(text);
        if let Some(why) = parse_failure(&parsed.errors) {
            return Err(invalid(why));
        }
        let value = &parsed.value;
        if !matches!(value, Json::Object(_)) {
            return Err(invalid("the file is no map".to_string()));
        }
        let items = strings_of(value.get("changeItems"))
            .ok_or_else(|| invalid("changeItems is no list of strings".to_string()))?;
        let list = match value.get("verdicts") {
            Some(Json::Array(l)) => l,
            _ => return Err(invalid("verdicts is no list".to_string())),
        };
        let mut verdicts = Vec::new();
        for (i, e) in list.iter().enumerate() {
            let (path, verdict) = match (
                matches!(e, Json::Object(_)),
                e.get("path").and_then(|p| p.as_str()),
                e.get("verdict").and_then(|p| p.as_str()),
            ) {
                (true, Some(p), Some(v)) => (p.to_string(), v.to_string()),
                _ => {
                    return Err(invalid(format!(
                        "verdict {} has no path or no verdict",
                        i + 1
                    )))
                }
            };
            let reason = match e.get("reason") {
                None | Some(Json::Null) => None,
                Some(Json::Str(s)) => Some(s.clone()),
                Some(_) => {
                    return Err(invalid(format!("verdict {}: reason is no text", i + 1)));
                }
            };
            let change_items = match e.get("changeItems") {
                None | Some(Json::Null) => None,
                v => Some(strings_of(v).ok_or_else(|| {
                    invalid(format!(
                        "verdict {}: changeItems is no list of strings",
                        i + 1
                    ))
                })?),
            };
            verdicts.push(SpecImpactVerdict {
                path,
                verdict,
                change_items,
                reason,
            });
        }
        Ok(SpecImpactVerdicts {
            change_items: items,
            verdicts,
        })
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("changeItems", jss(&self.change_items)),
            (
                "verdicts",
                Json::Array(self.verdicts.iter().map(|v| v.to_json()).collect()),
            ),
        ])
    }
}

/// One test of the Phase 5 test mapping and the sections it tests.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecImpactTestMapping {
    /// The test (its name or file).
    pub test: String,
    /// The sections it tests: document paths or section ids.
    pub sections: Vec<String>,
}

/// The test mapping of the YAML (or JSON) `text`; refused `testsMapInvalid`.
pub fn read_impact_tests_map(
    text: &str,
) -> Result<Vec<SpecImpactTestMapping>, SpecImpactSetRefusal> {
    let invalid = |why: &str| SpecImpactSetRefusal {
        code: SpecImpactSetRefusalCode::TestsMapInvalid,
        message: format!("the test mapping does not read: {}", why),
    };
    let parsed = parse_embedded_yaml(text);
    if let Some(why) = parse_failure(&parsed.errors) {
        return Err(invalid(&why));
    }
    let tests = match (&parsed.value, parsed.value.get("tests")) {
        (Json::Object(_), Some(Json::Array(t))) => t,
        _ => return Err(invalid("it has no tests list")),
    };
    let mut out = Vec::new();
    for e in tests {
        let test = e.get("test").and_then(|t| t.as_str());
        let sections = match e.get("sections") {
            Some(Json::Array(s)) => s
                .iter()
                .map(|x| x.as_str().map(str::to_string))
                .collect::<Option<Vec<_>>>(),
            _ => None,
        };
        match (matches!(e, Json::Object(_)), test, sections) {
            (true, Some(t), Some(s)) => out.push(SpecImpactTestMapping {
                test: t.to_string(),
                sections: s,
            }),
            _ => return Err(invalid("a test has no name or no list of sections")),
        }
    }
    Ok(out)
}

/// What is wrong with the verdicts against the walk.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecImpactFindingCode {
    /// A section of the walk without a verdict for a change item (the topmost
    /// such section is named).
    MissingVerdict,
    /// A verdict on a path the walk does not hold.
    UnknownPath,
    /// A verdict that is none of `affected`, `needed`, `unaffected`.
    InvalidVerdict,
    /// A verdict naming a change item the file does not judge.
    UnknownChangeItem,
    /// Two verdicts on one path for one change item.
    DuplicateVerdict,
    /// No change item is judged.
    NoChangeItems,
}

impl SpecImpactFindingCode {
    /// The portable name.
    pub fn name(&self) -> &'static str {
        match self {
            SpecImpactFindingCode::MissingVerdict => "missingVerdict",
            SpecImpactFindingCode::UnknownPath => "unknownPath",
            SpecImpactFindingCode::InvalidVerdict => "invalidVerdict",
            SpecImpactFindingCode::UnknownChangeItem => "unknownChangeItem",
            SpecImpactFindingCode::DuplicateVerdict => "duplicateVerdict",
            SpecImpactFindingCode::NoChangeItems => "noChangeItems",
        }
    }
}

/// One finding of [`impact_set`]: the set is not written while there is one.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecImpactFinding {
    pub code: SpecImpactFindingCode,
    /// The path it concerns, `None` for the file as a whole.
    pub path: Option<String>,
    /// The change items it concerns.
    pub change_items: Vec<String>,
    pub message: String,
}

impl SpecImpactFinding {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            ("code", js(self.code.name())),
            ("path", self.path.as_deref().map(js).unwrap_or(Json::Null)),
            ("changeItems", jss(&self.change_items)),
            ("message", js(&self.message)),
        ])
    }
}

/// What [`impact_set`] answers.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecImpactSet {
    /// The findings; the set is written only without any.
    pub findings: Vec<SpecImpactFinding>,
    /// The impact set (the file's value); `None` with findings.
    pub data: Option<Json>,
}

impl SpecImpactSet {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        obj(vec![
            (
                "findings",
                Json::Array(self.findings.iter().map(|f| f.to_json()).collect()),
            ),
            ("set", self.data.clone().unwrap_or(Json::Null)),
        ])
    }
}

/// Whether the path `section` holds `path`: the path itself, a path below
/// it, or (a list) one of its items and below.
fn covers(section: &str, path: &str) -> bool {
    if path == section || (path.starts_with(section) && path[section.len()..].starts_with('/')) {
        return true;
    }
    if !(path.starts_with(section) && path[section.len()..].starts_with('-')) {
        return false;
    }
    let b = path.as_bytes();
    let start = section.len() + 1;
    let mut k = start;
    while k < b.len() && b[k].is_ascii_digit() {
        k += 1;
    }
    k > start && (k == b.len() || b[k] == b'/')
}

/// The IR document of `area`: `<CE-CODE>_<canonical id in snake case>.ir.yaml`
/// (`CE-DB_data_access.ir.yaml`).
pub fn code_specs_ir_document(area: &CodeSpecsArea) -> String {
    let chars: Vec<char> = area.canonical_id.chars().collect();
    let mut snake = String::new();
    let mut i = 0;
    while i < chars.len() {
        let c = chars[i];
        if (c.is_ascii_lowercase() || c.is_ascii_digit())
            && i + 1 < chars.len()
            && chars[i + 1].is_ascii_uppercase()
        {
            snake.push(c);
            snake.push('_');
            snake.push(chars[i + 1]);
            i += 2;
        } else {
            snake.push(c);
            i += 1;
        }
    }
    format!("{}_{}.ir.yaml", area.code, snake.to_lowercase())
}

struct Row<'w> {
    row: &'w SpecImpactRow,
    root: String,
    verdicts: Vec<(String, SpecImpactVerdictKind)>,
}

impl Row<'_> {
    fn own_id(&self) -> &str {
        self.row.chain.rsplit(" > ").next().unwrap_or("")
    }

    fn identified(&self) -> bool {
        matches!(
            self.row.kind,
            SpecImpactRowKind::Item | SpecImpactRowKind::Root
        )
    }

    fn verdict(&self, item: &str) -> Option<SpecImpactVerdictKind> {
        self.verdicts
            .iter()
            .find(|(i, _)| i == item)
            .map(|(_, k)| *k)
    }

    fn items_with(&self, kind: SpecImpactVerdictKind, order: &[String]) -> Vec<String> {
        order
            .iter()
            .filter(|i| self.verdict(i) == Some(kind))
            .cloned()
            .collect()
    }
}

/// The options of [`impact_set`] beyond the walk, the verdicts and the
/// catalogue.
#[derive(Debug, Clone, Default)]
pub struct SpecImpactSetInputs<'a> {
    /// The CodeSpecs extracts, where the release has reached them.
    pub extracts: Option<&'a [CodeSpecsExtract]>,
    /// The back-link index (`codespecs-backlinks`).
    pub backlinks: Option<&'a Json>,
    /// The Phase 5 test mapping.
    pub tests: Option<&'a [SpecImpactTestMapping]>,
    /// The product, for the set's header.
    pub product: Option<String>,
    /// The release's version, for the set's header.
    pub version: Option<String>,
}

/// The impact set of `walk` under `verdicts` (see the Dart reference
/// `impactSet`): the verdicts checked against the walk (findings: nothing
/// else answered), the sections written and relied on, the CodeSpecs areas
/// with their IR documents, the tests, the code, per change item, and the
/// size measure (`measure`).
pub fn impact_set(
    walk: &[SpecImpactRootWalk],
    verdicts: &SpecImpactVerdicts,
    catalog: &CodeSpecsAreaCatalog,
    inputs: &SpecImpactSetInputs<'_>,
) -> SpecImpactSet {
    let mut findings: Vec<SpecImpactFinding> = Vec::new();
    let mut rows: Vec<Row> = walk
        .iter()
        .flat_map(|w| {
            w.rows.iter().map(move |r| Row {
                row: r,
                root: w.section_id.clone(),
                verdicts: Vec::new(),
            })
        })
        .collect();
    let has_path = |p: &str| rows.iter().any(|r| r.row.path == p);

    // 1. The verdicts.
    let mut items: Vec<String> = verdicts.change_items.clone();
    if items.is_empty() {
        for v in &verdicts.verdicts {
            for i in v.change_items.iter().flatten() {
                if !items.contains(i) {
                    items.push(i.clone());
                }
            }
        }
    }
    if items.is_empty() {
        findings.push(SpecImpactFinding {
            code: SpecImpactFindingCode::NoChangeItems,
            path: None,
            change_items: Vec::new(),
            message: "the verdicts judge no change item".to_string(),
        });
    }
    let mut valid: Vec<(&SpecImpactVerdict, SpecImpactVerdictKind, Vec<String>)> = Vec::new();
    let mut seen: Vec<(String, Vec<String>)> = Vec::new();
    for v in &verdicts.verdicts {
        let kind = SpecImpactVerdictKind::ALL
            .iter()
            .find(|k| k.name() == v.verdict)
            .copied();
        let its: Vec<String> = v.change_items.clone().unwrap_or_else(|| items.clone());
        let mut ok = true;
        if !has_path(&v.path) {
            findings.push(SpecImpactFinding {
                code: SpecImpactFindingCode::UnknownPath,
                path: Some(v.path.clone()),
                change_items: its.clone(),
                message: format!("the walk holds no section {}", v.path),
            });
            ok = false;
        }
        if kind.is_none() {
            findings.push(SpecImpactFinding {
                code: SpecImpactFindingCode::InvalidVerdict,
                path: Some(v.path.clone()),
                change_items: its.clone(),
                message: format!("\"{}\" is none of affected, needed, unaffected", v.verdict),
            });
            ok = false;
        }
        let unknown: Vec<String> = its.iter().filter(|i| !items.contains(i)).cloned().collect();
        if !unknown.is_empty() {
            findings.push(SpecImpactFinding {
                code: SpecImpactFindingCode::UnknownChangeItem,
                path: Some(v.path.clone()),
                change_items: unknown.clone(),
                message: format!(
                    "the verdict on {} names {}, which the file does not judge",
                    v.path,
                    unknown.join(", ")
                ),
            });
            ok = false;
        }
        let slot = match seen.iter().position(|(p, _)| *p == v.path) {
            Some(k) => k,
            None => {
                seen.push((v.path.clone(), Vec::new()));
                seen.len() - 1
            }
        };
        let twice: Vec<String> = its
            .iter()
            .filter(|i| seen[slot].1.contains(i))
            .cloned()
            .collect();
        for i in &its {
            if !seen[slot].1.contains(i) {
                seen[slot].1.push(i.clone());
            }
        }
        if !twice.is_empty() {
            findings.push(SpecImpactFinding {
                code: SpecImpactFindingCode::DuplicateVerdict,
                path: Some(v.path.clone()),
                change_items: twice.clone(),
                message: format!("{} has two verdicts for {}", v.path, twice.join(", ")),
            });
            ok = false;
        }
        if ok {
            valid.push((v, kind.unwrap(), its));
        }
    }

    let mut missing: Vec<String> = Vec::new();
    for r in rows.iter_mut() {
        let mut lacking: Vec<String> = Vec::new();
        for i in &items {
            let mut best: Option<&(&SpecImpactVerdict, SpecImpactVerdictKind, Vec<String>)> = None;
            for e in &valid {
                if !e.2.contains(i) || !covers(&e.0.path, &r.row.path) {
                    continue;
                }
                if best.is_none_or(|b| e.0.path.len() > b.0.path.len()) {
                    best = Some(e);
                }
            }
            match best {
                None => lacking.push(i.clone()),
                Some(b) => r.verdicts.push((i.clone(), b.1)),
            }
        }
        if lacking.is_empty() || missing.iter().any(|m| covers(m, &r.row.path)) {
            continue;
        }
        missing.push(r.row.path.clone());
        findings.push(SpecImpactFinding {
            code: SpecImpactFindingCode::MissingVerdict,
            path: Some(r.row.path.clone()),
            change_items: lacking.clone(),
            message: format!(
                "{} and the sections below it have no verdict for {}",
                r.row.path,
                lacking.join(", ")
            ),
        });
    }
    if !findings.is_empty() {
        return SpecImpactSet {
            findings,
            data: None,
        };
    }

    // 2. Written and relied on (row indices).
    let affected = SpecImpactVerdictKind::Affected;
    let needed = SpecImpactVerdictKind::Needed;
    let written: Vec<usize> = (0..rows.len())
        .filter(|&k| !rows[k].items_with(affected, &items).is_empty())
        .collect();
    let relied: Vec<usize> = (0..rows.len())
        .filter(|&k| {
            rows[k].items_with(affected, &items).is_empty()
                && !rows[k].items_with(needed, &items).is_empty()
        })
        .collect();
    let scoped: Vec<usize> = written.iter().chain(relied.iter()).copied().collect();
    let is_scoped = |k: usize| scoped.contains(&k);
    let row_items = |r: &Row| {
        let w = r.items_with(affected, &items);
        if w.is_empty() {
            r.items_with(needed, &items)
        } else {
            w
        }
    };
    let row_json = |r: &Row| {
        obj(vec![
            ("path", js(&r.row.path)),
            ("root", js(&r.root)),
            ("chain", js(&r.row.chain)),
            ("kind", js(r.row.kind.name())),
            ("routing", js(r.row.routing.name())),
            ("routingValues", jss(&r.row.routing_values)),
            ("changeItems", jss(&row_items(r))),
        ])
    };

    // The deepest row at or above `path`.
    let section_of = |path: &str| -> Option<usize> {
        let mut p = path.to_string();
        loop {
            if let Some(k) = rows.iter().position(|r| r.row.path == p) {
                return Some(k);
            }
            match p.rfind('/') {
                Some(slash) if slash > 0 => p.truncate(slash),
                _ => return None,
            }
        }
    };

    // 3. Areas.
    let mut area_rows: Vec<(String, Vec<usize>)> = Vec::new();
    let area_hit = |area_rows: &mut Vec<(String, Vec<usize>)>, code: &str, k: usize| {
        let slot = match area_rows.iter().position(|(c, _)| c == code) {
            Some(s) => s,
            None => {
                area_rows.push((code.to_string(), Vec::new()));
                area_rows.len() - 1
            }
        };
        if !area_rows[slot].1.contains(&k) {
            area_rows[slot].1.push(k);
        }
    };
    for &k in &scoped {
        let r = &rows[k];
        if r.row.routing != CodeSpecsRoutingVerdict::FeedsCode {
            continue;
        }
        for part in &r.row.routing_values {
            for a in &catalog.areas {
                if a.part == *part {
                    area_hit(&mut area_rows, &a.code, k);
                }
            }
        }
    }
    // (entry, row) in the order the extracts hold them.
    let mut entry_rows: Vec<(&crate::spec_codespecs_extract::CodeSpecsExtractEntry, usize)> =
        Vec::new();
    for x in inputs.extracts.unwrap_or(&[]) {
        for e in &x.entries {
            let k = match section_of(&e.path) {
                Some(k) => k,
                None => continue,
            };
            entry_rows.push((e, k));
            if is_scoped(k) {
                area_hit(&mut area_rows, &x.area.code, k);
            }
        }
    }

    let paths_of = |hit: &[usize], among: &[usize]| -> Vec<String> {
        among
            .iter()
            .filter(|k| hit.contains(k))
            .map(|&k| rows[k].row.path.clone())
            .collect()
    };
    let items_of = |hit: &[usize]| -> Vec<String> {
        items
            .iter()
            .filter(|i| hit.iter().any(|&k| row_items(&rows[k]).contains(i)))
            .cloned()
            .collect()
    };
    let area_of = |code: &str| area_rows.iter().find(|(c, _)| c == code).map(|(_, h)| h);

    let mut areas: Vec<Json> = Vec::new();
    for a in &catalog.areas {
        let hit = match area_of(&a.code) {
            Some(h) => h,
            None => continue,
        };
        areas.push(obj(vec![
            ("area", js(&a.code)),
            ("part", js(&a.part)),
            ("ir", js(&format!("irspecs/{}", code_specs_ir_document(a)))),
            ("written", jss(&paths_of(hit, &written))),
            ("reliedOn", jss(&paths_of(hit, &relied))),
            ("changeItems", jss(&items_of(hit))),
        ]));
    }

    // 4. Tests.
    let mut test_list: Vec<Json> = Vec::new();
    let mut test_rows: Vec<(String, Vec<usize>)> = Vec::new();
    for t in inputs.tests.unwrap_or(&[]) {
        let hit: Vec<usize> = scoped
            .iter()
            .copied()
            .filter(|&k| {
                let r = &rows[k];
                t.sections
                    .iter()
                    .any(|s| covers(s, &r.row.path) || (r.identified() && r.own_id() == s))
            })
            .collect();
        if hit.is_empty() {
            continue;
        }
        test_list.push(obj(vec![
            ("test", js(&t.test)),
            ("written", jss(&paths_of(&hit, &written))),
            ("reliedOn", jss(&paths_of(&hit, &relied))),
            ("changeItems", jss(&items_of(&hit))),
        ]));
        match test_rows.iter_mut().find(|(n, _)| *n == t.test) {
            Some(slot) => slot.1 = hit,
            None => test_rows.push((t.test.clone(), hit)),
        }
    }

    // 5. Code.
    let mut code_list: Vec<Json> = Vec::new();
    let mut code_rows: Vec<(String, Vec<usize>)> = Vec::new();
    let declarations: &[Json] = inputs
        .backlinks
        .and_then(|b| b.get("declarations"))
        .and_then(|d| d.as_array())
        .unwrap_or(&[]);
    for d in declarations {
        let tokens: Vec<String> = d
            .get("tokens")
            .and_then(|t| t.as_array())
            .unwrap_or(&[])
            .iter()
            .map(dart_text)
            .collect();
        let mut hit: Vec<usize> = Vec::new();
        for (e, k) in &entry_rows {
            if !is_scoped(*k) || hit.contains(k) {
                continue;
            }
            if tokens.contains(&e.section_id)
                || e.instance_id.as_ref().is_some_and(|i| tokens.contains(i))
            {
                hit.push(*k);
            }
        }
        for &k in &scoped {
            let r = &rows[k];
            if r.identified() && tokens.iter().any(|t| t == r.own_id()) && !hit.contains(&k) {
                hit.push(k);
            }
        }
        if hit.is_empty() {
            continue;
        }
        let field = |f: &str| d.get(f).cloned().unwrap_or(Json::Null);
        let place = format!(
            "{}:{}",
            dart_text(&field("file")),
            dart_text(&field("line"))
        );
        code_list.push(obj(vec![
            ("locus", field("locus")),
            ("package", field("package")),
            ("name", field("name")),
            ("file", field("file")),
            ("line", field("line")),
            ("written", jss(&paths_of(&hit, &written))),
            ("reliedOn", jss(&paths_of(&hit, &relied))),
            ("changeItems", jss(&items_of(&hit))),
        ]));
        match code_rows.iter_mut().find(|(n, _)| *n == place) {
            Some(slot) => slot.1 = hit,
            None => code_rows.push((place, hit)),
        }
    }

    // 6. Per change item.
    let mut by_item: Vec<(String, Json)> = Vec::new();
    for i in &items {
        let has = |k: usize, kind: SpecImpactVerdictKind| rows[k].verdict(i) == Some(kind);
        let touches = |hit: &[usize]| hit.iter().any(|&k| has(k, affected) || has(k, needed));
        let entry = obj(vec![
            (
                "written",
                Json::Array(
                    (0..rows.len())
                        .filter(|&k| has(k, affected))
                        .map(|k| js(&rows[k].row.path))
                        .collect(),
                ),
            ),
            (
                "reliedOn",
                Json::Array(
                    (0..rows.len())
                        .filter(|&k| has(k, needed))
                        .map(|k| js(&rows[k].row.path))
                        .collect(),
                ),
            ),
            (
                "areas",
                Json::Array(
                    catalog
                        .areas
                        .iter()
                        .filter(|a| area_of(&a.code).is_some_and(|h| touches(h)))
                        .map(|a| js(&a.code))
                        .collect(),
                ),
            ),
            (
                "tests",
                Json::Array(
                    test_rows
                        .iter()
                        .filter(|(_, h)| touches(h))
                        .map(|(n, _)| js(n))
                        .collect(),
                ),
            ),
            (
                "code",
                Json::Array(
                    code_rows
                        .iter()
                        .filter(|(_, h)| touches(h))
                        .map(|(n, _)| js(n))
                        .collect(),
                ),
            ),
        ]);
        by_item.push((i.clone(), entry));
    }

    // 7. The size measure.
    let mut subtrees: Vec<String> = Vec::new();
    for (v, kind, _) in &valid {
        if *kind == affected && !subtrees.contains(&v.path) {
            subtrees.push(v.path.clone());
        }
    }
    let absent: Vec<&str> = walk
        .iter()
        .filter(|w| !w.present)
        .map(|w| w.section_id.as_str())
        .collect();
    let mut documents: Vec<String> = Vec::new();
    for &k in &written {
        if !documents.contains(&rows[k].root) {
            documents.push(rows[k].root.clone());
        }
    }
    let new_documents: Vec<String> = documents
        .iter()
        .filter(|d| absent.contains(&d.as_str()))
        .cloned()
        .collect();
    let mut notes: Vec<String> = Vec::new();
    if inputs.extracts.is_none() {
        notes
            .push("no CodeSpecs extracts: the areas come from the walk's routing only".to_string());
    }
    if inputs.tests.is_none() {
        notes.push("no test mapping: the tests are left empty".to_string());
    }
    if inputs.backlinks.is_none() {
        notes.push("no back-link index: the code is left empty".to_string());
    }
    let opt = |v: &Option<String>| v.as_deref().map(js).unwrap_or(Json::Null);

    let data = obj(vec![
        ("format", js(IMPACT_SET_FORMAT)),
        ("formatVersion", Json::Int(IMPACT_SET_FORMAT_VERSION)),
        ("product", opt(&inputs.product)),
        ("version", opt(&inputs.version)),
        ("changeItems", jss(&items)),
        (
            "written",
            Json::Array(written.iter().map(|&k| row_json(&rows[k])).collect()),
        ),
        (
            "reliedOn",
            Json::Array(relied.iter().map(|&k| row_json(&rows[k])).collect()),
        ),
        ("areas", Json::Array(areas)),
        ("tests", Json::Array(test_list)),
        ("code", Json::Array(code_list)),
        ("byChangeItem", Json::Object(by_item)),
        (
            "measure",
            obj(vec![
                ("subtrees", Json::Int(subtrees.len() as i64)),
                ("subtreePaths", jss(&subtrees)),
                ("sections", Json::Int(written.len() as i64)),
                ("documents", jss(&documents)),
                ("newDocuments", jss(&new_documents)),
            ]),
        ),
        ("notes", jss(&notes)),
    ]);
    SpecImpactSet {
        findings: Vec::new(),
        data: Some(data),
    }
}

/// `impact/evaluation.md`, generated from the verdicts and the set `set`
/// computed from them: the verdicts with their reasons, then per change item
/// what it writes and relies on and the size measure, and the findings when
/// there are any.
pub fn impact_evaluation_markdown(
    verdicts: &SpecImpactVerdicts,
    set: &SpecImpactSet,
    product: Option<&str>,
    version: Option<&str>,
) -> String {
    let cell = |s: &str| s.replace('|', "\\|").replace('\n', " ");
    let mut b = String::new();
    let line = |b: &mut String, s: &str| {
        b.push_str(s);
        b.push('\n');
    };
    line(&mut b, "# Impact Evaluation");
    line(&mut b, "");
    line(
        &mut b,
        "Generated from `impact/verdicts.yaml`; edit the verdicts, not this \
         part. The evaluation of record follows it.",
    );
    line(&mut b, "");
    if product.is_some() || version.is_some() {
        let s = format!(
            "Release: {} {}",
            product.unwrap_or(""),
            version.unwrap_or("")
        );
        line(&mut b, s.trim_end());
    }
    let items: Vec<String> = match &set.data {
        None => verdicts.change_items.clone(),
        Some(d) => strings(d.get("changeItems")),
    };
    line(
        &mut b,
        &format!(
            "Change items: {}",
            if items.is_empty() {
                "-".to_string()
            } else {
                items.join(", ")
            }
        ),
    );
    line(&mut b, "");
    line(&mut b, "## Verdicts");
    line(&mut b, "");
    line(&mut b, "| Path | Verdict | Change items | Reason |");
    line(&mut b, "| --- | --- | --- | --- |");
    for v in &verdicts.verdicts {
        let row = spec_markdown_table_row(&[
            format!("`{}`", cell(&v.path)),
            cell(&v.verdict),
            v.change_items.as_ref().unwrap_or(&items).join(", "),
            cell(v.reason.as_deref().unwrap_or("")),
        ]);
        line(&mut b, &row);
    }
    let data = match &set.data {
        None => {
            line(&mut b, "");
            line(&mut b, "## Findings");
            line(&mut b, "");
            line(
                &mut b,
                "The impact set is not written until these are resolved.",
            );
            line(&mut b, "");
            for f in &set.findings {
                line(&mut b, &format!("- `{}`: {}", f.code.name(), f.message));
            }
            return b;
        }
        Some(d) => d,
    };
    let by_item = data.get("byChangeItem");
    line(&mut b, "");
    line(&mut b, "## Per Change Item");
    for i in &items {
        let e = by_item.and_then(|m| m.get(i));
        let n = |k: &str| strings(e.and_then(|e| e.get(k))).len();
        let list = |k: &str| {
            let l = strings(e.and_then(|e| e.get(k)));
            if l.is_empty() {
                "-".to_string()
            } else {
                l.join(", ")
            }
        };
        line(&mut b, "");
        line(&mut b, &format!("### {}", i));
        line(&mut b, "");
        line(&mut b, &format!("- Written: {} section(s)", n("written")));
        line(
            &mut b,
            &format!("- Relied on: {} section(s)", n("reliedOn")),
        );
        line(&mut b, &format!("- CodeSpecs areas: {}", list("areas")));
        line(&mut b, &format!("- Tests: {}", list("tests")));
        line(&mut b, &format!("- Code: {}", list("code")));
    }
    let measure = data.get("measure");
    let names = |k: &str| {
        let l = strings(measure.and_then(|m| m.get(k)));
        if l.is_empty() {
            "none".to_string()
        } else {
            l.join(", ")
        }
    };
    let num = |k: &str| {
        measure
            .and_then(|m| m.get(k))
            .map(dart_text)
            .unwrap_or_else(|| "null".to_string())
    };
    line(&mut b, "");
    line(&mut b, "## Size Measure");
    line(&mut b, "");
    line(
        &mut b,
        &format!(
            "- Subtrees written: {} (the `affected` verdicts)",
            num("subtrees")
        ),
    );
    line(&mut b, &format!("- Sections written: {}", num("sections")));
    line(
        &mut b,
        &format!("- Documents written: {}", names("documents")),
    );
    line(
        &mut b,
        &format!("- New documents: {}", names("newDocuments")),
    );
    let notes = strings(data.get("notes"));
    if !notes.is_empty() {
        line(&mut b, "");
        line(&mut b, "## Notes");
        line(&mut b, "");
        for note in &notes {
            line(&mut b, &format!("- {}", note));
        }
    }
    b
}

// --- JSON helpers -------------------------------------------------------------

fn obj(pairs: Vec<(&str, Json)>) -> Json {
    Json::Object(pairs.into_iter().map(|(k, v)| (k.to_string(), v)).collect())
}

fn js(s: &str) -> Json {
    Json::Str(s.to_string())
}

fn jss(items: &[String]) -> Json {
    Json::Array(items.iter().map(|s| js(s)).collect())
}

/// The list `v` as strings (a non-string as Dart's interpolation writes it).
fn strings(v: Option<&Json>) -> Vec<String> {
    v.and_then(|v| v.as_array())
        .unwrap_or(&[])
        .iter()
        .map(dart_text)
        .collect()
}

/// `v` as Dart's string interpolation writes it.
pub(crate) fn dart_text(v: &Json) -> String {
    match v {
        Json::Null => "null".to_string(),
        Json::Str(s) => s.clone(),
        Json::Bool(b) => b.to_string(),
        other => crate::spec_json_schema::spec_json_encode(other),
    }
}
