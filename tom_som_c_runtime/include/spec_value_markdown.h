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

#include "spec_reflection.h"

/* `text` in the canonical form of value Markdown (SOM §11.3). Owned.
 *
 *   spec_normalize_value_markdown("_Extrapolated — see x_notes.md._")
 *     -> "*Extrapolated — see x_notes.md.*" */
char *spec_normalize_value_markdown(const char *text);

/* Whether the value at `path` (a form's `field`, when not NULL) holds
 * Markdown the canonical form applies to: a content leaf that is no embedded
 * member, or a form field of type `String` that is no `code`, enum or
 * reference field. A headline (the reserved field `@headline`), a typed
 * scalar and a path `r` does not resolve are not. */
int spec_value_is_markdown(const SpecReflection *r, const char *path,
                           const char *field);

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
