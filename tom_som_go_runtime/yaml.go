package somruntime

// yaml.go — a minimal, dependency-free YAML reader for the constrained
// `*.tomspecs.yaml` subset the SpecDocumentYaml codec emits, a faithful port of
// `tom_som_dart_runtime/lib/src/yaml.dart` (and the TypeScript `yaml.ts`).
//
// The runtime ships with no external libraries, so this hand-rolled indentation
// parser stands in for package:yaml / PyYAML. It supports exactly what the
// encoder produces (and what the self-verify round-trip probe needs): block
// mappings, block sequences ("- item"), literal block scalars (|, |-, |2, |2- …),
// JSON-quoted flow scalars, plain integers, and the empty flow collections
// {} / [].
//
// The dynamic value model is interface{}: mappings are *YamlMap (insertion
// ordered — Go's native maps are unordered, but the hierarchical codec walks
// keys in document order, exactly like the JS/TS objects and Python dicts of
// the other ports), sequences are []interface{}, scalars are string or int.
// JSON-quoted scalars are parsed with encoding/json. YamlParseTyped additionally
// reads plain scalars by the YAML 1.2 core schema (SOM §12.5: nil, bool, int —
// float64 beyond 64 bits —, float64, JSON flow collections; an empty value is
// nil) — used for the uninterpreted `review:` pass and the CodeSpecs records.

import (
	"encoding/json"
	"math"
	"math/big"
	"regexp"
	"strconv"
	"strings"
)

// YamlMap is an insertion-ordered string-keyed mapping — the Go analogue of a
// JavaScript object / Python dict for the parsed YAML value model. Iterating
// Keys() yields keys in first-insertion order (a later Set of an existing key
// replaces the value but keeps the original position), which is what makes the
// hierarchical decode walk deterministic and byte-compatible with the other
// language ports.
type YamlMap struct {
	keys   []string
	values map[string]interface{}
}

// NewYamlMap returns an empty ordered mapping.
func NewYamlMap() *YamlMap {
	return &YamlMap{values: map[string]interface{}{}}
}

// Set stores value under key, preserving the key's first-insertion position.
func (m *YamlMap) Set(key string, value interface{}) {
	if _, ok := m.values[key]; !ok {
		m.keys = append(m.keys, key)
	}
	m.values[key] = value
}

// Get returns the value stored under key, and ok=false when absent.
func (m *YamlMap) Get(key string) (interface{}, bool) {
	v, ok := m.values[key]
	return v, ok
}

// GetOr returns the value stored under key, or nil when absent.
func (m *YamlMap) GetOr(key string) interface{} {
	return m.values[key]
}

// Has reports whether key is present.
func (m *YamlMap) Has(key string) bool {
	_, ok := m.values[key]
	return ok
}

// Keys returns the keys in insertion order (the backing slice; callers must
// not mutate it).
func (m *YamlMap) Keys() []string {
	return m.keys
}

// Len returns the number of entries.
func (m *YamlMap) Len() int {
	return len(m.keys)
}

func yamlNewMap() *YamlMap {
	return NewYamlMap()
}

func yamlLeading(line string) int {
	n := 0
	for n < len(line) && line[n] == ' ' {
		n++
	}
	return n
}

func yamlIsInteger(s string) bool {
	if len(s) == 0 {
		return false
	}
	i := 0
	if s[0] == '-' || s[0] == '+' {
		i = 1
		if len(s) == 1 {
			return false
		}
	}
	for ; i < len(s); i++ {
		if s[i] < '0' || s[i] > '9' {
			return false
		}
	}
	return true
}

func yamlFindColon(content string) int {
	if strings.HasPrefix(content, "\"") {
		i := 1
		for i < len(content) {
			c := content[i]
			if c == '\\' {
				i += 2
				continue
			}
			if c == '"' {
				i++
				break
			}
			i++
		}
		idx := strings.Index(content[i:], ":")
		if idx < 0 {
			return -1
		}
		return i + idx
	}
	return strings.Index(content, ":")
}

func yamlParseScalarKey(keyPart string) string {
	if strings.HasPrefix(keyPart, "\"") {
		var v string
		if err := json.Unmarshal([]byte(keyPart), &v); err != nil {
			return ""
		}
		return v
	}
	return keyPart
}

type yamlReader struct {
	lines []string
	idx   int
	// typed reads plain scalars by the YAML 1.2 core schema (yamlTypedPlain)
	// instead of keeping them as strings.
	typed bool
}

var (
	yamlDecimalIntPattern = regexp.MustCompile(`^[-+]?[0-9]+$`)
	yamlOctalIntPattern   = regexp.MustCompile(`^0o[0-7]+$`)
	yamlHexIntPattern     = regexp.MustCompile(`^0x[0-9a-fA-F]+$`)
	yamlFloatPattern      = regexp.MustCompile(
		`^[-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?$`)
	yamlInfPattern = regexp.MustCompile(`^[-+]?\.(inf|Inf|INF)$`)
	yamlNaNPattern = regexp.MustCompile(`^\.(nan|NaN|NAN)$`)
)

// yamlTypedPlain is the YAML 1.2 core-schema reading of a plain scalar t
// (SOM §12.5, review scalars — the schema package:yaml applies):
//
//   - null: `~`, `null`, `Null`, `NULL` and the empty scalar → nil;
//   - bool: `true|True|TRUE|false|False|FALSE` → bool;
//   - int: `[-+]?[0-9]+`, `0o[0-7]+`, `0x[0-9a-fA-F]+` → int (a 64-bit
//     integer). An integer outside the signed 64-bit range is read as a
//     float64, as package:yaml reads it;
//   - float: `[-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?`,
//     `[-+]?\.(inf|Inf|INF)`, `\.(nan|NaN|NAN)` → float64.
//
// An int and a float64 stay distinct, so a whole float (`3.0`) is written back
// as a float and an integer (`3`) as an integer. A JSON flow collection (the
// form the review writer gives a list) is parsed as JSON. Anything else stays
// the string it is. Quoted and block scalars never reach this function: they
// are always strings.
func yamlTypedPlain(t string) interface{} {
	switch t {
	case "", "~", "null", "Null", "NULL":
		return nil
	case "true", "True", "TRUE":
		return true
	case "false", "False", "FALSE":
		return false
	}
	switch {
	case yamlDecimalIntPattern.MatchString(t):
		return yamlIntOrFloat(t, 10)
	case yamlOctalIntPattern.MatchString(t):
		return yamlIntOrFloat(t[2:], 8)
	case yamlHexIntPattern.MatchString(t):
		return yamlIntOrFloat(t[2:], 16)
	case yamlFloatPattern.MatchString(t):
		// An out-of-range literal parses to ±Inf / 0 with ErrRange: keep the
		// value, as package:yaml (double.parse) does.
		f, _ := strconv.ParseFloat(t, 64)
		return f
	case yamlInfPattern.MatchString(t):
		if t[0] == '-' {
			return math.Inf(-1)
		}
		return math.Inf(1)
	case yamlNaNPattern.MatchString(t):
		return math.NaN()
	}
	if strings.HasPrefix(t, "[") || strings.HasPrefix(t, "{") {
		dec := json.NewDecoder(strings.NewReader(t))
		dec.UseNumber()
		var v interface{}
		if err := dec.Decode(&v); err == nil && !dec.More() {
			return yamlFromJSON(v)
		}
	}
	return t
}

// yamlIntOrFloat reads digits (in base) as an int when it fits a signed 64-bit
// integer, and as the nearest float64 otherwise.
func yamlIntOrFloat(digits string, base int) interface{} {
	if n, err := strconv.ParseInt(digits, base, 64); err == nil {
		if int64(int(n)) == n {
			return int(n)
		}
		return n
	}
	b, ok := new(big.Int).SetString(strings.TrimPrefix(digits, "+"), base)
	if !ok {
		return digits
	}
	f, _ := new(big.Float).SetInt(b).Float64()
	return f
}

// yamlFromJSON converts an encoding/json value (decoded with UseNumber) into
// the parser's value model: objects become *YamlMap (keys sorted — JSON object
// order is not kept by encoding/json), integral numbers int, others float64.
func yamlFromJSON(v interface{}) interface{} {
	switch t := v.(type) {
	case map[string]interface{}:
		keys := make([]string, 0, len(t))
		for k := range t {
			keys = append(keys, k)
		}
		sortStrings(keys)
		m := yamlNewMap()
		for _, k := range keys {
			m.Set(k, yamlFromJSON(t[k]))
		}
		return m
	case []interface{}:
		out := make([]interface{}, len(t))
		for i, e := range t {
			out[i] = yamlFromJSON(e)
		}
		return out
	case json.Number:
		if n, err := strconv.Atoi(string(t)); err == nil {
			return n
		}
		if f, err := t.Float64(); err == nil {
			return f
		}
		return string(t)
	default:
		return v
	}
}

func (y *yamlReader) nextSignificant(from int) int {
	for i := from; i < len(y.lines); i++ {
		t := strings.TrimSpace(y.lines[i])
		if t == "" || strings.HasPrefix(t, "#") {
			continue
		}
		return i
	}
	return -1
}

func (y *yamlReader) parseNode(minIndent int) interface{} {
	i := y.nextSignificant(y.idx)
	if i == -1 {
		return yamlNewMap()
	}
	line := y.lines[i]
	indent := yamlLeading(line)
	if indent < minIndent {
		return yamlNewMap()
	}
	content := line[indent:]
	if content == "-" || strings.HasPrefix(content, "- ") {
		return y.parseSequence(indent)
	}
	return y.parseMapping(indent)
}

func (y *yamlReader) parseMapping(indent int) interface{} {
	m := yamlNewMap()
	for {
		i := y.nextSignificant(y.idx)
		if i == -1 {
			break
		}
		line := y.lines[i]
		curIndent := yamlLeading(line)
		if curIndent != indent {
			break // dedent → belongs to the parent; over-indent shouldn't occur.
		}
		y.idx = i + 1
		content := line[indent:]
		colon := yamlFindColon(content)
		if colon < 0 {
			// A line of a mapping without a key: refused, never skipped —
			// skipping it reads a shorter document than the file holds.
			panic(yamlUnreadLine(y.lines, i, "a mapping entry needs a key"))
		}
		key := yamlParseScalarKey(strings.TrimSpace(content[:colon]))
		rest := strings.TrimSpace(content[colon+1:])
		var value interface{}
		if rest == "" {
			value = y.parseNestedAfterKey(indent)
			if vm, isMap := value.(*YamlMap); y.typed && isMap && vm.Len() == 0 {
				value = nil // an empty value is null (YAML 1.2 core schema).
			}
		} else if strings.HasPrefix(rest, "|") || strings.HasPrefix(rest, ">") {
			value = y.parseBlockScalar(rest, indent)
		} else {
			value = y.parseFlowScalar(rest)
		}
		m.Set(key, value)
	}
	return m
}

func (y *yamlReader) parseSequence(indent int) interface{} {
	list := []interface{}{}
	for {
		i := y.nextSignificant(y.idx)
		if i == -1 {
			break
		}
		line := y.lines[i]
		curIndent := yamlLeading(line)
		if curIndent != indent {
			break
		}
		content := line[indent:]
		if content != "-" && !strings.HasPrefix(content, "- ") {
			break
		}
		y.idx = i + 1
		itemText := ""
		if content != "-" {
			itemText = strings.TrimSpace(content[2:])
		}
		if itemText == "" {
			list = append(list, y.parseNestedAfterKey(indent))
		} else if strings.HasPrefix(itemText, "|") || strings.HasPrefix(itemText, ">") {
			list = append(list, y.parseBlockScalar(itemText, indent))
		} else {
			// A `- key: …` item is a mapping whose first entry sits on the dash
			// line; rewrite the dash as indentation and re-parse as a mapping.
			colon := yamlFindColon(itemText)
			isMapEntry := colon >= 0 &&
				(colon == len(itemText)-1 || itemText[colon+1] == ' ')
			if isMapEntry {
				y.idx = i
				y.lines[i] = strings.Repeat(" ", indent+2) + line[indent+2:]
				list = append(list, y.parseMapping(indent+2))
			} else {
				list = append(list, y.parseFlowScalar(itemText))
			}
		}
	}
	return list
}

func (y *yamlReader) parseNestedAfterKey(parentIndent int) interface{} {
	i := y.nextSignificant(y.idx)
	if i == -1 {
		return yamlNewMap()
	}
	childIndent := yamlLeading(y.lines[i])
	if childIndent <= parentIndent {
		return yamlNewMap()
	}
	return y.parseNode(childIndent)
}

func (y *yamlReader) parseFlowScalar(s string) interface{} {
	t := strings.TrimSpace(s)
	if t == "{}" {
		return yamlNewMap()
	}
	if t == "[]" {
		return []interface{}{}
	}
	if strings.HasPrefix(t, "\"") {
		var v string
		if err := json.Unmarshal([]byte(t), &v); err == nil {
			return v
		}
		return t
	}
	if y.typed {
		return yamlTypedPlain(t)
	}
	if yamlIsInteger(t) {
		return atoi(t)
	}
	return t
}

// parseBlockScalar parses a literal block scalar starting at header (e.g. "|2-")
// whose body lines follow. keyIndent is the indentation of the owning
// key/sequence line.
func (y *yamlReader) parseBlockScalar(header string, keyIndent int) string {
	p := 1 // skip the leading '|' (or '>').
	explicitIndent := -1
	digitsStart := p
	for p < len(header) && header[p] >= '0' && header[p] <= '9' {
		p++
	}
	if p > digitsStart {
		explicitIndent = atoi(header[digitsStart:p])
	}
	chomp := byte(' ')
	for p < len(header) {
		c := header[p]
		if c == '-' || c == '+' {
			chomp = c
		}
		p++
	}

	// Collect the raw body: blank lines plus any line indented past the key.
	var rawBody []string
	for y.idx < len(y.lines) {
		l := y.lines[y.idx]
		if strings.TrimSpace(l) == "" {
			rawBody = append(rawBody, "")
			y.idx++
			continue
		}
		if yamlLeading(l) <= keyIndent {
			break
		}
		rawBody = append(rawBody, l)
		y.idx++
	}
	// Drop trailing blank lines that actually belong to the following node.
	for len(rawBody) > 0 && rawBody[len(rawBody)-1] == "" {
		rawBody = rawBody[:len(rawBody)-1]
	}

	var contentIndent int
	if explicitIndent >= 0 {
		contentIndent = keyIndent + explicitIndent
	} else {
		contentIndent = int(^uint(0) >> 1) // max int
		for _, l := range rawBody {
			if l != "" {
				if ld := yamlLeading(l); ld < contentIndent {
					contentIndent = ld
				}
			}
		}
		if contentIndent == int(^uint(0)>>1) {
			contentIndent = keyIndent + 1
		}
	}

	var body []string
	for _, l := range rawBody {
		if l == "" {
			body = append(body, "")
		} else {
			strip := contentIndent
			if strip > len(l) {
				strip = len(l)
			}
			body = append(body, l[strip:])
		}
	}

	joined := strings.Join(body, "\n")
	if chomp == '-' {
		return strings.TrimRight(joined, "\n")
	}
	if chomp == '+' {
		return joined
	}
	// Clip (default): exactly one trailing newline when non-empty.
	clipped := strings.TrimRight(joined, "\n")
	if clipped == "" {
		return ""
	}
	return clipped + "\n"
}

// YamlParse parses text into the value model (a *YamlMap or []interface{};
// an empty text is an empty mapping). Every line is read, or the text is
// refused: a mapping line without a key, or a line left after the top-level
// node (a dedent back past it), is a *YamlSyntaxError naming its 1-based line.
func YamlParse(text string) (interface{}, error) {
	return yamlParse(text, false)
}

// YamlParseTyped parses text like YamlParse, but reads plain scalars by the
// YAML 1.2 core schema (SOM §12.5, see yamlTypedPlain: null, booleans, int and
// float64 kept distinct, JSON flow collections; an empty value is nil) instead
// of keeping them as strings — the reading the uninterpreted
// `review:` pass needs to round-trip its values' types. A text that does not
// read is refused as by YamlParse.
func YamlParseTyped(text string) (interface{}, error) {
	return yamlParse(text, true)
}

func yamlParse(text string, typed bool) (value interface{}, err error) {
	lines := strings.Split(text, "\n")
	y := &yamlReader{lines: lines, idx: 0, typed: typed}
	first := y.nextSignificant(0)
	if first == -1 {
		return yamlNewMap(), nil
	}
	defer func() {
		if rec := recover(); rec != nil {
			se, ok := rec.(*YamlSyntaxError)
			if !ok {
				panic(rec)
			}
			value, err = nil, se
		}
	}()
	value = y.parseNode(0)
	// Every line is read, or the text is refused: a line the reader cannot
	// place (a dedent back past the top-level node) would otherwise drop it
	// and all after it without a word.
	if left := y.nextSignificant(y.idx); left != -1 {
		panic(yamlUnreadLine(lines, left,
			"it is not inside the document's top-level node"))
	}
	return value, nil
}

// yamlUnreadLine is the refusal of line i (0-based) of lines: the 1-based
// line, why, and the line's trimmed text (cut at 80 characters with …).
func yamlUnreadLine(lines []string, i int, why string) *YamlSyntaxError {
	text := strings.TrimSpace(lines[i])
	if r := []rune(text); len(r) > 80 {
		text = string(r[:79]) + "…"
	}
	return &YamlSyntaxError{
		Message: "line " + strconv.Itoa(i+1) + " cannot be read: " + why + ": " + text,
		Line:    i + 1,
	}
}

// YamlParseMap parses text, returning a mapping (empty when not a mapping);
// a text that does not read is refused as by YamlParse.
func YamlParseMap(text string) (*YamlMap, error) {
	v, err := YamlParse(text)
	if err != nil {
		return nil, err
	}
	if m, ok := v.(*YamlMap); ok {
		return m, nil
	}
	return yamlNewMap(), nil
}
