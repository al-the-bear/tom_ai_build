package somruntime

// spec_value_markdown.go — the canonical form of Markdown inside a value (SOM
// §11.3, *Markdown inside a value*), a port of the Dart runtime's
// `spec_value_markdown.dart`.
//
// SpecNormalizeValueMarkdown writes a value's Markdown in the form the
// workspace's Markdown lint accepts, without changing what it says: compact
// tables, `*` emphasis, same-document references as `[ID]`, bold lines as
// lead-ins, `{name}` placeholders, autolinked URLs, single blank lines and
// two-space list nesting. Fenced code, code spans, blockquotes (which hold the
// review notation's comment, question and conflict blocks), the inline review
// marks and their tokens, the reading notation's fences, attributes and
// citation shapes, and the divs the codec writes (`refs`, `records`,
// `rejected`) pass through as written. The result is a fixed point:
// normalizing it again changes nothing.
//
// The reference's regular expressions use lookbehind and lookahead, which
// RE2 does not have; every pattern is a hand-written scanner here, matching
// what the reference's expression matches. White space is the reference's:
// `\s` is ECMAScript white space (vmdJSSpace), `trim()` Dart's
// (vmdTrimSpace); `\p{L}` and `\p{N}` are unicode.IsLetter / IsNumber.

import (
	"strconv"
	"strings"
	"unicode"
	"unicode/utf8"
)

// SpecNormalizeValueMarkdown returns text in the canonical form of value
// Markdown (SOM §11.3).
//
//	SpecNormalizeValueMarkdown("_Extrapolated — see x_notes.md._")
//	// "*Extrapolated — see x_notes.md.*"
func SpecNormalizeValueMarkdown(text string) string {
	lines := strings.Split(text, "\n")
	kinds := vmdClassify(lines)
	inline := vmdNormalizeInline(lines, kinds)
	return strings.Join(vmdNormalizeBlocks(inline, kinds), "\n")
}

// SpecValueIsMarkdown reports whether the value at path (a form's field,
// when field is not "") holds Markdown the canonical form applies to (SOM
// §11.3, *Markdown inside a value*): the text of a content leaf, a section's
// own body or a form's preamble, unless it is an embedded member (rule 7); or
// a form field of type `String` that is no `code`, `url`, enum or reference
// field. A headline (the reserved field `@headline`), a typed scalar, an enum value, a
// scalar list item and a path reflection does not resolve are not.
func SpecValueIsMarkdown(reflection *SpecReflection, path, field string) bool {
	if field == "@headline" {
		return false
	}
	r := reflection.Resolve(path)
	if r == nil {
		return false
	}
	if field == "" {
		return r.Kind != SpecNodeKindScalar && r.Kind != SpecNodeKindEnumValue &&
			r.Kind != SpecNodeKindListItemScalar && !vmdIsEmbedded(r.Field)
	}
	if r.Kind != SpecNodeKindForm || r.Field == nil {
		return false
	}
	for _, f := range r.Field.FormFields {
		if f.Name != field {
			continue
		}
		return !f.Code && !f.URL && len(f.EnumValues) == 0 && len(f.RefersTo) == 0 &&
			strings.ReplaceAll(f.Type, "?", "") == "String"
	}
	return false
}

// SpecValueIsURL reports whether the value at path / field is a URL field
// (`Field.url`): stored bare and never normalized as Markdown (SOM §11.3);
// SpecURLAutolink writes it, SpecNormalizeURLValue reads it.
func SpecValueIsURL(reflection *SpecReflection, path, field string) bool {
	r := reflection.Resolve(path)
	if r == nil || r.Kind != SpecNodeKindForm || r.Field == nil {
		return false
	}
	for _, f := range r.Field.FormFields {
		if f.Name == field {
			return f.URL
		}
	}
	return false
}

// vmdURLEnd returns the end of the absolute URL (`http`, `https`, `ftp`) that
// starts at s[0], its body running over no white space and none of `<>` and
// the runes stop names; ok is false when s starts with no such URL.
func vmdURLEnd(s string, stop string) (end int, ok bool) {
	var k int
	switch {
	case strings.HasPrefix(s, "https://"):
		k = 8
	case strings.HasPrefix(s, "http://"):
		k = 7
	case strings.HasPrefix(s, "ftp://"):
		k = 6
	default:
		return 0, false
	}
	e := k
	for e < len(s) {
		r, n := utf8.DecodeRuneInString(s[e:])
		if vmdJSSpace(r) || r == '<' || r == '>' || strings.ContainsRune(stop, r) {
			break
		}
		e += n
	}
	return e, e > k
}

// vmdIsOneURL is `^(?:https?|ftp)://[^\s<>`…{}]+$`: one absolute URL and
// nothing else.
func vmdIsOneURL(s string) bool {
	e, ok := vmdURLEnd(s, "`…{}")
	return ok && e == len(s)
}

// SpecURLAutolink returns a URL field's value as a rendition writes it (SOM
// §11.4): a value that is one absolute URL as the autolink `<url>`, any other
// value as it is.
func SpecURLAutolink(value string) string {
	if vmdIsOneURL(value) {
		return "<" + value + ">"
	}
	return value
}

// SpecNormalizeURLValue returns a URL field's value in its stored form (SOM
// §11.3): an autolink `<url>` that is the whole value is read as the bare
// URL; any other value stays as it is. A fixed point, and the inverse of
// SpecURLAutolink.
func SpecNormalizeURLValue(value string) string {
	t := vmdTrim(value)
	if len(t) < 2 || t[0] != '<' || t[len(t)-1] != '>' {
		return value
	}
	inner := t[1 : len(t)-1]
	if e, ok := vmdURLEnd(inner, "`"); ok && e == len(inner) {
		return inner
	}
	return value
}

// SpecCanonicalValue returns the canonical form of the value at path / field
// (field "" for a content value): a Markdown value (SpecValueIsMarkdown)
// normalized, a URL field's value (SpecValueIsURL) in its stored form, any
// other value as it is.
func SpecCanonicalValue(reflection *SpecReflection, path, field, value string) string {
	if SpecValueIsMarkdown(reflection, path, field) {
		return SpecNormalizeValueMarkdown(value)
	}
	if field != "" && SpecValueIsURL(reflection, path, field) {
		return SpecNormalizeURLValue(value)
	}
	return value
}

// SpecCanonicalValues returns a copy of doc with every Markdown value
// (SpecValueIsMarkdown) in its canonical form and every URL field's value
// (SpecValueIsURL) in its stored form: what reading the document's rendition
// stages (SOM §11.7), so `Parse(ExportRoot(doc))` equals it.
func SpecCanonicalValues(model *SpecModel, doc *SpecDocument) *SpecDocument {
	out := NewSpecDocument()
	out.LoadJSON(doc.ToJSON())
	reflection := NewSpecReflection(model)
	for _, path := range out.ContentPaths() {
		if !SpecValueIsMarkdown(reflection, path, "") {
			continue
		}
		v, _ := out.Content(path)
		if c := SpecNormalizeValueMarkdown(v); c != v {
			out.SetContent(path, c)
		}
	}
	for _, path := range out.FormPaths() {
		for _, field := range out.FormFieldNames(path) {
			v, _ := out.FormField(path, field)
			if c := SpecCanonicalValue(reflection, path, field, v); c != v {
				out.SetFormField(path, field, c)
			}
		}
	}
	return out
}

// vmdIsEmbedded reports whether field is a model member annotated
// `@ContentType('Embedded', …)` (SOM §11.3 rule 7).
func vmdIsEmbedded(field *SpecField) bool {
	if field == nil {
		return false
	}
	t := field.ContentType
	if t == "" {
		if a := field.Annotation("ContentType"); a != nil {
			t, _ = a.Argument("type").(string)
		}
	}
	return t == "Embedded"
}

// SpecLinkValueReferences returns markdown (a rendition) with every bare
// same-document reference `[ID]` in its prose written as a link to the
// heading's anchor (SOM §11.3, *Markdown inside a value*): `[ID](#ID)`, or
// `[ID](#A/B/ID)` for the one qualified anchor ending in `/ID`; anchorOf
// answers the anchor, ok false for none, and the reference then stays
// `[ID]`. What the normalizer never touches is left as written, so the
// parser's normalization reads every link written here back as `[ID]`.
func SpecLinkValueReferences(markdown string, anchorOf func(id string) (string, bool)) string {
	lines := strings.Split(markdown, "\n")
	kinds := vmdClassify(lines)
	var out []string
	for i := 0; i < len(lines); {
		if kinds[i] != vmdProse {
			out = append(out, lines[i])
			i++
			continue
		}
		j := i
		for j < len(lines) && kinds[j] == vmdProse {
			j++
		}
		text := strings.Join(lines[i:j], "\n")
		if strings.Contains(text, "[") {
			text = vmdLinkReferences(text, anchorOf)
		}
		out = append(out, text)
		i = j
	}
	return strings.Join(out, "\n")
}

func vmdLinkReferences(text string, anchorOf func(id string) (string, bool)) string {
	m := &vmdMasks{}
	s := vmdMaskLiterals(text, m)
	s = vmdReplaceAll(s, vmdBareReference, func(match string, g []string) string {
		if anchor, ok := anchorOf(g[0]); ok {
			return "[" + g[0] + "](#" + anchor + ")"
		}
		return match
	})
	return m.restore(s)
}

// vmdMaskLiterals masks what the normalizer never touches inline: code
// spans, escapes, review marks and tokens, citation shapes, span attributes,
// link destinations, autolinks and allowed HTML.
func vmdMaskLiterals(text string, m *vmdMasks) string {
	s := vmdMaskCodeSpans(text, m)
	s = m.maskAll(s, vmdEscape)
	for _, re := range vmdReviewMarks {
		s = m.maskAll(s, re)
	}
	s = m.maskAll(s, vmdCitation)
	s = m.maskAll(s, vmdSpanAttributes)
	s = m.maskAll(s, vmdLinkDestination)
	s = m.maskAll(s, vmdAutolink)
	return m.maskAll(s, vmdAllowedHTML)
}

// ---------------------------------------------------------------------------
// Character classes of the reference.
// ---------------------------------------------------------------------------

// vmdJSSpace is ECMAScript's `\s` (the reference's regular expressions).
func vmdJSSpace(r rune) bool {
	switch {
	case r >= 0x09 && r <= 0x0D, r == ' ', r == 0xA0, r == 0x1680,
		r >= 0x2000 && r <= 0x200A, r == 0x2028, r == 0x2029, r == 0x202F,
		r == 0x205F, r == 0x3000, r == 0xFEFF:
		return true
	}
	return false
}

// vmdTrimSpace is Dart's `String.trim` white space.
func vmdTrimSpace(r rune) bool { return vmdJSSpace(r) || r == 0x85 }

func vmdTrim(s string) string { return strings.TrimFunc(s, vmdTrimSpace) }

// vmdWordish is `[\p{L}\p{N}_]`.
func vmdWordish(r rune) bool { return r == '_' || unicode.IsLetter(r) || unicode.IsNumber(r) }

// vmdRuneBefore returns the code point before s[i] (utf8.RuneError, false at
// the start).
func vmdRuneBefore(s string, i int) (rune, bool) {
	if i == 0 {
		return utf8.RuneError, false
	}
	r, _ := utf8.DecodeLastRuneInString(s[:i])
	return r, true
}

// vmdRuneAt returns the code point at s[i] (false at the end).
func vmdRuneAt(s string, i int) (rune, int, bool) {
	if i >= len(s) {
		return utf8.RuneError, 0, false
	}
	r, n := utf8.DecodeRuneInString(s[i:])
	return r, n, true
}

// vmdSkipSpace returns the index after the run of vmdJSSpace at s[i].
func vmdSkipSpace(s string, i int) int {
	for i < len(s) {
		r, n := utf8.DecodeRuneInString(s[i:])
		if !vmdJSSpace(r) {
			break
		}
		i += n
	}
	return i
}

func vmdAllSpace(s string) bool { return vmdSkipSpace(s, 0) == len(s) }

func vmdIsAlpha(c byte) bool { return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') }
func vmdIsDigit(c byte) bool { return c >= '0' && c <= '9' }
func vmdIsAlnum(c byte) bool { return vmdIsAlpha(c) || vmdIsDigit(c) }

// vmdIDChar is `[A-Za-z0-9_.\-]`.
func vmdIDChar(c byte) bool { return vmdIsAlnum(c) || c == '_' || c == '.' || c == '-' }

// ---------------------------------------------------------------------------
// Scanners: a matcher answers the end of a match at s[i] and its groups.
// ---------------------------------------------------------------------------

type vmdMatcher func(s string, i int) (end int, groups []string, ok bool)

// vmdReplaceAll replaces every match of m in s, scanning left to right as a
// regular expression's replaceAll does (matches never overlap).
func vmdReplaceAll(s string, m vmdMatcher, f func(match string, groups []string) string) string {
	var b strings.Builder
	last := 0
	for i := 0; i < len(s); {
		if end, g, ok := m(s, i); ok && end > i {
			b.WriteString(s[last:i])
			b.WriteString(f(s[i:end], g))
			i, last = end, end
			continue
		}
		i++
	}
	b.WriteString(s[last:])
	return b.String()
}

// vmdDelimited matches `open … close`: the first close after open.
func vmdDelimited(open, close string) vmdMatcher {
	return func(s string, i int) (int, []string, bool) {
		if !strings.HasPrefix(s[i:], open) {
			return 0, nil, false
		}
		k := strings.Index(s[i+len(open):], close)
		if k < 0 {
			return 0, nil, false
		}
		return i + len(open) + k + len(close), nil, true
	}
}

// vmdEscape is `\\[!-/:-@\[-`{-~]`.
func vmdEscape(s string, i int) (int, []string, bool) {
	if s[i] != '\\' || i+1 >= len(s) {
		return 0, nil, false
	}
	c := s[i+1]
	if (c >= '!' && c <= '/') || (c >= ':' && c <= '@') || (c >= '[' && c <= '`') || (c >= '{' && c <= '~') {
		return i + 2, nil, true
	}
	return 0, nil, false
}

// vmdReviewMarks are the inline review marks and their tokens.
var vmdReviewMarks = []vmdMatcher{
	vmdDelimited("{++", "++}"),
	vmdDelimited("{--", "--}"),
	vmdDelimited("{~~", "~~}"),
	vmdDelimited("{==", "==}"),
	vmdDelimited("{>>", "<<}"),
	// `\{[@#][^}\n]*\}`
	func(s string, i int) (int, []string, bool) {
		if s[i] != '{' || i+1 >= len(s) || (s[i+1] != '@' && s[i+1] != '#') {
			return 0, nil, false
		}
		for k := i + 2; k < len(s); k++ {
			switch s[k] {
			case '}':
				return k + 1, nil, true
			case '\n':
				return 0, nil, false
			}
		}
		return 0, nil, false
	},
}

// vmdNoParens returns the end of the run of `[^()\n]` at s[i].
func vmdNoParens(s string, i int) int {
	for i < len(s) && s[i] != '(' && s[i] != ')' && s[i] != '\n' {
		i++
	}
	return i
}

// vmdCitation is `\((?:->|<-|<~) [^()\n]*(?:\([^()\n]*\)[^()\n]*)*\)`.
func vmdCitation(s string, i int) (int, []string, bool) {
	if s[i] != '(' || i+4 > len(s) {
		return 0, nil, false
	}
	arrow := s[i+1 : i+3]
	if (arrow != "->" && arrow != "<-" && arrow != "<~") || s[i+3] != ' ' {
		return 0, nil, false
	}
	k := vmdNoParens(s, i+4)
	for k < len(s) && s[k] == '(' {
		k = vmdNoParens(s, k+1)
		if k >= len(s) || s[k] != ')' {
			return 0, nil, false
		}
		k = vmdNoParens(s, k+1)
	}
	if k < len(s) && s[k] == ')' {
		return k + 1, nil, true
	}
	return 0, nil, false
}

// vmdSpanAttributes is `\]\{[^}\n]*\}`.
func vmdSpanAttributes(s string, i int) (int, []string, bool) {
	if !strings.HasPrefix(s[i:], "]{") {
		return 0, nil, false
	}
	for k := i + 2; k < len(s); k++ {
		switch s[k] {
		case '}':
			return k + 1, nil, true
		case '\n':
			return 0, nil, false
		}
	}
	return 0, nil, false
}

// vmdSameDocumentLink is `\[([^\[\]\n]+)\]\(#([^()\s]+)\)`.
func vmdSameDocumentLink(s string, i int) (int, []string, bool) {
	if s[i] != '[' {
		return 0, nil, false
	}
	k := i + 1
	for k < len(s) && s[k] != '[' && s[k] != ']' && s[k] != '\n' {
		k++
	}
	if k == i+1 || !strings.HasPrefix(s[k:], "](#") {
		return 0, nil, false
	}
	id := s[i+1 : k]
	a := k + 3
	e := a
	for e < len(s) {
		r, n := utf8.DecodeRuneInString(s[e:])
		if r == '(' || r == ')' || vmdJSSpace(r) {
			break
		}
		e += n
	}
	if e == a || e >= len(s) || s[e] != ')' {
		return 0, nil, false
	}
	return e + 1, []string{id, s[a:e]}, true
}

// vmdLinkDestination is `\]\([^)\n]*\)`.
func vmdLinkDestination(s string, i int) (int, []string, bool) {
	if !strings.HasPrefix(s[i:], "](") {
		return 0, nil, false
	}
	for k := i + 2; k < len(s); k++ {
		switch s[k] {
		case ')':
			return k + 1, nil, true
		case '\n':
			return 0, nil, false
		}
	}
	return 0, nil, false
}

// vmdRunUntil returns the end of the run at s[i] of code points that are no
// vmdJSSpace and none of stop.
func vmdRunUntil(s string, i int, stop string) int {
	for i < len(s) {
		r, n := utf8.DecodeRuneInString(s[i:])
		if vmdJSSpace(r) || strings.ContainsRune(stop, r) {
			break
		}
		i += n
	}
	return i
}

// vmdAutolink is
// `<(?:[A-Za-z][A-Za-z0-9+.\-]{1,31}:[^\s<>]*|[^\s<>@]+@[^\s<>@]+)>`.
func vmdAutolink(s string, i int) (int, []string, bool) {
	if s[i] != '<' {
		return 0, nil, false
	}
	// A URI: a scheme of 2 to 32 characters, a colon, no white space.
	if k := i + 1; k < len(s) && vmdIsAlpha(s[k]) {
		e := k + 1
		for e < len(s) && (vmdIsAlnum(s[e]) || s[e] == '+' || s[e] == '.' || s[e] == '-') {
			e++
		}
		if n := e - k - 1; n >= 1 && n <= 31 && e < len(s) && s[e] == ':' {
			end := vmdRunUntil(s, e+1, "<>")
			if end < len(s) && s[end] == '>' {
				return end + 1, nil, true
			}
		}
	}
	// An email address.
	e := vmdRunUntil(s, i+1, "<>@")
	if e == i+1 || e >= len(s) || s[e] != '@' {
		return 0, nil, false
	}
	f := vmdRunUntil(s, e+1, "<>@")
	if f == e+1 || f >= len(s) || s[f] != '>' {
		return 0, nil, false
	}
	return f + 1, nil, true
}

// vmdAllowedHTML is
// `<!--[\s\S]*?-->|</?(?:a|br|details|summary)(?:\s[^<>]*)?/?>`, any case.
func vmdAllowedHTML(s string, i int) (int, []string, bool) {
	if s[i] != '<' {
		return 0, nil, false
	}
	if strings.HasPrefix(s[i:], "<!--") {
		if k := strings.Index(s[i+4:], "-->"); k >= 0 {
			return i + 4 + k + 3, nil, true
		}
	}
	k := i + 1
	if k < len(s) && s[k] == '/' {
		k++
	}
	for _, name := range []string{"a", "br", "details", "summary"} {
		if len(s)-k < len(name) || !vmdASCIIFold(s[k:k+len(name)], name) {
			continue
		}
		e := k + len(name)
		if r, n, ok := vmdRuneAt(s, e); ok && vmdJSSpace(r) {
			// The attributes run to the next `<` or `>`.
			f := e + n
			for f < len(s) && s[f] != '<' && s[f] != '>' {
				f++
			}
			if f < len(s) && s[f] == '>' {
				return f + 1, nil, true
			}
			continue
		}
		if e < len(s) && s[e] == '/' {
			e++
		}
		if e < len(s) && s[e] == '>' {
			return e + 1, nil, true
		}
	}
	return 0, nil, false
}

// vmdASCIIFold reports whether s equals the lower-case ASCII name in any
// case (the reference's case-insensitive match folds ASCII letters only).
func vmdASCIIFold(s, name string) bool {
	for i := 0; i < len(name); i++ {
		c := s[i]
		if c >= 'A' && c <= 'Z' {
			c += 'a' - 'A'
		}
		if c != name[i] {
			return false
		}
	}
	return true
}

// vmdPlaceholderTag is
// `(?<![\]\p{L}\p{N}])<([A-Za-z][A-Za-z0-9_.\-]*(?: [A-Za-z0-9_.\-]+)*)>`.
func vmdPlaceholderTag(s string, i int) (int, []string, bool) {
	if s[i] != '<' || i+1 >= len(s) || !vmdIsAlpha(s[i+1]) {
		return 0, nil, false
	}
	if r, ok := vmdRuneBefore(s, i); ok && (r == ']' || unicode.IsLetter(r) || unicode.IsNumber(r)) {
		return 0, nil, false
	}
	k := i + 2
	for k < len(s) && vmdIDChar(s[k]) {
		k++
	}
	for k+1 < len(s) && s[k] == ' ' && vmdIDChar(s[k+1]) {
		k += 2
		for k < len(s) && vmdIDChar(s[k]) {
			k++
		}
	}
	if k < len(s) && s[k] == '>' {
		return k + 1, []string{s[i+1 : k]}, true
	}
	return 0, nil, false
}

// vmdBareURL is `(?<![\w/:.@\-])(?:https?|ftp)://[^\s<>]+`.
func vmdBareURL(s string, i int) (int, []string, bool) {
	if i > 0 {
		c := s[i-1]
		if vmdIsAlnum(c) || c == '_' || c == '/' || c == ':' || c == '.' || c == '@' || c == '-' {
			return 0, nil, false
		}
	}
	var k int
	switch {
	case strings.HasPrefix(s[i:], "https://"):
		k = i + 8
	case strings.HasPrefix(s[i:], "http://"):
		k = i + 7
	case strings.HasPrefix(s[i:], "ftp://"):
		k = i + 6
	default:
		return 0, nil, false
	}
	e := k
	for e < len(s) {
		r, n := utf8.DecodeRuneInString(s[e:])
		if vmdJSSpace(r) || r == '<' || r == '>' || r == 0xE000 || r == 0xE001 {
			break
		}
		e += n
	}
	if e == k {
		return 0, nil, false
	}
	return e, nil, true
}

// vmdUnderscored matches `(?<![\p{L}\p{N}_])D(?![\s_])([^\n]*?[^\s_])D(?![\p{L}\p{N}_])`
// with the delimiter D (`__` or `_`).
func vmdUnderscored(d string) vmdMatcher {
	return func(s string, i int) (int, []string, bool) {
		if !strings.HasPrefix(s[i:], d) {
			return 0, nil, false
		}
		if r, ok := vmdRuneBefore(s, i); ok && vmdWordish(r) {
			return 0, nil, false
		}
		p := i + len(d)
		r, n, ok := vmdRuneAt(s, p)
		if !ok || vmdJSSpace(r) || r == '_' || r == '\n' {
			return 0, nil, false
		}
		// The shortest group whose last code point is no space or `_`,
		// followed by D and no word character.
		k := p + n
		last := r
		for {
			if !vmdJSSpace(last) && last != '_' && strings.HasPrefix(s[k:], d) {
				after, _, has := vmdRuneAt(s, k+len(d))
				if !has || !vmdWordish(after) {
					return k + len(d), []string{s[p:k]}, true
				}
			}
			r, n, ok := vmdRuneAt(s, k)
			if !ok || r == '\n' {
				return 0, nil, false
			}
			last = r
			k += n
		}
	}
}

var (
	vmdStrong   = vmdUnderscored("__")
	vmdEmphasis = vmdUnderscored("_")
)

// vmdBareReference is `(?<![\]!\\])\[([A-Za-z0-9][A-Za-z0-9_.\-]*)\](?![(\[{:])`.
func vmdBareReference(s string, i int) (int, []string, bool) {
	if s[i] != '[' || i+1 >= len(s) || !vmdIsAlnum(s[i+1]) {
		return 0, nil, false
	}
	if i > 0 && (s[i-1] == ']' || s[i-1] == '!' || s[i-1] == '\\') {
		return 0, nil, false
	}
	k := i + 2
	for k < len(s) && vmdIDChar(s[k]) {
		k++
	}
	if k >= len(s) || s[k] != ']' {
		return 0, nil, false
	}
	if k+1 < len(s) && strings.IndexByte("([{:", s[k+1]) >= 0 {
		return 0, nil, false
	}
	return k + 1, []string{s[i+1 : k]}, true
}

// ---------------------------------------------------------------------------
// Lines.
// ---------------------------------------------------------------------------

// vmdLine is what a line of a value is, for the normalizer.
type vmdLine int

const (
	// vmdProse is text the normalizer writes canonically.
	vmdProse vmdLine = iota
	// vmdCode is a fence line or a line inside fenced code: kept as written.
	vmdCode
	// vmdQuote is a blockquote line: kept as written.
	vmdQuote
	// vmdDiv is a reading-notation div fence (`:::`): kept as written.
	vmdDiv
)

// vmdIndent returns the index after up to three leading spaces of line, or
// -1 when it has more.
func vmdIndent(line string) int {
	n := 0
	for n < len(line) && line[n] == ' ' {
		n++
	}
	if n > 3 {
		return -1
	}
	return n
}

// vmdRun returns the end of the run of c at s[i].
func vmdRun(s string, i int, c byte) int {
	for i < len(s) && s[i] == c {
		i++
	}
	return i
}

// vmdFenceOpen is `^ {0,3}(`{3,}|~{3,})(.*)$`: the fence and the text after
// it.
func vmdFenceOpen(line string) (string, string, bool) {
	i := vmdIndent(line)
	if i < 0 || i >= len(line) || (line[i] != '`' && line[i] != '~') {
		return "", "", false
	}
	e := vmdRun(line, i, line[i])
	if e-i < 3 {
		return "", "", false
	}
	rest := line[e:]
	// `.` is no line terminator.
	if strings.ContainsAny(rest, "\r  ") {
		return "", "", false
	}
	return line[i:e], rest, true
}

// vmdFenceClose is `^ {0,3}(`{3,}|~{3,})\s*$`: the fence.
func vmdFenceClose(line string) (string, bool) {
	i := vmdIndent(line)
	if i < 0 || i >= len(line) || (line[i] != '`' && line[i] != '~') {
		return "", false
	}
	e := vmdRun(line, i, line[i])
	if e-i < 3 || !vmdAllSpace(line[e:]) {
		return "", false
	}
	return line[i:e], true
}

// vmdColons returns the index after `^ {0,3}:{3,}`, or -1.
func vmdColons(line string) int {
	i := vmdIndent(line)
	if i < 0 {
		return -1
	}
	e := vmdRun(line, i, ':')
	if e-i < 3 {
		return -1
	}
	return e
}

// vmdDivFence is `^ {0,3}:{3,}`.
func vmdDivFence(line string) bool { return vmdColons(line) >= 0 }

// vmdDivClose is `^ {0,3}:{3,}\s*$`.
func vmdDivClose(line string) bool {
	e := vmdColons(line)
	return e >= 0 && vmdAllSpace(line[e:])
}

// vmdQuoteLine is `^ {0,3}>`.
func vmdQuoteLine(line string) bool {
	i := vmdIndent(line)
	return i >= 0 && i < len(line) && line[i] == '>'
}

// vmdCodecDivOpen is the opening fence of a div the codec writes itself (SOM
// §11.3 rule 6): the list bodies `refs` and `records` and an import's
// `rejected` blocks —
// `^ {0,3}:{3,}\s*(?:\{\.(?:refs|records|rejected)(?:[\s}])[^}]*\}?|(?:refs|records|rejected))\s*$`.
func vmdCodecDivOpen(line string) bool {
	e := vmdColons(line)
	if e < 0 {
		return false
	}
	k := vmdSkipSpace(line, e)
	names := []string{"refs", "records", "rejected"}
	if strings.HasPrefix(line[k:], "{.") {
		for _, name := range names {
			if !strings.HasPrefix(line[k+2:], name) {
				continue
			}
			c := k + 2 + len(name)
			r, n, ok := vmdRuneAt(line, c)
			if !ok || (r != '}' && !vmdJSSpace(r)) {
				return false
			}
			rest := line[c+n:]
			// `[^}]*\}?\s*$`: at most one `}`, only white space after it.
			if b := strings.IndexByte(rest, '}'); b >= 0 {
				return vmdAllSpace(rest[b+1:])
			}
			return true
		}
		return false
	}
	for _, name := range names {
		if strings.HasPrefix(line[k:], name) {
			return vmdAllSpace(line[k+len(name):])
		}
	}
	return false
}

func vmdClassify(lines []string) []vmdLine {
	kinds := make([]vmdLine, 0, len(lines))
	fence := ""
	// Inside a div the codec writes (its fences included): kept as written,
	// the depth of the divs open in it.
	codecDiv := 0
	for _, line := range lines {
		if codecDiv > 0 {
			kinds = append(kinds, vmdDiv)
			if vmdDivClose(line) {
				codecDiv--
			} else if vmdDivFence(line) {
				codecDiv++
			}
			continue
		}
		if fence == "" && vmdCodecDivOpen(line) {
			kinds = append(kinds, vmdDiv)
			codecDiv = 1
			continue
		}
		if fence != "" {
			kinds = append(kinds, vmdCode)
			if c, ok := vmdFenceClose(line); ok && c[0] == fence[0] && len(c) >= len(fence) {
				fence = ""
			}
			continue
		}
		if f, rest, ok := vmdFenceOpen(line); ok && !(f[0] == '`' && strings.Contains(rest, "`")) {
			fence = f
			kinds = append(kinds, vmdCode)
		} else if vmdQuoteLine(line) {
			kinds = append(kinds, vmdQuote)
		} else if vmdDivFence(line) {
			kinds = append(kinds, vmdDiv)
		} else {
			kinds = append(kinds, vmdProse)
		}
	}
	return kinds
}

// ---------------------------------------------------------------------------
// Inline: each run of prose lines, its literal parts masked.
// ---------------------------------------------------------------------------

// vmdMasks holds the masked parts: `<n>`.
type vmdMasks struct{ parts []string }

func (m *vmdMasks) mask(s string) string {
	m.parts = append(m.parts, s)
	return "" + strconv.Itoa(len(m.parts)-1) + ""
}

func (m *vmdMasks) maskAll(s string, re vmdMatcher) string {
	return vmdReplaceAll(s, re, func(match string, _ []string) string { return m.mask(match) })
}

// vmdPlaceholder is `(\d+)`.
func vmdPlaceholder(s string, i int) (int, []string, bool) {
	if !strings.HasPrefix(s[i:], "") {
		return 0, nil, false
	}
	k := i + len("")
	e := k
	for e < len(s) && vmdIsDigit(s[e]) {
		e++
	}
	if e == k || !strings.HasPrefix(s[e:], "") {
		return 0, nil, false
	}
	return e + len(""), []string{s[k:e]}, true
}

func (m *vmdMasks) restore(s string) string {
	for strings.Contains(s, "") {
		changed := false
		s = vmdReplaceAll(s, vmdPlaceholder, func(match string, g []string) string {
			n, err := strconv.Atoi(g[0])
			if err != nil || n >= len(m.parts) {
				return match
			}
			changed = true
			return m.parts[n]
		})
		if !changed {
			break
		}
	}
	return s
}

func vmdNormalizeInline(lines []string, kinds []vmdLine) []string {
	var out []string
	for i := 0; i < len(lines); {
		if kinds[i] != vmdProse {
			out = append(out, lines[i])
			i++
			continue
		}
		j := i
		for j < len(lines) && kinds[j] == vmdProse {
			j++
		}
		out = append(out, strings.Split(vmdInline(strings.Join(lines[i:j], "\n")), "\n")...)
		i = j
	}
	return out
}

func vmdInline(text string) string {
	m := &vmdMasks{}
	s := vmdMaskCodeSpans(text, m)
	s = m.maskAll(s, vmdEscape)
	for _, re := range vmdReviewMarks {
		s = m.maskAll(s, re)
	}
	s = m.maskAll(s, vmdCitation)
	s = m.maskAll(s, vmdSpanAttributes)
	// A reference to a section of this document is its id in brackets.
	s = vmdReplaceAll(s, vmdSameDocumentLink, func(match string, g []string) string {
		anchor := g[1]
		if anchor[strings.LastIndex(anchor, "/")+1:] == g[0] {
			return "[" + g[0] + "]"
		}
		return match
	})
	s = m.maskAll(s, vmdLinkDestination)
	s = m.maskAll(s, vmdAutolink)
	s = m.maskAll(s, vmdAllowedHTML)
	s = vmdReplaceAll(s, vmdPlaceholderTag, func(_ string, g []string) string { return "{" + g[0] + "}" })
	s = vmdReplaceAll(s, vmdBareURL, func(match string, _ []string) string {
		url, rest := vmdTrimURL(match)
		// A schematic URL (`https://…/t/{slug}`) names no address: an
		// autolink would link to nothing, so it is left for the author (a
		// code span).
		if strings.ContainsAny(url, "…{}") {
			return match
		}
		return m.mask("<"+url+">") + rest
	})
	s = vmdReplaceAll(s, vmdStrong, func(match string, g []string) string {
		if strings.Contains(g[0], "*") {
			return match
		}
		return "**" + g[0] + "**"
	})
	s = vmdReplaceAll(s, vmdEmphasis, func(match string, g []string) string {
		if strings.Contains(g[0], "*") {
			return match
		}
		return "*" + g[0] + "*"
	})
	return m.restore(s)
}

// vmdMaskCodeSpans masks every code span (CommonMark: a backtick run closed
// by the next run of the same length); an unclosed run and an escaped
// backtick stay text.
func vmdMaskCodeSpans(s string, m *vmdMasks) string {
	var b strings.Builder
	for i := 0; i < len(s); {
		// A backslash escape outside a code span: an escaped backtick opens
		// none.
		if s[i] == '\\' && i+1 < len(s) {
			b.WriteString(s[i : i+2])
			i += 2
			continue
		}
		if s[i] != '`' {
			b.WriteByte(s[i])
			i++
			continue
		}
		n := vmdRun(s, i, '`')
		run := n - i
		k, close := n, -1
		for k < len(s) {
			if s[k] != '`' {
				k++
				continue
			}
			e := vmdRun(s, k, '`')
			if e-k == run {
				close = e
				break
			}
			k = e
		}
		if close < 0 {
			b.WriteString(s[i:n])
			i = n
		} else {
			b.WriteString(m.mask(s[i:close]))
			i = close
		}
	}
	return b.String()
}

// vmdTrimURL returns a bare URL without the punctuation that ends its
// sentence (GFM's autolink rule): trailing `.,:;!?'"*_` and a `)` the URL
// does not open.
func vmdTrimURL(url string) (string, string) {
	end := len(url)
	for end > 0 {
		c := url[end-1]
		if strings.IndexByte(".,:;!?'\"*_", c) >= 0 {
			end--
		} else if c == ')' && strings.Count(url[:end], ")") > strings.Count(url[:end], "(") {
			end--
		} else {
			break
		}
	}
	return url[:end], url[end:]
}

// ---------------------------------------------------------------------------
// Blocks: tables, lead-ins, lists and blank lines, over the prose lines.
// ---------------------------------------------------------------------------

type vmdLL struct {
	text string
	kind vmdLine
}

// vmdDelimiterRow is
// `^ {0,3}\|?\s*:?-+:?\s*(?:\|\s*:?-+:?\s*)*\|?\s*$`.
func vmdDelimiterRow(line string) bool {
	i := 0
	for i < len(line) && i < 3 && line[i] == ' ' {
		i++
	}
	if i < len(line) && line[i] == '|' {
		i++
	}
	i = vmdSkipSpace(line, i)
	cell := func(k int) int {
		if k < len(line) && line[k] == ':' {
			k++
		}
		e := vmdRun(line, k, '-')
		if e == k {
			return -1
		}
		if e < len(line) && line[e] == ':' {
			e++
		}
		return vmdSkipSpace(line, e)
	}
	if i = cell(i); i < 0 {
		return false
	}
	for i < len(line) {
		if line[i] != '|' {
			return false
		}
		j := vmdSkipSpace(line, i+1)
		if j == len(line) {
			return true
		}
		if i = cell(j); i < 0 {
			return false
		}
	}
	return true
}

// vmdBoldLine is `^\*\*(?![\s*])([^*\n]*[^\s*])\*\*$`: the label.
func vmdBoldLine(line string) (string, bool) {
	if len(line) < 5 || !strings.HasPrefix(line, "**") || !strings.HasSuffix(line, "**") {
		return "", false
	}
	label := line[2 : len(line)-2]
	if strings.ContainsAny(label, "*\n") {
		return "", false
	}
	first, _ := utf8.DecodeRuneInString(label)
	last, _ := utf8.DecodeLastRuneInString(label)
	if vmdJSSpace(first) || vmdJSSpace(last) {
		return "", false
	}
	return label, true
}

// vmdListItem is `^( *)([-*+]|\d{1,9}[.)])( +|$)`.
func vmdListItem(line string) bool {
	i := vmdRun(line, 0, ' ')
	if i >= len(line) {
		return false
	}
	switch c := line[i]; {
	case c == '-' || c == '*' || c == '+':
		i++
	case vmdIsDigit(c):
		e := i
		for e < len(line) && vmdIsDigit(line[e]) {
			e++
		}
		if e-i > 9 || e >= len(line) || (line[e] != '.' && line[e] != ')') {
			return false
		}
		i = e + 1
	default:
		return false
	}
	return i == len(line) || line[i] == ' '
}

// vmdBulletItem is `^( *)[-*+] +\S`: the indent.
func vmdBulletItem(line string) (int, bool) {
	n := vmdRun(line, 0, ' ')
	if n >= len(line) || (line[n] != '-' && line[n] != '*' && line[n] != '+') {
		return 0, false
	}
	e := vmdRun(line, n+1, ' ')
	if e == n+1 || e >= len(line) {
		return 0, false
	}
	if r, _ := utf8.DecodeRuneInString(line[e:]); vmdJSSpace(r) {
		return 0, false
	}
	return n, true
}

func vmdNormalizeBlocks(lines []string, kinds []vmdLine) []string {
	ls := make([]vmdLL, len(lines))
	for i := range lines {
		ls[i] = vmdLL{lines[i], kinds[i]}
	}
	ls = vmdTables(ls)
	ls = vmdLeadIns(ls)
	ls = vmdLists(ls)
	return vmdBlankLines(ls)
}

func vmdIsBlank(l vmdLL) bool { return l.kind == vmdProse && vmdTrim(l.text) == "" }

// vmdCells splits a table row on its unescaped pipes, the outer ones dropped.
func vmdCells(row string) []string {
	r := vmdTrim(row)
	r = strings.TrimPrefix(r, "|")
	if strings.HasSuffix(r, "|") && !strings.HasSuffix(r, `\|`) {
		r = r[:len(r)-1]
	}
	var cells []string
	var b strings.Builder
	for i := 0; i < len(r); i++ {
		switch {
		case r[i] == '\\' && i+1 < len(r):
			b.WriteByte(r[i])
			b.WriteByte(r[i+1])
			i++
		case r[i] == '|':
			cells = append(cells, vmdTrim(b.String()))
			b.Reset()
		default:
			b.WriteByte(r[i])
		}
	}
	return append(cells, vmdTrim(b.String()))
}

func vmdDelimiterCell(c string) string {
	out := "---"
	if strings.HasPrefix(c, ":") {
		out = ":" + out
	}
	if strings.HasSuffix(c, ":") {
		out += ":"
	}
	return out
}

// vmdHasPipe is `(?<!\\)\|`.
func vmdHasPipe(s string) bool {
	for i := 0; i < len(s); i++ {
		if s[i] == '|' && (i == 0 || s[i-1] != '\\') {
			return true
		}
	}
	return false
}

func vmdTables(ls []vmdLL) []vmdLL {
	var out []vmdLL
	for i := 0; i < len(ls); {
		l := ls[i]
		isTable := l.kind == vmdProse && vmdHasPipe(l.text) && i+1 < len(ls) &&
			ls[i+1].kind == vmdProse && vmdHasPipe(ls[i+1].text) &&
			vmdDelimiterRow(ls[i+1].text) &&
			len(vmdCells(l.text)) == len(vmdCells(ls[i+1].text))
		if !isTable {
			out = append(out, l)
			i++
			continue
		}
		if len(out) > 0 && !vmdIsBlank(out[len(out)-1]) {
			out = append(out, vmdLL{"", vmdProse})
		}
		delims := vmdCells(ls[i+1].text)
		for k, c := range delims {
			delims[k] = vmdDelimiterCell(c)
		}
		out = append(out,
			vmdLL{SpecMarkdownTableRow(vmdCells(l.text)), vmdProse},
			vmdLL{SpecMarkdownTableRow(delims), vmdProse})
		j := i + 2
		for j < len(ls) && ls[j].kind == vmdProse && vmdTrim(ls[j].text) != "" && vmdHasPipe(ls[j].text) {
			out = append(out, vmdLL{SpecMarkdownTableRow(vmdCells(ls[j].text)), vmdProse})
			j++
		}
		if j < len(ls) && !vmdIsBlank(ls[j]) {
			out = append(out, vmdLL{"", vmdProse})
		}
		i = j
	}
	return out
}

// vmdIsParagraphLine reports whether l can follow a bold line as the
// paragraph it heads.
func vmdIsParagraphLine(l vmdLL) bool {
	t := l.text
	return l.kind == vmdProse && vmdTrim(t) != "" &&
		!strings.HasPrefix(t, " ") && !strings.HasPrefix(t, "**") &&
		!strings.HasPrefix(t, "|") && !strings.HasPrefix(t, `\#`) &&
		!strings.HasPrefix(t, "<") && !vmdListItem(t)
}

func vmdLeadIns(ls []vmdLL) []vmdLL {
	var out []vmdLL
	for i := 0; i < len(ls); {
		l := ls[i]
		label, bold := "", false
		if l.kind == vmdProse {
			label, bold = vmdBoldLine(l.text)
		}
		startsBlock := len(out) == 0 || vmdIsBlank(out[len(out)-1])
		if bold && startsBlock {
			j := i + 1
			if j < len(ls) && vmdIsBlank(ls[j]) {
				j++
			}
			if j < len(ls) && vmdIsParagraphLine(ls[j]) {
				stop := "."
				if strings.IndexByte(".:!?", label[len(label)-1]) >= 0 {
					stop = ""
				}
				out = append(out, vmdLL{"**" + label + stop + "** " + ls[j].text, vmdProse})
				i = j + 1
				continue
			}
		}
		out = append(out, l)
		i++
	}
	return out
}

// vmdLists writes bullet lists nested by three or four spaces with two-space
// nesting, where that keeps the structure: every line of the list a bullet
// item, every indent a multiple of the unit, no level skipped.
func vmdLists(ls []vmdLL) []vmdLL {
	out := append([]vmdLL(nil), ls...)
	for i := 0; i < len(out); {
		if _, ok := vmdBulletItem(out[i].text); out[i].kind != vmdProse || !ok {
			i++
			continue
		}
		j := i
		for j < len(out) && out[j].kind == vmdProse && vmdTrim(out[j].text) != "" {
			j++
		}
		block := append([]vmdLL(nil), out[i:j]...)
		var indents []int
		safe := true
		for _, l := range block {
			n, ok := vmdBulletItem(l.text)
			if !ok {
				safe = false
				break
			}
			indents = append(indents, n)
		}
		unit := 0
		for _, n := range indents {
			if n > 0 && (unit == 0 || n < unit) {
				unit = n
			}
		}
		// Four spaces under a two-column bullet still nest; more would read
		// as indented code, so only a unit of three or four is rewritten.
		if safe && unit > 2 && unit <= 4 && indents[0] == 0 {
			level := 0
			for _, n := range indents {
				if n%unit != 0 || n/unit > level+1 {
					safe = false
				}
				level = n / unit
			}
			if safe {
				for k := range block {
					lv := indents[k] / unit
					out[i+k] = vmdLL{strings.Repeat("  ", lv) + block[k].text[indents[k]:], vmdProse}
				}
			}
		}
		i = j
	}
	return out
}

// vmdBlankLines keeps single blank lines, none at the start or the end; a
// prose line of white space alone is blank.
func vmdBlankLines(ls []vmdLL) []string {
	out := []string{}
	blank := false
	for _, l := range ls {
		if vmdIsBlank(l) {
			blank = len(out) > 0
			continue
		}
		if blank {
			out = append(out, "")
		}
		blank = false
		out = append(out, l.text)
	}
	return out
}

// ---------------------------------------------------------------------------
// The section ids a value's prose names.
// ---------------------------------------------------------------------------

// specProseReferences holds the section ids the prose of a stored value
// names, for the instance tier's prose-reference check
// (`danglingProseReference`, SOM §9) and the document set's
// (`crossProseReferenceDangling`). Read from the prose lines only, with what
// the normalizer never touches masked: fenced code, blockquotes, code spans,
// review marks, citations and divs the codec writes name nothing. Each kind of
// id in the order the value names them.
type specProseReferences struct {
	// sameDocument holds the ids of bare references `[ID]`: a section of the
	// same document.
	sameDocument []string
	// bare holds section-id shaped words written without brackets
	// (`INEN-INTE-UC-12`): upper-case segments joined by hyphens, two
	// segments at least.
	bare []string
	// links holds the links into another document, `[ID](<file>#<anchor>)`:
	// (id, file).
	links [][2]string
}

// specProseReferencesOf returns the section ids value's prose names (see
// specProseReferences).
func specProseReferencesOf(value string) specProseReferences {
	var refs specProseReferences
	lines := strings.Split(value, "\n")
	kinds := vmdClassify(lines)
	for i := 0; i < len(lines); {
		if kinds[i] != vmdProse {
			i++
			continue
		}
		j := i
		for j < len(lines) && kinds[j] == vmdProse {
			j++
		}
		m := &vmdMasks{}
		s := vmdMaskLiterals(strings.Join(lines[i:j], "\n"), m)
		vmdEachMatch(s, vmdBareReference, func(g []string) {
			refs.sameDocument = append(refs.sameDocument, g[0])
		})
		vmdEachMatch(s, vmdMaskedLink, func(g []string) {
			n, err := strconv.Atoi(g[1])
			if err != nil || n >= len(m.parts) {
				return
			}
			// `](<file>#<anchor>)`: a file before the hash names another
			// document.
			if file, ok := vmdFileLinkDestination(m.parts[n]); ok {
				refs.links = append(refs.links, [2]string{g[0], file})
			}
		})
		vmdEachMatch(s, vmdBareSectionID, func(g []string) {
			refs.bare = append(refs.bare, g[0])
		})
		i = j
	}
	return refs
}

// vmdEachMatch calls f with the groups of every match of m in s, scanning
// left to right as a regular expression's allMatches does.
func vmdEachMatch(s string, m vmdMatcher, f func(groups []string)) {
	for i := 0; i < len(s); {
		if end, g, ok := m(s, i); ok && end > i {
			f(g)
			i = end
			continue
		}
		i++
	}
}

// vmdMaskedLink is `\[([A-Za-z0-9][A-Za-z0-9_.\-]*)(\d+)`: a link
// whose destination vmdMaskLiterals masked, `[text` and the mask.
func vmdMaskedLink(s string, i int) (int, []string, bool) {
	if s[i] != '[' || i+1 >= len(s) || !vmdIsAlnum(s[i+1]) {
		return 0, nil, false
	}
	k := i + 2
	for k < len(s) && vmdIDChar(s[k]) {
		k++
	}
	if k >= len(s) {
		return 0, nil, false
	}
	end, g, ok := vmdPlaceholder(s, k)
	if !ok {
		return 0, nil, false
	}
	return end, []string{s[i+1 : k], g[0]}, true
}

// vmdFileLinkDestination matches a masked link destination against
// `^\]\(([^#()\s]+)#([^()\s]+)\)$` and returns its file part.
func vmdFileLinkDestination(dest string) (string, bool) {
	if len(dest) < 3 || !strings.HasPrefix(dest, "](") || !strings.HasSuffix(dest, ")") {
		return "", false
	}
	inner := dest[2 : len(dest)-1]
	for _, r := range inner {
		if r == '(' || r == ')' || vmdJSSpace(r) {
			return "", false
		}
	}
	hash := strings.IndexByte(inner, '#')
	if hash <= 0 || hash == len(inner)-1 {
		return "", false
	}
	return inner[:hash], true
}

// vmdBareSectionIDBefore is `[A-Za-z0-9_\-\[/#.:]`, what may not stand before a
// bare section id.
func vmdBareSectionIDBefore(c byte) bool {
	return vmdIsAlnum(c) || strings.IndexByte("_-[/#.:", c) >= 0
}

// vmdSectionIDChar is `[A-Z0-9]`.
func vmdSectionIDChar(c byte) bool { return (c >= 'A' && c <= 'Z') || vmdIsDigit(c) }

// vmdBareSectionID is
// `(?<![A-Za-z0-9_\-\[/#.:])([A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+)(?![A-Za-z0-9_\-])`:
// a section-id shaped word outside brackets, upper-case letters and digits in
// two segments at least, joined by single hyphens; a release-qualified id
// (`1.0.2:CHI-ITEM-7`) names another release's item and is not read. Backtracking never yields a
// shorter match (it would end before a character the lookahead refuses), so
// the greedy run decides.
func vmdBareSectionID(s string, i int) (int, []string, bool) {
	if s[i] < 'A' || s[i] > 'Z' || (i > 0 && vmdBareSectionIDBefore(s[i-1])) {
		return 0, nil, false
	}
	k := i + 1
	for k < len(s) && vmdSectionIDChar(s[k]) {
		k++
	}
	segments := 0
	for k+1 < len(s) && s[k] == '-' && vmdSectionIDChar(s[k+1]) {
		k += 2
		for k < len(s) && vmdSectionIDChar(s[k]) {
			k++
		}
		segments++
	}
	if segments == 0 {
		return 0, nil, false
	}
	if k < len(s) && (vmdIsAlnum(s[k]) || s[k] == '_' || s[k] == '-') {
		return 0, nil, false
	}
	return k, []string{s[i:k]}, true
}
