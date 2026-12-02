/* spec_document_set_rendition — renditions of a document set (SOM §11.11):
 * every document rendered with the file names of the others and, where a
 * link would point into another document, only when that document holds the
 * target.
 *
 * A port of `tom_som_dart_runtime/lib/src/spec_document_set_rendition.dart`.
 *
 * C conventions (shared with the rest of the runtime): owned `char *`
 * results are freed with `free`; `char **err` out-parameters receive an owned
 * message on failure (`err` may be NULL). */
#ifndef SPEC_DOCUMENT_SET_RENDITION_H
#define SPEC_DOCUMENT_SET_RENDITION_H

#include <stddef.h>

#include "som_util.h"
#include "spec_document.h"
#include "spec_document_markdown.h"
#include "spec_model.h"

/* One document of a set to render: the file name of its rendition (no path:
 * the documents of a set lie in one folder), the document, and the root it
 * populates. All borrowed. */
typedef struct {
  const char *file;             /* e.g. `tom_uam.rsp.tomspecs.md` */
  const SpecDocument *document;
  const SpecRoot *root;
} SpecSetRenditionMember;

/* Every `<a id="…"></a>` anchor of a rendition, in order of appearance, each
 * once, pushed onto `out` (initialised by the caller). */
void spec_rendition_anchors(const char *markdown, SomStrList *out);

/* The options of spec_render_document_set; a zeroed struct is the default:
 * every member rendered, markers and generated parts written, no divs. */
typedef struct {
  const SomStrList *render; /* file names: limits the second pass, and the
                             * answer, to those documents; NULL: all */
  int no_linked_markers;    /* SpecMarkdownExportOptions.no_linked_markers */
  int no_generated_parts;   /* SpecMarkdownExportOptions.no_generated_parts */
  int heading_divs;         /* SpecMarkdownExportOptions.heading_divs */
} SpecSetRenditionOptions;

/* The renditions of `members`, written into `out` (initialised by the
 * caller) keyed by their file names.
 *
 * Each document is rendered with the others' file names
 * (SpecMarkdownExportOptions.document_files) and with every document's
 * anchors (SpecMarkdownExportOptions.link_targets), so a link into another
 * document is written only when the set holds that document and its
 * rendition has the anchor: a document alone links to nothing outside
 * itself. Two passes: the first collects the anchors each rendition writes,
 * the second writes the links against them. `options` may be NULL.
 *
 * Returns 1; on an export failure returns 0 with `*err` written (when
 * non-NULL) and `out` holding the renditions made so far. */
int spec_render_document_set(const SpecModel *model,
                             const SpecSetRenditionMember *members,
                             size_t members_len,
                             const SpecSetRenditionOptions *options,
                             SomMap *out, char **err);

#endif /* SPEC_DOCUMENT_SET_RENDITION_H */
