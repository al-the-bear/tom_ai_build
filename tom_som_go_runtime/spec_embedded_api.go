package somruntime

// spec_embedded_api.go — the SOM document API of embedded members (SOM §11.3
// rule 7, SOM §12.3 rule 8), a port of the Dart reference `spec_embedded.dart`
// (by way of the C++ and Java runtimes): the definition of a member, the
// canonical writing, the document API and the binding.
//
// A member annotated `@ContentType('Embedded', …)` holds a YAML value checked
// against a JSON Schema (the release document's dependency changes, `DEPCH`,
// a list of todos keyed by `id`, are one):
//
//   - Stored as text. A SpecDocument keeps the value as its YAML text in the
//     content store, so Content(path) answers the text and every text-level
//     tool (review marks, diffs) keeps working; Embedded answers the parsed
//     value. The `.tomspecs.yaml` codec writes it as the YAML list or mapping
//     itself, the Markdown rendition as one fenced `yaml` block
//     (EmbeddedYamlFence).
//   - Written canonically. SetEmbedded writes a value as canonical YAML
//     (WriteEmbeddedYaml): the keys of a mapping in the order its schema
//     declares them, two-space indent, block style only, strings quoted only
//     where YAML needs it — so rewriting an unchanged value changes no byte.
//     It refuses a value its schema does not accept and a stored block it
//     cannot read. A document bound to its model (SpecEmbeddedBinding) writes
//     every value of an embedded member this way.
//   - Checked as DocSpecs checks it, under the same finding names.

import (
	"fmt"
	"math"
	"regexp"
	"strings"
	"unicode/utf8"
)

// SpecEmbeddedException is an embedded value that was not read or not
// written; nothing was changed.
type SpecEmbeddedException struct {
	// Code says why: `embeddedParse` (the stored text, or the text written,
	// does not read), `embeddedMissing` (rendition text), `embeddedSchema`,
	// `embeddedDuplicateKey` or `embeddedSchemaNotFound` (the value was not
	// written) — a SpecEmbeddedCode… name.
	Code string
	// Path is the document path.
	Path string
	// Message says what went wrong.
	Message string
	// Findings are the findings behind it, in order; may be empty.
	Findings []SpecEmbeddedFinding
}

func (e *SpecEmbeddedException) Error() string { return e.Message }

// SpecEmbeddedContentOfField is the definition of a model member annotated
// `@ContentType('Embedded', …)`; nil for any other member (and for nil).
func SpecEmbeddedContentOfField(field *SpecField) *SpecEmbeddedContent {
	if field == nil {
		return nil
	}
	annotation := field.Annotation("ContentType")
	argument := func(name string) string {
		if annotation == nil {
			return ""
		}
		s, _ := annotation.Argument(name).(string)
		return s
	}
	typ := field.ContentType
	if typ == "" {
		typ = argument("type")
	}
	if typ != "Embedded" {
		return nil
	}
	shape := argument("shape")
	if shape == "" {
		shape = "value"
	}
	return &SpecEmbeddedContent{
		MediaType: argument("mediaType"),
		Schema:    argument("schema"),
		Shape:     shape,
		ItemKey:   argument("itemKey"),
	}
}

// SpecEmbeddedContentOfMeta is the definition carried by a metadata node's
// content type; nil unless it is embedded.
func SpecEmbeddedContentOfMeta(meta *SomContentTypeMeta) *SpecEmbeddedContent {
	if !meta.IsEmbedded() {
		return nil
	}
	shape := meta.Shape
	if shape == "" {
		shape = "value"
	}
	return &SpecEmbeddedContent{
		MediaType: meta.MediaType, Schema: meta.Schema, Shape: shape, ItemKey: meta.ItemKey,
	}
}

// CheckEmbeddedStored is the findings of a stored embedded value text of the
// member content in the section sectionID (the instance tier, SOM §9 phase
// 11): `embeddedMissing` for an empty value, and for rendition text
// (IsEmbeddedRenditionText) whose content is not one fenced `yaml` block
// (else its block is checked, lines counted in text); otherwise
// CheckEmbeddedYaml, lines counted in the YAML text.
func CheckEmbeddedStored(text string, content *SpecEmbeddedContent, resolver *SpecSchemaResolver,
	sectionID string) []SpecEmbeddedFinding {
	if strings.TrimSpace(text) == "" {
		return []SpecEmbeddedFinding{{SpecEmbeddedCodeMissing, "the member holds no value", 0}}
	}
	if IsEmbeddedRenditionText(text) {
		block := FindEmbeddedYamlBlock(strings.Split(text, "\n"), 1)
		if block.Problem != "" {
			return []SpecEmbeddedFinding{{SpecEmbeddedCodeMissing, block.Problem, 0}}
		}
		return CheckEmbeddedYaml(block.Content, content, resolver, sectionID, block.ContentLine)
	}
	return CheckEmbeddedYaml(text, content, resolver, sectionID, 1)
}

// ---------------------------------------------------------------------------
// The definition
// ---------------------------------------------------------------------------

// SpecEmbeddedContentAt is the definition of the embedded member at path of a
// document of model; nil when path is no embedded content leaf.
func SpecEmbeddedContentAt(model *SpecModel, path string) *SpecEmbeddedContent {
	res := NewSpecReflection(model).Resolve(path)
	if res == nil || res.Kind != SpecNodeKindContent {
		return nil
	}
	return SpecEmbeddedContentOfField(res.Field)
}

// SpecEmbeddedSectionID is the section id an embedded value at path reports
// its entries under (`DEPCH` in `DEPCH#DEP-3`): the stored id of the item it
// belongs to, else the owner's section id, else the owner's path segment.
func SpecEmbeddedSectionID(model *SpecModel, doc *SpecDocument, path string) string {
	slash := strings.LastIndexByte(path, '/')
	if slash <= 0 {
		return path
	}
	owner := path[:slash]
	if stored, ok := doc.ItemSectionID(owner); ok {
		return stored
	}
	if res := NewSpecReflection(model).Resolve(owner); res != nil {
		if res.Field != nil && res.Field.SectionID != "" {
			return res.Field.SectionID
		}
		if res.TargetClass != nil && res.TargetClass.SectionID != "" {
			return res.TargetClass.SectionID
		}
		if res.Field == nil && res.Root != nil && res.Root.SectionID != "" {
			return res.Root.SectionID
		}
	}
	return owner[strings.LastIndexByte(owner, '/')+1:]
}

// ---------------------------------------------------------------------------
// The fenced block of a rendition
// ---------------------------------------------------------------------------

// IsEmbeddedRenditionText reports whether a stored embedded value is
// rendition text rather than YAML: it holds a line opening a fence at column
// 0 (three backticks or `~~~`), which no YAML text of a value holds. Such text
// comes from a Markdown section whose content was not one fenced `yaml`
// block; it is kept as written.
func IsEmbeddedRenditionText(text string) bool {
	for _, line := range strings.Split(text, "\n") {
		if strings.HasPrefix(line, "```") || strings.HasPrefix(line, "~~~") {
			return true
		}
	}
	return false
}

// EmbeddedYamlFence is the fenced block the Markdown rendition writes for the
// stored YAML text: a `yaml` fence of backticks one longer than the longest
// run of backticks starting any line of text (at least three). Rendition text
// is written as it is.
func EmbeddedYamlFence(text string) string {
	if IsEmbeddedRenditionText(text) {
		return text
	}
	longest := 0
	for _, line := range strings.Split(text, "\n") {
		i := 0
		for i < len(line) && strings.IndexByte(" \t\n\v\f\r", line[i]) >= 0 {
			i++
		}
		n := 0
		for i+n < len(line) && line[i+n] == '`' {
			n++
		}
		if n > longest {
			longest = n
		}
	}
	width := longest + 1
	if width < 3 {
		width = 3
	}
	fence := strings.Repeat("`", width)
	return fence + "yaml\n" + text + "\n" + fence
}

// EmbeddedTextOfRendition is the stored text of a Markdown section's body
// value for an embedded member: the inner text of its one fenced `yaml`
// block, else value as written.
func EmbeddedTextOfRendition(value string) string {
	block := FindEmbeddedYamlBlock(strings.Split(value, "\n"), 1)
	if block.Problem == "" {
		return block.Content
	}
	return value
}

// ---------------------------------------------------------------------------
// Canonical writing
// ---------------------------------------------------------------------------

// EmbeddedSchemaView is the view of content's schema the canonical writing
// orders keys by; nil when the content names no schema or it is not found
// (keys then keep their given order).
func EmbeddedSchemaView(content *SpecEmbeddedContent, resolver *SpecSchemaResolver) *SpecSchemaView {
	if content == nil || content.Schema == "" {
		return nil
	}
	if resolver == nil {
		resolver = NewSpecSchemaResolver(nil, "", nil)
	}
	found := resolver.Resolve(content.Schema)
	if found == nil {
		return nil
	}
	return NewSpecSchemaView(resolver, found, content.Schema)
}

var (
	embeddedCoreNull  = regexp.MustCompile(`^(~|null|Null|NULL)$`)
	embeddedCoreBool  = regexp.MustCompile(`^(true|True|TRUE|false|False|FALSE)$`)
	embeddedCoreInt   = regexp.MustCompile(`^([-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$`)
	embeddedCoreFloat = regexp.MustCompile(
		`^([-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?|[-+]?\.(inf|Inf|INF)|\.(nan|NaN|NAN))$`)
)

// embeddedIsPlainString reports whether s is written plain: IsPlainYamlScalar
// allows it and the YAML 1.2 core schema reads it as a string.
func embeddedIsPlainString(s string) bool {
	return IsPlainYamlScalar(s) && !embeddedCoreNull.MatchString(s) &&
		!embeddedCoreBool.MatchString(s) && !embeddedCoreInt.MatchString(s) &&
		!embeddedCoreFloat.MatchString(s)
}

func embeddedKeyText(key string) string {
	if embeddedIsPlainString(key) {
		return key
	}
	return EmbeddedDoubleQuoted(key)
}

func embeddedIndentLine(line string) string {
	if line == "" {
		return ""
	}
	return "  " + line
}

func embeddedBlockReadsBack(lines []string, value string) bool {
	var b strings.Builder
	b.WriteString("_v: |-\n")
	for _, line := range lines {
		b.WriteString(embeddedIndentLine(line) + "\n")
	}
	parsed := ParseEmbeddedYaml(b.String())
	m, ok := parsed.Value.(*YamlMap)
	if !parsed.OK() || !ok {
		return false
	}
	s, ok := m.GetOr("_v").(string)
	return ok && s == value
}

func embeddedScalarLines(value interface{}) []string {
	switch t := value.(type) {
	case nil:
		return []string{"null"}
	case float64:
		if math.IsNaN(t) || math.IsInf(t, 0) {
			panic(fmt.Sprintf("%s: not a finite number", ReviewScalar(t)))
		}
		return []string{ReviewScalar(t)}
	case string:
		if embeddedIsPlainString(t) {
			return []string{t}
		}
		if IsEmbeddedBlockString(t) {
			lines := strings.Split(t, "\n")
			if embeddedBlockReadsBack(lines, t) {
				return append([]string{"|-"}, lines...)
			}
		}
		return []string{EmbeddedDoubleQuoted(t)}
	}
	return []string{ReviewScalar(value)}
}

func embeddedIsCollection(v interface{}) bool {
	switch v.(type) {
	case []interface{}, *YamlMap:
		return true
	}
	return false
}

func embeddedNonEmptyCollection(v interface{}) bool {
	switch t := v.(type) {
	case []interface{}:
		return len(t) > 0
	case *YamlMap:
		return t.Len() > 0
	}
	return false
}

// WriteEmbeddedYaml is value (the data model) as canonical YAML text, without
// a final line break (SOM §11.3 rule 7): the keys of a mapping in the order
// schema declares its `properties` (a `$ref`'d schema's first), then the keys
// it does not name in their given order; block style, two-space indent; an
// empty list `[]`, an empty mapping `{}`; `null`, `true` / `false`, an
// integer in decimal, a float as the review pass prints it; a string plain
// when IsPlainYamlScalar allows it and the YAML 1.2 core schema reads it as a
// string, a string with line breaks as a `|-` block when
// IsEmbeddedBlockString allows it (verified by reading it back), every other
// string double-quoted (EmbeddedDoubleQuoted). A mapping key is written the
// same way, never as a block. It panics for a number that is not finite.
func WriteEmbeddedYaml(value interface{}, schema *SpecSchemaView) string {
	lines := EmbeddedYamlLines(value, schema)
	if embeddedIsCollection(value) {
		return strings.Join(lines, "\n")
	}
	var b strings.Builder
	b.WriteString(lines[0])
	for _, line := range lines[1:] {
		b.WriteString("\n" + embeddedIndentLine(line))
	}
	return b.String()
}

// EmbeddedYamlLines are the canonical lines of value as a mapping value or
// list item lays them out: the first line follows `key: ` or `- `; every
// further line is indented by two by the caller.
func EmbeddedYamlLines(value interface{}, schema *SpecSchemaView) []string {
	switch t := value.(type) {
	case []interface{}:
		if len(t) == 0 {
			return []string{"[]"}
		}
		items := schema.Items()
		var out []string
		for _, item := range t {
			lines := EmbeddedYamlLines(item, items)
			out = append(out, "- "+lines[0])
			for _, line := range lines[1:] {
				out = append(out, embeddedIndentLine(line))
			}
		}
		return out
	case *YamlMap:
		if t.Len() == 0 {
			return []string{"{}"}
		}
		order := schema.PropertyOrder()
		ordered := map[string]bool{}
		var keys []string
		for _, k := range order {
			ordered[k] = true
			if t.Has(k) {
				keys = append(keys, k)
			}
		}
		for _, k := range t.Keys() {
			if !ordered[k] {
				keys = append(keys, k)
			}
		}
		var out []string
		for _, k := range keys {
			v := t.GetOr(k)
			lines := EmbeddedYamlLines(v, schema.Child(k))
			rendered := embeddedKeyText(k)
			if embeddedNonEmptyCollection(v) {
				out = append(out, rendered+":")
				for _, line := range lines {
					out = append(out, embeddedIndentLine(line))
				}
			} else {
				out = append(out, rendered+": "+lines[0])
				for _, line := range lines[1:] {
					out = append(out, embeddedIndentLine(line))
				}
			}
		}
		return out
	}
	return embeddedScalarLines(value)
}

// embeddedIsTrimSpace reports whether c is white space as Dart's and
// JavaScript's `trim` read it.
func embeddedIsTrimSpace(c rune) bool {
	return (c >= 0x09 && c <= 0x0d) || c == 0x20 || c == 0x85 || c == 0xa0 ||
		c == 0x1680 || (c >= 0x2000 && c <= 0x200a) || c == 0x2028 ||
		c == 0x2029 || c == 0x202f || c == 0x205f || c == 0x3000 || c == 0xfeff
}

// IsEmbeddedBlockString reports whether the string s may be written as a `|-`
// block: it holds a line break and does not end with one; no control
// character but line break and tab; its first non-empty line does not start
// with a space; no line is made of white space alone.
func IsEmbeddedBlockString(s string) bool {
	if !strings.Contains(s, "\n") || strings.HasSuffix(s, "\n") {
		return false
	}
	for _, c := range embeddedRunes(s) {
		if c == 0x0a || c == 0x09 {
			continue
		}
		if c < 0x20 || (c >= 0x7f && c <= 0x9f) || c == 0xfeff || c == 0x2028 || c == 0x2029 {
			return false
		}
	}
	lines := strings.Split(s, "\n")
	for _, line := range lines {
		if line == "" {
			continue
		}
		white := true
		for _, c := range embeddedRunes(line) {
			if !embeddedIsTrimSpace(c) {
				white = false
				break
			}
		}
		if white {
			return false
		}
	}
	for _, line := range lines {
		if line != "" {
			return line[0] != ' '
		}
	}
	return true
}

// embeddedRunes are the code points of s; a stray byte is read as itself.
func embeddedRunes(s string) []rune {
	var out []rune
	for i := 0; i < len(s); {
		r, size := utf8.DecodeRuneInString(s[i:])
		if r == utf8.RuneError && size == 1 {
			r = rune(s[i])
		}
		out = append(out, r)
		i += size
	}
	return out
}

// EmbeddedDoubleQuoted is s as a double-quoted YAML scalar.
func EmbeddedDoubleQuoted(s string) string {
	var b strings.Builder
	b.WriteByte('"')
	for i := 0; i < len(s); {
		r, size := utf8.DecodeRuneInString(s[i:])
		if r == utf8.RuneError && size == 1 {
			r = rune(s[i])
		}
		switch r {
		case '"':
			b.WriteString(`\"`)
		case '\\':
			b.WriteString(`\\`)
		case '\n':
			b.WriteString(`\n`)
		case '\t':
			b.WriteString(`\t`)
		case '\r':
			b.WriteString(`\r`)
		case '\b':
			b.WriteString(`\b`)
		case '\f':
			b.WriteString(`\f`)
		default:
			if r < 0x20 || (r >= 0x7f && r <= 0x9f) || r == 0xfeff || r == 0x2028 || r == 0x2029 {
				fmt.Fprintf(&b, `\u%04x`, r)
			} else {
				b.WriteString(s[i : i+size])
			}
		}
		i += size
	}
	b.WriteByte('"')
	return b.String()
}

// EmbeddedKeyString is an item key value as the address and the messages
// write it, as Dart's string interpolation prints it.
func EmbeddedKeyString(v interface{}) string {
	switch t := v.(type) {
	case nil:
		return "null"
	case string:
		return t
	case []interface{}:
		parts := make([]string, len(t))
		for i, e := range t {
			parts[i] = EmbeddedKeyString(e)
		}
		return "[" + strings.Join(parts, ", ") + "]"
	case *YamlMap:
		parts := make([]string, 0, t.Len())
		for _, k := range t.Keys() {
			parts = append(parts, k+": "+EmbeddedKeyString(t.GetOr(k)))
		}
		return "{" + strings.Join(parts, ", ") + "}"
	}
	return ReviewScalar(v)
}

// ---------------------------------------------------------------------------
// The API on SpecDocument
// ---------------------------------------------------------------------------

func embeddedParseFindings(p *SpecEmbeddedParse) []SpecEmbeddedFinding {
	out := make([]SpecEmbeddedFinding, 0, len(p.Errors))
	for _, e := range p.Errors {
		out = append(out, SpecEmbeddedFinding{SpecEmbeddedCodeParse, e.Message, e.Line})
	}
	return out
}

// SpecEmbedded is the parsed value at path (lists, maps, strings, numbers,
// booleans, nil) and whether the path holds one. A *SpecEmbeddedException
// `embeddedParse`, or `embeddedMissing` for rendition text, when the stored
// text does not read.
func SpecEmbedded(doc *SpecDocument, path string) (interface{}, bool, error) {
	text := doc.ContentOr(path)
	if text == "" {
		return nil, false, nil
	}
	if IsEmbeddedRenditionText(text) {
		return nil, false, &SpecEmbeddedException{Code: SpecEmbeddedCodeMissing, Path: path,
			Message: "the stored text is not YAML but a section body that is not one fenced yaml block"}
	}
	parsed := ParseEmbeddedYaml(text)
	if !parsed.OK() {
		return nil, false, &SpecEmbeddedException{Code: SpecEmbeddedCodeParse, Path: path,
			Message: parsed.Errors[0].Message, Findings: embeddedParseFindings(parsed)}
	}
	return parsed.Value, true, nil
}

// EmbeddedRefusing is the findings that refuse a write: every one but
// `embeddedSchemaUnsupported`.
func EmbeddedRefusing(findings []SpecEmbeddedFinding) []SpecEmbeddedFinding {
	var out []SpecEmbeddedFinding
	for _, f := range findings {
		if f.Code != SpecEmbeddedCodeSchemaUnsupported {
			out = append(out, f)
		}
	}
	return out
}

// SpecSetEmbedded writes value at the embedded member path of a document of
// model as canonical YAML (keys in its schema's order). Every runtime writer
// of an embedded value goes through here. Refused with a
// *SpecEmbeddedException, nothing written: `embeddedParse` when the text
// stored there does not read; `embeddedSchema`, `embeddedDuplicateKey` or
// `embeddedSchemaNotFound` when value does not pass CheckEmbeddedValue (an
// unsupported keyword alone does not refuse it). schemas finds the schema
// (nil: the bundled copies). An error too when path is no embedded member.
func SpecSetEmbedded(doc *SpecDocument, path string, value interface{}, model *SpecModel,
	schemas *SpecSchemaResolver) error {
	def := SpecEmbeddedContentAt(model, path)
	if def == nil {
		return fmt.Errorf("%s: is no embedded member", path)
	}
	if existing := doc.ContentOr(path); existing != "" {
		rendition := IsEmbeddedRenditionText(existing)
		var parsed *SpecEmbeddedParse
		if !rendition {
			parsed = ParseEmbeddedYaml(existing)
		}
		if rendition || !parsed.OK() {
			var findings []SpecEmbeddedFinding
			if !rendition {
				findings = embeddedParseFindings(parsed)
			}
			return &SpecEmbeddedException{Code: SpecEmbeddedCodeParse, Path: path,
				Message: "the stored block does not parse; it is not overwritten", Findings: findings}
		}
	}
	if schemas == nil {
		schemas = NewSpecSchemaResolver(nil, "", nil)
	}
	refusing := EmbeddedRefusing(CheckEmbeddedValue(value, def, schemas,
		SpecEmbeddedSectionID(model, doc, path), nil))
	if len(refusing) > 0 {
		return &SpecEmbeddedException{Code: refusing[0].Code, Path: path,
			Message: refusing[0].Message, Findings: refusing}
	}
	doc.setContentRaw(path, WriteEmbeddedYaml(value, EmbeddedSchemaView(def, schemas)))
	return nil
}

// SpecEmbeddedEntry is the entry of the list at the embedded member path whose
// item key value is key (the `DEPCH#DEP-3` address); nil when none has it. An
// error when the member has no item key or the stored text does not read.
func SpecEmbeddedEntry(doc *SpecDocument, path, key string, model *SpecModel) (*YamlMap, error) {
	def := SpecEmbeddedContentAt(model, path)
	if def == nil || def.ItemKey == "" {
		return nil, fmt.Errorf("%s: is no embedded list with a key", path)
	}
	value, _, err := SpecEmbedded(doc, path)
	if err != nil {
		return nil, err
	}
	list, ok := value.([]interface{})
	if !ok {
		return nil, nil
	}
	for _, entry := range list {
		m, ok := entry.(*YamlMap)
		if !ok {
			continue
		}
		if v, ok := m.Get(def.ItemKey); ok && EmbeddedKeyString(v) == key {
			return m, nil
		}
	}
	return nil, nil
}

// Embedded is the parsed embedded value at path (SpecEmbedded).
func (d *SpecDocument) Embedded(path string) (interface{}, bool, error) {
	return SpecEmbedded(d, path)
}

// SetEmbedded writes value at the embedded member path of a document of
// model as canonical YAML, checked against its schema (schemas nil: the
// bundled copies) — SpecSetEmbedded.
func (d *SpecDocument) SetEmbedded(path string, value interface{}, model *SpecModel,
	schemas *SpecSchemaResolver) error {
	return SpecSetEmbedded(d, path, value, model, schemas)
}

// EmbeddedEntry is the entry of the embedded list at path whose item key
// value is key; nil when none has it (SpecEmbeddedEntry).
func (d *SpecDocument) EmbeddedEntry(path, key string, model *SpecModel) (*YamlMap, error) {
	return SpecEmbeddedEntry(d, path, key, model)
}

// ---------------------------------------------------------------------------
// Every writer through the canonical writing
// ---------------------------------------------------------------------------

// EmbeddedSameMarks reports whether a and b hold the same review marks,
// markup for markup.
func EmbeddedSameMarks(a, b string) bool {
	if !strings.Contains(a, "{") && !strings.Contains(b, "{") {
		return true
	}
	ma, mb := reviewMarks(a), reviewMarks(b)
	if len(ma) != len(mb) {
		return false
	}
	for i := range ma {
		if ma[i].markup != mb[i].markup {
			return false
		}
	}
	return true
}

// EmbeddedCanonicalText is the canonical text of text at path of a document
// of model, for the writers that carry a value over as it is (a rename of an
// id, a merge of review copies, a strip of the notation): the canonical
// writing when path is an embedded member, text reads as YAML and every
// review mark in it stays as written; ok false otherwise. schemas nil: the
// bundled copies.
func EmbeddedCanonicalText(model *SpecModel, path, text string, schemas *SpecSchemaResolver) (string, bool) {
	def := SpecEmbeddedContentAt(model, path)
	if def == nil || text == "" || IsEmbeddedRenditionText(text) {
		return "", false
	}
	parsed := ParseEmbeddedYaml(text)
	if !parsed.OK() {
		return "", false
	}
	if schemas == nil {
		schemas = NewSpecSchemaResolver(nil, "", nil)
	}
	out := WriteEmbeddedYaml(parsed.Value, EmbeddedSchemaView(def, schemas))
	if !EmbeddedSameMarks(text, out) {
		return "", false
	}
	return out, true
}

// ---------------------------------------------------------------------------
// The binding
// ---------------------------------------------------------------------------

// SpecEmbeddedBinding is the embedded members of a document's model, bound to
// the document (SpecDocument.SetEmbeddedBinding) so that every write of one
// goes through the canonical writing (SOM §11.3 rule 7). With a binding,
// SpecDocument.SetContent reads a non-empty value written at an embedded
// member as YAML, checks it against the member's schema and stores it
// canonically (Canonical); a value that does not read or does not pass is
// refused with a *SpecEmbeddedException and nothing is written.
// SpecDocument's FromYaml binds a document whose tree has an embedded member
// (NewSpecEmbeddedBindingOfTree).
type SpecEmbeddedBinding struct {
	model   *SpecModel
	tree    *SomMetaTree
	schemas *SpecSchemaResolver
	defs    map[string]*SpecEmbeddedContent
}

// NewSpecEmbeddedBinding binds model's embedded members; schemas nil: the
// bundled copies.
func NewSpecEmbeddedBinding(model *SpecModel, schemas *SpecSchemaResolver) *SpecEmbeddedBinding {
	if schemas == nil {
		schemas = NewSpecSchemaResolver(nil, "", nil)
	}
	return &SpecEmbeddedBinding{model: model, schemas: schemas, defs: map[string]*SpecEmbeddedContent{}}
}

// NewSpecEmbeddedBindingOfTree binds the embedded members of the root tree
// describes.
func NewSpecEmbeddedBindingOfTree(tree *SomMetaTree, schemas *SpecSchemaResolver) *SpecEmbeddedBinding {
	if schemas == nil {
		schemas = NewSpecSchemaResolver(nil, "", nil)
	}
	return &SpecEmbeddedBinding{tree: tree, schemas: schemas, defs: map[string]*SpecEmbeddedContent{}}
}

// SpecTreeHasEmbedded reports whether tree holds an embedded member anywhere.
func SpecTreeHasEmbedded(tree *SomMetaTree) bool {
	seen := map[*SomMetaNode]bool{}
	var has func(n *SomMetaNode) bool
	has = func(n *SomMetaNode) bool {
		if n == nil || seen[n] {
			return false
		}
		seen[n] = true
		if n.ContentType.IsEmbedded() {
			return true
		}
		for _, c := range n.Children {
			if !c.Recursive && has(c) {
				return true
			}
		}
		return n.ElementNode != nil && has(n.ElementNode)
	}
	return tree != nil && has(tree.Root)
}

// Model is the model whose members are bound; nil for a binding of a tree.
func (b *SpecEmbeddedBinding) Model() *SpecModel { return b.model }

// Tree is the tree whose members are bound; nil for a binding of a model.
func (b *SpecEmbeddedBinding) Tree() *SomMetaTree { return b.tree }

// Schemas finds the members' JSON Schemas.
func (b *SpecEmbeddedBinding) Schemas() *SpecSchemaResolver { return b.schemas }

// ContentAt is the definition of the embedded member at path; nil for any
// other path.
func (b *SpecEmbeddedBinding) ContentAt(path string) *SpecEmbeddedContent {
	if def, ok := b.defs[path]; ok {
		return def
	}
	var def *SpecEmbeddedContent
	if b.model != nil {
		def = SpecEmbeddedContentAt(b.model, path)
	} else if node := b.tree.ByPath(path); node != nil && node.Kind == SomMetaKindContent {
		def = SpecEmbeddedContentOfMeta(node.ContentType)
	}
	b.defs[path] = def
	return def
}

// SectionIDAt is the section id the entries of the member at path are
// addressed under.
func (b *SpecEmbeddedBinding) SectionIDAt(doc *SpecDocument, path string) string {
	if b.model != nil {
		return SpecEmbeddedSectionID(b.model, doc, path)
	}
	slash := strings.LastIndexByte(path, '/')
	if slash <= 0 {
		return path
	}
	owner := path[:slash]
	if stored, ok := doc.ItemSectionID(owner); ok {
		return stored
	}
	if node := b.tree.ByPath(owner); node != nil {
		if node.SectionID != "" {
			return node.SectionID
		}
		if node.ClassSectionID != "" {
			return node.ClassSectionID
		}
	}
	return owner[strings.LastIndexByte(owner, '/')+1:]
}

// Canonical is the canonical text of text written at the embedded member path
// of doc, checked as SpecSetEmbedded checks a value; text itself when path is
// no embedded member. A *SpecEmbeddedException `embeddedParse` when text is
// not YAML or a review mark in it stands outside a text value;
// `embeddedSchema`, `embeddedDuplicateKey` or `embeddedSchemaNotFound` when
// the value does not pass.
func (b *SpecEmbeddedBinding) Canonical(doc *SpecDocument, path, text string) (string, error) {
	def := b.ContentAt(path)
	if def == nil {
		return text, nil
	}
	if IsEmbeddedRenditionText(text) {
		return "", &SpecEmbeddedException{Code: SpecEmbeddedCodeParse, Path: path,
			Message: "the value is a section body, not YAML"}
	}
	parsed := ParseEmbeddedYaml(text)
	if !parsed.OK() {
		return "", &SpecEmbeddedException{Code: SpecEmbeddedCodeParse, Path: path,
			Message: parsed.Errors[0].Message, Findings: embeddedParseFindings(parsed)}
	}
	refusing := EmbeddedRefusing(CheckEmbeddedValue(parsed.Value, def, b.schemas,
		b.SectionIDAt(doc, path), parsed.LineOf))
	if len(refusing) > 0 {
		return "", &SpecEmbeddedException{Code: refusing[0].Code, Path: path,
			Message: refusing[0].Message, Findings: refusing}
	}
	out := WriteEmbeddedYaml(parsed.Value, EmbeddedSchemaView(def, b.schemas))
	if !EmbeddedSameMarks(text, out) {
		return "", &SpecEmbeddedException{Code: SpecEmbeddedCodeParse, Path: path,
			Message: "a review mark stands outside a text value of the YAML; the value " +
				"cannot be written canonically"}
	}
	return out, nil
}

// embeddedValueOfYamlNode is the data-model value of a node of the full YAML
// reader; an error for a map key that is not a string.
func embeddedValueOfYamlNode(node *YamlNode) (interface{}, error) {
	switch node.Kind {
	case YamlNodeMap:
		out := NewYamlMap()
		for _, e := range node.Entries {
			key, ok := e.Key.Value.(string)
			if e.Key.Kind != YamlNodeScalar || !ok {
				return nil, fmt.Errorf("a map key is not a string")
			}
			v, err := embeddedValueOfYamlNode(e.Value)
			if err != nil {
				return nil, err
			}
			out.Set(key, v)
		}
		return out, nil
	case YamlNodeSeq:
		out := make([]interface{}, 0, len(node.Items))
		for _, item := range node.Items {
			v, err := embeddedValueOfYamlNode(item)
			if err != nil {
				return nil, err
			}
			out = append(out, v)
		}
		return out, nil
	}
	return node.Value, nil
}
