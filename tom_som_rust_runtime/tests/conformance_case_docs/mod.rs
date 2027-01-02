//! The documents of the release tools' case files (the Dart reference's
//! `loadCaseDocument` in `round_end_case_runner.dart` and its
//! `ChangeMarksContext`): the model a case file names, the schemas of its
//! `schemas` folder, and a case document `{name, file, edits}` — `file` null
//! for an empty start — with its edits applied, plain or as release change
//! marks.

use std::cell::RefCell;
use std::rc::Rc;

use super::conformance_log::{get, gi, gs, list, str_list};
use super::*;

use tom_som_rust_runtime::{SpecChangeContext, SpecChangeWriter, SpecSchemaResolver};

/// The change time the marked edits record.
pub(super) const CASE_AT: &str = "2027-03-01T10:00+01:00";

/// The model and schemas a case file names, with its meta trees.
pub(super) struct CaseCtx {
    pub(super) model: SpecModel,
    pub(super) schemas: SpecSchemaResolver,
    trees: RefCell<HashMap<String, Rc<SomMetaTree>>>,
}

impl CaseCtx {
    /// The context of the case file `data`: its `model`, the schemas of its
    /// `schemas` folder (default `change_schemas`).
    pub(super) fn of(data: &Json) -> CaseCtx {
        let corpus = corpus_dir().to_string_lossy().into_owned();
        let dir = match data.str_or("schemas") {
            d if d.is_empty() => "change_schemas".to_string(),
            d => d,
        };
        CaseCtx {
            model: SpecModel::from_json(&read_json(&data.str_or("model"))),
            schemas: SpecSchemaResolver::new(vec![format!("{}/{}", corpus, dir)], Some(corpus)),
            trees: RefCell::new(HashMap::new()),
        }
    }

    /// The meta tree of `root_type`.
    pub(super) fn tree(&self, root_type: &str) -> Rc<SomMetaTree> {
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

    /// The root type of the YAML `text`.
    pub(super) fn root_of(&self, text: &str) -> String {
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

    /// The document of the corpus file `file` (embedded binding off).
    pub(super) fn load(&self, file: &str) -> SpecDocument {
        let text = read_corpus(file);
        let mut doc = SpecDocument::from_yaml(&text, &self.tree(&self.root_of(&text)))
            .unwrap_or_else(|e| panic!("{}: {:?}", file, e));
        doc.set_embedded_binding(None);
        doc
    }

    /// The root type of the document `doc`: the first root it holds values
    /// under.
    #[allow(dead_code)]
    pub(super) fn root_type_of(&self, doc: &SpecDocument) -> String {
        self.model
            .roots
            .iter()
            .find(|r| {
                doc.has_values_under(if r.section_id.is_empty() {
                    &r.type_
                } else {
                    &r.section_id
                })
            })
            .map(|r| r.type_.clone())
            .unwrap_or_else(|| panic!("a document of no root"))
    }

    /// `doc` as YAML.
    #[allow(dead_code)]
    pub(super) fn yaml(&self, doc: &SpecDocument) -> String {
        encode_yaml(doc, &self.tree(&self.root_type_of(doc)), "")
            .unwrap_or_else(|e| panic!("encode: {:?}", e))
    }
}

fn writer<'x>(x: &'x CaseCtx, e: &Json) -> SpecChangeWriter<'x> {
    let items = match get(Some(e), "items") {
        Some(Json::Array(_)) => str_list(get(Some(e), "items")),
        _ => vec!["CHI-ITEM-3".to_string()],
    };
    SpecChangeWriter::new(
        SpecChangeContext {
            change_items: items,
            author: "alice".into(),
            at: CASE_AT.into(),
        },
        Some(&x.model),
        Some(&x.schemas),
        None,
    )
    .unwrap_or_else(|e| panic!("writer: {:?}", e))
}

fn section_id(e: &Json) -> Option<String> {
    get(Some(e), "sectionId")
        .and_then(|v| v.as_str())
        .map(str::to_string)
}

/// The case document `d` (`{name, file, edits}`), as `loadCaseDocument`
/// builds it.
pub(super) fn load_case_document(x: &CaseCtx, d: &Json) -> SpecDocument {
    let mut doc = match get(Some(d), "file").and_then(|f| f.as_str()) {
        None => SpecDocument::new(),
        Some(file) => x.load(file),
    };
    for e in list(get(Some(d), "edits")) {
        apply_case_edit(x, &mut doc, &e);
    }
    doc
}

/// The edit `e` of a case document applied to `doc`.
pub(super) fn apply_case_edit(x: &CaseCtx, doc: &mut SpecDocument, e: &Json) {
    let p = gs(e, "path");
    let v = gs(e, "value");
    let value = get(Some(e), "value").cloned().unwrap_or(Json::Null);
    match gs(e, "op").as_str() {
        "content" => doc.set_content(&p, &v),
        "formField" => doc.set_form_field(&p, &gs(e, "field"), &v),
        "headline" => doc.set_headline(&p, &v),
        "codeSpec" => doc.set_code_spec(&p, &v),
        "units" => doc.set_units(&p, &v),
        "changes" => doc.set_changes(&p, &str_list(get(Some(e), "value"))),
        "embedded" => doc
            .set_embedded(&p, &value, &x.model, Some(&x.schemas))
            .unwrap_or_else(|x| panic!("embedded {}: {}", p, x.message)),
        "addItem" => {
            match section_id(e) {
                Some(id) => doc
                    .add_list_item_with_section_id(&p, &id)
                    .unwrap_or_else(|x| panic!("addItem {}: {}", p, x)),
                None => doc.add_list_item(&p),
            };
        }
        "removeItem" => {
            doc.remove_list_item(&p);
        }
        "moveItem" => {
            doc.move_list_item(&x.model, &p, gi(e, "toIndex"), None)
                .unwrap_or_else(|x| panic!("moveItem {}: {}", p, x));
        }
        "itemId" => doc
            .set_item_section_id(&p, &gs(e, "sectionId"))
            .unwrap_or_else(|x| panic!("itemId {}: {}", p, x)),
        "clear" => doc.remove_values_under(&p),
        "markContent" => {
            writer(x, e)
                .set_content(doc, &p, &v)
                .unwrap_or_else(|x| panic!("markContent {}: {:?}", p, x));
        }
        "markFormField" => {
            writer(x, e)
                .set_form_field(doc, &p, &gs(e, "field"), &v)
                .unwrap_or_else(|x| panic!("markFormField {}: {:?}", p, x));
        }
        "markHeadline" => {
            writer(x, e)
                .set_headline(doc, &p, &v)
                .unwrap_or_else(|x| panic!("markHeadline {}: {:?}", p, x));
        }
        "markAddItem" => {
            writer(x, e)
                .add_list_item(doc, &p, section_id(e).as_deref())
                .unwrap_or_else(|x| panic!("markAddItem {}: {:?}", p, x));
        }
        "markRemoveItem" => {
            writer(x, e).remove_list_item(doc, &p);
        }
        "markMoveItem" => {
            writer(x, e)
                .move_list_item(doc, &x.model, &p, gi(e, "toIndex"), None)
                .unwrap_or_else(|x| panic!("markMoveItem {}: {:?}", p, x));
        }
        "markItemId" => writer(x, e)
            .set_item_section_id(doc, &p, &gs(e, "sectionId"))
            .unwrap_or_else(|x| panic!("markItemId {}: {:?}", p, x)),
        "markEmbedded" => writer(x, e)
            .set_embedded(doc, &p, &value)
            .unwrap_or_else(|x| panic!("markEmbedded {}: {:?}", p, x)),
        op => panic!("unknown edit {}", op),
    }
}

/// The case documents of the list `v` (`[{name, file, edits}]`), each named.
pub(super) fn case_documents(x: &CaseCtx, v: Option<&Json>) -> Vec<(String, SpecDocument)> {
    list(v)
        .iter()
        .map(|d| (gs(d, "name"), load_case_document(x, d)))
        .collect()
}
