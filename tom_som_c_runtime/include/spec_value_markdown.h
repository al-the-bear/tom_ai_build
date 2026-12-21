/* spec_value_markdown — the canonical form of Markdown inside a value (SOM
 * §11.3, *Markdown inside a value*). A port of the Dart
 * `spec_value_markdown.dart`.
 *
 * `spec_normalize_value_markdown` writes a value's Markdown in the form the
 * workspace's Markdown lint accepts, without changing what it says: compact
 * tables, `*` emphasis, same-document references as `[ID]`, bold lines as
 * lead-ins, `{name}` placeholders, autolinked URLs, single blank lines and
 * two-space list nesting. Fenced code, code spans, blockquotes (which hold the
 * review notation's comment, question and conflict blocks), the inline review
 * marks and their tokens, the reading notation's fences, attributes and
 * citation shapes, and the divs the codec writes (`refs`, `records`,
 * `rejected`) pass through as written. The result is a fixed point:
 * normalizing it again changes nothing.
 *
 * The Dart regular expressions are written here as scanners over UTF-8, with
 * their semantics: `\s` is JavaScript's white space, `\p{L}` / `\p{N}` the
 * Unicode letters and numbers (the Dart SDK's tables), `\w` ASCII. Every
 * result is owned by the caller (`free`). */
#ifndef SPEC_VALUE_MARKDOWN_H
#define SPEC_VALUE_MARKDOWN_H

#include "spec_document.h"
#include "spec_reflection.h"

/* `text` in the canonical form of value Markdown (SOM §11.3). Owned.
 *
 *   spec_normalize_value_markdown("_Extrapolated — see x_notes.md._")
 *     -> "*Extrapolated — see x_notes.md.*" */
char *spec_normalize_value_markdown(const char *text);

/* Whether the value at `path` (a form's `field`, when not NULL) holds
 * Markdown the canonical form applies to: the text of a content leaf, a
 * section's own body or a form's preamble, unless it is an embedded member;
 * or a form field of type `String` that is no `code`, `url`, enum or
 * reference field. A headline (the reserved field `@headline`), a typed scalar,
 * an enum value, a scalar list item and a path `r` does not resolve are not. */
int spec_value_is_markdown(const SpecReflection *r, const char *path,
                           const char *field);

/* Whether the value at `path` / `field` is a URL field (`Field.url`): stored
 * bare and never normalized as Markdown (SOM §11.3); `spec_url_autolink`
 * writes it, `spec_normalize_url_value` reads it. 0 for a NULL `field`. */
int spec_value_is_url(const SpecReflection *r, const char *path,
                      const char *field);

/* A URL field's value as a rendition writes it (SOM §11.4): a value that is
 * one absolute URL (`http`, `https`, `ftp`) as the autolink `<url>`, any
 * other value as it is. Owned. */
char *spec_url_autolink(const char *value);

/* A URL field's value in its stored form (SOM §11.3): an autolink `<url>`
 * that is the whole (trimmed) value is read as the bare URL; any other value
 * stays as it is. A fixed point, and the inverse of `spec_url_autolink`.
 * Owned. */
char *spec_normalize_url_value(const char *value);

/* The canonical form of the value at `path` / `field` (NULL for the node's
 * own text): a Markdown value (`spec_value_is_markdown`) normalized, a URL
 * field's value (`spec_value_is_url`) in its stored form, any other value as
 * it is. Owned. */
char *spec_canonical_value(const SpecReflection *r, const char *path,
                           const char *field, const char *value);

/* A copy of `doc` with every Markdown value (`spec_value_is_markdown`) in its
 * canonical form and every URL field's value in its stored form, written into
 * `out` (initialised by the callee; free with `spec_document_free`): what
 * reading the document's rendition stages (SOM §11.7), so `parse(render(doc))`
 * equals it. */
void spec_canonical_values(const SpecModel *model, const SpecDocument *doc,
                           SpecDocument *out);

/* The anchor a reference `[id]` links to, owned; NULL for none. */
typedef char *(*SpecValueAnchorOf)(const char *id, void *ctx);

/* `markdown` (a rendition) with every bare same-document reference `[ID]` in
 * its prose written as a link to the heading's anchor: `[ID](#ID)`, or
 * `[ID](#A/B/ID)` for the one qualified anchor ending in `/ID`; `anchor_of`
 * (with `ctx`) answers the anchor, NULL for none, and the reference then
 * stays `[ID]`. Owned. */
char *spec_link_value_references(const char *markdown,
                                 SpecValueAnchorOf anchor_of, void *ctx);

#endif /* SPEC_VALUE_MARKDOWN_H */
