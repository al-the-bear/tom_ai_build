package somruntime

// spec_schema_view.go — the view of a JSON Schema the canonical writing of an
// embedded value reads (SOM §11.3 rule 7), a port of the Dart `SpecSchemaView`
// (spec_json_schema.dart).

import "strconv"

// SpecProseMediaType is the `contentMediaType` of a prose string: a string
// field whose schema declares it takes release change marks inside an
// embedded value (SOM §11.9.3).
const SpecProseMediaType = "text/markdown"

// SpecSchemaView is the view of a JSON Schema the canonical writing of an
// embedded value reads: the order a schema declares its `properties` in, and
// the schema of a key or a list item.
//
// A view holds every schema that applies at a place — the one there, the
// targets of its `$ref`s and the members of its `allOf` — so the properties a
// `$ref`'d schema declares come first, then those of the `allOf` members, then
// the schema's own. Under draft-07 a `$ref` replaces its siblings, as the
// checker reads it. A nil view declares nothing.
type SpecSchemaView struct {
	checker *SpecJsonSchemaChecker
	places  []specSchemaLoc
}

// NewSpecSchemaView is the view of the whole of root (found by the `schema`
// value name).
func NewSpecSchemaView(resolver *SpecSchemaResolver, root *SpecResolvedSchema, name string) *SpecSchemaView {
	checker := NewSpecJsonSchemaChecker(resolver)
	res := checker.resource(root, name)
	return &SpecSchemaView{checker: checker, places: []specSchemaLoc{{res, res.root, ""}}}
}

func (v *SpecSchemaView) add(loc specSchemaLoc, depth int, out *[]specSchemaLoc, seen map[string]bool) {
	schema, ok := loc.node.(*YamlMap)
	if depth > 32 || !ok {
		return
	}
	key := loc.res.uri + "#" + loc.pointer
	if seen[key] {
		return
	}
	seen[key] = true
	if ref, ok := schema.GetOr("$ref").(string); ok {
		if target, ok := v.checker.resolveRef(loc.res, ref); ok {
			v.add(target, depth+1, out, seen)
		}
		if loc.res.draft07 {
			return
		}
	}
	if allOf, ok := schema.GetOr("allOf").([]interface{}); ok {
		base := loc.at("allOf", allOf)
		for i, member := range allOf {
			v.add(base.at(strconv.Itoa(i), member), depth+1, out, seen)
		}
	}
	*out = append(*out, loc)
}

func (v *SpecSchemaView) expanded() []specSchemaLoc {
	var out []specSchemaLoc
	seen := map[string]bool{}
	for _, p := range v.places {
		v.add(p, 0, &out, seen)
	}
	return out
}

// PropertyOrder is the property names the schemas declare, in declaration
// order: a `$ref`'d schema's first, then the `allOf` members', then the
// schema's own; each once.
func (v *SpecSchemaView) PropertyOrder() []string {
	if v == nil {
		return nil
	}
	var out []string
	seen := map[string]bool{}
	for _, p := range v.expanded() {
		properties, ok := p.node.(*YamlMap).GetOr("properties").(*YamlMap)
		if !ok {
			continue
		}
		for _, k := range properties.Keys() {
			if !seen[k] {
				seen[k] = true
				out = append(out, k)
			}
		}
	}
	return out
}

// Child is the view of the value under key; nil when no schema declares it.
func (v *SpecSchemaView) Child(key string) *SpecSchemaView {
	if v == nil {
		return nil
	}
	view := &SpecSchemaView{checker: v.checker}
	for _, p := range v.expanded() {
		properties, ok := p.node.(*YamlMap).GetOr("properties").(*YamlMap)
		if !ok {
			continue
		}
		child, ok := properties.Get(key)
		if !ok {
			continue
		}
		view.places = append(view.places, p.at("properties", properties).at(key, child))
	}
	if len(view.places) == 0 {
		return nil
	}
	return view
}

// Items is the view of a list item; nil when no schema declares `items`.
func (v *SpecSchemaView) Items() *SpecSchemaView {
	if v == nil {
		return nil
	}
	view := &SpecSchemaView{checker: v.checker}
	for _, p := range v.expanded() {
		if items, ok := p.node.(*YamlMap).GetOr("items").(*YamlMap); ok {
			view.places = append(view.places, p.at("items", items))
		}
	}
	if len(view.places) == 0 {
		return nil
	}
	return view
}

// ContentMediaType is the `contentMediaType` the schemas declare here (the
// first one); "" when none does.
func (v *SpecSchemaView) ContentMediaType() string {
	if v == nil {
		return ""
	}
	for _, p := range v.expanded() {
		if s, ok := p.node.(*YamlMap).GetOr("contentMediaType").(string); ok {
			return s
		}
	}
	return ""
}

// IsProse reports whether the schemas declare this place prose
// (contentMediaType `text/markdown`).
func (v *SpecSchemaView) IsProse() bool {
	return v.ContentMediaType() == SpecProseMediaType
}
