// Renditions of a document set (SOM §11.11): every document rendered with the
// file names of the others and, where a link would point into another
// document, only when that document holds the target.

import { SpecDocument } from './spec_document';
import { SpecDocumentMarkdown } from './spec_document_markdown';
import type { SpecModel, SpecRoot } from './spec_model';

/**
 * One document of a set to render: the file name of its rendition (no path:
 * the documents of a set lie in one folder), the document, and the root it
 * populates.
 */
export class SpecSetRenditionMember {
  /**
   * @param file The rendition's file name, e.g. `tom_uam.rsp.tomspecs.md`.
   * @param document The document.
   * @param root The root the document populates.
   */
  constructor(
    readonly file: string,
    readonly document: SpecDocument,
    readonly root: SpecRoot,
  ) {}
}

/** Options of {@link renderSpecDocumentSet}. */
export interface RenderSpecDocumentSetOptions {
  /**
   * File names: limits the second pass, and the answer, to those documents;
   * the others are rendered once, for their anchors. Absent renders all.
   */
  render?: Set<string> | null;
  /** The renderer's `linkedMarkers`. Default true. */
  linkedMarkers?: boolean;
  /** The renderer's `generatedParts`. Default true. */
  generatedParts?: boolean;
  /** The renderer's `headingDivs`. Default false. */
  headingDivs?: boolean;
}

const _anchor = /<a id="([^"]+)"><\/a>/g;

/** Every `<a id="…"></a>` anchor of a rendition. */
export function specRenditionAnchors(markdown: string): Set<string> {
  const out = new Set<string>();
  for (const m of markdown.matchAll(_anchor)) out.add(m[1]);
  return out;
}

/**
 * The renditions of `members`, keyed by their file names (in member order).
 *
 * Each document is rendered with the others' file names
 * (`documentFiles`) and with every document's anchors (`linkTargets`), so a
 * link into another document is written only when the set holds that
 * document and its rendition has the anchor: a document alone links to
 * nothing outside itself. Two passes: the first collects the anchors each
 * rendition writes, the second writes the links against them.
 * `options.render` (file names) limits the second pass, and the answer, to
 * those documents. The other options are the renderer's.
 */
export function renderSpecDocumentSet(
  model: SpecModel,
  members: readonly SpecSetRenditionMember[],
  options: RenderSpecDocumentSetOptions = {},
): Map<string, string> {
  const render = options.render ?? null;
  const linkedMarkers = options.linkedMarkers !== false;
  const generatedParts = options.generatedParts !== false;
  const headingDivs = options.headingDivs === true;
  const key = (r: SpecRoot): string => r.sectionId ?? r.type;
  const files: Record<string, string> = {};
  for (const m of members) files[key(m.root)] = m.file;
  const targets = new Map<string, Set<string>>();
  for (const m of members) {
    const first = new SpecDocumentMarkdown(model, m.document, {
      documentFiles: files,
      linkedMarkers,
      generatedParts,
      headingDivs,
    }).exportRoot(m.root);
    targets.set(key(m.root), specRenditionAnchors(first));
  }
  const out = new Map<string, string>();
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
