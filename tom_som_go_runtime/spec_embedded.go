package somruntime

// spec_embedded.go — embedded sections as DocSpecs checks them (SOM §11.3 rule
// 7; DocSpecs specification, Embedded YAML), a port of the DocSpecs side of
// `tom_som_dart_runtime/lib/src/spec_embedded.dart` (and the TypeScript
// `spec_embedded.ts`): the `content:` block of a section type with
// `format: yaml` (SpecEmbeddedContent), the one fenced `yaml` block of a
// section (FindEmbeddedYamlBlock), its YAML read into the JSON data model
// with each node's line (ParseEmbeddedYaml) and the checks (CheckEmbeddedYaml,
// CheckEmbeddedValue) under the DocSpecs finding names: `embeddedMissing`,
// `embeddedParse`, `embeddedSchema`, `embeddedDuplicateKey`,
// `embeddedSchemaNotFound`, the runtime's own `embeddedSchemaUnsupported`,
// and the warning `embeddedComments`.
//
// The value is read as DocSpecs reads it: YAML 1.2 with the core schema,
// aliases expanded, a date kept as the string written, a map key that is not
// a string a parse finding. Review marks inside a string are part of the
// string and are checked as written.
//
// The SOM side of embedded members (a model member annotated
// `@ContentType('Embedded', …)`: setEmbedded, the canonical writing, the
// bound document) is not ported to this runtime yet.

import (
	"errors"
	"regexp"
	"strconv"
	"strings"
)

// The embedded finding codes, as DocSpecs names them (each is also a
// DocSpecsViolation rule).
const (
	SpecEmbeddedCodeMissing           = "embeddedMissing"
	SpecEmbeddedCodeParse             = "embeddedParse"
	SpecEmbeddedCodeSchema            = "embeddedSchema"
	SpecEmbeddedCodeDuplicateKey      = "embeddedDuplicateKey"
	SpecEmbeddedCodeSchemaNotFound    = "embeddedSchemaNotFound"
	SpecEmbeddedCodeSchemaUnsupported = "embeddedSchemaUnsupported"
	SpecEmbeddedCodeComments          = "embeddedComments"
)

// SpecEmbeddedShapes are the shapes a value's top level may take.
var SpecEmbeddedShapes = []string{"list", "map", "value"}

// SpecEmbeddedDocSpecsKeys are the keys a DocSpecs `content:` block may hold,
// in the order the refusals name them.
var SpecEmbeddedDocSpecsKeys = []string{"media-type", "schema", "shape", "item-key"}

// SpecEmbeddedContent is what the YAML of an embedded section must be: the
// `content:` block of a DocSpecs section type with `format: yaml`.
type SpecEmbeddedContent struct {
	// MediaType is the content's media type, e.g.
	// `application/vnd.tom.tomspecs.dependency-changes+yaml`.
	MediaType string
	// Schema is the JSON Schema the value satisfies: a `$id` or a path
	// relative to the DocSpecs schema file; "" when the member names none.
	Schema string
	// Shape is the top level: `list`, `map` or `value` (any value, the
	// default when "").
	Shape string
	// ItemKey is, with Shape `list`, the key whose value identifies an entry.
	ItemKey string
}

func (c *SpecEmbeddedContent) shape() string {
	if c.Shape == "" {
		return "value"
	}
	return c.Shape
}

// SpecEmbeddedContentFromDocSpecs reads the DocSpecs `content:` block yaml of
// section type typeName (DocSpecs specification, The `content:` block). The
// error names the type for an unknown key, a missing `media-type` or
// `schema`, a `shape` other than `list`, `map` or `value`, and an `item-key`
// without `shape: list`.
func SpecEmbeddedContentFromDocSpecs(typeName string, yaml *YamlMap) (*SpecEmbeddedContent, error) {
	fail := func(message string) error {
		return errors.New("Section type '" + typeName + "': content: " + message)
	}
	known := map[string]bool{}
	for _, k := range SpecEmbeddedDocSpecsKeys {
		known[k] = true
	}
	var unknown []string
	for _, k := range yaml.Keys() {
		if !known[k] {
			unknown = append(unknown, "'"+k+"'")
		}
	}
	if len(unknown) > 0 {
		plural := "s"
		if len(unknown) == 1 {
			plural = ""
		}
		return nil, fail("unknown key" + plural + " " + strings.Join(unknown, ", ") +
			" (known: " + strings.Join(SpecEmbeddedDocSpecsKeys, ", ") + ")")
	}
	required := func(key string) (string, error) {
		value, ok := yaml.GetOr(key).(string)
		if !ok || strings.TrimSpace(value) == "" {
			return "", fail("'" + key + "' is required and must be a string")
		}
		return strings.TrimSpace(value), nil
	}
	mediaType, err := required("media-type")
	if err != nil {
		return nil, err
	}
	schema, err := required("schema")
	if err != nil {
		return nil, err
	}
	shape := "value"
	if shapeValue := yaml.GetOr("shape"); shapeValue != nil {
		s, ok := shapeValue.(string)
		valid := false
		for _, known := range SpecEmbeddedShapes {
			if ok && s == known {
				valid = true
			}
		}
		if !valid {
			return nil, fail("shape '" + specSchemaText(shapeValue) + "' is not one of list, map, value")
		}
		shape = s
	}
	itemKey := ""
	if itemKeyValue := yaml.GetOr("item-key"); itemKeyValue != nil {
		s, ok := itemKeyValue.(string)
		if !ok || strings.TrimSpace(s) == "" {
			return nil, fail("'item-key' must be a string")
		}
		if shape != "list" {
			return nil, fail("'item-key' is allowed only with 'shape: list'")
		}
		itemKey = strings.TrimSpace(s)
	}
	return &SpecEmbeddedContent{MediaType: mediaType, Schema: schema, Shape: shape, ItemKey: itemKey}, nil
}

// SpecEmbeddedEntryAddress is the address of the list entry whose item key
// value is keyValue in the section sectionID: `<SECTION-ID>#<key value>`
// (`DEPCH#DEP-3`).
func SpecEmbeddedEntryAddress(sectionID, keyValue string) string {
	return sectionID + "#" + keyValue
}

// ---------------------------------------------------------------------------
// The fenced block of a rendition
// ---------------------------------------------------------------------------

// SpecEmbeddedBlock is the fenced `yaml` block of an embedded section's text:
// its content and the line of its first content line; or why the text holds
// no single block.
type SpecEmbeddedBlock struct {
	// Content is the YAML between the fences.
	Content string
	// ContentLine is the line (1-based, in the numbering the caller gave) of
	// Content's first line.
	ContentLine int
	// Problem says why there is no single block; "" when there is one.
	Problem string
}

var embeddedFenceOpenRE = regexp.MustCompile("^ {0,3}(`{3,}|~{3,})\\s*([^\\s`]*)")

// FindEmbeddedYamlBlock finds the one fenced `yaml` block of an embedded
// section's text lines (the DocSpecs specification, Embedded YAML: exactly
// one block whose language is `yaml`, nothing beside it but blank lines), or
// says why there is none. firstLine is the line number of lines[0].
func FindEmbeddedYamlBlock(lines []string, firstLine int) SpecEmbeddedBlock {
	type block struct {
		start, end int
		language   string
	}
	var blocks []block
	i := 0
	outside := false
	for i < len(lines) {
		m := embeddedFenceOpenRE.FindStringSubmatch(lines[i])
		if m == nil {
			if strings.TrimSpace(lines[i]) != "" {
				outside = true
			}
			i++
			continue
		}
		fence := m[1]
		language := strings.ToLower(m[2])
		closing := regexp.MustCompile("^ {0,3}" + regexp.QuoteMeta(fence[:1]) +
			"{" + strconv.Itoa(len(fence)) + ",}\\s*$")
		end := i + 1
		for end < len(lines) && !closing.MatchString(lines[end]) {
			end++
		}
		if end >= len(lines) {
			return SpecEmbeddedBlock{Problem: "the fenced block opened on line " +
				strconv.Itoa(firstLine+i) + " is never closed"}
		}
		blocks = append(blocks, block{i, end, language})
		i = end + 1
	}
	var yamlBlocks []block
	for _, b := range blocks {
		if b.language == "yaml" {
			yamlBlocks = append(yamlBlocks, b)
		}
	}
	if len(yamlBlocks) == 0 {
		return SpecEmbeddedBlock{Problem: "the section holds no fenced yaml block"}
	}
	if len(yamlBlocks) > 1 {
		return SpecEmbeddedBlock{Problem: "the section holds " + strconv.Itoa(len(yamlBlocks)) +
			" fenced yaml blocks; it must hold exactly one"}
	}
	if len(blocks) > 1 || outside {
		return SpecEmbeddedBlock{Problem: "the section holds text beside its fenced yaml " +
			"block; it must hold the block alone"}
	}
	b := yamlBlocks[0]
	return SpecEmbeddedBlock{
		Content:     strings.Join(lines[b.start+1:b.end], "\n"),
		ContentLine: firstLine + b.start + 1,
	}
}

// ---------------------------------------------------------------------------
// Parsing
// ---------------------------------------------------------------------------

// SpecEmbeddedParseError is one reason an embedded YAML text does not read:
// the message and its 1-based line (0: not known). A message from the YAML
// reader itself is the reader's own and differs between runtimes; the line
// is the contract.
type SpecEmbeddedParseError struct {
	Message string
	Line    int
}

// SpecEmbeddedParse is an embedded YAML text read into the JSON data model.
type SpecEmbeddedParse struct {
	// Value is the value: *YamlMap (string keys, in the order written),
	// []interface{}, strings, numbers (int, float64), bools and nil. nil too
	// when Errors is not empty.
	Value interface{}
	// Lines holds the line (1-based, in the text) of each node, by its JSON
	// Pointer ("" the root, `/0/provider`).
	Lines map[string]int
	// Errors say why the text does not read, in order.
	Errors []SpecEmbeddedParseError
	// CommentLine is the line (1-based) of the first YAML comment; 0 when
	// there is none.
	CommentLine int
}

// OK reports whether the text reads.
func (p *SpecEmbeddedParse) OK() bool {
	return len(p.Errors) == 0
}

// LineOf is the line of the node at pointer, else of its nearest ancestor
// that has one; 0 when none has.
func (p *SpecEmbeddedParse) LineOf(pointer string) int {
	current := pointer
	for {
		if line, ok := p.Lines[current]; ok {
			return line
		}
		if current == "" {
			return 0
		}
		current = current[:strings.LastIndexByte(current, '/')]
	}
}

// ParseEmbeddedYaml reads the YAML text of an embedded value (YAML 1.2 core
// schema, aliases expanded, dates kept as the string written). A map key that
// is not a string is an error at its line.
func ParseEmbeddedYaml(text string) *SpecEmbeddedParse {
	node, err := ParseYamlNode(text)
	if err != nil {
		line := 0
		if se, ok := err.(*YamlSyntaxError); ok {
			line = se.Line
		}
		return &SpecEmbeddedParse{
			Lines:  map[string]int{},
			Errors: []SpecEmbeddedParseError{{"the YAML does not parse: " + err.Error(), line}},
		}
	}
	var scalarSpans [][2]int
	var errs []SpecEmbeddedParseError
	lines := map[string]int{}
	var convert func(n *YamlNode, pointer string) interface{}
	convert = func(n *YamlNode, pointer string) interface{} {
		lines[pointer] = n.Line + 1
		switch n.Kind {
		case YamlNodeMap:
			result := NewYamlMap()
			for _, e := range n.Entries {
				if e.Key.Kind == YamlNodeScalar {
					scalarSpans = append(scalarSpans, [2]int{e.Key.Start, e.Key.End})
				}
				key, ok := e.Key.Value.(string)
				if e.Key.Kind != YamlNodeScalar || !ok {
					errs = append(errs, SpecEmbeddedParseError{
						"map key " + strings.TrimSpace(text[e.Key.Start:e.Key.End]) + " is not a string",
						e.Key.Line + 1,
					})
					continue
				}
				result.Set(key, convert(e.Value, pointer+"/"+specEscapePointer(key)))
			}
			return result
		case YamlNodeSeq:
			out := make([]interface{}, len(n.Items))
			for i, item := range n.Items {
				out[i] = convert(item, pointer+"/"+strconv.Itoa(i))
			}
			return out
		}
		scalarSpans = append(scalarSpans, [2]int{n.Start, n.End})
		return n.Value
	}
	value := convert(node, "")
	if len(errs) > 0 {
		return &SpecEmbeddedParse{Lines: lines, Errors: errs}
	}
	return &SpecEmbeddedParse{
		Value:       value,
		Lines:       lines,
		CommentLine: embeddedFirstCommentLine(text, scalarSpans),
	}
}

// embeddedFirstCommentLine is the 1-based line of the first comment in
// content: a `#` at the start of a line or after a space or tab that lies
// inside no scalar; 0 when there is none.
func embeddedFirstCommentLine(content string, scalarSpans [][2]int) int {
	offset := 0
	for line, text := range strings.Split(content, "\n") {
		for c := 0; c < len(text); c++ {
			if text[c] != '#' {
				continue
			}
			if c > 0 && text[c-1] != ' ' && text[c-1] != '\t' {
				continue
			}
			at := offset + c
			inside := false
			for _, s := range scalarSpans {
				if at >= s[0] && at < s[1] {
					inside = true
					break
				}
			}
			if !inside {
				return line + 1
			}
		}
		offset += len(text) + 1
	}
	return 0
}

// ---------------------------------------------------------------------------
// Checking
// ---------------------------------------------------------------------------

// SpecEmbeddedFinding is one finding of an embedded value: its Code (one of
// the SpecEmbeddedCode… codes), its Message and the Line it concerns (in the
// numbering the check was given; 0: the section as a whole).
type SpecEmbeddedFinding struct {
	Code    string
	Message string
	Line    int
}

// IsWarning reports whether the finding is a warning: only
// `embeddedComments` is.
func (f SpecEmbeddedFinding) IsWarning() bool {
	return f.Code == SpecEmbeddedCodeComments
}

func (f SpecEmbeddedFinding) String() string {
	line := ""
	if f.Line != 0 {
		line = " line " + strconv.Itoa(f.Line)
	}
	return "[" + f.Code + "]" + line + ": " + f.Message
}

// CheckEmbeddedYaml is the findings of an embedded YAML text (the content of
// its fenced block, whose first line is line firstLine) of a section defined
// by content in the section sectionID — the DocSpecs checks, in this order:
// the parse (`embeddedParse`, and nothing else then), the comments
// (`embeddedComments`), then CheckEmbeddedValue.
func CheckEmbeddedYaml(
	text string, content *SpecEmbeddedContent, resolver *SpecSchemaResolver,
	sectionID string, firstLine int,
) []SpecEmbeddedFinding {
	doc := func(yamlLine int) int {
		if yamlLine == 0 {
			return 0
		}
		return firstLine + yamlLine - 1
	}
	parsed := ParseEmbeddedYaml(text)
	if !parsed.OK() {
		out := make([]SpecEmbeddedFinding, 0, len(parsed.Errors))
		for _, e := range parsed.Errors {
			out = append(out, SpecEmbeddedFinding{SpecEmbeddedCodeParse, e.Message, doc(e.Line)})
		}
		return out
	}
	var out []SpecEmbeddedFinding
	if parsed.CommentLine != 0 {
		out = append(out, SpecEmbeddedFinding{
			SpecEmbeddedCodeComments,
			"the YAML block holds comments, which a canonical write drops; a remark " +
				"belongs in a notes field",
			doc(parsed.CommentLine),
		})
	}
	return append(out, CheckEmbeddedValue(parsed.Value, content, resolver, sectionID,
		func(pointer string) int { return doc(parsed.LineOf(pointer)) })...)
}

// CheckEmbeddedValue is the findings of a parsed embedded value, in this
// order: the shape (an `embeddedSchema` at `$`), the item key
// (`embeddedDuplicateKey`: an entry without the key, a key value that
// repeats — reported at the repeat), then the schema —
// `embeddedSchemaNotFound` when it or a schema it `$ref`s is not found, else
// each unsupported keyword met (`embeddedSchemaUnsupported`) and each error
// (`embeddedSchema`, `<JSON path>: <message>`). lineOf maps a JSON Pointer to
// its line (0: not known); nil knows none.
func CheckEmbeddedValue(
	value interface{}, content *SpecEmbeddedContent, resolver *SpecSchemaResolver,
	sectionID string, lineOf func(pointer string) int,
) []SpecEmbeddedFinding {
	line := func(pointer string) int {
		if lineOf == nil {
			return 0
		}
		return lineOf(pointer)
	}
	var findings []SpecEmbeddedFinding

	shape := content.shape()
	fits := true
	switch shape {
	case "list":
		_, fits = value.([]interface{})
	case "map":
		_, fits = value.(*YamlMap)
	}
	if !fits {
		findings = append(findings, SpecEmbeddedFinding{
			SpecEmbeddedCodeSchema,
			"$: the value must be a " + shape + " (shape: " + shape + "), not " +
				embeddedJSONTypeArticle(value),
			line(""),
		})
	}

	if itemKey := content.ItemKey; itemKey != "" {
		if list, ok := value.([]interface{}); ok {
			seen := map[string]int{}
			for i, entry := range list {
				entryLine := line("/" + strconv.Itoa(i))
				m, isMap := entry.(*YamlMap)
				if !isMap || !m.Has(itemKey) {
					findings = append(findings, SpecEmbeddedFinding{
						SpecEmbeddedCodeDuplicateKey,
						"$[" + strconv.Itoa(i) + "]: the entry has no " + itemKey,
						entryLine,
					})
					continue
				}
				keyValue := embeddedKeyString(m.GetOr(itemKey))
				if first, repeated := seen[keyValue]; repeated {
					findings = append(findings, SpecEmbeddedFinding{
						SpecEmbeddedCodeDuplicateKey,
						SpecEmbeddedEntryAddress(sectionID, keyValue) + ": " + itemKey + " " +
							keyValue + " repeats" + embeddedLines(first, entryLine),
						entryLine,
					})
				} else {
					seen[keyValue] = entryLine
				}
			}
		}
	}

	name := content.Schema
	if name == "" {
		return append(findings, SpecEmbeddedFinding{
			SpecEmbeddedCodeSchemaNotFound, "the member names no schema", 0,
		})
	}
	if resolver == nil {
		resolver = NewSpecSchemaResolver(nil, "", nil)
	}
	root := resolver.Resolve(name)
	if root == nil {
		return append(findings, SpecEmbeddedFinding{
			SpecEmbeddedCodeSchemaNotFound,
			"the schema " + name + " is neither a readable path nor a known $id",
			0,
		})
	}
	checker := NewSpecJsonSchemaChecker(resolver)
	if missing := checker.MissingReference(root, name); missing != "" {
		return append(findings, SpecEmbeddedFinding{SpecEmbeddedCodeSchemaNotFound, missing, 0})
	}
	result := checker.Check(value, root, name)
	for _, u := range result.Unsupported {
		findings = append(findings, SpecEmbeddedFinding{SpecEmbeddedCodeSchemaUnsupported, u.Message(), 0})
	}
	for _, e := range result.Errors {
		findings = append(findings, SpecEmbeddedFinding{
			SpecEmbeddedCodeSchema, e.Path + ": " + e.Message, line(e.Pointer),
		})
	}
	return findings
}

// embeddedLines is ` (lines A and B)` naming the lines of a repeated key, `?`
// for one not known; empty when neither is.
func embeddedLines(first, second int) string {
	if first == 0 && second == 0 {
		return ""
	}
	known := func(n int) string {
		if n == 0 {
			return "?"
		}
		return strconv.Itoa(n)
	}
	return " (lines " + known(first) + " and " + known(second) + ")"
}

// embeddedKeyString is an item key value as the address and the messages
// write it: a string as it is, any other value as canonical YAML.
func embeddedKeyString(v interface{}) string {
	switch t := v.(type) {
	case string:
		return t
	case nil:
		return "null"
	}
	return ReviewScalar(v)
}

func embeddedJSONTypeArticle(value interface{}) string {
	switch value.(type) {
	case nil:
		return "null"
	case []interface{}:
		return "a list"
	case *YamlMap:
		return "a map"
	case string:
		return "a string"
	case bool:
		return "a boolean"
	}
	if _, ok := yamlNumber(value); ok {
		return "a number"
	}
	return "a value"
}
