/* spec_value_markdown — the canonical form of Markdown inside a value (SOM
 * §11.3, *Markdown inside a value*). A port of the Dart
 * `spec_value_markdown.dart`.
 *
 * `specNormalizeValueMarkdown` writes a value's Markdown in the form the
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
 * Unicode letters and numbers (the Dart SDK's tables), `\w` ASCII. */
#ifndef SPEC_VALUE_MARKDOWN_HPP
#define SPEC_VALUE_MARKDOWN_HPP

#include <functional>
#include <optional>
#include <string>

#include "spec_document.hpp"
#include "spec_model.hpp"
#include "spec_reflection.hpp"

namespace som {

/* `text` in the canonical form of value Markdown (SOM §11.3).
 *
 *   specNormalizeValueMarkdown("_Extrapolated — see x_notes.md._")
 *     // "*Extrapolated — see x_notes.md.*" */
std::string specNormalizeValueMarkdown(const std::string& text);

/* Whether the value at `path` (a form's `field`, when given) holds Markdown
 * the canonical form applies to: the text of a content leaf, a section's own
 * body or a form's preamble, unless it is an embedded member; or a form field
 * of type `String` that is no `code`, enum or reference field. A headline
 * (the reserved field `@headline`), a typed scalar, an enum value, a scalar
 * list item and a path `reflection` does not resolve are not. */
bool specValueIsMarkdown(
    const SpecReflection& reflection, const std::string& path,
    const std::optional<std::string>& field = std::nullopt);

/* A copy of `doc` with every Markdown value (specValueIsMarkdown) in its
 * canonical form: what reading the document's rendition stages (SOM §11.7),
 * so `parse(render(doc))` equals it. */
SpecDocument specCanonicalValues(const SpecModel& model,
                                 const SpecDocument& doc);

/* `markdown` (a rendition) with every bare same-document reference `[ID]` in
 * its prose written as a link to the heading's anchor: `[ID](#ID)`, or
 * `[ID](#A/B/ID)` for the one qualified anchor ending in `/ID`; `anchorOf`
 * answers the anchor, unset for none, and the reference then stays `[ID]`. */
std::string specLinkValueReferences(
    const std::string& markdown,
    const std::function<std::optional<std::string>(const std::string&)>&
        anchorOf);

} // namespace som

#endif // SPEC_VALUE_MARKDOWN_HPP
