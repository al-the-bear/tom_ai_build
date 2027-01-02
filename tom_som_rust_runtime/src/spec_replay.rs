//! A replay: another line's released release run again as a new patch
//! release, once the release that receives it is past Phase 3
//! (`tom_specs_release_cycles.md` §RCY-PAR-REP) — the port of the Dart
//! reference's `spec_replay.dart`: [`replay`], and the debt recorded before
//! it ([`owe_replay`], [`owed_replay_states`]). It writes the release part's
//! lists through the take-in's helpers.

use crate::json::Json;
use crate::spec_change_marks::spec_release_of_prm;
use crate::spec_document::SpecDocument;
use crate::spec_json_schema::SpecSchemaResolver;
use crate::spec_model::SpecModel;
use crate::spec_release::{SpecChangeItem, SpecOwedReplay, SpecRelease};
use crate::spec_release_checks::release_category_condition;
use crate::spec_release_folder::{
    create_release_folder, SpecReleaseFolder, SpecReleaseFolderBase, SpecReleaseFolderRefusal,
    SpecReleaseFolderRequest,
};
use crate::spec_take_in::{add_release_entry, take_in_flows_forward};

/// The change item statuses of items a release left (not delivered).
const LEFT_ITEM_STATUSES: [&str; 2] = ["dropped", "moved"];

/// Why [`replay`] or [`owe_replay`] refuses.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SpecReplayRefusalCode {
    /// A release document holds no release (`PRM`).
    PrmInvalid,
    /// The release replayed, or the release the replay is set up on, is not
    /// released.
    NotReleased,
    /// The releases are releases of different products.
    ProductMismatch,
    /// The release that receives the replay took the version in already.
    AlreadyTakenIn,
    /// Results flow forward only ([`take_in_flows_forward`]).
    WrongDirection,
    /// A selected item is no item of the replayed release, or one it dropped
    /// or moved.
    UnknownItem,
    /// The replayed release has no item left to replay.
    NothingToReplay,
    /// A patch release takes no item of the category: the item is planned by
    /// hand.
    KindRefusesCategory,
    /// The release that owes the replay is no longer in work.
    NotInWork,
}

impl SpecReplayRefusalCode {
    /// The code's name.
    pub fn name(self) -> &'static str {
        match self {
            SpecReplayRefusalCode::PrmInvalid => "prmInvalid",
            SpecReplayRefusalCode::NotReleased => "notReleased",
            SpecReplayRefusalCode::ProductMismatch => "productMismatch",
            SpecReplayRefusalCode::AlreadyTakenIn => "alreadyTakenIn",
            SpecReplayRefusalCode::WrongDirection => "wrongDirection",
            SpecReplayRefusalCode::UnknownItem => "unknownItem",
            SpecReplayRefusalCode::NothingToReplay => "nothingToReplay",
            SpecReplayRefusalCode::KindRefusesCategory => "kindRefusesCategory",
            SpecReplayRefusalCode::NotInWork => "notInWork",
        }
    }
}

/// A refused replay: nothing is written.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecReplayRefusal {
    /// Why.
    pub code: SpecReplayRefusalCode,
    /// What it concerns, when one thing: a version, a change item.
    pub concerns: Option<String>,
    /// In words.
    pub message: String,
}

impl SpecReplayRefusal {
    fn new(code: SpecReplayRefusalCode, message: String, concerns: Option<&str>) -> Self {
        SpecReplayRefusal {
            code,
            concerns: concerns.map(str::to_string),
            message,
        }
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("code".into(), Json::Str(self.code.name().into())),
            ("concerns".into(), opt(self.concerns.as_deref())),
            ("message".into(), Json::Str(self.message.clone())),
        ])
    }
}

impl std::fmt::Display for SpecReplayRefusal {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}: {}", self.code.name(), self.message)
    }
}

impl std::error::Error for SpecReplayRefusal {}

/// Why [`replay`] sets nothing up: its own refusal, or the release folder's.
#[derive(Debug, Clone, PartialEq)]
pub enum SpecReplayError {
    /// The replay's refusal.
    Replay(SpecReplayRefusal),
    /// The release folder's refusal.
    Folder(SpecReleaseFolderRefusal),
}

impl std::fmt::Display for SpecReplayError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            SpecReplayError::Replay(r) => r.fmt(f),
            SpecReplayError::Folder(r) => r.fmt(f),
        }
    }
}

impl std::error::Error for SpecReplayError {}

impl From<SpecReplayRefusal> for SpecReplayError {
    fn from(r: SpecReplayRefusal) -> Self {
        SpecReplayError::Replay(r)
    }
}

impl From<SpecReleaseFolderRefusal> for SpecReplayError {
    fn from(r: SpecReleaseFolderRefusal) -> Self {
        SpecReplayError::Folder(r)
    }
}

fn opt(v: Option<&str>) -> Json {
    v.map(|s| Json::Str(s.to_string())).unwrap_or(Json::Null)
}

/// One item set up by a replay.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecReplayedItem {
    /// The new item's id in the replay's change set.
    pub item: String,
    /// The item it replays, `<version>:CHI-ITEM-<n>`.
    pub replaces: String,
    /// Its title, copied.
    pub title: Option<String>,
    /// Its category, copied.
    pub category: Option<String>,
}

impl SpecReplayedItem {
    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("item".into(), Json::Str(self.item.clone())),
            ("replaces".into(), Json::Str(self.replaces.clone())),
            ("title".into(), opt(self.title.as_deref())),
            ("category".into(), opt(self.category.as_deref())),
        ])
    }
}

/// What [`replay`] sets up: the new patch release folder, its `PRM` holding
/// the replayed items and the version in its `replays`.
#[derive(Debug, Clone)]
pub struct SpecReplayResult {
    /// The new release folder; its `prm` holds the change set and the
    /// `replays` entry.
    pub folder: SpecReleaseFolder,
    /// The version replayed.
    pub replayed: String,
    /// The items set up, in the replayed release's order.
    pub items: Vec<SpecReplayedItem>,
}

impl SpecReplayResult {
    /// The canonical JSON form (without the documents).
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("folder".into(), self.folder.to_json()),
            ("replayed".into(), Json::Str(self.replayed.clone())),
            (
                "items".into(),
                Json::Array(self.items.iter().map(|i| i.to_json()).collect()),
            ),
        ])
    }
}

/// What [`owe_replay`] records.
#[derive(Debug, Clone)]
pub struct SpecOweReplayResult {
    /// The release document with the owed replay recorded; unchanged when it
    /// was owed already.
    pub prm: SpecDocument,
    /// The version owed a replay.
    pub version: String,
    /// The entry's id (`OWEREP-OWED-<n>`).
    pub entry: String,
    /// Whether the debt was recorded already: nothing new written.
    pub already_owed: bool,
}

impl SpecOweReplayResult {
    /// The canonical JSON form (without the document).
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            ("version".into(), Json::Str(self.version.clone())),
            ("entry".into(), Json::Str(self.entry.clone())),
            ("alreadyOwed".into(), Json::Bool(self.already_owed)),
        ])
    }
}

/// An owed replay and whether it is settled.
#[derive(Debug, Clone, PartialEq)]
pub struct SpecOwedReplayState {
    /// The entry recording the debt.
    pub owed: SpecOwedReplay,
    /// The release documents of the product whose `replays` name the version
    /// (by their names), in the order given; empty while it is open.
    pub settled_by: Vec<String>,
}

impl SpecOwedReplayState {
    /// Whether some release document of the product replays the version.
    pub fn settled(&self) -> bool {
        !self.settled_by.is_empty()
    }

    /// The canonical JSON form.
    pub fn to_json(&self) -> Json {
        Json::Object(vec![
            (
                "owed".into(),
                Json::parse(&self.owed.to_json()).unwrap_or(Json::Null),
            ),
            ("settled".into(), Json::Bool(self.settled())),
            (
                "settledBy".into(),
                Json::Array(
                    self.settled_by
                        .iter()
                        .map(|s| Json::Str(s.clone()))
                        .collect(),
                ),
            ),
        ])
    }
}

/// The request of [`replay`] beside the two releases.
#[derive(Debug, Clone, Copy, Default)]
pub struct SpecReplayRequest<'a> {
    /// The new patch release's version.
    pub version: &'a str,
    /// Its line; default that of the release replayed onto.
    pub line: Option<&'a str>,
    /// The items to replay; default every item the replayed release did not
    /// drop or move.
    pub select: Option<&'a [String]>,
    /// The name of the new `PRM` document.
    pub prm_name: Option<&'a str>,
    /// The date of the new release's first revision entry.
    pub date: Option<&'a str>,
    /// The author of that entry.
    pub author: Option<&'a str>,
}

/// Sets up a replay of the released release `items` as a new patch release
/// on the released release `onto` (§RCY-PAR-REP): the release folder
/// [`create_release_folder`] creates from `onto` (kind `patch`), whose change
/// set gets one item per replayed item — title, category and links copied,
/// `replaces: <items version>:<item>`, status `proposed` — and whose `PRM`
/// gets the version of `items` in its `replays`. `releases` are the
/// product's other releases, as the release folder takes them. Refused
/// ([`SpecReplayError`], nothing set up): `prmInvalid`, `notReleased`,
/// `productMismatch`, `alreadyTakenIn`, `wrongDirection`, `unknownItem`,
/// `nothingToReplay`, `kindRefusesCategory`, and the release folder's
/// refusals.
pub fn replay(
    model: &SpecModel,
    items: &SpecDocument,
    onto: &SpecReleaseFolderBase,
    request: &SpecReplayRequest<'_>,
    releases: &[SpecRelease],
    schemas: Option<&SpecSchemaResolver>,
) -> Result<SpecReplayResult, SpecReplayError> {
    use SpecReplayRefusalCode as C;
    let from = release_of(model, items, "the replayed release")?;
    let into = release_of(model, &onto.prm, "the release replayed onto")?;
    check_receives(&from, &into, "replayed onto")?;
    if into.release.status.as_deref() != Some("released") {
        return Err(SpecReplayRefusal::new(
            C::NotReleased,
            format!(
                "the release replayed onto {} is {}, not released; a replay is set up on a \
                 released release",
                into.label(),
                into.release.status.as_deref().unwrap_or("without a status")
            ),
            into.release.version.as_deref(),
        )
        .into());
    }

    let from_version = from.release.version.clone().unwrap_or_default();
    let replayable: Vec<&SpecChangeItem> = from
        .change_items
        .iter()
        .filter(|i| !LEFT_ITEM_STATUSES.contains(&i.status.as_deref().unwrap_or("")))
        .collect();
    let chosen: Vec<&SpecChangeItem> = match request.select {
        None => replayable.clone(),
        Some(select) => {
            let mut chosen: Vec<&SpecChangeItem> = Vec::new();
            for id in select {
                let Some(item) = replayable.iter().find(|i| i.id == *id).copied() else {
                    let dropped = if from.change_items.iter().any(|i| i.id == *id) {
                        " (dropped or moved)"
                    } else {
                        ""
                    };
                    return Err(SpecReplayRefusal::new(
                        C::UnknownItem,
                        format!("{} is no item {} delivered{}", id, from.label(), dropped),
                        Some(id),
                    )
                    .into());
                };
                if !chosen.iter().any(|c| std::ptr::eq(*c, item)) {
                    chosen.push(item);
                }
            }
            chosen
        }
    };
    if chosen.is_empty() {
        return Err(SpecReplayRefusal::new(
            C::NothingToReplay,
            format!("{} has no item to replay", from.label()),
            Some(&from_version),
        )
        .into());
    }
    for i in &chosen {
        if release_category_condition("patch", i.category.as_deref().unwrap_or("")).is_none() {
            let concerns = format!("{}:{}", from_version, i.id);
            return Err(SpecReplayRefusal::new(
                C::KindRefusesCategory,
                format!(
                    "a patch release takes no {} item: {} is planned by hand",
                    i.category.as_deref().unwrap_or("uncategorised"),
                    concerns
                ),
                Some(&concerns),
            )
            .into());
        }
    }

    let product = into.release.product.clone().unwrap_or_default();
    let line = request
        .line
        .map(str::to_string)
        .or(into.release.line.clone());
    let mut folder = create_release_folder(
        model,
        &SpecReleaseFolderRequest {
            product: &product,
            version: request.version,
            kind: "patch",
            line: line.as_deref(),
            prm_name: request.prm_name,
            date: request.date,
            author: request.author,
        },
        Some(onto),
        releases,
        schemas,
    )?;

    let fresh = release_of(model, &folder.prm, "the new release")?;
    let mut set_up: Vec<SpecReplayedItem> = Vec::new();
    let mut n: u64 = 0;
    for i in &fresh.change_items {
        if let Some(k) =
            i.id.strip_prefix("CHI-ITEM-")
                .filter(|k| !k.is_empty() && !k.starts_with('0'))
                .filter(|k| k.bytes().all(|b| b.is_ascii_digit()))
                .and_then(|k| k.parse::<u64>().ok())
        {
            if k > n {
                n = k;
            }
        }
    }
    let prm = &mut folder.prm;
    for i in &chosen {
        n += 1;
        let id = format!("CHI-ITEM-{}", n);
        let path = prm
            .add_list_item_with_section_id(&fresh.change_set_path, &id)
            .unwrap_or_else(|e| panic!("{}", e));
        let form = format!("{}/content", path);
        if let Some(title) = &i.title {
            prm.set_headline(&path, title);
        }
        for field in ["category", "features", "requirements", "stages"] {
            if let Some(value) = items.form_field(&i.form_path(), field) {
                if !value.is_empty() {
                    prm.set_form_field(&form, field, value);
                }
            }
        }
        let replaces = format!("{}:{}", from_version, i.id);
        prm.set_form_field(&form, "status", "proposed");
        prm.set_form_field(&form, "replaces", &replaces);
        set_up.push(SpecReplayedItem {
            item: id,
            replaces,
            title: i.title.clone(),
            category: i.category.clone(),
        });
    }
    add_release_entry(
        model,
        prm,
        "replays",
        &format!(
            "{} {} replayed",
            capitalised(from.release.kind.as_deref()),
            from_version
        ),
        &[("version", Some(from_version.clone()))],
    );
    Ok(SpecReplayResult {
        folder,
        replayed: from_version,
        items: set_up,
    })
}

/// Records in the release document `release` of a release in work that it
/// owes a replay of the released release `items`: an entry `{version,
/// date}` in its `owedReplays`. A version owed already answers
/// `already_owed` and changes nothing. Refused ([`SpecReplayRefusal`],
/// nothing written): `prmInvalid`, `notReleased`, `notInWork`,
/// `productMismatch`, `alreadyTakenIn`, `wrongDirection`.
pub fn owe_replay(
    model: &SpecModel,
    release: &SpecDocument,
    items: &SpecDocument,
    date: Option<&str>,
) -> Result<SpecOweReplayResult, SpecReplayRefusal> {
    let from = release_of(model, items, "the replayed release")?;
    let into = release_of(model, release, "the release in work")?;
    let status = into.release.status.as_deref();
    if let Some(s @ ("released" | "withdrawn")) = status {
        return Err(SpecReplayRefusal::new(
            SpecReplayRefusalCode::NotInWork,
            format!(
                "{} is {}; nothing is written into a released folder",
                into.label(),
                s
            ),
            into.release.version.as_deref(),
        ));
    }
    check_receives(&from, &into, "owing the replay")?;
    let version = from.release.version.clone().unwrap_or_default();
    for o in &into.release.owed_replays {
        if o.version.as_deref() == Some(version.as_str()) {
            return Ok(SpecOweReplayResult {
                prm: release.clone(),
                version,
                entry: o.id.clone(),
                already_owed: true,
            });
        }
    }
    let mut prm = release.clone();
    let path = add_release_entry(
        model,
        &mut prm,
        "owedReplays",
        &format!(
            "Replay of {} {} owed",
            capitalised(from.release.kind.as_deref()).to_lowercase(),
            version
        ),
        &[
            ("version", Some(version.clone())),
            ("date", date.map(str::to_string)),
        ],
    );
    let entry = prm
        .item_section_id(&path)
        .cloned()
        .unwrap_or_else(|| path.rsplit('/').next().unwrap_or("").to_string());
    Ok(SpecOweReplayResult {
        prm,
        version,
        entry,
        already_owed: false,
    })
}

/// The owed replays of `release`, each settled once a release document of
/// its product among `product` names the version in its `replays`
/// (documents of other products are ignored).
pub fn owed_replay_states(
    release: &SpecRelease,
    product: &[SpecRelease],
) -> Vec<SpecOwedReplayState> {
    release
        .release
        .owed_replays
        .iter()
        .map(|o| SpecOwedReplayState {
            owed: o.clone(),
            settled_by: product
                .iter()
                .filter(|r| {
                    r.release.product == release.release.product
                        && r.release.replays.iter().any(|p| p.version == o.version)
                })
                .map(|r| r.prm_name.clone())
                .collect(),
        })
        .collect()
}

/// The release of `prm`, refused as `prmInvalid` when it holds none or no
/// version.
fn release_of(
    model: &SpecModel,
    prm: &SpecDocument,
    what: &str,
) -> Result<SpecRelease, SpecReplayRefusal> {
    match spec_release_of_prm(model, prm) {
        Ok(Some(r)) if !r.release.version.as_deref().unwrap_or("").is_empty() => Ok(r),
        _ => Err(SpecReplayRefusal::new(
            SpecReplayRefusalCode::PrmInvalid,
            format!("{} has no release document (PRM) with a version", what),
            None,
        )),
    }
}

/// The checks of a release `from` received by `into` by replay: `from`
/// released, one product, not taken in, flowing forward.
fn check_receives(
    from: &SpecRelease,
    into: &SpecRelease,
    what: &str,
) -> Result<(), SpecReplayRefusal> {
    use SpecReplayRefusalCode as C;
    let version = from.release.version.clone().unwrap_or_default();
    if from.release.status.as_deref() != Some("released") {
        return Err(SpecReplayRefusal::new(
            C::NotReleased,
            format!(
                "the replayed release {} is {}, not released",
                from.label(),
                from.release.status.as_deref().unwrap_or("without a status")
            ),
            Some(&version),
        ));
    }
    if from.release.product != into.release.product {
        return Err(SpecReplayRefusal::new(
            C::ProductMismatch,
            format!(
                "{} and {} are releases of different products",
                from.label(),
                into.label()
            ),
            from.release.product.as_deref(),
        ));
    }
    if into
        .release
        .taken_in
        .iter()
        .any(|t| t.version.as_deref() == Some(version.as_str()))
    {
        return Err(SpecReplayRefusal::new(
            C::AlreadyTakenIn,
            format!("{} took {} in already", into.label(), version),
            Some(&version),
        ));
    }
    if !take_in_flows_forward(&from.release, &into.release) {
        return Err(SpecReplayRefusal::new(
            C::WrongDirection,
            format!(
                "results flow forward only: {} {} does not flow into {} {} ({})",
                from.release.kind.as_deref().unwrap_or("a release"),
                version,
                into.release.kind.as_deref().unwrap_or("release"),
                into.release.version.as_deref().unwrap_or("null"),
                what
            ),
            Some(&version),
        ));
    }
    Ok(())
}

fn capitalised(kind: Option<&str>) -> String {
    let k = match kind {
        None | Some("") => "release",
        Some(k) => k,
    };
    let mut c = k.chars();
    match c.next() {
        Some(first) => first.to_uppercase().collect::<String>() + c.as_str(),
        None => String::new(),
    }
}
