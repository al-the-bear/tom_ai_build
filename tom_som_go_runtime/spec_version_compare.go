package somruntime

// spec_version_compare.go — two versions of one TomSpecs document compared
// value by value (`tom_specs_release_cycles.md` §RCY-MRK-RND; the change
// report format, `tom_specs_change_report.md`).
//
// CompareSpecVersions works per document and per section, never on the whole
// document's text: content values, form fields by name, headlines, `codeSpec`
// and `units`, list items matched by their section id, and embedded values
// (SOM §11.3 rule 7) by their entries' item key. Every change is `added`,
// `removed` or `changed`. The round end and the semantic diff (SpecDiff)
// build on its result.

import (
	"regexp"
	"sort"
	"strconv"
	"strings"
)

// SpecCompareView is how CompareSpecVersions reads a value before it
// compares it.
type SpecCompareView string

const (
	// SpecCompareViewRelease: as the release has it — every release change
	// mark accepted, every review mark rejected, the comment, question and
	// conflict blocks removed (SOM §11.9.3, §11.9.5).
	SpecCompareViewRelease SpecCompareView = "release"
	// SpecCompareViewRaw: as written — marks and annotation blocks are part of
	// the text.
	SpecCompareViewRaw SpecCompareView = "raw"
)

// SpecVersionChangeKind is what happened to a value, an item or a list.
type SpecVersionChangeKind string

const (
	// SpecVersionChangeAdded: it is in the later version only.
	SpecVersionChangeAdded SpecVersionChangeKind = "added"
	// SpecVersionChangeRemoved: it is in the earlier version only.
	SpecVersionChangeRemoved SpecVersionChangeKind = "removed"
	// SpecVersionChangeChanged: it is in both, different.
	SpecVersionChangeChanged SpecVersionChangeKind = "changed"
)

// SpecVersionValueKind is what a SpecVersionChange is about; the constants
// are declared in the order changes on one path sort.
type SpecVersionValueKind string

const (
	// SpecVersionValueContent: a content or scalar leaf; an embedded value too.
	SpecVersionValueContent SpecVersionValueKind = "content"
	// SpecVersionValueFormField: a form field, by its name.
	SpecVersionValueFormField SpecVersionValueKind = "formField"
	// SpecVersionValueHeadline: a stored headline.
	SpecVersionValueHeadline SpecVersionValueKind = "headline"
	// SpecVersionValueCodeSpec: a section's `codeSpec` routing marker.
	SpecVersionValueCodeSpec SpecVersionValueKind = "codeSpec"
	// SpecVersionValueUnits: a section's generation units.
	SpecVersionValueUnits SpecVersionValueKind = "units"
	// SpecVersionValueItem: a list item, added or removed with everything
	// under it.
	SpecVersionValueItem SpecVersionValueKind = "item"
	// SpecVersionValueItemID: a list item kept whose section id changed.
	SpecVersionValueItemID SpecVersionValueKind = "itemId"
	// SpecVersionValueOrder: a list whose items kept in both versions stand
	// in another order.
	SpecVersionValueOrder SpecVersionValueKind = "order"
)

// SpecVersionValueKinds are the value kinds in declaration order.
func SpecVersionValueKinds() []SpecVersionValueKind {
	return []SpecVersionValueKind{SpecVersionValueContent, SpecVersionValueFormField,
		SpecVersionValueHeadline, SpecVersionValueCodeSpec, SpecVersionValueUnits,
		SpecVersionValueItem, SpecVersionValueItemID, SpecVersionValueOrder}
}

// Index is the kind's position in declaration order.
func (k SpecVersionValueKind) Index() int {
	for i, x := range SpecVersionValueKinds() {
		if x == k {
			return i
		}
	}
	return -1
}

// SpecEmbeddedChange is one change of an embedded value (SOM §11.3 rule 7),
// by the item key of its entry: a whole entry added or removed, or one place
// in an entry (or in a value that is no keyed list) changed, added or
// removed.
type SpecEmbeddedChange struct {
	// Kind is what happened.
	Kind SpecVersionChangeKind
	// Key is the entry's item-key value (`DEP-2`); nil when the value is no
	// list keyed by an item key.
	Key *string
	// Pointer is the JSON Pointer of the place inside the entry (or the
	// value): "" for the whole entry, `/spec/form`.
	Pointer string
	// OldValue is the value before (the JSON data model), nil when added.
	OldValue interface{}
	// NewValue is the value after, nil when removed.
	NewValue interface{}
}

// ToJSON is the canonical JSON form.
func (c SpecEmbeddedChange) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("kind", string(c.Kind))
	m.Set("key", vcmpOptStr(c.Key))
	m.Set("pointer", c.Pointer)
	m.Set("old", c.OldValue)
	m.Set("new", c.NewValue)
	return m
}

// SpecVersionChange is one change between two versions of a document.
type SpecVersionChange struct {
	// Kind is what happened.
	Kind SpecVersionChangeKind
	// What is what it is about.
	What SpecVersionValueKind
	// Path is the value's path in the later version (an item's path; a
	// list's path for an order); in the earlier version for a removal.
	Path string
	// FromPath is the same place's path in the earlier version, nil when
	// added.
	FromPath *string
	// Field is a form field's name; `@headline`, `@codeSpec`, `@units` for
	// those values; nil otherwise.
	Field *string
	// Section is the section the change belongs to (SOM §11.2).
	Section string
	// SectionID is, for an item and an item id, the item's section id.
	SectionID *string
	// OldValue is the text before as written (nil when added); the old
	// section id of an item id; the old order of an order, comma-joined.
	OldValue *string
	// NewValue is the text after as written (nil when removed).
	NewValue *string
	// Embedded is, for an embedded value, its changes by entry; nil for any
	// other value and when either side does not read.
	Embedded []SpecEmbeddedChange
}

// ToJSON is the canonical JSON form.
func (c SpecVersionChange) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("kind", string(c.Kind))
	m.Set("what", string(c.What))
	m.Set("path", c.Path)
	m.Set("fromPath", vcmpOptStr(c.FromPath))
	m.Set("field", vcmpOptStr(c.Field))
	m.Set("section", c.Section)
	m.Set("sectionId", vcmpOptStr(c.SectionID))
	m.Set("old", vcmpOptStr(c.OldValue))
	m.Set("new", vcmpOptStr(c.NewValue))
	if c.Embedded == nil {
		m.Set("embedded", nil)
	} else {
		list := make([]interface{}, len(c.Embedded))
		for i, e := range c.Embedded {
			list[i] = e.ToJSON()
		}
		m.Set("embedded", list)
	}
	return m
}

// SpecVersionComparison is what CompareSpecVersions answers.
type SpecVersionComparison struct {
	// Changes are every change, ordered by path, then the kind of value, then
	// the field.
	Changes []SpecVersionChange
	// Renamed are the items matched in both versions whose path differs:
	// earlier path → later path.
	Renamed map[string]string
}

// IsEmpty reports whether the two versions are equal (as the view reads
// them).
func (c *SpecVersionComparison) IsEmpty() bool { return len(c.Changes) == 0 }

// RenamedKeys are the earlier paths of Renamed, sorted.
func (c *SpecVersionComparison) RenamedKeys() []string { return vcmpSortedKeys(c.Renamed) }

// ToJSON is the canonical JSON form.
func (c *SpecVersionComparison) ToJSON() *YamlMap {
	changes := make([]interface{}, len(c.Changes))
	for i, x := range c.Changes {
		changes[i] = x.ToJSON()
	}
	renamed := NewYamlMap()
	for _, k := range c.RenamedKeys() {
		renamed.Set(k, c.Renamed[k])
	}
	m := NewYamlMap()
	m.Set("changes", changes)
	m.Set("renamed", renamed)
	return m
}

// SpecCompareViewText is value read as view reads it.
func SpecCompareViewText(value string, view SpecCompareView) string {
	if view == SpecCompareViewRaw {
		return value
	}
	if strings.Contains(value, "{") || strings.Contains(value, ">") {
		return ReleaseCleanText(RemoveAnnotationBlocksText(value))
	}
	return value
}

// SpecRoundOriginalText is value as the round began: every inline mark
// rejected — the release's change marks and the reviewers' proposals alike —
// and every comment, question and conflict block removed.
func SpecRoundOriginalText(value string) string {
	if strings.Contains(value, "{") || strings.Contains(value, ">") {
		return ApplyInlineMarksText(RemoveAnnotationBlocksText(value), false)
	}
	return value
}

var vcmpItemPath = regexp.MustCompile(`^(.*)-([0-9]+)$`)

func vcmpIsUnder(path, prefix string) bool {
	return path == prefix || strings.HasPrefix(path, prefix+"/")
}

func vcmpOptStr(s *string) interface{} {
	if s == nil {
		return nil
	}
	return *s
}

func vcmpStrPtr(s string) *string { return &s }

// vcmpNonEmpty is s, or nil when empty.
func vcmpNonEmpty(s string) *string {
	if s == "" {
		return nil
	}
	return &s
}

func vcmpSortedKeys(m map[string]string) []string {
	keys := make([]string, 0, len(m))
	for k := range m {
		keys = append(keys, k)
	}
	sort.Slice(keys, func(i, j int) bool { return lessUTF16(keys[i], keys[j]) })
	return keys
}

func vcmpSortStrings(items []string) {
	sort.SliceStable(items, func(i, j int) bool { return lessUTF16(items[i], items[j]) })
}

func vcmpContains(items []string, s string) bool {
	for _, x := range items {
		if x == s {
			return true
		}
	}
	return false
}

func vcmpIndexOf(items []string, s string) int {
	for i, x := range items {
		if x == s {
			return i
		}
	}
	return -1
}

// CompareSpecVersions compares from and to, two versions of one document,
// value by value (`tom_specs_release_cycles.md` §RCY-MRK-RND): list items
// matched by their section id (stored, else positional), then by path;
// values of the items both hold compared one by one; embedded values as data
// by entry when model is given. view reads each text before it is compared
// ("" is SpecCompareViewRelease); the change keeps both texts as written.
// Without model items match by stored id and path only, and embedded values
// compare as text. schemas is not needed to compare.
func CompareSpecVersions(from, to *SpecDocument, model *SpecModel, view SpecCompareView,
	schemas *SpecSchemaResolver) *SpecVersionComparison {
	_ = schemas
	if view == "" {
		view = SpecCompareViewRelease
	}
	ids := newVcmpItemIDs(model)

	inverse := map[string]string{}
	forward := map[string]string{}
	oldOf := func(p string) string { return vcmpRenamedPath(inverse, p) }
	newOf := func(p string) string { return vcmpRenamedPath(forward, p) }

	kept := map[string]bool{}
	var added []string
	var changes []SpecVersionChange
	underAdded := func(p string) bool {
		for _, a := range added {
			if vcmpIsUnder(p, a) {
				return true
			}
		}
		return false
	}

	lists := to.ListPaths()
	sort.SliceStable(lists, func(i, j int) bool { return vcmpByDepth(lists[i], lists[j]) < 0 })
	for _, list := range lists {
		if underAdded(list) {
			continue
		}
		oldList := oldOf(list)
		oldItems := from.ListItems(oldList)
		newItems := to.ListItems(list)
		byID := map[string]string{}
		for i, o := range oldItems {
			if id, ok := ids.of(from, oldList, o, i+1); ok {
				if _, has := byID[id]; !has {
					byID[id] = o
				}
			}
		}
		match := map[string]string{}
		claimed := map[string]bool{}
		for i, n := range newItems {
			if id, ok := ids.of(to, list, n, i+1); ok {
				if o, has := byID[id]; has && !claimed[o] {
					claimed[o] = true
					match[n] = o
				}
			}
		}
		for _, item := range newItems {
			if _, ok := match[item]; ok {
				continue
			}
			o := oldOf(item)
			if vcmpContains(oldItems, o) && !claimed[o] {
				claimed[o] = true
				match[item] = o
			}
		}
		var common []string
		for i, item := range newItems {
			o, ok := match[item]
			if !ok {
				added = append(added, item)
				sid, has := ids.of(to, list, item, i+1)
				var sp *string
				if has {
					sp = vcmpStrPtr(sid)
				}
				changes = append(changes, SpecVersionChange{Kind: SpecVersionChangeAdded,
					What: SpecVersionValueItem, Path: item, Section: item, SectionID: sp})
				continue
			}
			kept[o] = true
			common = append(common, item)
			if o != item {
				inverse[item] = o
				forward[o] = item
			}
			oldID, hasOld := ids.of(from, oldList, o, vcmpIndexOf(oldItems, o)+1)
			newID, hasNew := ids.of(to, list, item, i+1)
			if hasOld != hasNew || oldID != newID {
				var op, np *string
				if hasOld {
					op = vcmpStrPtr(oldID)
				}
				if hasNew {
					np = vcmpStrPtr(newID)
				}
				changes = append(changes, SpecVersionChange{Kind: SpecVersionChangeChanged,
					What: SpecVersionValueItemID, Path: item, FromPath: vcmpStrPtr(o), Section: item,
					SectionID: np, OldValue: op, NewValue: np})
			}
		}
		var oldOrder []string
		for _, o := range oldItems {
			if claimed[o] {
				oldOrder = append(oldOrder, o)
			}
		}
		newOrder := make([]string, len(common))
		for i, n := range common {
			newOrder[i] = match[n]
		}
		if strings.Join(oldOrder, "\x00") != strings.Join(newOrder, "\x00") {
			oldIDs := make([]string, len(oldOrder))
			for i, o := range oldOrder {
				if id, ok := ids.of(from, oldList, o, vcmpIndexOf(oldItems, o)+1); ok {
					oldIDs[i] = id
				} else {
					oldIDs[i] = o
				}
			}
			newIDs := make([]string, len(common))
			for i, n := range common {
				if id, ok := ids.of(to, list, n, vcmpIndexOf(newItems, n)+1); ok {
					newIDs[i] = id
				} else {
					newIDs[i] = n
				}
			}
			changes = append(changes, SpecVersionChange{Kind: SpecVersionChangeChanged,
				What: SpecVersionValueOrder, Path: list, FromPath: vcmpStrPtr(oldList), Section: list,
				OldValue: vcmpStrPtr(strings.Join(oldIDs, ",")), NewValue: vcmpStrPtr(strings.Join(newIDs, ","))})
		}
	}

	oldItemsAll := map[string]bool{}
	for _, l := range from.ListPaths() {
		for _, i := range from.ListItems(l) {
			oldItemsAll[i] = true
		}
	}
	liveOld := func(old string) bool {
		prefix := ""
		for _, s := range strings.Split(old, "/") {
			if prefix == "" {
				prefix = s
			} else {
				prefix = prefix + "/" + s
			}
			if oldItemsAll[prefix] && !kept[prefix] {
				return false
			}
		}
		return true
	}

	var removedItems []string
	oldLists := from.ListPaths()
	sort.SliceStable(oldLists, func(i, j int) bool { return vcmpByDepth(oldLists[i], oldLists[j]) < 0 })
	for _, list := range oldLists {
		if !liveOld(list) {
			continue
		}
		items := from.ListItems(list)
		for i, item := range items {
			if kept[item] {
				continue
			}
			under := false
			for _, r := range removedItems {
				if vcmpIsUnder(item, r) {
					under = true
					break
				}
			}
			if under {
				continue
			}
			removedItems = append(removedItems, item)
			sid, has := ids.of(from, list, item, i+1)
			var sp *string
			if has {
				sp = vcmpStrPtr(sid)
			}
			changes = append(changes, SpecVersionChange{Kind: SpecVersionChangeRemoved,
				What: SpecVersionValueItem, Path: item, FromPath: vcmpStrPtr(item), Section: item, SectionID: sp})
		}
	}

	// --- the values ------------------------------------------------------
	var reflection *SpecReflection
	if model != nil {
		reflection = NewSpecReflection(model)
	}
	markdown := func(p, field string) bool {
		return reflection != nil && SpecValueIsMarkdown(reflection, p, field)
	}
	embeddedDefs := map[string]*SpecEmbeddedContent{}
	embeddedAt := func(p string) *SpecEmbeddedContent {
		if model == nil {
			return nil
		}
		if d, ok := embeddedDefs[p]; ok {
			return d
		}
		d := SpecEmbeddedContentAt(model, p)
		embeddedDefs[p] = d
		return d
	}

	value := func(what SpecVersionValueKind, p string, field *string, na, nb, old string) {
		textual := what == SpecVersionValueContent || what == SpecVersionValueFormField ||
			what == SpecVersionValueHeadline
		va, vb := na, nb
		if textual {
			va, vb = SpecCompareViewText(na, view), SpecCompareViewText(nb, view)
		}
		var def *SpecEmbeddedContent
		if what == SpecVersionValueContent {
			def = embeddedAt(p)
		}
		var embedded []SpecEmbeddedChange
		isEmbedded := false
		if def != nil && va != "" && vb != "" {
			pa, oka := vcmpReadEmbedded(va)
			pb, okb := vcmpReadEmbedded(vb)
			if oka && okb {
				embedded = DiffEmbeddedValues(pb, pa, def.ItemKey)
				if len(embedded) == 0 {
					return
				}
				isEmbedded = true
			}
		}
		if !isEmbedded && va == vb {
			return
		}
		fieldName := ""
		if field != nil {
			fieldName = *field
		}
		if !isEmbedded && what != SpecVersionValueHeadline && textual && markdown(p, fieldName) &&
			SpecNormalizeValueMarkdown(va) == SpecNormalizeValueMarkdown(vb) {
			return
		}
		kind := SpecVersionChangeChanged
		if nb == "" {
			kind = SpecVersionChangeAdded
		} else if na == "" {
			kind = SpecVersionChangeRemoved
		}
		at := p
		if kind == SpecVersionChangeRemoved {
			at = old
		}
		var fromPath *string
		if kind != SpecVersionChangeAdded {
			fromPath = vcmpStrPtr(old)
		}
		section := at
		if what == SpecVersionValueContent || what == SpecVersionValueFormField {
			section = SpecChangeSectionOf(at)
		}
		if !isEmbedded {
			embedded = nil
		}
		changes = append(changes, SpecVersionChange{Kind: kind, What: what, Path: at, FromPath: fromPath,
			Field: field, Section: section, OldValue: vcmpNonEmpty(nb), NewValue: vcmpNonEmpty(na),
			Embedded: embedded})
	}

	store := func(what SpecVersionValueKind, newPaths, oldPaths []string, field *string,
		read func(d *SpecDocument, p string) string) {
		seen := map[string]bool{}
		np := append([]string(nil), newPaths...)
		vcmpSortStrings(np)
		for _, p := range np {
			if underAdded(p) {
				continue
			}
			o := oldOf(p)
			seen[o] = true
			value(what, p, field, read(to, p), read(from, o), o)
		}
		op := append([]string(nil), oldPaths...)
		vcmpSortStrings(op)
		for _, o := range op {
			if seen[o] || !liveOld(o) {
				continue
			}
			p := newOf(o)
			if read(to, p) != "" {
				continue
			}
			value(what, p, field, "", read(from, o), o)
		}
	}

	store(SpecVersionValueContent, to.ContentPaths(), from.ContentPaths(), nil,
		func(d *SpecDocument, p string) string { return d.ContentOr(p) })

	formPaths := map[string]bool{}
	var formOrder []string
	addForm := func(p string) {
		if !formPaths[p] {
			formPaths[p] = true
			formOrder = append(formOrder, p)
		}
	}
	for _, p := range to.FormPaths() {
		addForm(p)
	}
	for _, o := range from.FormPaths() {
		if liveOld(o) {
			addForm(newOf(o))
		}
	}
	type vcmpFormField struct{ path, field string }
	var formFields []vcmpFormField
	for _, p := range formOrder {
		if underAdded(p) {
			continue
		}
		names := map[string]bool{}
		var order []string
		for _, f := range to.FormFieldNames(p) {
			if !names[f] {
				names[f] = true
				order = append(order, f)
			}
		}
		for _, f := range from.FormFieldNames(oldOf(p)) {
			if !names[f] {
				names[f] = true
				order = append(order, f)
			}
		}
		for _, f := range order {
			formFields = append(formFields, vcmpFormField{p, f})
		}
	}
	sort.SliceStable(formFields, func(i, j int) bool {
		if c := compareCodeUnits(formFields[i].path, formFields[j].path); c != 0 {
			return c < 0
		}
		return compareCodeUnits(formFields[i].field, formFields[j].field) < 0
	})
	for _, ff := range formFields {
		o := oldOf(ff.path)
		value(SpecVersionValueFormField, ff.path, vcmpStrPtr(ff.field), to.FormFieldOr(ff.path, ff.field),
			from.FormFieldOr(o, ff.field), o)
	}
	store(SpecVersionValueHeadline, to.HeadlinePaths(), from.HeadlinePaths(), vcmpStrPtr(KSpecHeadlineField),
		func(d *SpecDocument, p string) string { return d.HeadlineOr(p) })
	store(SpecVersionValueCodeSpec, to.CodeSpecPaths(), from.CodeSpecPaths(), vcmpStrPtr("@codeSpec"),
		func(d *SpecDocument, p string) string { return d.CodeSpecOr(p) })
	store(SpecVersionValueUnits, to.UnitsPaths(), from.UnitsPaths(), vcmpStrPtr("@units"),
		func(d *SpecDocument, p string) string { return d.UnitsOr(p) })

	sort.SliceStable(changes, func(i, j int) bool {
		x, y := changes[i], changes[j]
		if c := compareCodeUnits(x.Path, y.Path); c != 0 {
			return c < 0
		}
		if a, b := x.What.Index(), y.What.Index(); a != b {
			return a < b
		}
		fx, fy := "", ""
		if x.Field != nil {
			fx = *x.Field
		}
		if y.Field != nil {
			fy = *y.Field
		}
		return compareCodeUnits(fx, fy) < 0
	})
	if changes == nil {
		changes = []SpecVersionChange{}
	}
	renamed := map[string]string{}
	for k, v := range forward {
		renamed[k] = v
	}
	return &SpecVersionComparison{Changes: changes, Renamed: renamed}
}

// DiffEmbeddedValues compares two embedded values (the JSON data model) as
// data: with itemKey ("" none), two lists whose entries are matched by that
// key — an entry of one version only is added or removed whole, a matched
// entry compared place by place — else the two values compared place by
// place from the top. A place is a mapping's key (keys of the later version
// first, in its order, then those of the earlier only); a list that is no
// keyed list is compared whole, as a scalar is.
func DiffEmbeddedValues(from, to interface{}, itemKey string) []SpecEmbeddedChange {
	out := []SpecEmbeddedChange{}
	fl, fok := from.([]interface{})
	tl, tok := to.([]interface{})
	if itemKey != "" && fok && tok {
		keyOf := func(e interface{}) *string {
			if m, ok := e.(*YamlMap); ok && m.Has(itemKey) {
				s := vcmpKeyText(m.GetOr(itemKey))
				return &s
			}
			return nil
		}
		oldByKey := map[string]int{}
		var oldKeyless []int
		for i, e := range fl {
			k := keyOf(e)
			if k == nil {
				oldKeyless = append(oldKeyless, i)
				continue
			}
			if _, has := oldByKey[*k]; has {
				oldKeyless = append(oldKeyless, i)
			} else {
				oldByKey[*k] = i
			}
		}
		matched := map[int]bool{}
		keyless := 0
		newSeen := map[string]bool{}
		for _, e := range tl {
			k := keyOf(e)
			o, hasO := -1, false
			if k != nil && !newSeen[*k] {
				newSeen[*k] = true
				o, hasO = oldByKey[*k]
			} else {
				k = nil
				if keyless < len(oldKeyless) {
					o, hasO = oldKeyless[keyless], true
				}
				keyless++
			}
			if !hasO {
				out = append(out, SpecEmbeddedChange{Kind: SpecVersionChangeAdded, Key: k, Pointer: "", NewValue: e})
				continue
			}
			matched[o] = true
			vcmpDiffPlace(fl[o], e, "", k, &out)
		}
		for i, e := range fl {
			if matched[i] {
				continue
			}
			out = append(out, SpecEmbeddedChange{Kind: SpecVersionChangeRemoved, Key: keyOf(e), Pointer: "", OldValue: e})
		}
		return out
	}
	vcmpDiffPlace(from, to, "", nil, &out)
	return out
}

func vcmpDiffPlace(from, to interface{}, pointer string, key *string, out *[]SpecEmbeddedChange) {
	fm, fok := from.(*YamlMap)
	tm, tok := to.(*YamlMap)
	if fok && tok {
		for _, k := range tm.Keys() {
			p := pointer + "/" + vcmpEscapePointer(k)
			if !fm.Has(k) {
				*out = append(*out, SpecEmbeddedChange{Kind: SpecVersionChangeAdded, Key: key, Pointer: p,
					NewValue: tm.GetOr(k)})
			} else {
				vcmpDiffPlace(fm.GetOr(k), tm.GetOr(k), p, key, out)
			}
		}
		for _, k := range fm.Keys() {
			if tm.Has(k) {
				continue
			}
			*out = append(*out, SpecEmbeddedChange{Kind: SpecVersionChangeRemoved, Key: key,
				Pointer: pointer + "/" + vcmpEscapePointer(k), OldValue: fm.GetOr(k)})
		}
		return
	}
	if !EmbeddedValuesEqual(from, to) {
		*out = append(*out, SpecEmbeddedChange{Kind: SpecVersionChangeChanged, Key: key, Pointer: pointer,
			OldValue: from, NewValue: to})
	}
}

func vcmpNumber(v interface{}) (float64, bool) {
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

// EmbeddedValuesEqual is the JSON equality of two embedded values: numbers
// by value, lists item by item, mappings by key set and value (key order
// ignored).
func EmbeddedValuesEqual(a, b interface{}) bool {
	if x, ok := vcmpNumber(a); ok {
		if y, ok := vcmpNumber(b); ok {
			return x == y
		}
		return false
	}
	switch ta := a.(type) {
	case []interface{}:
		tb, ok := b.([]interface{})
		if !ok || len(ta) != len(tb) {
			return false
		}
		for i := range ta {
			if !EmbeddedValuesEqual(ta[i], tb[i]) {
				return false
			}
		}
		return true
	case *YamlMap:
		tb, ok := b.(*YamlMap)
		if !ok || ta.Len() != tb.Len() {
			return false
		}
		for _, k := range ta.Keys() {
			if !tb.Has(k) || !EmbeddedValuesEqual(ta.GetOr(k), tb.GetOr(k)) {
				return false
			}
		}
		return true
	case nil:
		return b == nil
	case string:
		s, ok := b.(string)
		return ok && s == ta
	case bool:
		s, ok := b.(bool)
		return ok && s == ta
	}
	return false
}

// vcmpKeyText is the text of an item-key value: a string as it is, any other
// scalar as Dart prints it.
func vcmpKeyText(v interface{}) string {
	switch t := v.(type) {
	case string:
		return t
	case nil:
		return "null"
	case bool:
		return strconv.FormatBool(t)
	case int:
		return strconv.Itoa(t)
	case int64:
		return strconv.FormatInt(t, 10)
	case float64:
		return FormatYamlFloat(t)
	}
	return SpecJSONEncode(v)
}

func vcmpEscapePointer(key string) string {
	return strings.ReplaceAll(strings.ReplaceAll(key, "~", "~0"), "/", "~1")
}

// vcmpReadEmbedded is the embedded text read, or false when it is rendition
// text or does not read.
func vcmpReadEmbedded(text string) (interface{}, bool) {
	if IsEmbeddedRenditionText(text) {
		return nil, false
	}
	parsed := ParseEmbeddedYaml(text)
	if !parsed.OK() {
		return nil, false
	}
	return parsed.Value, true
}

// vcmpRenamedPath is path carried through renamed by its longest renamed
// prefix.
func vcmpRenamedPath(renamed map[string]string, path string) string {
	if len(renamed) == 0 {
		return path
	}
	best, found := "", false
	for old := range renamed {
		if vcmpIsUnder(path, old) && (!found || len(old) > len(best)) {
			best, found = old, true
		}
	}
	if !found {
		return path
	}
	return renamed[best] + path[len(best):]
}

func vcmpByDepth(a, b string) int {
	d := strings.Count(a, "/") - strings.Count(b, "/")
	if d != 0 {
		return d
	}
	return compareCodeUnits(a, b)
}

// SpecListItemSectionID is the section id of the list item itemPath of doc (a
// document of model): its stored id, else the one its list's pattern gives
// its position; false when the path names no list item of the model.
func SpecListItemSectionID(model *SpecModel, doc *SpecDocument, itemPath string) (string, bool) {
	m := vcmpItemPath.FindStringSubmatch(itemPath)
	if m == nil {
		return "", false
	}
	n, _ := strconv.Atoi(m[2])
	return newVcmpItemIDs(model).of(doc, m[1], itemPath, n)
}

// SpecListOfItem is the list an item path `<list>-<n>` belongs to.
func SpecListOfItem(itemPath string) (string, bool) {
	m := vcmpItemPath.FindStringSubmatch(itemPath)
	if m == nil {
		return "", false
	}
	return m[1], true
}

// vcmpItemIDs are the section ids of list items: stored, else the
// positional id the list's `@SectionIdPattern` gives.
type vcmpItemIDs struct {
	model *SpecModel
	refl  *SpecReflection
	trees map[string]*SomMetaTree
	nodes map[string]*SomMetaNode
}

func newVcmpItemIDs(model *SpecModel) *vcmpItemIDs {
	x := &vcmpItemIDs{model: model, trees: map[string]*SomMetaTree{}, nodes: map[string]*SomMetaNode{}}
	if model != nil {
		x.refl = NewSpecReflection(model)
	}
	return x
}

func (x *vcmpItemIDs) of(doc *SpecDocument, list, item string, position int) (string, bool) {
	if stored, ok := doc.ItemSectionID(item); ok {
		return stored, true
	}
	node := x.node(list)
	if node == nil {
		return "", false
	}
	pattern := node.SectionIDPattern
	if pattern == "" && node.ElementNode != nil {
		pattern = node.ElementNode.SectionIDPattern
	}
	stem := node.MemberName
	if stem == "" {
		stem = node.Segment()
	}
	return EffectiveListItemSectionID("", false, pattern, position, stem), true
}

func (x *vcmpItemIDs) node(list string) *SomMetaNode {
	if n, ok := x.nodes[list]; ok {
		return n
	}
	var out *SomMetaNode
	if x.model != nil {
		if root := x.refl.RootForSegment(strings.Split(list, "/")[0]); root != nil {
			tree, ok := x.trees[root.Type]
			if !ok {
				t, err := BuildSomMetaTree(x.model, root.Type)
				if err == nil {
					tree = t
				}
				x.trees[root.Type] = tree
			}
			if tree != nil {
				out = tree.ByPath(list)
			}
		}
	}
	x.nodes[list] = out
	return out
}
