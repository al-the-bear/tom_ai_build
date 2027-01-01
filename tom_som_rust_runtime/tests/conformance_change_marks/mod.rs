//! The release-change-marks tier of the conformance corpus (SOM §11.9.3
//! *Release change marks*, SOM §11.9.5, SOM §11.9.6, SOM §11.2 `changes`):
//! the two case files the Dart reference (`change_mark_case_runner.dart`)
//! builds, replayed as it replays them:
//!
//! - `release_mark_cases.json` — the notation read: the change-item token
//!   parsed, listed, validated, never decided in a review; log
//!   `golden/release_marks/rust.log`;
//! - `change_write_cases.json` — the write path (`SpecChangeWriter`,
//!   `change_mark_text`, `spec_change_mode_of`) and the writers on it; log
//!   `golden/change_write/rust.log`.
//!
//! Every case's outcome is compared with its `expect` (compact JSON, key
//! order included), and each log against the committed `rust.log` and byte
//! for byte against `dart.log`. `UPDATE_CHANGE_MARKS=1` rewrites both
//! `rust.log` files.

use std::cell::RefCell;
use std::rc::Rc;

#[allow(unused_imports)]
use super::conformance_log::{
    check_log, dart, esc, gb, get, gi, gs, gs_opt, list, obj, opt, opt_n, opt_s, s, same, set,
    str_list, strs, text,
};
use super::*;

use tom_som_rust_runtime::{
    accept_release_changes_text, apply_inline_marks_text_skipping, change_mark_text,
    has_release_change_marks, reject_release_changes_text, release_clean_text,
    remove_annotation_blocks_text, rename_id_in_release, spec_change_mode_of,
    spec_change_writer_for_release, spec_release_of_prm, spec_release_view,
    validate_document_with_schemas, SpecChangeContext, SpecChangeError, SpecChangeMarkedText,
    SpecChangeRefusal, SpecChangeWriter, SpecDocumentSet, SpecEmbeddedBinding, SpecMarkEntry,
    SpecMarkReport, SpecMarkVote, SpecMarkedChange, SpecReviewAnnotation, SpecReviewAnnotationKind,
    SpecSchemaResolver,
};

const SBP_FILE: &str = "change_marks/change_marks.sbp.tomspecs.yaml";
const PRM_FILE: &str = "release/release.prm.tomspecs.yaml";

struct CmCtx {
    model: SpecModel,
    schemas: SpecSchemaResolver,
    trees: RefCell<HashMap<String, Rc<SomMetaTree>>>,
}

impl CmCtx {
    fn tree(&self, root_type: &str) -> Rc<SomMetaTree> {
        if let Some(t) = self.trees.borrow().get(root_type) {
            return t.clone();
        }
        let t = Rc::new(
            build_som_meta_tree(&self.model, root_type)
                .unwrap_or_else(|e| panic!("meta tree {}: {}", root_type, e)),
        );
        self.trees
            .borrow_mut()
            .insert(root_type.to_string(), t.clone());
        t
    }

    /// The root type of the YAML `text`: the root whose `<id> <type>:` key it
    /// holds at a line's start.
    fn root_of(&self, text: &str) -> String {
        for r in &self.model.roots {
            let key = format!("{} {}:", r.section_id, r.type_);
            if text
                .split('\n')
                .any(|line| line.trim_start_matches([' ', '\t']).starts_with(&key))
            {
                return r.type_.clone();
            }
        }
        panic!("no root of the model")
    }

    /// The document of the corpus file `file` with `edits` applied.
    fn load(&self, file: &str, edits: Option<&Json>) -> SpecDocument {
        let text = read_corpus(file);
        let mut doc = SpecDocument::from_yaml(&text, &self.tree(&self.root_of(&text)))
            .unwrap_or_else(|e| panic!("{}: {:?}", file, e));
        doc.set_embedded_binding(None);
        for e in list(edits) {
            let p = gs(&e, "path");
            match gs(&e, "op").as_str() {
                "content" => doc.set_content(&p, &gs(&e, "value")),
                "formField" => doc.set_form_field(&p, &gs(&e, "field"), &gs(&e, "value")),
                "headline" => doc.set_headline(&p, &gs(&e, "value")),
                "changes" => doc.set_changes(&p, &str_list(get(Some(&e), "value"))),
                "embedded" => doc
                    .set_embedded(
                        &p,
                        get(Some(&e), "value").unwrap_or(&Json::Null),
                        &self.model,
                        Some(&self.schemas),
                    )
                    .unwrap_or_else(|x| panic!("edit embedded {}: {}", p, x.message)),
                "removeItem" => {
                    doc.remove_list_item(&p);
                }
                op => panic!("unknown edit {}", op),
            }
        }
        doc
    }

    fn writer(&self, context: Option<&Json>) -> Result<SpecChangeWriter<'_>, SpecChangeError> {
        SpecChangeWriter::new(
            context_of(context),
            Some(&self.model),
            Some(&self.schemas),
            None,
        )
    }
}

/// The store entries of `doc`, flattened (`content|<path>`, ...).
fn stores(doc: &SpecDocument) -> BTreeMap<String, String> {
    let mut out = BTreeMap::new();
    for p in doc.content_paths() {
        out.insert(format!("content|{}", p), doc.content_or(&p));
    }
    for p in doc.form_paths() {
        for f in doc.form_field_names(&p) {
            out.insert(format!("forms|{}|{}", p, f), doc.form_field_or(&p, &f));
        }
    }
    for p in doc.headline_paths() {
        out.insert(format!("headlines|{}", p), doc.headline_or(&p));
    }
    for p in doc.list_paths() {
        let parts: Vec<String> = doc
            .list_items(&p)
            .iter()
            .map(|i| match doc.item_section_id(i) {
                Some(id) => format!("{}={}", i, id),
                None => i.clone(),
            })
            .collect();
        out.insert(format!("lists|{}", p), parts.join(","));
    }
    for p in doc.code_spec_paths() {
        out.insert(format!("codeSpecs|{}", p), doc.code_spec_or(&p));
    }
    for p in doc.units_paths() {
        out.insert(format!("units|{}", p), doc.units_or(&p));
    }
    for p in doc.changes_paths() {
        out.insert(
            format!("changes|{}", p),
            doc.changes(&p).unwrap_or_default().join(","),
        );
    }
    out
}

/// The entries of `after` changed against `before`, `[key, before, after]`.
fn diff(before: &BTreeMap<String, String>, after: &SpecDocument) -> Json {
    let now = stores(after);
    let mut keys: Vec<&String> = before.keys().chain(now.keys()).collect();
    keys.sort();
    keys.dedup();
    let mut rows = Vec::new();
    for k in keys {
        let (b, a) = (before.get(k), now.get(k));
        if b == a {
            continue;
        }
        rows.push(Json::Array(vec![
            s(k),
            opt_s(b.map(String::as_str)),
            opt_s(a.map(String::as_str)),
        ]));
    }
    Json::Array(rows)
}

fn refusal_json(r: &SpecChangeRefusal) -> Json {
    obj(vec![
        ("code", s(r.code.name())),
        ("path", opt_s(r.path.as_deref())),
        ("field", opt_s(r.field.as_deref())),
        ("message", s(&r.message)),
    ])
}

/// The outcome of an operation that answered `err`.
fn refusal(err: &SpecChangeError) -> Json {
    match err {
        SpecChangeError::Refusal(r) => obj(vec![("refused", refusal_json(r))]),
        SpecChangeError::Annotation(a) => annotation_refusal(a),
        SpecChangeError::Embedded(e) => {
            obj(vec![("error", s(&format!("{}: {}", e.code, e.message)))])
        }
        SpecChangeError::Other(m) => obj(vec![("error", s(m))]),
    }
}

fn annotation_refusal(a: &tom_som_rust_runtime::SpecReviewAnnotationError) -> Json {
    match &a.cause {
        Some(cause) => refusal(cause),
        None => obj(vec![("error", s(&a.message))]),
    }
}

fn context_of(co: Option<&Json>) -> SpecChangeContext {
    let co = co.cloned().unwrap_or(Json::Null);
    SpecChangeContext {
        change_items: str_list(get(Some(&co), "changeItems")),
        author: gs(&co, "author"),
        at: gs(&co, "at"),
    }
}

fn votes(v: &[SpecMarkVote]) -> Json {
    Json::Array(
        v.iter()
            .map(|x| obj(vec![("member", s(&x.member)), ("vote", s(x.vote_name()))]))
            .collect(),
    )
}

/// A mark entry's team JSON form, in the runtimes' key order.
fn entry(e: &SpecMarkEntry) -> Json {
    let mut out = obj(vec![
        ("id", s(&e.id)),
        ("path", s(&e.path)),
        ("field", opt_s(e.field.as_deref())),
        ("line", Json::Int(e.line as i64)),
        ("markKind", s(e.mark_kind.name())),
        ("oldText", s(&e.old_text)),
        ("newText", s(&e.new_text)),
        ("comment", opt_s(e.comment.as_deref())),
        ("markup", s(&e.markup)),
        ("context", s(&e.context)),
    ]);
    if e.release_change {
        set(&mut out, "kind", s("change"));
        set(&mut out, "changeItems", strs(&e.change_items));
    }
    if let Some(q) = &e.quoted_change {
        set(
            &mut out,
            "quotedChange",
            obj(vec![
                ("kind", q.get("kind").cloned().unwrap_or(Json::Null)),
                ("oldText", q.get("oldText").cloned().unwrap_or(Json::Null)),
                ("newText", q.get("newText").cloned().unwrap_or(Json::Null)),
                ("outcome", q.get("outcome").cloned().unwrap_or(Json::Null)),
            ]),
        );
    }
    if let Some(id) = &e.comment_id {
        set(&mut out, "commentId", s(id));
    }
    if let Some(id) = &e.change_id {
        set(&mut out, "changeId", s(id));
    }
    if let Some(t) = &e.changed_at {
        set(&mut out, "changedAt", s(t));
    }
    set(&mut out, "authors", strs(&e.authors));
    set(&mut out, "votes", votes(&e.votes));
    out
}

/// A mark annotation's team JSON form.
fn mark_annotation(a: &SpecReviewAnnotation) -> Json {
    let mut out = obj(vec![
        ("kind", s(if a.release_change { "change" } else { "mark" })),
        ("path", s(&a.path)),
        ("field", opt_s(a.field.as_deref())),
        ("line", Json::Int(a.line as i64)),
        (
            "markKind",
            a.mark_kind.map(|k| s(k.name())).unwrap_or(Json::Null),
        ),
        ("text", s(&a.text)),
        ("newText", opt_s(a.new_text.as_deref())),
        ("comment", opt_s(a.comment.as_deref())),
    ]);
    if a.release_change {
        set(&mut out, "changeItems", strs(&a.change_items));
    }
    if let Some(t) = &a.changed_at {
        set(&mut out, "changedAt", s(t));
    }
    set(&mut out, "authors", strs(&a.authors));
    set(&mut out, "votes", votes(&a.votes));
    out
}

/// A mark report's team JSON form.
fn report(r: &SpecMarkReport) -> Json {
    let applied = r
        .applied
        .iter()
        .map(|o| {
            obj(vec![
                ("id", s(&o.id)),
                ("path", s(&o.path)),
                ("field", opt_s(o.field.as_deref())),
                ("line", Json::Int(o.line as i64)),
                ("markKind", s(o.mark_kind.name())),
                ("decision", s(o.decision.name())),
                ("markup", s(&o.markup)),
                ("result", s(&o.result)),
            ])
        })
        .collect();
    let malformed = r
        .malformed
        .iter()
        .map(|m| {
            obj(vec![
                ("path", s(&m.path)),
                ("field", opt_s(m.field.as_deref())),
                ("line", Json::Int(m.line as i64)),
                ("issue", s(&m.issue)),
            ])
        })
        .collect();
    let mut out = obj(vec![
        ("applied", Json::Array(applied)),
        ("malformed", Json::Array(malformed)),
    ]);
    if let Some(conflicts) = &r.conflicts {
        set(
            &mut out,
            "conflicts",
            Json::Array(
                conflicts
                    .iter()
                    .map(|c| {
                        obj(vec![
                            ("id", s(&c.id)),
                            ("path", s(&c.path)),
                            ("field", opt_s(c.field.as_deref())),
                            ("line", Json::Int(c.line as i64)),
                            ("decision", s(&c.decision)),
                            ("result", s(&c.result)),
                        ])
                    })
                    .collect(),
            ),
        );
    }
    if !r.refused.is_empty() {
        set(
            &mut out,
            "refused",
            Json::Array(
                r.refused
                    .iter()
                    .map(|x| {
                        obj(vec![
                            ("path", s(&x.path)),
                            ("code", s(&x.code)),
                            ("message", s(&x.message)),
                        ])
                    })
                    .collect(),
            ),
        );
    }
    if !r.skipped.is_empty() {
        set(
            &mut out,
            "skipped",
            Json::Array(
                r.skipped
                    .iter()
                    .map(|x| {
                        obj(vec![
                            ("id", s(&x.id)),
                            ("path", s(&x.path)),
                            ("field", opt_s(x.field.as_deref())),
                            ("line", Json::Int(x.line as i64)),
                            ("markKind", s(x.mark_kind.name())),
                            ("changeItems", strs(&x.change_items)),
                            ("markup", s(&x.markup)),
                            ("reason", s(&x.reason)),
                        ])
                    })
                    .collect(),
            ),
        );
    }
    out
}

fn marked(c: &SpecMarkedChange) -> Json {
    obj(vec![("text", s(&c.text)), ("exact", Json::Bool(c.exact))])
}

fn change_marked(t: &SpecChangeMarkedText) -> Json {
    obj(vec![
        ("text", s(&t.text)),
        ("exact", Json::Bool(t.exact)),
        ("changed", Json::Bool(t.changed)),
        ("refusedMark", opt_s(t.refused_mark.as_deref())),
    ])
}

fn marks(api: &SpecReviewAnnotations<'_>) -> Json {
    Json::Array(api.list_marks(None).iter().map(entry).collect())
}

fn non_empty(v: String) -> Option<String> {
    (!v.is_empty()).then_some(v)
}

/// The outcome of case `c` of `release_mark_cases.json`.
fn run_release_mark_case(c: &Json, x: &CmCtx) -> Json {
    match gs(c, "kind").as_str() {
        "text" => {
            let v = gs(c, "value");
            let t = match gs(c, "op").as_str() {
                "acceptAll" => decide_all_marks_text(&v, true),
                "rejectAll" => decide_all_marks_text(&v, false),
                "applyAccept" => apply_inline_marks_text(&v, true),
                "applyReject" => apply_inline_marks_text(&v, false),
                "applyAcceptSkip" => apply_inline_marks_text_skipping(&v, true, true),
                "strip" => strip_annotations_text(&v),
                "acceptRelease" => accept_release_changes_text(&v),
                "rejectRelease" => reject_release_changes_text(&v),
                "releaseClean" => release_clean_text(&v),
                "removeBlocks" => remove_annotation_blocks_text(&v),
                op => panic!("unknown op {}", op),
            };
            obj(vec![
                ("text", s(&t)),
                (
                    "hasReleaseChanges",
                    Json::Bool(has_release_change_marks(&v)),
                ),
            ])
        }
        "list" => {
            let mut d = x.load(&gs(c, "document"), get(Some(c), "edits"));
            let api = SpecReviewAnnotations::with_qualifier(&mut d, Some("SBP"));
            let annotations = api
                .list()
                .iter()
                .filter(|a| a.kind == SpecReviewAnnotationKind::Mark)
                .map(mark_annotation)
                .collect();
            let n = api.counts();
            obj(vec![
                ("marks", marks(&api)),
                ("annotations", Json::Array(annotations)),
                (
                    "counts",
                    obj(vec![
                        ("questions", Json::Int(n.questions as i64)),
                        ("openQuestions", Json::Int(n.open_questions as i64)),
                        ("answeredQuestions", Json::Int(n.answered_questions as i64)),
                        ("comments", Json::Int(n.comments as i64)),
                        ("marks", Json::Int(n.marks as i64)),
                    ]),
                ),
            ])
        }
        "roundTrip" => {
            let d = x.load(&gs(c, "document"), get(Some(c), "edits"));
            let tree = x.tree("D00SolutionBlueprint");
            let yaml = encode_yaml(&d, &tree, "").unwrap_or_else(|e| panic!("encode: {:?}", e));
            let markdown = d
                .to_markdown(&x.model, Some("D00SolutionBlueprint"))
                .unwrap_or_else(|e| panic!("markdown: {}", e));
            let back = SpecDocument::from_markdown(&markdown, &x.model).document;
            let again = encode_yaml(&back, &tree, "").unwrap_or_else(|e| panic!("encode: {:?}", e));
            obj(vec![
                ("yaml", s(&yaml)),
                ("markdown", s(&markdown)),
                ("again", Json::Bool(again == yaml)),
            ])
        }
        "validate" => {
            let codes = [
                "annotationMalformed",
                "changeTokenWithoutMark",
                "changeTokenMalformed",
                "changeItemInvalid",
                "changesMalformed",
                "embeddedSchema",
                "embeddedParse",
            ];
            let mut d = x.load(&gs(c, "document"), get(Some(c), "edits"));
            d.set_embedded_binding(Some(Rc::new(SpecEmbeddedBinding::new(&x.model, None))));
            let errors = validate_document_with_schemas(&x.model, &d, Some(&x.schemas))
                .into_iter()
                .filter(|e| codes.contains(&e.code.as_str()))
                .map(|e| {
                    obj(vec![
                        ("path", s(&e.path)),
                        ("code", s(&e.code)),
                        ("message", s(&e.message)),
                    ])
                })
                .collect();
            obj(vec![("errors", Json::Array(errors))])
        }
        "decide" => {
            let mut d = x.load(&gs(c, "document"), get(Some(c), "edits"));
            let before = stores(&d);
            let mut outcome = {
                let mut api = SpecReviewAnnotations::new(&mut d);
                if let Some(co) = get(Some(c), "context") {
                    api.change_writer = Some(
                        x.writer(Some(co))
                            .unwrap_or_else(|e| panic!("writer: {}", e)),
                    );
                }
                let path = non_empty(gs(c, "path"));
                let result: Result<
                    Option<SpecMarkReport>,
                    tom_som_rust_runtime::SpecReviewAnnotationError,
                > = match gs(c, "op").as_str() {
                    "acceptAll" => api.accept_all_marks_checked(path.as_deref()).map(Some),
                    "rejectAll" => Ok(Some(api.reject_all_marks(path.as_deref()))),
                    "removeAll" => api.remove_all_annotations().map(Some),
                    "decideMarks" => {
                        let mut decisions = HashMap::new();
                        if let Some(Json::Object(ds)) = get(Some(c), "decisions") {
                            for (k, v) in ds {
                                decisions.insert(
                                    k.clone(),
                                    SpecMarkDecision::from_name(&dart(Some(v)))
                                        .unwrap_or_else(|| panic!("decision {}", dart(Some(v)))),
                                );
                            }
                        }
                        let revision = api.revision();
                        api.decide_marks(&decisions, &revision).map(Some)
                    }
                    "applyMark" => api
                        .apply_mark(
                            &gs(c, "path"),
                            non_empty(gs(c, "field")).as_deref(),
                            gi(c, "index") as usize,
                            gb(c, "accept"),
                        )
                        .map(|_| None),
                    op => panic!("unknown op {}", op),
                };
                match result {
                    Err(e) => annotation_refusal(&e),
                    Ok(r) => obj(vec![("report", report(&r.unwrap_or_default()))]),
                }
            };
            set(&mut outcome, "diff", diff(&before, &d));
            outcome
        }
        "propose" => {
            let mut d = x.load(&gs(c, "document"), get(Some(c), "edits"));
            let mut api = SpecReviewAnnotations::new(&mut d);
            let result = api.set_marked(
                &gs(c, "path"),
                non_empty(gs(c, "field")).as_deref(),
                &gs(c, "text"),
                non_empty(gs(c, "author")).as_deref(),
                non_empty(gs(c, "at")).as_deref(),
            );
            let mut outcome = match result {
                Err(e) => annotation_refusal(&e),
                Ok(r) => obj(vec![("result", marked(&r))]),
            };
            set(&mut outcome, "marks", marks(&api));
            outcome
        }
        kind => panic!("unknown case kind {}", kind),
    }
}

fn result_of(r: Result<SpecChangeMarkedText, SpecChangeError>) -> Json {
    match r {
        Err(e) => refusal(&e),
        Ok(t) => obj(vec![("result", change_marked(&t))]),
    }
}

/// Applies the writer op `op` with `w` (`None`: the document plainly) to `d`.
fn writer_op(
    op: &Json,
    d: &mut SpecDocument,
    w: Option<&mut SpecChangeWriter<'_>>,
    x: &CmCtx,
) -> Json {
    let p = gs(op, "path");
    match gs(op, "op").as_str() {
        "setContent" => match w {
            None => match d.try_set_content(&p, &gs(op, "text")) {
                Err(e) => refusal(&SpecChangeError::Embedded(e)),
                Ok(()) => obj(vec![("plain", s(&d.content_or(&p)))]),
            },
            Some(w) => result_of(w.set_content(d, &p, &gs(op, "text"))),
        },
        "setFormField" => {
            let field = gs(op, "field");
            match w {
                None => {
                    d.set_form_field(&p, &field, &gs(op, "text"));
                    obj(vec![("plain", s(&d.form_field_or(&p, &field)))])
                }
                Some(w) => result_of(w.set_form_field(d, &p, &field, &gs(op, "text"))),
            }
        }
        "setHeadline" => match w {
            None => {
                d.set_headline(&p, &gs(op, "text"));
                obj(vec![("plain", s(&d.headline_or(&p)))])
            }
            Some(w) => result_of(w.set_headline(d, &p, &gs(op, "text"))),
        },
        "markAgainst" => {
            let w = w.expect("markAgainst needs a writer");
            result_of(w.mark_against(
                d,
                &p,
                non_empty(gs(op, "field")).as_deref(),
                &gs(op, "earlier"),
            ))
        }
        "addListItem" => {
            let id = gs(op, "sectionId");
            let item = match w {
                Some(w) => w.add_list_item(d, &p, Some(&id)),
                None if !id.is_empty() => d
                    .add_list_item_with_section_id(&p, &id)
                    .map_err(|e| SpecChangeError::Other(e.to_string())),
                None => Ok(d.add_list_item(&p)),
            };
            match item {
                Err(e) => refusal(&e),
                Ok(item) => obj(vec![("path", s(&item))]),
            }
        }
        "removeListItem" => {
            let ok = match w {
                None => d.remove_list_item(&p),
                Some(w) => w.remove_list_item(d, &p),
            };
            obj(vec![("ok", Json::Bool(ok))])
        }
        "moveListItem" => {
            let to_list = non_empty(gs(op, "toList"));
            let mv = match w {
                None => d
                    .move_list_item(&x.model, &p, gi(op, "toIndex"), to_list.as_deref())
                    .map_err(|e| SpecChangeError::Other(e.to_string())),
                Some(w) => w.move_list_item(d, &x.model, &p, gi(op, "toIndex"), to_list.as_deref()),
            };
            match mv {
                Err(e) => refusal(&e),
                Ok(mv) => obj(vec![("path", s(&mv.path))]),
            }
        }
        "setItemSectionId" => {
            let r = match w {
                None => d
                    .set_item_section_id(&p, &gs(op, "sectionId"))
                    .map_err(|e| SpecChangeError::Other(e.to_string())),
                Some(w) => w.set_item_section_id(d, &p, &gs(op, "sectionId")),
            };
            match r {
                Err(e) => refusal(&e),
                Ok(()) => obj(vec![("ok", Json::Bool(true))]),
            }
        }
        "clearSection" => {
            let r = match w {
                None => {
                    d.remove_values_under(&p);
                    Ok(())
                }
                Some(w) => w.clear_section(d, &p),
            };
            match r {
                Err(e) => refusal(&e),
                Ok(()) => obj(vec![("ok", Json::Bool(true))]),
            }
        }
        "setEmbedded" => {
            let value = get(Some(op), "value").cloned().unwrap_or(Json::Null);
            let r = match w {
                None => d
                    .set_embedded(&p, &value, &x.model, Some(&x.schemas))
                    .map_err(SpecChangeError::Embedded),
                Some(w) => w.set_embedded(d, &p, &value),
            };
            match r {
                Err(e) => refusal(&e),
                Ok(()) => obj(vec![("text", s(&d.content_or(&p)))]),
            }
        }
        name => panic!("unknown op {}", name),
    }
}

fn some_value(v: Option<&Json>) -> Option<SomValue> {
    match v? {
        Json::Int(n) => Some(SomValue::Int(*n)),
        Json::Float(f) => Some(SomValue::Double(*f)),
        Json::Bool(b) => Some(SomValue::Bool(*b)),
        Json::Str(t) => Some(SomValue::Str(t.clone())),
        _ => None,
    }
}

/// The outcome of case `c` of `change_write_cases.json`.
fn run_change_write_case(c: &Json, x: &CmCtx) -> Json {
    match gs(c, "kind").as_str() {
        "text" => change_marked(&change_mark_text(
            &gs(c, "current"),
            &gs(c, "text"),
            &str_list(get(Some(c), "changeItems")),
            &gs(c, "author"),
            &gs(c, "at"),
            false,
        )),
        "mode" => {
            let prm = x.load(PRM_FILE, get(Some(c), "prmEdits"));
            let release =
                spec_release_of_prm(&x.model, &prm).unwrap_or_else(|e| panic!("release: {}", e));
            match spec_change_mode_of(release.as_ref(), gb(c, "allowReleased")) {
                Err(r) => obj(vec![("refused", refusal_json(&r))]),
                Ok(mode) => obj(vec![("mode", s(mode.name()))]),
            }
        }
        "writer" => {
            let mut d = x.load(&gs(c, "document"), get(Some(c), "edits"));
            let before = stores(&d);
            let co = get(Some(c), "context");
            let writer = match get(Some(c), "prm") {
                None | Some(Json::Null) => x.writer(co).map(Some),
                Some(prm) => {
                    let release =
                        spec_release_of_prm(&x.model, &x.load(PRM_FILE, get(Some(prm), "edits")))
                            .unwrap_or_else(|e| panic!("release: {}", e));
                    let context = co
                        .filter(|v| **v != Json::Null)
                        .map(|v| context_of(Some(v)));
                    spec_change_writer_for_release(
                        release.as_ref(),
                        context.as_ref(),
                        gb(prm, "allowReleased"),
                        Some(&x.model),
                        Some(&x.schemas),
                    )
                }
            };
            let mut w = match writer {
                Err(SpecChangeError::Refusal(r)) => {
                    return obj(vec![
                        ("writer", s("refused")),
                        ("refused", refusal_json(&r)),
                        ("outcomes", Json::Array(Vec::new())),
                        ("diff", Json::Array(Vec::new())),
                    ])
                }
                Err(e) => panic!("writer: {}", e),
                Ok(w) => w,
            };
            let state = if w.is_some() { "marked" } else { "plain" };
            let outcomes = list(get(Some(c), "ops"))
                .iter()
                .map(|op| writer_op(op, &mut d, w.as_mut(), x))
                .collect();
            obj(vec![
                ("writer", s(state)),
                ("outcomes", Json::Array(outcomes)),
                ("diff", diff(&before, &d)),
            ])
        }
        "editor" => {
            let mut d = x.load(&gs(c, "document"), get(Some(c), "edits"));
            let before = stores(&d);
            let writer = x
                .writer(get(Some(c), "context"))
                .unwrap_or_else(|e| panic!("writer: {}", e));
            let outcomes: Vec<Json> = {
                let mut editor = SpecEditor::for_model(&mut d, &x.model);
                editor.schemas = Some(&x.schemas);
                editor.changes = Some(writer);
                list(get(Some(c), "ops"))
                    .iter()
                    .map(|op| {
                        let p = gs(op, "path");
                        let r: Result<Json, String> = match gs(op, "op").as_str() {
                            "setValue" => editor
                                .set_value(&p, some_value(get(Some(op), "value")))
                                .map(|_| obj(vec![("ok", Json::Bool(true))])),
                            "setFormValue" => editor
                                .set_form_value(
                                    &p,
                                    &gs(op, "field"),
                                    some_value(get(Some(op), "value")),
                                )
                                .map(|_| obj(vec![("ok", Json::Bool(true))])),
                            "setHeadline" => editor
                                .set_headline(&p, Some(&gs(op, "value")))
                                .map(|_| obj(vec![("ok", Json::Bool(true))])),
                            "addListItem" => {
                                let id = gs(op, "sectionId");
                                let item = if id.is_empty() {
                                    editor.add_list_item_on(&p, 0, 0)
                                } else {
                                    editor.add_list_item_with_id(&p, &id)
                                };
                                item.map(|i| obj(vec![("path", s(&i))]))
                            }
                            "removeListItem" => {
                                Ok(obj(vec![("ok", Json::Bool(editor.remove_list_item(&p)))]))
                            }
                            "moveListItem" => editor
                                .move_list_item(
                                    &p,
                                    gi(op, "toIndex"),
                                    non_empty(gs(op, "toList")).as_deref(),
                                )
                                .map(|mv| obj(vec![("path", s(&mv.path))])),
                            "clearSection" => editor
                                .clear_section(&p)
                                .map(|_| obj(vec![("ok", Json::Bool(true))])),
                            name => panic!("unknown op {}", name),
                        };
                        r.unwrap_or_else(|e| obj(vec![("error", s(&e))]))
                    })
                    .collect()
            };
            obj(vec![
                ("outcomes", Json::Array(outcomes)),
                ("diff", diff(&before, &d)),
            ])
        }
        "annotations" => {
            let mut d = x.load(&gs(c, "document"), get(Some(c), "edits"));
            let before = stores(&d);
            let writer = x
                .writer(get(Some(c), "context"))
                .unwrap_or_else(|e| panic!("writer: {}", e));
            let outcomes: Vec<Json> = {
                let mut api = SpecReviewAnnotations::new(&mut d).with_change_writer(writer);
                list(get(Some(c), "ops"))
                    .iter()
                    .map(|op| {
                        let field = non_empty(gs(op, "field"));
                        let r = if gs(op, "op") == "setMarked" {
                            api.set_marked(
                                &gs(op, "path"),
                                field.as_deref(),
                                &gs(op, "text"),
                                None,
                                None,
                            )
                        } else {
                            api.mark_against(
                                &gs(op, "path"),
                                field.as_deref(),
                                &gs(op, "earlier"),
                                None,
                                None,
                            )
                        };
                        match r {
                            Err(e) => annotation_refusal(&e),
                            Ok(r) => obj(vec![("result", marked(&r))]),
                        }
                    })
                    .collect()
            };
            obj(vec![
                ("outcomes", Json::Array(outcomes)),
                ("diff", diff(&before, &d)),
            ])
        }
        "adopt" => {
            let mut d = x.load(&gs(c, "document"), get(Some(c), "edits"));
            let before = stores(&d);
            let view = spec_release_view(&d, Some(&x.model), None);
            let mut after = SpecDocument::new();
            after.load_json(&view.to_json());
            for op in list(get(Some(c), "viewOps")) {
                writer_op(&op, &mut after, None, x);
            }
            let mut renamed = HashMap::new();
            if let Some(Json::Object(r)) = get(Some(c), "renamed") {
                for (k, v) in r {
                    renamed.insert(k.clone(), dart(Some(v)));
                }
            }
            let mut outcome = Json::Object(Vec::new());
            let result = x
                .writer(get(Some(c), "context"))
                .and_then(|mut w| w.adopt(&mut d, &after, &view, &renamed));
            match result {
                Err(SpecChangeError::Refusal(r)) => set(&mut outcome, "refused", refusal_json(&r)),
                Err(e) => panic!("adopt: {}", e),
                Ok(()) => {}
            }
            set(&mut outcome, "diff", diff(&before, &d));
            outcome
        }
        "stripMerge" => {
            // A readable rendition of the document (the switches of the
            // case), edited with `readableEdits` and merged back: with
            // `context` as a release in work (the merged values release
            // change marks), without one plainly (the initial development).
            let d = x.load(&gs(c, "document"), get(Some(c), "edits"));
            let before = stores(&d);
            let options = strip_case_options(c).unwrap_or_else(|e| panic!("strip options: {}", e));
            let readable = SpecDocumentStrip::strip(
                &d,
                &options,
                &SpecDocumentStripOptions {
                    model: Some(&x.model),
                    ..Default::default()
                },
            )
            .readable
            .expect("a readable rendition");
            let edited = strip_merge_apply_edits(&readable, get(Some(c), "readableEdits"))
                .unwrap_or_else(|e| panic!("readable edits: {}", e));
            let context = get(Some(c), "context")
                .filter(|v| **v != Json::Null)
                .map(|v| context_of(Some(v)));
            let r = SpecStripMerge::merge(
                &d,
                &edited,
                &SpecStripMergeOptions {
                    model: Some(&x.model),
                    changes: context.as_ref(),
                    ..Default::default()
                },
            )
            .unwrap_or_else(|e| panic!("stripMerge: {}", e.message));
            obj(vec![
                ("exitCode", Json::Int(r.exit_code() as i64)),
                ("report", strs(&r.report())),
                ("diff", diff(&before, r.document.as_ref().unwrap_or(&d))),
            ])
        }
        "renameId" => {
            let edits = get(Some(c), "edits");
            let mut docs = Vec::new();
            let mut befores = Vec::new();
            for file in [SBP_FILE, PRM_FILE] {
                let name = file[file.rfind('/').map_or(0, |i| i + 1)..].to_string();
                let doc = x.load(file, get(edits, &name));
                befores.push(stores(&doc));
                docs.push((name, doc));
            }
            let names: Vec<String> = docs.iter().map(|(n, _)| n.clone()).collect();
            let mut set_ = SpecDocumentSet::new(&x.model, docs)
                .unwrap_or_else(|e| panic!("set: {}", e.message));
            let context = context_of(get(Some(c), "context"));
            let changes =
                rename_id_in_release(&mut set_, &gs(c, "from"), &gs(c, "to"), Some(&context))
                    .unwrap_or_else(|e| panic!("renameId: {}", e));
            let diffs = Json::Object(
                names
                    .iter()
                    .enumerate()
                    .map(|(i, n)| {
                        (
                            n.clone(),
                            diff(&befores[i], set_.get(n).expect("a document")),
                        )
                    })
                    .collect(),
            );
            let cjs = changes
                .iter()
                .map(|ch| {
                    let mut o = obj(vec![("document", s(&ch.document)), ("path", s(&ch.path))]);
                    if !ch.field.is_empty() {
                        set(&mut o, "field", s(&ch.field));
                    }
                    set(&mut o, "kind", s(&ch.kind));
                    set(&mut o, "old", s(&ch.old_value));
                    set(&mut o, "new", s(&ch.new_value));
                    o
                })
                .collect();
            obj(vec![("changes", Json::Array(cjs)), ("diffs", diffs)])
        }
        kind => panic!("unknown case kind {}", kind),
    }
}

/// A log field: `-` for null, a string escaped, a boolean or integer as it
/// is, anything else as compact JSON.
fn field(v: Option<&Json>) -> String {
    match v {
        None | Some(Json::Null) => "-".to_string(),
        Some(Json::Str(t)) => esc(t),
        Some(Json::Bool(b)) => b.to_string(),
        Some(Json::Int(n)) => n.to_string(),
        Some(other) => text(other),
    }
}

/// The log of `cases` (of the file `file`), as `changeMarksLog` of the Dart
/// runner writes it.
fn change_marks_log(file: &str, cases: &[Json], outcomes: &[Json]) -> String {
    let mut out = String::new();
    let mut w = |line: String| {
        out.push_str(&line);
        out.push('\n');
    };
    w(format!(
        "# TomSpecs SOM release change marks — corpus/{}.",
        file
    ));
    w("# Dart and TypeScript must emit byte-identical output.".to_string());
    w("FORMAT\t1".to_string());
    for (i, c) in cases.iter().enumerate() {
        w(format!(
            "CASE\t{}\t{}\t{}",
            i,
            gs(c, "kind"),
            esc(&gs(c, "name"))
        ));
        let Json::Object(pairs) = &outcomes[i] else {
            continue;
        };
        for (key, value) in pairs {
            match key.as_str() {
                "diff" => {
                    let rows = list(Some(value));
                    for r in &rows {
                        let row = list(Some(r));
                        w(format!(
                            "DIFF\t{}\t{}\t{}",
                            field(row.first()),
                            field(row.get(1)),
                            field(row.get(2))
                        ));
                    }
                    w(format!("DIFFS\t{}", rows.len()));
                }
                "outcomes" => {
                    for o in list(Some(value)) {
                        w(format!("OUTCOME\t{}", text(&o)));
                    }
                }
                "diffs" => {
                    if let Json::Object(m) = value {
                        for (name, rows) in m {
                            for r in list(Some(rows)) {
                                let row = list(Some(&r));
                                w(format!(
                                    "DIFF\t{}\t{}\t{}\t{}",
                                    name,
                                    field(row.first()),
                                    field(row.get(1)),
                                    field(row.get(2))
                                ));
                            }
                        }
                    }
                }
                _ => w(format!("{}\t{}", key, field(Some(value)))),
            }
        }
    }
    out
}

fn run_file(
    c: &mut Checker,
    file: &str,
    golden: &str,
    prefix: &str,
    run: fn(&Json, &CmCtx) -> Json,
) {
    let data = read_json(file);
    let corpus = corpus_dir().to_string_lossy().into_owned();
    let x = CmCtx {
        model: SpecModel::from_json(&read_json(&data.str_or("model"))),
        schemas: SpecSchemaResolver::new(
            vec![format!("{}/change_schemas", corpus)],
            Some(corpus.clone()),
        ),
        trees: RefCell::new(HashMap::new()),
    };
    let cases = list(data.get("cases"));
    let mut outcomes = Vec::with_capacity(cases.len());
    for case in &cases {
        let name = format!("{}.{}", prefix, gs(case, "name"));
        let outcome = run(case, &x);
        let got = text(&outcome);
        let want = text(case.get("expect").unwrap_or(&Json::Null));
        c.check(&name, got == want, &format!("got {} want {}", got, want));
        outcomes.push(outcome);
    }
    check_log(
        c,
        prefix,
        golden,
        &change_marks_log(file, &cases, &outcomes),
        "UPDATE_CHANGE_MARKS",
    );
}

/// Replays `release_mark_cases.json` and `change_write_cases.json`.
pub(super) fn test_change_marks(c: &mut Checker) {
    run_file(
        c,
        "release_mark_cases.json",
        "release_marks",
        "releaseMarks",
        run_release_mark_case,
    );
    run_file(
        c,
        "change_write_cases.json",
        "change_write",
        "changeWrite",
        run_change_write_case,
    );
}
