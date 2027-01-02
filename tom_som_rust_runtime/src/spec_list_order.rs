//! `spec_list_order` — the positional numbering of a document's lists, shared
//! by the operations that remove, add or reorder list items
//! ([`derive_fields`](crate::spec_derive_fields::derive_fields),
//! [`backfill`](crate::spec_backfill::backfill)). A port of
//! `tom_som_dart_runtime/lib/src/spec_list_order.dart` (and the TypeScript
//! `spec_list_order.ts`).
//!
//! A document of record is stored positionally: in its YAML a list item is
//! keyed by its section id, and reading it back numbers the items
//! `<list>-1 … <list>-n` in their order (SOM §12). In memory an item keeps the
//! path it was created at, so after items are removed or added the document
//! holds gaps (`…-LST-7` after `-4`), fresh paths (`…-LST-12`) and a sequence
//! counter above the item count, and its YAML no longer reads back as itself.
//! An operation whose result is written ends with [`spec_renumber_lists`], so
//! the result is the document the file holds.
//!
//! Not exported: the operations use it and report its renames.

use std::collections::{BTreeMap, HashMap};

use crate::spec_document::{DocumentJson, ListJson, SpecDocument};
use crate::spec_model::SpecModel;
use crate::spec_reflection::SpecReflection;
use crate::spec_section_id::effective_list_item_section_id;

/// The section id of the list item at `item`: its stored id, else the id its
/// position gives it under its list's `@SectionIdPattern`.
pub(crate) fn spec_item_id(refl: &SpecReflection<'_>, doc: &SpecDocument, item: &str) -> String {
    if let Some(stored) = doc.item_section_id(item) {
        return stored.clone();
    }
    let list = &item[..item.rfind('-').unwrap_or(item.len())];
    let mut pattern = String::new();
    let mut stem = list[list.rfind('/').map_or(0, |s| s + 1)..].to_string();
    if let Some(field) = refl.resolve(list).and_then(|r| r.field) {
        pattern = field.section_id_pattern;
        stem = field.name;
    }
    let position = doc
        .list_items(list)
        .iter()
        .position(|it| it == item)
        .map_or(0, |i| i + 1);
    effective_list_item_section_id(None, &pattern, position, &stem)
}

/// `path` after `renamed` (old item path → new item path): the longest old
/// item path it equals or lies beneath is replaced.
pub(crate) fn spec_renamed_path(renamed: &HashMap<String, String>, path: &str) -> String {
    let mut best: Option<&String> = None;
    for old in renamed.keys() {
        let hit =
            path == old || (path.starts_with(old.as_str()) && path[old.len()..].starts_with('/'));
        if hit && best.is_none_or(|b| old.len() > b.len()) {
            best = Some(old);
        }
    }
    match best {
        Some(b) => format!("{}{}", renamed[b], &path[b.len()..]),
        None => path.to_string(),
    }
}

/// `key` after one list's renames: the item it equals or lies beneath.
fn rename(key: &str, map: &HashMap<String, String>) -> String {
    if map.is_empty() {
        return key.to_string();
    }
    if let Some(hit) = map.get(key) {
        return hit.clone();
    }
    // The item a key lies beneath is one of its prefixes ending at a '/'.
    for (at, _) in key.match_indices('/') {
        if at == 0 {
            continue;
        }
        if let Some(to) = map.get(&key[..at]) {
            return format!("{}{}", to, &key[at..]);
        }
    }
    key.to_string()
}

fn rename_store(
    store: &BTreeMap<String, String>,
    map: &HashMap<String, String>,
) -> BTreeMap<String, String> {
    store
        .iter()
        .map(|(k, v)| (rename(k, map), v.clone()))
        .collect()
}

/// Numbers every list of `doc` positionally — `<list>-1 … <list>-n`, its
/// sequence counter `n` — in one pass over the document's stores, every value
/// beneath an item travelling with it. A list named in `orders` (by its path
/// as `doc` holds it now) takes the order given, which must name each of its
/// items once; an anonymous item whose position changes keeps the id its old
/// position gave it, stored (as `SpecDocument::move_list_item` does). Inner
/// lists go first, so an outer rename carries their new paths.
///
/// Answers every item path that changed, old → new, composed over the
/// nesting; [`spec_renamed_path`] carries any path through it. Empty when
/// `doc` was positional already, and then `doc` is left as it is.
pub(crate) fn spec_renumber_lists(
    model: &SpecModel,
    doc: &mut SpecDocument,
    orders: &HashMap<String, Vec<String>>,
) -> HashMap<String, String> {
    let json: DocumentJson = doc.to_json();
    if json.lists.is_empty() {
        return HashMap::new();
    }

    // Lists already positional, in their order, with an exact counter: nothing.
    let positional = |list: &str, spec: &ListJson| -> bool {
        if let Some(order) = orders.get(list) {
            if order
                .iter()
                .enumerate()
                .any(|(i, o)| spec.items.get(i) != Some(o))
            {
                return false;
            }
        }
        if spec
            .items
            .iter()
            .enumerate()
            .any(|(i, it)| *it != format!("{}-{}", list, i + 1))
        {
            return false;
        }
        spec.seq == spec.items.len() as i64
    };
    let mut keys: Vec<String> = json
        .lists
        .iter()
        .filter(|(k, spec)| !positional(k, spec))
        .map(|(k, _)| k.clone())
        .collect();
    if keys.is_empty() {
        return HashMap::new();
    }

    // The ids an anonymous item must keep when its position changes, read
    // before anything moves.
    let refl = SpecReflection::new(model);
    let mut pins: HashMap<String, String> = HashMap::new();
    for (list, order) in orders {
        let items = doc.list_items(list);
        for (i, item) in order.iter().enumerate() {
            if doc.item_section_id(item).is_some() {
                continue;
            }
            if items.iter().position(|x| x == item) != Some(i) {
                pins.insert(item.clone(), spec_item_id(&refl, doc, item));
            }
        }
    }

    // Inner lists first (deepest path first; the key breaks ties, so the pass
    // is the same in every runtime).
    keys.sort_by(|a, b| {
        b.split('/')
            .count()
            .cmp(&a.split('/').count())
            .then_with(|| a.cmp(b))
    });
    let mut steps: Vec<HashMap<String, String>> = Vec::new();
    let mut current = json.clone();
    for list in &keys {
        let spec = match current.lists.get(list) {
            Some(s) => s.clone(),
            None => continue,
        };
        let order: Vec<String> = orders.get(list).cloned().unwrap_or(spec.items.clone());
        let mut map: HashMap<String, String> = HashMap::new();
        for (i, it) in order.iter().enumerate() {
            let to = format!("{}-{}", list, i + 1);
            if *it != to {
                map.insert(it.clone(), to);
            }
        }
        let mut stored_ids = spec.ids.clone();
        for item in &order {
            if let Some(pin) = pins.get(item) {
                stored_ids
                    .entry(item.clone())
                    .or_insert_with(|| pin.clone());
            }
        }
        let mut next = current.clone();
        if !map.is_empty() {
            next.content = rename_store(&current.content, &map);
            next.headlines = rename_store(&current.headlines, &map);
            next.code_specs = rename_store(&current.code_specs, &map);
            next.units = rename_store(&current.units, &map);
            next.changes = current
                .changes
                .iter()
                .map(|(k, v)| (rename(k, &map), v.clone()))
                .collect();
            next.forms = current
                .forms
                .iter()
                .map(|(k, v)| (rename(k, &map), v.clone()))
                .collect();
        }
        let mut new_lists: BTreeMap<String, ListJson> = BTreeMap::new();
        for (key, value) in &current.lists {
            let other = if key == list {
                ListJson {
                    seq: order.len() as i64,
                    items: order.iter().map(|i| rename(i, &map)).collect(),
                    ids: order
                        .iter()
                        .filter_map(|i| stored_ids.get(i).map(|id| (rename(i, &map), id.clone())))
                        .collect(),
                }
            } else if !map.is_empty() {
                ListJson {
                    seq: value.seq,
                    items: value.items.iter().map(|i| rename(i, &map)).collect(),
                    ids: value
                        .ids
                        .iter()
                        .map(|(k, v)| (rename(k, &map), v.clone()))
                        .collect(),
                }
            } else {
                value.clone()
            };
            new_lists.insert(rename(key, &map), other);
        }
        next.lists = new_lists;
        current = next;
        if !map.is_empty() {
            steps.push(map);
        }
    }
    doc.load_json(&current);

    // Every item path that moved, composed over the steps.
    let mut renamed: HashMap<String, String> = HashMap::new();
    for spec in json.lists.values() {
        for item in &spec.items {
            let mut now = item.clone();
            for step in &steps {
                now = rename(&now, step);
            }
            if now != *item {
                renamed.insert(item.clone(), now);
            }
        }
    }
    renamed
}
