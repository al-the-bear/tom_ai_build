package somruntime

// yaml_full.go — the full YAML reader: YAML 1.2 nodes with their source spans,
// a port of the TypeScript runtime's `parseYamlNode` (`yaml.ts`), which stands
// in for `package:yaml`'s `loadYamlNode` of the Dart reference.
//
// The reader of yaml.go covers the codec's own output. Embedded sections (SOM
// §11.3 rule 7) hold YAML a person writes — flow collections, anchors and
// aliases, quoted and folded scalars, comments — and the checks report each
// node's line, so they read it with this one: a recursive-descent reader of
// one YAML 1.2 document into nodes that keep their place in the text.
//
// Offsets are byte offsets into the text (the syntax characters are ASCII, so
// a multi-byte character is only ever copied through).

import (
	"strconv"
	"strings"
	"unicode/utf8"
)

// YamlSyntaxError is a YAML text that does not read: the reason and the
// 1-based line the reader stopped at.
type YamlSyntaxError struct {
	Message string
	Line    int
}

func (e *YamlSyntaxError) Error() string {
	return e.Message
}

// The kinds of a YamlNode.
const (
	YamlNodeScalar = "scalar"
	YamlNodeMap    = "map"
	YamlNodeSeq    = "seq"
)

// YamlNodeEntry is one entry of a mapping node, in the order written.
type YamlNodeEntry struct {
	Key   *YamlNode
	Value *YamlNode
}

// YamlNode is one node of ParseYamlNode: a scalar, a mapping or a sequence,
// with where it stands in the text. An alias is the anchored node itself.
type YamlNode struct {
	// Kind is YamlNodeScalar, YamlNodeMap or YamlNodeSeq.
	Kind string
	// Value is a scalar's value under the YAML 1.2 core schema: nil, bool,
	// int (float64 beyond 64 bits), float64 or string.
	Value interface{}
	// Style is how a scalar was written: plain, single, double, literal or
	// folded.
	Style string
	// Entries are a mapping's entries in the order written.
	Entries []YamlNodeEntry
	// Items are a sequence's items.
	Items []*YamlNode
	// Start is the byte offset of the node's first character, End the offset
	// after its last.
	Start, End int
	// Line is the 0-based line of Start.
	Line int
}

// ParseYamlNode reads one YAML 1.2 document into its nodes, each with its
// place in text (the core schema; an alias is the anchored node itself; an
// empty text is a null scalar at offset 0). The error is a *YamlSyntaxError
// naming the line where the text stops reading.
func ParseYamlNode(text string) (node *YamlNode, err error) {
	r := newYamlFullReader(text)
	defer func() {
		if rec := recover(); rec != nil {
			if se, ok := rec.(*YamlSyntaxError); ok {
				node, err = nil, se
				return
			}
			panic(rec)
		}
	}()
	return r.parseDocument(), nil
}

const yamlFlowIndicators = ",[]{}"

// yamlProps are the properties written before a node: anchor and tag.
type yamlProps struct {
	anchor, tag string
	hasAnchor   bool
	hasTag      bool
}

type yamlFullReader struct {
	src        string
	pos        int
	lineStarts []int
	anchors    map[string]*YamlNode
}

func newYamlFullReader(src string) *yamlFullReader {
	r := &yamlFullReader{src: src, lineStarts: []int{0}, anchors: map[string]*YamlNode{}}
	for i := 0; i < len(src); i++ {
		if src[i] == '\n' {
			r.lineStarts = append(r.lineStarts, i+1)
		}
	}
	return r
}

// --- positions -------------------------------------------------------------

func (r *yamlFullReader) lineOf(p int) int {
	lo, hi := 0, len(r.lineStarts)-1
	for lo < hi {
		mid := (lo + hi + 1) >> 1
		if r.lineStarts[mid] <= p {
			lo = mid
		} else {
			hi = mid - 1
		}
	}
	return lo
}

func (r *yamlFullReader) colOf(p int) int {
	return p - r.lineStarts[r.lineOf(p)]
}

func (r *yamlFullReader) fail(message string, at int) {
	if at > len(r.src) {
		at = len(r.src)
	}
	panic(&YamlSyntaxError{Message: message, Line: r.lineOf(at) + 1})
}

// ch is the byte at p, 0 past the end.
func (r *yamlFullReader) ch(p int) byte {
	if p >= 0 && p < len(r.src) {
		return r.src[p]
	}
	return 0
}

func yamlIsBlank(c byte) bool {
	return c == 0 || c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

func yamlIsSpace(c byte) bool {
	return c == ' ' || c == '\t'
}

func yamlIsFlowIndicator(c byte) bool {
	return c != 0 && strings.IndexByte(yamlFlowIndicators, c) >= 0
}

// skipInline skips spaces and tabs on the current line.
func (r *yamlFullReader) skipInline() {
	for yamlIsSpace(r.ch(r.pos)) {
		r.pos++
	}
}

// atLineEnd reports whether the rest of the current line holds nothing but a
// comment.
func (r *yamlFullReader) atLineEnd() bool {
	c := r.ch(r.pos)
	return c == 0 || c == '\n' || c == '\r' || c == '#'
}

// nextSig is the first significant position at or after p: spaces, line
// breaks and comments skipped.
func (r *yamlFullReader) nextSig(p int) int {
	i := p
	for i < len(r.src) {
		c := r.src[i]
		if c == ' ' || c == '\t' || c == '\n' || c == '\r' {
			i++
			continue
		}
		if c == '#' && (i == 0 || yamlIsBlank(r.src[i-1])) {
			for i < len(r.src) && r.src[i] != '\n' {
				i++
			}
			continue
		}
		return i
	}
	return len(r.src)
}

// isDocMarker reports whether p opens a document marker (`---` / `...`) at
// column 0.
func (r *yamlFullReader) isDocMarker(p int) bool {
	if r.colOf(p) != 0 || p+3 > len(r.src) {
		return false
	}
	three := r.src[p : p+3]
	return (three == "---" || three == "...") && yamlIsBlank(r.ch(p+3))
}

// --- the document ----------------------------------------------------------

func (r *yamlFullReader) parseDocument() *YamlNode {
	p := r.nextSig(0)
	// Directives.
	for p < len(r.src) && r.src[p] == '%' && r.colOf(p) == 0 {
		for p < len(r.src) && r.src[p] != '\n' {
			p++
		}
		p = r.nextSig(p)
	}
	explicitStart := false
	if p < len(r.src) && r.isDocMarker(p) && r.src[p:p+3] == "---" {
		r.pos = p + 3
		explicitStart = true
	} else {
		r.pos = p
	}
	var node *YamlNode
	q := r.nextSig(r.pos)
	if q >= len(r.src) || r.isDocMarker(q) {
		at := q
		if explicitStart {
			at = r.pos
		} else if q >= len(r.src) {
			at = 0
		}
		node = r.emptyScalar(at, nil)
	} else {
		node = r.parseNode(-1, false, true)
	}
	s := r.nextSig(r.pos)
	if s < len(r.src) && r.isDocMarker(s) && r.src[s:s+3] == "..." {
		s = r.nextSig(s + 3)
	}
	if s < len(r.src) {
		if r.isDocMarker(s) {
			r.fail("Only expected one document.", s)
		}
		r.fail("Expected end of document.", s)
	}
	return node
}

// --- properties ------------------------------------------------------------

// parseProps reads an anchor and / or a tag at the position, each followed by
// spaces.
func (r *yamlFullReader) parseProps() *yamlProps {
	props := &yamlProps{}
	for {
		c := r.ch(r.pos)
		if c == '&' && !props.hasAnchor {
			r.pos++
			start := r.pos
			for !yamlIsBlank(r.ch(r.pos)) && !yamlIsFlowIndicator(r.ch(r.pos)) {
				r.pos++
			}
			if r.pos == start {
				r.fail("Expected an anchor name.", r.pos)
			}
			props.anchor, props.hasAnchor = r.src[start:r.pos], true
			r.skipInline()
			continue
		}
		if c == '!' && !props.hasTag {
			start := r.pos
			if r.ch(r.pos+1) == '<' {
				closeAt := strings.IndexByte(r.src[r.pos:], '>')
				if closeAt < 0 {
					r.fail("Expected \">\".", r.pos)
				}
				r.pos += closeAt + 1
			} else {
				for !yamlIsBlank(r.ch(r.pos)) && !yamlIsFlowIndicator(r.ch(r.pos)) {
					r.pos++
				}
			}
			props.tag, props.hasTag = r.src[start:r.pos], true
			r.skipInline()
			continue
		}
		return props
	}
}

func (r *yamlFullReader) finish(node *YamlNode, props *yamlProps) *YamlNode {
	result := node
	if props != nil && props.hasTag {
		result = r.applyTag(node, props.tag)
	}
	if props != nil && props.hasAnchor {
		r.anchors[props.anchor] = result
	}
	return result
}

func (r *yamlFullReader) applyTag(node *YamlNode, tag string) *YamlNode {
	name := tag
	switch {
	case tag == "!":
	case strings.HasPrefix(tag, "!!"):
		name = "tag:yaml.org,2002:" + tag[2:]
	case strings.HasPrefix(tag, "!<") && strings.HasSuffix(tag, ">"):
		name = tag[2 : len(tag)-1]
	}
	fail := func() {
		r.fail("Invalid value for tag "+tag+".", node.Start)
	}
	switch name {
	case "!", "tag:yaml.org,2002:str":
		if node.Kind != YamlNodeScalar {
			if name == "!" {
				return node
			}
			fail()
		}
		if node.Style == "plain" {
			c := *node
			c.Value = r.plainText(node)
			return &c
		}
		return node
	case "tag:yaml.org,2002:map":
		if node.Kind != YamlNodeMap {
			fail()
		}
		return node
	case "tag:yaml.org,2002:seq":
		if node.Kind != YamlNodeSeq {
			fail()
		}
		return node
	case "tag:yaml.org,2002:null", "tag:yaml.org,2002:bool",
		"tag:yaml.org,2002:int", "tag:yaml.org,2002:float":
		if node.Kind != YamlNodeScalar {
			fail()
		}
		var text string
		if node.Style == "plain" {
			text = r.plainText(node)
		} else if s, ok := node.Value.(string); ok {
			text = s
		}
		v := yamlTypedPlain(text)
		isFloat := strings.HasSuffix(name, ":float")
		if isFloat {
			if n, ok := v.(int); ok {
				v = float64(n)
			}
		}
		ok := false
		switch {
		case strings.HasSuffix(name, ":null"):
			ok = v == nil
		case strings.HasSuffix(name, ":bool"):
			_, ok = v.(bool)
		case strings.HasSuffix(name, ":int"):
			_, ok = v.(int)
		default:
			_, ok = v.(float64)
		}
		if !ok {
			fail()
		}
		c := *node
		c.Value = v
		return &c
	}
	r.fail("Undefined tag: "+tag+".", node.Start)
	return nil
}

// plainText is the text of a plain scalar as the reader folded it.
func (r *yamlFullReader) plainText(node *YamlNode) string {
	if s, ok := node.Value.(string); ok {
		return s
	}
	return r.src[node.Start:node.End]
}

func (r *yamlFullReader) emptyScalar(at int, props *yamlProps) *YamlNode {
	return r.finish(&YamlNode{
		Kind: YamlNodeScalar, Value: nil, Style: "plain",
		Start: at, End: at, Line: r.lineOf(at),
	}, props)
}

// --- block nodes -----------------------------------------------------------

// parseNode reads the node that follows an indicator (`key:`, `- `, the
// document start) at the position: on the same line, or on the lines below,
// more indented than parentIndent (a mapping value may also be a sequence at
// its key's indent, indentlessSeq).
func (r *yamlFullReader) parseNode(parentIndent int, indentlessSeq, docLevel bool) *YamlNode {
	r.skipInline()
	// Properties on an earlier line than the content are the node's; those on
	// the content's own line may belong to a key there.
	outer := &yamlProps{}
	sameLine := !docLevel
	for {
		if !r.atLineEnd() {
			props := r.parseProps()
			if !r.atLineEnd() {
				return r.parseBlockContent(r.colOf(r.pos), parentIndent, outer, props, sameLine)
			}
			if props.hasAnchor {
				if outer.hasAnchor {
					r.fail("A node may have only one anchor.", r.pos)
				}
				outer.anchor, outer.hasAnchor = props.anchor, true
			}
			if props.hasTag {
				if outer.hasTag {
					r.fail("A node may have only one tag.", r.pos)
				}
				outer.tag, outer.hasTag = props.tag, true
			}
		}
		at := r.pos
		p := r.nextSig(r.pos)
		if p >= len(r.src) || r.isDocMarker(p) {
			return r.emptyScalar(at, outer)
		}
		col := r.colOf(p)
		seqHere := indentlessSeq && col == parentIndent && r.ch(p) == '-' &&
			yamlIsBlank(r.ch(p+1))
		if col <= parentIndent && !seqHere {
			return r.emptyScalar(at, outer)
		}
		r.pos = p
		sameLine = false
	}
}

// parseBlockContent reads a node whose first character is at the position
// (column col), after its properties.
func (r *yamlFullReader) parseBlockContent(
	col, parentIndent int, outer, lineProps *yamlProps, sameLine bool,
) *YamlNode {
	start := r.pos
	props := &yamlProps{anchor: outer.anchor, hasAnchor: outer.hasAnchor,
		tag: outer.tag, hasTag: outer.hasTag}
	if lineProps.hasAnchor {
		if props.hasAnchor {
			r.fail("A node may have only one anchor.", r.pos)
		}
		props.anchor, props.hasAnchor = lineProps.anchor, true
	}
	if lineProps.hasTag {
		if props.hasTag {
			r.fail("A node may have only one tag.", r.pos)
		}
		props.tag, props.hasTag = lineProps.tag, true
	}
	c := r.ch(r.pos)
	next := r.ch(r.pos + 1)
	if c == '-' && yamlIsBlank(next) && !r.isDocMarker(r.pos) {
		if sameLine && parentIndent >= 0 && !r.afterDash(start) {
			r.fail("Block sequence entries are not allowed in this context.", r.pos)
		}
		return r.finish(r.parseBlockSeq(col), props)
	}
	if c == '|' || c == '>' {
		return r.finish(r.parseBlockScalar(parentIndent), props)
	}
	if c == '?' && yamlIsBlank(next) {
		r.fail("Complex keys are not supported.", r.pos)
	}
	if c == ':' && yamlIsBlank(next) {
		r.fail("Mapping values are not allowed here.", r.pos)
	}
	if c == '@' || c == '`' {
		r.fail("Unexpected character \""+string(c)+"\".", r.pos)
	}
	if c == '%' {
		r.fail("Unexpected \"%\".", r.pos)
	}
	// A key on this line makes the node a block mapping at this column.
	if key := r.tryImplicitKey(lineProps); key != nil {
		if sameLine && !r.afterDash(start) {
			r.fail("Mapping values are not allowed here.", r.pos-1)
		}
		return r.parseBlockMapping(col, key, outer, start)
	}
	r.pos = start
	if c == '[' || c == '{' {
		if c == '[' {
			return r.finish(r.parseFlowSeq(), props)
		}
		return r.finish(r.parseFlowMap(), props)
	}
	if c == '*' {
		return r.parseAlias(props)
	}
	if c == '"' || c == '\'' {
		return r.finish(r.parseQuoted(), props)
	}
	return r.finish(r.parsePlainBlock(parentIndent), props)
}

// afterDash reports whether p follows `- ` on its line (a compact nested
// node).
func (r *yamlFullReader) afterDash(p int) bool {
	i := p - 1
	for i >= 0 && yamlIsSpace(r.src[i]) {
		i--
	}
	return i >= 0 && r.src[i] == '-' && r.lineOf(i) == r.lineOf(p)
}

// tryImplicitKey reads an implicit key (`key:` on one line) when the position
// starts one and stops after the `:`; else it changes nothing and answers
// nil. props written before it on the same line belong to the key.
func (r *yamlFullReader) tryImplicitKey(props *yamlProps) (key *YamlNode) {
	start := r.pos
	line := r.lineOf(start)
	c := r.ch(r.pos)
	var keyNode *YamlNode
	switch {
	case c == '*':
		keyNode = r.parseAlias(&yamlProps{})
	case c == '"' || c == '\'':
		var failed bool
		func() {
			defer func() {
				if rec := recover(); rec != nil {
					if _, ok := rec.(*YamlSyntaxError); ok {
						failed = true
						return
					}
					panic(rec)
				}
			}()
			keyNode = r.parseQuoted()
		}()
		if failed || r.lineOf(r.pos) != line {
			r.pos = start
			return nil
		}
	case c == '[' || c == '{':
		r.pos = start
		return nil
	default:
		end, stop, _ := r.scanPlainLine(start, false)
		if stop != ':' || end == start {
			r.pos = start
			return nil
		}
		r.pos = end
		keyNode = &YamlNode{
			Kind: YamlNodeScalar, Value: yamlTypedPlain(r.src[start:end]),
			Style: "plain", Start: start, End: end, Line: line,
		}
	}
	afterKey := r.pos
	r.skipInline()
	if r.ch(r.pos) == ':' && yamlIsBlank(r.ch(r.pos+1)) {
		r.pos++
		// Props written on the key's line belong to the key.
		return r.finish(keyNode, props)
	}
	_ = afterKey
	r.pos = start
	return nil
}

func (r *yamlFullReader) parseBlockMapping(
	mapCol int, firstKey *YamlNode, mapProps *yamlProps, start int,
) *YamlNode {
	node := &YamlNode{Kind: YamlNodeMap, Start: start, End: start, Line: r.lineOf(start)}
	key := firstKey
	for {
		if key == nil {
			// The position is at the next key, at the mapping's column.
			keyStart := r.pos
			props := r.parseProps()
			key = r.tryImplicitKey(props)
			if key == nil {
				r.fail("Expected a key while parsing a block mapping.", keyStart)
			}
		}
		for _, e := range node.Entries {
			if yamlNodeEqual(e.Key, key) {
				r.fail("Duplicate mapping key.", key.Start)
			}
		}
		value := r.parseNode(mapCol, true, false)
		node.Entries = append(node.Entries, YamlNodeEntry{Key: key, Value: value})
		node.End = value.End
		if key.End > node.End {
			node.End = key.End
		}
		key = nil
		p := r.nextSig(r.pos)
		if p >= len(r.src) || r.isDocMarker(p) {
			break
		}
		col := r.colOf(p)
		if r.lineOf(p) == r.lineOf(r.pos) && p != r.pos && r.colOf(r.pos) != 0 {
			// Something after the value on its own line.
			r.fail("Expected a key while parsing a block mapping.", p)
		}
		if col < mapCol {
			break
		}
		if col > mapCol {
			r.fail("Mapping values are not allowed here.", p)
		}
		r.pos = p
	}
	return r.finish(node, mapProps)
}

func (r *yamlFullReader) parseBlockSeq(seqCol int) *YamlNode {
	node := &YamlNode{Kind: YamlNodeSeq, Start: r.pos, End: r.pos, Line: r.lineOf(r.pos)}
	for {
		// The position is at the `-`.
		r.pos++
		item := r.parseNode(seqCol, false, false)
		node.Items = append(node.Items, item)
		node.End = item.End
		p := r.nextSig(r.pos)
		if p >= len(r.src) || r.isDocMarker(p) {
			break
		}
		if r.lineOf(p) == r.lineOf(r.pos) && p != r.pos && r.colOf(r.pos) != 0 {
			r.fail("Expected '-' while parsing a block sequence.", p)
		}
		col := r.colOf(p)
		if col < seqCol {
			break
		}
		if col > seqCol {
			r.fail("Bad indentation of a sequence entry.", p)
		}
		if !(r.ch(p) == '-' && yamlIsBlank(r.ch(p+1))) {
			break
		}
		r.pos = p
	}
	return node
}

func (r *yamlFullReader) parseAlias(props *yamlProps) *YamlNode {
	at := r.pos
	if props.hasAnchor || props.hasTag {
		r.fail("An alias may not have properties.", at)
	}
	r.pos++
	start := r.pos
	for !yamlIsBlank(r.ch(r.pos)) && !yamlIsFlowIndicator(r.ch(r.pos)) {
		r.pos++
	}
	target, ok := r.anchors[r.src[start:r.pos]]
	if !ok {
		r.fail("Undefined alias.", at)
	}
	return target
}

// --- scalars ---------------------------------------------------------------

// scanPlainLine is one line's run of a plain scalar from p: its end (trailing
// spaces dropped), why it stopped — ':' before a key's value, '#' before a
// comment, 'f' at a flow indicator, 'e' at the end of the line — and where.
func (r *yamlFullReader) scanPlainLine(p int, flow bool) (end int, stop byte, at int) {
	i := p
	end = p
	for i < len(r.src) {
		c := r.src[i]
		if c == '\n' || c == '\r' {
			return end, 'e', i
		}
		if c == ':' {
			n := r.ch(i + 1)
			if yamlIsBlank(n) || (flow && yamlIsFlowIndicator(n)) {
				return end, ':', i
			}
		}
		if c == '#' && i > p && yamlIsSpace(r.src[i-1]) {
			return end, '#', i
		}
		if flow && yamlIsFlowIndicator(c) {
			return end, 'f', i
		}
		if !yamlIsSpace(c) {
			end = i + 1
		}
		i++
	}
	return end, 'e', i
}

// parsePlainBlock reads a plain scalar in block context, folded over its
// continuation lines.
func (r *yamlFullReader) parsePlainBlock(parentIndent int) *YamlNode {
	start := r.pos
	segEnd, stop, at := r.scanPlainLine(start, false)
	if segEnd == start {
		r.fail("Expected a scalar.", start)
	}
	var text strings.Builder
	text.WriteString(r.src[start:segEnd])
	end := segEnd
	for stop == 'e' {
		// The next non-empty line, counting the empty lines before it.
		i := at
		breaks := 0
		lineStart := i
		found := -1
		for i < len(r.src) {
			if r.src[i] == '\n' {
				breaks++
				i++
				lineStart = i
				continue
			}
			if yamlIsSpace(r.src[i]) || r.src[i] == '\r' {
				i++
				continue
			}
			found = i
			break
		}
		if found < 0 || breaks == 0 {
			break
		}
		col := found - lineStart
		if col <= parentIndent {
			break
		}
		if r.src[found] == '#' {
			break
		}
		if r.isDocMarker(found) {
			break
		}
		nEnd, nStop, nAt := r.scanPlainLine(found, false)
		if nStop == ':' {
			r.fail("Mapping values are not allowed here.", nAt)
		}
		if nEnd == found {
			break
		}
		if breaks == 1 {
			text.WriteByte(' ')
		} else {
			text.WriteString(strings.Repeat("\n", breaks-1))
		}
		text.WriteString(r.src[found:nEnd])
		end = nEnd
		stop, at = nStop, nAt
	}
	r.pos = end
	return &YamlNode{
		Kind: YamlNodeScalar, Value: yamlTypedPlain(text.String()), Style: "plain",
		Start: start, End: end, Line: r.lineOf(start),
	}
}

var yamlSimpleEscapes = map[byte]string{
	'0': "\x00", 'a': "\x07", 'b': "\b", 't': "\t", '\t': "\t", 'n': "\n",
	'v': "\v", 'f': "\f", 'r': "\r", 'e': "\x1b", ' ': " ", '"': "\"",
	'/': "/", '\\': "\\", 'N': "\u0085", '_': " ", 'L': " ",
	'P': " ",
}

func yamlIsHex(s string) bool {
	for i := 0; i < len(s); i++ {
		c := s[i]
		if !(c >= '0' && c <= '9' || c >= 'a' && c <= 'f' || c >= 'A' && c <= 'F') {
			return false
		}
	}
	return len(s) > 0
}

// parseQuoted reads a single- or double-quoted scalar at the position.
func (r *yamlFullReader) parseQuoted() *YamlNode {
	start := r.pos
	quote := r.src[start]
	i := start + 1
	var out strings.Builder
	for {
		if i >= len(r.src) {
			r.fail("Unclosed quoted scalar.", len(r.src))
		}
		c := r.src[i]
		if c == quote {
			if quote == '\'' && r.ch(i+1) == '\'' {
				out.WriteByte('\'')
				i += 2
				continue
			}
			i++
			break
		}
		if c == '\\' && quote == '"' {
			e := r.ch(i + 1)
			if e == '\n' || e == '\r' {
				// An escaped line break: joined with nothing between.
				i++
				if r.ch(i) == '\r' {
					i++
				}
				if r.ch(i) == '\n' {
					i++
				}
				for yamlIsSpace(r.ch(i)) {
					i++
				}
				continue
			}
			if s, ok := yamlSimpleEscapes[e]; ok {
				out.WriteString(s)
				i += 2
				continue
			}
			width := 0
			switch e {
			case 'x':
				width = 2
			case 'u':
				width = 4
			case 'U':
				width = 8
			}
			if width == 0 {
				r.fail("Unknown escape character \""+string(e)+"\".", i)
			}
			hexEnd := i + 2 + width
			if hexEnd > len(r.src) || !yamlIsHex(r.src[i+2:hexEnd]) {
				r.fail("Expected hexadecimal digits.", i)
			}
			code, _ := strconv.ParseUint(r.src[i+2:hexEnd], 16, 32)
			if code > 0x10ffff {
				r.fail("Invalid Unicode character escape.", i)
			}
			var buf [4]byte
			n := utf8.EncodeRune(buf[:], rune(code))
			out.Write(buf[:n])
			i = hexEnd
			continue
		}
		if c == ' ' || c == '\t' {
			j := i
			for yamlIsSpace(r.ch(j)) {
				j++
			}
			n := r.ch(j)
			if n == '\n' || n == '\r' {
				i = j
				continue
			}
			out.WriteString(r.src[i:j])
			i = j
			continue
		}
		if c == '\n' || c == '\r' {
			// A line break inside: folded to a space, empty lines kept.
			breaks := 0
			for i < len(r.src) {
				d := r.src[i]
				if d == '\n' {
					breaks++
					i++
				} else if d == '\r' || d == ' ' || d == '\t' {
					i++
				} else {
					break
				}
			}
			if i < len(r.src) && r.isDocMarker(i) {
				r.fail("Unexpected document marker in a quoted scalar.", i)
			}
			if breaks == 1 {
				out.WriteByte(' ')
			} else {
				out.WriteString(strings.Repeat("\n", breaks-1))
			}
			continue
		}
		out.WriteByte(c)
		i++
	}
	r.pos = i
	style := "single"
	if quote == '"' {
		style = "double"
	}
	return &YamlNode{
		Kind: YamlNodeScalar, Value: out.String(), Style: style,
		Start: start, End: i, Line: r.lineOf(start),
	}
}

// parseBlockScalar reads a literal (`|`) or folded (`>`) block scalar at the
// position.
func (r *yamlFullReader) parseBlockScalar(parentIndent int) *YamlNode {
	start := r.pos
	literal := r.src[start] == '|'
	i := start + 1
	var chomp byte
	explicit := 0
	for k := 0; k < 2; k++ {
		c := r.ch(i)
		if (c == '+' || c == '-') && chomp == 0 {
			chomp = c
			i++
		} else if c >= '1' && c <= '9' && explicit == 0 {
			explicit = int(c - '0')
			i++
		}
	}
	for yamlIsSpace(r.ch(i)) {
		i++
	}
	if r.ch(i) == '#' && yamlIsSpace(r.ch(i-1)) {
		for i < len(r.src) && r.src[i] != '\n' {
			i++
		}
	}
	c := r.ch(i)
	if c != 0 && c != '\n' && c != '\r' {
		r.fail("Expected a comment or a line break after the block scalar header.", i)
	}
	end := i
	if c == '\r' {
		i++
	}
	if r.ch(i) == '\n' {
		i++
	}
	// The lines of the body.
	base := parentIndent
	if parentIndent < 0 {
		base = -1
	}
	indent := 0
	if explicit > 0 {
		if base < 0 {
			indent = explicit
		} else {
			indent = base + explicit
		}
	}
	type blockLine struct {
		text  string
		empty bool
	}
	var lines []blockLine
	p := i
	if indent == 0 {
		// Auto-detect: the first non-empty line's indentation.
		q := p
		maxEmpty := 0
		for q < len(r.src) {
			s := 0
			for r.ch(q+s) == ' ' {
				s++
			}
			d := r.ch(q + s)
			if d == '\n' || d == '\r' || d == 0 {
				if s > maxEmpty {
					maxEmpty = s
				}
				if d == 0 {
					break
				}
				if d == '\r' && r.ch(q+s+1) == '\n' {
					q += s + 2
				} else {
					q += s + 1
				}
				continue
			}
			indent = s
			if maxEmpty > indent {
				r.fail("Leading empty lines are more indented than the content.", q)
			}
			break
		}
		minIndent := base + 1
		if minIndent < 1 {
			minIndent = 1
		}
		if indent < minIndent {
			indent = minIndent
		}
	}
	for p < len(r.src) {
		s := 0
		for r.ch(p+s) == ' ' && s < indent {
			s++
		}
		lineEnd := p
		for lineEnd < len(r.src) && r.src[lineEnd] != '\n' {
			lineEnd++
		}
		rest := strings.TrimSuffix(r.src[p+s:lineEnd], "\r")
		if s < indent {
			if strings.TrimSpace(rest) == "" && !strings.Contains(rest, "\t") {
				lines = append(lines, blockLine{"", true})
				p = lineEnd + 1
				if lineEnd >= len(r.src) {
					break
				}
				continue
			}
			break
		}
		if r.isDocMarker(p) {
			break
		}
		lines = append(lines, blockLine{rest, rest == ""})
		end = lineEnd
		p = lineEnd + 1
		if lineEnd >= len(r.src) {
			break
		}
	}
	// Lines after the last content line are trailing breaks.
	last := -1
	for k := range lines {
		if !lines[k].empty {
			last = k
		}
	}
	trailing := len(lines) - 1 - last
	content := make([]string, 0, last+1)
	for k := 0; k <= last; k++ {
		content = append(content, lines[k].text)
	}
	var text string
	if literal {
		text = strings.Join(content, "\n")
	} else {
		// Folded: a line break between two lines that start with no space
		// becomes a space, or the empty lines between them; around a
		// more-indented line every break is kept.
		var b strings.Builder
		k := 0
		for k < len(content) && content[k] == "" {
			b.WriteByte('\n')
			k++
		}
		prevMore := false
		if k < len(content) {
			b.WriteString(content[k])
			prevMore = yamlIsSpace(content[k][0])
			k++
		}
		for k < len(content) {
			empties := 0
			for content[k] == "" {
				empties++
				k++
			}
			line := content[k]
			more := yamlIsSpace(line[0])
			if !prevMore && !more {
				if empties == 0 {
					b.WriteByte(' ')
				} else {
					b.WriteString(strings.Repeat("\n", empties))
				}
			} else {
				b.WriteString(strings.Repeat("\n", empties+1))
			}
			b.WriteString(line)
			prevMore = more
			k++
		}
		text = b.String()
	}
	if last >= 0 {
		if chomp == 0 {
			text += "\n"
		} else if chomp == '+' {
			text += "\n" + strings.Repeat("\n", trailing)
		}
	} else if chomp == '+' {
		text = strings.Repeat("\n", len(lines))
	}
	// The reader goes on at the line that ended the scalar.
	if end > len(r.src) {
		end = len(r.src)
	}
	r.pos = end
	style := "folded"
	if literal {
		style = "literal"
	}
	return &YamlNode{
		Kind: YamlNodeScalar, Value: text, Style: style,
		Start: start, End: end, Line: r.lineOf(start),
	}
}

// --- flow collections ------------------------------------------------------

// skipFlow skips spaces, line breaks and comments inside a flow collection.
func (r *yamlFullReader) skipFlow() {
	r.pos = r.nextSig(r.pos)
}

func (r *yamlFullReader) parseFlowSeq() *YamlNode {
	start := r.pos
	r.pos++
	node := &YamlNode{Kind: YamlNodeSeq, Start: start, End: start, Line: r.lineOf(start)}
	for {
		r.skipFlow()
		if r.pos >= len(r.src) {
			r.fail("Expected ']'.", len(r.src))
		}
		if r.ch(r.pos) == ']' {
			r.pos++
			break
		}
		item := r.parseFlowNode()
		r.skipFlow()
		if r.ch(r.pos) == ':' {
			// A single-pair mapping: `[key: value]`.
			r.pos++
			r.skipFlow()
			var value *YamlNode
			if c := r.ch(r.pos); c == ',' || c == ']' {
				value = r.emptyScalar(r.pos, nil)
			} else {
				value = r.parseFlowNode()
			}
			item = &YamlNode{
				Kind: YamlNodeMap, Entries: []YamlNodeEntry{{Key: item, Value: value}},
				Start: item.Start, End: value.End, Line: item.Line,
			}
			r.skipFlow()
		}
		node.Items = append(node.Items, item)
		if r.ch(r.pos) == ',' {
			r.pos++
			continue
		}
		if r.ch(r.pos) == ']' {
			continue
		}
		if r.pos >= len(r.src) {
			r.fail("Expected ']'.", len(r.src))
		}
		r.fail("Expected ',' or ']'.", r.pos)
	}
	node.End = r.pos
	return node
}

func (r *yamlFullReader) parseFlowMap() *YamlNode {
	start := r.pos
	r.pos++
	node := &YamlNode{Kind: YamlNodeMap, Start: start, End: start, Line: r.lineOf(start)}
	for {
		r.skipFlow()
		if r.pos >= len(r.src) {
			r.fail("Expected '}'.", len(r.src))
		}
		if r.ch(r.pos) == '}' {
			r.pos++
			break
		}
		if r.ch(r.pos) == '?' && yamlIsBlank(r.ch(r.pos+1)) {
			r.fail("Complex keys are not supported.", r.pos)
		}
		var key *YamlNode
		if r.ch(r.pos) == ':' {
			key = r.emptyScalar(r.pos, nil)
		} else {
			key = r.parseFlowNode()
		}
		r.skipFlow()
		var value *YamlNode
		if r.ch(r.pos) == ':' {
			r.pos++
			r.skipFlow()
			if c := r.ch(r.pos); c == ',' || c == '}' {
				value = r.emptyScalar(r.pos, nil)
			} else {
				value = r.parseFlowNode()
			}
			r.skipFlow()
		} else {
			value = r.emptyScalar(key.End, nil)
		}
		for _, e := range node.Entries {
			if yamlNodeEqual(e.Key, key) {
				r.fail("Duplicate mapping key.", key.Start)
			}
		}
		node.Entries = append(node.Entries, YamlNodeEntry{Key: key, Value: value})
		if r.ch(r.pos) == ',' {
			r.pos++
			continue
		}
		if r.ch(r.pos) == '}' {
			continue
		}
		if r.pos >= len(r.src) {
			r.fail("Expected '}'.", len(r.src))
		}
		r.fail("Expected ',' or '}'.", r.pos)
	}
	node.End = r.pos
	return node
}

// parseFlowNode reads a node inside a flow collection.
func (r *yamlFullReader) parseFlowNode() *YamlNode {
	props := r.parseProps()
	r.skipFlow()
	c := r.ch(r.pos)
	if c == 0 {
		r.fail("Unexpected end of input.", len(r.src))
	}
	if c == ',' || c == ']' || c == '}' {
		return r.emptyScalar(r.pos, props)
	}
	if c == '[' {
		return r.finish(r.parseFlowSeq(), props)
	}
	if c == '{' {
		return r.finish(r.parseFlowMap(), props)
	}
	if c == '*' {
		return r.parseAlias(props)
	}
	if c == '"' || c == '\'' {
		return r.finish(r.parseQuoted(), props)
	}
	if (c == '-' || c == '?' || c == ':') && yamlIsBlank(r.ch(r.pos+1)) {
		r.fail("Unexpected \""+string(c)+"\".", r.pos)
	}
	if strings.IndexByte("#&!|>%@`", c) >= 0 {
		r.fail("Unexpected character \""+string(c)+"\".", r.pos)
	}
	start := r.pos
	segEnd, stop, at := r.scanPlainLine(start, true)
	if segEnd == start {
		r.fail("Expected a scalar.", start)
	}
	var text strings.Builder
	text.WriteString(r.src[start:segEnd])
	end := segEnd
	for stop == 'e' {
		i := at
		breaks := 0
		for i < len(r.src) && (r.src[i] == '\n' || r.src[i] == '\r' || yamlIsSpace(r.src[i])) {
			if r.src[i] == '\n' {
				breaks++
			}
			i++
		}
		if i >= len(r.src) {
			break
		}
		d := r.src[i]
		if d == '#' || yamlIsFlowIndicator(d) || (d == ':' && yamlIsBlank(r.ch(i+1))) {
			break
		}
		nEnd, nStop, nAt := r.scanPlainLine(i, true)
		if nEnd == i {
			break
		}
		if breaks == 1 {
			text.WriteByte(' ')
		} else {
			text.WriteString(strings.Repeat("\n", breaks-1))
		}
		text.WriteString(r.src[i:nEnd])
		end = nEnd
		stop, at = nStop, nAt
	}
	r.pos = end
	return r.finish(&YamlNode{
		Kind: YamlNodeScalar, Value: yamlTypedPlain(text.String()), Style: "plain",
		Start: start, End: end, Line: r.lineOf(start),
	}, props)
}

// yamlNodeEqual reports whether two key nodes hold equal values (a duplicate
// key).
func yamlNodeEqual(a, b *YamlNode) bool {
	if a.Kind != b.Kind {
		return false
	}
	switch a.Kind {
	case YamlNodeScalar:
		return yamlScalarEqual(a.Value, b.Value)
	case YamlNodeSeq:
		if len(a.Items) != len(b.Items) {
			return false
		}
		for i := range a.Items {
			if !yamlNodeEqual(a.Items[i], b.Items[i]) {
				return false
			}
		}
		return true
	case YamlNodeMap:
		if len(a.Entries) != len(b.Entries) {
			return false
		}
		for _, e := range a.Entries {
			found := false
			for _, f := range b.Entries {
				if yamlNodeEqual(e.Key, f.Key) && yamlNodeEqual(e.Value, f.Value) {
					found = true
					break
				}
			}
			if !found {
				return false
			}
		}
		return true
	}
	return false
}

func yamlScalarEqual(x, y interface{}) bool {
	xf, xNum := yamlNumber(x)
	yf, yNum := yamlNumber(y)
	if xNum || yNum {
		if !(xNum && yNum) {
			return false
		}
		return xf == yf || (xf != xf && yf != yf)
	}
	return x == y
}

// yamlNumber is v as a float64 when it is a number.
func yamlNumber(v interface{}) (float64, bool) {
	switch n := v.(type) {
	case int:
		return float64(n), true
	case int64:
		return float64(n), true
	case float64:
		return n, true
	}
	return 0, false
}
