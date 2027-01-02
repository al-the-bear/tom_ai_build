//! The dependency double check (`tom_specs_release_cycles.md`, the
//! dependency changes; `tomspecs :spec-dep-check`) — the port of the Dart
//! reference's `spec_dep_check.dart`: the two records of every dependency
//! change and every change item — the release document `PRM` and the todo
//! files — compared, read-only.
//!
//! The `PRM` side is a [`SpecRelease`] with its document set; the todo side
//! is a neutral snapshot, [`SpecDepTodo`], which the caller reads from the
//! todo files, so the check itself reads no file and runs alike in every
//! runtime. The conformance tier `dep_check_cases.json` holds the ports to
//! one outcome.

use std::collections::{HashMap, HashSet};

use crate::json::Json;
use crate::spec_consolidate::SPEC_TAKEN_ITEM_STATUSES;
use crate::spec_diff::{spec_diff, SpecDiffOptions};
use crate::spec_document::SpecDocument;
use crate::spec_document_set::SpecDocumentSet;
use crate::spec_meta::SomMetaTree;
use crate::spec_meta_bridge::build_som_meta_tree;
use crate::spec_model::SpecModel;
use crate::spec_release::{SpecDependencyChange, SpecGeneratedTodo, SpecRelease};
use crate::spec_release_checks::{
    dependency_change_available, release_registry_ids, SPEC_LEFT_ITEM_STATUSES,
};
use crate::spec_sync_check::{align_extract, extract_body_documents};

/// The code of a double-check finding.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum SpecDepCheckCode {
    /// A dependency change with no generated todo that resolves to a live
    /// record (an entry absent at `--since` is excused).
    DepNotFiled,
    /// A todo whose `source` names an entry of this `PRM` that does not exist.
    DepOrphanTodo,
    /// An entry's recorded status or flow status differs from its todo's, or
    /// a generated todo's `source` names another entry and is not accepted as
    /// shared.
    DepStateMismatch,
    /// A generated todo's body (its interface extract) differs from the
    /// current interface section; `side` says who changed it.
    DepBodyDrift,
    /// A member of a generated group that no entry lists.
    DepAddedTodo,
    /// A taken item or feature needs a dependency change that is not ready by
    /// the gate (or, without a gate, not planned available by the release).
    DepNotAvailable,
    /// An entry no change item, feature, stage or deferred item needs.
    DepUnneeded,
    /// An interface of the integration specification naming a provider, with
    /// no dependency change for it and not offered as is.
    DepMissing,
    /// A generated todo resolving to a deleted record.
    DepRefDeleted,
    /// A change item whose `todo` does not resolve.
    CiNoTodo,
    /// A todo whose `change_item` names an item this `PRM` lacks, or one
    /// dropped or moved.
    CiTodoNotInSet,
    /// An item taken or later whose todo is cancelled, or one delivered whose
    /// todo is open.
    CiStateMismatch,
    /// Two todos naming one change item.
    CiTwoTodos,
    /// A todo file that does not parse.
    TodoFileUnreadable,
}

impl SpecDepCheckCode {
    /// Every code, in declaration order.
    pub const ALL: [SpecDepCheckCode; 14] = [
        SpecDepCheckCode::DepNotFiled,
        SpecDepCheckCode::DepOrphanTodo,
        SpecDepCheckCode::DepStateMismatch,
        SpecDepCheckCode::DepBodyDrift,
        SpecDepCheckCode::DepAddedTodo,
        SpecDepCheckCode::DepNotAvailable,
        SpecDepCheckCode::DepUnneeded,
        SpecDepCheckCode::DepMissing,
        SpecDepCheckCode::DepRefDeleted,
        SpecDepCheckCode::CiNoTodo,
        SpecDepCheckCode::CiTodoNotInSet,
        SpecDepCheckCode::CiStateMismatch,
        SpecDepCheckCode::CiTwoTodos,
        SpecDepCheckCode::TodoFileUnreadable,
    ];

    /// The code's name, as the corpus writes it.
    pub fn name(self) -> &'static str {
        match self {
            SpecDepCheckCode::DepNotFiled => "depNotFiled",
            SpecDepCheckCode::DepOrphanTodo => "depOrphanTodo",
            SpecDepCheckCode::DepStateMismatch => "depStateMismatch",
            SpecDepCheckCode::DepBodyDrift => "depBodyDrift",
            SpecDepCheckCode::DepAddedTodo => "depAddedTodo",
            SpecDepCheckCode::DepNotAvailable => "depNotAvailable",
            SpecDepCheckCode::DepUnneeded => "depUnneeded",
            SpecDepCheckCode::DepMissing => "depMissing",
            SpecDepCheckCode::DepRefDeleted => "depRefDeleted",
            SpecDepCheckCode::CiNoTodo => "ciNoTodo",
            SpecDepCheckCode::CiTodoNotInSet => "ciTodoNotInSet",
            SpecDepCheckCode::CiStateMismatch => "ciStateMismatch",
            SpecDepCheckCode::CiTwoTodos => "ciTwoTodos",
            SpecDepCheckCode::TodoFileUnreadable => "todoFileUnreadable",
        }
    }

    /// The code named `name`, or `None`.
    pub fn from_name(name: &str) -> Option<SpecDepCheckCode> {
        Self::ALL.iter().copied().find(|c| c.name() == name)
    }
}

/// The process entry of a todo as the check reads it: a state-only process
/// (a flow) with its status.
#[derive(Debug, Clone, PartialEq, Default)]
pub struct SpecDepTodoProcess {
    /// The process id.
    pub process: String,
    /// The quest whose flow it is; `None` for the todo's own quest.
    pub owner: Option<String>,
    /// Its status, as written.
    pub status: Option<String>,
}

impl SpecDepTodoProcess {
    /// Reads one `processes` entry as the todo file holds it.
    pub fn from_json(json: &Json) -> SpecDepTodoProcess {
        SpecDepTodoProcess {
            process: dart_text(json.get("process")),
            owner: opt_str(json.get("owner")),
            status: opt_str(json.get("status")),
        }
    }
}

/// One todo as the double check reads it: a record of the quests' todo
/// files (live, archived or deleted), pointers already resolved.
#[derive(Debug, Clone, PartialEq, Default)]
pub struct SpecDepTodo {
    /// `<quest>/<id>`.
    pub ref_: String,
    /// Its `status`, as written.
    pub status: Option<String>,
    /// Its `source`, as written.
    pub source: Option<String>,
    /// Its `change_item`, as written.
    pub change_item: Option<String>,
    /// Its `body`, as written.
    pub body: Option<String>,
    /// Its `body_type`, as written.
    pub body_type: Option<String>,
    /// Its `due` date, as written (the provider's expected availability).
    pub due: Option<String>,
    /// The file it was read from (for the reader).
    pub file: Option<String>,
    /// Whether the record is deleted (in a `-deleted` sibling).
    pub deleted: bool,
    /// Its `processes` entries.
    pub processes: Vec<SpecDepTodoProcess>,
    /// A group's members (`comprised_of`), each `<quest>/<id>`.
    pub members: Vec<String>,
    /// Its title, as written (the candidates sync compares it).
    pub title: Option<String>,
    /// Its description, as written.
    pub description: Option<String>,
    /// Its group kind (`candidates` for a product's candidates group).
    pub group_kind: Option<String>,
    /// The product it belongs to, as written.
    pub product: Option<String>,
    /// The todos blocking it (`blocked_by`), as written.
    pub blocked_by: Vec<String>,
    /// The todos it depends on inside its group (`dependencies`), as written.
    pub dependencies: Vec<String>,
    /// The todo whose work filed it (`filed_by.todo`), as written:
    /// `<quest>/<id>` or a bare id of its own quest.
    pub filed_by_todo: Option<String>,
}

impl SpecDepTodo {
    /// The quest part of `ref_`.
    pub fn quest(&self) -> &str {
        match self.ref_.find('/') {
            Some(i) => &self.ref_[..i],
            None => "",
        }
    }

    /// Reads the snapshot form the conformance cases use (`ref`, `status`,
    /// `source`, `change_item`, `body`, `body_type`, `due`, `file`,
    /// `deleted`, `processes`, `members`, `title`, `description`,
    /// `group_kind`, `product`, `blocked_by`, `dependencies`,
    /// `filed_by.todo`).
    pub fn from_json(json: &Json) -> SpecDepTodo {
        let texts = |key: &str| -> Vec<String> {
            json.get(key)
                .and_then(|v| v.as_array())
                .map(|items| items.iter().map(|x| dart_text(Some(x))).collect())
                .unwrap_or_default()
        };
        SpecDepTodo {
            ref_: dart_text(json.get("ref")),
            status: opt_str(json.get("status")),
            source: opt_str(json.get("source")),
            change_item: opt_str(json.get("change_item")),
            body: opt_str(json.get("body")),
            body_type: opt_str(json.get("body_type")),
            due: opt_str(json.get("due")),
            file: opt_str(json.get("file")),
            deleted: json.get("deleted").and_then(|v| v.as_bool()) == Some(true),
            processes: json
                .get("processes")
                .and_then(|v| v.as_array())
                .map(|items| items.iter().map(SpecDepTodoProcess::from_json).collect())
                .unwrap_or_default(),
            members: texts("members"),
            title: opt_str(json.get("title")),
            description: opt_str(json.get("description")),
            group_kind: opt_str(json.get("group_kind")),
            product: opt_str(json.get("product")),
            blocked_by: texts("blocked_by"),
            dependencies: texts("dependencies"),
            filed_by_todo: match json.get("filed_by") {
                Some(m @ Json::Object(_)) => match m.get("todo") {
                    None | Some(Json::Null) => None,
                    todo => Some(dart_text(todo)),
                },
                _ => None,
            },
        }
    }
}

/// A string member as written, or `None` (absent, null or no string).
fn opt_str(v: Option<&Json>) -> Option<String> {
    v.and_then(|x| x.as_str()).map(str::to_string)
}

/// `v` as Dart's string interpolation prints it.
fn dart_text(v: Option<&Json>) -> String {
    match v {
        None | Some(Json::Null) => "null".to_string(),
        Some(Json::Str(s)) => s.clone(),
        Some(Json::Bool(b)) => b.to_string(),
        Some(other) => crate::spec_json_encode(other),
    }
}

/// One finding of the double check.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecDepCheckFinding {
    /// Which check found it.
    pub code: SpecDepCheckCode,
    /// The dependency change (`DEP-<n>`) or interface it concerns.
    pub entry: Option<String>,
    /// The change item (`CHI-ITEM-<n>`) it concerns.
    pub item: Option<String>,
    /// The todo (`<quest>/<id>`) or file it concerns.
    pub todo: Option<String>,
    /// For [`SpecDepCheckCode::DepBodyDrift`]: `ours`, `theirs`, `both`, or
    /// `unknown` when the section at the extract's commit was not given.
    pub side: Option<String>,
    /// Prose for the reader.
    pub detail: String,
}

impl SpecDepCheckFinding {
    /// The canonical JSON form (absent parts left out).
    pub fn to_json(&self) -> Json {
        let mut out = vec![("code".to_string(), Json::Str(self.code.name().into()))];
        for (k, v) in [
            ("entry", &self.entry),
            ("item", &self.item),
            ("todo", &self.todo),
            ("side", &self.side),
        ] {
            if let Some(v) = v {
                out.push((k.to_string(), Json::Str(v.clone())));
            }
        }
        out.push(("detail".to_string(), Json::Str(self.detail.clone())));
        Json::Object(out)
    }
}

impl std::fmt::Display for SpecDepCheckFinding {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        let at = self
            .entry
            .as_deref()
            .or(self.item.as_deref())
            .or(self.todo.as_deref())
            .unwrap_or("");
        let side = match &self.side {
            Some(s) => format!(" ({})", s),
            None => String::new(),
        };
        write!(f, "[{}] {}{}: {}", self.code.name(), at, side, self.detail)
    }
}

/// The result: the findings in check order.
#[derive(Debug, Clone, PartialEq, Default)]
pub struct SpecDepCheckResult {
    /// The findings.
    pub findings: Vec<SpecDepCheckFinding>,
}

impl SpecDepCheckResult {
    /// `clean` or `findings`.
    pub fn outcome(&self) -> &'static str {
        if self.findings.is_empty() {
            "clean"
        } else {
            "findings"
        }
    }

    /// `{outcome, findings}`.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("outcome".into(), Json::Str(self.outcome().into())),
            (
                "findings".into(),
                Json::Array(self.findings.iter().map(|f| f.to_json()).collect()),
            ),
        ])
    }
}

/// The media type of an interface extract (SOM §12.9).
pub const SPEC_DEP_FRAGMENT_MEDIA_TYPE: &str = "application/vnd.tom.tomspecs.fragment+yaml";

/// The flow statuses of a filed todo at which the interface is agreed: the
/// negotiation's `agreed`, a candidate's or pull request's `accepted`.
pub const SPEC_DEP_AGREED_FLOW_STATUSES: [&str; 2] = ["agreed", "accepted"];

/// The todo statuses of an open todo.
pub const SPEC_OPEN_TODO_STATUSES: [&str; 7] = [
    "not-started",
    "in-progress",
    "blocked",
    "decision-needed",
    "failed",
    "waiting-for-repeat",
    "group",
];

/// The phase number a gate is followed by: `G<n>.1` stays in phase `n` (its
/// `.2` part follows), `G<n>` and `G<n>.2` lead to `n + 1`; the release gates
/// `GS`, `GE`, `GR` lead past every phase (9). `None` for anything else.
pub fn phase_after_gate(gate: &str) -> Option<u32> {
    let g = gate.trim().to_uppercase();
    if g == "GS" || g == "GE" || g == "GR" {
        return Some(9);
    }
    let b = g.as_bytes();
    if b.len() < 2 || b[0] != b'G' || !(b'0'..=b'8').contains(&b[1]) {
        return None;
    }
    let n = (b[1] - b'0') as u32;
    match &b[2..] {
        [] => Some(n + 1),
        [b'.', b'1'] => Some(n),
        [b'.', b'2'] => Some(n + 1),
        _ => None,
    }
}

/// The first phase digit (1 to 8) of `phase`, else `fallback`.
fn phase_number(phase: Option<&str>, fallback: u32) -> u32 {
    phase
        .and_then(|p| p.bytes().find(|c| (b'1'..=b'8').contains(c)))
        .map_or(fallback, |c| (c - b'0') as u32)
}

/// The options of [`check_dependencies`].
#[derive(Debug, Clone, Default)]
pub struct SpecDepCheckOptions<'a> {
    /// The todo files that did not parse
    /// ([`SpecDepCheckCode::TodoFileUnreadable`]).
    pub unreadable: Vec<String>,
    /// The product's other open `PRM`s (`--prm-set`): a generated todo whose
    /// `source` names one of their entries is accepted when that entry names
    /// the same interface and the body shows no drift.
    pub other_releases: Vec<&'a SpecRelease>,
    /// The entry ids absent at `--since`, never
    /// [`SpecDepCheckCode::DepNotFiled`].
    pub excused_entries: HashSet<String>,
    /// The gate the check runs before (`G3.2`, `GR`, …); decides
    /// [`SpecDepCheckCode::DepNotAvailable`] by phase ([`phase_after_gate`]).
    pub gate: Option<String>,
    /// The file name of the `PRM` (`<product>.prm.tomspecs.yaml`), which a
    /// generated todo's `source` ends with before `#DEP-<n>`.
    pub prm_file: Option<String>,
    /// The integration specification at a commit, by commit, for the side of
    /// a drift.
    pub integration_at: HashMap<String, SpecDocument>,
}

/// Runs the double check of `release` (read from `set`) against `todos`.
///
/// The integration specification (`IIS`) and the Blueprint are read from
/// `set` when it holds them; without the `IIS` the drift and the
/// missing-dependency checks do not run.
pub fn check_dependencies(
    release: &SpecRelease,
    set: &SpecDocumentSet<'_>,
    todos: &[SpecDepTodo],
    options: &SpecDepCheckOptions<'_>,
) -> SpecDepCheckResult {
    DepCheck::new(release, set, todos, options).run()
}

/// `v`, or `null` as Dart prints a missing value.
fn dn(v: &Option<String>) -> &str {
    v.as_deref().unwrap_or("null")
}

/// The part of `c` after its last `#`.
fn local(c: &str) -> &str {
    match c.rfind('#') {
        Some(i) => &c[i + 1..],
        None => c,
    }
}

fn in_list(list: &[&str], v: Option<&str>) -> bool {
    v.is_some_and(|v| list.contains(&v))
}

struct DepCheck<'x, 's, 'm> {
    r: &'x SpecRelease,
    set: &'s SpecDocumentSet<'m>,
    o: &'x SpecDepCheckOptions<'x>,
    /// The todos by ref, in first-seen order; a live record wins over an
    /// archived or deleted one of the same ref.
    todos: Vec<&'x SpecDepTodo>,
    index: HashMap<&'x str, usize>,
    iis: Option<&'s SpecDocument>,
    tree: Option<SomMetaTree>,
    out: Vec<SpecDepCheckFinding>,
}

impl<'x, 's, 'm> DepCheck<'x, 's, 'm> {
    fn new(
        r: &'x SpecRelease,
        set: &'s SpecDocumentSet<'m>,
        todos: &'x [SpecDepTodo],
        o: &'x SpecDepCheckOptions<'x>,
    ) -> Self {
        let mut list: Vec<&'x SpecDepTodo> = Vec::new();
        let mut index: HashMap<&'x str, usize> = HashMap::new();
        for t in todos {
            match index.get(t.ref_.as_str()) {
                None => {
                    index.insert(t.ref_.as_str(), list.len());
                    list.push(t);
                }
                Some(&i) => {
                    if list[i].deleted && !t.deleted {
                        list[i] = t;
                    }
                }
            }
        }
        let iis_name = set.name_of("IIS");
        let iis = iis_name.as_ref().and_then(|n| set.get(n));
        let tree = iis.and_then(|_| {
            set.roots()
                .into_iter()
                .find(|t| set.name_of(t) == iis_name)
                .and_then(|t| build_som_meta_tree(set.model, &t).ok())
        });
        DepCheck {
            r,
            set,
            o,
            todos: list,
            index,
            iis,
            tree,
            out: Vec::new(),
        }
    }

    fn model(&self) -> &'m SpecModel {
        self.set.model
    }

    fn by_ref(&self, r: Option<&str>) -> Option<&'x SpecDepTodo> {
        r.and_then(|r| self.index.get(r)).map(|&i| self.todos[i])
    }

    fn live(t: Option<&SpecDepTodo>) -> bool {
        t.is_some_and(|t| !t.deleted)
    }

    fn add(
        &mut self,
        code: SpecDepCheckCode,
        detail: String,
        entry: Option<&str>,
        item: Option<&str>,
        todo: Option<&str>,
        side: Option<&str>,
    ) {
        self.out.push(SpecDepCheckFinding {
            code,
            entry: entry.map(str::to_string),
            item: item.map(str::to_string),
            todo: todo.map(str::to_string),
            side: side.map(str::to_string),
            detail,
        });
    }

    fn run(mut self) -> SpecDepCheckResult {
        for f in &self.o.unreadable {
            self.add(
                SpecDepCheckCode::TodoFileUnreadable,
                format!(
                    "the todo file {} does not parse; its todos are not checked",
                    f
                ),
                None,
                None,
                Some(f),
                None,
            );
        }
        self.entries();
        self.orphans();
        self.added_members();
        self.missing();
        self.change_items();
        SpecDepCheckResult { findings: self.out }
    }

    // --- Dependency changes -------------------------------------------------

    /// The entry a `source` names when it names the `PRM` of `of` (this
    /// release when `None`): `DEP-<n>`, else `None` (another document, or no
    /// `tomspecs:` anchor).
    fn entry_of_source(&self, source: Option<&str>, of: Option<&SpecRelease>) -> Option<String> {
        let rel = of.unwrap_or(self.r);
        let source = source?;
        let rest = source.strip_prefix("tomspecs:")?;
        let hash = source.rfind('#')?;
        if hash < "tomspecs:".len() {
            return None;
        }
        let file = &rest[..hash - "tomspecs:".len()];
        let version = rel.release.version.as_deref().unwrap_or("");
        let name = if of.is_none() {
            self.o.prm_file.as_deref()
        } else {
            None
        };
        let in_release = file.contains(&format!("/releases/{}/", version))
            || file.starts_with(&format!("releases/{}/", version));
        let last = file.rsplit('/').next().unwrap_or(file);
        let named = match name {
            None => file.ends_with(".prm.tomspecs.yaml"),
            Some(n) => last == n,
        };
        (in_release && named).then(|| source[hash + 1..].to_string())
    }

    fn entries(&mut self) {
        let r = self.r;
        for d in &r.dependency_changes {
            if d.status.as_deref() == Some("cancelled") {
                continue;
            }
            let resolving: Vec<&SpecGeneratedTodo> = d
                .generated
                .iter()
                .filter(|g| Self::live(self.by_ref(g.todo.as_deref())))
                .collect();
            for g in &d.generated {
                if let Some(t) = self.by_ref(g.todo.as_deref()) {
                    if t.deleted {
                        self.add(
                            SpecDepCheckCode::DepRefDeleted,
                            format!(
                                "the generated todo {} resolves to a deleted record",
                                dn(&g.todo)
                            ),
                            Some(&d.id),
                            None,
                            g.todo.as_deref(),
                            None,
                        );
                    }
                }
            }
            if resolving.is_empty() && !self.o.excused_entries.contains(&d.id) {
                let detail = if d.generated.is_empty() {
                    "no todo was filed for the dependency change".to_string()
                } else {
                    format!(
                        "none of its generated todos ({}) resolves to a live record",
                        d.generated
                            .iter()
                            .map(|g| dn(&g.todo))
                            .collect::<Vec<_>>()
                            .join(", ")
                    )
                };
                self.add(
                    SpecDepCheckCode::DepNotFiled,
                    detail,
                    Some(&d.id),
                    None,
                    None,
                    None,
                );
            }
            for g in resolving {
                let t = self.by_ref(g.todo.as_deref()).expect("a live todo");
                self.state(d, g, t);
                self.drift(d, t);
            }
            // An entry a later release needs is filed now and checked like
            // the others, but neither needed by nor counted for this
            // release's gate.
            if d.needed_by_other_release(r.release.version.as_deref()) {
                continue;
            }
            self.needed(d);
            self.available(d);
        }
    }

    fn state(&mut self, d: &SpecDependencyChange, g: &SpecGeneratedTodo, t: &SpecDepTodo) {
        let own = self.entry_of_source(t.source.as_deref(), None);
        if own.as_deref() != Some(d.id.as_str()) && !self.shared_accepted(d, t) {
            let detail = match &t.source {
                None => "the todo carries no source back to the entry".to_string(),
                Some(s) => format!(
                    "the todo's source {} names another entry, and no release of the product \
                     has that entry for the same interface",
                    s
                ),
            };
            self.add(
                SpecDepCheckCode::DepStateMismatch,
                detail,
                Some(&d.id),
                None,
                Some(&t.ref_),
                None,
            );
        }
        if g.status.is_some() && g.status != t.status {
            self.add(
                SpecDepCheckCode::DepStateMismatch,
                format!(
                    "the entry records the status {}, the todo is {}",
                    dn(&g.status),
                    t.status.as_deref().unwrap_or("(none)")
                ),
                Some(&d.id),
                None,
                Some(&t.ref_),
                None,
            );
        }
        if let Some(flow) = &g.flow {
            let (process, owner) = match flow.find('@') {
                None => (flow.as_str(), None),
                Some(at) => (&flow[..at], Some(&flow[at + 1..])),
            };
            let mut entry: Option<&SpecDepTodoProcess> = None;
            for p in &t.processes {
                let p_owner = p.owner.as_deref().unwrap_or(t.quest());
                if p.process == process && owner.is_none_or(|o| p_owner == o) {
                    entry = Some(p);
                }
            }
            match entry {
                None => self.add(
                    SpecDepCheckCode::DepStateMismatch,
                    format!(
                        "the entry records the flow {}, the todo does not run it",
                        flow
                    ),
                    Some(&d.id),
                    None,
                    Some(&t.ref_),
                    None,
                ),
                Some(e) if g.flow_status.is_some() && g.flow_status != e.status => self.add(
                    SpecDepCheckCode::DepStateMismatch,
                    format!(
                        "the entry records the flow status {}, the todo's {} is {}",
                        dn(&g.flow_status),
                        flow,
                        e.status.as_deref().unwrap_or("(none)")
                    ),
                    Some(&d.id),
                    None,
                    Some(&t.ref_),
                    None,
                ),
                Some(_) => {}
            }
        }
    }

    fn shared_accepted(&self, d: &SpecDependencyChange, t: &SpecDepTodo) -> bool {
        for o in &self.o.other_releases {
            let Some(id) = self.entry_of_source(t.source.as_deref(), Some(o)) else {
                continue;
            };
            for od in &o.dependency_changes {
                if od.id == id && od.interface_path == d.interface_path {
                    return self.drift_of(d, t).is_none();
                }
            }
        }
        false
    }

    /// Whether the section at `path` differs between `a` and `b`: the
    /// semantic diff ([`spec_diff`], inline marks read accepted) restricted to
    /// `path`. Two documents that do not form a set differ.
    fn differs(&self, a: &SpecDocument, b: &SpecDocument, path: &str) -> bool {
        let options = SpecDiffOptions {
            path: Some(path),
            ..SpecDiffOptions::default()
        };
        match spec_diff(
            self.model(),
            vec![("integration".to_string(), a.clone())],
            vec![("integration".to_string(), b.clone())],
            &options,
        ) {
            Ok(diff) => !diff.is_empty(),
            Err(_) => true,
        }
    }

    /// `None` when the body agrees with the section, else `(side, detail)`;
    /// also `None` when there is nothing to compare.
    fn drift_of(&self, d: &SpecDependencyChange, t: &SpecDepTodo) -> Option<(String, String)> {
        let iis = self.iis?;
        let tree = self.tree.as_ref()?;
        let text = t.body.as_deref()?;
        if t.body_type.as_deref() != Some(SPEC_DEP_FRAGMENT_MEDIA_TYPE) {
            return None;
        }
        // The interface's own fragment: the first document of the body; the
        // fragments of other documents after it hold referenced entries only.
        let own = extract_body_documents(text).swap_remove(0);
        let text = own.as_str();
        let mut body = match SpecDocument::from_yaml(text, tree) {
            Ok(b) => b,
            Err(e) => {
                return Some((
                    "unknown".into(),
                    format!("the body is no interface extract that reads: {}", e),
                ))
            }
        };
        let header = fragment_header(text);
        let path = header
            .iter()
            .find(|(k, _)| k == "path")
            .map(|(_, v)| v.clone())
            .unwrap_or_else(|| dn(&d.interface_path).to_string());
        // A body taken before extracts kept the items ahead of a kept one
        // holds the interface's item at an earlier position: placed back by
        // its id.
        align_extract(self.model(), &mut body, iis, &path);
        if !self.differs(&body, iis, &path) {
            return None;
        }
        let commit = header
            .iter()
            .find(|(k, _)| k == "commit")
            .map(|(_, v)| v.clone());
        let at = commit.as_ref().and_then(|c| self.o.integration_at.get(c));
        let Some(at) = at else {
            return Some((
                "unknown".into(),
                format!(
                    "the body differs from {}; the section at the extract's commit {} was not \
                     given, so the side is unknown",
                    dn(&d.interface_path),
                    commit.as_deref().unwrap_or("(none)")
                ),
            ));
        };
        let ours = self.differs(at, iis, &path);
        let theirs = self.differs(at, &body, &path);
        let side = if ours && theirs {
            "both"
        } else if ours {
            "ours"
        } else {
            "theirs"
        };
        let detail = match side {
            "ours" => format!(
                "{} changed since the extract was taken; the body is to be refreshed (sent to \
                 the provider as a proposal)",
                dn(&d.interface_path)
            ),
            "theirs" => "the provider edited the body: a proposal for our interface".to_string(),
            _ => format!(
                "both {} and the body changed since the extract was taken",
                dn(&d.interface_path)
            ),
        };
        Some((side.to_string(), detail))
    }

    fn drift(&mut self, d: &SpecDependencyChange, t: &SpecDepTodo) {
        if let Some((side, detail)) = self.drift_of(d, t) {
            self.add(
                SpecDepCheckCode::DepBodyDrift,
                detail,
                Some(&d.id),
                None,
                Some(&t.ref_),
                Some(&side),
            );
        }
    }

    fn needed(&mut self, d: &SpecDependencyChange) {
        let r = self.r;
        let item_needs = |c: &String| {
            r.item(local(c))
                .is_some_and(|i| !in_list(&SPEC_LEFT_ITEM_STATUSES, i.status.as_deref()))
        };
        let mut features: HashSet<&str> = HashSet::new();
        for i in &r.change_items {
            if !in_list(&SPEC_LEFT_ITEM_STATUSES, i.status.as_deref()) {
                features.extend(i.features.iter().map(String::as_str));
            }
        }
        let bp_ids = r
            .blueprint(self.set)
            .map(|bp| release_registry_ids(self.model(), &[bp]));
        let has = |key: &str, v: &String| {
            bp_ids
                .as_ref()
                .and_then(|ids| ids.get(key))
                .is_some_and(|l| l.contains(v))
        };
        let feature_needs = |f: &String| features.contains(f.as_str()) || has("FPE", f);
        let stage_needs = |s: &String| bp_ids.is_none() || has("STAGE", s);
        let deferred_needs = |x: &String| bp_ids.is_none() || has("DFSCP", x);
        let needed = d.needed_by_change_items.iter().any(item_needs)
            || d.needed_by_features.iter().any(feature_needs)
            || d.needed_by_stages.iter().any(stage_needs)
            || d.needed_by_deferred.iter().any(deferred_needs);
        if !needed {
            self.add(
                SpecDepCheckCode::DepUnneeded,
                "no change item, feature, stage or deferred item needs the dependency change any more"
                    .into(),
                Some(&d.id),
                None,
                None,
                None,
            );
        }
    }

    /// Whether `d` is available: every todo it filed is completed
    /// ([`dependency_change_available`] without a date).
    fn is_available(d: &SpecDependencyChange) -> bool {
        dependency_change_available(d, None)
    }

    /// Whether the interface of `d` is agreed: available, or a filed todo's
    /// flow (as the todo holds it) at `agreed` or `accepted`.
    fn is_agreed(&self, d: &SpecDependencyChange) -> bool {
        if Self::is_available(d) {
            return true;
        }
        d.generated.iter().any(|g| {
            self.by_ref(g.todo.as_deref())
                .filter(|t| !t.deleted)
                .is_some_and(|t| {
                    t.processes
                        .iter()
                        .any(|p| in_list(&SPEC_DEP_AGREED_FLOW_STATUSES, p.status.as_deref()))
                })
        })
    }

    fn needs(takers: &[String]) -> String {
        format!(
            "{} {}",
            takers.join(", "),
            if takers.len() == 1 { "needs" } else { "need" }
        )
    }

    fn available(&mut self, d: &SpecDependencyChange) {
        let takers: Vec<String> = self
            .r
            .change_items
            .iter()
            .filter(|i| {
                in_list(&SPEC_TAKEN_ITEM_STATUSES, i.status.as_deref())
                    && (d.needed_by_change_items.iter().any(|c| local(c) == i.id)
                        || i.features.iter().any(|f| d.needed_by_features.contains(f)))
            })
            .map(|i| i.id.clone())
            .collect();
        if takers.is_empty() {
            return;
        }
        let Some(g) = self.o.gate.clone() else {
            let planned = self.r.release.planned_release.as_deref();
            if dependency_change_available(d, planned) {
                return;
            }
            self.add(
                SpecDepCheckCode::DepNotAvailable,
                format!(
                    "{} it; it is neither available nor planned available by the release ({})",
                    Self::needs(&takers),
                    planned.unwrap_or("no planned release date")
                ),
                Some(&d.id),
                None,
                None,
                None,
            );
            return;
        };
        let Some(next) = phase_after_gate(&g) else {
            return;
        };
        let by_contract = phase_number(d.by_contract.as_deref(), 4);
        let by_implementation = phase_number(d.by_implementation.as_deref(), 7);
        if by_implementation <= next && !Self::is_available(d) {
            self.add(
                SpecDepCheckCode::DepNotAvailable,
                format!(
                    "{} it available before phase {}; at {} not every todo it filed is completed",
                    Self::needs(&takers),
                    by_implementation,
                    g
                ),
                Some(&d.id),
                None,
                None,
                None,
            );
        } else if by_contract <= next && !self.is_agreed(d) {
            self.add(
                SpecDepCheckCode::DepNotAvailable,
                format!(
                    "{} it agreed before phase {}; at {} no todo it filed is agreed or accepted",
                    Self::needs(&takers),
                    by_contract,
                    g
                ),
                Some(&d.id),
                None,
                None,
                None,
            );
        }
    }

    fn orphans(&mut self) {
        let ids: HashSet<&str> = self
            .r
            .dependency_changes
            .iter()
            .map(|d| d.id.as_str())
            .collect();
        let todos = self.todos.clone();
        for t in todos {
            if t.deleted {
                continue;
            }
            if let Some(id) = self.entry_of_source(t.source.as_deref(), None) {
                if !ids.contains(id.as_str()) {
                    self.add(
                        SpecDepCheckCode::DepOrphanTodo,
                        format!(
                            "its source {} names {}, which the PRM does not have",
                            dn(&t.source),
                            id
                        ),
                        Some(&id),
                        None,
                        Some(&t.ref_),
                        None,
                    );
                }
            }
        }
    }

    fn added_members(&mut self) {
        let r = self.r;
        let listed: HashSet<&str> = r
            .dependency_changes
            .iter()
            .flat_map(|d| d.generated.iter().filter_map(|g| g.todo.as_deref()))
            .collect();
        for d in &r.dependency_changes {
            for g in &d.generated {
                let Some(group) = self.by_ref(g.todo.as_deref()).filter(|t| !t.deleted) else {
                    continue;
                };
                for m in &group.members {
                    let member = if m.contains('/') {
                        m.clone()
                    } else {
                        format!("{}/{}", group.quest(), m)
                    };
                    if listed.contains(member.as_str()) {
                        continue;
                    }
                    self.add(
                        SpecDepCheckCode::DepAddedTodo,
                        format!(
                            "a member of the generated group {} that no entry lists",
                            group.ref_
                        ),
                        Some(&d.id),
                        None,
                        Some(&member),
                        None,
                    );
                }
            }
        }
    }

    fn missing(&mut self) {
        let Some(doc) = self.iis else {
            return;
        };
        let providers: HashSet<&str> = self.r.providers.iter().map(|p| p.id.as_str()).collect();
        let list = "IIS/externalInterfaces/EIE-INTE-LST";
        for item in doc.list_items(list) {
            let form = format!("{}/EIE-IDEN", item);
            let provider = doc
                .form_field(&form, "provider")
                .map(|s| s.trim())
                .unwrap_or("")
                .to_string();
            if provider.is_empty() {
                continue;
            }
            if doc
                .form_field(&form, "providerOffersAsIs")
                .is_some_and(|v| v == "true")
            {
                continue;
            }
            let covered = self.r.dependency_changes.iter().any(|d| {
                d.status.as_deref() != Some("cancelled")
                    && d.interface_path
                        .as_deref()
                        .is_some_and(|i| i == item || i.starts_with(&format!("{}/", item)))
            });
            if covered {
                continue;
            }
            let detail = if providers.contains(provider.as_str()) {
                format!(
                    "the interface uses {} and has no dependency change; file one, or record \
                     that the provider offers it as is",
                    provider
                )
            } else {
                format!(
                    "the interface names the provider {}, which the PRM's providers do not have",
                    provider
                )
            };
            self.add(
                SpecDepCheckCode::DepMissing,
                detail,
                Some(&item),
                None,
                None,
                None,
            );
        }
    }

    // --- Change items -------------------------------------------------------

    fn change_items(&mut self) {
        let r = self.r;
        let label = r.label();
        let mut naming: Vec<(String, Vec<&SpecDepTodo>)> = Vec::new();
        let todos = self.todos.clone();
        for t in todos {
            if t.deleted {
                continue;
            }
            let Some(ci) = t.change_item.as_deref() else {
                continue;
            };
            let Some(hash) = ci.find('#') else {
                continue;
            };
            if ci[..hash] != label {
                continue;
            }
            let id = &ci[hash + 1..];
            match r.item(id) {
                Some(i) if !in_list(&SPEC_LEFT_ITEM_STATUSES, i.status.as_deref()) => {
                    match naming.iter_mut().find(|(k, _)| k == id) {
                        Some((_, v)) => v.push(t),
                        None => naming.push((id.to_string(), vec![t])),
                    }
                }
                found => {
                    let detail = match found {
                        None => format!(
                            "its change_item names {}, which the change set does not have",
                            id
                        ),
                        Some(i) => {
                            format!("its change_item names {}, which is {}", id, dn(&i.status))
                        }
                    };
                    self.add(
                        SpecDepCheckCode::CiTodoNotInSet,
                        detail,
                        None,
                        Some(id),
                        Some(&t.ref_),
                        None,
                    );
                }
            }
        }
        for (id, todos) in &naming {
            if todos.len() < 2 {
                continue;
            }
            let refs: Vec<&str> = todos.iter().map(|t| t.ref_.as_str()).collect();
            self.add(
                SpecDepCheckCode::CiTwoTodos,
                format!("named by {}", refs.join(", ")),
                None,
                Some(id),
                None,
                None,
            );
        }
        for i in &r.change_items {
            if in_list(&SPEC_LEFT_ITEM_STATUSES, i.status.as_deref()) {
                continue;
            }
            let todo_ref = i.todo.as_deref().map(str::trim).unwrap_or("");
            let t = self.by_ref(Some(todo_ref)).filter(|t| !t.deleted);
            let Some(t) = t.filter(|_| !todo_ref.is_empty()) else {
                let detail = if todo_ref.is_empty() {
                    "the item names no todo".to_string()
                } else {
                    format!("its todo {} does not resolve to a live record", todo_ref)
                };
                self.add(
                    SpecDepCheckCode::CiNoTodo,
                    detail,
                    None,
                    Some(&i.id),
                    (!todo_ref.is_empty()).then_some(todo_ref),
                    None,
                );
                continue;
            };
            if in_list(&SPEC_TAKEN_ITEM_STATUSES, i.status.as_deref())
                && t.status.as_deref() == Some("cancelled")
            {
                self.add(
                    SpecDepCheckCode::CiStateMismatch,
                    format!("the item is {}, its todo is cancelled", dn(&i.status)),
                    None,
                    Some(&i.id),
                    Some(todo_ref),
                    None,
                );
            } else if i.status.as_deref() == Some("delivered")
                && in_list(&SPEC_OPEN_TODO_STATUSES, t.status.as_deref())
            {
                self.add(
                    SpecDepCheckCode::CiStateMismatch,
                    format!("the item is delivered, its todo is {}", dn(&t.status)),
                    None,
                    Some(&i.id),
                    Some(todo_ref),
                    None,
                );
            }
        }
    }
}

/// The `fragment:` header of an extract text, its scalar keys in order.
fn fragment_header(text: &str) -> Vec<(String, String)> {
    let start = if text.starts_with("fragment:") {
        0
    } else {
        text.find("\nfragment:").map_or(0, |at| at + 1)
    };
    let mut out: Vec<(String, String)> = Vec::new();
    for line in text[start..].split('\n').skip(1) {
        if !line.starts_with("  ") {
            break;
        }
        let l = line.trim();
        let Some(c) = l.find(':') else {
            continue;
        };
        let mut v = l[c + 1..].trim();
        if v == "null" {
            continue;
        }
        if v.len() >= 2 && v.starts_with('"') && v.ends_with('"') {
            v = &v[1..v.len() - 1];
        }
        let key = l[..c].to_string();
        match out.iter_mut().find(|(k, _)| *k == key) {
            Some(slot) => slot.1 = v.to_string(),
            None => out.push((key, v.to_string())),
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn gates_lead_to_phases() {
        assert_eq!(phase_after_gate("G3.2"), Some(4));
        assert_eq!(phase_after_gate("g3.1"), Some(3));
        assert_eq!(phase_after_gate("G6"), Some(7));
        assert_eq!(phase_after_gate(" GR "), Some(9));
        assert_eq!(phase_after_gate("G9"), None);
        assert_eq!(phase_after_gate("G3.3"), None);
        assert_eq!(phase_number(Some("phase4"), 7), 4);
        assert_eq!(phase_number(None, 7), 7);
    }

    #[test]
    fn header_reads_scalar_keys() {
        let h = fragment_header("x: 1\nfragment:\n  path: \"IIS/a\"\n  commit: null\nb: 2\n");
        assert_eq!(h, vec![("path".to_string(), "IIS/a".to_string())]);
    }
}
