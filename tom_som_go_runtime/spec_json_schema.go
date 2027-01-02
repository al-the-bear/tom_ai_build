package somruntime

// spec_json_schema.go — the JSON Schemas of embedded sections (SOM §11.3 rule
// 7), a port of `tom_som_dart_runtime/lib/src/spec_json_schema.dart` (and the
// TypeScript `spec_json_schema.ts`): where a schema is found
// (SpecSchemaResolver) and a checker of the keywords the bundled schemas use
// (SpecJsonSchemaChecker).
//
// No dependency: the checker is hand-written and ported line for line, so the
// conformance cases decide every runtime.
//
// Versions. A schema's version is part of its `$id`
// (`…/schemas/<id>/<version>/<id>.schema.json`), so an older or newer version
// of a schema is simply another `$id`: it is resolved like any other, and
// found when an override folder or the bundled copies hold it.
//
// The JSON data model is the YAML reader's: objects are *YamlMap (key order
// kept), arrays []interface{}, numbers int (an integer literal) or float64,
// strings, bools and nil.

import (
	"encoding/json"
	"math"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"unicode/utf8"
)

// SpecResolvedSchema is a JSON Schema SpecSchemaResolver found.
type SpecResolvedSchema struct {
	// Schema is the decoded schema: a JSON object (*YamlMap) or a boolean
	// schema.
	Schema interface{}
	// URI is the URI the schema is known by: its `$id` (without a fragment),
	// else the `file:` URI of the file it was read from. A `$ref` in it
	// resolves against this URI.
	URI string
	// Source is where it was found: `override` (an override folder),
	// `bundled` (the bundled copies) or `path` (a file named by path).
	Source string
	// File is the file it was read from; "" for a bundled copy.
	File string
}

// SpecSchemaResolver finds the JSON Schemas of embedded sections. It never
// reads from the network.
//
// A `schema` value is resolved as follows:
//
//  1. A `$id` (a value with a URI scheme of two or more letters,
//     SpecSchemaIsID) is looked up, the first match winning: in each of
//     OverrideDirs, in order, the published layout
//     `<dir>/<id>/<version>/<id>.schema.json` — the `$id`'s last three path
//     segments name the file (SpecSchemaOverrideRelativePath), and the file
//     matches only when its own `$id` is the one asked for; then in Bundled,
//     by `$id`. A `file:` URI is read from its file.
//  2. A path is read relative to BaseDir (the DocSpecs schema file's folder;
//     the current folder when "").
//
// A `$ref` to another schema resolves through the same lookup.
//
// The runtime bundles copies of the published schemas the model names
// (SpecBundledJsonSchemas: the dependency changes, the todo record and the
// change report); an override folder holding a copy of a `$id` wins over the
// bundled one.
type SpecSchemaResolver struct {
	// OverrideDirs are the folders searched for a `$id` before the bundled
	// copies, in order.
	OverrideDirs []string
	// BaseDir is the folder a relative schema path is read from; "" reads it
	// from the current folder.
	BaseDir string
	// Bundled holds the bundled copies, `$id` → JSON text.
	Bundled map[string]string

	cache map[string]*SpecResolvedSchema
}

// NewSpecSchemaResolver creates a resolver over overrideDirs, baseDir and the
// bundled copies (nil: the copies bundled with the runtime,
// SpecBundledJsonSchemas; an empty non-nil map: none).
func NewSpecSchemaResolver(overrideDirs []string, baseDir string, bundled map[string]string) *SpecSchemaResolver {
	if bundled == nil {
		bundled = SpecBundledJsonSchemas
	}
	return &SpecSchemaResolver{
		OverrideDirs: overrideDirs,
		BaseDir:      baseDir,
		Bundled:      bundled,
		cache:        map[string]*SpecResolvedSchema{},
	}
}

var specSchemaSchemeRE = regexp.MustCompile(`^[A-Za-z][A-Za-z0-9+.\-]+:`)

// SpecSchemaIsID reports whether a `schema` value is a `$id`: a URI with a
// scheme of two or more letters (so a Windows drive letter `C:` stays a path).
func SpecSchemaIsID(value string) bool {
	return specSchemaSchemeRE.MatchString(value)
}

// SpecSchemaOverrideRelativePath is the path below an override folder of the
// schema id: its last three path segments, `<id>/<version>/<id>.schema.json`.
// "" when the `$id` does not end that way.
func SpecSchemaOverrideRelativePath(id string) string {
	u, err := url.Parse(SpecSchemaWithoutFragment(id))
	if err != nil {
		return ""
	}
	var segments []string
	for _, s := range strings.Split(u.Path, "/") {
		if s != "" {
			segments = append(segments, s)
		}
	}
	if len(segments) < 3 {
		return ""
	}
	last := segments[len(segments)-3:]
	if last[2] != last[0]+".schema.json" {
		return ""
	}
	return strings.Join(last, "/")
}

// SpecSchemaWithoutFragment is uri without its fragment.
func SpecSchemaWithoutFragment(uri string) string {
	if hash := strings.IndexByte(uri, '#'); hash >= 0 {
		return uri[:hash]
	}
	return uri
}

func (r *SpecSchemaResolver) cached(key string) (*SpecResolvedSchema, bool) {
	if r.cache == nil {
		r.cache = map[string]*SpecResolvedSchema{}
	}
	v, ok := r.cache[key]
	return v, ok
}

// Resolve resolves a `schema` value: a `$id` by LookupID, a path by reading
// the file. nil when it is neither a readable path nor a known `$id`.
func (r *SpecSchemaResolver) Resolve(schemaValue string) *SpecResolvedSchema {
	value := strings.TrimSpace(schemaValue)
	if SpecSchemaIsID(value) {
		if u, err := url.Parse(value); err == nil && u.Scheme == "file" {
			return r.ReadFile(u.Path, "path")
		}
		return r.LookupID(value)
	}
	if strings.HasPrefix(value, "/") {
		return r.ReadFile(value, "path")
	}
	base := r.BaseDir
	if base == "" {
		base, _ = os.Getwd()
	}
	return r.ReadFile(base+"/"+value, "path")
}

// LookupID finds the schema whose `$id` is id (a fragment is ignored), in the
// override folders or the bundled copies; nil when none holds it.
func (r *SpecSchemaResolver) LookupID(id string) *SpecResolvedSchema {
	key := SpecSchemaWithoutFragment(id)
	if v, ok := r.cached("id:" + key); ok {
		return v
	}
	v := r.lookupIDUncached(key)
	r.cache["id:"+key] = v
	return v
}

func (r *SpecSchemaResolver) lookupIDUncached(id string) *SpecResolvedSchema {
	if relative := SpecSchemaOverrideRelativePath(id); relative != "" {
		for _, dir := range r.OverrideDirs {
			found := r.ReadFile(dir+"/"+relative, "override")
			if found == nil {
				continue
			}
			if m, ok := found.Schema.(*YamlMap); ok {
				if sid, ok := m.GetOr("$id").(string); ok && SpecSchemaWithoutFragment(sid) == id {
					return found
				}
			}
		}
	}
	text, ok := r.Bundled[id]
	if !ok {
		return nil
	}
	decoded, ok := specDecodeSchema(text)
	if !ok {
		return nil
	}
	return &SpecResolvedSchema{Schema: decoded, URI: id, Source: "bundled"}
}

// ReadFile reads the schema in the file path, known by its `$id` when it has
// one, else by the file's URI; nil when the file is missing or holds no JSON
// object or boolean.
func (r *SpecSchemaResolver) ReadFile(path, source string) *SpecResolvedSchema {
	if source == "" {
		source = "path"
	}
	absolute, err := filepath.Abs(path)
	if err != nil {
		absolute = path
	}
	key := "file:" + source + ":" + absolute
	if v, ok := r.cached(key); ok {
		return v
	}
	var result *SpecResolvedSchema
	if data, err := os.ReadFile(absolute); err == nil {
		if decoded, ok := specDecodeSchema(string(data)); ok {
			uri := (&url.URL{Scheme: "file", Path: filepath.ToSlash(absolute)}).String()
			if m, ok := decoded.(*YamlMap); ok {
				if id, ok := m.GetOr("$id").(string); ok {
					uri = SpecSchemaWithoutFragment(id)
				}
			}
			result = &SpecResolvedSchema{Schema: decoded, URI: uri, Source: source, File: absolute}
		}
	}
	r.cache[key] = result
	return result
}

func specDecodeSchema(text string) (interface{}, bool) {
	v, err := SpecDecodeJSON(text)
	if err != nil {
		return nil, false
	}
	switch v.(type) {
	case *YamlMap, bool:
		return v, true
	}
	return nil, false
}

// SpecDecodeJSON decodes JSON text into the ordered data model: objects
// *YamlMap in the order written, arrays []interface{}, an integer literal int
// (float64 beyond 64 bits), any other number float64.
func SpecDecodeJSON(text string) (interface{}, error) {
	dec := json.NewDecoder(strings.NewReader(text))
	dec.UseNumber()
	v, err := specDecodeJSONValue(dec)
	if err != nil {
		return nil, err
	}
	if _, err := dec.Token(); err == nil {
		return nil, &json.SyntaxError{}
	}
	return v, nil
}

func specDecodeJSONValue(dec *json.Decoder) (interface{}, error) {
	tok, err := dec.Token()
	if err != nil {
		return nil, err
	}
	switch t := tok.(type) {
	case json.Delim:
		switch t {
		case '{':
			m := NewYamlMap()
			for dec.More() {
				kt, err := dec.Token()
				if err != nil {
					return nil, err
				}
				k, _ := kt.(string)
				v, err := specDecodeJSONValue(dec)
				if err != nil {
					return nil, err
				}
				m.Set(k, v)
			}
			if _, err := dec.Token(); err != nil {
				return nil, err
			}
			return m, nil
		case '[':
			out := []interface{}{}
			for dec.More() {
				v, err := specDecodeJSONValue(dec)
				if err != nil {
					return nil, err
				}
				out = append(out, v)
			}
			if _, err := dec.Token(); err != nil {
				return nil, err
			}
			return out, nil
		}
	case json.Number:
		s := string(t)
		if !strings.ContainsAny(s, ".eE") {
			if n, err := strconv.ParseInt(s, 10, 64); err == nil && int64(int(n)) == n {
				return int(n), nil
			}
		}
		f, err := strconv.ParseFloat(s, 64)
		if err != nil {
			return nil, err
		}
		return f, nil
	}
	return tok, nil
}

// SpecJsonSchemaError is one schema error: the instance's JSON Pointer
// (Pointer, "" the root, `/0/provider`), its JSON path (Path, `$`,
// `$[0].provider`) and the message.
type SpecJsonSchemaError struct {
	Pointer string
	Path    string
	Message string
}

func (e SpecJsonSchemaError) String() string {
	return e.Path + ": " + e.Message
}

// SpecJsonSchemaUnsupported is a schema keyword the checker met but does not
// support: reported, never silently ignored (`embeddedSchemaUnsupported`).
type SpecJsonSchemaUnsupported struct {
	// Keyword is the keyword (`patternProperties`), or `format: <name>`, or
	// `items` for the array form of `items`, or `pattern` for a pattern the
	// regular expression engine cannot read.
	Keyword string
	// Location is where it stands: the schema it was reached by (the value
	// named, else its `$id`), `#`, and the JSON Pointer into that schema.
	Location string
}

// Message is the finding's message.
func (u SpecJsonSchemaUnsupported) Message() string {
	return "the schema keyword \"" + u.Keyword + "\" is not supported (at " + u.Location + ")"
}

// SpecJsonSchemaResult is the result of SpecJsonSchemaChecker.Check.
type SpecJsonSchemaResult struct {
	// Errors are the schema errors, in the checker's order.
	Errors []SpecJsonSchemaError
	// Unsupported are the unsupported keywords met, in the order met, each
	// once per location.
	Unsupported []SpecJsonSchemaUnsupported
}

// Passed reports whether the value passed (unsupported keywords aside).
func (r SpecJsonSchemaResult) Passed() bool {
	return len(r.Errors) == 0
}

// specSchemaResource is one schema document: its root, the URI its `$ref`s
// resolve against, the name it is shown by in a finding, and whether it is
// draft-07 (where `$ref` stands alone).
type specSchemaResource struct {
	root    interface{}
	uri     string
	display string
	draft07 bool
}

func newSpecSchemaResource(root interface{}, uri, display string) *specSchemaResource {
	draft07 := false
	if m, ok := root.(*YamlMap); ok {
		draft07 = strings.Contains(specSchemaText(m.GetOr("$schema")), "draft-07")
	}
	return &specSchemaResource{root: root, uri: uri, display: display, draft07: draft07}
}

// specSchemaText is Dart's string interpolation of a schema value.
func specSchemaText(v interface{}) string {
	switch t := v.(type) {
	case nil:
		return "null"
	case string:
		return t
	case bool:
		if t {
			return "true"
		}
		return "false"
	case int:
		return strconv.Itoa(t)
	case float64:
		return specSchemaNumber(t)
	}
	return specJSONEncode(v)
}

// specSchemaLoc is one schema as the checker walks it: the resource it
// belongs to and the node at a JSON Pointer of that resource.
type specSchemaLoc struct {
	res     *specSchemaResource
	node    interface{}
	pointer string
}

func (l specSchemaLoc) at(key string, node interface{}) specSchemaLoc {
	return specSchemaLoc{l.res, node, l.pointer + "/" + specEscapePointer(key)}
}

func specEscapePointer(key string) string {
	return strings.ReplaceAll(strings.ReplaceAll(key, "~", "~0"), "/", "~1")
}

// SpecJsonSchemaChecker checks a JSON value against a JSON Schema, supporting
// exactly the keywords the bundled schemas use:
//
//   - applicators and references: `$ref` (within a schema, `#/…` JSON
//     Pointers, and to another schema by `$id` or path, with a fragment),
//     `allOf`, `anyOf`, `oneOf`, `if` / `then` / `else`, `properties`,
//     `additionalProperties` (boolean or schema), `propertyNames`, `items` (a
//     schema), `contains`;
//   - assertions: `type` (a name or a list; `integer` is a number without a
//     fraction), `enum`, `const`, `minLength` (Unicode code points),
//     `pattern` (searched anywhere in the string), `format` (`date`:
//     `YYYY-MM-DD`, a real calendar date; `uri`: a scheme, `:`, and no
//     whitespace), `minimum`, `maximum`, `minItems`, `uniqueItems`,
//     `minProperties`, `required`;
//   - annotations, ignored by design: `$schema`, `$id`, `title`,
//     `description`, `$defs`, `default`, `examples`, `$comment`,
//     `contentMediaType`.
//
// Every other keyword is reported as unsupported where the check meets it, and
// so is another `format` and the array form of `items`. A schema whose
// `$schema` names draft-07 reads a `$ref` as replacing its siblings; every
// other schema applies them beside it (2020-12).
//
// A `pattern` is an ECMAScript regular expression in the Dart reference; this
// runtime compiles it with Go's regexp (RE2), and a pattern RE2 cannot read (a
// lookaround, a back-reference) is reported as the unsupported keyword
// `pattern`.
//
// The order of the errors is part of the cross-runtime contract: at one
// schema `$ref`; `type`; `enum`; `const`; for a string `minLength`,
// `pattern`, `format`; for a number `minimum`, `maximum`; for an array
// `minItems`, `uniqueItems`, `items` (item by item), `contains`; for an object
// `required` (in the schema's order), `minProperties`, then each of the
// value's keys in the value's order — its `properties` schema, else
// `additionalProperties` — then `propertyNames` key by key; then `allOf`
// member by member, `anyOf`, `oneOf`, `if` / `then` / `else`. `anyOf` and
// `oneOf` report one error of their own, never their branches' errors.
type SpecJsonSchemaChecker struct {
	// Resolver finds the schemas `$ref`s name.
	Resolver *SpecSchemaResolver

	resources       map[string]*specSchemaResource
	unsupported     []SpecJsonSchemaUnsupported
	unsupportedSeen map[string]bool
	patterns        map[string]*regexp.Regexp
}

// NewSpecJsonSchemaChecker creates a checker that follows `$ref`s through
// resolver.
func NewSpecJsonSchemaChecker(resolver *SpecSchemaResolver) *SpecJsonSchemaChecker {
	return &SpecJsonSchemaChecker{
		Resolver:        resolver,
		resources:       map[string]*specSchemaResource{},
		unsupportedSeen: map[string]bool{},
		patterns:        map[string]*regexp.Regexp{},
	}
}

// SpecJsonSchemaSupportedKeywords are the keywords the checker evaluates.
var SpecJsonSchemaSupportedKeywords = map[string]bool{
	"$ref": true, "type": true, "enum": true, "const": true, "minLength": true,
	"pattern": true, "format": true, "minimum": true, "maximum": true,
	"minItems": true, "uniqueItems": true, "items": true, "contains": true,
	"required": true, "minProperties": true, "properties": true,
	"additionalProperties": true, "propertyNames": true, "allOf": true,
	"anyOf": true, "oneOf": true, "if": true, "then": true, "else": true,
}

// SpecJsonSchemaAnnotationKeywords are the annotation keywords, ignored by
// design (`contentMediaType` marks a prose field: SOM §11.9.3).
var SpecJsonSchemaAnnotationKeywords = map[string]bool{
	"$schema": true, "$id": true, "title": true, "description": true,
	"$defs": true, "default": true, "examples": true, "$comment": true,
	"contentMediaType": true,
}

// SpecJsonSchemaSupportedFormats are the formats `format` checks.
var SpecJsonSchemaSupportedFormats = map[string]bool{"date": true, "uri": true}

// MissingReference is the first `$ref` reachable from root (transitively,
// through the other schemas it names) that resolves to no schema, as a
// message naming it; "" when every one resolves. name is the `schema` value
// root was found by.
func (c *SpecJsonSchemaChecker) MissingReference(root *SpecResolvedSchema, name string) string {
	start := c.resource(root, name)
	pending := []*specSchemaResource{start}
	seen := map[string]bool{start.uri: true}
	for len(pending) > 0 {
		res := pending[0]
		pending = pending[1:]
		for _, ref := range specSchemaReferences(res.root) {
			target, ok := c.resolveRef(res, ref)
			if !ok {
				return "the schema " + name + " refers to " + ref + ", which is neither a " +
					"readable path nor a known $id"
			}
			if !seen[target.res.uri] {
				seen[target.res.uri] = true
				pending = append(pending, target.res)
			}
		}
	}
	return ""
}

// Check checks instance against root (found by the `schema` value name).
func (c *SpecJsonSchemaChecker) Check(instance interface{}, root *SpecResolvedSchema, name string) SpecJsonSchemaResult {
	c.unsupported = nil
	c.unsupportedSeen = map[string]bool{}
	res := c.resource(root, name)
	var errors []SpecJsonSchemaError
	c.validate(specSchemaLoc{res, res.root, ""}, instance, "", instance, &errors)
	return SpecJsonSchemaResult{
		Errors:      errors,
		Unsupported: append([]SpecJsonSchemaUnsupported(nil), c.unsupported...),
	}
}

func (c *SpecJsonSchemaChecker) resource(schema *SpecResolvedSchema, name string) *specSchemaResource {
	key := "root:" + schema.URI
	if r, ok := c.resources[key]; ok && r != nil {
		return r
	}
	r := newSpecSchemaResource(schema.Schema, schema.URI, name)
	c.resources[key] = r
	return r
}

// specSchemaReferences are the `$ref` strings of node (every object at any
// depth; `enum` and `const` hold data and are skipped), in document order.
func specSchemaReferences(node interface{}) []string {
	var out []string
	var walk func(n interface{})
	walk = func(n interface{}) {
		switch t := n.(type) {
		case *YamlMap:
			if ref, ok := t.GetOr("$ref").(string); ok {
				out = append(out, ref)
			}
			for _, k := range t.Keys() {
				if k == "enum" || k == "const" {
					continue
				}
				walk(t.GetOr(k))
			}
		case []interface{}:
			for _, e := range t {
				walk(e)
			}
		}
	}
	walk(node)
	return out
}

// resolveRef is the schema a `$ref` ref in from names; ok false when its
// document or its fragment resolves to nothing (or the fragment is an
// anchor).
func (c *SpecJsonSchemaChecker) resolveRef(from *specSchemaResource, ref string) (specSchemaLoc, bool) {
	docPart, fragment := ref, ""
	if hash := strings.IndexByte(ref, '#'); hash >= 0 {
		docPart, fragment = ref[:hash], ref[hash+1:]
	}
	var res *specSchemaResource
	if docPart == "" {
		res = from
	} else {
		target, err := url.Parse(docPart)
		if err != nil {
			return specSchemaLoc{}, false
		}
		resolved := target
		if base, err := url.Parse(from.uri); err == nil {
			resolved = base.ResolveReference(target)
		}
		absolute := SpecSchemaWithoutFragment(resolved.String())
		r, ok := c.resources[absolute]
		if !ok {
			var found *SpecResolvedSchema
			if u, err := url.Parse(absolute); err == nil && u.Scheme == "file" {
				found = c.Resolver.ReadFile(u.Path, "path")
			} else {
				found = c.Resolver.LookupID(absolute)
			}
			if found != nil {
				r = newSpecSchemaResource(found.Schema, found.URI, absolute)
			}
			c.resources[absolute] = r
		}
		if r == nil {
			return specSchemaLoc{}, false
		}
		res = r
	}
	if fragment == "" {
		return specSchemaLoc{res, res.root, ""}, true
	}
	if !strings.HasPrefix(fragment, "/") {
		return specSchemaLoc{}, false
	}
	node := res.root
	pointer := ""
	for _, raw := range strings.Split(fragment[1:], "/") {
		key := strings.ReplaceAll(strings.ReplaceAll(raw, "~1", "/"), "~0", "~")
		if decoded, err := url.PathUnescape(key); err == nil {
			key = decoded
		}
		pointer += "/" + specEscapePointer(key)
		switch t := node.(type) {
		case *YamlMap:
			v, ok := t.Get(key)
			if !ok {
				return specSchemaLoc{}, false
			}
			node = v
		case []interface{}:
			i, err := strconv.Atoi(key)
			if err != nil || i < 0 || i >= len(t) {
				return specSchemaLoc{}, false
			}
			node = t[i]
		default:
			return specSchemaLoc{}, false
		}
	}
	return specSchemaLoc{res, node, pointer}, true
}

func (c *SpecJsonSchemaChecker) unsupportedAt(loc specSchemaLoc, keyword string) {
	location := loc.res.display + "#" + loc.pointer
	key := location + " " + keyword
	if !c.unsupportedSeen[key] {
		c.unsupportedSeen[key] = true
		c.unsupported = append(c.unsupported, SpecJsonSchemaUnsupported{keyword, location})
	}
}

// passes reports whether instance passes loc (errors discarded).
func (c *SpecJsonSchemaChecker) passes(loc specSchemaLoc, instance interface{}, pointer string, root interface{}) bool {
	var errors []SpecJsonSchemaError
	c.validate(loc, instance, pointer, root, &errors)
	return len(errors) == 0
}

func (c *SpecJsonSchemaChecker) pattern(p string) (*regexp.Regexp, bool) {
	if re, ok := c.patterns[p]; ok {
		return re, re != nil
	}
	re, err := regexp.Compile(p)
	if err != nil {
		re = nil
	}
	c.patterns[p] = re
	return re, re != nil
}

func specIsSchemaNode(v interface{}) bool {
	switch v.(type) {
	case *YamlMap, bool:
		return true
	}
	return false
}

func (c *SpecJsonSchemaChecker) validate(
	loc specSchemaLoc, instance interface{}, pointer string, root interface{},
	errors *[]SpecJsonSchemaError,
) {
	errorAt := func(message, at string) {
		*errors = append(*errors, SpecJsonSchemaError{at, SpecJsonPath(at, root), message})
	}
	fail := func(message string) { errorAt(message, pointer) }

	if b, ok := loc.node.(bool); ok {
		if !b {
			fail("No value is allowed by this false schema.")
		}
		return
	}
	schema, ok := loc.node.(*YamlMap)
	if !ok {
		return
	}

	ref, hasRef := schema.GetOr("$ref").(string)
	refOnly := hasRef && loc.res.draft07
	if !refOnly {
		for _, k := range schema.Keys() {
			if !SpecJsonSchemaSupportedKeywords[k] && !SpecJsonSchemaAnnotationKeywords[k] {
				c.unsupportedAt(loc, k)
			}
		}
	}
	if hasRef {
		if target, ok := c.resolveRef(loc.res, ref); ok {
			c.validate(target, instance, pointer, root, errors)
		}
		if refOnly {
			return
		}
	}

	// type
	if typ, ok := schema.Get("type"); ok && typ != nil {
		var types []string
		if list, ok := typ.([]interface{}); ok {
			for _, t := range list {
				types = append(types, specSchemaText(t))
			}
		} else {
			types = []string{specSchemaText(typ)}
		}
		matched := false
		for _, t := range types {
			if specIsJSONType(instance, t) {
				matched = true
				break
			}
		}
		if !matched {
			fail("Expected " + strings.Join(types, " or ") + "; received " +
				specJSONTypeName(instance) + ".")
		}
	}
	// enum, const
	if enumValues, ok := schema.GetOr("enum").([]interface{}); ok {
		matched := false
		for _, e := range enumValues {
			if specJSONEqual(e, instance) {
				matched = true
				break
			}
		}
		if !matched {
			fail("Value must be one of " + specJSONEncode(enumValues) + ".")
		}
	}
	if constValue, ok := schema.Get("const"); ok && !specJSONEqual(constValue, instance) {
		fail("Value must equal " + specJSONEncode(constValue) + ".")
	}
	// strings
	format, formatIsString := schema.GetOr("format").(string)
	if s, ok := instance.(string); ok {
		if minLength, ok := yamlNumber(schema.GetOr("minLength")); ok {
			length := utf8.RuneCountInString(s)
			if float64(length) < minLength {
				unit := "Unicode characters"
				if minLength == 1 {
					unit = "Unicode character"
				}
				fail("Text must contain at least " + specSchemaNumberOf(schema.GetOr("minLength")) +
					" " + unit + "; received " + strconv.Itoa(length) + ".")
			}
		}
		if p, ok := schema.GetOr("pattern").(string); ok {
			re, ok := c.pattern(p)
			if !ok {
				c.unsupportedAt(loc.at("pattern", p), "pattern")
			} else if !re.MatchString(s) {
				fail("Text must match the pattern " + specJSONEncode(p) + ".")
			}
		}
		if formatIsString {
			if !SpecJsonSchemaSupportedFormats[format] {
				c.unsupportedAt(loc, "format: "+format)
			} else if !specFormatHolds(format, s) {
				fail("Text must be a valid " + specJSONEncode(format) + " value.")
			}
		}
	} else if formatIsString && !SpecJsonSchemaSupportedFormats[format] {
		c.unsupportedAt(loc, "format: "+format)
	}
	// numbers
	if n, ok := yamlNumber(instance); ok {
		if minimum, ok := yamlNumber(schema.GetOr("minimum")); ok && n < minimum {
			fail("Number must be at least " + specSchemaNumberOf(schema.GetOr("minimum")) +
				"; received " + specSchemaNumberOf(instance) + ".")
		}
		if maximum, ok := yamlNumber(schema.GetOr("maximum")); ok && n > maximum {
			fail("Number must be at most " + specSchemaNumberOf(schema.GetOr("maximum")) +
				"; received " + specSchemaNumberOf(instance) + ".")
		}
	}
	// arrays
	if list, ok := instance.([]interface{}); ok {
		if minItems, ok := yamlNumber(schema.GetOr("minItems")); ok && float64(len(list)) < minItems {
			unit := "items"
			if minItems == 1 {
				unit = "item"
			}
			fail("Array must contain at least " + specSchemaNumberOf(schema.GetOr("minItems")) +
				" " + unit + "; received " + strconv.Itoa(len(list)) + ".")
		}
		if u, ok := schema.GetOr("uniqueItems").(bool); ok && u {
		outer:
			for i := 0; i < len(list); i++ {
				for j := i + 1; j < len(list); j++ {
					if specJSONEqual(list[i], list[j]) {
						fail("Array items must be unique; indexes " + strconv.Itoa(i) + " and " +
							strconv.Itoa(j) + " contain equal values.")
						break outer
					}
				}
			}
		}
		items := schema.GetOr("items")
		if _, isList := items.([]interface{}); isList {
			c.unsupportedAt(loc, "items")
		} else if specIsSchemaNode(items) {
			for i := range list {
				c.validate(loc.at("items", items), list[i], pointer+"/"+strconv.Itoa(i), root, errors)
			}
		}
		contains := schema.GetOr("contains")
		if specIsSchemaNode(contains) {
			at := loc.at("contains", contains)
			matches := 0
			for i := range list {
				if c.passes(at, list[i], pointer+"/"+strconv.Itoa(i), root) {
					matches++
				}
			}
			if matches == 0 {
				fail("Array must contain at least 1 item matching the \"contains\" " +
					"schema; 0 matched.")
			}
		}
	}
	// objects
	if obj, ok := instance.(*YamlMap); ok {
		if required, ok := schema.GetOr("required").([]interface{}); ok {
			for _, name := range required {
				s, isString := name.(string)
				if !isString || !obj.Has(s) {
					fail("Property " + specJSONEncode(name) + " is required.")
				}
			}
		}
		if minProperties, ok := yamlNumber(schema.GetOr("minProperties")); ok && float64(obj.Len()) < minProperties {
			unit := "properties"
			if minProperties == 1 {
				unit = "property"
			}
			fail("Object must contain at least " + specSchemaNumberOf(schema.GetOr("minProperties")) +
				" " + unit + "; received " + strconv.Itoa(obj.Len()) + ".")
		}
		properties, _ := schema.GetOr("properties").(*YamlMap)
		additional := schema.GetOr("additionalProperties")
		for _, key := range obj.Keys() {
			childPointer := pointer + "/" + specEscapePointer(key)
			if properties != nil && properties.Has(key) {
				c.validate(loc.at("properties", properties).at(key, properties.GetOr(key)),
					obj.GetOr(key), childPointer, root, errors)
			} else if b, ok := additional.(bool); ok && !b {
				fail("Additional property " + specJSONEncode(key) + " is not allowed.")
			} else if m, ok := additional.(*YamlMap); ok {
				c.validate(loc.at("additionalProperties", m), obj.GetOr(key), childPointer, root, errors)
			}
		}
		propertyNames := schema.GetOr("propertyNames")
		if specIsSchemaNode(propertyNames) {
			for _, key := range obj.Keys() {
				var nameErrors []SpecJsonSchemaError
				c.validate(loc.at("propertyNames", propertyNames), key, pointer, root, &nameErrors)
				for _, e := range nameErrors {
					fail("Property name " + specJSONEncode(key) + ": " + e.Message)
				}
			}
		}
	}
	// combinators
	if allOf, ok := schema.GetOr("allOf").([]interface{}); ok {
		at := loc.at("allOf", allOf)
		for i := range allOf {
			c.validate(at.at(strconv.Itoa(i), allOf[i]), instance, pointer, root, errors)
		}
	}
	if anyOf, ok := schema.GetOr("anyOf").([]interface{}); ok {
		at := loc.at("anyOf", anyOf)
		any := false
		for i := range anyOf {
			if c.passes(at.at(strconv.Itoa(i), anyOf[i]), instance, pointer, root) {
				any = true
			}
		}
		if !any {
			fail("Value must match at least one of " + strconv.Itoa(len(anyOf)) +
				" schemas; none matched.")
		}
	}
	if oneOf, ok := schema.GetOr("oneOf").([]interface{}); ok {
		at := loc.at("oneOf", oneOf)
		matches := 0
		for i := range oneOf {
			if c.passes(at.at(strconv.Itoa(i), oneOf[i]), instance, pointer, root) {
				matches++
			}
		}
		if matches != 1 {
			outcome := "more than one matched"
			if matches == 0 {
				outcome = "none matched"
			}
			fail("Value must match exactly one of " + strconv.Itoa(len(oneOf)) +
				" schemas; " + outcome + ".")
		}
	}
	ifSchema := schema.GetOr("if")
	if specIsSchemaNode(ifSchema) {
		branch := "else"
		if c.passes(loc.at("if", ifSchema), instance, pointer, root) {
			branch = "then"
		}
		next := schema.GetOr(branch)
		if specIsSchemaNode(next) {
			c.validate(loc.at(branch, next), instance, pointer, root, errors)
		}
	}
}

func specIsJSONType(v interface{}, typ string) bool {
	switch typ {
	case "null":
		return v == nil
	case "boolean":
		_, ok := v.(bool)
		return ok
	case "string":
		_, ok := v.(string)
		return ok
	case "array":
		_, ok := v.([]interface{})
		return ok
	case "object":
		_, ok := v.(*YamlMap)
		return ok
	case "number":
		_, ok := yamlNumber(v)
		return ok
	case "integer":
		return specIsInteger(v)
	}
	return false
}

func specIsInteger(v interface{}) bool {
	switch n := v.(type) {
	case int, int64:
		return true
	case float64:
		return !math.IsInf(n, 0) && !math.IsNaN(n) && n == math.Trunc(n)
	}
	return false
}

// specJSONTypeName is the JSON type name of v (`integer` for a number
// without a fraction).
func specJSONTypeName(v interface{}) string {
	switch v.(type) {
	case nil:
		return "null"
	case bool:
		return "boolean"
	case string:
		return "string"
	case []interface{}:
		return "array"
	case *YamlMap:
		return "object"
	}
	if _, ok := yamlNumber(v); ok {
		if specIsInteger(v) {
			return "integer"
		}
		return "number"
	}
	return "value"
}

var (
	specDateRE = regexp.MustCompile(`^([0-9]{4})-([0-9]{2})-([0-9]{2})$`)
	specURIRE  = regexp.MustCompile(`^[A-Za-z][A-Za-z0-9+.\-]*:\S*$`)
)

func specFormatHolds(format, value string) bool {
	switch format {
	case "date":
		m := specDateRE.FindStringSubmatch(value)
		if m == nil {
			return false
		}
		year, _ := strconv.Atoi(m[1])
		month, _ := strconv.Atoi(m[2])
		day, _ := strconv.Atoi(m[3])
		if month < 1 || month > 12 || day < 1 {
			return false
		}
		days := []int{31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}
		leap := (year%4 == 0 && year%100 != 0) || year%400 == 0
		max := days[month-1]
		if month == 2 && leap {
			max = 29
		}
		return day <= max
	case "uri":
		return specURIRE.MatchString(value)
	}
	return true
}

// specJSONEqual is JSON equality: numbers by value, lists by item, objects by
// key set.
func specJSONEqual(a, b interface{}) bool {
	if x, ok := yamlNumber(a); ok {
		y, ok := yamlNumber(b)
		return ok && x == y
	}
	switch x := a.(type) {
	case []interface{}:
		y, ok := b.([]interface{})
		if !ok || len(x) != len(y) {
			return false
		}
		for i := range x {
			if !specJSONEqual(x[i], y[i]) {
				return false
			}
		}
		return true
	case *YamlMap:
		y, ok := b.(*YamlMap)
		if !ok || x.Len() != y.Len() {
			return false
		}
		for _, k := range x.Keys() {
			v, ok := y.Get(k)
			if !ok || !specJSONEqual(x.GetOr(k), v) {
				return false
			}
		}
		return true
	}
	if _, ok := yamlNumber(b); ok {
		return false
	}
	switch b.(type) {
	case []interface{}, *YamlMap:
		return false
	}
	return a == b
}

// SpecJSONEncode writes v — the JSON data model (*YamlMap, []interface{},
// strings, numbers, bools, nil) — as JSON in the data model's order, as
// Dart's jsonEncode writes it: compact, keys in insertion order.
func SpecJSONEncode(v interface{}) string { return specJSONEncode(v) }

// specJSONEncode writes v as JSON in the data model's order (Dart's
// jsonEncode: compact, keys in insertion order).
func specJSONEncode(v interface{}) string {
	switch t := v.(type) {
	case nil:
		return "null"
	case bool:
		if t {
			return "true"
		}
		return "false"
	case int:
		return strconv.Itoa(t)
	case int64:
		return strconv.FormatInt(t, 10)
	case float64:
		return specSchemaNumber(t)
	case string:
		return jsJSONString(t)
	case []interface{}:
		parts := make([]string, len(t))
		for i, e := range t {
			parts[i] = specJSONEncode(e)
		}
		return "[" + strings.Join(parts, ",") + "]"
	case *YamlMap:
		parts := make([]string, 0, t.Len())
		for _, k := range t.Keys() {
			parts = append(parts, jsJSONString(k)+":"+specJSONEncode(t.GetOr(k)))
		}
		return "{" + strings.Join(parts, ",") + "}"
	}
	return "null"
}

// specSchemaNumberOf is a number as the messages print it: an integral value
// as a whole number.
func specSchemaNumberOf(v interface{}) string {
	switch n := v.(type) {
	case int:
		return strconv.Itoa(n)
	case int64:
		return strconv.FormatInt(n, 10)
	case float64:
		if specIsInteger(n) && math.Abs(n) < 1e15 {
			return strconv.FormatInt(int64(n), 10)
		}
		return specSchemaNumber(n)
	}
	return specSchemaText(v)
}

// specSchemaNumber is a float as Dart's double.toString writes it.
func specSchemaNumber(f float64) string {
	switch {
	case math.IsNaN(f):
		return "NaN"
	case math.IsInf(f, 1):
		return "Infinity"
	case math.IsInf(f, -1):
		return "-Infinity"
	}
	return FormatYamlFloat(f)
}

var specPlainSegmentRE = regexp.MustCompile(`^[A-Za-z_][A-Za-z0-9_\-]*$`)

// SpecJsonPath is the DocSpecs JSON path of the JSON Pointer pointer into
// value: `$`, `$[0].provider`, `$['a key']` — a list index in brackets, a key
// matching `[A-Za-z_][A-Za-z0-9_-]*` after a dot, any other key quoted with
// `'` (a `'` in it escaped as `\'`).
func SpecJsonPath(pointer string, value interface{}) string {
	if pointer == "" {
		return "$"
	}
	var b strings.Builder
	b.WriteString("$")
	current := value
	for _, raw := range strings.Split(pointer[1:], "/") {
		segment := strings.ReplaceAll(strings.ReplaceAll(raw, "~1", "/"), "~0", "~")
		if list, ok := current.([]interface{}); ok {
			b.WriteString("[" + segment + "]")
			if i, err := strconv.Atoi(segment); err == nil && i >= 0 && i < len(list) {
				current = list[i]
			} else {
				current = nil
			}
			continue
		}
		if specPlainSegmentRE.MatchString(segment) {
			b.WriteString("." + segment)
		} else {
			b.WriteString("['" + strings.ReplaceAll(segment, "'", "\\'") + "']")
		}
		if m, ok := current.(*YamlMap); ok {
			current = m.GetOr(segment)
		} else {
			current = nil
		}
	}
	return b.String()
}
