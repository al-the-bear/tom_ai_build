//! The other names a reference may give an entry (`tom_specs_model_rules.md`
//! §6.2, rule 8) — a port of `spec_reference_aliases.dart`: a reference to a
//! `<X>.@sectionId` registry resolves to an entry named by its section id, by
//! the number its headline starts with (`UC-01` for the entry headed
//! `UC-01 — Create a tenant`), or by its whole headline
//! (`Platform administrator`), when exactly one entry of the field's registries
//! carries that name.

use std::collections::{BTreeMap, BTreeSet};

/// The number an entry's headline starts with — letters, a hyphen and digits,
/// then a space or the end (`FR-74 — Item sharing` → `FR-74`) — or `None`.
///
/// The pattern `^\s*([A-Za-z][A-Za-z0-9]*-[0-9]+)(?=\s|$)`, matched by hand
/// (the crate has no dependencies): neither run can backtrack into a match,
/// since `-` ends the first and a whitespace or the end must follow the second.
pub(crate) fn spec_headline_number(headline: &str) -> Option<&str> {
    let text = headline.trim_start();
    let bytes = text.as_bytes();
    if !bytes.first().is_some_and(|b| b.is_ascii_alphabetic()) {
        return None;
    }
    let mut i = 1;
    while i < bytes.len() && bytes[i].is_ascii_alphanumeric() {
        i += 1;
    }
    if bytes.get(i) != Some(&b'-') {
        return None;
    }
    i += 1;
    let digits = i;
    while i < bytes.len() && bytes[i].is_ascii_digit() {
        i += 1;
    }
    if i == digits {
        return None;
    }
    match text[i..].chars().next() {
        None => Some(&text[..i]),
        Some(c) if c.is_whitespace() => Some(&text[..i]),
        _ => None,
    }
}

/// The aliases of the entries `headlines` (entry id → its headline): each
/// headline number and each whole headline (trimmed) that exactly one entry
/// carries, mapped to that entry's id. A name that is itself an entry's id, or
/// that two entries carry, names no entry by alias.
pub(crate) fn spec_reference_aliases(
    headlines: &BTreeMap<String, String>,
) -> BTreeMap<String, String> {
    let mut owners: BTreeMap<String, BTreeSet<String>> = BTreeMap::new();
    for (id, headline) in headlines {
        let text = headline.trim();
        if text.is_empty() {
            continue;
        }
        owners
            .entry(text.to_string())
            .or_default()
            .insert(id.clone());
        if let Some(number) = spec_headline_number(text) {
            if number != text {
                owners
                    .entry(number.to_string())
                    .or_default()
                    .insert(id.clone());
            }
        }
    }
    owners
        .into_iter()
        .filter(|(name, ids)| ids.len() == 1 && !headlines.contains_key(name))
        .filter_map(|(name, ids)| ids.into_iter().next().map(|id| (name, id)))
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn headline_number() {
        assert_eq!(spec_headline_number("FR-74 — Item sharing"), Some("FR-74"));
        assert_eq!(spec_headline_number("  UC-01"), Some("UC-01"));
        assert_eq!(spec_headline_number("FR-74a sharing"), None);
        assert_eq!(spec_headline_number("1A-2 x"), None);
        assert_eq!(spec_headline_number("Platform administrator"), None);
    }

    #[test]
    fn aliases_unique_only() {
        let mut h = BTreeMap::new();
        h.insert("A-1".to_string(), "UC-01 — Create".to_string());
        h.insert("A-2".to_string(), "Shared".to_string());
        h.insert("A-3".to_string(), "Shared".to_string());
        h.insert("A-4".to_string(), "A-1".to_string());
        let a = spec_reference_aliases(&h);
        assert_eq!(a.get("UC-01").map(String::as_str), Some("A-1"));
        assert_eq!(a.get("UC-01 — Create").map(String::as_str), Some("A-1"));
        assert!(!a.contains_key("Shared"));
        assert!(!a.contains_key("A-1"));
    }
}
