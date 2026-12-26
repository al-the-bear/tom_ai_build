//! `spec_value_markdown` — the canonical form of Markdown inside a value (SOM
//! §11.3, *Markdown inside a value*), a port of the Dart runtime's
//! `spec_value_markdown.dart`.
//!
//! [`spec_normalize_value_markdown`] writes a value's Markdown in the form the
//! workspace's Markdown lint accepts, without changing what it says: compact
//! tables, `*` emphasis, same-document references as `[ID]`, bold lines as
//! lead-ins, `{name}` placeholders, autolinked URLs, single blank lines and
//! two-space list nesting. Fenced code, code spans, blockquotes (which hold
//! the review notation's comment, question and conflict blocks), the inline
//! review marks and their tokens, the reading notation's fences, attributes
//! and citation shapes, and the divs the codec writes (`refs`, `records`,
//! `rejected`) pass through as written. The result is a fixed point:
//! normalizing it again changes nothing.
//!
//! The reference's regular expressions are hand-written scanners here (the
//! crate has no regex engine), each matching what the reference's expression
//! matches. White space is the reference's: `\s` is ECMAScript white space
//! (`js_space`), `trim()` Dart's (`trim_space`). `\p{L}` is
//! [`char::is_alphabetic`] without the marks and symbols of the
//! Other_Alphabetic property (`NON_LETTER_ALPHABETIC`), `\p{N}`
//! [`char::is_numeric`].

use crate::spec_document::SpecDocument;
use crate::spec_markdown_table::spec_markdown_table_row;
use crate::spec_model::SpecField;
use crate::spec_model::SpecModel;
use crate::spec_reflection::{
    SpecReflection, SPEC_NODE_KIND_ENUM_VALUE, SPEC_NODE_KIND_FORM,
    SPEC_NODE_KIND_LIST_ITEM_SCALAR, SPEC_NODE_KIND_SCALAR,
};

/// `text` in the canonical form of value Markdown (SOM §11.3).
///
/// ```
/// use tom_som_rust_runtime::spec_normalize_value_markdown;
/// assert_eq!(
///     spec_normalize_value_markdown("_Extrapolated — see x_notes.md._"),
///     "*Extrapolated — see x_notes.md.*"
/// );
/// ```
pub fn spec_normalize_value_markdown(text: &str) -> String {
    let lines: Vec<String> = text.split('\n').map(str::to_string).collect();
    let kinds = classify(&lines);
    let inline = normalize_inline(&lines, &kinds);
    normalize_blocks(inline, &kinds).join("\n")
}

/// Whether the value at `path` (a form's `field`, when given) holds Markdown
/// the canonical form applies to (SOM §11.3, *Markdown inside a value*): a
/// content leaf that is no embedded member (rule 7), or a form field of type
/// `String` that is no `code`, `url`, enum or reference field. A headline (the
/// reserved field `@headline`), a typed scalar and a path `reflection` does
/// not resolve are not.
pub fn spec_value_is_markdown(
    reflection: &SpecReflection,
    path: &str,
    field: Option<&str>,
) -> bool {
    if field == Some("@headline") {
        return false;
    }
    let Some(r) = reflection.resolve(path) else {
        return false;
    };
    let Some(field) = field else {
        return r.kind != SPEC_NODE_KIND_SCALAR
            && r.kind != SPEC_NODE_KIND_ENUM_VALUE
            && r.kind != SPEC_NODE_KIND_LIST_ITEM_SCALAR
            && !is_embedded(r.field.as_ref());
    };
    if r.kind != SPEC_NODE_KIND_FORM {
        return false;
    }
    let Some(f) = r
        .field
        .as_ref()
        .and_then(|sf| sf.form_fields.iter().find(|f| f.name == field))
    else {
        return false;
    };
    !f.code
        && !f.url
        && f.enum_values.is_empty()
        && f.refers_to.is_empty()
        && f.type_.replace('?', "") == "String"
}

/// Whether the value at `path` / `field` is a URL field (`Field.url`): stored
/// bare and never normalized as Markdown (SOM §11.3); [`spec_url_autolink`]
/// writes it, [`spec_normalize_url_value`] reads it.
pub fn spec_value_is_url(reflection: &SpecReflection, path: &str, field: &str) -> bool {
    let Some(r) = reflection.resolve(path) else {
        return false;
    };
    if r.kind != SPEC_NODE_KIND_FORM {
        return false;
    }
    r.field
        .as_ref()
        .and_then(|sf| sf.form_fields.iter().find(|f| f.name == field))
        .is_some_and(|f| f.url)
}

/// The scheme prefix of an absolute URL (`http`, `https`, `ftp`) at the start
/// of `s`: its length, or `None`.
fn url_scheme(s: &str) -> Option<usize> {
    ["https://", "http://", "ftp://"]
        .iter()
        .find(|p| s.starts_with(*p))
        .map(|p| p.len())
}

/// `^(?:https?|ftp)://[^\s<>`…{}]+$`: one absolute URL and nothing else.
fn one_url(value: &str) -> bool {
    let Some(k) = url_scheme(value) else {
        return false;
    };
    let rest = &value[k..];
    !rest.is_empty()
        && rest
            .chars()
            .all(|c| !js_space(c) && !matches!(c, '<' | '>' | '`' | '…' | '{' | '}'))
}

/// `^<((?:https?|ftp)://[^\s<>`]+)>$`: one absolute URL as an autolink; the
/// URL, or `None`.
fn one_autolink(value: &str) -> Option<&str> {
    let inner = value.strip_prefix('<')?.strip_suffix('>')?;
    let k = url_scheme(inner)?;
    let rest = &inner[k..];
    (!rest.is_empty()
        && rest
            .chars()
            .all(|c| !js_space(c) && !matches!(c, '<' | '>' | '`')))
    .then_some(inner)
}

/// A URL field's value as a rendition writes it (SOM §11.4): a value that is
/// one absolute URL as the autolink `<url>`, any other value as it is.
///
/// ```
/// use tom_som_rust_runtime::spec_url_autolink;
/// assert_eq!(spec_url_autolink("https://example.org/a"), "<https://example.org/a>");
/// assert_eq!(spec_url_autolink("see https://example.org"), "see https://example.org");
/// ```
pub fn spec_url_autolink(value: &str) -> String {
    if one_url(value) {
        format!("<{}>", value)
    } else {
        value.to_string()
    }
}

/// A URL field's value in its stored form (SOM §11.3): an autolink `<url>`
/// that is the whole value is read as the bare URL; any other value stays as
/// it is. A fixed point, and the inverse of [`spec_url_autolink`].
///
/// ```
/// use tom_som_rust_runtime::spec_normalize_url_value;
/// assert_eq!(spec_normalize_url_value(" <https://example.org/a> "), "https://example.org/a");
/// ```
pub fn spec_normalize_url_value(value: &str) -> String {
    match one_autolink(trim(value)) {
        Some(url) => url.to_string(),
        None => value.to_string(),
    }
}

/// The canonical form of the value at `path` / `field`: a Markdown value
/// ([`spec_value_is_markdown`]) normalized, a URL field's value
/// ([`spec_value_is_url`]) in its stored form, any other value as it is.
pub fn spec_canonical_value(
    reflection: &SpecReflection,
    path: &str,
    field: Option<&str>,
    value: &str,
) -> String {
    if spec_value_is_markdown(reflection, path, field) {
        return spec_normalize_value_markdown(value);
    }
    if let Some(field) = field {
        if spec_value_is_url(reflection, path, field) {
            return spec_normalize_url_value(value);
        }
    }
    value.to_string()
}

/// A copy of `doc` with every Markdown value ([`spec_value_is_markdown`]) in
/// its canonical form and every URL field's value ([`spec_value_is_url`]) in
/// its stored form: what reading the document's rendition stages (SOM
/// §11.7), so `parse(export_root(doc))` equals it.
pub fn spec_canonical_values(model: &SpecModel, doc: &SpecDocument) -> SpecDocument {
    let mut out = SpecDocument::new();
    out.load_json(&doc.to_json());
    let reflection = SpecReflection::new(model);
    for path in out.content_paths() {
        if !spec_value_is_markdown(&reflection, &path, None) {
            continue;
        }
        let v = out.content(&path).cloned().unwrap_or_default();
        let c = spec_normalize_value_markdown(&v);
        if c != v {
            out.set_content(&path, &c);
        }
    }
    for path in out.form_paths() {
        for field in out.form_field_names(&path) {
            let v = out.form_field(&path, &field).cloned().unwrap_or_default();
            let c = spec_canonical_value(&reflection, &path, Some(&field), &v);
            if c != v {
                out.set_form_field(&path, &field, &c);
            }
        }
    }
    out
}

/// Whether `field` is a model member annotated `@ContentType('Embedded', …)`
/// (SOM §11.3 rule 7).
pub(crate) fn is_embedded(field: Option<&SpecField>) -> bool {
    let Some(field) = field else {
        return false;
    };
    if !field.content_type.is_empty() {
        return field.content_type == "Embedded";
    }
    field
        .annotation("ContentType")
        .and_then(|a| a.argument("type"))
        .and_then(|t| t.as_str())
        == Some("Embedded")
}

/// `markdown` (a rendition) with every bare same-document reference `[ID]` in
/// its prose written as a link to the heading's anchor (SOM §11.3, *Markdown
/// inside a value*): `[ID](#ID)`, or `[ID](#A/B/ID)` for the one qualified
/// anchor ending in `/ID`; `anchor_of` answers the anchor, `None` for none,
/// and the reference then stays `[ID]`. What the normalizer never touches is
/// left as written, so the parser's normalization reads every link written
/// here back as `[ID]`.
pub fn spec_link_value_references(
    markdown: &str,
    anchor_of: impl Fn(&str) -> Option<String>,
) -> String {
    let lines: Vec<String> = markdown.split('\n').map(str::to_string).collect();
    let kinds = classify(&lines);
    let mut out: Vec<String> = Vec::new();
    let mut i = 0;
    while i < lines.len() {
        if kinds[i] != Line::Prose {
            out.push(lines[i].clone());
            i += 1;
            continue;
        }
        let mut j = i;
        while j < lines.len() && kinds[j] == Line::Prose {
            j += 1;
        }
        let text = lines[i..j].join("\n");
        out.push(if text.contains('[') {
            link_references(&text, &anchor_of)
        } else {
            text
        });
        i = j;
    }
    out.join("\n")
}

fn link_references(text: &str, anchor_of: &impl Fn(&str) -> Option<String>) -> String {
    let mut m = Masks::default();
    let s = mask_literals(text, &mut m);
    let s = replace_all(&s, bare_reference, |whole, g| match anchor_of(&g[0]) {
        Some(anchor) => format!("[{}](#{})", g[0], anchor),
        None => whole.to_string(),
    });
    m.restore(&s)
}

/// `text` with what the normalizer never touches inline masked: code spans,
/// escapes, review marks and tokens, citation shapes, span attributes, link
/// destinations, autolinks and allowed HTML.
fn mask_literals(text: &str, m: &mut Masks) -> String {
    let mut s = mask_code_spans(text, m);
    s = m.mask_all(&s, escape);
    for re in REVIEW_MARKS {
        s = m.mask_all(&s, re);
    }
    s = m.mask_all(&s, citation);
    s = m.mask_all(&s, span_attributes);
    s = m.mask_all(&s, link_destination);
    s = m.mask_all(&s, autolink);
    m.mask_all(&s, allowed_html)
}

// ---------------------------------------------------------------------------
// Character classes of the reference.
// ---------------------------------------------------------------------------

/// ECMAScript's `\s` (the reference's regular expressions).
fn js_space(c: char) -> bool {
    matches!(c,
        '\u{9}'..='\u{D}' | ' ' | '\u{A0}' | '\u{1680}' | '\u{2000}'..='\u{200A}'
        | '\u{2028}' | '\u{2029}' | '\u{202F}' | '\u{205F}' | '\u{3000}' | '\u{FEFF}')
}

/// Dart's `String.trim` white space.
fn trim_space(c: char) -> bool {
    js_space(c) || c == '\u{85}'
}

fn trim(s: &str) -> &str {
    s.trim_matches(trim_space)
}

/// `\p{L}` or `\p{N}`: a letter is an alphabetic character that is no
/// number and no mark or symbol of the Other_Alphabetic property.
fn letter_or_number(c: char) -> bool {
    c.is_numeric()
        || (c.is_alphabetic()
            && NON_LETTER_ALPHABETIC
                .binary_search_by(|&(lo, hi)| {
                    if hi < c {
                        std::cmp::Ordering::Less
                    } else if lo > c {
                        std::cmp::Ordering::Greater
                    } else {
                        std::cmp::Ordering::Equal
                    }
                })
                .is_err())
}

/// The alphabetic characters (Unicode's Alphabetic property, what
/// [`char::is_alphabetic`] answers) that are no letter and no number: the
/// marks (Mn, Mc) and symbols (So) of the Other_Alphabetic property, as
/// ranges in order (Unicode 14; characters assigned later count as letters).
const NON_LETTER_ALPHABETIC: [(char, char); 234] = [
    ('\u{345}', '\u{345}'),
    ('\u{363}', '\u{36F}'),
    ('\u{5B0}', '\u{5BD}'),
    ('\u{5BF}', '\u{5BF}'),
    ('\u{5C1}', '\u{5C2}'),
    ('\u{5C4}', '\u{5C5}'),
    ('\u{5C7}', '\u{5C7}'),
    ('\u{610}', '\u{61A}'),
    ('\u{64B}', '\u{657}'),
    ('\u{659}', '\u{65F}'),
    ('\u{670}', '\u{670}'),
    ('\u{6D6}', '\u{6DC}'),
    ('\u{6E1}', '\u{6E4}'),
    ('\u{6E7}', '\u{6E8}'),
    ('\u{6ED}', '\u{6ED}'),
    ('\u{711}', '\u{711}'),
    ('\u{730}', '\u{73F}'),
    ('\u{7A6}', '\u{7B0}'),
    ('\u{816}', '\u{817}'),
    ('\u{81B}', '\u{823}'),
    ('\u{825}', '\u{827}'),
    ('\u{829}', '\u{82C}'),
    ('\u{8D4}', '\u{8DF}'),
    ('\u{8E3}', '\u{8E9}'),
    ('\u{8F0}', '\u{903}'),
    ('\u{93A}', '\u{93B}'),
    ('\u{93E}', '\u{94C}'),
    ('\u{94E}', '\u{94F}'),
    ('\u{955}', '\u{957}'),
    ('\u{962}', '\u{963}'),
    ('\u{981}', '\u{983}'),
    ('\u{9BE}', '\u{9C4}'),
    ('\u{9C7}', '\u{9C8}'),
    ('\u{9CB}', '\u{9CC}'),
    ('\u{9D7}', '\u{9D7}'),
    ('\u{9E2}', '\u{9E3}'),
    ('\u{A01}', '\u{A03}'),
    ('\u{A3E}', '\u{A42}'),
    ('\u{A47}', '\u{A48}'),
    ('\u{A4B}', '\u{A4C}'),
    ('\u{A51}', '\u{A51}'),
    ('\u{A70}', '\u{A71}'),
    ('\u{A75}', '\u{A75}'),
    ('\u{A81}', '\u{A83}'),
    ('\u{ABE}', '\u{AC5}'),
    ('\u{AC7}', '\u{AC9}'),
    ('\u{ACB}', '\u{ACC}'),
    ('\u{AE2}', '\u{AE3}'),
    ('\u{AFA}', '\u{AFC}'),
    ('\u{B01}', '\u{B03}'),
    ('\u{B3E}', '\u{B44}'),
    ('\u{B47}', '\u{B48}'),
    ('\u{B4B}', '\u{B4C}'),
    ('\u{B56}', '\u{B57}'),
    ('\u{B62}', '\u{B63}'),
    ('\u{B82}', '\u{B82}'),
    ('\u{BBE}', '\u{BC2}'),
    ('\u{BC6}', '\u{BC8}'),
    ('\u{BCA}', '\u{BCC}'),
    ('\u{BD7}', '\u{BD7}'),
    ('\u{C00}', '\u{C04}'),
    ('\u{C3E}', '\u{C44}'),
    ('\u{C46}', '\u{C48}'),
    ('\u{C4A}', '\u{C4C}'),
    ('\u{C55}', '\u{C56}'),
    ('\u{C62}', '\u{C63}'),
    ('\u{C81}', '\u{C83}'),
    ('\u{CBE}', '\u{CC4}'),
    ('\u{CC6}', '\u{CC8}'),
    ('\u{CCA}', '\u{CCC}'),
    ('\u{CD5}', '\u{CD6}'),
    ('\u{CE2}', '\u{CE3}'),
    ('\u{D00}', '\u{D03}'),
    ('\u{D3E}', '\u{D44}'),
    ('\u{D46}', '\u{D48}'),
    ('\u{D4A}', '\u{D4C}'),
    ('\u{D57}', '\u{D57}'),
    ('\u{D62}', '\u{D63}'),
    ('\u{D81}', '\u{D83}'),
    ('\u{DCF}', '\u{DD4}'),
    ('\u{DD6}', '\u{DD6}'),
    ('\u{DD8}', '\u{DDF}'),
    ('\u{DF2}', '\u{DF3}'),
    ('\u{E31}', '\u{E31}'),
    ('\u{E34}', '\u{E3A}'),
    ('\u{E4D}', '\u{E4D}'),
    ('\u{EB1}', '\u{EB1}'),
    ('\u{EB4}', '\u{EB9}'),
    ('\u{EBB}', '\u{EBC}'),
    ('\u{ECD}', '\u{ECD}'),
    ('\u{F71}', '\u{F83}'),
    ('\u{F8D}', '\u{F97}'),
    ('\u{F99}', '\u{FBC}'),
    ('\u{102B}', '\u{1036}'),
    ('\u{1038}', '\u{1038}'),
    ('\u{103B}', '\u{103E}'),
    ('\u{1056}', '\u{1059}'),
    ('\u{105E}', '\u{1060}'),
    ('\u{1062}', '\u{1064}'),
    ('\u{1067}', '\u{106D}'),
    ('\u{1071}', '\u{1074}'),
    ('\u{1082}', '\u{108D}'),
    ('\u{108F}', '\u{108F}'),
    ('\u{109A}', '\u{109D}'),
    ('\u{1712}', '\u{1713}'),
    ('\u{1732}', '\u{1733}'),
    ('\u{1752}', '\u{1753}'),
    ('\u{1772}', '\u{1773}'),
    ('\u{17B6}', '\u{17C8}'),
    ('\u{1885}', '\u{1886}'),
    ('\u{18A9}', '\u{18A9}'),
    ('\u{1920}', '\u{192B}'),
    ('\u{1930}', '\u{1938}'),
    ('\u{1A17}', '\u{1A1B}'),
    ('\u{1A55}', '\u{1A5E}'),
    ('\u{1A61}', '\u{1A74}'),
    ('\u{1ABF}', '\u{1AC0}'),
    ('\u{1ACC}', '\u{1ACE}'),
    ('\u{1B00}', '\u{1B04}'),
    ('\u{1B35}', '\u{1B43}'),
    ('\u{1B80}', '\u{1B82}'),
    ('\u{1BA1}', '\u{1BA9}'),
    ('\u{1BAC}', '\u{1BAD}'),
    ('\u{1BE7}', '\u{1BF1}'),
    ('\u{1C24}', '\u{1C36}'),
    ('\u{1DD3}', '\u{1DF4}'),
    ('\u{24B6}', '\u{24E9}'),
    ('\u{2DE0}', '\u{2DFF}'),
    ('\u{A674}', '\u{A67B}'),
    ('\u{A69E}', '\u{A69F}'),
    ('\u{A802}', '\u{A802}'),
    ('\u{A80B}', '\u{A80B}'),
    ('\u{A823}', '\u{A827}'),
    ('\u{A880}', '\u{A881}'),
    ('\u{A8B4}', '\u{A8C3}'),
    ('\u{A8C5}', '\u{A8C5}'),
    ('\u{A8FF}', '\u{A8FF}'),
    ('\u{A926}', '\u{A92A}'),
    ('\u{A947}', '\u{A952}'),
    ('\u{A980}', '\u{A983}'),
    ('\u{A9B4}', '\u{A9BF}'),
    ('\u{A9E5}', '\u{A9E5}'),
    ('\u{AA29}', '\u{AA36}'),
    ('\u{AA43}', '\u{AA43}'),
    ('\u{AA4C}', '\u{AA4D}'),
    ('\u{AA7B}', '\u{AA7D}'),
    ('\u{AAB0}', '\u{AAB0}'),
    ('\u{AAB2}', '\u{AAB4}'),
    ('\u{AAB7}', '\u{AAB8}'),
    ('\u{AABE}', '\u{AABE}'),
    ('\u{AAEB}', '\u{AAEF}'),
    ('\u{AAF5}', '\u{AAF5}'),
    ('\u{ABE3}', '\u{ABEA}'),
    ('\u{FB1E}', '\u{FB1E}'),
    ('\u{10376}', '\u{1037A}'),
    ('\u{10A01}', '\u{10A03}'),
    ('\u{10A05}', '\u{10A06}'),
    ('\u{10A0C}', '\u{10A0F}'),
    ('\u{10D24}', '\u{10D27}'),
    ('\u{10EAB}', '\u{10EAC}'),
    ('\u{11000}', '\u{11002}'),
    ('\u{11038}', '\u{11045}'),
    ('\u{11073}', '\u{11074}'),
    ('\u{11080}', '\u{11082}'),
    ('\u{110B0}', '\u{110B8}'),
    ('\u{110C2}', '\u{110C2}'),
    ('\u{11100}', '\u{11102}'),
    ('\u{11127}', '\u{11132}'),
    ('\u{11145}', '\u{11146}'),
    ('\u{11180}', '\u{11182}'),
    ('\u{111B3}', '\u{111BF}'),
    ('\u{111CE}', '\u{111CF}'),
    ('\u{1122C}', '\u{11234}'),
    ('\u{11237}', '\u{11237}'),
    ('\u{1123E}', '\u{1123E}'),
    ('\u{112DF}', '\u{112E8}'),
    ('\u{11300}', '\u{11303}'),
    ('\u{1133E}', '\u{11344}'),
    ('\u{11347}', '\u{11348}'),
    ('\u{1134B}', '\u{1134C}'),
    ('\u{11357}', '\u{11357}'),
    ('\u{11362}', '\u{11363}'),
    ('\u{11435}', '\u{11441}'),
    ('\u{11443}', '\u{11445}'),
    ('\u{114B0}', '\u{114C1}'),
    ('\u{115AF}', '\u{115B5}'),
    ('\u{115B8}', '\u{115BE}'),
    ('\u{115DC}', '\u{115DD}'),
    ('\u{11630}', '\u{1163E}'),
    ('\u{11640}', '\u{11640}'),
    ('\u{116AB}', '\u{116B5}'),
    ('\u{1171D}', '\u{1172A}'),
    ('\u{1182C}', '\u{11838}'),
    ('\u{11930}', '\u{11935}'),
    ('\u{11937}', '\u{11938}'),
    ('\u{1193B}', '\u{1193C}'),
    ('\u{11940}', '\u{11940}'),
    ('\u{11942}', '\u{11942}'),
    ('\u{119D1}', '\u{119D7}'),
    ('\u{119DA}', '\u{119DF}'),
    ('\u{119E4}', '\u{119E4}'),
    ('\u{11A01}', '\u{11A0A}'),
    ('\u{11A35}', '\u{11A39}'),
    ('\u{11A3B}', '\u{11A3E}'),
    ('\u{11A51}', '\u{11A5B}'),
    ('\u{11A8A}', '\u{11A97}'),
    ('\u{11C2F}', '\u{11C36}'),
    ('\u{11C38}', '\u{11C3E}'),
    ('\u{11C92}', '\u{11CA7}'),
    ('\u{11CA9}', '\u{11CB6}'),
    ('\u{11D31}', '\u{11D36}'),
    ('\u{11D3A}', '\u{11D3A}'),
    ('\u{11D3C}', '\u{11D3D}'),
    ('\u{11D3F}', '\u{11D41}'),
    ('\u{11D43}', '\u{11D43}'),
    ('\u{11D47}', '\u{11D47}'),
    ('\u{11D8A}', '\u{11D8E}'),
    ('\u{11D90}', '\u{11D91}'),
    ('\u{11D93}', '\u{11D96}'),
    ('\u{11EF3}', '\u{11EF6}'),
    ('\u{16F4F}', '\u{16F4F}'),
    ('\u{16F51}', '\u{16F87}'),
    ('\u{16F8F}', '\u{16F92}'),
    ('\u{16FF0}', '\u{16FF1}'),
    ('\u{1BC9E}', '\u{1BC9E}'),
    ('\u{1E000}', '\u{1E006}'),
    ('\u{1E008}', '\u{1E018}'),
    ('\u{1E01B}', '\u{1E021}'),
    ('\u{1E023}', '\u{1E024}'),
    ('\u{1E026}', '\u{1E02A}'),
    ('\u{1E947}', '\u{1E947}'),
    ('\u{1F130}', '\u{1F149}'),
    ('\u{1F150}', '\u{1F169}'),
    ('\u{1F170}', '\u{1F189}'),
];

/// `[\p{L}\p{N}_]`.
fn wordish(c: char) -> bool {
    c == '_' || letter_or_number(c)
}

fn char_before(s: &str, i: usize) -> Option<char> {
    s[..i].chars().next_back()
}

fn char_at(s: &str, i: usize) -> Option<char> {
    s.get(i..).and_then(|r| r.chars().next())
}

/// The index after the run of [`js_space`] at `s[i..]`.
fn skip_space(s: &str, mut i: usize) -> usize {
    while let Some(c) = char_at(s, i) {
        if !js_space(c) {
            break;
        }
        i += c.len_utf8();
    }
    i
}

fn all_space(s: &str) -> bool {
    s.chars().all(js_space)
}

/// `[A-Za-z0-9_.\-]`.
fn id_char(c: u8) -> bool {
    c.is_ascii_alphanumeric() || c == b'_' || c == b'.' || c == b'-'
}

/// The end of the run of `c` at `b[i..]`.
fn run(b: &[u8], mut i: usize, c: u8) -> usize {
    while i < b.len() && b[i] == c {
        i += 1;
    }
    i
}

// ---------------------------------------------------------------------------
// Scanners: a matcher answers the end of a match at `s[i..]` and its groups.
// ---------------------------------------------------------------------------

type Matcher = fn(&str, usize) -> Option<(usize, Vec<String>)>;

/// Every match of `m` in `s` replaced, scanning left to right as a regular
/// expression's replaceAll does (matches never overlap). Every pattern starts
/// with an ASCII character, so only character boundaries are tried.
fn replace_all(
    s: &str,
    m: impl Fn(&str, usize) -> Option<(usize, Vec<String>)>,
    mut f: impl FnMut(&str, &[String]) -> String,
) -> String {
    let mut out = String::with_capacity(s.len());
    let mut last = 0;
    let mut i = 0;
    while i < s.len() {
        if s.is_char_boundary(i) {
            if let Some((end, g)) = m(s, i) {
                if end > i {
                    out.push_str(&s[last..i]);
                    out.push_str(&f(&s[i..end], &g));
                    i = end;
                    last = end;
                    continue;
                }
            }
        }
        i += 1;
    }
    out.push_str(&s[last..]);
    out
}

/// `open … close`: the first close after open.
fn delimited(s: &str, i: usize, open: &str, close: &str) -> Option<(usize, Vec<String>)> {
    if !s[i..].starts_with(open) {
        return None;
    }
    let k = s[i + open.len()..].find(close)?;
    Some((i + open.len() + k + close.len(), Vec::new()))
}

/// `\\[!-/:-@\[-`{-~]`.
fn escape(s: &str, i: usize) -> Option<(usize, Vec<String>)> {
    let b = s.as_bytes();
    if b[i] != b'\\' || i + 1 >= b.len() {
        return None;
    }
    let c = b[i + 1];
    if (b'!'..=b'/').contains(&c)
        || (b':'..=b'@').contains(&c)
        || (b'['..=b'`').contains(&c)
        || (b'{'..=b'~').contains(&c)
    {
        Some((i + 2, Vec::new()))
    } else {
        None
    }
}

/// `\{[@#][^}\n]*\}`.
fn mark_token(s: &str, i: usize) -> Option<(usize, Vec<String>)> {
    let b = s.as_bytes();
    if b[i] != b'{' || i + 1 >= b.len() || (b[i + 1] != b'@' && b[i + 1] != b'#') {
        return None;
    }
    for (k, &c) in b.iter().enumerate().skip(i + 2) {
        match c {
            b'}' => return Some((k + 1, Vec::new())),
            b'\n' => return None,
            _ => {}
        }
    }
    None
}

/// The inline review marks and their tokens.
const REVIEW_MARKS: [Matcher; 6] = [
    |s, i| delimited(s, i, "{++", "++}"),
    |s, i| delimited(s, i, "{--", "--}"),
    |s, i| delimited(s, i, "{~~", "~~}"),
    |s, i| delimited(s, i, "{==", "==}"),
    |s, i| delimited(s, i, "{>>", "<<}"),
    mark_token,
];

/// The end of the run of `[^()\n]` at `b[i..]`.
fn no_parens(b: &[u8], mut i: usize) -> usize {
    while i < b.len() && b[i] != b'(' && b[i] != b')' && b[i] != b'\n' {
        i += 1;
    }
    i
}

/// `\((?:->|<-|<~) [^()\n]*(?:\([^()\n]*\)[^()\n]*)*\)`.
fn citation(s: &str, i: usize) -> Option<(usize, Vec<String>)> {
    let b = s.as_bytes();
    if b[i] != b'(' || i + 4 > b.len() {
        return None;
    }
    let arrow = &b[i + 1..i + 3];
    if (arrow != b"->" && arrow != b"<-" && arrow != b"<~") || b[i + 3] != b' ' {
        return None;
    }
    let mut k = no_parens(b, i + 4);
    while k < b.len() && b[k] == b'(' {
        k = no_parens(b, k + 1);
        if k >= b.len() || b[k] != b')' {
            return None;
        }
        k = no_parens(b, k + 1);
    }
    (k < b.len() && b[k] == b')').then(|| (k + 1, Vec::new()))
}

/// `open[^c\n]*c`: from `open` to the first `close` on the line.
fn to_on_line(s: &str, i: usize, open: &str, close: u8) -> Option<(usize, Vec<String>)> {
    if !s[i..].starts_with(open) {
        return None;
    }
    let b = s.as_bytes();
    for (k, &c) in b.iter().enumerate().skip(i + open.len()) {
        if c == close {
            return Some((k + 1, Vec::new()));
        }
        if c == b'\n' {
            return None;
        }
    }
    None
}

/// `\]\{[^}\n]*\}`.
fn span_attributes(s: &str, i: usize) -> Option<(usize, Vec<String>)> {
    to_on_line(s, i, "]{", b'}')
}

/// `\]\([^)\n]*\)`.
fn link_destination(s: &str, i: usize) -> Option<(usize, Vec<String>)> {
    to_on_line(s, i, "](", b')')
}

/// `\[([^\[\]\n]+)\]\(#([^()\s]+)\)`.
fn same_document_link(s: &str, i: usize) -> Option<(usize, Vec<String>)> {
    let b = s.as_bytes();
    if b[i] != b'[' {
        return None;
    }
    let mut k = i + 1;
    while k < b.len() && b[k] != b'[' && b[k] != b']' && b[k] != b'\n' {
        k += 1;
    }
    if k == i + 1 || !s[k..].starts_with("](#") {
        return None;
    }
    let a = k + 3;
    let mut e = a;
    while let Some(c) = char_at(s, e) {
        if c == '(' || c == ')' || js_space(c) {
            break;
        }
        e += c.len_utf8();
    }
    if e == a || e >= b.len() || b[e] != b')' {
        return None;
    }
    Some((e + 1, vec![s[i + 1..k].to_string(), s[a..e].to_string()]))
}

/// The end of the run at `s[i..]` of characters that are no [`js_space`] and
/// none of `stop`.
fn run_until(s: &str, mut i: usize, stop: &[char]) -> usize {
    while let Some(c) = char_at(s, i) {
        if js_space(c) || stop.contains(&c) {
            break;
        }
        i += c.len_utf8();
    }
    i
}

/// `<(?:[A-Za-z][A-Za-z0-9+.\-]{1,31}:[^\s<>]*|[^\s<>@]+@[^\s<>@]+)>`.
fn autolink(s: &str, i: usize) -> Option<(usize, Vec<String>)> {
    let b = s.as_bytes();
    if b[i] != b'<' {
        return None;
    }
    // A URI: a scheme of 2 to 32 characters, a colon, no white space.
    let k = i + 1;
    if k < b.len() && b[k].is_ascii_alphabetic() {
        let mut e = k + 1;
        while e < b.len()
            && (b[e].is_ascii_alphanumeric() || b[e] == b'+' || b[e] == b'.' || b[e] == b'-')
        {
            e += 1;
        }
        let n = e - k - 1;
        if (1..=31).contains(&n) && e < b.len() && b[e] == b':' {
            let end = run_until(s, e + 1, &['<', '>']);
            if end < b.len() && b[end] == b'>' {
                return Some((end + 1, Vec::new()));
            }
        }
    }
    // An email address.
    let e = run_until(s, i + 1, &['<', '>', '@']);
    if e == i + 1 || e >= b.len() || b[e] != b'@' {
        return None;
    }
    let f = run_until(s, e + 1, &['<', '>', '@']);
    if f == e + 1 || f >= b.len() || b[f] != b'>' {
        return None;
    }
    Some((f + 1, Vec::new()))
}

/// `<!--[\s\S]*?-->|</?(?:a|br|details|summary)(?:\s[^<>]*)?/?>`, any case
/// (ASCII letters fold).
fn allowed_html(s: &str, i: usize) -> Option<(usize, Vec<String>)> {
    let b = s.as_bytes();
    if b[i] != b'<' {
        return None;
    }
    if s[i..].starts_with("<!--") {
        if let Some(k) = s[i + 4..].find("-->") {
            return Some((i + 4 + k + 3, Vec::new()));
        }
    }
    let mut k = i + 1;
    if k < b.len() && b[k] == b'/' {
        k += 1;
    }
    for name in ["a", "br", "details", "summary"] {
        if b.len() - k < name.len() || !b[k..k + name.len()].eq_ignore_ascii_case(name.as_bytes()) {
            continue;
        }
        let mut e = k + name.len();
        if let Some(c) = char_at(s, e).filter(|&c| js_space(c)) {
            // The attributes run to the next `<` or `>`.
            let mut f = e + c.len_utf8();
            while f < b.len() && b[f] != b'<' && b[f] != b'>' {
                f += 1;
            }
            if f < b.len() && b[f] == b'>' {
                return Some((f + 1, Vec::new()));
            }
            continue;
        }
        if e < b.len() && b[e] == b'/' {
            e += 1;
        }
        if e < b.len() && b[e] == b'>' {
            return Some((e + 1, Vec::new()));
        }
    }
    None
}

/// `(?<![\]\p{L}\p{N}])<([A-Za-z][A-Za-z0-9_.\-]*(?: [A-Za-z0-9_.\-]+)*)>`.
fn placeholder_tag(s: &str, i: usize) -> Option<(usize, Vec<String>)> {
    let b = s.as_bytes();
    if b[i] != b'<' || i + 1 >= b.len() || !b[i + 1].is_ascii_alphabetic() {
        return None;
    }
    if char_before(s, i).is_some_and(|c| c == ']' || letter_or_number(c)) {
        return None;
    }
    let mut k = i + 2;
    while k < b.len() && id_char(b[k]) {
        k += 1;
    }
    while k + 1 < b.len() && b[k] == b' ' && id_char(b[k + 1]) {
        k += 2;
        while k < b.len() && id_char(b[k]) {
            k += 1;
        }
    }
    (k < b.len() && b[k] == b'>').then(|| (k + 1, vec![s[i + 1..k].to_string()]))
}

/// `(?<![\w/:.@\-])(?:https?|ftp)://[^\s<>]+`.
fn bare_url(s: &str, i: usize) -> Option<(usize, Vec<String>)> {
    let b = s.as_bytes();
    if i > 0 {
        let c = b[i - 1];
        if c.is_ascii_alphanumeric() || b"_/:.@-".contains(&c) {
            return None;
        }
    }
    let k = ["https://", "http://", "ftp://"]
        .iter()
        .find(|p| s[i..].starts_with(*p))
        .map(|p| i + p.len())?;
    let mut e = k;
    while let Some(c) = char_at(s, e) {
        if js_space(c) || c == '<' || c == '>' || c == '\u{E000}' || c == '\u{E001}' {
            break;
        }
        e += c.len_utf8();
    }
    (e > k).then(|| (e, Vec::new()))
}

/// `(?<![\p{L}\p{N}_])D(?![\s_])([^\n]*?[^\s_])D(?![\p{L}\p{N}_])` with the
/// delimiter `d` (`__` or `_`).
fn underscored(s: &str, i: usize, d: &str) -> Option<(usize, Vec<String>)> {
    if !s[i..].starts_with(d) || char_before(s, i).is_some_and(wordish) {
        return None;
    }
    let p = i + d.len();
    let first = char_at(s, p)?;
    if js_space(first) || first == '_' {
        return None;
    }
    // The shortest group whose last character is no space or `_`, followed
    // by D and no word character.
    let mut k = p + first.len_utf8();
    let mut last = first;
    loop {
        if !js_space(last)
            && last != '_'
            && s[k..].starts_with(d)
            && !char_at(s, k + d.len()).is_some_and(wordish)
        {
            return Some((k + d.len(), vec![s[p..k].to_string()]));
        }
        let c = char_at(s, k)?;
        if c == '\n' {
            return None;
        }
        last = c;
        k += c.len_utf8();
    }
}

/// `(?<![\]!\\])\[([A-Za-z0-9][A-Za-z0-9_.\-]*)\](?![(\[{:])`.
fn bare_reference(s: &str, i: usize) -> Option<(usize, Vec<String>)> {
    let b = s.as_bytes();
    if b[i] != b'[' || i + 1 >= b.len() || !b[i + 1].is_ascii_alphanumeric() {
        return None;
    }
    if i > 0 && b"]!\\".contains(&b[i - 1]) {
        return None;
    }
    let mut k = i + 2;
    while k < b.len() && id_char(b[k]) {
        k += 1;
    }
    if k >= b.len() || b[k] != b']' || (k + 1 < b.len() && b"([{:".contains(&b[k + 1])) {
        return None;
    }
    Some((k + 1, vec![s[i + 1..k].to_string()]))
}

// ---------------------------------------------------------------------------
// Lines.
// ---------------------------------------------------------------------------

/// What a line of a value is, for the normalizer.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Line {
    /// Text the normalizer writes canonically.
    Prose,
    /// A fence line or a line inside fenced code: kept as written.
    Code,
    /// A blockquote line: kept as written.
    Quote,
    /// A reading-notation div fence (`:::`): kept as written.
    Div,
}

/// The index after up to three leading spaces of `line`; `None` with more.
fn indent(line: &str) -> Option<usize> {
    let n = run(line.as_bytes(), 0, b' ');
    (n <= 3).then_some(n)
}

/// `^ {0,3}(`{3,}|~{3,})(.*)$`: the fence and the text after it.
fn fence_open(line: &str) -> Option<(&str, &str)> {
    let b = line.as_bytes();
    let i = indent(line)?;
    if i >= b.len() || (b[i] != b'`' && b[i] != b'~') {
        return None;
    }
    let e = run(b, i, b[i]);
    let rest = &line[e..];
    // `.` is no line terminator.
    (e - i >= 3 && !rest.contains(['\r', '\u{2028}', '\u{2029}'])).then_some((&line[i..e], rest))
}

/// `^ {0,3}(`{3,}|~{3,})\s*$`: the fence.
fn fence_close(line: &str) -> Option<&str> {
    let b = line.as_bytes();
    let i = indent(line)?;
    if i >= b.len() || (b[i] != b'`' && b[i] != b'~') {
        return None;
    }
    let e = run(b, i, b[i]);
    (e - i >= 3 && all_space(&line[e..])).then_some(&line[i..e])
}

/// The index after `^ {0,3}:{3,}`.
fn colons(line: &str) -> Option<usize> {
    let i = indent(line)?;
    let e = run(line.as_bytes(), i, b':');
    (e - i >= 3).then_some(e)
}

/// `^ {0,3}:{3,}`.
fn div_fence(line: &str) -> bool {
    colons(line).is_some()
}

/// `^ {0,3}:{3,}\s*$`.
fn div_close(line: &str) -> bool {
    colons(line).is_some_and(|e| all_space(&line[e..]))
}

/// `^ {0,3}>`.
fn quote_line(line: &str) -> bool {
    indent(line).is_some_and(|i| line.as_bytes().get(i) == Some(&b'>'))
}

/// The opening fence of a div the codec writes itself (SOM §11.3 rule 6): the
/// list bodies `refs` and `records` and an import's `rejected` blocks —
/// `^ {0,3}:{3,}\s*(?:\{\.(?:refs|records|rejected)(?:[\s}])[^}]*\}?|(?:refs|records|rejected))\s*$`.
fn codec_div_open(line: &str) -> bool {
    let Some(e) = colons(line) else {
        return false;
    };
    let k = skip_space(line, e);
    let names = ["refs", "records", "rejected"];
    if line[k..].starts_with("{.") {
        let Some(name) = names.iter().find(|n| line[k + 2..].starts_with(*n)) else {
            return false;
        };
        let c = k + 2 + name.len();
        let Some(ch) = char_at(line, c).filter(|&ch| ch == '}' || js_space(ch)) else {
            return false;
        };
        let rest = &line[c + ch.len_utf8()..];
        // `[^}]*\}?\s*$`: at most one `}`, only white space after it.
        return match rest.find('}') {
            Some(b) => all_space(&rest[b + 1..]),
            None => true,
        };
    }
    names
        .iter()
        .find(|n| line[k..].starts_with(*n))
        .is_some_and(|n| all_space(&line[k + n.len()..]))
}

fn classify(lines: &[String]) -> Vec<Line> {
    let mut kinds = Vec::with_capacity(lines.len());
    let mut fence: Option<String> = None;
    // Inside a div the codec writes (its fences included): kept as written,
    // the depth of the divs open in it.
    let mut codec_div = 0;
    for line in lines {
        if codec_div > 0 {
            kinds.push(Line::Div);
            if div_close(line) {
                codec_div -= 1;
            } else if div_fence(line) {
                codec_div += 1;
            }
            continue;
        }
        if fence.is_none() && codec_div_open(line) {
            kinds.push(Line::Div);
            codec_div = 1;
            continue;
        }
        if let Some(f) = &fence {
            kinds.push(Line::Code);
            if fence_close(line)
                .is_some_and(|c| c.as_bytes()[0] == f.as_bytes()[0] && c.len() >= f.len())
            {
                fence = None;
            }
            continue;
        }
        match fence_open(line) {
            Some((f, rest)) if !(f.starts_with('`') && rest.contains('`')) => {
                fence = Some(f.to_string());
                kinds.push(Line::Code);
            }
            _ if quote_line(line) => kinds.push(Line::Quote),
            _ if div_fence(line) => kinds.push(Line::Div),
            _ => kinds.push(Line::Prose),
        }
    }
    kinds
}

// ---------------------------------------------------------------------------
// Inline: each run of prose lines, its literal parts masked.
// ---------------------------------------------------------------------------

/// The masked parts: `<n>`.
#[derive(Default)]
struct Masks {
    parts: Vec<String>,
}

impl Masks {
    fn mask(&mut self, s: &str) -> String {
        self.parts.push(s.to_string());
        format!("\u{E000}{}\u{E001}", self.parts.len() - 1)
    }

    fn mask_all(&mut self, s: &str, re: Matcher) -> String {
        replace_all(s, re, |whole, _| self.mask(whole))
    }

    fn restore(&self, s: &str) -> String {
        let mut out = s.to_string();
        while out.contains('\u{E000}') {
            let mut changed = false;
            out = replace_all(&out, placeholder, |whole, g| {
                match g[0].parse::<usize>().ok().and_then(|n| self.parts.get(n)) {
                    Some(part) => {
                        changed = true;
                        part.clone()
                    }
                    None => whole.to_string(),
                }
            });
            if !changed {
                break;
            }
        }
        out
    }
}

/// `(\d+)`.
fn placeholder(s: &str, i: usize) -> Option<(usize, Vec<String>)> {
    if !s[i..].starts_with('\u{E000}') {
        return None;
    }
    let k = i + '\u{E000}'.len_utf8();
    let e = k + s[k..].bytes().take_while(u8::is_ascii_digit).count();
    (e > k && s[e..].starts_with('\u{E001}'))
        .then(|| (e + '\u{E001}'.len_utf8(), vec![s[k..e].to_string()]))
}

fn normalize_inline(lines: &[String], kinds: &[Line]) -> Vec<String> {
    let mut out = Vec::with_capacity(lines.len());
    let mut i = 0;
    while i < lines.len() {
        if kinds[i] != Line::Prose {
            out.push(lines[i].clone());
            i += 1;
            continue;
        }
        let mut j = i;
        while j < lines.len() && kinds[j] == Line::Prose {
            j += 1;
        }
        out.extend(
            inline(&lines[i..j].join("\n"))
                .split('\n')
                .map(str::to_string),
        );
        i = j;
    }
    out
}

fn inline(text: &str) -> String {
    let mut m = Masks::default();
    let mut s = mask_code_spans(text, &mut m);
    s = m.mask_all(&s, escape);
    for re in REVIEW_MARKS {
        s = m.mask_all(&s, re);
    }
    s = m.mask_all(&s, citation);
    s = m.mask_all(&s, span_attributes);
    // A reference to a section of this document is its id in brackets.
    s = replace_all(&s, same_document_link, |whole, g| {
        if g[1].rsplit('/').next() == Some(g[0].as_str()) {
            format!("[{}]", g[0])
        } else {
            whole.to_string()
        }
    });
    s = m.mask_all(&s, link_destination);
    s = m.mask_all(&s, autolink);
    s = m.mask_all(&s, allowed_html);
    s = replace_all(&s, placeholder_tag, |_, g| format!("{{{}}}", g[0]));
    s = replace_all(&s, bare_url, |whole, _| {
        let (url, rest) = trim_url(whole);
        // A schematic URL (`https://…/t/{slug}`) names no address: an
        // autolink would link to nothing, so it is left for the author (a
        // code span).
        if url.contains(['…', '{', '}']) {
            return whole.to_string();
        }
        format!("{}{}", m.mask(&format!("<{}>", url)), rest)
    });
    s = replace_all(
        &s,
        |s, i| underscored(s, i, "__"),
        |whole, g| {
            if g[0].contains('*') {
                whole.to_string()
            } else {
                format!("**{}**", g[0])
            }
        },
    );
    s = replace_all(
        &s,
        |s, i| underscored(s, i, "_"),
        |whole, g| {
            if g[0].contains('*') {
                whole.to_string()
            } else {
                format!("*{}*", g[0])
            }
        },
    );
    m.restore(&s)
}

/// Every code span masked (CommonMark: a backtick run closed by the next run
/// of the same length); an unclosed run and an escaped backtick stay text.
fn mask_code_spans(s: &str, m: &mut Masks) -> String {
    let b = s.as_bytes();
    let mut out = String::with_capacity(s.len());
    let mut i = 0;
    while i < b.len() {
        // A backslash escape outside a code span: an escaped backtick opens
        // none. The escaped character is copied whole.
        if b[i] == b'\\' && i + 1 < b.len() {
            let c = char_at(s, i + 1).map_or(1, char::len_utf8);
            out.push_str(&s[i..i + 1 + c]);
            i += 1 + c;
            continue;
        }
        if b[i] != b'`' {
            let c = char_at(s, i).map_or(1, char::len_utf8);
            out.push_str(&s[i..i + c]);
            i += c;
            continue;
        }
        let n = run(b, i, b'`');
        let len = n - i;
        let mut k = n;
        let mut close = None;
        while k < b.len() {
            if b[k] != b'`' {
                k += 1;
                continue;
            }
            let e = run(b, k, b'`');
            if e - k == len {
                close = Some(e);
                break;
            }
            k = e;
        }
        match close {
            None => {
                out.push_str(&s[i..n]);
                i = n;
            }
            Some(close) => {
                out.push_str(&m.mask(&s[i..close]));
                i = close;
            }
        }
    }
    out
}

/// A bare URL without the punctuation that ends its sentence (GFM's autolink
/// rule): trailing `.,:;!?'"*_` and a `)` the URL does not open.
fn trim_url(url: &str) -> (&str, &str) {
    let b = url.as_bytes();
    let mut end = b.len();
    while end > 0 {
        let c = b[end - 1];
        let head = &b[..end];
        let count = |x: u8| head.iter().filter(|&&y| y == x).count();
        if b".,:;!?'\"*_".contains(&c) || (c == b')' && count(b')') > count(b'(')) {
            end -= 1;
        } else {
            break;
        }
    }
    (&url[..end], &url[end..])
}

// ---------------------------------------------------------------------------
// Blocks: tables, lead-ins, lists and blank lines, over the prose lines.
// ---------------------------------------------------------------------------

type Ll = (String, Line);

/// `^ {0,3}\|?\s*:?-+:?\s*(?:\|\s*:?-+:?\s*)*\|?\s*$`.
fn delimiter_row(line: &str) -> bool {
    let b = line.as_bytes();
    let mut i = 0;
    while i < b.len() && i < 3 && b[i] == b' ' {
        i += 1;
    }
    if i < b.len() && b[i] == b'|' {
        i += 1;
    }
    let cell = |mut k: usize| -> Option<usize> {
        if k < b.len() && b[k] == b':' {
            k += 1;
        }
        let mut e = run(b, k, b'-');
        if e == k {
            return None;
        }
        if e < b.len() && b[e] == b':' {
            e += 1;
        }
        Some(skip_space(line, e))
    };
    let Some(mut i) = cell(skip_space(line, i)) else {
        return false;
    };
    while i < b.len() {
        if b[i] != b'|' {
            return false;
        }
        let j = skip_space(line, i + 1);
        if j == b.len() {
            return true;
        }
        match cell(j) {
            Some(e) => i = e,
            None => return false,
        }
    }
    true
}

/// `^\*\*(?![\s*])([^*\n]*[^\s*])\*\*$`: the label.
fn bold_line(line: &str) -> Option<&str> {
    if line.len() < 5 || !line.starts_with("**") || !line.ends_with("**") {
        return None;
    }
    let label = &line[2..line.len() - 2];
    let first = label.chars().next()?;
    let last = label.chars().next_back()?;
    (!label.contains(['*', '\n']) && !js_space(first) && !js_space(last)).then_some(label)
}

/// `^( *)([-*+]|\d{1,9}[.)])( +|$)`.
fn list_item(line: &str) -> bool {
    let b = line.as_bytes();
    let mut i = run(b, 0, b' ');
    if i >= b.len() {
        return false;
    }
    match b[i] {
        b'-' | b'*' | b'+' => i += 1,
        c if c.is_ascii_digit() => {
            let e = i + b[i..].iter().take_while(|c| c.is_ascii_digit()).count();
            if e - i > 9 || e >= b.len() || (b[e] != b'.' && b[e] != b')') {
                return false;
            }
            i = e + 1;
        }
        _ => return false,
    }
    i == b.len() || b[i] == b' '
}

/// `^( *)[-*+] +\S`: the indent.
fn bullet_item(line: &str) -> Option<usize> {
    let b = line.as_bytes();
    let n = run(b, 0, b' ');
    if n >= b.len() || !b"-*+".contains(&b[n]) {
        return None;
    }
    let e = run(b, n + 1, b' ');
    if e == n + 1 || e >= b.len() {
        return None;
    }
    (!char_at(line, e).is_some_and(js_space)).then_some(n)
}

fn normalize_blocks(lines: Vec<String>, kinds: &[Line]) -> Vec<String> {
    let ls: Vec<Ll> = lines.into_iter().zip(kinds.iter().copied()).collect();
    blank_lines(lists(lead_ins(tables(ls))))
}

fn is_blank(l: &Ll) -> bool {
    l.1 == Line::Prose && trim(&l.0).is_empty()
}

/// A table row split on its unescaped pipes, the outer ones dropped.
fn cells(row: &str) -> Vec<String> {
    let mut r = trim(row);
    r = r.strip_prefix('|').unwrap_or(r);
    if r.ends_with('|') && !r.ends_with("\\|") {
        r = &r[..r.len() - 1];
    }
    let mut out = Vec::new();
    let mut b = String::new();
    let mut chars = r.chars();
    while let Some(c) = chars.next() {
        match c {
            '\\' => {
                b.push(c);
                if let Some(next) = chars.next() {
                    b.push(next);
                }
            }
            '|' => {
                out.push(trim(&b).to_string());
                b.clear();
            }
            _ => b.push(c),
        }
    }
    out.push(trim(&b).to_string());
    out
}

fn delimiter_cell(c: &str) -> String {
    format!(
        "{}---{}",
        if c.starts_with(':') { ":" } else { "" },
        if c.ends_with(':') { ":" } else { "" }
    )
}

/// `(?<!\\)\|`.
fn has_pipe(s: &str) -> bool {
    let b = s.as_bytes();
    (0..b.len()).any(|i| b[i] == b'|' && (i == 0 || b[i - 1] != b'\\'))
}

fn tables(ls: Vec<Ll>) -> Vec<Ll> {
    let mut out: Vec<Ll> = Vec::with_capacity(ls.len());
    let mut i = 0;
    while i < ls.len() {
        let (line, kind) = &ls[i];
        let is_table = *kind == Line::Prose
            && has_pipe(line)
            && i + 1 < ls.len()
            && ls[i + 1].1 == Line::Prose
            && has_pipe(&ls[i + 1].0)
            && delimiter_row(&ls[i + 1].0)
            && cells(line).len() == cells(&ls[i + 1].0).len();
        if !is_table {
            out.push(ls[i].clone());
            i += 1;
            continue;
        }
        if out.last().is_some_and(|l| !is_blank(l)) {
            out.push((String::new(), Line::Prose));
        }
        let delims: Vec<String> = cells(&ls[i + 1].0)
            .iter()
            .map(|c| delimiter_cell(c))
            .collect();
        out.push((spec_markdown_table_row(&cells(line)), Line::Prose));
        out.push((spec_markdown_table_row(&delims), Line::Prose));
        let mut j = i + 2;
        while j < ls.len()
            && ls[j].1 == Line::Prose
            && !trim(&ls[j].0).is_empty()
            && has_pipe(&ls[j].0)
        {
            out.push((spec_markdown_table_row(&cells(&ls[j].0)), Line::Prose));
            j += 1;
        }
        if j < ls.len() && !is_blank(&ls[j]) {
            out.push((String::new(), Line::Prose));
        }
        i = j;
    }
    out
}

/// Whether `l` can follow a bold line as the paragraph it heads.
fn is_paragraph_line(l: &Ll) -> bool {
    let t = &l.0;
    l.1 == Line::Prose
        && !trim(t).is_empty()
        && !t.starts_with(' ')
        && !t.starts_with("**")
        && !t.starts_with('|')
        && !t.starts_with("\\#")
        && !t.starts_with('<')
        && !list_item(t)
}

fn lead_ins(ls: Vec<Ll>) -> Vec<Ll> {
    let mut out: Vec<Ll> = Vec::with_capacity(ls.len());
    let mut i = 0;
    while i < ls.len() {
        let bold = if ls[i].1 == Line::Prose {
            bold_line(&ls[i].0)
        } else {
            None
        };
        let starts_block = out.last().is_none_or(is_blank);
        if let Some(label) = bold.filter(|_| starts_block) {
            let mut j = i + 1;
            if j < ls.len() && is_blank(&ls[j]) {
                j += 1;
            }
            if j < ls.len() && is_paragraph_line(&ls[j]) {
                let stop = if b".:!?".contains(&label.as_bytes()[label.len() - 1]) {
                    ""
                } else {
                    "."
                };
                out.push((format!("**{}{}** {}", label, stop, ls[j].0), Line::Prose));
                i = j + 1;
                continue;
            }
        }
        out.push(ls[i].clone());
        i += 1;
    }
    out
}

/// Bullet lists nested by three or four spaces are written with two-space
/// nesting, where that keeps the structure: every line of the list a bullet
/// item, every indent a multiple of the unit, no level skipped.
fn lists(mut out: Vec<Ll>) -> Vec<Ll> {
    let mut i = 0;
    while i < out.len() {
        if out[i].1 != Line::Prose || bullet_item(&out[i].0).is_none() {
            i += 1;
            continue;
        }
        let mut j = i;
        while j < out.len() && out[j].1 == Line::Prose && !trim(&out[j].0).is_empty() {
            j += 1;
        }
        let block: Vec<Ll> = out[i..j].to_vec();
        let indents: Option<Vec<usize>> = block.iter().map(|(l, _)| bullet_item(l)).collect();
        if let Some(indents) = indents {
            let unit = indents
                .iter()
                .copied()
                .filter(|&n| n > 0)
                .min()
                .unwrap_or(0);
            // Four spaces under a two-column bullet still nest; more would
            // read as indented code, so only a unit of three or four is
            // rewritten.
            if unit > 2 && unit <= 4 && indents[0] == 0 {
                let mut safe = true;
                let mut level = 0;
                for &n in &indents {
                    if n % unit != 0 || n / unit > level + 1 {
                        safe = false;
                    }
                    level = n / unit;
                }
                if safe {
                    for (k, (line, _)) in block.iter().enumerate() {
                        let lv = indents[k] / unit;
                        out[i + k] = (
                            format!("{}{}", "  ".repeat(lv), &line[indents[k]..]),
                            Line::Prose,
                        );
                    }
                }
            }
        }
        i = j;
    }
    out
}

/// Single blank lines, none at the start or the end; a prose line of white
/// space alone is blank.
fn blank_lines(ls: Vec<Ll>) -> Vec<String> {
    let mut out: Vec<String> = Vec::with_capacity(ls.len());
    let mut blank = false;
    for l in ls {
        if is_blank(&l) {
            blank = !out.is_empty();
            continue;
        }
        if blank {
            out.push(String::new());
        }
        blank = false;
        out.push(l.0);
    }
    out
}

// ---------------------------------------------------------------------------
// Prose references.
// ---------------------------------------------------------------------------

/// The section ids the prose of a stored value names, for the instance tier's
/// prose-reference check (`danglingProseReference`, SOM §9) and the document
/// set's (`crossProseReferenceDangling`). Read from the prose lines only, with
/// what the normalizer never touches masked: fenced code, blockquotes, code
/// spans, review marks, citations and divs the codec writes name nothing.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub(crate) struct SpecProseReferences {
    /// The ids of bare references `[ID]`: a section of the same document.
    pub(crate) same_document: Vec<String>,
    /// Section-id shaped words written without brackets (`INEN-INTE-UC-12`):
    /// upper-case segments joined by hyphens, two segments at least.
    pub(crate) bare: Vec<String>,
    /// The links into another document, `[ID](<file>#<anchor>)`: (id, file).
    pub(crate) links: Vec<(String, String)>,
}

/// The section ids `value`'s prose names (see [`SpecProseReferences`]).
pub(crate) fn spec_prose_references(value: &str) -> SpecProseReferences {
    let mut out = SpecProseReferences::default();
    let lines: Vec<String> = value.split('\n').map(str::to_string).collect();
    let kinds = classify(&lines);
    let mut i = 0;
    while i < lines.len() {
        if kinds[i] != Line::Prose {
            i += 1;
            continue;
        }
        let mut j = i;
        while j < lines.len() && kinds[j] == Line::Prose {
            j += 1;
        }
        let mut m = Masks::default();
        let s = mask_literals(&lines[i..j].join("\n"), &mut m);
        replace_all(&s, bare_reference, |whole, g| {
            out.same_document.push(g[0].clone());
            whole.to_string()
        });
        replace_all(&s, masked_link, |whole, g| {
            let dest = g[1].parse::<usize>().ok().and_then(|n| m.parts.get(n));
            if let Some(file) = dest.and_then(|d| file_destination(d)) {
                out.links.push((g[0].clone(), file));
            }
            whole.to_string()
        });
        replace_all(&s, bare_section_id, |whole, g| {
            out.bare.push(g[0].clone());
            whole.to_string()
        });
        i = j;
    }
    out
}

/// A link whose destination [`mask_literals`] masked: `[text` and the mask,
/// `\[([A-Za-z0-9][A-Za-z0-9_.\-]*)\u{E000}(\d+)\u{E001}`.
fn masked_link(s: &str, i: usize) -> Option<(usize, Vec<String>)> {
    let b = s.as_bytes();
    if b[i] != b'[' || i + 1 >= b.len() || !b[i + 1].is_ascii_alphanumeric() {
        return None;
    }
    let mut k = i + 2;
    while k < b.len() && id_char(b[k]) {
        k += 1;
    }
    let (end, g) = placeholder(s, k)?;
    Some((end, vec![s[i + 1..k].to_string(), g[0].clone()]))
}

/// The file of a masked destination `](<file>#<anchor>)`, matched as
/// `^\]\(([^#()\s]+)#([^()\s]+)\)$`: a file before the hash names another
/// document.
fn file_destination(dest: &str) -> Option<String> {
    let inner = dest.strip_prefix("](")?.strip_suffix(')')?;
    let hash = inner.find('#')?;
    let (file, anchor) = (&inner[..hash], &inner[hash + 1..]);
    let plain = |c: char| c != '(' && c != ')' && !js_space(c);
    (!file.is_empty() && !anchor.is_empty() && file.chars().all(plain) && anchor.chars().all(plain))
        .then(|| file.to_string())
}

/// A section-id shaped word outside brackets, upper-case letters and digits in
/// two segments at least, joined by single hyphens:
/// `(?<![A-Za-z0-9_\-\[/#.:])([A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+)(?![A-Za-z0-9_\-])`.
/// A shorter match would end before a letter, a digit or a hyphen, which the
/// look-ahead refuses, so only the longest run is tried. A word after a colon
/// is a release-qualified id (`1.0.2:CHI-ITEM-7`): another release's item, not
/// read.
fn bare_section_id(s: &str, i: usize) -> Option<(usize, Vec<String>)> {
    let b = s.as_bytes();
    let upper_or_digit = |c: u8| c.is_ascii_uppercase() || c.is_ascii_digit();
    if !b[i].is_ascii_uppercase() {
        return None;
    }
    if i > 0 && (b[i - 1].is_ascii_alphanumeric() || b"_-[/#.:".contains(&b[i - 1])) {
        return None;
    }
    let mut k = i + 1;
    while k < b.len() && upper_or_digit(b[k]) {
        k += 1;
    }
    let mut segments = 0;
    while k + 1 < b.len() && b[k] == b'-' && upper_or_digit(b[k + 1]) {
        k += 2;
        while k < b.len() && upper_or_digit(b[k]) {
            k += 1;
        }
        segments += 1;
    }
    if segments == 0 || (k < b.len() && (b[k].is_ascii_alphanumeric() || b"_-".contains(&b[k]))) {
        return None;
    }
    Some((k, vec![s[i..k].to_string()]))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn scanners_match_what_the_reference_expressions_match() {
        assert!(delimiter_row("|:---|:-:|--:|"));
        assert!(delimiter_row("--|--"));
        assert!(!delimiter_row("| a |"));
        assert!(!delimiter_row("    |---|"));
        assert!(codec_div_open("::: {.records}"));
        assert!(codec_div_open("::: {.rejected reason=\"x\"}"));
        assert!(codec_div_open("::: refs"));
        assert!(!codec_div_open("::: {.aside}"));
        assert_eq!(bold_line("**Why?**"), Some("Why?"));
        assert_eq!(bold_line("** x**"), None);
        assert!(list_item("1. a") && list_item("- ") && !list_item("1234567890. a"));
        assert_eq!(bullet_item("    - b"), Some(4));
        assert_eq!(
            trim_url("https://example.com/a_(b))"),
            ("https://example.com/a_(b)", ")")
        );
    }
}
