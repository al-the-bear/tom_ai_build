package somruntime

// spec_document_yaml.go — generic YAML codec for the native `*.tomspecs.yaml`
// document format — **hierarchical format v2** (SOM §12); a faithful port of
// `tom_som_dart_runtime/lib/src/spec_document_yaml.dart` (and the TypeScript
// `spec_document_yaml.ts`).
//
// One nested YAML tree whose indentation mirrors the document structure: every
// model node becomes a mapping key (`<section-id> <member-name>`, SOM §12.2),
// sections nest their children, list items appear under their container keyed
// by their stored section id (or an anonymous positional `<member>-<n>` key), a
// node's own body text uses the literal key `content`, a node's own stored
// headline (YRD3) uses the literal key `headline`, its stored codeSpec the
// literal key `codeSpec`, its stored units (SOM §11.2) the literal key `units`
// right after `codeSpec`, and form fields use their bare field names. A
// scalar-valued node (content/scalar/enum leaf or scalar list item) that
// carries a stored headline, codeSpec and/or units is emitted as a
// `{headline?: …, codeSpec?: …, units?: …, content?: …}` mapping. The former flat two-level path-map format
// (`document: {content: {"A/b": …}}`) is **retired**; readers reject
// `version: 1` files with a clear error (no compatibility path).
//
// Text values are written as literal block scalars (`|2-`), with the SOM §12.4
// escaping rules: the emitter is **self-verifying** (it re-parses each scalar
// it produces via the hand-rolled yaml.go reader — the runtime ships no
// external YAML library — and falls back to a double-quoted JSON-escaped flow
// scalar when the parse differs). Text is written as stored: runs of empty
// lines are kept, so a value round-trips exactly.
// Non-text values (`int`/`double`/`bool`, enum member names) are plain scalars
// when IsPlainYamlScalar allows it — an explicit rule, no re-parse (SOM
// §12.5). The JSON quoting is byte-for-byte identical to JavaScript's
// JSON.stringify (see jsJSONString) so output is stable across
// every language port — NOT Go's encoding/json, which HTML-escapes < > & and
// U+2028/U+2029.
//
// Both EncodeYaml and DecodeYaml walk the SomMetaTree of the document root:
// the file carries **no paths** — the runtime reconstructs them by matching
// keys against the metadata tree, and a key that matches nothing at its
// position is a structured load error (*SpecYamlFormatException; no silent
// skips). Symmetrically, EncodeYaml errors when the document holds values the
// tree cannot place (nothing is silently dropped).
//
// The optional `review:` pass is carried by the runtime uninterpreted, read and written back (DecodeYaml returns
// it as a raw mapping for the editor to interpret).
//
// Divergences shared with the hand-rolled parser (documented in the JS/TS
// ports too): a bare `key:` parses as an empty mapping (which counts as an
// empty scalar at scalar positions), and the parser never yields booleans, so
// plain-scalar self-verification needs no bool canonicalisation.

import (
	"math"
	"regexp"
	"sort"
	"strconv"
	"strings"
)

// FormatVersion is the on-disk format version (independent of the model-version
// stamp). Version 2 is the hierarchical tree format; version-1 flat files are
// rejected on read.
const FormatVersion = 2

// SpecYamlFormatException is a structural error in a `*.tomspecs.yaml` file:
// wrong/unsupported format version, a key that does not match the metadata
// tree at its position, a malformed value shape, or (on encode) document
// values the tree cannot place.
type SpecYamlFormatException struct {
	// Message says what went wrong, naming the offending path/key where
	// applicable.
	Message string
}

func (e *SpecYamlFormatException) Error() string {
	return "SpecYamlFormatException: " + e.Message
}

func yamlFormatErr(message string) error {
	return &SpecYamlFormatException{Message: message}
}

// SpecYamlContents is the decoded passes of a `*.tomspecs.yaml` file: the
// `document:` pass as a populated SpecDocument, the `review:` pass as a raw
// mapping (the runtime carries it uninterpreted and writes it back), and the optional authoring
// model-version stamp.
type SpecYamlContents struct {
	// Document is the `document:` pass, loaded into a live document (its
	// SpecDocument.ModelVersion is already set from the file stamp).
	Document *SpecDocument
	// Review is the `review:` pass exactly as parsed. A nil pointer means the
	// file has no `review:` key; a non-nil map — empty for an explicit
	// `review: {}` or a bare `review:` — means it has one. The pointer is the
	// presence flag (no separate bool): passing it straight back to
	// EncodeYamlWithReview writes no pass for nil and `review: {}` for an empty
	// map, so a decode followed by an encode reproduces the file either way
	// (SOM §12.1). Check `Review != nil`, not `Review.Len() > 0`, to tell the
	// two apart; RekeyReview and StaleReviewPaths accept nil. The runtime does
	// not interpret the pass; the editor maps it onto its own review entries.
	Review *YamlMap
	// ModelVersion is the authoring object-model version (major.minor) this
	// document was last written against, or "" for an unstamped/hand-written
	// file. Distinct from FormatVersion (the on-disk format version).
	ModelVersion string
}

// --- Shared scalar machinery (public for the review-pass writer) ---------

// NodeKey returns the mapping key a metadata node writes (SOM §12.2): its
// effective section id, one space, then the exact member name (class name on
// the document root); just the name when the node carries no id.
//
// The id is the field-level SectionID when present; for a section/complex node
// whose field carries none, the target class's id (ClassSectionID) — the id
// its generated schema type is keyed by. This mirrors the markdown codec's heading
// rule exactly. Content, scalar, enum, form and list keys keep only their
// field-level id (no class fallback), and the path Segment is unaffected in
// every case.
func NodeKey(node *SomMetaNode) string {
	name := node.MemberName
	if name == "" {
		name = node.ClassName
	}
	id := node.SectionID
	if id == "" &&
		(node.Kind == SomMetaKindSection || node.Kind == SomMetaKindComplex) {
		id = node.ClassSectionID
	}
	if id == "" {
		return name
	}
	return id + " " + name
}

const jsHexDigits = "0123456789abcdef"

// jsJSONString renders s exactly as JavaScript's JSON.stringify would: wrapped in
// double quotes, with the short escapes for " \ \b \f \n \r \t, control
// characters below 0x20 as lowercase \u00xx, and every other rune (including all
// non-ASCII and the HTML-sensitive < > & /) emitted verbatim.
func jsJSONString(s string) string {
	var b strings.Builder
	b.WriteByte('"')
	for _, r := range s {
		switch r {
		case '"':
			b.WriteString("\\\"")
		case '\\':
			b.WriteString("\\\\")
		case '\b':
			b.WriteString("\\b")
		case '\f':
			b.WriteString("\\f")
		case '\n':
			b.WriteString("\\n")
		case '\r':
			b.WriteString("\\r")
		case '\t':
			b.WriteString("\\t")
		default:
			if r < 0x20 {
				b.WriteString("\\u00")
				b.WriteByte(jsHexDigits[(r>>4)&0xf])
				b.WriteByte(jsHexDigits[r&0xf])
			} else {
				b.WriteRune(r)
			}
		}
	}
	b.WriteByte('"')
	return b.String()
}

// YamlKey returns a safely-quoted mapping key. JSON strings are valid YAML flow
// scalars, so this both quotes and escapes any path/field name unambiguously.
func YamlKey(key string) string {
	return jsJSONString(key)
}

var plainKeyPattern = regexp.MustCompile(
	`^[A-Za-z0-9_][A-Za-z0-9_. -]*[A-Za-z0-9_.\-]$|^[A-Za-z0-9_]$`)

// PlainKey returns key as a plain key when it is YAML-safe by construction
// (section ids, member names, `<id> <name>` pairs), else a JSON-quoted one.
func PlainKey(key string) string {
	if plainKeyPattern.MatchString(key) {
		return key
	}
	return YamlKey(key)
}

var blankRuns = regexp.MustCompile(`\n{3,}`)

// DedupEmptyLines collapses runs of two or more consecutive empty lines to a
// single empty line. A helper for callers that want that normalisation; the
// codec itself writes text as stored (SOM §12.4), so a value round-trips
// exactly.
func DedupEmptyLines(value string) string {
	return blankRuns.ReplaceAllString(value, "\n\n")
}

// parsedScalarStr is the Dart-toString-compatible string of a parsed YAML
// scalar (the hand-rolled parser yields string or int only, so no bool
// canonicalisation is needed).
func parsedScalarStr(v interface{}) string {
	switch t := v.(type) {
	case string:
		return t
	case int:
		return itoa(t)
	case bool:
		if t {
			return "true"
		}
		return "false"
	default:
		return ""
	}
}

func trailingNewlines(value string) int {
	n := 0
	i := len(value)
	for i > 0 && value[i-1] == '\n' {
		n++
		i--
	}
	return n
}

// literalBlock builds a literal block scalar (|2<chomp>) with body at relative
// indent 2, or ok=false when chomping can't reproduce the value's trailing
// newlines (two or more) — those fall back to JSON quoting.
func literalBlock(value string) (string, bool) {
	trailing := trailingNewlines(value)
	var chomp, core string
	if trailing == 0 {
		chomp = "-"
		core = value
	} else if trailing == 1 {
		chomp = ""
		core = value[:len(value)-1]
	} else {
		return "", false
	}
	var parts []string
	parts = append(parts, "|2"+chomp)
	for _, line := range strings.Split(core, "\n") {
		parts = append(parts, "\n")
		if line != "" {
			parts = append(parts, "  "+line)
		}
	}
	return strings.Join(parts, ""), true
}

// roundTrips reports whether re-parsing "_v: <block>" yields exactly value
// (the emitter's correctness guard).
func roundTrips(block, value string) bool {
	parsed, err := YamlParse("_v: " + block + "\n")
	if err != nil {
		return false
	}
	m, ok := parsed.(*YamlMap)
	if !ok {
		return false
	}
	v, ok := m.GetOr("_v").(string)
	return ok && v == value
}

// scalarRepr returns the scalar representation of value: a literal block at
// relative indent 2 when that round-trips, else a JSON-quoted scalar.
func scalarRepr(value string) string {
	if block, ok := literalBlock(value); ok && roundTrips(block, value) {
		return block
	}
	return jsJSONString(value)
}

// plainScalar returns a plain one-line scalar for a non-text value
// (int/double/bool/enum member name, scalar list item; SOM §12.5) when
// IsPlainYamlScalar allows it; ok=false otherwise. Reference rule for SOM
// §12.5, mirrored by every port: the decision is the rule itself, never a
// re-parse with a port's own reader, so every runtime writes the same bytes and
// every plain scalar it writes is one a strict YAML 1.2 parser reads back as
// exactly value.
func plainScalar(value string) (string, bool) {
	if IsPlainYamlScalar(value) {
		return value, true
	}
	return "", false
}

// IsPlainYamlScalar reports whether value may be written as a plain one-line
// YAML scalar (SOM §12.5): a strict YAML 1.2 parser reads `_v: <value>` (and
// `- <value>`) back as exactly value, and a YAML 1.1 parser does too. The rule,
// every part needed by some reader:
//
//   - not empty, no line break, no control character (below U+0020, U+007F to
//     U+009F, U+FEFF, U+2028, U+2029), no space or tab at either end;
//   - not starting with an indicator — `?` `:` `,` `[` `]` `{` `}` `#` `&` `*`
//     `!` `|` `>` `'` `"` `%` `@` and the backtick — nor with `-` followed by
//     a space or alone, nor with `---` or `...`;
//   - no `: `, no ` #`, not ending with `:`;
//   - not a YAML 1.1-only boolean word or sexagesimal number;
//   - a value the YAML 1.2 core schema reads as null, a bool or a number only
//     in a form every runtime prints back the same: `true`, `false`, a decimal
//     integer of up to 15 digits (not `-0`), or a decimal fraction with up to
//     15 significant digits, no trailing zero (but `x.0`), no exponent and not
//     below 0.000001 (`-0.0` excluded).
//
// A port of the Dart reference `isPlainYamlScalar`.
func IsPlainYamlScalar(value string) bool {
	if value == "" {
		return false
	}
	for _, c := range value {
		if c < 0x20 || (c >= 0x7f && c <= 0x9f) || c == 0xfeff ||
			c == 0x2028 || c == 0x2029 {
			return false
		}
	}
	first := value[0]
	last := value[len(value)-1]
	if first == ' ' || last == ' ' {
		return false
	}
	if strings.HasPrefix(value, "---") || strings.HasPrefix(value, "...") {
		return false
	}
	if first == '-' {
		if len(value) == 1 || value[1] == ' ' {
			return false
		}
	} else if strings.IndexByte(plainIndicators, first) >= 0 {
		return false
	}
	if strings.Contains(value, ": ") || strings.Contains(value, " #") || last == ':' {
		return false
	}
	if yaml11Words.MatchString(value) ||
		yaml11SexagesimalIntRule.MatchString(value) ||
		yaml11SexagesimalFloatRule.MatchString(value) {
		return false
	}
	if coreNull.MatchString(value) ||
		coreBool.MatchString(value) ||
		coreInt.MatchString(value) ||
		coreFloat.MatchString(value) {
		return isCanonicalCoreScalar(value)
	}
	return true
}

// plainIndicators are the indicators a plain scalar may not start with (`-` is
// handled apart).
const plainIndicators = "?:,[]{}#&*!|>'\"%@`"

var yaml11Words = regexp.MustCompile(
	`^(y|Y|yes|Yes|YES|n|N|no|No|NO|on|On|ON|off|Off|OFF)$`)
var yaml11SexagesimalIntRule = regexp.MustCompile(`^[-+]?[1-9][0-9_]*(:[0-5]?[0-9])+$`)
var yaml11SexagesimalFloatRule = regexp.MustCompile(
	`^[-+]?[0-9][0-9_]*(:[0-5]?[0-9])+\.[0-9_]*$`)
var coreNull = regexp.MustCompile(`^(~|null|Null|NULL)$`)
var coreBool = regexp.MustCompile(`^(true|True|TRUE|false|False|FALSE)$`)
var coreInt = regexp.MustCompile(`^([-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$`)
var coreFloat = regexp.MustCompile(
	`^([-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?|[-+]?\.(inf|Inf|INF)|\.(nan|NaN|NAN))$`)
var canonicalInt = regexp.MustCompile(`^-?(0|[1-9][0-9]{0,14})$`)
var canonicalFloat = regexp.MustCompile(`^-?(0|[1-9][0-9]*)\.([0-9]+)$`)

// isCanonicalCoreScalar reports whether a value the YAML 1.2 core schema types
// (null, bool, number) is in a form every runtime prints back identically (see
// IsPlainYamlScalar).
func isCanonicalCoreScalar(value string) bool {
	if value == "true" || value == "false" {
		return true
	}
	if value == "-0" || value == "-0.0" {
		return false
	}
	if canonicalInt.MatchString(value) {
		return true
	}
	m := canonicalFloat.FindStringSubmatch(value)
	if m == nil {
		return false
	}
	whole, fraction := m[1], m[2]
	if len(fraction) > 1 && strings.HasSuffix(fraction, "0") {
		return false
	}
	if whole == "0" {
		if fraction == "0" {
			return true
		}
		significant := strings.TrimLeft(fraction, "0")
		leadingZeros := len(fraction) - len(significant)
		return leadingZeros <= 5 && len(significant) <= 15
	}
	digits := len(whole)
	if fraction != "0" {
		digits += len(fraction)
	}
	return digits <= 15
}

type yamlBuffer struct {
	parts []string
}

func (b *yamlBuffer) writeln(text string) {
	b.parts = append(b.parts, text, "\n")
}

func (b *yamlBuffer) write(text string) {
	b.parts = append(b.parts, text)
}

func (b *yamlBuffer) String() string {
	return strings.Join(b.parts, "")
}

func writeRendered(b *yamlBuffer, keyIndent int, renderedKey, repr string) {
	pad := strings.Repeat(" ", keyIndent)
	lines := strings.Split(repr, "\n")
	b.writeln(pad + renderedKey + ": " + lines[0])
	for i := 1; i < len(lines); i++ {
		if lines[i] == "" {
			b.writeln("")
		} else {
			b.writeln(pad + lines[i])
		}
	}
}

// writeScalar writes "<indent><key>: <scalar>" where the scalar is a
// self-verified block scalar (or a JSON-quoted fallback). Block body lines,
// which the builder emits at a relative indent of 2, are re-indented past
// keyIndent. (Kept as the shared helper the review-pass writer uses in the
// other ports.)
func writeScalar(b *yamlBuffer, keyIndent int, key, value string) {
	writeRendered(b, keyIndent, YamlKey(key), scalarRepr(value))
}

// WriteScalar writes "<indent><key>: <scalar>" into out, as the codec writes
// every scalar of a document: a self-verified block scalar, or a JSON-quoted
// fallback, with the key quoted by YamlKey. keyIndent is the key's indent in
// spaces; block body lines are indented past it.
func WriteScalar(out *strings.Builder, keyIndent int, key, value string) {
	b := &yamlBuffer{}
	writeScalar(b, keyIndent, key, value)
	out.WriteString(b.String())
}

// WriteHeader writes a document's header into out: the header comment, the
// `version:` line, and the `modelVersion:` stamp when modelVersion is not
// empty.
func WriteHeader(out *strings.Builder, modelVersion string) {
	b := &yamlBuffer{}
	writeHeader(b, modelVersion)
	out.WriteString(b.String())
}

// writeHeader writes the file header comment + `version:` line, and the
// optional `modelVersion:` stamp when modelVersion is non-empty.
func writeHeader(b *yamlBuffer, modelVersion string) {
	b.writeln("# TomSpecs document (*.tomspecs.yaml). Hierarchical format v2.")
	b.writeln("version: " + itoa(FormatVersion))
	if modelVersion != "" {
		b.writeln("modelVersion: " + jsJSONString(modelVersion))
	}
}

// --- Encode -------------------------------------------------------------------

func isNumericOrBool(typeName string) bool {
	return typeName == "int" || typeName == "double" || typeName == "num" ||
		typeName == "bool"
}

// EncodeYaml serializes document to a header + `version:` (+ `modelVersion:`)
// + hierarchical `document:` pass, walking tree (the metadata tree of the
// document's root).
//
// Sibling order is the tree's child order (@SerializationOrder), list items
// follow their stored sequence; emission is sparse (only populated subtrees
// appear). Returns a *SpecYamlFormatException when the document holds values
// tree cannot place — nothing is silently dropped.
func EncodeYaml(document *SpecDocument, tree *SomMetaTree, modelVersion string) (string, error) {
	return EncodeYamlWithReview(document, tree, modelVersion, nil)
}

// EncodeYamlWithReview is EncodeYaml plus the `review:` pass: when review is
// non-nil (even empty) it is written back after the document pass via
// WriteReviewPass — typically the SpecYamlContents.Review DecodeYaml returned,
// so that a load followed by a save keeps a reviewed document's review state.
// The runtime does not interpret it; with a nil review the file carries no
// `review:` pass.
func EncodeYamlWithReview(
	document *SpecDocument,
	tree *SomMetaTree,
	modelVersion string,
	review *YamlMap,
) (string, error) {
	return EncodeYamlWithSchemas(document, tree, modelVersion, review, nil)
}

// EncodeYamlWithSchemas is EncodeYamlWithReview with the resolver that finds
// the JSON Schemas of embedded members (nil: the bundled copies). An embedded
// member (SOM §12.3 rule 8) is written as the YAML list or mapping itself,
// canonically (EmbeddedYamlLines, keys in the order of the schema schemas
// finds); stored text that does not parse as YAML cannot be written as
// structure and fails. A section's heading change ids (SOM §11.2) are written
// as the literal `changes` key, a block YAML list right after `units` (SOM
// §12.3 rule 6).
func EncodeYamlWithSchemas(
	document *SpecDocument,
	tree *SomMetaTree,
	modelVersion string,
	review *YamlMap,
	schemas *SpecSchemaResolver,
) (string, error) {
	b := &yamlBuffer{}
	writeHeader(b, modelVersion)
	encoder := newYamlEncoder(document)
	encoder.schemasGiven = schemas
	if err := encoder.writeDocumentPass(b, tree); err != nil {
		return "", err
	}
	if review != nil {
		writeReviewPass(b, review)
	}
	return b.String(), nil
}

// WriteReviewPass appends review to out as the `review:` pass, passed through
// without interpretation: entries sorted by path (JSON-quoted keys), each
// entry's fields sorted by name. Sorting, rather than keeping the map's order,
// is what makes the output the same in every port, and it keeps decode
// followed by encode byte-identical. Scalars keep their YAML 1.2 type (SOM
// §12.5, review scalars; DecodeYaml reads them with YamlParseTyped): nil writes
// `null`, booleans `true`/`false`, integers (int, int64) in decimal, a float64
// in the form that reads back as the same float (FormatYamlFloat: `3.0`, `1e+300`,
// `.nan`, `-.inf`); identifier-like strings that are not a YAML word are
// written plain, any other string as a self-verified block scalar (the writer
// used for document values), so a string never reads back as another type. A
// nested map is written one level deeper; a list as a JSON flow sequence. An
// empty (or nil) map writes `review: {}`.
func WriteReviewPass(out *strings.Builder, review *YamlMap) {
	b := &yamlBuffer{}
	writeReviewPass(b, review)
	out.WriteString(b.String())
}

func writeReviewPass(b *yamlBuffer, review *YamlMap) {
	if review == nil || review.Len() == 0 {
		b.writeln("review: {}")
		return
	}
	b.writeln("review:")
	keys := review.Keys()
	sort.Strings(keys)
	for _, key := range keys {
		writeReviewValue(b, 2, YamlKey(key), review.GetOr(key))
	}
}

func writeReviewValue(b *yamlBuffer, indent int, renderedKey string, value interface{}) {
	pad := strings.Repeat(" ", indent)
	switch v := value.(type) {
	case *YamlMap:
		if v == nil || v.Len() == 0 {
			b.writeln(pad + renderedKey + ": {}")
			return
		}
		b.writeln(pad + renderedKey + ":")
		fields := v.Keys()
		sort.Strings(fields)
		for _, field := range fields {
			writeReviewValue(b, indent+2, PlainKey(field), v.GetOr(field))
		}
	case map[string]interface{}:
		m := NewYamlMap()
		for k, e := range v {
			m.Set(k, e)
		}
		writeReviewValue(b, indent, renderedKey, m)
	case nil:
		b.writeln(pad + renderedKey + ": null")
	case bool, int, int64, float64:
		b.writeln(pad + renderedKey + ": " + ReviewScalar(v))
	case []interface{}:
		b.writeln(pad + renderedKey + ": " + reviewJSON(v))
	case string:
		if reviewTokenPattern.MatchString(v) && !yamlWords[strings.ToLower(v)] {
			b.writeln(pad + renderedKey + ": " + v)
		} else {
			writeRendered(b, indent, renderedKey, scalarRepr(v))
		}
	default:
		writeRendered(b, indent, renderedKey, scalarRepr(reviewJSON(v)))
	}
}

var reviewTokenPattern = regexp.MustCompile(`^[A-Za-z_][A-Za-z0-9_]*$`)

// yamlWords are the words a YAML parser (1.1 or 1.2) reads as something other
// than a string.
var yamlWords = map[string]bool{
	"true": true, "false": true, "null": true, "yes": true, "no": true,
	"on": true, "off": true, "y": true, "n": true,
}

// ReviewScalar renders a decoded bool or number as the review-pass writer
// prints it (SOM §12.5, review scalars): the form that reads back as the same
// value and type — integers in decimal, floats through FormatYamlFloat.
func ReviewScalar(value interface{}) string {
	switch v := value.(type) {
	case bool:
		if v {
			return "true"
		}
		return "false"
	case int:
		return strconv.Itoa(v) // not itoa: it cannot print math.MinInt64
	case int64:
		return strconv.FormatInt(v, 10)
	case float64:
		return FormatYamlFloat(v)
	}
	return reviewJSON(value)
}

// FormatYamlFloat writes x so that it reads back as the same float64 (SOM §12.5):
// NaN `.nan`, ±infinity `.inf` / `-.inf`; otherwise the shortest digit string
// that parses back to x, laid out like JavaScript's Number.prototype.toString —
// fixed notation when x is 0 or 1e-6 <= |x| < 1e21, exponent notation with an
// explicit exponent sign and no padding otherwise (`1e+300`, `1.5e-300`,
// `1e-7`) — with `.0` appended to a fixed form without a fraction (`3.0`,
// `-0.0`, `100000000000000000000.0`) so it stays a float.
func FormatYamlFloat(x float64) string {
	switch {
	case math.IsNaN(x):
		return ".nan"
	case math.IsInf(x, 1):
		return ".inf"
	case math.IsInf(x, -1):
		return "-.inf"
	case x == 0:
		if math.Signbit(x) {
			return "-0.0"
		}
		return "0.0"
	}
	// Shortest round-trip digits: "[-]d[.ddd]e±XX".
	e := strconv.FormatFloat(x, 'e', -1, 64)
	sign := ""
	if e[0] == '-' {
		sign, e = "-", e[1:]
	}
	ePos := strings.IndexByte(e, 'e')
	digits := strings.Replace(e[:ePos], ".", "", 1)
	exp, _ := strconv.Atoi(e[ePos+1:])
	abs := math.Abs(x)
	if abs >= 1e-6 && abs < 1e21 {
		point := exp + 1 // digits before the decimal point
		switch {
		case point <= 0:
			return sign + "0." + strings.Repeat("0", -point) + digits
		case point >= len(digits):
			return sign + digits + strings.Repeat("0", point-len(digits)) + ".0"
		default:
			return sign + digits[:point] + "." + digits[point:]
		}
	}
	mantissa := digits[:1]
	if len(digits) > 1 {
		mantissa += "." + digits[1:]
	}
	expSign := "+"
	if exp < 0 {
		expSign, exp = "-", -exp
	}
	return sign + mantissa + "e" + expSign + strconv.Itoa(exp)
}

// reviewJSON renders a review value as JSON (the flow form of a list):
// integers in decimal, floats through FormatYamlFloat (so they stay floats),
// strings via jsJSONString, maps with their keys sorted.
func reviewJSON(value interface{}) string {
	switch v := value.(type) {
	case nil:
		return "null"
	case bool:
		if v {
			return "true"
		}
		return "false"
	case int:
		return strconv.Itoa(v)
	case int64:
		return strconv.FormatInt(v, 10)
	case float64:
		return FormatYamlFloat(v)
	case string:
		return jsJSONString(v)
	case []interface{}:
		parts := make([]string, len(v))
		for i, e := range v {
			parts[i] = reviewJSON(e)
		}
		return "[" + strings.Join(parts, ",") + "]"
	case *YamlMap:
		if v == nil {
			return "null"
		}
		keys := v.Keys()
		sort.Strings(keys)
		parts := make([]string, len(keys))
		for i, k := range keys {
			parts[i] = jsJSONString(k) + ":" + reviewJSON(v.GetOr(k))
		}
		return "{" + strings.Join(parts, ",") + "}"
	case map[string]interface{}:
		m := NewYamlMap()
		for k, e := range v {
			m.Set(k, e)
		}
		return reviewJSON(m)
	default:
		return jsJSONString("")
	}
}

// RekeyReview returns review with every path renamed (old item path → new, as
// SpecDocument.MoveListItem returns it) re-keyed — the entry for an item and
// every entry under it (`old`, `old/…`, `old-…`). Entries under no renamed path
// are kept as they are, in their order. A new map; review is not changed.
//
// A Go map has no order, so when one renamed path lies under another the old
// paths are tried in ascending order (the enclosing path first). That case
// arises only when a move's destination list lies under an item of its source
// list (or the reverse); for a move within one list or between unrelated lists
// the order cannot matter.
func RekeyReview(review *YamlMap, renamed map[string]string) *YamlMap {
	olds := make([]string, 0, len(renamed))
	for old := range renamed {
		olds = append(olds, old)
	}
	sort.Strings(olds)
	pairs := make([]listItemRename, len(olds))
	for i, old := range olds {
		pairs[i] = listItemRename{old: old, now: renamed[old]}
	}
	out := NewYamlMap()
	if review == nil {
		return out
	}
	for _, k := range review.Keys() {
		v, _ := review.Get(k)
		out.Set(rekeyPath(k, pairs), v)
	}
	return out
}

// StaleReviewPaths returns the review paths in review that no longer resolve
// against document: paths the model cannot resolve, and paths running through
// a list item the document does not hold (an item that was removed). Sorted.
// Reports only — it never edits review — so a consumer that removed a list
// item can tell its user which review entries it left behind.
func StaleReviewPaths(model *SpecModel, document *SpecDocument, review *YamlMap) []string {
	stale := []string{}
	if review == nil {
		return stale
	}
	refl := NewSpecReflection(model)
	isStale := func(path string) bool {
		segments := strings.Split(path, "/")
		for i := 1; i <= len(segments); i++ {
			prefix := strings.Join(segments[:i], "/")
			res := refl.Resolve(prefix)
			if res == nil {
				return true
			}
			if res.Kind == SpecNodeKindListItemComplex || res.Kind == SpecNodeKindListItemScalar {
				dash := strings.LastIndex(prefix, "-")
				if dash < 0 {
					return true
				}
				listPath := prefix[:dash]
				found := false
				for _, item := range document.ListItems(listPath) {
					if item == prefix {
						found = true
						break
					}
				}
				if !found {
					return true
				}
			}
		}
		return false
	}
	for _, k := range review.Keys() {
		if isStale(k) {
			stale = append(stale, k)
		}
	}
	sort.Strings(stale)
	return stale
}

// yamlEncoder is one encode run: it walks the metadata tree, consuming values
// from snapshots of the document's stores so anything left unconsumed at the
// end is a structured error (nothing is silently dropped).
type yamlEncoder struct {
	doc       *SpecDocument
	content   map[string]string
	forms     map[string]map[string]string
	lists     map[string]bool
	headlines map[string]string
	codeSpecs map[string]string
	units     map[string]string
	changes   map[string][]string

	schemasGiven *SpecSchemaResolver
}

func (e *yamlEncoder) schemas() *SpecSchemaResolver {
	if e.schemasGiven == nil {
		e.schemasGiven = NewSpecSchemaResolver(nil, "", nil)
	}
	return e.schemasGiven
}

func newYamlEncoder(doc *SpecDocument) *yamlEncoder {
	e := &yamlEncoder{
		doc:       doc,
		content:   map[string]string{},
		forms:     map[string]map[string]string{},
		lists:     map[string]bool{},
		headlines: map[string]string{},
		codeSpecs: map[string]string{},
		units:     map[string]string{},
		changes:   map[string][]string{},
	}
	for _, p := range doc.ChangesPaths() {
		e.changes[p], _ = doc.Changes(p)
	}
	for _, p := range doc.ContentPaths() {
		e.content[p] = doc.ContentOr(p)
	}
	for _, p := range doc.FormPaths() {
		fields := map[string]string{}
		for _, f := range doc.FormFieldNames(p) {
			fields[f] = doc.FormFieldOr(p, f)
		}
		e.forms[p] = fields
	}
	for _, p := range doc.ListPaths() {
		e.lists[p] = true
	}
	for _, p := range doc.HeadlinePaths() {
		e.headlines[p] = doc.HeadlineOr(p)
	}
	for _, p := range doc.CodeSpecPaths() {
		e.codeSpecs[p] = doc.CodeSpecOr(p)
	}
	for _, p := range doc.UnitsPaths() {
		e.units[p] = doc.UnitsOr(p)
	}
	return e
}

// writeDocumentPass writes the `document:` pass. An empty document keeps its
// root key with an empty body (`document:` then `  <root key>: {}`), never
// `document: {}`: the root key is the file's only record of which document
// root it is (SOM §12.3 rule 4). Decode still accepts `document: {}`.
func (e *yamlEncoder) writeDocumentPass(b *yamlBuffer, tree *SomMetaTree) error {
	root := tree.Root
	body, err := e.mappingBody(root, root.Segment(), 4)
	if err != nil {
		return err
	}
	if err := e.assertNothingLeft(); err != nil {
		return err
	}
	if body == "" {
		// The root key is the only record of which document root the file is,
		// so an empty document keeps it, with an empty body (SOM §12.3 rule 4).
		b.writeln("document:")
		b.writeln("  " + PlainKey(NodeKey(root)) + ": {}")
		return nil
	}
	b.writeln("document:")
	b.writeln("  " + PlainKey(NodeKey(root)) + ":")
	b.write(body)
	return nil
}

// mappingBody renders the mapping body of node at path (root, a collapsed
// section/complex field, or a list item's element), one line per populated
// entry at indent. Empty when nothing under the node is populated.
func (e *yamlEncoder) mappingBody(node *SomMetaNode, path string, indent int) (string, error) {
	b := &yamlBuffer{}

	// The node's own stored headline — the literal `headline` key (YRD3).
	if ownHeadline, ok := e.headlines[path]; ok {
		delete(e.headlines, path)
		for _, c := range node.Children {
			if NodeKey(c) == "headline" {
				return "", yamlFormatErr(
					"cannot emit the stored headline at `" + path + "`: a child of " +
						node.DebugName() + " also serializes as key `headline`")
			}
		}
		e.writeText(b, indent, "headline", ownHeadline)
	}

	// The node's own codeSpec mapping — the literal `codeSpec` key
	// (codespecs_mapping.md §9.2).
	if ownCodeSpec, ok := e.codeSpecs[path]; ok {
		delete(e.codeSpecs, path)
		for _, c := range node.Children {
			if NodeKey(c) == "codeSpec" {
				return "", yamlFormatErr(
					"cannot emit the stored codeSpec at `" + path + "`: a child of " +
						node.DebugName() + " also serializes as key `codeSpec`")
			}
		}
		e.writeText(b, indent, "codeSpec", ownCodeSpec)
	}

	// The node's own generation units — the literal `units` key, right after
	// `codeSpec` (SOM §12.3 rule 6).
	if ownUnits, ok := e.units[path]; ok {
		delete(e.units, path)
		for _, c := range node.Children {
			if NodeKey(c) == "units" {
				return "", yamlFormatErr(
					"cannot emit the stored units at `" + path + "`: a child of " +
						node.DebugName() + " also serializes as key `units`")
			}
		}
		e.writeText(b, indent, "units", ownUnits)
	}

	// The node's own heading change ids — the literal `changes` key, a YAML
	// list right after `units` (SOM §12.3 rule 6).
	if ownChanges, ok := e.changes[path]; ok {
		delete(e.changes, path)
		for _, c := range node.Children {
			if NodeKey(c) == "changes" {
				return "", yamlFormatErr(
					"cannot emit the stored changes at `" + path + "`: a child of " +
						node.DebugName() + " also serializes as key `changes`")
			}
		}
		e.writeChanges(b, indent, ownChanges)
	}

	// The node's own body text — the literal `content` key (SOM §12.2).
	if own, ok := e.content[path]; ok {
		delete(e.content, path)
		for _, c := range node.Children {
			if NodeKey(c) == "content" {
				return "", yamlFormatErr(
					"cannot emit body text at `" + path + "`: a child of " +
						node.DebugName() + " also serializes as key `content`")
			}
		}
		e.writeText(b, indent, "content", own)
	}

	for _, child := range node.Children {
		childPath := SpecPathJoin(path, child.Segment())
		key := NodeKey(child)
		switch child.Kind {
		case SomMetaKindContent:
			v, hasV := e.content[childPath]
			delete(e.content, childPath)
			h, hasH := e.headlines[childPath]
			delete(e.headlines, childPath)
			cs, hasCs := e.codeSpecs[childPath]
			delete(e.codeSpecs, childPath)
			u, hasU := e.units[childPath]
			delete(e.units, childPath)
			ch, hasCh := e.changes[childPath]
			delete(e.changes, childPath)
			if embedded := SpecEmbeddedContentOfMeta(child.ContentType); embedded != nil {
				if err := e.writeEmbeddedNode(b, indent, key, h, hasH, cs, hasCs, u, hasU, ch, hasCh,
					v, hasV, embedded, childPath); err != nil {
					return "", err
				}
			} else if hasH || hasCs || hasU || hasCh {
				e.writeScalarWithMeta(b, indent, key, h, hasH, cs, hasCs, u, hasU, ch, hasCh, v, hasV, true)
			} else if hasV {
				e.writeText(b, indent, key, v)
			}
		case SomMetaKindScalar, SomMetaKindEnumValue:
			v, hasV := e.content[childPath]
			delete(e.content, childPath)
			h, hasH := e.headlines[childPath]
			delete(e.headlines, childPath)
			cs, hasCs := e.codeSpecs[childPath]
			delete(e.codeSpecs, childPath)
			u, hasU := e.units[childPath]
			delete(e.units, childPath)
			ch, hasCh := e.changes[childPath]
			delete(e.changes, childPath)
			if hasH || hasCs || hasU || hasCh {
				e.writeScalarWithMeta(b, indent, key, h, hasH, cs, hasCs, u, hasU, ch, hasCh, v, hasV, false)
			} else if hasV {
				e.writeValue(b, indent, key, v)
			}
		case SomMetaKindForm:
			if err := e.writeForm(b, indent, key, child, childPath); err != nil {
				return "", err
			}
		case SomMetaKindSection, SomMetaKindComplex:
			sub, err := e.mappingBody(child, childPath, indent+2)
			if err != nil {
				return "", err
			}
			if sub != "" {
				b.writeln(strings.Repeat(" ", indent) + PlainKey(key) + ":")
				b.write(sub)
			}
		case SomMetaKindList:
			if err := e.writeList(b, indent, key, child, childPath); err != nil {
				return "", err
			}
		}
	}
	return b.String(), nil
}

// writeScalarWithMeta emits a scalar-valued node (content/scalar/enum leaf or
// scalar list item) that carries a stored headline, a codeSpec mapping and/or
// units as a `{headline?: …, codeSpec?: …, units?: …, content?: …}` mapping
// (YRD3 + codespecs_mapping.md §9.2 + SOM §12.3 rule 6). Each entry is emitted
// only when present (hasHeadline/hasCodeSpec/hasUnits/hasValue); at least one
// of headline/codeSpec/units is present at every call site.
func (e *yamlEncoder) writeScalarWithMeta(
	b *yamlBuffer, indent int, key, headline string, hasHeadline bool,
	codeSpec string, hasCodeSpec bool, units string, hasUnits bool,
	changes []string, hasChanges bool, value string, hasValue, text bool,
) {
	b.writeln(strings.Repeat(" ", indent) + PlainKey(key) + ":")
	if hasHeadline {
		e.writeText(b, indent+2, "headline", headline)
	}
	if hasCodeSpec {
		e.writeText(b, indent+2, "codeSpec", codeSpec)
	}
	if hasUnits {
		e.writeText(b, indent+2, "units", units)
	}
	if hasChanges {
		e.writeChanges(b, indent+2, changes)
	}
	if hasValue {
		if text {
			e.writeText(b, indent+2, "content", value)
		} else {
			e.writeValue(b, indent+2, "content", value)
		}
	}
}

func (e *yamlEncoder) writeForm(
	b *yamlBuffer, indent int, key string, node *SomMetaNode, path string,
) error {
	fields, ok := e.forms[path]
	delete(e.forms, path)
	headline, hasHeadline := e.headlines[path]
	delete(e.headlines, path)
	codeSpec, hasCodeSpec := e.codeSpecs[path]
	delete(e.codeSpecs, path)
	units, hasUnits := e.units[path]
	delete(e.units, path)
	formChanges, hasChanges := e.changes[path]
	delete(e.changes, path)
	// The form's preamble — the free text before its first field (SOM §11.4
	// rule 7, the DocSpecs `${text[]}` region) — rides in the same mapping under
	// the literal `content` key, exactly as a section's body does.
	content, hasContent := e.content[path]
	delete(e.content, path)
	if (!ok || len(fields) == 0) && !hasHeadline && !hasCodeSpec && !hasUnits && !hasChanges &&
		!hasContent {
		return nil
	}
	meta := node.Form
	if meta == nil {
		meta = &SomFormMeta{}
	}
	for name := range fields {
		field := meta.FieldNamed(name)
		if field == nil {
			return yamlFormatErr(
				"form `" + path + "` holds a field `" + name + "` unknown to the model")
		}
	}
	if hasHeadline && meta.FieldNamed("headline") != nil {
		return yamlFormatErr(
			"cannot emit the stored headline at `" + path + "`: the form declares a " +
				"field literally named `headline`")
	}
	if hasCodeSpec && meta.FieldNamed("codeSpec") != nil {
		return yamlFormatErr(
			"cannot emit the stored codeSpec at `" + path + "`: the form declares a " +
				"field literally named `codeSpec`")
	}
	if hasUnits && meta.FieldNamed("units") != nil {
		return yamlFormatErr(
			"cannot emit the stored units at `" + path + "`: the form declares a " +
				"field literally named `units`")
	}
	if hasChanges && meta.FieldNamed("changes") != nil {
		return yamlFormatErr(
			"cannot emit the stored changes at `" + path + "`: the form declares a " +
				"field literally named `changes`")
	}
	if hasContent && meta.FieldNamed("content") != nil {
		return yamlFormatErr(
			"cannot emit the preamble content at `" + path + "`: the form declares a " +
				"field literally named `content`")
	}
	b.writeln(strings.Repeat(" ", indent) + PlainKey(key) + ":")
	if hasHeadline {
		e.writeText(b, indent+2, "headline", headline)
	}
	if hasCodeSpec {
		e.writeText(b, indent+2, "codeSpec", codeSpec)
	}
	if hasUnits {
		e.writeText(b, indent+2, "units", units)
	}
	if hasChanges {
		e.writeChanges(b, indent+2, formChanges)
	}
	if hasContent {
		e.writeText(b, indent+2, "content", content)
	}
	for _, f := range meta.Fields {
		v, ok := fields[f.Name]
		if !ok {
			continue
		}
		if isNumericOrBool(f.TypeName) {
			e.writeValue(b, indent+2, f.Name, v)
		} else {
			e.writeText(b, indent+2, f.Name, v)
		}
	}
	return nil
}

func (e *yamlEncoder) writeList(
	b *yamlBuffer, indent int, key string, node *SomMetaNode, path string,
) error {
	delete(e.lists, path)
	headline, hasHeadline := e.headlines[path]
	delete(e.headlines, path)
	codeSpec, hasCodeSpec := e.codeSpecs[path]
	delete(e.codeSpecs, path)
	units, hasUnits := e.units[path]
	delete(e.units, path)
	listChanges, hasChanges := e.changes[path]
	delete(e.changes, path)
	items := e.doc.ListItems(path)
	if len(items) == 0 && !hasHeadline && !hasCodeSpec && !hasUnits && !hasChanges {
		return nil
	}
	b.writeln(strings.Repeat(" ", indent) + PlainKey(key) + ":")
	if hasHeadline {
		e.writeText(b, indent+2, "headline", headline)
	}
	if hasCodeSpec {
		e.writeText(b, indent+2, "codeSpec", codeSpec)
	}
	if hasUnits {
		e.writeText(b, indent+2, "units", units)
	}
	if hasChanges {
		e.writeChanges(b, indent+2, listChanges)
	}
	used := map[string]bool{"headline": true, "codeSpec": true, "units": true, "changes": true}
	pos := 0
	for _, itemPath := range items {
		pos++
		storedID, hasStored := e.doc.ItemSectionID(itemPath)
		itemKey := storedID
		if !hasStored {
			itemKey = node.MemberName + "-" + itoa(pos)
		}
		if hasStored {
			if used[itemKey] {
				return yamlFormatErr(
					"duplicate list item key `" + itemKey + "` at `" + path + "`")
			}
			used[itemKey] = true
		} else {
			bump := pos
			for used[itemKey] {
				bump++
				itemKey = node.MemberName + "-" + itoa(bump)
			}
			used[itemKey] = true
		}
		element := node.ElementNode
		if element == nil {
			// Scalar list: the item is a direct value — unless it carries a stored
			// headline, codeSpec and/or units, in which case it becomes a
			// `{headline?: …, codeSpec?: …, units?: …, content: …}` mapping (YRD3 +
			// codespecs_mapping.md §9.2 + SOM §12.3 rule 6).
			v, hasV := e.content[itemPath]
			delete(e.content, itemPath)
			ih, hasIh := e.headlines[itemPath]
			delete(e.headlines, itemPath)
			ics, hasIcs := e.codeSpecs[itemPath]
			delete(e.codeSpecs, itemPath)
			iu, hasIu := e.units[itemPath]
			delete(e.units, itemPath)
			ich, hasIch := e.changes[itemPath]
			delete(e.changes, itemPath)
			if hasIh || hasIcs || hasIu || hasIch {
				e.writeScalarWithMeta(b, indent+2, itemKey, ih, hasIh, ics, hasIcs, iu, hasIu, ich, hasIch,
					v, hasV, false)
			} else {
				e.writeValue(b, indent+2, itemKey, v)
			}
		} else {
			sub, err := e.mappingBody(element, itemPath, indent+4)
			if err != nil {
				return err
			}
			if sub == "" {
				b.writeln(strings.Repeat(" ", indent+2) + PlainKey(itemKey) + ": {}")
			} else {
				b.writeln(strings.Repeat(" ", indent+2) + PlainKey(itemKey) + ":")
				b.write(sub)
			}
		}
	}
	return nil
}

// writeChanges writes the heading change ids as the literal `changes` key: a
// block YAML list, one item per line, each a plain scalar when it
// self-verifies, else JSON-quoted (SOM §12.3 rule 6).
func (e *yamlEncoder) writeChanges(b *yamlBuffer, indent int, items []string) {
	b.writeln(strings.Repeat(" ", indent) + "changes:")
	for _, item := range items {
		rendered := item
		if !IsPlainYamlScalar(item) {
			rendered = jsJSONString(item)
		}
		b.writeln(strings.Repeat(" ", indent+2) + "- " + rendered)
	}
}

// writeEmbedded writes the embedded value text under key as YAML structure
// (SOM §12.3 rule 8); an error when it does not parse.
func (e *yamlEncoder) writeEmbedded(b *yamlBuffer, indent int, key, text string,
	content *SpecEmbeddedContent, path string) error {
	rendition := IsEmbeddedRenditionText(text)
	var parsed *SpecEmbeddedParse
	if !rendition {
		parsed = ParseEmbeddedYaml(text)
	}
	if rendition || !parsed.OK() {
		why := " (it is a section body, not one fenced yaml block)"
		if !rendition {
			why = ": " + parsed.Errors[0].Message
		}
		return yamlFormatErr("the embedded value at `" + path + "` does not parse as YAML" + why +
			"; it cannot be written as YAML structure")
	}
	value := parsed.Value
	lines := EmbeddedYamlLines(value, EmbeddedSchemaView(content, e.schemas()))
	padding := strings.Repeat(" ", indent)
	line := func(l string) string {
		if l == "" {
			return ""
		}
		return padding + "  " + l
	}
	if embeddedNonEmptyCollection(value) {
		b.writeln(padding + PlainKey(key) + ":")
		for _, l := range lines {
			b.writeln(line(l))
		}
		return nil
	}
	b.writeln(padding + PlainKey(key) + ": " + lines[0])
	for _, l := range lines[1:] {
		b.writeln(line(l))
	}
	return nil
}

// writeEmbeddedNode emits an embedded member (SOM §12.3 rule 8): its value as
// YAML structure under key, or — with a stored headline, codeSpec, units
// and/or change ids — under the literal `content` key of the extended
// mapping.
func (e *yamlEncoder) writeEmbeddedNode(
	b *yamlBuffer, indent int, key, headline string, hasHeadline bool,
	codeSpec string, hasCodeSpec bool, units string, hasUnits bool,
	changes []string, hasChanges bool, value string, hasValue bool,
	content *SpecEmbeddedContent, path string,
) error {
	if !hasHeadline && !hasCodeSpec && !hasUnits && !hasChanges {
		if !hasValue {
			return nil
		}
		return e.writeEmbedded(b, indent, key, value, content, path)
	}
	b.writeln(strings.Repeat(" ", indent) + PlainKey(key) + ":")
	if hasHeadline {
		e.writeText(b, indent+2, "headline", headline)
	}
	if hasCodeSpec {
		e.writeText(b, indent+2, "codeSpec", codeSpec)
	}
	if hasUnits {
		e.writeText(b, indent+2, "units", units)
	}
	if hasChanges {
		e.writeChanges(b, indent+2, changes)
	}
	if !hasValue {
		return nil
	}
	return e.writeEmbedded(b, indent+2, "content", value, content, path)
}

// writeText writes a text value as stored: a self-verified block scalar (or
// the JSON-quoted fallback).
func (e *yamlEncoder) writeText(b *yamlBuffer, indent int, key, value string) {
	writeRendered(b, indent, PlainKey(key), scalarRepr(value))
}

// writeValue writes a non-text value (SOM §12.5): plain when it self-verifies, else
// the text path.
func (e *yamlEncoder) writeValue(b *yamlBuffer, indent int, key, value string) {
	if plain, ok := plainScalar(value); ok {
		b.writeln(strings.Repeat(" ", indent) + PlainKey(key) + ": " + plain)
	} else {
		e.writeText(b, indent, key, value)
	}
}

func (e *yamlEncoder) assertNothingLeft() error {
	var leftovers []string
	for p := range e.content {
		leftovers = append(leftovers, "content at `"+p+"`")
	}
	for p := range e.forms {
		leftovers = append(leftovers, "form values at `"+p+"`")
	}
	for p := range e.lists {
		leftovers = append(leftovers, "list items at `"+p+"`")
	}
	for p := range e.headlines {
		leftovers = append(leftovers, "headline at `"+p+"`")
	}
	for p := range e.codeSpecs {
		leftovers = append(leftovers, "codeSpec at `"+p+"`")
	}
	for p := range e.units {
		leftovers = append(leftovers, "units at `"+p+"`")
	}
	for p := range e.changes {
		leftovers = append(leftovers, "changes at `"+p+"`")
	}
	if len(leftovers) == 0 {
		return nil
	}
	sortStrings(leftovers)
	return yamlFormatErr(
		"document holds values the metadata tree cannot place: " +
			strings.Join(leftovers, "; "))
}

// sortStrings sorts s ascending (a tiny insertion sort keeps the file free of
// a sort import dependency at this call site's hot path — leftover lists are
// error paths and tiny).
func sortStrings(s []string) {
	for i := 1; i < len(s); i++ {
		for j := i; j > 0 && s[j] < s[j-1]; j-- {
			s[j], s[j-1] = s[j-1], s[j]
		}
	}
}

// --- Decode -------------------------------------------------------------------

// DecodeYaml parses a `*.tomspecs.yaml` file into its passes, matching every
// `document:` key against tree.
//
// Returns a *SpecYamlFormatException for a missing/unsupported `version:`
// (version 1 is rejected explicitly — the flat format has no compatibility
// path), for any key the metadata tree cannot place, and for malformed value
// shapes. A missing/empty `document:` pass decodes as an empty document. A
// text that does not read as YAML (a line the reader cannot place) is refused
// with its *YamlSyntaxError before the tree is looked at.
func DecodeYaml(yamlText string, tree *SomMetaTree) (*SpecYamlContents, error) {
	return DecodeYamlWithSchemas(yamlText, tree, nil)
}

// DecodeYamlWithSchemas is DecodeYaml with the resolver that finds the JSON
// Schemas of embedded members (nil: the bundled copies). An embedded member's
// node (SOM §12.3 rule 8) is read as its value and stored as its canonical
// YAML text, keys in the order of the schema schemas finds; a `changes` key
// holds a section's heading change ids.
func DecodeYamlWithSchemas(yamlText string, tree *SomMetaTree, schemas *SpecSchemaResolver) (*SpecYamlContents, error) {
	var root interface{}
	if strings.TrimSpace(yamlText) != "" {
		var err error
		if root, err = YamlParse(yamlText); err != nil {
			return nil, err
		}
	}
	rootMap, ok := root.(*YamlMap)
	if !ok {
		return nil, yamlFormatErr(
			"not a *.tomspecs.yaml mapping (expected version/document keys)")
	}
	version, hasVersion := rootMap.Get("version")
	if !hasVersion || parsedScalarStr(version) != itoa(FormatVersion) {
		if !hasVersion {
			return nil, yamlFormatErr(
				"missing `version:` (expected version: " + itoa(FormatVersion) + ")")
		}
		if parsedScalarStr(version) == "1" {
			return nil, yamlFormatErr(
				"format version 1 (flat path-map) is no longer supported; " +
					"re-save the document in the hierarchical v2 format")
		}
		return nil, yamlFormatErr(
			"unsupported format version `" + versionRepr(version) + "` (expected " +
				itoa(FormatVersion) + ")")
	}

	stamp := ""
	if raw, ok := rootMap.Get("modelVersion"); ok {
		stamp = parsedScalarStr(raw)
	}

	// The review pass is uninterpreted: its plain scalars keep their YAML 1.2
	// core-schema types (SOM §12.5: null, booleans, ints and floats kept
	// distinct), so it is read with the typed parser.
	var rev *YamlMap
	if rootMap.Has("review") {
		typed, err := YamlParseTyped(yamlText)
		if err != nil {
			return nil, err
		}
		if typedRoot, ok := typed.(*YamlMap); ok {
			rev, _ = typedRoot.GetOr("review").(*YamlMap)
		}
	}
	// An absent key stays nil so encode writes no pass; a present one —
	// `review: {}`, or a bare `review:` — is a pass, and is written back.
	if rev == nil && rootMap.Has("review") {
		rev = NewYamlMap()
	}

	document := NewSpecDocument()
	document.ModelVersion = stamp
	docPass, hasDoc := rootMap.Get("document")
	docMap, docIsMap := docPass.(*YamlMap)
	if hasDoc && docPass != nil && !docIsMap {
		return nil, yamlFormatErr("`document:` must be a mapping")
	}
	if docIsMap && docMap.Len() > 0 {
		rootKey := NodeKey(tree.Root)
		keys := docMap.Keys()
		if len(keys) != 1 || keys[0] != rootKey {
			found := make([]string, 0, len(keys))
			for _, k := range keys {
				found = append(found, "`"+k+"`")
			}
			return nil, yamlFormatErr(
				"expected the single document root key `" + rootKey + "`, found: " +
					strings.Join(found, ", "))
		}
		body := docMap.GetOr(keys[0])
		if body != nil {
			bodyMap, ok := body.(*YamlMap)
			if !ok {
				return nil, yamlFormatErr(
					"root `" + rootKey + "` must hold a mapping, not a scalar")
			}
			d := &yamlDecoder{doc: document, tree: tree, schemasGiven: schemas}
			// An embedded member's node is any YAML (flow collections,
			// anchors, quoted and folded scalars), which the codec's own
			// reader does not cover: a document whose tree has one is also
			// read by the full reader, walked beside the first.
			var full *YamlNode
			if SpecTreeHasEmbedded(tree) {
				whole, err := ParseYamlNode(yamlText)
				if err != nil {
					d.fullFailed = true
					d.fullError = err.Error()
				} else {
					full = yamlFullChild(yamlFullChild(whole, "document"), keys[0])
				}
			}
			if err := d.loadMapping(tree.Root, tree.Root.Segment(), bodyMap, full); err != nil {
				return nil, err
			}
		}
	}

	return &SpecYamlContents{Document: document, Review: rev, ModelVersion: stamp}, nil
}

// versionRepr renders the raw parsed `version:` value for the unsupported-
// version error message (mirroring JS/TS string interpolation, where a
// non-scalar mapping renders as "[object Object]").
func versionRepr(v interface{}) string {
	switch v.(type) {
	case *YamlMap:
		return "[object Object]"
	default:
		return parsedScalarStr(v)
	}
}

// yamlDecoder is one decode run: it walks a parsed YAML mapping alongside the
// metadata tree and populates doc. Any key that matches nothing at its
// position is an error.
type yamlDecoder struct {
	doc  *SpecDocument
	tree *SomMetaTree

	schemasGiven *SpecSchemaResolver
	// fullFailed is whether the full reader did not read the document, and
	// fullError why.
	fullFailed bool
	fullError  string
}

func (d *yamlDecoder) schemas() *SpecSchemaResolver {
	if d.schemasGiven == nil {
		d.schemasGiven = NewSpecSchemaResolver(nil, "", nil)
	}
	return d.schemasGiven
}

// yamlFullKeyText is the text of a full-reader key scalar.
func yamlFullKeyText(k *YamlNode) string {
	if s, ok := k.Value.(string); ok {
		return s
	}
	if k.Value == nil {
		return "null"
	}
	return ReviewScalar(k.Value)
}

// yamlFullChild is the full reader's node under key of the mapping node full.
func yamlFullChild(full *YamlNode, key string) *YamlNode {
	if full == nil || full.Kind != YamlNodeMap {
		return nil
	}
	for _, e := range full.Entries {
		if e.Key.Kind == YamlNodeScalar && yamlFullKeyText(e.Key) == key {
			return e.Value
		}
	}
	return nil
}

// changesOf is the heading change ids of a `changes:` key (SOM §12.3 rule 6):
// a YAML list of scalars, each kept as written; a scalar is read as the text
// of a heading's `changes` value. A mapping, or a list item that is not a
// scalar, does not read.
func (d *yamlDecoder) changesOf(value interface{}, path string) ([]string, error) {
	if value == nil {
		return nil, nil
	}
	if seq, ok := value.([]interface{}); ok {
		out := make([]string, 0, len(seq))
		for _, item := range seq {
			s, err := decoderScalarOf(item, path+" (changes)")
			if err != nil {
				return nil, err
			}
			out = append(out, s)
		}
		return out, nil
	}
	text, err := decoderScalarOf(value, path+" (changes)")
	if err != nil {
		return nil, err
	}
	if text == "" {
		return nil, nil
	}
	return SplitChanges(text), nil
}

func (d *yamlDecoder) loadChanges(value interface{}, path string) error {
	items, err := d.changesOf(value, path)
	if err != nil {
		return err
	}
	d.doc.SetChanges(path, items)
	return nil
}

// loadEmbedded loads an embedded member (SOM §12.3 rule 8): the node is the
// value. A mapping holding `content` and at least one of `headline`,
// `codeSpec`, `units`, `changes`, and no other key, is the extended form of a
// member that carries them; its `content` is the value. The value is stored
// as its canonical YAML text (keys in its schema's order).
func (d *yamlDecoder) loadEmbedded(content *SpecEmbeddedContent, path, key string, value interface{},
	full *YamlNode) error {
	if d.fullFailed {
		return yamlFormatErr("embedded value `" + key + "` at `" + path +
			"`: the document does not read as YAML: " + d.fullError)
	}
	if full == nil {
		return yamlFormatErr("embedded value `" + key + "` at `" + path + "`: its node was not found")
	}
	reserved := map[string]bool{"headline": true, "codeSpec": true, "units": true, "changes": true, "content": true}
	node := full
	if full.Kind == YamlNodeMap {
		allReserved, hasContent, hasOther := true, false, false
		for _, e := range full.Entries {
			scalar := e.Key.Kind == YamlNodeScalar
			k := ""
			if scalar {
				k = yamlFullKeyText(e.Key)
			}
			if !scalar || !reserved[k] {
				allReserved = false
			}
			if scalar && k == "content" {
				hasContent = true
			}
			if scalar && k != "content" {
				hasOther = true
			}
		}
		if allReserved && hasContent && hasOther {
			valueMap, _ := value.(*YamlMap)
			for _, e := range full.Entries {
				k := yamlFullKeyText(e.Key)
				var v interface{}
				if valueMap != nil {
					v = valueMap.GetOr(k)
				}
				switch k {
				case "headline":
					text, err := decoderScalarOf(v, path+" (headline)")
					if err != nil {
						return err
					}
					d.doc.SetHeadline(path, text)
				case "codeSpec":
					text, err := decoderScalarOf(v, path+" (codeSpec)")
					if err != nil {
						return err
					}
					d.doc.SetCodeSpec(path, text)
				case "units":
					text, err := decoderScalarOf(v, path+" (units)")
					if err != nil {
						return err
					}
					d.doc.SetUnits(path, text)
				case "changes":
					if err := d.loadChanges(v, path); err != nil {
						return err
					}
				default:
					node = e.Value
				}
			}
		}
	}
	json, err := embeddedValueOfYamlNode(node)
	if err != nil {
		return yamlFormatErr("embedded value `" + key + "` at `" + path + "`: " + err.Error())
	}
	d.doc.setContentRaw(path, WriteEmbeddedYaml(json, EmbeddedSchemaView(content, d.schemas())))
	return nil
}

func (d *yamlDecoder) loadMapping(node *SomMetaNode, path string, body *YamlMap, full *YamlNode) error {
	for _, key := range body.Keys() {
		value := body.GetOr(key)
		if child := decoderChildByKey(node, key); child != nil {
			if err := d.loadChild(child, SpecPathJoin(path, child.Segment()), key, value,
				yamlFullChild(full, key)); err != nil {
				return err
			}
			continue
		}
		if key == "content" {
			v, err := decoderScalarOf(value, path+"/content")
			if err != nil {
				return err
			}
			d.doc.SetContent(path, v)
			continue
		}
		if key == "headline" {
			v, err := decoderScalarOf(value, path+" (headline)")
			if err != nil {
				return err
			}
			d.doc.SetHeadline(path, v)
			continue
		}
		if key == "codeSpec" {
			v, err := decoderScalarOf(value, path+" (codeSpec)")
			if err != nil {
				return err
			}
			d.doc.SetCodeSpec(path, v)
			continue
		}
		if key == "units" {
			v, err := decoderScalarOf(value, path+" (units)")
			if err != nil {
				return err
			}
			d.doc.SetUnits(path, v)
			continue
		}
		if key == "changes" {
			if err := d.loadChanges(value, path); err != nil {
				return err
			}
			continue
		}
		return yamlFormatErr(
			"key `" + key + "` under `" + path + "` matches no member of " +
				node.DebugName() + " (expected one of: " +
				strings.Join(decoderExpectedKeys(node), ", ") + ")")
	}
	return nil
}

func decoderChildByKey(node *SomMetaNode, key string) *SomMetaNode {
	for _, c := range node.Children {
		if NodeKey(c) == key {
			return c
		}
	}
	return nil
}

func decoderExpectedKeys(node *SomMetaNode) []string {
	out := make([]string, 0, len(node.Children)+1)
	for _, c := range node.Children {
		out = append(out, "`"+NodeKey(c)+"`")
	}
	return append(out, "`content`", "`headline`", "`codeSpec`", "`units`", "`changes`")
}

func (d *yamlDecoder) loadChild(
	child *SomMetaNode, path, key string, value interface{}, full *YamlNode,
) error {
	if child.Kind == SomMetaKindContent {
		if embedded := SpecEmbeddedContentOfMeta(child.ContentType); embedded != nil {
			return d.loadEmbedded(embedded, path, key, value, full)
		}
	}
	switch child.Kind {
	case SomMetaKindContent, SomMetaKindScalar, SomMetaKindEnumValue:
		// A populated mapping is a headline-/codeSpec-/units-extended scalar node
		// (YRD3 + codespecs_mapping.md §9.2 + SOM §12.3 rule 6):
		// `{headline?: …, codeSpec?: …, units?: …, content: …}`. An
		// empty mapping is the hand-rolled parser's spelling of a bare `key:` and
		// stays the empty scalar.
		if m, isMap := value.(*YamlMap); isMap && m.Len() > 0 {
			return d.loadScalarWithMeta(path, key, m)
		}
		v, err := decoderScalarOf(value, path)
		if err != nil {
			return err
		}
		d.doc.SetContent(path, v)
		return nil
	case SomMetaKindForm:
		fields, ok := value.(*YamlMap)
		if !ok {
			return yamlFormatErr(
				"form `" + key + "` at `" + path + "` must hold a field mapping")
		}
		meta := child.Form
		if meta == nil {
			meta = &SomFormMeta{}
		}
		for _, name := range fields.Keys() {
			field := meta.FieldNamed(name)
			if field == nil {
				if name == "headline" {
					v, err := decoderScalarOf(fields.GetOr(name), path+" (headline)")
					if err != nil {
						return err
					}
					d.doc.SetHeadline(path, v)
					continue
				}
				if name == "codeSpec" {
					v, err := decoderScalarOf(fields.GetOr(name), path+" (codeSpec)")
					if err != nil {
						return err
					}
					d.doc.SetCodeSpec(path, v)
					continue
				}
				if name == "units" {
					v, err := decoderScalarOf(fields.GetOr(name), path+" (units)")
					if err != nil {
						return err
					}
					d.doc.SetUnits(path, v)
					continue
				}
				if name == "changes" {
					// The form's own heading change ids (SOM §11.2) — only
					// reachable when the model declares no field literally
					// named `changes`.
					if err := d.loadChanges(fields.GetOr(name), path); err != nil {
						return err
					}
					continue
				}
				if name == "content" {
					// The form's preamble (SOM §11.4 rule 7 / §12.2).
					v, err := decoderScalarOf(fields.GetOr(name), path+"/content")
					if err != nil {
						return err
					}
					d.doc.SetContent(path, v)
					continue
				}
				return yamlFormatErr(
					"form `" + path + "` has no field `" + name + "` in the model")
			}
			v, err := decoderScalarOf(fields.GetOr(name), path+"."+name)
			if err != nil {
				return err
			}
			d.doc.SetFormField(path, name, v)
		}
		return nil
	case SomMetaKindSection, SomMetaKindComplex:
		if value == nil {
			return nil
		}
		mapping, ok := value.(*YamlMap)
		if !ok {
			return yamlFormatErr(
				"section `" + key + "` at `" + path + "` must hold a mapping, " +
					"not a scalar")
		}
		return d.loadMapping(child, path, mapping, full)
	case SomMetaKindList:
		if value == nil {
			return nil
		}
		items, ok := value.(*YamlMap)
		if !ok {
			return yamlFormatErr(
				"list `" + key + "` at `" + path + "` must hold an item mapping")
		}
		return d.loadList(child, path, items, full)
	}
	return nil
}

func (d *yamlDecoder) loadList(node *SomMetaNode, path string, items *YamlMap, full *YamlNode) error {
	anonymous := regexp.MustCompile(
		"^" + regexp.QuoteMeta(node.MemberName) + "-[0-9]+$")
	for _, key := range items.Keys() {
		value := items.GetOr(key)
		if key == "headline" {
			// The list container's own stored headline (YRD3), not an item.
			v, err := decoderScalarOf(value, path+" (headline)")
			if err != nil {
				return err
			}
			d.doc.SetHeadline(path, v)
			continue
		}
		if key == "codeSpec" {
			// The list container's own codeSpec mapping (codespecs_mapping.md §9.2), not
			// an item.
			v, err := decoderScalarOf(value, path+" (codeSpec)")
			if err != nil {
				return err
			}
			d.doc.SetCodeSpec(path, v)
			continue
		}
		if key == "units" {
			// The list container's own generation units (SOM §11.2), not an item.
			v, err := decoderScalarOf(value, path+" (units)")
			if err != nil {
				return err
			}
			d.doc.SetUnits(path, v)
			continue
		}
		if key == "changes" {
			// The list container's own heading change ids (SOM §11.2).
			if err := d.loadChanges(value, path); err != nil {
				return err
			}
			continue
		}
		var itemPath string
		if anonymous.MatchString(key) {
			itemPath = d.doc.AddListItem(path)
		} else {
			p, err := d.doc.AddListItemWithSectionID(path, key)
			if err != nil {
				return err
			}
			itemPath = p
		}
		element := node.ElementNode
		if element == nil {
			// Scalar list item: the value is the item itself — or a `{headline?: …,
			// codeSpec?: …, content: …}` mapping when it carries a stored headline
			// and/or codeSpec (YRD3 + codespecs_mapping.md §9.2). The hand-rolled parser
			// cannot distinguish a bare `key:` (null) from `key: {}`, so an empty
			// mapping counts as "no value" here (Python raises on an explicit `{}`).
			if seq, isSeq := value.([]interface{}); isSeq {
				_ = seq
				return yamlFormatErr(
					"scalar list item `" + key + "` at `" + path + "` must hold a scalar")
			}
			if m, isMap := value.(*YamlMap); isMap {
				if m.Len() > 0 {
					if err := d.loadScalarWithMeta(itemPath, key, m); err != nil {
						return err
					}
				}
				continue
			}
			if value != nil {
				d.doc.SetContent(itemPath, parsedScalarStr(value))
			}
			continue
		}
		if value == nil {
			continue
		}
		mapping, ok := value.(*YamlMap)
		if !ok {
			return yamlFormatErr(
				"list item `" + key + "` at `" + path + "` must hold a mapping " +
					"(use `{}` for an empty item)")
		}
		if err := d.loadMapping(element, itemPath, mapping, yamlFullChild(full, key)); err != nil {
			return err
		}
	}
	return nil
}

// loadScalarWithMeta loads a headline-/codeSpec-/units-extended scalar node
// (YRD3 + codespecs_mapping.md §9.2 + SOM §12.3 rule 6): a mapping holding only
// the literal keys `headline`, `codeSpec`, `units` and `content`.
func (d *yamlDecoder) loadScalarWithMeta(path, key string, value *YamlMap) error {
	for _, name := range value.Keys() {
		v := value.GetOr(name)
		switch name {
		case "headline":
			s, err := decoderScalarOf(v, path+" (headline)")
			if err != nil {
				return err
			}
			d.doc.SetHeadline(path, s)
		case "codeSpec":
			s, err := decoderScalarOf(v, path+" (codeSpec)")
			if err != nil {
				return err
			}
			d.doc.SetCodeSpec(path, s)
		case "units":
			s, err := decoderScalarOf(v, path+" (units)")
			if err != nil {
				return err
			}
			d.doc.SetUnits(path, s)
		case "changes":
			if err := d.loadChanges(v, path); err != nil {
				return err
			}
		case "content":
			s, err := decoderScalarOf(v, path+"/content")
			if err != nil {
				return err
			}
			d.doc.SetContent(path, s)
		default:
			return yamlFormatErr(
				"scalar node `" + key + "` at `" + path + "` may only hold " +
					"`headline`/`codeSpec`/`units`/`changes`/`content` keys when written as a mapping, " +
					"found `" + name + "`")
		}
	}
	return nil
}

// decoderScalarOf coerces a parsed leaf value to the document's string store.
// The hand-rolled parser yields an empty mapping for a bare `key:` (where a
// real YAML parser yields null), so an *empty* mapping counts as the empty
// string; a populated mapping or a sequence is still a structural error.
func decoderScalarOf(value interface{}, where string) (string, error) {
	if value == nil {
		return "", nil
	}
	if _, isSeq := value.([]interface{}); isSeq {
		return "", yamlFormatErr("expected a scalar value at `" + where + "`")
	}
	if m, isMap := value.(*YamlMap); isMap {
		if m.Len() == 0 {
			return "", nil
		}
		return "", yamlFormatErr("expected a scalar value at `" + where + "`")
	}
	return parsedScalarStr(value), nil
}
