package somruntime

// spec_diff.go — the semantic diff of two specification versions (RC-T1,
// `tom_specs_release_cycles.md`): two document sets compared document by
// document and section by section, built on CompareSpecVersions.
//
// SpecDiffOf is pure: it takes both sides as documents (the files of one root
// are fragments of one document) and answers every change by document path —
// `added`, `removed`, `moved`, `changed` — with the old and new value, a word
// diff for text, embedded values by entry and the heading change ids of the
// changed section beside it. SpecDiffMarkdown writes the report. Reading
// files, folders and git versions is the caller's (`tomspecs :spec-diff`).

import (
	"errors"
	"regexp"
	"sort"
	"strconv"
	"strings"
)

// SpecDiffMarks is how the inline marks of both sides are read before they
// are compared.
type SpecDiffMarks string

const (
	// SpecDiffMarksAccept: every mark accepted and every comment, question
	// and conflict block removed.
	SpecDiffMarksAccept SpecDiffMarks = "accept"
	// SpecDiffMarksReject: every mark rejected and every block removed.
	SpecDiffMarksReject SpecDiffMarks = "reject"
	// SpecDiffMarksKeep: as written.
	SpecDiffMarksKeep SpecDiffMarks = "keep"
)

// SpecDiffChangeKind is what happened at a place.
type SpecDiffChangeKind string

const (
	// SpecDiffChangeAdded: only the later side holds it.
	SpecDiffChangeAdded SpecDiffChangeKind = "added"
	// SpecDiffChangeRemoved: only the earlier side holds it.
	SpecDiffChangeRemoved SpecDiffChangeKind = "removed"
	// SpecDiffChangeMoved: a list item standing at another path.
	SpecDiffChangeMoved SpecDiffChangeKind = "moved"
	// SpecDiffChangeChanged: both hold it, different.
	SpecDiffChangeChanged SpecDiffChangeKind = "changed"
)

// SpecDiffChangeKinds are the kinds in declaration order.
func SpecDiffChangeKinds() []SpecDiffChangeKind {
	return []SpecDiffChangeKind{SpecDiffChangeAdded, SpecDiffChangeRemoved, SpecDiffChangeMoved,
		SpecDiffChangeChanged}
}

// SpecDiffRefusalCode is why two sides are not compared.
type SpecDiffRefusalCode string

const (
	// SpecDiffRefusalFromDocuments: the earlier side's documents do not form
	// a document set.
	SpecDiffRefusalFromDocuments SpecDiffRefusalCode = "fromDocuments"
	// SpecDiffRefusalToDocuments: the later side's documents do not form a
	// document set.
	SpecDiffRefusalToDocuments SpecDiffRefusalCode = "toDocuments"
)

// SpecDiffRefusal is two sides SpecDiffOf does not compare.
type SpecDiffRefusal struct {
	// Code is why.
	Code SpecDiffRefusalCode
	// Set is the refusal of the document set, nil when none.
	Set *YamlMap
	// Message is what is wrong, in words.
	Message string
}

// Error implements error.
func (r *SpecDiffRefusal) Error() string {
	return "SpecDiffRefusal(" + string(r.Code) + "): " + r.Message
}

// ToJSON is the canonical JSON form.
func (r *SpecDiffRefusal) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("code", string(r.Code))
	if r.Set == nil {
		m.Set("set", nil)
	} else {
		m.Set("set", r.Set)
	}
	m.Set("message", r.Message)
	return m
}

// SpecDocumentSetErrorJSON is the canonical JSON form of a document set's
// refusal, keys in order: refusal, documents, className (when set).
func SpecDocumentSetErrorJSON(e *SpecDocumentSetError) *YamlMap {
	m := NewYamlMap()
	m.Set("refusal", e.Refusal)
	docs := make([]interface{}, len(e.Documents))
	for i, d := range e.Documents {
		docs[i] = d
	}
	m.Set("documents", docs)
	if e.ClassName != "" {
		m.Set("className", e.ClassName)
	}
	return m
}

// SpecDiffChange is one change of the diff.
type SpecDiffChange struct {
	// Path is the place: a value's path, an item's path (its later one for a
	// move).
	Path string
	// Kind is what happened.
	Kind SpecDiffChangeKind
	// Field is a form field's name; `@headline`, `@codeSpec`, `@units`,
	// `@sectionId`; for an embedded value `#<key><pointer>` (or the pointer
	// alone for a value that is no keyed list); nil otherwise.
	Field *string
	// From and To are, for a move, the earlier path and the later one.
	From, To *string
	// OldValue is the value before (nil when added): a text as read, or for
	// an embedded value any JSON value.
	OldValue interface{}
	// NewValue is the value after (nil when removed).
	NewValue interface{}
	// TextDiff is, for a changed text, the later text with its differences
	// marked (MarkChangeText).
	TextDiff *string
	// ChangeIDs are the heading change ids of the section the change belongs
	// to; nil when it holds none.
	ChangeIDs []string
	// Section is the section the change belongs to (its group in the
	// report).
	Section string
}

// ToJSON is the canonical JSON form: `path` and `kind`, then each other key
// that has a value.
func (c SpecDiffChange) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("path", c.Path)
	m.Set("kind", string(c.Kind))
	if c.Field != nil {
		m.Set("field", *c.Field)
	}
	if c.From != nil {
		m.Set("from", *c.From)
	}
	if c.To != nil {
		m.Set("to", *c.To)
	}
	if c.OldValue != nil {
		m.Set("old", c.OldValue)
	}
	if c.NewValue != nil {
		m.Set("new", c.NewValue)
	}
	if c.TextDiff != nil {
		m.Set("textDiff", *c.TextDiff)
	}
	if c.ChangeIDs != nil {
		ids := make([]interface{}, len(c.ChangeIDs))
		for i, s := range c.ChangeIDs {
			ids[i] = s
		}
		m.Set("changeIds", ids)
	}
	return m
}

// SpecDiffDocument is one document of the diff.
type SpecDiffDocument struct {
	// Document is its name: the first fragment's file name (the later
	// side's).
	Document string
	// Root is its root's section id (`SBP`).
	Root string
	// Changes are its changes, by path.
	Changes []SpecDiffChange
}

// ToJSON is the canonical JSON form.
func (d SpecDiffDocument) ToJSON() *YamlMap {
	changes := make([]interface{}, len(d.Changes))
	for i, c := range d.Changes {
		changes[i] = c.ToJSON()
	}
	m := NewYamlMap()
	m.Set("document", d.Document)
	m.Set("root", d.Root)
	m.Set("changes", changes)
	return m
}

// SpecDiff is what SpecDiffOf answers.
type SpecDiff struct {
	// From and To are the two sides, as named.
	From, To string
	// Documents are every document either side holds, the later side's
	// first.
	Documents []SpecDiffDocument
}

// Counts is how many changes of each kind, and in all (`total` last).
func (d *SpecDiff) Counts() *YamlMap {
	c := map[string]int{}
	total := 0
	for _, doc := range d.Documents {
		for _, ch := range doc.Changes {
			c[string(ch.Kind)]++
			total++
		}
	}
	m := NewYamlMap()
	for _, k := range SpecDiffChangeKinds() {
		m.Set(string(k), c[string(k)])
	}
	m.Set("total", total)
	return m
}

// IsEmpty reports whether the two sides are equal.
func (d *SpecDiff) IsEmpty() bool {
	for _, doc := range d.Documents {
		if len(doc.Changes) > 0 {
			return false
		}
	}
	return true
}

// ToJSON is the canonical JSON form.
func (d *SpecDiff) ToJSON() *YamlMap {
	docs := make([]interface{}, len(d.Documents))
	for i, x := range d.Documents {
		docs[i] = x.ToJSON()
	}
	m := NewYamlMap()
	m.Set("from", d.From)
	m.Set("to", d.To)
	m.Set("documents", docs)
	m.Set("counts", d.Counts())
	return m
}

// SpecDiffOptions are the options of SpecDiffOf.
type SpecDiffOptions struct {
	// FromLabel and ToLabel name the two sides; default `from` / `to`.
	FromLabel, ToLabel string
	// Marks is how the inline marks are read; default accept.
	Marks SpecDiffMarks
	// Path keeps the changes at or below a document path; "" keeps all.
	Path string
	// Schemas finds the embedded members' schemas.
	Schemas *SpecSchemaResolver
}

// SpecDiffOf is the semantic diff of from and to (the files of one root are
// fragments of one document, assembled first — refused `fromDocuments` /
// `toDocuments` with a *SpecDiffRefusal): documents matched by their root,
// each side's inline marks read as options.Marks says, each pair compared
// value by value (CompareSpecVersions) with moved items, cross-list moves by
// stored section id, renamed section ids (`@sectionId`), the heading change
// ids of each change's section beside it. options.Path keeps the changes at
// or below a document path (a move by either of its paths).
func SpecDiffOf(model *SpecModel, from, to []SpecNamedDocument, options SpecDiffOptions) (*SpecDiff, error) {
	fromLabel, toLabel := options.FromLabel, options.ToLabel
	if fromLabel == "" {
		fromLabel = "from"
	}
	if toLabel == "" {
		toLabel = "to"
	}
	marks := options.Marks
	if marks == "" {
		marks = SpecDiffMarksAccept
	}
	assemble := func(docs []SpecNamedDocument, code SpecDiffRefusalCode) (*SpecDocumentSet, error) {
		set, err := SpecDocumentSetFromFragments(model, docs)
		if err != nil {
			label := toLabel
			if code == SpecDiffRefusalFromDocuments {
				label = fromLabel
			}
			var se *SpecDocumentSetError
			if errors.As(err, &se) {
				return nil, &SpecDiffRefusal{Code: code,
					Message: "the " + label + " documents do not form a set: " + se.Message,
					Set:     SpecDocumentSetErrorJSON(se)}
			}
			return nil, err
		}
		return set, nil
	}
	fromSet, err := assemble(from, SpecDiffRefusalFromDocuments)
	if err != nil {
		return nil, err
	}
	toSet, err := assemble(to, SpecDiffRefusalToDocuments)
	if err != nil {
		return nil, err
	}
	refl := NewSpecReflection(model)
	type sdiffPair struct {
		name, root    string
		before, after *SpecDocument
	}
	var pairs []sdiffPair
	for _, name := range toSet.Names() {
		root := toSet.RootOf(name)
		before := NewSpecDocument()
		if old, ok := fromSet.NameOf(root); ok {
			before = fromSet.Get(old)
		}
		pairs = append(pairs, sdiffPair{name, root, before, toSet.Get(name)})
	}
	for _, name := range fromSet.Names() {
		root := fromSet.RootOf(name)
		if _, ok := toSet.NameOf(root); ok {
			continue
		}
		pairs = append(pairs, sdiffPair{name, root, fromSet.Get(name), NewSpecDocument()})
	}

	documents := []SpecDiffDocument{}
	for _, p := range pairs {
		a, b := sdiffResolved(p.before, marks), sdiffResolved(p.after, marks)
		changes := sdiffDocument(model, a, b, options.Schemas)
		kept := changes
		if options.Path != "" {
			kept = []SpecDiffChange{}
			for _, c := range changes {
				if vcmpIsUnder(c.Path, options.Path) || (c.From != nil && vcmpIsUnder(*c.From, options.Path)) {
					kept = append(kept, c)
				}
			}
		}
		root, err := model.RootByType(p.root)
		if err != nil {
			return nil, err
		}
		documents = append(documents, SpecDiffDocument{Document: p.name, Root: refl.RootSegment(root), Changes: kept})
	}
	return &SpecDiff{From: fromLabel, To: toLabel, Documents: documents}, nil
}

// sdiffResolved is a copy of doc with every text read as marks says.
func sdiffResolved(doc *SpecDocument, marks SpecDiffMarks) *SpecDocument {
	if marks == SpecDiffMarksKeep {
		return doc
	}
	accept := marks == SpecDiffMarksAccept
	read := func(v string) string {
		if strings.Contains(v, "{") || strings.Contains(v, ">") {
			return ApplyInlineMarksText(RemoveAnnotationBlocksText(v), accept)
		}
		return v
	}
	cp := NewSpecDocument()
	cp.LoadJSON(doc.ToJSON())
	for _, p := range cp.ContentPaths() {
		_ = cp.SetContent(p, read(cp.ContentOr(p)))
	}
	for _, p := range cp.FormPaths() {
		for _, f := range cp.FormFieldNames(p) {
			cp.SetFormField(p, f, read(cp.FormFieldOr(p, f)))
		}
	}
	for _, p := range cp.HeadlinePaths() {
		cp.SetHeadline(p, read(cp.HeadlineOr(p)))
	}
	return cp
}

// sdiffIDs are the heading change ids of section in d, nil when none.
func sdiffIDs(d *SpecDocument, section string) []string {
	v, ok := d.Changes(section)
	if !ok || len(v) == 0 {
		return nil
	}
	return v
}

// sdiffDocument is the changes of b against a, one document's two versions.
func sdiffDocument(model *SpecModel, a, b *SpecDocument, schemas *SpecSchemaResolver) []SpecDiffChange {
	cmp := CompareSpecVersions(a, b, model, SpecCompareViewRaw, schemas)
	var out []SpecDiffChange
	value := func(c SpecVersionChange, at, section string) {
		p := c.Path
		if at != "" {
			p = at
		}
		s := c.Section
		if section != "" {
			s = section
		}
		side := b
		if c.Kind == SpecVersionChangeRemoved {
			side = a
		}
		changeIDs := sdiffIDs(side, s)
		if len(c.Embedded) > 0 {
			for _, e := range c.Embedded {
				field := e.Pointer
				if e.Key != nil {
					field = "#" + *e.Key + e.Pointer
				}
				out = append(out, SpecDiffChange{Path: p, Kind: SpecDiffChangeKind(e.Kind), Section: s,
					Field: vcmpStrPtr(field), OldValue: e.OldValue, NewValue: e.NewValue, ChangeIDs: changeIDs})
			}
			return
		}
		text := c.What == SpecVersionValueContent || c.What == SpecVersionValueFormField ||
			c.What == SpecVersionValueHeadline
		var textDiff *string
		if text && c.Kind == SpecVersionChangeChanged && c.OldValue != nil && c.NewValue != nil {
			textDiff = vcmpStrPtr(MarkChangeText(*c.OldValue, *c.NewValue).Text)
		}
		out = append(out, SpecDiffChange{Path: p, Kind: SpecDiffChangeKind(c.Kind), Section: s,
			Field: c.Field, OldValue: sdiffOpt(c.OldValue), NewValue: sdiffOpt(c.NewValue),
			TextDiff: textDiff, ChangeIDs: changeIDs})
	}

	added := map[string]SpecVersionChange{}
	removed := map[string]SpecVersionChange{}
	addedTwice, removedTwice := map[string]bool{}, map[string]bool{}
	itemID := func(c SpecVersionChange) (string, bool) {
		if c.Kind == SpecVersionChangeAdded {
			return b.ItemSectionID(c.Path)
		}
		return a.ItemSectionID(c.Path)
	}
	for _, c := range cmp.Changes {
		if c.What != SpecVersionValueItem {
			continue
		}
		id, ok := itemID(c)
		if !ok {
			continue
		}
		m, twice := removed, removedTwice
		if c.Kind == SpecVersionChangeAdded {
			m, twice = added, addedTwice
		}
		if _, has := m[id]; has {
			twice[id] = true
		}
		m[id] = c
	}
	crossMoved := map[string]bool{}
	for id := range added {
		if _, ok := removed[id]; ok && !addedTwice[id] && !removedTwice[id] {
			crossMoved[id] = true
		}
	}

	for _, c := range cmp.Changes {
		switch c.What {
		case SpecVersionValueOrder:
			continue
		case SpecVersionValueItem:
			if id, ok := itemID(c); ok && crossMoved[id] {
				if c.Kind == SpecVersionChangeRemoved {
					continue
				}
				old := removed[id].Path
				out = append(out, SpecDiffChange{Path: c.Path, Kind: SpecDiffChangeMoved, Section: c.Path,
					From: vcmpStrPtr(old), To: vcmpStrPtr(c.Path), ChangeIDs: sdiffIDs(b, c.Path)})
				sdiffSubtree(a, old, b, c.Path, func(vc SpecVersionChange, at, section string) {
					value(vc, at, section)
				})
				continue
			}
			side := b
			if c.Kind == SpecVersionChangeRemoved {
				side = a
			}
			out = append(out, SpecDiffChange{Path: c.Path, Kind: SpecDiffChangeKind(c.Kind), Section: c.Section,
				ChangeIDs: sdiffIDs(side, c.Section)})
		case SpecVersionValueItemID:
			out = append(out, SpecDiffChange{Path: c.Path, Kind: SpecDiffChangeChanged, Section: c.Section,
				Field: vcmpStrPtr("@sectionId"), OldValue: sdiffOpt(c.OldValue), NewValue: sdiffOpt(c.NewValue),
				ChangeIDs: sdiffIDs(b, c.Section)})
		default:
			value(c, "", "")
		}
	}

	renamed := cmp.Renamed
	for _, o := range cmp.RenamedKeys() {
		n := renamed[o]
		if o == n {
			continue
		}
		parent, found := "", false
		for k := range renamed {
			if k != o && strings.HasPrefix(o, k+"/") && (!found || len(k) > len(parent)) {
				parent, found = k, true
			}
		}
		if found && renamed[parent]+o[len(parent):] == n {
			continue
		}
		out = append(out, SpecDiffChange{Path: n, Kind: SpecDiffChangeMoved, Section: n,
			From: vcmpStrPtr(o), To: vcmpStrPtr(n), ChangeIDs: sdiffIDs(b, n)})
	}

	sort.SliceStable(out, func(i, j int) bool { return compareCodeUnits(out[i].Path, out[j].Path) < 0 })
	if out == nil {
		out = []SpecDiffChange{}
	}
	return out
}

// sdiffOpt is *s as a JSON value, nil for nil.
func sdiffOpt(s *string) interface{} {
	if s == nil {
		return nil
	}
	return *s
}

type sdiffValue struct {
	what  SpecVersionValueKind
	path  string
	field *string
	value string
}

// sdiffSubtree compares the values under oldItem of a with those under
// newItem of b by their place inside the item, each change given to emit at
// its later path (the earlier one for a removal) with its section.
func sdiffSubtree(a *SpecDocument, oldItem string, b *SpecDocument, newItem string,
	emit func(c SpecVersionChange, at, section string)) {
	values := func(d *SpecDocument, item string) map[string]sdiffValue {
		m := map[string]sdiffValue{}
		rel := func(p string) string { return p[len(item):] }
		for _, p := range d.ContentPaths() {
			if !vcmpIsUnder(p, item) {
				continue
			}
			if v := d.ContentOr(p); v != "" {
				m["c"+rel(p)] = sdiffValue{SpecVersionValueContent, p, nil, v}
			}
		}
		for _, p := range d.FormPaths() {
			if !vcmpIsUnder(p, item) {
				continue
			}
			for _, f := range d.FormFieldNames(p) {
				if v := d.FormFieldOr(p, f); v != "" {
					m["f"+rel(p)+"\x00"+f] = sdiffValue{SpecVersionValueFormField, p, vcmpStrPtr(f), v}
				}
			}
		}
		for _, p := range d.HeadlinePaths() {
			if !vcmpIsUnder(p, item) {
				continue
			}
			if v := d.HeadlineOr(p); v != "" {
				m["h"+rel(p)] = sdiffValue{SpecVersionValueHeadline, p, vcmpStrPtr("@headline"), v}
			}
		}
		for _, p := range d.CodeSpecPaths() {
			if !vcmpIsUnder(p, item) {
				continue
			}
			if v := d.CodeSpecOr(p); v != "" {
				m["s"+rel(p)] = sdiffValue{SpecVersionValueCodeSpec, p, vcmpStrPtr("@codeSpec"), v}
			}
		}
		for _, p := range d.UnitsPaths() {
			if !vcmpIsUnder(p, item) {
				continue
			}
			if v := d.UnitsOr(p); v != "" {
				m["u"+rel(p)] = sdiffValue{SpecVersionValueUnits, p, vcmpStrPtr("@units"), v}
			}
		}
		return m
	}
	before, after := values(a, oldItem), values(b, newItem)
	keySet := map[string]bool{}
	for k := range before {
		keySet[k] = true
	}
	for k := range after {
		keySet[k] = true
	}
	keys := make([]string, 0, len(keySet))
	for k := range keySet {
		keys = append(keys, k)
	}
	vcmpSortStrings(keys)
	for _, k := range keys {
		x, hx := before[k]
		y, hy := after[k]
		if hx && hy && x.value == y.value {
			continue
		}
		kind := SpecVersionChangeChanged
		if !hx {
			kind = SpecVersionChangeAdded
		} else if !hy {
			kind = SpecVersionChangeRemoved
		}
		w := y
		if !hy {
			w = x
		}
		at := w.path
		section := SpecChangeSectionOf(at)
		var fromPath, oldV, newV *string
		if hx {
			fromPath, oldV = vcmpStrPtr(x.path), vcmpStrPtr(x.value)
		}
		if hy {
			newV = vcmpStrPtr(y.value)
		}
		emitSection := section
		switch w.what {
		case SpecVersionValueHeadline, SpecVersionValueCodeSpec, SpecVersionValueUnits:
			emitSection = at
		}
		emit(SpecVersionChange{Kind: kind, What: w.what, Path: at, FromPath: fromPath, Field: w.field,
			Section: section, OldValue: oldV, NewValue: newV}, at, emitSection)
	}
}

// ---------------------------------------------------------------------------
// The report
// ---------------------------------------------------------------------------

// SpecDiffMarkdown is diff as a Markdown report: a header with the two sides
// and the counts, then per document and per section its changes, each with
// its old and new value and its text diff.
func SpecDiffMarkdown(diff *SpecDiff) string {
	counts := diff.Counts()
	n := func(k string) string { return strconv.Itoa(counts.GetOr(k).(int)) }
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# Specification Diff")
	w("")
	w("From: " + diff.From)
	w("To: " + diff.To)
	w("Summary: " + n("total") + " change(s): " + n("added") + " added, " + n("removed") + " removed, " +
		n("moved") + " moved, " + n("changed") + " changed")
	for _, d := range diff.Documents {
		w("")
		w("## " + d.Document + " (" + d.Root + ")")
		w("")
		if len(d.Changes) == 0 {
			w("No change.")
			continue
		}
		var order []string
		sections := map[string][]SpecDiffChange{}
		for _, c := range d.Changes {
			if _, ok := sections[c.Section]; !ok {
				order = append(order, c.Section)
			}
			sections[c.Section] = append(sections[c.Section], c)
		}
		for i, section := range order {
			if i > 0 {
				w("")
			}
			changes := sections[section]
			w("### `" + section + "`")
			if ids := changes[0].ChangeIDs; ids != nil {
				w("")
				w("Change ids: " + strings.Join(ids, ", "))
			}
			for _, c := range changes {
				w("")
				w("- " + sdiffDescribe(c))
				if c.OldValue != nil {
					w(sdiffValueLine("Old", c.OldValue))
				}
				if c.NewValue != nil {
					w(sdiffValueLine("New", c.NewValue))
				}
				if c.TextDiff != nil {
					w(sdiffValueLine("Diff", *c.TextDiff))
				}
			}
		}
	}
	return b.String()
}

func sdiffDescribe(c SpecDiffChange) string {
	if c.Kind == SpecDiffChangeMoved {
		return "**moved** `" + sdiffStr(c.From) + "` → `" + sdiffStr(c.To) + "`"
	}
	where := "`" + c.Path + "`"
	if c.Field != nil {
		where = "`" + c.Path + "` `" + *c.Field + "`"
	}
	return "**" + string(c.Kind) + "** " + where
}

func sdiffStr(s *string) string {
	if s == nil {
		return "null"
	}
	return *s
}

var sdiffFenceRun = regexp.MustCompile("^`+")

// sdiffValueLine is a value under a change: one line inline, several lines
// fenced.
func sdiffValueLine(label string, value interface{}) string {
	text, ok := value.(string)
	if !ok {
		text = strings.TrimRight(WriteEmbeddedYaml(value, nil), " \t\r\n")
	}
	if !strings.Contains(text, "\n") {
		return "  - " + label + ": " + text
	}
	longest := 0
	for _, line := range strings.Split(text, "\n") {
		if m := sdiffFenceRun.FindString(strings.TrimLeft(line, " \t")); len(m) > longest {
			longest = len(m)
		}
	}
	n := longest + 1
	if n < 3 {
		n = 3
	}
	fence := strings.Repeat("`", n)
	lines := strings.Split(text, "\n")
	body := make([]string, len(lines))
	for i, l := range lines {
		if l != "" {
			body[i] = "    " + l
		}
	}
	return "  - " + label + ":\n\n    " + fence + "text\n" + strings.Join(body, "\n") + "\n    " + fence
}
