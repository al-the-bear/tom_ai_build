'use strict';

// Renditions of a document set (SOM §11.11): every document rendered with the
// file names of the others and, where a link would point into another
// document, only when that document holds the target.

const { SpecDocumentMarkdown } = require('./spec_document_markdown');

/**
 * One document of a set to render: the file name of its rendition (no path:
 * the documents of a set lie in one folder), the document, and the root it
 * populates.
 */
class SpecSetRenditionMember {
  /**
   * @param {string} file The rendition's file name, e.g. `tom_uam.rsp.tomspecs.md`.
   * @param {object} document The document.
   * @param {object} root The root the document populates.
   */
  constructor(file, document, root) {
    this.file = file;
    this.document = document;
    this.root = root;
  }
}

const _anchor = /<a id="([^"]+)"><\/a>/g;

/**
 * Every `<a id="…"></a>` anchor of a rendition.
 * @param {string} markdown
 * @returns {Set<string>}
 */
function specRenditionAnchors(markdown) {
  const out = new Set();
  for (const m of markdown.matchAll(_anchor)) out.add(m[1]);
  return out;
}

/**
 * The renditions of `members`, keyed by their file names (in member order).
 *
 * Each document is rendered with the others' file names (`documentFiles`)
 * and with every document's anchors (`linkTargets`), so a link into another
 * document is written only when the set holds that document and its
 * rendition has the anchor: a document alone links to nothing outside
 * itself. Two passes: the first collects the anchors each rendition writes,
 * the second writes the links against them. `options.render` (a set of file
 * names) limits the second pass, and the answer, to those documents. The
 * other options (`linkedMarkers`, `generatedParts`, `headingDivs`) are the
 * renderer's.
 *
 * @param {object} model
 * @param {SpecSetRenditionMember[]} members
 * @param {{render?: Set<string>|null, linkedMarkers?: boolean,
 *   generatedParts?: boolean, headingDivs?: boolean}} [options]
 * @returns {Map<string, string>}
 */
function renderSpecDocumentSet(model, members, options = {}) {
  const render = options.render ?? null;
  const linkedMarkers = options.linkedMarkers !== false;
  const generatedParts = options.generatedParts !== false;
  const headingDivs = options.headingDivs === true;
  const key = (r) => r.sectionId ?? r.type;
  const files = {};
  for (const m of members) files[key(m.root)] = m.file;
  const targets = new Map();
  for (const m of members) {
    const first = new SpecDocumentMarkdown(model, m.document, {
      documentFiles: files,
      linkedMarkers,
      generatedParts,
      headingDivs,
    }).exportRoot(m.root);
    targets.set(key(m.root), specRenditionAnchors(first));
  }
  const out = new Map();
  for (const m of members) {
    if (render !== null && !render.has(m.file)) continue;
    out.set(
      m.file,
      new SpecDocumentMarkdown(model, m.document, {
        documentFiles: files,
        linkTargets: targets,
        linkedMarkers,
        generatedParts,
        headingDivs,
      }).exportRoot(m.root),
    );
  }
  return out;
}

module.exports = {
  SpecSetRenditionMember,
  specRenditionAnchors,
  renderSpecDocumentSet,
};
