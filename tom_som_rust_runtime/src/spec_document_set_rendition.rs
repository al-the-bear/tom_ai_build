//! Renditions of a document set (SOM §11.11): every document rendered with
//! the file names of the others and, where a link would point into another
//! document, only when that document holds the target.

use std::collections::{HashMap, HashSet};

use crate::spec_document::SpecDocument;
use crate::spec_document_markdown::{SpecDocumentMarkdown, SpecMarkdownExportOptions};
use crate::spec_model::{SpecModel, SpecRoot};

/// One document of a set to render: the file name of its rendition (no
/// path: the documents of a set lie in one folder), the document, and the
/// root it populates.
#[derive(Debug, Clone, Copy)]
pub struct SpecSetRenditionMember<'a> {
    /// The rendition's file name, e.g. `tom_uam.rsp.tomspecs.md`.
    pub file: &'a str,
    /// The document.
    pub document: &'a SpecDocument,
    /// The root the document populates.
    pub root: &'a SpecRoot,
}

impl<'a> SpecSetRenditionMember<'a> {
    /// All three are known where a set is read.
    pub fn new(file: &'a str, document: &'a SpecDocument, root: &'a SpecRoot) -> Self {
        SpecSetRenditionMember {
            file,
            document,
            root,
        }
    }
}

/// What [`render_spec_document_set`] takes beyond the members: `render`
/// (file names; `None`: every member) limits the second pass, and the answer,
/// to those documents; the others are the renderer's.
#[derive(Debug, Clone)]
pub struct SpecSetRenditionOptions<'a> {
    /// The members rendered and answered; `None` for all.
    pub render: Option<&'a HashSet<String>>,
    /// [`SpecDocumentMarkdown::linked_markers`].
    pub linked_markers: bool,
    /// [`SpecDocumentMarkdown::generated_parts`].
    pub generated_parts: bool,
    /// [`SpecMarkdownExportOptions::heading_divs`].
    pub heading_divs: bool,
}

impl Default for SpecSetRenditionOptions<'_> {
    fn default() -> Self {
        SpecSetRenditionOptions {
            render: None,
            linked_markers: true,
            generated_parts: true,
            heading_divs: false,
        }
    }
}

/// Every `<a id="…"></a>` anchor of a rendition.
pub fn spec_rendition_anchors(markdown: &str) -> HashSet<String> {
    const OPEN: &str = "<a id=\"";
    const CLOSE: &str = "\"></a>";
    let mut out = HashSet::new();
    let mut rest = markdown;
    while let Some(at) = rest.find(OPEN) {
        rest = &rest[at + OPEN.len()..];
        // `[^"]+` then `"></a>`: the value ends at the first quote.
        let Some(end) = rest.find('"') else { break };
        if end > 0 && rest[end..].starts_with(CLOSE) {
            out.insert(rest[..end].to_string());
            rest = &rest[end + CLOSE.len()..];
        }
    }
    out
}

fn root_key(r: &SpecRoot) -> String {
    if r.section_id.is_empty() {
        r.type_.clone()
    } else {
        r.section_id.clone()
    }
}

/// The renditions of `members`, as `(file name, markdown)` in member order.
///
/// Each document is rendered with the others' file names
/// ([`SpecDocumentMarkdown::document_files`]) and with every document's
/// anchors ([`SpecDocumentMarkdown::link_targets`]), so a link into another
/// document is written only when the set holds that document and its
/// rendition has the anchor: a document alone links to nothing outside
/// itself. Two passes: the first collects the anchors each rendition writes,
/// the second writes the links against them; members `options.render` leaves
/// out are rendered once, for their anchors. Errors are the renderer's.
pub fn render_spec_document_set(
    model: &SpecModel,
    members: &[SpecSetRenditionMember<'_>],
    options: &SpecSetRenditionOptions<'_>,
) -> Result<Vec<(String, String)>, String> {
    let files: HashMap<String, String> = members
        .iter()
        .map(|m| (root_key(m.root), m.file.to_string()))
        .collect();
    let export = SpecMarkdownExportOptions {
        heading_divs: options.heading_divs,
        readable_header: None,
    };
    let codec = |doc| {
        SpecDocumentMarkdown::new(model, doc)
            .with_document_files(files.clone())
            .with_navigation(options.linked_markers, options.generated_parts)
            .with_export_options(export.clone())
    };
    let mut targets: HashMap<String, HashSet<String>> = HashMap::new();
    for m in members {
        let first = codec(m.document).export_root(m.root)?;
        targets.insert(root_key(m.root), spec_rendition_anchors(&first));
    }
    let mut out = Vec::new();
    for m in members {
        if options.render.is_some_and(|r| !r.contains(m.file)) {
            continue;
        }
        let markdown = codec(m.document)
            .with_link_targets(Some(targets.clone()))
            .export_root(m.root)?;
        out.push((m.file.to_string(), markdown));
    }
    Ok(out)
}
