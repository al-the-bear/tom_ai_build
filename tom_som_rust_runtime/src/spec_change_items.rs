//! `spec_change_items` — the change items of a release as the documents name
//! them: `CHI-ITEM-<n>`, an item of the release's change set, or
//! `<version>:CHI-ITEM-<n>`, an item of a release taken in (SOM §11.2
//! `changes`, SOM §11.9.3 *Release change marks*;
//! `tom_specs_release_cycles.md` §RCY-MRK-HDG). A port of the Dart reference
//! `release/spec_change_items.dart`.
//!
//! The grammar is checked by hand (the crate has no regular-expression
//! dependency), exactly as the reference's expressions read it: a release
//! version is `major.minor.patch` without leading zeros, with an optional
//! pre-release part `-[0-9A-Za-z.-]+` and build part `+[0-9A-Za-z.-]+`.

use std::collections::HashSet;

/// A number of a release version at `b[i..]`: `0` or `[1-9][0-9]*`; the index
/// after it, `None` when there is none.
fn version_number(b: &[u8], i: usize) -> Option<usize> {
    match b.get(i) {
        Some(b'0') => Some(i + 1),
        Some(c) if c.is_ascii_digit() => {
            let mut j = i + 1;
            while j < b.len() && b[j].is_ascii_digit() {
                j += 1;
            }
            Some(j)
        }
        _ => None,
    }
}

fn is_version_part_char(c: u8) -> bool {
    c.is_ascii_alphanumeric() || c == b'.' || c == b'-'
}

/// Whether `version` is a release version, whole: `major.minor.patch`, with
/// an optional pre-release and build part (`1.4.1`, `2.0.0-rc.1`).
pub fn is_release_version(version: &str) -> bool {
    let b = version.as_bytes();
    let mut i = 0;
    for k in 0..3 {
        i = match version_number(b, i) {
            Some(j) => j,
            None => return false,
        };
        if k < 2 {
            if b.get(i) != Some(&b'.') {
                return false;
            }
            i += 1;
        }
    }
    for sigil in *b"-+" {
        if b.get(i) == Some(&sigil) {
            let start = i + 1;
            let mut j = start;
            while j < b.len() && is_version_part_char(b[j]) {
                j += 1;
            }
            if j == start {
                return false;
            }
            i = j;
        }
    }
    i == b.len()
}

/// Whether `id` is an item of the change set, `CHI-ITEM-<n>` (`n` from 1, no
/// leading zero).
pub fn is_change_item_id(id: &str) -> bool {
    match id.strip_prefix("CHI-ITEM-") {
        Some(n) => {
            let b = n.as_bytes();
            !b.is_empty() && b[0] != b'0' && b.iter().all(|c| c.is_ascii_digit())
        }
        None => false,
    }
}

/// Whether `text` names a change item, `CHI-ITEM-<n>` or the qualified
/// `<version>:CHI-ITEM-<n>`.
pub fn is_change_item(text: &str) -> bool {
    parse_change_item(text).is_some()
}

/// A change item split: its `version` (`""` unqualified) and its `id`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecChangeItemName {
    pub version: String,
    pub id: String,
}

/// Splits `text` into its version and id; `None` when `text` names no change
/// item.
pub fn parse_change_item(text: &str) -> Option<SpecChangeItemName> {
    match text.find(':') {
        Some(colon) => {
            let (version, id) = (&text[..colon], &text[colon + 1..]);
            if is_release_version(version) && is_change_item_id(id) {
                Some(SpecChangeItemName {
                    version: version.to_string(),
                    id: id.to_string(),
                })
            } else {
                None
            }
        }
        None if is_change_item_id(text) => Some(SpecChangeItemName {
            version: String::new(),
            id: text.to_string(),
        }),
        None => None,
    }
}

/// Why `items` — a heading's change ids, as written — are not a list of
/// distinct change items (SOM §11.9.5 `changesMalformed`), or `""` when they
/// are. The first problem in item order is named: an empty item, an item
/// holding a space, an item of neither form, an item named twice.
pub fn changes_problem(items: &[String]) -> String {
    let mut seen: HashSet<&str> = HashSet::new();
    for (i, item) in items.iter().enumerate() {
        let n = i + 1;
        if item.is_empty() {
            return format!("item {} is empty", n);
        }
        if item.contains([' ', '\t']) {
            return format!("item {} (\"{}\") holds a space", n, item);
        }
        if !is_change_item(item) {
            return format!(
                "item {} (\"{}\") is neither CHI-ITEM-<n> nor <version>:CHI-ITEM-<n>",
                n, item
            );
        }
        if !seen.insert(item) {
            return format!("item {} (\"{}\") is named twice", n, item);
        }
    }
    String::new()
}
