package somruntime

// spec_release_views.go — release views and traces: what a release's
// documents say for that release, its notes, and the trace from a change
// item to its sections (the heading change ids, `tom_specs_release_cycles.md`
// §RCY-MRK-HDG), CodeSpecs areas, code and tests.
//
//   - ReleaseViewFeatures and ReleaseView: the documents filtered by the
//     features (`FPE`) the release delivers — the items of other features
//     marked as later (or deferred) or left out.
//   - ReleaseNotes: the change set, what was delivered, and the summary of
//     the base-to-release diff (SpecDiff).
//   - SpecTraceOf: from a change item (or a section) to the sections whose
//     heading change ids name it, the areas and IR documents they route to,
//     the code citing them and the tests mapped to them, with the trace strip
//     (`specified`, `codeSpecs`, `test`, `implemented`, `verified`).
//
// All are pure: reading the folders, routing the sections, and writing the
// files are the caller's (`tomspecs :spec-release-view`,
// `:spec-release-notes`, `:spec-trace`).

import (
	"errors"
	"regexp"
	"sort"
	"strconv"
	"strings"
)

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------

var (
	rviewNumberedTail = regexp.MustCompile(`^[0-9]+(/|$)`)
	rviewNumberedSeg  = regexp.MustCompile(`^(.*)-(\d+)$`)
	rviewItemTail     = regexp.MustCompile(`-\d+$`)
)

// rviewAtOrBelow reports whether path is at or below it; below a list are
// its items (`<list>-<n>`) and what they hold.
func rviewAtOrBelow(path, at string) bool {
	if path == at || strings.HasPrefix(path, at+"/") {
		return true
	}
	if !strings.HasPrefix(path, at+"-") {
		return false
	}
	return rviewNumberedTail.MatchString(path[len(at)+1:])
}

// ReleaseViewExcludedStatuses are the change item statuses whose features a
// release does not deliver.
func ReleaseViewExcludedStatuses() []string { return []string{"dropped", "moved"} }

func rviewSplit(v string) []string {
	out := []string{}
	for _, s := range strings.Split(v, ",") {
		if t := strings.TrimSpace(s); t != "" {
			out = append(out, t)
		}
	}
	return out
}

type rviewItem struct{ path, id string }

// rviewItems is every list item of doc with its id, in path order.
func rviewItems(doc *SpecDocument) []rviewItem {
	lists := doc.ListPaths()
	sort.SliceStable(lists, func(i, j int) bool { return rviewByOrder(lists[i], lists[j]) < 0 })
	out := []rviewItem{}
	for _, list := range lists {
		for _, item := range doc.ListItems(list) {
			out = append(out, rviewItem{item, SpecItemIDOf(doc, item)})
		}
	}
	sort.SliceStable(out, func(i, j int) bool { return rviewByOrder(out[i].path, out[j].path) < 0 })
	return out
}

// rviewByOrder compares paths segment by segment, a list item's number
// numerically.
func rviewByOrder(a, b string) int {
	x, y := strings.Split(a, "/"), strings.Split(b, "/")
	for i := 0; i < len(x) && i < len(y); i++ {
		if x[i] == y[i] {
			continue
		}
		mx, my := rviewNumberedSeg.FindStringSubmatch(x[i]), rviewNumberedSeg.FindStringSubmatch(y[i])
		if mx != nil && my != nil && mx[1] == my[1] {
			nx, _ := strconv.Atoi(mx[2])
			ny, _ := strconv.Atoi(my[2])
			switch {
			case nx < ny:
				return -1
			case nx > ny:
				return 1
			}
			return 0
		}
		return compareCodeUnits(x[i], y[i])
	}
	switch {
	case len(x) < len(y):
		return -1
	case len(x) > len(y):
		return 1
	}
	return 0
}

func rviewSorted(set map[string]bool) []string {
	out := make([]string, 0, len(set))
	for k := range set {
		out = append(out, k)
	}
	sort.Slice(out, func(i, j int) bool { return lessUTF16(out[i], out[j]) })
	return out
}

func rviewSortedNames(docs map[string]*SpecDocument) []string {
	out := make([]string, 0, len(docs))
	for k := range docs {
		out = append(out, k)
	}
	sort.Slice(out, func(i, j int) bool { return lessUTF16(out[i], out[j]) })
	return out
}

func rviewStrs(items []string) []interface{} {
	out := make([]interface{}, len(items))
	for i, s := range items {
		out[i] = s
	}
	return out
}

func rviewOpt(s *string) interface{} {
	if s == nil {
		return nil
	}
	return *s
}

func rviewCopy(doc *SpecDocument) *SpecDocument {
	d := NewSpecDocument()
	d.LoadJSON(doc.ToJSON())
	return d
}

// ---------------------------------------------------------------------------
// The release view
// ---------------------------------------------------------------------------

// SpecReleaseViewLater is what the view does with an item of a feature the
// release does not deliver.
type SpecReleaseViewLater string

const (
	// SpecReleaseViewLaterMarked: shown, its headline marked `(later)` or
	// `(deferred)`.
	SpecReleaseViewLaterMarked SpecReleaseViewLater = "marked"
	// SpecReleaseViewLaterOmitted: left out.
	SpecReleaseViewLaterOmitted SpecReleaseViewLater = "omitted"
)

// SpecReleaseViewState is how an item stands in the release view.
type SpecReleaseViewState string

const (
	// SpecReleaseViewStateRelease: it belongs to a feature the release
	// delivers.
	SpecReleaseViewStateRelease SpecReleaseViewState = "release"
	// SpecReleaseViewStateLater: it belongs only to features of later stages.
	SpecReleaseViewStateLater SpecReleaseViewState = "later"
	// SpecReleaseViewStateDeferred: it belongs only to features whose
	// prioritization status is `Deferred`.
	SpecReleaseViewStateDeferred SpecReleaseViewState = "deferred"
)

// SpecReleaseViewItem is one item the view judged: an item that belongs to
// features.
type SpecReleaseViewItem struct {
	// Document is the document's name; Path and ID the item's.
	Document, Path, ID string
	// Features are the features it belongs to.
	Features []string
	// State is how it stands.
	State SpecReleaseViewState
}

// ToJSON is the canonical JSON form.
func (i SpecReleaseViewItem) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("document", i.Document)
	m.Set("path", i.Path)
	m.Set("id", i.ID)
	m.Set("features", rviewStrs(i.Features))
	m.Set("state", string(i.State))
	return m
}

// SpecReleaseViewResult is what ReleaseView answers.
type SpecReleaseViewResult struct {
	// Features are the features the release delivers, sorted.
	Features []string
	// Deferred are the features deferred, sorted.
	Deferred []string
	// Later is what is done with the others.
	Later SpecReleaseViewLater
	// Path is the path the view is restricted to; nil when none.
	Path *string
	// Items are every item judged, by document then path.
	Items []SpecReleaseViewItem
	// Documents are the filtered documents, by name.
	Documents map[string]*SpecDocument
}

// ToJSON is the canonical JSON form (the documents' values are not part of
// it).
func (v *SpecReleaseViewResult) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("features", rviewStrs(v.Features))
	m.Set("deferred", rviewStrs(v.Deferred))
	m.Set("later", string(v.Later))
	m.Set("path", rviewOpt(v.Path))
	items := make([]interface{}, len(v.Items))
	for i, x := range v.Items {
		items[i] = x.ToJSON()
	}
	m.Set("items", items)
	return m
}

// ReleaseViewFeatures is the features release delivers: those its change
// items link (an item `dropped` or `moved` delivers none), and for an
// initial development also the features the stages it targets include (a
// stage's `includedFeatures` in the release's Blueprint copy, the stages
// named by its items).
func ReleaseViewFeatures(release *SpecRelease) []string {
	out := map[string]bool{}
	stages := map[string]bool{}
	for _, i := range release.ChangeItems {
		if i.Status != nil && (*i.Status == "dropped" || *i.Status == "moved") {
			continue
		}
		for _, f := range i.Features {
			out[f] = true
		}
		for _, s := range i.Stages {
			stages[s] = true
		}
	}
	blueprint := release.Blueprint()
	if release.Release.Kind != nil && *release.Release.Kind == "initial" && blueprint != nil {
		for _, it := range rviewItems(blueprint) {
			if !stages[it.id] {
				continue
			}
			for _, form := range blueprint.FormPaths() {
				if !rviewAtOrBelow(form, it.path) {
					continue
				}
				v, _ := blueprint.FormField(form, "includedFeatures")
				for _, f := range rviewSplit(v) {
					out[f] = true
				}
			}
		}
	}
	return rviewSorted(out)
}

// rviewFeaturesOf is the features an item belongs to: its own id when it is
// an entry of the feature register (`FPE-…-LST`), else the features its form
// names in `featureId`.
func rviewFeaturesOf(doc *SpecDocument, item, id string) []string {
	list := item[strings.LastIndex(item, "/")+1:]
	if strings.HasPrefix(list, "FPE-") {
		return []string{id}
	}
	v, _ := doc.FormField(item+"/content", "featureId")
	return rviewSplit(v)
}

// rviewDeferredFeatures is the deferred features of documents: entries of the
// feature register holding `prioritizationStatus: Deferred` at or below
// their path.
func rviewDeferredFeatures(documents map[string]*SpecDocument) map[string]bool {
	out := map[string]bool{}
	for _, doc := range documents {
		for _, it := range rviewItems(doc) {
			if !strings.HasPrefix(it.path[strings.LastIndex(it.path, "/")+1:], "FPE-") {
				continue
			}
			for _, form := range doc.FormPaths() {
				if !rviewAtOrBelow(form, it.path) {
					continue
				}
				if v, _ := doc.FormField(form, "prioritizationStatus"); strings.TrimSpace(v) == "Deferred" {
					out[it.id] = true
				}
			}
		}
	}
	return out
}

// rviewRestrict is doc cut to the values at or below path (and the lists on
// the way, holding only the item on it).
func rviewRestrict(doc *SpecDocument, path string) *SpecDocument {
	j := doc.ToJSON()
	keep := func(k string) bool { return rviewAtOrBelow(k, path) }
	filterS := func(m map[string]string) map[string]string {
		out := map[string]string{}
		for k, v := range m {
			if keep(k) {
				out[k] = v
			}
		}
		return out
	}
	out := &DocumentJson{
		Content:   filterS(j.Content),
		Headlines: filterS(j.Headlines),
		CodeSpecs: filterS(j.CodeSpecs),
		Units:     filterS(j.Units),
		Forms:     map[string]map[string]string{},
		Changes:   map[string][]string{},
		Lists:     map[string]ListJson{},
	}
	for k, v := range j.Forms {
		if keep(k) {
			out.Forms[k] = v
		}
	}
	for k, v := range j.Changes {
		if keep(k) {
			out.Changes[k] = v
		}
	}
	for k, spec := range j.Lists {
		if keep(k) {
			out.Lists[k] = spec
		} else if strings.HasPrefix(path, k+"-") {
			items := []string{}
			for _, i := range spec.Items {
				if rviewAtOrBelow(path, i) {
					items = append(items, i)
				}
			}
			if len(items) == 0 {
				continue
			}
			l := ListJson{Seq: spec.Seq, Items: items}
			if spec.Ids != nil {
				ids := map[string]string{}
				for x, id := range spec.Ids {
					for _, i := range items {
						if i == x {
							ids[x] = id
						}
					}
				}
				l.Ids = ids
			}
			out.Lists[k] = l
		}
	}
	d := NewSpecDocument()
	d.LoadJSON(out)
	return d
}

// ReleaseView is the view of documents (by name) for a release delivering
// features: every item that belongs to features (an entry of the feature
// register, or an item naming one in `featureId`) is judged — `release` when
// one of its features is delivered, else `deferred` when all of them are
// deferred (`prioritizationStatus: Deferred`), else `later`. With
// SpecReleaseViewLaterMarked a later or deferred item keeps its place and its
// headline gets ` (later)` / ` (deferred)`; with `omitted` it is removed.
// path (nil: none) restricts the view to that subtree (a document whose values
// hold none of it is left out). The documents given are not changed.
func ReleaseView(documents map[string]*SpecDocument, features []string, later SpecReleaseViewLater,
	path *string) *SpecReleaseViewResult {
	if later == "" {
		later = SpecReleaseViewLaterMarked
	}
	delivered := map[string]bool{}
	for _, f := range features {
		delivered[f] = true
	}
	deferred := rviewDeferredFeatures(documents)
	items := []SpecReleaseViewItem{}
	out := map[string]*SpecDocument{}
	for _, name := range rviewSortedNames(documents) {
		doc := rviewCopy(documents[name])
		if path != nil {
			if !doc.HasValuesUnder(*path) {
				continue
			}
			doc = rviewRestrict(doc, *path)
		}
		type judgedItem struct {
			item  string
			state SpecReleaseViewState
		}
		judged := []judgedItem{}
		for _, it := range rviewItems(doc) {
			fs := rviewFeaturesOf(doc, it.path, it.id)
			if len(fs) == 0 {
				continue
			}
			anyDelivered, allDeferred := false, true
			for _, f := range fs {
				if delivered[f] {
					anyDelivered = true
				}
				if !deferred[f] {
					allDeferred = false
				}
			}
			state := SpecReleaseViewStateLater
			if anyDelivered {
				state = SpecReleaseViewStateRelease
			} else if allDeferred {
				state = SpecReleaseViewStateDeferred
			}
			items = append(items, SpecReleaseViewItem{Document: name, Path: it.path, ID: it.id, Features: fs,
				State: state})
			judged = append(judged, judgedItem{it.path, state})
		}
		// Deepest first, so a removed outer item does not take an inner one's
		// path with it before it is judged.
		for k := len(judged) - 1; k >= 0; k-- {
			j := judged[k]
			if j.state == SpecReleaseViewStateRelease {
				continue
			}
			if later == SpecReleaseViewLaterOmitted {
				for _, x := range doc.ListItems(rviewItemTail.ReplaceAllString(j.item, "")) {
					if x == j.item {
						doc.RemoveListItem(j.item)
						break
					}
				}
			} else {
				h, _ := doc.Headline(j.item)
				if h == "" {
					h = SpecItemIDOf(doc, j.item)
				}
				doc.SetHeadline(j.item, h+" ("+string(j.state)+")")
			}
		}
		out[name] = doc
	}
	return &SpecReleaseViewResult{
		Features:  rviewSorted(delivered),
		Deferred:  rviewSorted(deferred),
		Later:     later,
		Path:      path,
		Items:     items,
		Documents: out,
	}
}

// ---------------------------------------------------------------------------
// The release notes
// ---------------------------------------------------------------------------

// SpecReleaseNoteItem is one change item of the notes.
type SpecReleaseNoteItem struct {
	// ID is its id.
	ID string
	// Title, Category and Status are as written.
	Title, Category, Status *string
	// Delivered is whether the delivery record says it was delivered: nil
	// when the release is not released.
	Delivered *bool
}

// ToJSON is the canonical JSON form.
func (i SpecReleaseNoteItem) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("id", i.ID)
	m.Set("title", rviewOpt(i.Title))
	m.Set("category", rviewOpt(i.Category))
	m.Set("status", rviewOpt(i.Status))
	if i.Delivered == nil {
		m.Set("delivered", nil)
	} else {
		m.Set("delivered", *i.Delivered)
	}
	return m
}

// SpecReleaseNoteDocument is one document of the diff summary.
type SpecReleaseNoteDocument struct {
	// Document and Root are the document and its root.
	Document, Root string
	// Counts are the changes counted by kind (`added`, `removed`, `moved`,
	// `changed`), in that order.
	Counts *YamlMap
	// Sections are the sections changed, in the diff's order, each once.
	Sections []string
}

// ToJSON is the canonical JSON form.
func (d SpecReleaseNoteDocument) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("document", d.Document)
	m.Set("root", d.Root)
	m.Set("counts", d.Counts)
	m.Set("sections", rviewStrs(d.Sections))
	return m
}

// SpecReleaseNotes is what ReleaseNotes answers.
type SpecReleaseNotes struct {
	// Product, Version, Kind, Status and Base are the release's.
	Product, Version, Kind, Status, Base *string
	// Items are the change set.
	Items []SpecReleaseNoteItem
	// Released is whether the release is released, so the delivery record
	// counts.
	Released bool
	// Diff is the diff summary per document; nil for an initial development.
	Diff []SpecReleaseNoteDocument
}

// Delivered is the items delivered.
func (n *SpecReleaseNotes) Delivered() []SpecReleaseNoteItem {
	out := []SpecReleaseNoteItem{}
	for _, i := range n.Items {
		if i.Delivered != nil && *i.Delivered {
			out = append(out, i)
		}
	}
	return out
}

// NotDelivered is the items not delivered (released only).
func (n *SpecReleaseNotes) NotDelivered() []SpecReleaseNoteItem {
	out := []SpecReleaseNoteItem{}
	for _, i := range n.Items {
		if n.Released && (i.Delivered == nil || !*i.Delivered) {
			out = append(out, i)
		}
	}
	return out
}

// ToJSON is the canonical JSON form.
func (n *SpecReleaseNotes) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("product", rviewOpt(n.Product))
	m.Set("version", rviewOpt(n.Version))
	m.Set("kind", rviewOpt(n.Kind))
	m.Set("status", rviewOpt(n.Status))
	m.Set("base", rviewOpt(n.Base))
	m.Set("released", n.Released)
	items := make([]interface{}, len(n.Items))
	for i, x := range n.Items {
		items[i] = x.ToJSON()
	}
	m.Set("items", items)
	ids := func(l []SpecReleaseNoteItem) []interface{} {
		out := make([]interface{}, len(l))
		for i, x := range l {
			out[i] = x.ID
		}
		return out
	}
	m.Set("delivered", ids(n.Delivered()))
	m.Set("notDelivered", ids(n.NotDelivered()))
	if n.Diff == nil {
		m.Set("diff", nil)
	} else {
		docs := make([]interface{}, len(n.Diff))
		for i, d := range n.Diff {
			docs[i] = d.ToJSON()
		}
		m.Set("diff", docs)
	}
	return m
}

// ReleaseNotes is the notes of release: its change set (title, category,
// status); once it is released, what its delivery record says was delivered
// and what not; and, given diff (the base-to-release SpecDiff; nil: none),
// per document the changes counted by kind and the sections changed. An
// initial development has no base: the notes list the change set only.
func ReleaseNotes(release *SpecRelease, diff *SpecDiff) *SpecReleaseNotes {
	part := release.Release
	released := part.Status != nil && *part.Status == "released"
	record := map[string]*bool{}
	for _, d := range release.DeliveryRecord.Items {
		if d.ChangeItem != nil {
			record[*d.ChangeItem] = d.Delivered
		}
	}
	notes := &SpecReleaseNotes{Product: part.Product, Version: part.Version, Kind: part.Kind,
		Status: part.Status, Base: part.Base, Released: released, Items: []SpecReleaseNoteItem{}}
	for _, i := range release.ChangeItems {
		var delivered *bool
		if released {
			b := false
			if v := record[i.ID]; v != nil {
				b = *v
			}
			delivered = &b
		}
		notes.Items = append(notes.Items, SpecReleaseNoteItem{ID: i.ID, Title: i.Title, Category: i.Category,
			Status: i.Status, Delivered: delivered})
	}
	if diff != nil && (part.Kind == nil || *part.Kind != "initial") {
		notes.Diff = []SpecReleaseNoteDocument{}
		for _, d := range diff.Documents {
			counts := NewYamlMap()
			for _, k := range SpecDiffChangeKinds() {
				n := 0
				for _, c := range d.Changes {
					if c.Kind == k {
						n++
					}
				}
				counts.Set(string(k), n)
			}
			seen := map[string]bool{}
			sections := []string{}
			for _, c := range d.Changes {
				if !seen[c.Section] {
					seen[c.Section] = true
					sections = append(sections, c.Section)
				}
			}
			notes.Diff = append(notes.Diff, SpecReleaseNoteDocument{Document: d.Document, Root: d.Root,
				Counts: counts, Sections: sections})
		}
	}
	return notes
}

// ---------------------------------------------------------------------------
// The trace
// ---------------------------------------------------------------------------

// SpecTraceState is a state of the trace strip.
type SpecTraceState string

const (
	// SpecTraceStateYes: the column holds.
	SpecTraceStateYes SpecTraceState = "yes"
	// SpecTraceStateNo: it does not.
	SpecTraceStateNo SpecTraceState = "no"
	// SpecTraceStateNotApplicable: the release is not at the phase that
	// produces it (before Phase 4 no extracts, before Phase 5 no tests,
	// before Phase 6 no code).
	SpecTraceStateNotApplicable SpecTraceState = "notApplicable"
	// SpecTraceStateNotAvailable: the input it is read from was not given.
	SpecTraceStateNotAvailable SpecTraceState = "notAvailable"
)

// SpecTraceRoute is one section's routing to a CodeSpecs area: its path, the
// area code and the area's IR document.
type SpecTraceRoute struct {
	Path, Area, IrDocument string
}

// ToJSON is the canonical JSON form.
func (r SpecTraceRoute) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("path", r.Path)
	m.Set("area", r.Area)
	m.Set("irDocument", r.IrDocument)
	return m
}

// SpecTraceExtractEntry is one extract entry as the trace reads it: its area,
// path and section id.
type SpecTraceExtractEntry struct {
	Area, Path, SectionID string
}

// SpecTraceRun is one test of the release's last recorded run and its result
// (`pass` or `fail`).
type SpecTraceRun struct {
	Test, Result string
}

// SpecTraceSection is one section the trace reached.
type SpecTraceSection struct {
	// Document, Path and SectionID are the document, the section's path and
	// section id.
	Document, Path, SectionID string
	// Headline is its headline, when stored; nil otherwise.
	Headline *string
	// ChangeItems are the change items its heading names.
	ChangeItems []string
}

// ToJSON is the canonical JSON form; `history` is the input of
// `:spec-section-history` (`--section`, `--document`).
func (s SpecTraceSection) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("document", s.Document)
	m.Set("path", s.Path)
	m.Set("sectionId", s.SectionID)
	m.Set("headline", rviewOpt(s.Headline))
	m.Set("changeItems", rviewStrs(s.ChangeItems))
	h := NewYamlMap()
	h.Set("section", s.Path)
	h.Set("document", s.Document)
	m.Set("history", h)
	return m
}

// TraceStripColumns are the columns of the trace strip, in order.
func TraceStripColumns() []string {
	return []string{"specified", "codeSpecs", "test", "implemented", "verified"}
}

// SpecTrace is what SpecTraceOf answers. A nil list is a column whose input
// was not given.
type SpecTrace struct {
	// Item is the change item traced, or nil; Section the section, or nil.
	Item, Section *string
	// Sections are the sections reached.
	Sections []SpecTraceSection
	// Items are the items the sections name (from a section: its items).
	Items []string
	// Areas are the areas and IR documents (nil: routing not given).
	Areas []SpecTraceRoute
	// ExtractAreas are the extract entries' areas reached (nil: extracts not
	// given).
	ExtractAreas []string
	// Code is the code citing the sections (nil: back-links not given).
	Code []string
	// Tests are the tests mapped to the sections (nil: test map not given).
	Tests []string
	// Strip is the trace strip, by column (TraceStripColumns).
	Strip map[string]SpecTraceState
}

// ToJSON is the canonical JSON form; a column whose input was not given is
// `notAvailable`.
func (t *SpecTrace) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("item", rviewOpt(t.Item))
	m.Set("section", rviewOpt(t.Section))
	sections := make([]interface{}, len(t.Sections))
	for i, s := range t.Sections {
		sections[i] = s.ToJSON()
	}
	m.Set("sections", sections)
	m.Set("items", rviewStrs(t.Items))
	if t.Areas == nil {
		m.Set("areas", "notAvailable")
	} else {
		areas := make([]interface{}, len(t.Areas))
		for i, a := range t.Areas {
			areas[i] = a.ToJSON()
		}
		m.Set("areas", areas)
	}
	col := func(key string, l []string) {
		if l == nil {
			m.Set(key, "notAvailable")
		} else {
			m.Set(key, rviewStrs(l))
		}
	}
	col("extractAreas", t.ExtractAreas)
	col("code", t.Code)
	col("tests", t.Tests)
	strip := NewYamlMap()
	for _, k := range TraceStripColumns() {
		strip.Set(k, string(t.Strip[k]))
	}
	m.Set("strip", strip)
	return m
}

// SpecTraceOptions are the inputs of SpecTraceOf. Exactly one of Item and
// Section is given; a nil input is not given.
type SpecTraceOptions struct {
	// Item is a change item, `CHI-ITEM-<n>` or a taken-in item's qualified
	// `<version>:CHI-ITEM-<n>`.
	Item *string
	// Section is a document path.
	Section *string
	// ChangeItems are the release's change set.
	ChangeItems []SpecChangeItem
	// Routes are the routings of sections to areas.
	Routes []SpecTraceRoute
	// Extracts are the extract entries.
	Extracts []SpecTraceExtractEntry
	// Backlinks is the `codespecs-backlinks` index.
	Backlinks *YamlMap
	// Tests is the test mapping.
	Tests []SpecImpactTestMapping
	// Runs is the release's last recorded run.
	Runs []SpecTraceRun
	// Phase is the release's phase.
	Phase *int
}

// SpecTraceOf is the trace (Dart `specTrace`) of opts.Item or opts.Section
// over documents (by name): the sections whose heading change ids name the
// item (from a section: the section itself, its items being the change ids
// of its heading and of the headings below it), and over them
//
//   - the areas Routes routes them to (a route at or below a section),
//   - the areas of the Extracts at or below them,
//   - the declarations of Backlinks (`codespecs-backlinks`) citing them — a
//     token naming a section id at or below one, or an extract entry's,
//   - the Tests mapped to them (by path or section id, as the impact set
//     reads the test map),
//
// and the trace strip: `specified` (a section names it), `codeSpecs` (an
// extract entry), `test` (a mapped test), `implemented` (code cites it),
// `verified` (every mapped test passed in Runs, the release's last recorded
// run; for a category F item of ChangeItems, red-green evidence — a `base`
// run failed and a `release` run passed). A column whose input is nil is
// `notAvailable`; Phase (the release's phase) makes the columns of later
// phases `notApplicable`: before 4 `codeSpecs`, before 5 `test`, before 6
// `implemented` and `verified`. Giving both or neither of Item and Section is
// an error.
func SpecTraceOf(documents map[string]*SpecDocument, opts SpecTraceOptions) (*SpecTrace, error) {
	item, section := opts.Item, opts.Section
	if (item == nil) == (section == nil) {
		return nil, errors.New("give either item or section")
	}
	sections := []SpecTraceSection{}
	items := map[string]bool{}
	for _, name := range rviewSortedNames(documents) {
		doc := documents[name]
		paths := doc.ChangesPaths()
		sort.SliceStable(paths, func(i, j int) bool { return rviewByOrder(paths[i], paths[j]) < 0 })
		if item != nil {
			for _, p := range paths {
				ids, _ := doc.Changes(p)
				found := false
				for _, id := range ids {
					if id == *item {
						found = true
					}
				}
				if !found {
					continue
				}
				sections = append(sections, rviewSection(doc, name, p, ids))
				items[*item] = true
			}
		} else {
			below := false
			for _, p := range paths {
				if rviewAtOrBelow(p, *section) {
					below = true
				}
			}
			if doc.HasValuesUnder(*section) || below {
				own, _ := doc.Changes(*section)
				if own == nil {
					own = []string{}
				}
				sections = append(sections, rviewSection(doc, name, *section, own))
				for _, p := range paths {
					if rviewAtOrBelow(p, *section) {
						ids, _ := doc.Changes(p)
						for _, id := range ids {
							items[id] = true
						}
					}
				}
			}
		}
	}
	reached := func(p string) bool {
		for _, s := range sections {
			if rviewAtOrBelow(p, s.Path) {
				return true
			}
		}
		return false
	}

	// The ids at or below the sections: their own, their items', extracts'.
	ids := map[string]bool{}
	for _, s := range sections {
		ids[s.SectionID] = true
	}
	for _, s := range sections {
		for _, it := range rviewItems(documents[s.Document]) {
			if rviewAtOrBelow(it.path, s.Path) {
				ids[it.id] = true
			}
		}
	}
	var entries []SpecTraceExtractEntry
	if opts.Extracts != nil {
		entries = []SpecTraceExtractEntry{}
		for _, e := range opts.Extracts {
			if reached(e.Path) {
				entries = append(entries, e)
			}
		}
		for _, e := range entries {
			ids[e.SectionID] = true
		}
	}

	var areas []SpecTraceRoute
	if opts.Routes != nil {
		seen := map[string]bool{}
		areas = []SpecTraceRoute{}
		for _, r := range opts.Routes {
			if !reached(r.Path) {
				continue
			}
			key := r.Area + " " + r.IrDocument
			if seen[key] {
				continue
			}
			seen[key] = true
			areas = append(areas, r)
		}
		sort.SliceStable(areas, func(i, j int) bool { return lessUTF16(areas[i].Area, areas[j].Area) })
	}
	var extractAreas []string
	if entries != nil {
		set := map[string]bool{}
		for _, e := range entries {
			set[e.Area] = true
		}
		extractAreas = rviewSorted(set)
	}
	anyIn := func(l []string, also func(string) bool) bool {
		for _, s := range l {
			if ids[s] || (also != nil && also(s)) {
				return true
			}
		}
		return false
	}
	var code []string
	if opts.Backlinks != nil {
		code = []string{}
		for _, m := range TestMappingsOfBacklinks(opts.Backlinks) {
			if anyIn(m.Sections, nil) {
				code = append(code, m.Test)
			}
		}
	}
	var mapped []string
	if opts.Tests != nil {
		mapped = []string{}
		for _, t := range opts.Tests {
			if anyIn(t.Sections, reached) {
				mapped = append(mapped, t.Test)
			}
		}
	}

	yesNo := func(b bool) SpecTraceState {
		if b {
			return SpecTraceStateYes
		}
		return SpecTraceStateNo
	}
	phase := opts.Phase
	gated := func(from int, given bool, holds bool) SpecTraceState {
		if phase != nil && *phase < from {
			return SpecTraceStateNotApplicable
		}
		if !given {
			return SpecTraceStateNotAvailable
		}
		return yesNo(holds)
	}

	var changeItem *SpecChangeItem
	if item != nil {
		if own, ok := ParseChangeItem(*item); ok && own.Version == "" {
			for k := range opts.ChangeItems {
				if opts.ChangeItems[k].ID == own.ID {
					changeItem = &opts.ChangeItems[k]
					break
				}
			}
		}
	}
	defect := changeItem != nil && changeItem.Category != nil && *changeItem.Category == "fDefect"
	redGreen := false
	if defect {
		var evidence []SpecEvidenceRun
		if changeItem.Defect != nil {
			evidence = changeItem.Defect.Evidence
		}
		has := func(side, result string) bool {
			for _, e := range evidence {
				if e.Side != nil && *e.Side == side && e.Result != nil && *e.Result == result {
					return true
				}
			}
			return false
		}
		redGreen = has("base", "fail") && has("release", "pass")
	}
	verified := func() SpecTraceState {
		if phase != nil && *phase < 6 {
			return SpecTraceStateNotApplicable
		}
		if redGreen {
			return SpecTraceStateYes
		}
		if opts.Runs == nil || mapped == nil {
			if defect {
				return SpecTraceStateNo
			}
			return SpecTraceStateNotAvailable
		}
		if len(mapped) == 0 {
			return SpecTraceStateNo
		}
		result := map[string]string{}
		for _, r := range opts.Runs {
			result[r.Test] = r.Result
		}
		for _, t := range mapped {
			if result[t] != "pass" {
				return SpecTraceStateNo
			}
		}
		return SpecTraceStateYes
	}

	return &SpecTrace{
		Item:         item,
		Section:      section,
		Sections:     sections,
		Items:        rviewSorted(items),
		Areas:        areas,
		ExtractAreas: extractAreas,
		Code:         code,
		Tests:        mapped,
		Strip: map[string]SpecTraceState{
			"specified":   yesNo(len(sections) > 0),
			"codeSpecs":   gated(4, entries != nil, len(entries) > 0),
			"test":        gated(5, mapped != nil, len(mapped) > 0),
			"implemented": gated(6, code != nil, len(code) > 0),
			"verified":    verified(),
		},
	}, nil
}

func rviewSection(doc *SpecDocument, name, path string, ids []string) SpecTraceSection {
	sectionID := path[strings.LastIndex(path, "/")+1:]
	if rviewItemTail.MatchString(path) {
		sectionID = SpecItemIDOf(doc, path)
	}
	var headline *string
	if h, ok := doc.Headline(path); ok {
		headline = &h
	}
	cp := append([]string{}, ids...)
	return SpecTraceSection{Document: name, Path: path, SectionID: sectionID, Headline: headline, ChangeItems: cp}
}
