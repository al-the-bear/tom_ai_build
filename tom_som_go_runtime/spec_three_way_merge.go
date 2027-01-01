package somruntime

// spec_three_way_merge.go — the three-way merge of two versions of a
// specification document against their common base
// (`tom_specs_release_cycles.md` §RCY-PAR-TAK, a take-in and a merge of
// lines): MergeThreeWay, and SplitIntoFragments.
//
// It works on the team review merge's pieces (spec_review_merge.go) — paths
// canonical by section id (mergeCanonicalPaths), the homes of blocks
// (mergeBlockHome), text and typed values (mergeIsText), items copied whole
// (mergeCopyItem) and compared whole (mergeItemSignature), moves found by the
// longest common subsequence (mergeMoved) and the conflict block of SOM
// §11.9.8 — where the review merge writes each copy's change as an attributed
// mark, the three-way merge takes a change as written: it merges
// specifications, not reviews.

import (
	"fmt"
	"regexp"
	"sort"
	"strconv"
	"strings"
)

// SpecThreeWayOptions are the options of MergeThreeWay.
type SpecThreeWayOptions struct {
	// Model is the model both sides are read with.
	Model *SpecModel
	// OursLabel is the name the conflict blocks give our side (a member id);
	// "" for `ours`.
	OursLabel string
	// TheirsLabel is the name the conflict blocks give their side; "" for
	// `theirs`.
	TheirsLabel string
	// Path: only their changes at or below this document path (of ours) are
	// taken; everywhere else ours stands. "" for the whole document.
	Path string
	// View is how a text is read when the three are compared (a release's
	// change marks accepted, for a take-in); the values are written as each
	// side holds them. nil: as written.
	View func(text string) string
	// ConflictKeepsOurs: a value both sides changed differently keeps ours
	// beside its block (a take-in keeps the release's own change, marks and
	// all); false keeps the base's.
	ConflictKeepsOurs bool
	// KeepOurChangeIds: heading change ids keep ours (a take-in writes its
	// own, qualified); false merges them as sets (the default).
	KeepOurChangeIds bool
}

func (o SpecThreeWayOptions) oursLabel() string {
	if o.OursLabel == "" {
		return "ours"
	}
	return o.OursLabel
}

func (o SpecThreeWayOptions) theirsLabel() string {
	if o.TheirsLabel == "" {
		return "theirs"
	}
	return o.TheirsLabel
}

// SpecThreeWayConflict is one conflict of a three-way merge, written as the
// conflict block ID.
type SpecThreeWayConflict struct {
	// ID is the block's id, `X-<n>`.
	ID string
	// Topic is `Conflicting changes`, `Value changed`, `Item removed`,
	// `Item moved` or `Headline changed`.
	Topic string
	// Path is the value's path (a structural conflict: the item's).
	Path string
	// Field is the form field, `codeSpec` or `units`; nil for none.
	Field *string
	// Paragraph is the unit's index among the value's paragraphs; nil for a
	// whole value.
	Paragraph *int
	// Base, Ours and Theirs are the texts as the block names them.
	Base, Ours, Theirs string
}

// ToJSON is the canonical JSON form.
func (c SpecThreeWayConflict) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("id", c.ID)
	m.Set("topic", c.Topic)
	m.Set("path", c.Path)
	m.Set("field", twmOptStr(c.Field))
	if c.Paragraph == nil {
		m.Set("paragraph", nil)
	} else {
		m.Set("paragraph", *c.Paragraph)
	}
	m.Set("base", c.Base)
	m.Set("ours", c.Ours)
	m.Set("theirs", c.Theirs)
	return m
}

// SpecThreeWayChange is a value or item a three-way merge took: from which
// side (`ours`, `theirs`, or `both` alike) and how (`added`, `removed`,
// `changed`, `moved`).
type SpecThreeWayChange struct {
	// Path is its path in the merged document (a removed item: in the base).
	Path string
	// Field is the form field, `headline`, `codeSpec`, `units` or `changes`;
	// nil for a content value or an item.
	Field *string
	// From is `ours`, `theirs` or `both`.
	From string
	// Kind is `added`, `removed`, `changed` or `moved`.
	Kind string
}

// ToJSON is the canonical JSON form.
func (c SpecThreeWayChange) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("path", c.Path)
	m.Set("field", twmOptStr(c.Field))
	m.Set("from", c.From)
	m.Set("kind", c.Kind)
	return m
}

// SpecThreeWayRename is their item taken under a new id
// (SpecThreeWayReport.Renamed).
type SpecThreeWayRename struct {
	// From is the id both sides gave their (different) items; To the id
	// their item has in the merged document; Path its path there.
	From, To, Path string
}

// ToJSON is the canonical JSON form.
func (r SpecThreeWayRename) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("from", r.From)
	m.Set("to", r.To)
	m.Set("path", r.Path)
	return m
}

// SpecThreeWayReport is what MergeThreeWay did.
type SpecThreeWayReport struct {
	// Merged are the values changed on one side, or alike on both, and
	// taken.
	Merged []SpecThreeWayChange
	// Conflicts are the conflicts, in the order their blocks were written.
	Conflicts []SpecThreeWayConflict
	// Added, Removed and Moved are the items added, removed and moved (and
	// taken).
	Added, Removed, Moved []SpecThreeWayChange
	// Renamed are their items taken under a new id: both sides added an item
	// to one list under the same id, with different content, so theirs is
	// added beside ours, not merged into it.
	Renamed []SpecThreeWayRename
}

// ToJSON is the canonical JSON form (`renamed` only when there is one).
func (r *SpecThreeWayReport) ToJSON() *YamlMap {
	changes := func(l []SpecThreeWayChange) []interface{} {
		out := []interface{}{}
		for _, x := range l {
			out = append(out, x.ToJSON())
		}
		return out
	}
	conflicts := []interface{}{}
	for _, x := range r.Conflicts {
		conflicts = append(conflicts, x.ToJSON())
	}
	m := NewYamlMap()
	m.Set("merged", changes(r.Merged))
	m.Set("conflicts", conflicts)
	m.Set("added", changes(r.Added))
	m.Set("removed", changes(r.Removed))
	m.Set("moved", changes(r.Moved))
	if len(r.Renamed) > 0 {
		renamed := []interface{}{}
		for _, x := range r.Renamed {
			renamed = append(renamed, x.ToJSON())
		}
		m.Set("renamed", renamed)
	}
	return m
}

// SpecThreeWayResult is what MergeThreeWay answers.
type SpecThreeWayResult struct {
	// Merged is ours with their changes taken and the conflicts written as
	// blocks.
	Merged *SpecDocument
	// Report is what the merge did.
	Report *SpecThreeWayReport
}

// Clean reports whether the merge left no conflict.
func (r *SpecThreeWayResult) Clean() bool { return len(r.Report.Conflicts) == 0 }

// twmFail carries an error out of the merge's steps (recovered by
// MergeThreeWay).
type twmFail struct{ err error }

func twmCheck(err error) {
	if err != nil {
		panic(twmFail{err})
	}
}

// MergeThreeWay merges two versions of one document, ours and theirs,
// against their common base (`tom_specs_release_cycles.md` §RCY-PAR-TAK), per
// section and per value — never as one text. None of the three is written;
// the result is ours with their changes taken:
//
//   - Structure. List items are matched by section id. An item added on one
//     side is taken; added on both with different content, theirs is taken
//     beside ours under a new id. An item removed on one side and unchanged on
//     the other is removed; removed on one side and changed on the other is
//     kept, with an `Item removed` block naming both. An item moved on one
//     side — within its list, or to another list, keeping its id — is moved;
//     moved differently on both, it stays where ours put it, with an
//     `Item moved` block; moved and changed, both are applied.
//   - Values. A value changed on one side is taken from it; changed alike on
//     both, taken once; changed differently, the base value stays, followed
//     by a conflict block: a content value paragraph by paragraph (whole when
//     the paragraph counts differ), a form field (by name) or a typed value at
//     its home with `Value changed`, a headline with `Headline changed`.
//   - Embedded values (SOM §11.3) are merged as data: a keyed list's entries
//     by the section type's item key, a mapping's entries by key; a place
//     changed differently on both sides keeps the base's, and one block at the
//     nearest ancestor's content offers the three whole values.
//   - Marks stay as each side wrote them; heading change ids are merged as
//     sets.
//
// Conflict blocks are numbered after the highest `X-<n>` of ours and are
// decided and applied as a review round's are.
func MergeThreeWay(base, ours, theirs *SpecDocument, options SpecThreeWayOptions) (result *SpecThreeWayResult,
	err error) {
	defer func() {
		if r := recover(); r != nil {
			f, ok := r.(twmFail)
			if !ok {
				panic(r)
			}
			result, err = nil, f.err
		}
	}()
	return newTwmMerge(base, ours, theirs, options).run(), nil
}

// SplitIntoFragments is merged (a document assembled from fragments, each
// holding part of it) cut back into its fragments: every value goes to the
// fragment that holds it, or its nearest ancestor, in fragments — by section
// id, so an item a merge added or moved goes with its list — and to the
// first fragment when none does. model resolves the paths. The answer holds
// one document per fragment, in the fragments' order.
func SplitIntoFragments(model *SpecModel, merged *SpecDocument, fragments []SpecNamedDocument) []SpecNamedDocument {
	refl := NewSpecReflection(model)
	owner := map[string]string{}
	for _, f := range fragments {
		canon := newMergeCanonicalPaths(f.Document, refl)
		for _, p := range twmAllPaths(f.Document) {
			c := canon.of(p)
			if _, ok := owner[c]; !ok {
				owner[c] = f.Name
			}
		}
	}
	canon := newMergeCanonicalPaths(merged, refl)
	ownerOf := func(path string) string {
		segs := strings.Split(canon.of(path), "/")
		for k := len(segs); k > 0; k-- {
			if o, ok := owner[strings.Join(segs[:k], "/")]; ok {
				return o
			}
		}
		return fragments[0].Name
	}
	out := map[string]*DocumentJson{}
	for _, f := range fragments {
		out[f.Name] = &DocumentJson{}
	}
	j := merged.ToJSON()
	for p, v := range j.Content {
		d := out[ownerOf(p)]
		if d.Content == nil {
			d.Content = map[string]string{}
		}
		d.Content[p] = v
	}
	for p, fields := range j.Forms {
		for f, v := range fields {
			d := out[ownerOf(p)]
			if d.Forms == nil {
				d.Forms = map[string]map[string]string{}
			}
			if d.Forms[p] == nil {
				d.Forms[p] = map[string]string{}
			}
			d.Forms[p][f] = v
		}
	}
	for p, v := range j.Lists {
		d := out[ownerOf(p)]
		if d.Lists == nil {
			d.Lists = map[string]ListJson{}
		}
		d.Lists[p] = v
	}
	for p, v := range j.Headlines {
		d := out[ownerOf(p)]
		if d.Headlines == nil {
			d.Headlines = map[string]string{}
		}
		d.Headlines[p] = v
	}
	for p, v := range j.CodeSpecs {
		d := out[ownerOf(p)]
		if d.CodeSpecs == nil {
			d.CodeSpecs = map[string]string{}
		}
		d.CodeSpecs[p] = v
	}
	for p, v := range j.Units {
		d := out[ownerOf(p)]
		if d.Units == nil {
			d.Units = map[string]string{}
		}
		d.Units[p] = v
	}
	for p, v := range j.Changes {
		d := out[ownerOf(p)]
		if d.Changes == nil {
			d.Changes = map[string][]string{}
		}
		d.Changes[p] = v
	}
	result := make([]SpecNamedDocument, 0, len(fragments))
	for _, f := range fragments {
		doc := NewSpecDocument()
		doc.LoadJSON(out[f.Name])
		result = append(result, SpecNamedDocument{Name: f.Name, Document: doc})
	}
	return result
}

// twmAllPaths is every path a document holds a value or a list at.
func twmAllPaths(d *SpecDocument) []string {
	var out []string
	out = append(out, d.ContentPaths()...)
	out = append(out, d.FormPaths()...)
	out = append(out, d.HeadlinePaths()...)
	out = append(out, d.CodeSpecPaths()...)
	out = append(out, d.UnitsPaths()...)
	out = append(out, d.ChangesPaths()...)
	for _, l := range d.ListPaths() {
		out = append(out, l)
		out = append(out, d.ListItems(l)...)
	}
	return out
}

// twmOrderedLists are the list paths of d in document order (the order a
// reader of the YAML holds them in).
func twmOrderedLists(d *SpecDocument, model *SpecModel) []string {
	return NewSpecSerializationOrder(model).OrderPaths(d.ListPaths())
}

// twmSide is one document of a three-way merge, with its paths canonical and
// an item's identity: its section id when the document holds it once, so an
// item moved to another list is still the same item.
type twmSide struct {
	doc   *SpecDocument
	canon *mergeCanonicalPaths
	// byID maps a section id to its canonical item path, for ids the
	// document holds once.
	byID map[string]string
}

func newTwmSide(doc *SpecDocument, refl *SpecReflection) *twmSide {
	s := &twmSide{doc: doc, canon: newMergeCanonicalPaths(doc, refl), byID: map[string]string{}}
	seen := map[string]int{}
	for _, l := range doc.ListPaths() {
		for _, item := range doc.ListItems(l) {
			id := s.canon.idOf(item)
			seen[id]++
			s.byID[id] = s.canon.of(item)
		}
	}
	for id, n := range seen {
		if n > 1 {
			delete(s.byID, id)
		}
	}
	return s
}

// items are the canonical item paths of the list at canonical list, in
// order; ok false when the document lacks the list's parent.
func (s *twmSide) items(list string) ([]string, bool) {
	p, ok := s.canon.pathOf(list)
	if !ok {
		return nil, false
	}
	out := []string{}
	for _, i := range s.doc.ListItems(p) {
		out = append(out, s.canon.of(i))
	}
	return out, true
}

// twmIDOfCanonical is the section id of a canonical item path
// (`<list>#<id>`).
func twmIDOfCanonical(item string) string { return item[strings.LastIndex(item, "#")+1:] }

// twmListOfCanonical is the canonical list of a canonical item path.
func twmListOfCanonical(item string) string { return item[:strings.LastIndex(item, "#")] }

var (
	twmHashRE     = regexp.MustCompile(`#([^/]+)`)
	twmLastHashRE = regexp.MustCompile(`#([^/#]+)$`)
	twmConflictRE = regexp.MustCompile(`\*\*X-([0-9]+)`)
	twmStemRE     = regexp.MustCompile(`^(.*?)(\d*)$`)
)

type twmMerge struct {
	o      SpecThreeWayOptions
	refl   *SpecReflection
	merged *SpecDocument
	b      *twmSide
	us     *twmSide
	th     *twmSide
	report *SpecThreeWayReport

	nextConflict int
	// appends are the blocks to append to a content value, by its path, in
	// the order the paths were first named.
	appends     map[string][]string
	appendOrder []string
	// colliding are the items both sides added under one id with different
	// content (canonical): theirs is added under a new id.
	colliding map[string]bool
	// renames are their ids given a new one, old → new; fromTheirs the merged
	// paths of the items taken from them.
	renames    map[string]string
	fromTheirs []string
	// keptRemovedByUs / keptRemovedByThem are base items (identities) one
	// side removed while the other changed or moved them.
	keptRemovedByUs, keptRemovedByThem map[string]bool
	scope                              *string
}

func newTwmMerge(base, ours, theirs *SpecDocument, o SpecThreeWayOptions) *twmMerge {
	refl := NewSpecReflection(o.Model)
	m := &twmMerge{
		o: o, refl: refl, merged: mergeCopyDocument(ours),
		report:    &SpecThreeWayReport{},
		appends:   map[string][]string{},
		colliding: map[string]bool{}, renames: map[string]string{},
		keptRemovedByUs: map[string]bool{}, keptRemovedByThem: map[string]bool{},
	}
	m.b = newTwmSide(base, refl)
	m.us = newTwmSide(ours, refl)
	m.th = newTwmSide(theirs, refl)
	m.nextConflict = twmHighestConflictID(m.merged)
	if o.Path != "" {
		s := m.identity(m.us, o.Path)
		m.scope = &s
	}
	return m
}

// identity is the canonical form of path in side: an item the base holds
// once is named by the base's canonical path wherever the side holds it.
func (m *twmMerge) identity(side *twmSide, path string) string {
	c := side.canon.of(path)
	hashes := twmHashRE.FindAllStringSubmatchIndex(c, -1)
	for k := len(hashes) - 1; k >= 0; k-- {
		h := hashes[k]
		id := c[h[2]:h[3]]
		there, ok1 := m.b.byID[id]
		own, ok2 := side.byID[id]
		if !ok1 || !ok2 {
			continue
		}
		end := h[1]
		if c[:end] != own {
			continue
		}
		return there + c[end:]
	}
	return c
}

// inScope reports whether their change at canonical node is taken (the
// Path option).
func (m *twmMerge) inScope(node string) bool {
	if m.scope == nil {
		return true
	}
	s := *m.scope
	return mergeUnder(node, s) || mergeUnder(s, node)
}

// mergedPath is the merged document's path for an identity; ok false when
// the merged document lacks one of its items.
func (m *twmMerge) mergedPath(node string) (string, bool) {
	mergedSide := newTwmSide(m.merged, m.refl)
	segs := strings.Split(node, "/")
	for k := len(segs); k > 0; k-- {
		mm := twmLastHashRE.FindStringSubmatch(segs[k-1])
		if mm == nil {
			continue
		}
		prefix := strings.Join(segs[:k], "/")
		key := prefix
		if here, ok := mergedSide.byID[mm[1]]; ok {
			key = here
		}
		item, ok := mergedSide.canon.pathOf(key)
		if !ok {
			continue
		}
		rest := strings.Join(segs[k:], "/")
		// An item below the one found that the merged document lacks: none.
		if strings.Contains(rest, "#") {
			return "", false
		}
		if rest == "" {
			return item, true
		}
		return item + "/" + rest, true
	}
	if strings.Contains(node, "#") {
		return "", false
	}
	return node, true
}

func (m *twmMerge) mustMergedPath(node string) string {
	p, ok := m.mergedPath(node)
	if !ok {
		panic(twmFail{fmt.Errorf("the merged document lacks %s", node)})
	}
	return p
}

func (m *twmMerge) conflict(topic, text, base, ours, theirs, path string, field *string, paragraph *int) string {
	m.nextConflict++
	id := "X-" + strconv.Itoa(m.nextConflict)
	m.report.Conflicts = append(m.report.Conflicts, SpecThreeWayConflict{ID: id, Topic: topic, Path: path,
		Field: field, Paragraph: paragraph, Base: base, Ours: ours, Theirs: theirs})
	return strings.Join(FormatConflictBlock(id, topic, text, base, []SpecConflictAlternative{
		{Letter: "a", Members: []string{m.o.oursLabel()}, Text: ours},
		{Letter: "b", Members: []string{m.o.theirsLabel()}, Text: theirs},
	}), "\n")
}

func (m *twmMerge) append(home, block string) {
	if _, ok := m.appends[home]; !ok {
		m.appendOrder = append(m.appendOrder, home)
	}
	m.appends[home] = append(m.appends[home], block)
}

// homeOf is where a block about the node at merged path goes.
func (m *twmMerge) homeOf(path string) string {
	if h := mergeBlockHome(m.merged, m.refl, path, true); h != "" {
		return h
	}
	return m.rootContent()
}

// outsideOf is where a block about the value at merged path goes when the
// value cannot hold it (a typed leaf, an embedded value): the content of
// the nearest ancestor of the value's own section.
func (m *twmMerge) outsideOf(path string) string {
	if h := mergeBlockHome(m.merged, m.refl, SpecParentPath(path), false); h != "" {
		return h
	}
	return m.rootContent()
}

func (m *twmMerge) rootContent() string {
	root := mergeRootOf(m.merged, m.refl)
	var cls *SpecClass
	if r := m.refl.RootForSegment(root); r != nil {
		cls = m.refl.ClassNamed(r.Type)
	}
	content := mergeClassField(cls, "content", SpecFieldKindContent)
	if content == nil {
		return root + "/content"
	}
	return root + "/" + m.refl.FieldSegment(content)
}

func (m *twmMerge) run() *SpecThreeWayResult {
	m.structure()
	m.values()
	m.applyRenames()
	for _, path := range m.appendOrder {
		var parts []string
		if value := m.merged.ContentOr(path); value != "" {
			parts = append(parts, value)
		}
		parts = append(parts, m.appends[path]...)
		twmCheck(m.merged.SetContent(path, strings.Join(parts, "\n\n")))
	}
	return &SpecThreeWayResult{Merged: m.merged, Report: m.report}
}

// ---------------------------------------------------------------------------
// Structure: items added, removed and moved.
// ---------------------------------------------------------------------------

// whereIn is where side holds base item item (a base canonical path): its
// canonical item path there; ok false when it removed it.
func (m *twmMerge) whereIn(side *twmSide, item string) (string, bool) {
	id := twmIDOfCanonical(item)
	if m.b.byID[id] == item {
		p, ok := side.byID[id]
		return p, ok
	}
	if _, ok := side.canon.pathOf(item); !ok {
		return "", false
	}
	return item, true
}

// listIdentity is the identity of the list side holds its item at
// (canonical) in.
func (m *twmMerge) listIdentity(side *twmSide, at string) string {
	return m.identity(side, side.canon.mustPathOf(twmListOfCanonical(at)))
}

func (m *twmMerge) itemSignature(s *twmSide, canonical string) string {
	return mergeItemSignature(s.doc, s.canon.mustPathOf(canonical))
}

// twmByHashes sorts canonical paths by their depth in items (`#` count),
// keeping the given order among equals.
func twmByHashes(paths []string) {
	sort.SliceStable(paths, func(i, j int) bool {
		return strings.Count(paths[i], "#") < strings.Count(paths[j], "#")
	})
}

func (m *twmMerge) structure() {
	var baseItems []string
	for _, l := range twmOrderedLists(m.b.doc, m.o.Model) {
		for _, i := range m.b.doc.ListItems(l) {
			baseItems = append(baseItems, m.b.canon.of(i))
		}
	}
	twmByHashes(baseItems)
	gone := map[string]bool{}
	for _, item := range baseItems {
		if mergeUnderAny(item, gone) {
			continue
		}
		baseList := twmListOfCanonical(item)
		inOurs, okO := m.whereIn(m.us, item)
		inTheirs, okT := inOurs, okO
		theirSide := m.us
		if m.inScope(item) {
			inTheirs, okT = m.whereIn(m.th, item)
			theirSide = m.th
		}
		baseSig := m.itemSignature(m.b, item)
		changed := func(s *twmSide, at string, ok bool) bool {
			return ok && m.itemSignature(s, at) != baseSig
		}
		listO, listT := "", ""
		if okO {
			listO = m.listIdentity(m.us, inOurs)
		}
		if okT {
			listT = m.listIdentity(theirSide, inTheirs)
		}
		basePath := m.b.canon.mustPathOf(item)
		switch {
		case !okO && !okT:
			m.report.Removed = append(m.report.Removed, SpecThreeWayChange{basePath, nil, "both", "removed"})
			gone[item] = true
		case !okT:
			at := m.mustMergedPath(item)
			if changed(m.us, inOurs, okO) || listO != baseList {
				m.keptRemovedByThem[item] = true
				ours := "changed"
				if listO != baseList {
					ours = "moved"
				}
				m.append(m.homeOf(at), m.conflict("Item removed", at, "kept", ours, "removed", at, nil, nil))
			} else {
				m.merged.RemoveListItem(at)
				m.report.Removed = append(m.report.Removed, SpecThreeWayChange{basePath, nil, "theirs", "removed"})
				gone[item] = true
			}
		case !okO:
			if changed(m.th, inTheirs, okT) || listT != baseList {
				if added, ok := m.insertFromTheirs(inTheirs, m.th.doc, "", ""); ok {
					m.keptRemovedByUs[item] = true
					theirs := "changed"
					if listT != baseList {
						theirs = "moved"
					}
					m.append(m.homeOf(added), m.conflict("Item removed", added, "kept", "removed", theirs, added,
						nil, nil))
				}
			} else {
				m.report.Removed = append(m.report.Removed, SpecThreeWayChange{basePath, nil, "ours", "removed"})
				gone[item] = true
			}
		case listO != listT:
			// Moved to another list on one side, or to different ones.
			switch {
			case listO == baseList:
				m.moveToList(item, inTheirs)
			case listT != baseList:
				at := m.mustMergedPath(item)
				m.append(m.homeOf(at), m.conflict("Item moved", at, "in "+baseList, "moved to "+listO,
					"moved to "+listT, at, nil, nil))
			default:
				m.report.Moved = append(m.report.Moved,
					SpecThreeWayChange{m.mustMergedPath(item), nil, "ours", "moved"})
			}
		case listO != baseList:
			m.report.Moved = append(m.report.Moved, SpecThreeWayChange{m.mustMergedPath(item), nil, "both", "moved"})
		}
	}

	// Items added; order within each base list.
	seenLists := map[string]bool{}
	var lists []string
	for _, l := range twmOrderedLists(m.th.doc, m.o.Model) {
		c := m.th.canon.of(l)
		if !seenLists[c] {
			seenLists[c] = true
			lists = append(lists, c)
		}
	}
	twmByHashes(lists)
	for _, list := range lists {
		m.addedItems(list)
	}
	for _, l := range twmOrderedLists(m.b.doc, m.o.Model) {
		m.order(m.b.canon.of(l))
	}
	theirIDs := map[string]bool{}
	for _, l := range m.th.doc.ListPaths() {
		for _, i := range m.th.doc.ListItems(l) {
			theirIDs[m.identity(m.th, i)] = true
		}
	}
	for _, l := range twmOrderedLists(m.us.doc, m.o.Model) {
		for _, i := range m.us.doc.ListItems(l) {
			id := m.us.canon.idOf(i)
			if _, ok := m.b.byID[id]; ok {
				continue
			}
			if _, ok := m.b.canon.pathOf(m.us.canon.of(i)); ok {
				continue
			}
			addedSet := map[string]bool{}
			for _, a := range m.report.Added {
				addedSet[m.us.canon.of(a.Path)] = true
			}
			if mergeUnderAny(m.us.canon.of(i), addedSet) {
				continue
			}
			at, ok := m.mergedPath(m.identity(m.us, i))
			if !ok {
				continue
			}
			from := "ours"
			if theirIDs[m.identity(m.us, i)] {
				from = "both"
			}
			m.report.Added = append(m.report.Added, SpecThreeWayChange{at, nil, from, "added"})
		}
	}
}

// insertFromTheirs adds item item of src (canonical in theirs) to its merged
// list, after the item that precedes it in theirs, with everything under it
// as src holds it at srcPath ("": item in theirs); sectionID "" keeps the
// item's id. Answers its merged path; ok false when the merged document
// lacks the list's parent.
func (m *twmMerge) insertFromTheirs(item string, src *SpecDocument, srcPath, sectionID string) (string, bool) {
	list := twmListOfCanonical(item)
	listPath, ok := m.mergedPath(m.identity(m.th, m.th.canon.mustPathOf(list)))
	if !ok {
		return "", false
	}
	theirsItems, _ := m.th.items(list)
	k := mergeIndexOf(theirsItems, item)
	ids := m.merged.ListItems(listPath)
	anchor := ""
	for a := k - 1; a >= 0; a-- {
		at, ok := m.mergedPath(m.identity(m.th, m.th.canon.mustPathOf(theirsItems[a])))
		if ok && mergeContains(ids, at) {
			anchor = at
			break
		}
	}
	at := 0
	if anchor != "" {
		at = mergeIndexOf(ids, anchor) + 1
	}
	if sectionID == "" {
		sectionID = twmIDOfCanonical(item)
	}
	path, err := m.merged.AddListItemWithSectionID(listPath, sectionID)
	twmCheck(err)
	if at < len(ids) {
		move, err := m.merged.MoveListItem(m.o.Model, path, at, "")
		twmCheck(err)
		path = move.Path
	}
	if srcPath == "" {
		srcPath = m.th.canon.mustPathOf(item)
	}
	twmCheck(mergeCopyItem(src, srcPath, m.merged, path, nil, m.refl))
	m.fromTheirs = append(m.fromTheirs, path)
	return path, true
}

// moveToList moves the merged item of base item item to the list they moved
// it to, as ours holds it: their value changes come with the values.
func (m *twmMerge) moveToList(item, theirsItem string) {
	from := m.mustMergedPath(item)
	snapshot := mergeCopyDocument(m.merged)
	m.merged.RemoveListItem(from)
	to, ok := m.insertFromTheirs(theirsItem, snapshot, from, "")
	if !ok {
		m.merged.LoadJSON(snapshot.ToJSON())
		return
	}
	m.report.Moved = append(m.report.Moved, SpecThreeWayChange{to, nil, "theirs", "moved"})
}

// addedItems takes the items they added to list (canonical).
func (m *twmMerge) addedItems(list string) {
	if !m.inScope(list) {
		return
	}
	theirs, ok := m.th.items(list)
	if !ok {
		return
	}
	ours, oursOK := m.us.items(list)
	for _, item := range theirs {
		id := twmIDOfCanonical(item)
		if _, ok := m.b.byID[id]; ok {
			continue
		}
		if _, ok := m.b.canon.pathOf(item); ok {
			continue
		}
		theirSig := m.itemSignature(m.th, item)
		if oursOK && mergeContains(ours, item) {
			// Both added an item under this id: alike, it is one item and its
			// values merge; different, the ids collided (numbered per list on
			// two lines) and theirs is added beside ours under a new id.
			if m.itemSignature(m.us, item) == theirSig {
				continue
			}
			fresh := m.freshID(id)
			if at, ok := m.insertFromTheirs(item, m.th.doc, "", fresh); ok {
				m.colliding[item] = true
				m.renames[id] = fresh
				m.report.Added = append(m.report.Added, SpecThreeWayChange{at, nil, "theirs", "added"})
				m.report.Renamed = append(m.report.Renamed, SpecThreeWayRename{id, fresh, at})
			}
			continue
		}
		// Ours added the same item to another list: it is there already. An
		// item of ours elsewhere that only shares the id is another item: a
		// new item cannot have moved.
		if elsewhere, ok := m.us.byID[id]; ok && m.itemSignature(m.us, elsewhere) == theirSig {
			continue
		}
		if at, ok := m.insertFromTheirs(item, m.th.doc, "", ""); ok {
			m.report.Added = append(m.report.Added, SpecThreeWayChange{at, nil, "theirs", "added"})
		}
	}
}

// order applies their moves within the base list list (canonical).
func (m *twmMerge) order(list string) {
	if !m.inScope(list) {
		return
	}
	listPath, ok := m.mergedPath(list)
	baseIDs, okB := m.b.items(list)
	if !ok || !okB {
		return
	}
	kept := func(s *twmSide) []string {
		items, _ := s.items(list)
		var out []string
		for _, i := range items {
			if mergeContains(baseIDs, i) {
				out = append(out, i)
			}
		}
		return out
	}
	ok1, tk := kept(m.us), kept(m.th)
	var keptBase []string
	for _, i := range baseIDs {
		if mergeContains(ok1, i) && mergeContains(tk, i) {
			keptBase = append(keptBase, i)
		}
	}
	var ok2, tk2 []string
	for _, i := range ok1 {
		if mergeContains(keptBase, i) {
			ok2 = append(ok2, i)
		}
	}
	for _, i := range tk {
		if mergeContains(keptBase, i) {
			tk2 = append(tk2, i)
		}
	}
	movedO := mergeMoved(keptBase, ok2)
	movedT := mergeMoved(keptBase, tk2)
	for _, id := range movedO {
		if !mergeContains(movedT, id) {
			m.report.Moved = append(m.report.Moved, SpecThreeWayChange{m.mustMergedPath(id), nil, "ours", "moved"})
		}
	}
	for _, id := range tk2 {
		if !mergeContains(movedT, id) {
			continue
		}
		at := m.mustMergedPath(id)
		if mergeContains(movedO, id) {
			before := func(l []string) string {
				k := mergeIndexOf(l, id)
				if k == 0 {
					return "\x00"
				}
				return l[k-1]
			}
			if before(ok2) == before(tk2) {
				m.report.Moved = append(m.report.Moved, SpecThreeWayChange{at, nil, "both", "moved"})
				continue
			}
			m.append(m.homeOf(at), m.conflict("Item moved", at,
				"position "+strconv.Itoa(mergeIndexOf(keptBase, id)+1),
				"moved to position "+strconv.Itoa(mergeIndexOf(ok2, id)+1),
				"moved to position "+strconv.Itoa(mergeIndexOf(tk2, id)+1), at, nil, nil))
			continue
		}
		// Theirs alone moved it: after its predecessor in theirs.
		k := mergeIndexOf(tk2, id)
		items := m.merged.ListItems(listPath)
		to := 0
		for a := k - 1; a >= 0; a-- {
			pp, ok := m.mergedPath(tk2[a])
			if ok && pp != at && mergeContains(items, pp) {
				var without []string
				for _, x := range items {
					if x != at {
						without = append(without, x)
					}
				}
				to = mergeIndexOf(without, pp) + 1
				break
			}
		}
		_, err := m.merged.MoveListItem(m.o.Model, at, to, "")
		twmCheck(err)
		m.report.Moved = append(m.report.Moved, SpecThreeWayChange{m.mustMergedPath(id), nil, "theirs", "moved"})
	}
}

// ---------------------------------------------------------------------------
// Values.
// ---------------------------------------------------------------------------

// twmRead is a side's values: `<kind>\0<identity>\0<field>` → value.
func (m *twmMerge) twmRead(s *twmSide) map[string]string {
	d := s.doc
	out := map[string]string{}
	key := func(kind, path, field string) string {
		return kind + "\x00" + m.identity(s, path) + "\x00" + field
	}
	for _, p := range d.ContentPaths() {
		out[key("c", p, "")] = d.ContentOr(p)
	}
	for _, p := range d.FormPaths() {
		for _, f := range d.FormFieldNames(p) {
			out[key("f", p, f)] = d.FormFieldOr(p, f)
		}
	}
	for _, p := range d.HeadlinePaths() {
		out[key("h", p, "")] = d.HeadlineOr(p)
	}
	for _, p := range d.CodeSpecPaths() {
		out[key("s", p, "")] = d.CodeSpecOr(p)
	}
	for _, p := range d.UnitsPaths() {
		out[key("u", p, "")] = d.UnitsOr(p)
	}
	for _, p := range d.ChangesPaths() {
		ids, _ := d.Changes(p)
		out[key("x", p, "")] = strings.Join(ids, ",")
	}
	return out
}

// twmOpt is a possibly absent value.
type twmOpt struct {
	v  string
	ok bool
}

func twmGet(m map[string]string, k string) twmOpt {
	v, ok := m[k]
	return twmOpt{v, ok}
}

func twmKindOf(from, to twmOpt) string {
	switch {
	case !from.ok:
		return "added"
	case !to.ok:
		return "removed"
	}
	return "changed"
}

func twmStrPtr(s string) *string { return &s }

func (m *twmMerge) values() {
	bv, ov, tv := m.twmRead(m.b), m.twmRead(m.us), m.twmRead(m.th)
	keySet := map[string]bool{}
	for _, mp := range []map[string]string{bv, ov, tv} {
		for k := range mp {
			keySet[k] = true
		}
	}
	keys := make([]string, 0, len(keySet))
	for k := range keySet {
		keys = append(keys, k)
	}
	sort.Slice(keys, func(i, j int) bool { return lessUTF16(keys[i], keys[j]) })
	for _, k := range keys {
		parts := strings.Split(k, "\x00")
		kind, node, field := parts[0], parts[1], parts[2]
		rawBase := twmGet(bv, k)
		rawOurs := twmGet(ov, k)
		rawTheirs := rawOurs
		if m.inScope(node) {
			rawTheirs = twmGet(tv, k)
		}
		// An item one side removed and the other kept changed stands as the
		// keeping side holds it; its values are not merged again.
		if mergeUnderAny(node, m.keptRemovedByThem) {
			rawTheirs = rawOurs
		}
		if mergeUnderAny(node, m.keptRemovedByUs) {
			rawOurs = rawTheirs
		}
		// Their item under a colliding id was added under a new one.
		if mergeUnderAny(node, m.colliding) {
			rawTheirs = rawOurs
		}
		if kind == "x" && m.o.KeepOurChangeIds {
			continue
		}
		// Compared as the view reads them, written as each side holds them.
		seen := func(v twmOpt) twmOpt {
			if !v.ok || kind == "x" || m.o.View == nil {
				return v
			}
			return twmOpt{m.o.View(v.v), true}
		}
		base, ours, theirs := seen(rawBase), seen(rawOurs), seen(rawTheirs)
		var label *string
		switch kind {
		case "h":
			label = twmStrPtr("headline")
		case "s":
			label = twmStrPtr("codeSpec")
		case "u":
			label = twmStrPtr("units")
		case "x":
			label = twmStrPtr("changes")
		default:
			if field != "" {
				label = twmStrPtr(field)
			}
		}
		path, ok := m.mergedPath(node)
		if !ok {
			continue
		}
		if ours == theirs {
			if ours != base {
				from := "both"
				switch {
				case mergeUnderAny(node, m.keptRemovedByThem) || mergeUnderAny(node, m.colliding):
					from = "ours"
				case mergeUnderAny(node, m.keptRemovedByUs):
					from = "theirs"
				}
				m.report.Merged = append(m.report.Merged, SpecThreeWayChange{path, label, from, twmKindOf(base, ours)})
			}
			continue
		}
		if theirs == base {
			m.report.Merged = append(m.report.Merged, SpecThreeWayChange{path, label, "ours", twmKindOf(base, ours)})
			continue
		}
		if kind == "x" {
			m.mergeChanges(path, base, ours, theirs)
			continue
		}
		// A derived value both sides changed (the header from the newest
		// revision entry) is no conflict: ours stands, and DeriveFields
		// recomputes it from the merged sources.
		if kind == "f" && ours != base && m.isDerived(path, field) {
			m.report.Merged = append(m.report.Merged, SpecThreeWayChange{path, label, "ours", twmKindOf(base, ours)})
			continue
		}
		if ours == base {
			m.put(kind, path, field, rawTheirs.v)
			m.report.Merged = append(m.report.Merged, SpecThreeWayChange{path, label, "theirs",
				twmKindOf(base, theirs)})
			continue
		}
		// Both changed, differently: the base (or ours) stays, and a block.
		if m.o.ConflictKeepsOurs {
			m.put(kind, path, field, rawOurs.v)
		} else {
			m.put(kind, path, field, rawBase.v)
		}
		switch kind {
		case "c":
			m.mergeContent(path, rawBase.v, rawOurs.v, rawTheirs.v)
		case "f":
			topic := "Value changed"
			if mergeIsText(m.refl, path, field) {
				topic = "Conflicting changes"
			}
			m.append(path, m.conflict(topic, path+" "+field, base.v, ours.v, theirs.v, path, twmStrPtr(field), nil))
		case "h":
			m.append(m.homeOf(path), m.conflict("Headline changed", path, base.v, ours.v, theirs.v, path,
				twmStrPtr("headline"), nil))
		default:
			m.append(m.homeOf(path), m.conflict("Value changed", path+" "+*label, base.v, ours.v, theirs.v, path,
				label, nil))
		}
	}
}

// isDerived reports whether field of the form at path is derived
// (`Field.derivedFrom`).
func (m *twmMerge) isDerived(path, field string) bool {
	res := m.refl.Resolve(path)
	if res == nil || res.Field == nil {
		return false
	}
	for _, f := range res.Field.FormFields {
		if f.Name == field {
			return f.DerivedFrom != nil
		}
	}
	return false
}

// freshID is a new id for their item that collided with ours on id: the same
// stem, numbered above every id of that stem in the merged document, theirs
// and the base (`RQTSC-TEST-LX5` → `RQTSC-TEST-LX7`).
func (m *twmMerge) freshID(id string) string {
	stem := twmStemRE.FindStringSubmatch(id)[1]
	pattern := regexp.MustCompile("^" + regexp.QuoteMeta(stem) + `(\d+)$`)
	top := 0
	bump := func(s string) {
		if mm := pattern.FindStringSubmatch(s); mm != nil {
			if n, err := strconv.Atoi(mm[1]); err == nil && n > top {
				top = n
			}
		}
	}
	for _, d := range []*SpecDocument{m.merged, m.th.doc, m.b.doc} {
		side := newTwmSide(d, m.refl)
		for _, l := range d.ListPaths() {
			for _, i := range d.ListItems(l) {
				bump(side.canon.idOf(i))
			}
		}
	}
	for _, used := range m.renames {
		bump(used)
	}
	return stem + strconv.Itoa(top+1)
}

// twmIDChar reports whether c may be part of an id (`[A-Za-z0-9_-]`).
func twmIDChar(c byte) bool {
	return c == '_' || c == '-' || (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
}

// twmRenameTokens replaces every whole-token occurrence of an id of renames
// in v (longest id first at each place).
func twmRenameTokens(v string, ids []string, renames map[string]string) string {
	var b strings.Builder
	i := 0
	for i < len(v) {
		replaced := false
		if i == 0 || !twmIDChar(v[i-1]) {
			for _, id := range ids {
				if strings.HasPrefix(v[i:], id) {
					end := i + len(id)
					if end < len(v) && twmIDChar(v[end]) {
						continue
					}
					b.WriteString(renames[id])
					i = end
					replaced = true
					break
				}
			}
		}
		if !replaced {
			b.WriteByte(v[i])
			i++
		}
	}
	return b.String()
}

// applyRenames carries renames into the values of the items taken from them:
// an id they gave a new one is named by its new id where their items name
// it.
func (m *twmMerge) applyRenames() {
	if len(m.renames) == 0 {
		return
	}
	ids := make([]string, 0, len(m.renames))
	for id := range m.renames {
		ids = append(ids, id)
	}
	sort.SliceStable(ids, func(i, j int) bool { return len(ids[i]) > len(ids[j]) })
	taken := func(p string) bool {
		for _, t := range m.fromTheirs {
			if mergeUnder(p, t) {
				return true
			}
		}
		return false
	}
	for _, p := range m.merged.ContentPaths() {
		if !taken(p) {
			continue
		}
		v := m.merged.ContentOr(p)
		if r := twmRenameTokens(v, ids, m.renames); r != v {
			twmCheck(m.merged.SetContent(p, r))
		}
	}
	for _, p := range m.merged.FormPaths() {
		if !taken(p) {
			continue
		}
		for _, f := range m.merged.FormFieldNames(p) {
			v := m.merged.FormFieldOr(p, f)
			if r := twmRenameTokens(v, ids, m.renames); r != v {
				m.merged.SetFormField(p, f, r)
			}
		}
	}
}

func (m *twmMerge) put(kind, path, field, v string) {
	switch kind {
	case "c":
		twmCheck(m.merged.SetContent(path, v))
	case "f":
		m.merged.SetFormField(path, field, v)
	case "h":
		m.merged.SetHeadline(path, v)
	case "s":
		m.merged.SetCodeSpec(path, v)
	case "u":
		m.merged.SetUnits(path, v)
	}
}

// mergeChanges merges heading change ids as sets: an id one side removed is
// removed, an id one side added is added.
func (m *twmMerge) mergeChanges(path string, base, ours, theirs twmOpt) {
	split := func(v twmOpt) []string {
		if !v.ok || v.v == "" {
			return nil
		}
		return strings.Split(v.v, ",")
	}
	b0, o0, t0 := split(base), split(ours), split(theirs)
	out := []string{}
	for _, x := range o0 {
		if !mergeContains(b0, x) || mergeContains(t0, x) {
			out = append(out, x)
		}
	}
	for _, x := range t0 {
		if !mergeContains(b0, x) && !mergeContains(o0, x) {
			out = append(out, x)
		}
	}
	m.merged.SetChanges(path, out)
	m.report.Merged = append(m.report.Merged, SpecThreeWayChange{path, twmStrPtr("changes"), "both", "changed"})
}

// mergeContent merges a content value both sides changed: an embedded value
// as data, a typed leaf as a value, a text paragraph by paragraph.
func (m *twmMerge) mergeContent(path, base, ours, theirs string) {
	if def := SpecEmbeddedContentAt(m.o.Model, path); def != nil && m.mergeEmbedded(path, def, base, ours, theirs) {
		return
	}
	if !mergeIsText(m.refl, path, "") {
		m.append(m.outsideOf(path), m.conflict("Value changed", path, base, ours, theirs, path, nil, nil))
		return
	}
	seen := func(v string) string {
		if m.o.View == nil {
			return v
		}
		return m.o.View(v)
	}
	units := func(v string) []string {
		var out []string
		for _, p := range reviewPieces(v) {
			out = append(out, p.text)
		}
		return out
	}
	bu, ou, tu := units(seen(base)), units(seen(ours)), units(seen(theirs))
	rb, ro, rt := units(base), units(ours), units(theirs)
	aligned := len(rb) == len(bu) && len(ro) == len(ou) && len(rt) == len(tu)
	if !aligned || len(bu) != len(ou) || len(bu) != len(tu) {
		kept := base
		if m.o.ConflictKeepsOurs {
			kept = ours
		}
		var parts []string
		if kept != "" {
			parts = append(parts, kept)
		}
		parts = append(parts, m.conflict("Conflicting changes", path, base, ours, theirs, path, nil, nil))
		twmCheck(m.merged.SetContent(path, strings.Join(parts, "\n\n")))
		return
	}
	var out []string
	for u := range bu {
		switch {
		case ou[u] == tu[u] || tu[u] == bu[u]:
			out = append(out, ro[u])
		case ou[u] == bu[u]:
			out = append(out, rt[u])
		default:
			if m.o.ConflictKeepsOurs {
				out = append(out, ro[u])
			} else {
				out = append(out, rb[u])
			}
			paragraph := u
			out = append(out, m.conflict("Conflicting changes", path+", paragraph "+strconv.Itoa(u), rb[u], ro[u],
				rt[u], path, nil, &paragraph))
		}
	}
	twmCheck(m.merged.SetContent(path, strings.Join(out, "\n\n")))
	m.report.Merged = append(m.report.Merged, SpecThreeWayChange{path, nil, "both", "changed"})
}

// twmUnread is a value that does not read.
type twmUnreadT struct{}

var twmUnread = &twmUnreadT{}

// mergeEmbedded merges an embedded value both sides changed as data; false
// when one of the three does not read as YAML.
func (m *twmMerge) mergeEmbedded(path string, def *SpecEmbeddedContent, base, ours, theirs string) bool {
	data := func(raw string) interface{} {
		v := raw
		if m.o.View != nil {
			v = m.o.View(raw)
		}
		if v == "" {
			return nil
		}
		if IsEmbeddedRenditionText(v) {
			return twmUnread
		}
		p := ParseEmbeddedYaml(v)
		if len(p.Errors) > 0 {
			return twmUnread
		}
		return p.Value
	}
	bd, od, td := data(base), data(ours), data(theirs)
	if bd == twmUnread || od == twmUnread || td == twmUnread {
		return false
	}
	var itemKey *string
	if def.ItemKey != "" {
		k := def.ItemKey
		itemKey = &k
	}
	var places []string
	withBase := twmMergeData(bd, od, td, itemKey, "", &places, "base")
	text := func(v interface{}) string {
		if v == nil {
			return ""
		}
		yaml := strings.TrimRight(WriteEmbeddedYaml(v, nil), " \t\r\n")
		if c, ok := EmbeddedCanonicalText(m.o.Model, path, yaml, nil); ok {
			return c
		}
		return yaml
	}
	if len(places) == 0 {
		twmCheck(m.merged.SetContent(path, text(withBase)))
		m.report.Merged = append(m.report.Merged, SpecThreeWayChange{path, nil, "both", "changed"})
		return true
	}
	var ignored []string
	withOurs := twmMergeData(bd, od, td, itemKey, "", &ignored, "ours")
	withTheirs := twmMergeData(bd, od, td, itemKey, "", &ignored, "theirs")
	// The YAML holds no block: the value keeps the base's places (or ours),
	// and the block, at the nearest ancestor's content, names the value, so
	// its decision writes the chosen whole value back.
	if m.o.ConflictKeepsOurs {
		twmCheck(m.merged.SetContent(path, ours))
	} else {
		twmCheck(m.merged.SetContent(path, text(withBase)))
	}
	m.append(m.outsideOf(path), m.conflict("Conflicting changes", path, text(withBase), text(withOurs),
		text(withTheirs), path, nil, nil))
	return true
}

// twmDartString is v as Dart's string interpolation writes it.
func twmDartString(v interface{}) string {
	switch t := v.(type) {
	case nil:
		return "null"
	case string:
		return t
	case bool:
		return strconv.FormatBool(t)
	}
	return specJSONEncode(v)
}

// twmMergeData is ours and theirs (JSON data) merged against base: a keyed
// list's entries by itemKey, a mapping's entries by key, any other value
// whole. A place both changed differently takes prefer's value (`base`,
// `ours` or `theirs`) and is added to places as its pointer.
func twmMergeData(base, ours, theirs interface{}, itemKey *string, at string, places *[]string,
	prefer string) interface{} {
	j := specJSONEncode
	if j(ours) == j(theirs) || j(theirs) == j(base) {
		return ours
	}
	if j(ours) == j(base) {
		return theirs
	}
	pick := func(b, o, t interface{}) interface{} {
		switch prefer {
		case "ours":
			return o
		case "theirs":
			return t
		}
		return b
	}
	om, oIsMap := ours.(*YamlMap)
	tm, tIsMap := theirs.(*YamlMap)
	bm, bIsMap := base.(*YamlMap)
	if oIsMap && tIsMap && (base == nil || bIsMap) {
		if bm == nil {
			bm = NewYamlMap()
		}
		out := NewYamlMap()
		var keys []string
		seen := map[string]bool{}
		for _, k := range append(om.Keys(), tm.Keys()...) {
			if !seen[k] {
				seen[k] = true
				keys = append(keys, k)
			}
		}
		for _, k := range keys {
			inO, inT := om.Has(k), tm.Has(k)
			v := twmMergeData(bm.GetOr(k), om.GetOr(k), tm.GetOr(k), nil, at+"/"+k, places, prefer)
			removed := (!inO && bm.Has(k) && j(tm.GetOr(k)) == j(bm.GetOr(k))) ||
				(!inT && bm.Has(k) && j(om.GetOr(k)) == j(bm.GetOr(k)))
			if !removed && v != nil {
				out.Set(k, v)
			}
		}
		return out
	}
	ol, oIsList := ours.([]interface{})
	tl, tIsList := theirs.([]interface{})
	bl, bIsList := base.([]interface{})
	if itemKey != nil && oIsList && tIsList && (base == nil || bIsList) {
		keyOf := func(e interface{}) (string, bool) {
			em, ok := e.(*YamlMap)
			if !ok || !em.Has(*itemKey) {
				return "", false
			}
			return twmDartString(em.GetOr(*itemKey)), true
		}
		lists := [][]interface{}{ol, tl}
		if bIsList {
			lists = append(lists, bl)
		}
		for _, l := range lists {
			for _, e := range l {
				if _, ok := keyOf(e); !ok {
					*places = append(*places, at)
					return pick(base, ours, theirs)
				}
			}
		}
		type keyed struct {
			keys []string
			by   map[string]interface{}
		}
		byKey := func(l []interface{}) keyed {
			k := keyed{by: map[string]interface{}{}}
			for _, e := range l {
				key, _ := keyOf(e)
				if _, ok := k.by[key]; !ok {
					k.keys = append(k.keys, key)
				}
				k.by[key] = e
			}
			return k
		}
		b, o, t := byKey(bl), byKey(ol), byKey(tl)
		order := append([]string{}, o.keys...)
		for _, k := range t.keys {
			if _, ok := o.by[k]; !ok {
				order = append(order, k)
			}
		}
		out := []interface{}{}
		for _, k := range order {
			ov, inO := o.by[k]
			tv, inT := t.by[k]
			bv, inB := b.by[k]
			if inB && !inO && j(tv) == j(bv) {
				continue
			}
			if inB && !inT && j(ov) == j(bv) {
				continue
			}
			if inB && (!inO || !inT) {
				// Removed on one side, changed on the other.
				*places = append(*places, at+"/"+k)
				if v := pick(bv, ov, tv); v != nil {
					out = append(out, v)
				}
				continue
			}
			out = append(out, twmMergeData(bv, ov, tv, nil, at+"/"+k, places, prefer))
		}
		return out
	}
	*places = append(*places, at)
	return pick(base, ours, theirs)
}

// twmHighestConflictID is the highest `X-<n>` of the conflict blocks doc
// holds already.
func twmHighestConflictID(doc *SpecDocument) int {
	n := 0
	for _, p := range doc.ContentPaths() {
		for _, mm := range twmConflictRE.FindAllStringSubmatch(doc.ContentOr(p), -1) {
			if k, err := strconv.Atoi(mm[1]); err == nil && k > n {
				n = k
			}
		}
	}
	return n
}

// twmOptStr is s as a JSON value: null for nil.
func twmOptStr(s *string) interface{} {
	if s == nil {
		return nil
	}
	return *s
}
