//! `spec_release_folder` — a release folder created from its base release's
//! folder (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-FLD-INI; the
//! release document `PRM`, `tom_specs_model_rules.md` §2.7). A port of the
//! Dart reference `release/spec_release_folder.dart`.
//!
//! [`create_release_folder`] is pure: it takes the base folder's documents
//! and its `PRM` as data and answers what the new folder holds — every base
//! document with its heading change ids stripped, and a new `PRM` with its
//! release part filled in and the base's open state carried over. Reading
//! and writing the files is the caller's (`tomspecs :spec-release-create`).

use std::rc::Rc;

use crate::json::Json;
use crate::spec_change_items::is_release_version;
use crate::spec_document::{DocumentJson, ListJson, SpecDocument};
use crate::spec_document_set::SpecDocumentSet;
use crate::spec_embedded_api::SpecEmbeddedBinding;
use crate::spec_json_schema::SpecSchemaResolver;
use crate::spec_meta::SomMetaTree;
use crate::spec_meta_bridge::build_som_meta_tree;
use crate::spec_model::SpecModel;
use crate::spec_release::{
    read_spec_release, SpecDependencyChange, SpecRelease, SPEC_RELEASE_PRM_ROOT_SECTION_ID,
};
use crate::spec_release_checks::{
    release_line_findings, SpecReleaseFindingCode, SPEC_RELEASE_KINDS,
};

/// Why a release folder is not created, in the order the checks run.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub enum SpecReleaseFolderRefusalCode {
    /// The kind is none of [`SPEC_RELEASE_KINDS`].
    KindInvalid,
    /// No product is named.
    ProductMissing,
    /// The version is not semantic.
    VersionInvalid,
    /// The initial development has no base.
    InitialWithBase,
    /// A release other than the initial development needs its base.
    BaseMissing,
    /// The base's release document holds no release (`PRM`).
    BasePrmInvalid,
    /// The base is a release of another product.
    ProductMismatch,
    /// The base is not released; a withdrawn release is never a base.
    BaseNotReleased,
    /// The base's version is not semantic.
    BaseVersionInvalid,
    /// The version is not above the base's.
    VersionNotAbove,
    /// The part of the version that rises does not fit the kind.
    VersionBump,
    /// Another release of the product has the version.
    VersionUsed,
    /// A release that is not an emergency is in work on the line already.
    LineInWork,
    /// The base's documents do not form a document set.
    BaseDocuments,
    /// The base's dependency changes do not read.
    BaseDependencyChanges,
}

impl SpecReleaseFolderRefusalCode {
    /// The code's name as the corpus writes it.
    pub fn name(self) -> &'static str {
        use SpecReleaseFolderRefusalCode::*;
        match self {
            KindInvalid => "kindInvalid",
            ProductMissing => "productMissing",
            VersionInvalid => "versionInvalid",
            InitialWithBase => "initialWithBase",
            BaseMissing => "baseMissing",
            BasePrmInvalid => "basePrmInvalid",
            ProductMismatch => "productMismatch",
            BaseNotReleased => "baseNotReleased",
            BaseVersionInvalid => "baseVersionInvalid",
            VersionNotAbove => "versionNotAbove",
            VersionBump => "versionBump",
            VersionUsed => "versionUsed",
            LineInWork => "lineInWork",
            BaseDocuments => "baseDocuments",
            BaseDependencyChanges => "baseDependencyChanges",
        }
    }
}

/// A release folder [`create_release_folder`] does not create.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecReleaseFolderRefusal {
    /// Why.
    pub code: SpecReleaseFolderRefusalCode,
    /// What it concerns, when one thing: a version, a release document's
    /// name, a document's name.
    pub concerns: Option<String>,
    /// The refusal of the base's document set, for
    /// [`SpecReleaseFolderRefusalCode::BaseDocuments`]
    /// ([`SpecDocumentSetError::to_json`](crate::SpecDocumentSetError::to_json)).
    pub set: Option<Json>,
    /// What is wrong, in words.
    pub message: String,
}

impl SpecReleaseFolderRefusal {
    /// A refusal of `code` with `message`.
    pub fn new(code: SpecReleaseFolderRefusalCode, message: impl Into<String>) -> Self {
        SpecReleaseFolderRefusal {
            code,
            concerns: None,
            set: None,
            message: message.into(),
        }
    }

    fn concerning(mut self, concerns: &str) -> Self {
        self.concerns = Some(concerns.to_string());
        self
    }

    /// The canonical JSON form: `{code, concerns, set, message}`.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("code".into(), Json::Str(self.code.name().into())),
            ("concerns".into(), opt_str(&self.concerns)),
            ("set".into(), self.set.clone().unwrap_or(Json::Null)),
            ("message".into(), Json::Str(self.message.clone())),
        ])
    }
}

impl std::fmt::Display for SpecReleaseFolderRefusal {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "SpecReleaseFolderRefusal({}): {}",
            self.code.name(),
            self.message
        )
    }
}

impl std::error::Error for SpecReleaseFolderRefusal {}

/// The base release of a new release folder: its documents and its `PRM`.
#[derive(Debug, Clone)]
pub struct SpecReleaseFolderBase {
    /// The base's documents (its `documents/`) by file name, in the order
    /// read; the files of one root are fragments of one document.
    pub documents: Vec<(String, SpecDocument)>,
    /// The file name of the base's release document.
    pub prm_name: String,
    /// The base's release document.
    pub prm: SpecDocument,
}

/// What a new release folder holds, as [`create_release_folder`] answers it.
#[derive(Debug, Clone)]
pub struct SpecReleaseFolder {
    /// The file name of the new release document,
    /// `<product>.prm.tomspecs.yaml` unless named.
    pub prm_name: String,
    /// The new release document.
    pub prm: SpecDocument,
    /// The documents, by the base's file names in the base's order: each
    /// base document (or fragment) with its heading change ids stripped.
    pub documents: Vec<(String, SpecDocument)>,
    /// Per document (or fragment), the paths whose heading change ids were
    /// stripped, sorted; a document that held none is left out.
    pub stripped: Vec<(String, Vec<String>)>,
    /// The release part written: product, version, kind, line, status and
    /// base (`None` for the initial development), in that order.
    pub release: Vec<(String, Option<String>)>,
    /// The base's dependency changes carried over (not completed nor
    /// cancelled), by id, in entry order.
    pub carried_dependency_changes: Vec<String>,
    /// The base's dependency changes left behind, by id, in entry order.
    pub left_dependency_changes: Vec<String>,
    /// The base's synchronization points carried over (`open`,
    /// `differences`), by id, in list order.
    pub carried_sync_points: Vec<String>,
    /// The base's synchronization points left behind, by id, in list order.
    pub left_sync_points: Vec<String>,
    /// The base's providers, carried over with their ids, in list order.
    pub carried_providers: Vec<String>,
}

impl SpecReleaseFolder {
    /// The release field `key`, or `None`.
    pub fn release_field(&self, key: &str) -> Option<&str> {
        self.release
            .iter()
            .find(|(k, _)| k == key)
            .and_then(|(_, v)| v.as_deref())
    }

    /// The canonical JSON form (without the documents).
    pub fn to_json(&self) -> Json {
        let strs = |v: &[String]| Json::Array(v.iter().map(|s| Json::Str(s.clone())).collect());
        Json::Object(vec![
            ("prm".into(), Json::Str(self.prm_name.clone())),
            (
                "release".into(),
                Json::Object(
                    self.release
                        .iter()
                        .map(|(k, v)| (k.clone(), opt_str(v)))
                        .collect(),
                ),
            ),
            (
                "documents".into(),
                Json::Array(
                    self.documents
                        .iter()
                        .map(|(n, _)| Json::Str(n.clone()))
                        .collect(),
                ),
            ),
            (
                "stripped".into(),
                Json::Object(
                    self.stripped
                        .iter()
                        .map(|(n, p)| (n.clone(), strs(p)))
                        .collect(),
                ),
            ),
            (
                "carried".into(),
                Json::Object(vec![
                    (
                        "dependencyChanges".into(),
                        strs(&self.carried_dependency_changes),
                    ),
                    (
                        "synchronizationPoints".into(),
                        strs(&self.carried_sync_points),
                    ),
                    ("providers".into(), strs(&self.carried_providers)),
                ]),
            ),
            (
                "left".into(),
                Json::Object(vec![
                    (
                        "dependencyChanges".into(),
                        strs(&self.left_dependency_changes),
                    ),
                    ("synchronizationPoints".into(), strs(&self.left_sync_points)),
                ]),
            ),
        ])
    }
}

/// The dependency change statuses of a finished change: it is not carried
/// over.
pub const SPEC_FINISHED_DEPENDENCY_CHANGE_STATUSES: [&str; 2] = ["completed", "cancelled"];

/// The synchronization point states of a point not yet reached: it is
/// carried over.
pub const SPEC_OPEN_SYNC_POINT_STATES: [&str; 2] = ["open", "differences"];

/// The author a new `PRM`'s first revision entry names when the caller names
/// none.
pub const SPEC_RELEASE_FOLDER_AUTHOR: &str = "tomspecs :spec-release-create";

/// The status a new release folder's `PRM` is written with.
pub const SPEC_NEW_RELEASE_STATUS: &str = "planned";

/// What [`create_release_folder`] is asked for.
#[derive(Debug, Clone, Default)]
pub struct SpecReleaseFolderRequest<'a> {
    /// The product.
    pub product: &'a str,
    /// The new release's version.
    pub version: &'a str,
    /// The release kind ([`SPEC_RELEASE_KINDS`]).
    pub kind: &'a str,
    /// The line; default `<major>.x` of the version.
    pub line: Option<&'a str>,
    /// The new `PRM`'s file name; default `<product>.prm.tomspecs.yaml`.
    pub prm_name: Option<&'a str>,
    /// With a date, the `PRM`'s first revision entry is written.
    pub date: Option<&'a str>,
    /// The revision entry's author; default [`SPEC_RELEASE_FOLDER_AUTHOR`].
    pub author: Option<&'a str>,
}

/// The release folder of a release of `request.product` at
/// `request.version` of `request.kind` created from `base`
/// (`tom_specs_release_cycles.md` §RCY-FLD-CRE): every base document (or
/// fragment) with every heading change id stripped; a new `PRM` with its
/// release part filled in (status `planned`, base the base's version), the
/// base's providers, its dependency changes not yet finished and its
/// synchronization points not yet reached copied with their ids; with a
/// date, the `PRM`'s first revision entry (`RVENT-REVS-1`). The initial
/// development (`initial`, no base) gets no document and a `PRM` without a
/// base.
///
/// `releases` are the product's other releases: the version is refused when
/// one has it, and a release that is not an emergency when one is in work on
/// its line already (the new release taken as in work, last). Releases of
/// other products are ignored. `schemas` finds the embedded schemas (`None`:
/// the bundled copies).
///
/// The checks run in the order of [`SpecReleaseFolderRefusalCode`]; the
/// first that fails refuses.
pub fn create_release_folder(
    model: &SpecModel,
    request: &SpecReleaseFolderRequest<'_>,
    base: Option<&SpecReleaseFolderBase>,
    releases: &[SpecRelease],
    schemas: Option<&SpecSchemaResolver>,
) -> Result<SpecReleaseFolder, SpecReleaseFolderRefusal> {
    use SpecReleaseFolderRefusalCode as C;
    let product = request.product;
    let version = request.version;
    let kind = request.kind;
    let refuse = |code, message: String| SpecReleaseFolderRefusal::new(code, message);

    if !SPEC_RELEASE_KINDS.contains(&kind) {
        return Err(refuse(
            C::KindInvalid,
            format!(
                "the kind {} is none of {}",
                kind,
                SPEC_RELEASE_KINDS.join(", ")
            ),
        )
        .concerning(kind));
    }
    if product.is_empty() {
        return Err(refuse(
            C::ProductMissing,
            "the release names no product".into(),
        ));
    }
    if !is_release_version(version) {
        return Err(refuse(
            C::VersionInvalid,
            format!(
                "the version {} is not semantic (major.minor.patch)",
                version
            ),
        )
        .concerning(version));
    }
    if kind == "initial" {
        if let Some(b) = base {
            return Err(refuse(
                C::InitialWithBase,
                "the initial development is created without a base".into(),
            )
            .concerning(&b.prm_name));
        }
    }
    if kind != "initial" && base.is_none() {
        return Err(refuse(
            C::BaseMissing,
            format!(
                "{} {} release is created from its base release",
                article(kind),
                kind
            ),
        ));
    }

    let mut base_release: Option<SpecRelease> = None;
    if let Some(b) = base {
        base_release = SpecDocumentSet::new(model, vec![(b.prm_name.clone(), b.prm.clone())])
            .ok()
            .and_then(|set| read_spec_release(&set).ok().flatten());
        let Some(br) = base_release.as_ref() else {
            return Err(refuse(
                C::BasePrmInvalid,
                format!("{} is no release document (PRM)", b.prm_name),
            )
            .concerning(&b.prm_name));
        };
        let rel = &br.release;
        if rel.product.as_deref() != Some(product) {
            return Err(refuse(
                C::ProductMismatch,
                format!(
                    "the base {} is a release of {}, not of {}",
                    br.label(),
                    rel.product.as_deref().unwrap_or("no product"),
                    product
                ),
            )
            .concerning(&b.prm_name));
        }
        if rel.status.as_deref() != Some("released") {
            return Err(refuse(
                C::BaseNotReleased,
                format!(
                    "the base {} is {}, not released{}",
                    br.label(),
                    rel.status.as_deref().unwrap_or("without a status"),
                    if rel.status.as_deref() == Some("withdrawn") {
                        "; a withdrawn release is never a base"
                    } else {
                        ""
                    }
                ),
            )
            .concerning(&b.prm_name));
        }
        let base_version = rel.version.clone().unwrap_or_default();
        if !is_release_version(&base_version) {
            return Err(refuse(
                C::BaseVersionInvalid,
                format!(
                    "the base's version {} is not semantic",
                    if base_version.is_empty() {
                        "(none)"
                    } else {
                        &base_version
                    }
                ),
            )
            .concerning(&b.prm_name));
        }
        if compare_release_versions(version, &base_version) <= 0 {
            return Err(refuse(
                C::VersionNotAbove,
                format!(
                    "the version {} is not above the base {}",
                    version, base_version
                ),
            )
            .concerning(&base_version));
        }
        let bump = release_version_bump(&base_version, version);
        let wanted = match kind {
            "major" => "major",
            "minor" => "minor",
            _ => "patch",
        };
        if bump != Some(wanted) {
            return Err(refuse(
                C::VersionBump,
                format!(
                    "from {}, {} is {}; {} {} release is a {} step{}",
                    base_version,
                    version,
                    match bump {
                        None => "no major, minor or patch step".to_string(),
                        Some(b) => format!("a {} step", b),
                    },
                    article(kind),
                    kind,
                    wanted,
                    if kind == "emergency" {
                        " of the production release"
                    } else {
                        ""
                    }
                ),
            )
            .concerning(&base_version));
        }
    }

    let name = request
        .prm_name
        .map(str::to_string)
        .unwrap_or_else(|| format!("{}.prm.tomspecs.yaml", product));
    let line = request
        .line
        .map(str::to_string)
        .unwrap_or_else(|| line_of(version));
    let release: Vec<(String, Option<String>)> = vec![
        ("product".into(), Some(product.to_string())),
        ("version".into(), Some(version.to_string())),
        ("kind".into(), Some(kind.to_string())),
        ("line".into(), Some(line.clone())),
        ("status".into(), Some(SPEC_NEW_RELEASE_STATUS.to_string())),
        (
            "base".into(),
            base_release
                .as_ref()
                .and_then(|r| r.release.version.clone()),
        ),
    ];
    let mut builder = PrmBuilder::new(model, schemas);
    builder.release(&release);

    // The line checks: the new release taken as in work, after the others.
    let mine: Vec<&SpecRelease> = releases
        .iter()
        .filter(|r| r.release.product.as_deref() == Some(product))
        .collect();
    if !mine.is_empty() {
        const PROBE_NAME: &str = "\u{0000}new";
        let mut probe = SpecDocument::new();
        probe.load_json(&builder.doc.to_json());
        probe.set_form_field(&builder.release_form(), "status", "inWork");
        let probe_release = SpecDocumentSet::new(model, vec![(PROBE_NAME.to_string(), probe)])
            .ok()
            .and_then(|set| read_spec_release(&set).ok().flatten())
            .expect("the new release reads");
        let mut all = mine.clone();
        all.push(&probe_release);
        let findings: Vec<_> = release_line_findings(&all)
            .into_iter()
            .filter(|f| f.document == PROBE_NAME)
            .collect();
        for f in &findings {
            if f.code == SpecReleaseFindingCode::PrmVersion {
                let concerns = f.concerns.clone().unwrap_or_default();
                return Err(refuse(
                    C::VersionUsed,
                    format!(
                        "the version {} of {} is the version of {} already",
                        version, product, concerns
                    ),
                )
                .concerning(&concerns));
            }
        }
        for f in &findings {
            if f.code == SpecReleaseFindingCode::PrmLineInWork {
                let concerns = f.concerns.clone().unwrap_or_default();
                return Err(refuse(
                    C::LineInWork,
                    format!(
                        "line {} of {} has {} in work already; one release that is not an \
                         emergency is in work per line",
                        line, product, concerns
                    ),
                )
                .concerning(&concerns));
            }
        }
    }

    let mut documents: Vec<(String, SpecDocument)> = Vec::new();
    let mut stripped: Vec<(String, Vec<String>)> = Vec::new();
    if let Some(b) = base {
        if !b.documents.is_empty() {
            if let Err(e) = SpecDocumentSet::from_fragments(model, b.documents.clone()) {
                let mut r = refuse(
                    C::BaseDocuments,
                    format!(
                        "the base's documents do not form a document set: {}",
                        e.message
                    ),
                );
                r.set = Some(e.to_json());
                return Err(r);
            }
        }
        for (n, d) in &b.documents {
            let mut copy = SpecDocument::new();
            copy.load_json(&d.to_json());
            copy.set_embedded_binding(d.embedded_binding());
            let mut paths = copy.changes_paths();
            paths.sort();
            for p in &paths {
                copy.set_changes(p, &[]);
            }
            if !paths.is_empty() {
                stripped.push((n.clone(), paths));
            }
            documents.push((n.clone(), copy));
        }
    }

    let mut carried_deps = Vec::new();
    let mut left_deps = Vec::new();
    let mut carried_sync = Vec::new();
    let mut left_sync = Vec::new();
    let mut providers = Vec::new();
    if let (Some(br), Some(b)) = (base_release.as_ref(), base) {
        if let Some(error) = &br.dependency_changes_error {
            return Err(refuse(
                C::BaseDependencyChanges,
                format!("the base's dependency changes do not read ({})", error),
            )
            .concerning(&br.dependency_changes_path));
        }
        for p in &br.providers {
            builder.copy_item(&b.prm, &p.path, "providers", &p.id);
            providers.push(p.id.clone());
        }
        for s in &br.sync_points {
            if SPEC_OPEN_SYNC_POINT_STATES.contains(&s.state.as_deref().unwrap_or("\u{0}")) {
                builder.copy_item(&b.prm, &s.path, "synchronizationPoints", &s.id);
                carried_sync.push(s.id.clone());
            } else {
                left_sync.push(s.id.clone());
            }
        }
        let mut entries = Vec::new();
        for d in &br.dependency_changes {
            if SPEC_FINISHED_DEPENDENCY_CHANGE_STATUSES
                .contains(&d.status.as_deref().unwrap_or("\u{0}"))
            {
                left_deps.push(d.id.clone());
            } else {
                entries.push(owned_by(d, version));
                carried_deps.push(d.id.clone());
            }
        }
        if !entries.is_empty() {
            builder.dependency_changes(entries);
        }
    }

    if let Some(date) = request.date.filter(|d| !d.is_empty()) {
        let from = base_release
            .as_ref()
            .and_then(|r| r.release.version.clone());
        let author = request
            .author
            .filter(|a| !a.is_empty())
            .unwrap_or(SPEC_RELEASE_FOLDER_AUTHOR);
        builder.revision(
            version,
            date,
            author,
            &format!(
                "The release document of {}@{} ({}) created{}.",
                product,
                version,
                kind,
                match &from {
                    None => String::new(),
                    Some(f) => format!(" from its base {}", f),
                }
            ),
        );
    }

    Ok(SpecReleaseFolder {
        prm_name: name,
        prm: builder.doc,
        documents,
        stripped,
        release,
        carried_dependency_changes: carried_deps,
        left_dependency_changes: left_deps,
        carried_sync_points: carried_sync,
        left_sync_points: left_sync,
        carried_providers: providers,
    })
}

/// `d`'s entry as the release `version` carries it over: an entry this
/// release needs (`spec.neededBy.release` naming `version`) becomes its own,
/// the key dropped; any other unchanged.
fn owned_by(d: &SpecDependencyChange, version: &str) -> Json {
    if d.needed_by_version().as_deref() != Some(version) {
        return d.entry.clone();
    }
    let Json::Object(entry) = &d.entry else {
        return d.entry.clone();
    };
    let Some(Json::Object(spec)) = d.entry.get("spec") else {
        return d.entry.clone();
    };
    let Some(Json::Object(needed_by)) = d.entry.get("spec").and_then(|s| s.get("neededBy")) else {
        return d.entry.clone();
    };
    let needed_by: Vec<(String, Json)> = needed_by
        .iter()
        .filter(|(k, _)| k != "release")
        .cloned()
        .collect();
    let spec: Vec<(String, Json)> = spec
        .iter()
        .map(|(k, v)| {
            if k == "neededBy" {
                (k.clone(), Json::Object(needed_by.clone()))
            } else {
                (k.clone(), v.clone())
            }
        })
        .collect();
    Json::Object(
        entry
            .iter()
            .map(|(k, v)| {
                if k == "spec" {
                    (k.clone(), Json::Object(spec.clone()))
                } else {
                    (k.clone(), v.clone())
                }
            })
            .collect(),
    )
}

/// Compares two semantic versions by precedence (Semantic Versioning, item
/// 11): the major, minor and patch numerically, then a version with a
/// pre-release below the same version without; pre-release identifiers
/// numerically when both are numbers, else by code units, a number below a
/// word, fewer identifiers below more. The build part is ignored. Negative
/// when `a` is below `b`, 0 when equal, positive when above. Numbers are
/// compared by their digits (length, then code units), so no number is
/// parsed.
pub fn compare_release_versions(a: &str, b: &str) -> i32 {
    let (ca, pa) = split_version(a);
    let (cb, pb) = split_version(b);
    for i in 0..3 {
        let c = compare_numbers(
            ca.get(i).copied().unwrap_or(""),
            cb.get(i).copied().unwrap_or(""),
        );
        if c != 0 {
            return c;
        }
    }
    let (pa, pb) = match (pa, pb) {
        (None, None) => return 0,
        (None, Some(_)) => return 1,
        (Some(_), None) => return -1,
        (Some(x), Some(y)) => (x, y),
    };
    let xa: Vec<&str> = pa.split('.').collect();
    let xb: Vec<&str> = pb.split('.').collect();
    for i in 0..xa.len().min(xb.len()) {
        let na = is_numeric(xa[i]);
        let nb = is_numeric(xb[i]);
        let c = if na && nb {
            compare_numbers(xa[i], xb[i])
        } else if na {
            -1
        } else if nb {
            1
        } else {
            ord(xa[i].cmp(xb[i]))
        };
        if c != 0 {
            return if c < 0 { -1 } else { 1 };
        }
    }
    ord(xa.len().cmp(&xb.len()))
}

/// Which part of `base`'s `major.minor.patch` rises to `version`: `major`
/// (minor and patch 0), `minor` (same major, patch 0), `patch` (same major
/// and minor), or `None` when none does in that form.
pub fn release_version_bump(base: &str, version: &str) -> Option<&'static str> {
    let (b, _) = split_version(base);
    let (v, _) = split_version(version);
    fn part<'a>(x: &[&'a str], i: usize) -> &'a str {
        x.get(i).copied().unwrap_or("")
    }
    let major = compare_numbers(part(&v, 0), part(&b, 0));
    let minor = compare_numbers(part(&v, 1), part(&b, 1));
    let patch = compare_numbers(part(&v, 2), part(&b, 2));
    if major > 0 {
        return (part(&v, 1) == "0" && part(&v, 2) == "0").then_some("major");
    }
    if major < 0 {
        return None;
    }
    if minor > 0 {
        return (part(&v, 2) == "0").then_some("minor");
    }
    if minor < 0 {
        return None;
    }
    (patch > 0).then_some("patch")
}

fn ord(o: std::cmp::Ordering) -> i32 {
    match o {
        std::cmp::Ordering::Less => -1,
        std::cmp::Ordering::Equal => 0,
        std::cmp::Ordering::Greater => 1,
    }
}

fn is_numeric(s: &str) -> bool {
    !s.is_empty() && s.bytes().all(|c| c.is_ascii_digit())
}

fn split_version(version: &str) -> (Vec<&str>, Option<&str>) {
    let v = match version.find('+') {
        Some(p) => &version[..p],
        None => version,
    };
    let (core, pre) = match v.find('-') {
        Some(d) => (&v[..d], Some(&v[d + 1..])),
        None => (v, None),
    };
    (core.split('.').collect(), pre)
}

fn compare_numbers(a: &str, b: &str) -> i32 {
    if a.len() != b.len() {
        return if a.len() < b.len() { -1 } else { 1 };
    }
    ord(a.cmp(b))
}

/// The article before `word`: `an` before a vowel, else `a`.
fn article(word: &str) -> &'static str {
    match word.chars().next() {
        Some(c) if "aeiou".contains(c) => "an",
        _ => "a",
    }
}

fn line_of(version: &str) -> String {
    let dot = version.find('.').unwrap_or(version.len());
    format!("{}.x", &version[..dot])
}

fn opt_str(v: &Option<String>) -> Json {
    match v {
        Some(s) => Json::Str(s.clone()),
        None => Json::Null,
    }
}

/// Writes a new `PRM` along the model's member names.
struct PrmBuilder<'m> {
    model: &'m SpecModel,
    schemas: Option<&'m SpecSchemaResolver>,
    tree: SomMetaTree,
    doc: SpecDocument,
}

impl<'m> PrmBuilder<'m> {
    fn new(model: &'m SpecModel, schemas: Option<&'m SpecSchemaResolver>) -> Self {
        let root_type = model
            .roots
            .iter()
            .find(|r| r.section_id == SPEC_RELEASE_PRM_ROOT_SECTION_ID)
            .map(|r| r.type_.clone())
            .expect("the model has a release document root");
        let tree = build_som_meta_tree(model, &root_type).expect("the release document's tree");
        let mut doc = SpecDocument::new();
        doc.set_embedded_binding(Some(Rc::new(SpecEmbeddedBinding::new(model, None))));
        PrmBuilder {
            model,
            schemas,
            tree,
            doc,
        }
    }

    fn root(&self) -> String {
        self.tree.root.segment().to_string()
    }

    fn member(&self, member: &str) -> String {
        match self.tree.root.child_by_member(member) {
            None => format!("{}/{}", self.root(), member),
            Some(n) => format!("{}/{}", self.root(), n.segment()),
        }
    }

    /// The release part's form path.
    fn release_form(&self) -> String {
        let form = self.tree.root.child_by_member("release").and_then(|r| {
            r.child_by_member("content")
                .map(|c| c.segment().to_string())
        });
        format!(
            "{}/{}",
            self.member("release"),
            form.unwrap_or_else(|| "content".into())
        )
    }

    fn release(&mut self, fields: &[(String, Option<String>)]) {
        let form = self.release_form();
        for (k, v) in fields {
            if let Some(v) = v.as_deref().filter(|v| !v.is_empty()) {
                self.doc.set_form_field(&form, k, v);
            }
        }
    }

    /// Appends a copy of the list item `item_path` of `from` to the list
    /// member `member` of the root, with the section id `id`: every value
    /// under the item but its heading change ids.
    fn copy_item(&mut self, from: &SpecDocument, item_path: &str, member: &str, id: &str) {
        let list = self.member(member);
        let new_path = self
            .doc
            .add_list_item_with_section_id(&list, id)
            .unwrap_or_else(|_| self.doc.add_list_item(&list));
        let src = from.to_json();
        let mut dst: DocumentJson = self.doc.to_json();
        let under = |k: &str| {
            k == item_path
                || k.starts_with(&format!("{}/", item_path))
                || k.starts_with(&format!("{}-", item_path))
        };
        let re = |k: &str| format!("{}{}", new_path, &k[item_path.len()..]);
        for (k, v) in &src.content {
            if under(k) {
                dst.content.insert(re(k), v.clone());
            }
        }
        for (k, v) in &src.forms {
            if under(k) {
                dst.forms.insert(re(k), v.clone());
            }
        }
        for (k, v) in &src.headlines {
            if under(k) {
                dst.headlines.insert(re(k), v.clone());
            }
        }
        for (k, v) in &src.code_specs {
            if under(k) {
                dst.code_specs.insert(re(k), v.clone());
            }
        }
        for (k, v) in &src.units {
            if under(k) {
                dst.units.insert(re(k), v.clone());
            }
        }
        for (k, v) in &src.lists {
            if !under(k) {
                continue;
            }
            dst.lists.insert(
                re(k),
                ListJson {
                    seq: v.seq,
                    items: v.items.iter().map(|i| re(i)).collect(),
                    ids: v.ids.iter().map(|(p, i)| (re(p), i.clone())).collect(),
                },
            );
        }
        self.doc.load_json(&dst);
    }

    /// The first entry of the revision history, when the model's release
    /// document has one.
    fn revision(&mut self, version: &str, date: &str, author: &str, summary: &str) {
        if self.tree.root.child_by_member("revisionHistory").is_none() {
            return;
        }
        let list = self.member("revisionHistory");
        let item = self
            .doc
            .add_list_item_with_section_id(&list, "RVENT-REVS-1")
            .unwrap_or_else(|_| self.doc.add_list_item(&list));
        self.doc.set_headline(&item, version);
        let form = format!("{}/content", item);
        self.doc.set_form_field(&form, "version", version);
        self.doc.set_form_field(&form, "date", date);
        self.doc.set_form_field(&form, "author", author);
        self.doc.set_form_field(&form, "summary", summary);
    }

    fn dependency_changes(&mut self, entries: Vec<Json>) {
        let content = self
            .tree
            .root
            .child_by_member("dependencyChanges")
            .and_then(|n| {
                n.child_by_member("content")
                    .map(|c| c.segment().to_string())
            })
            .unwrap_or_else(|| "content".into());
        let path = format!("{}/{}", self.member("dependencyChanges"), content);
        let _ = self
            .doc
            .set_embedded(&path, &Json::Array(entries), self.model, self.schemas);
    }
}
