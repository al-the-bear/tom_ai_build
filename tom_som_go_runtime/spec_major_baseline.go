package somruntime

// spec_major_baseline.go — the history reset at a major
// (`tom_specs_release_cycles.md` §RCY-MAJ) and the clarification merge that
// follows it (`tom_specs_release_cycles.md` §RCY-DEF-MRG).
//
//   - MajorBaseline writes the **baseline entry** into each document's
//     revision history (`RVENT`) — the release the major starts from, its
//     tag, the previous major's delivery record — and **drops the previous
//     major's revision entries**, each only after its revision (`changeId`, a
//     commit) is confirmed reachable at the previous major's tag. It never
//     writes change marks: the reset is not a change of the release.
//   - ClarificationWorklist lists, per item that holds clarifications (a
//     criterion or example with an `origin`), the item's main text, each
//     clarification with its mapped tests, and the clarifications that
//     overlap; CheckClarifications checks the documents after the merge
//     against it.
//
// All three are pure: the git check is the caller's (MajorBaseline's
// `Reachable`), and so are reading and writing the files
// (`tomspecs :spec-major-baseline`).

import (
	"regexp"
	"sort"
	"strconv"
	"strings"
)

// BaselineEntryStem is the stem of a baseline entry's section id:
// `RVENT-REVS-BASELINE-<major>`.
const BaselineEntryStem = "RVENT-REVS-BASELINE-"

// BaselineEntryID is the section id of the baseline entry of major.
func BaselineEntryID(major int) string { return BaselineEntryStem + strconv.Itoa(major) }

// SpecMajorBaselineRefusalCode is why MajorBaseline refuses.
type SpecMajorBaselineRefusalCode string

const (
	// SpecMajorBaselineRefusalReleaseReleased: the new major's release is
	// released already: its history is final.
	SpecMajorBaselineRefusalReleaseReleased SpecMajorBaselineRefusalCode = "releaseReleased"
	// SpecMajorBaselineRefusalNotMajor: the new release is not of kind `major`.
	SpecMajorBaselineRefusalNotMajor SpecMajorBaselineRefusalCode = "notMajor"
	// SpecMajorBaselineRefusalPreviousNotReleased: the previous major's last
	// release is not released.
	SpecMajorBaselineRefusalPreviousNotReleased SpecMajorBaselineRefusalCode = "previousNotReleased"
	// SpecMajorBaselineRefusalPreviousNoTag: the previous major's last release
	// has no tag.
	SpecMajorBaselineRefusalPreviousNoTag SpecMajorBaselineRefusalCode = "previousNoTag"
	// SpecMajorBaselineRefusalUnreachableRevision: a revision entry to be
	// dropped is not reachable at the previous major's tag (or names no
	// revision): the whole write is refused.
	SpecMajorBaselineRefusalUnreachableRevision SpecMajorBaselineRefusalCode = "unreachableRevision"
)

// SpecMajorBaselineRefusal is a refused baseline: nothing is written.
type SpecMajorBaselineRefusal struct {
	Code    SpecMajorBaselineRefusalCode
	Message string
	// Concerns is what it concerns, when one thing: a version; nil: none.
	Concerns *string
	// Entries are, with `unreachableRevision`, every entry not reachable.
	Entries []SpecDroppedRevision
}

func (e *SpecMajorBaselineRefusal) Error() string { return string(e.Code) + ": " + e.Message }

// ToJSON is the canonical JSON form.
func (e *SpecMajorBaselineRefusal) ToJSON() *YamlMap {
	entries := make([]interface{}, len(e.Entries))
	for i, x := range e.Entries {
		entries[i] = x.ToJSON()
	}
	return isetObj("code", string(e.Code), "concerns", isetOptStr(e.Concerns), "message", e.Message,
		"entries", entries)
}

// SpecDroppedRevision is a revision entry the baseline drops.
type SpecDroppedRevision struct {
	// Document is the document's name (its file name).
	Document string
	// Path and ID are the entry's path and section id.
	Path, ID string
	// Version, Date and ChangeID are its values as written; nil: none.
	Version, Date, ChangeID *string
	// Reachable is whether its revision is reachable at the previous major's
	// tag.
	Reachable bool
}

// ToJSON is the canonical JSON form.
func (d SpecDroppedRevision) ToJSON() *YamlMap {
	return isetObj("document", d.Document, "path", d.Path, "id", d.ID, "version", isetOptStr(d.Version),
		"date", isetOptStr(d.Date), "changeId", isetOptStr(d.ChangeID), "reachable", d.Reachable)
}

// SpecBaselineStatus is what MajorBaseline does to one document.
type SpecBaselineStatus string

const (
	// SpecBaselineStatusWritten: the baseline entry written, the previous
	// entries dropped.
	SpecBaselineStatusWritten SpecBaselineStatus = "written"
	// SpecBaselineStatusUnchanged: the document has the baseline entry of this
	// major already.
	SpecBaselineStatusUnchanged SpecBaselineStatus = "unchanged"
	// SpecBaselineStatusNoRevisionHistory: the document's root has no revision
	// history.
	SpecBaselineStatusNoRevisionHistory SpecBaselineStatus = "noRevisionHistory"
)

// SpecBaselineDocument is the baseline of one document.
type SpecBaselineDocument struct {
	Name   string
	Status SpecBaselineStatus
	// List is the revision list's path; nil without one.
	List *string
	// Entry is the baseline entry's path after the write (or as found); nil
	// without.
	Entry *string
	// Author is the entry's author; nil: none.
	Author *string
	// Dropped are the entries dropped.
	Dropped []SpecDroppedRevision
}

// ToJSON is the canonical JSON form.
func (d SpecBaselineDocument) ToJSON() *YamlMap {
	dropped := make([]interface{}, len(d.Dropped))
	for i, x := range d.Dropped {
		dropped[i] = x.ToJSON()
	}
	return isetObj("name", d.Name, "status", string(d.Status), "list", isetOptStr(d.List),
		"entry", isetOptStr(d.Entry), "author", isetOptStr(d.Author), "dropped", dropped)
}

// SpecMajorBaseline is what MajorBaseline answers.
type SpecMajorBaseline struct {
	// Major is the new major.
	Major int
	// Release is the new release's version, Previous the previous major's
	// last release's.
	Release, Previous string
	// Tag is the previous major's tag.
	Tag string
	// DeliveryRecord is the reference to the previous major's delivery record.
	DeliveryRecord string
	// EntryID, Version, Date, Summary and ChangeID are the baseline entry's.
	EntryID, Version, Date, Summary, ChangeID string
	// Documents per document, in name order.
	Documents []SpecBaselineDocument
	// Written are the documents written, by name (only those with status
	// `written`).
	Written map[string]*SpecDocument
}

// DroppedCount is the entries dropped, over every document.
func (b *SpecMajorBaseline) DroppedCount() int {
	n := 0
	for _, d := range b.Documents {
		n += len(d.Dropped)
	}
	return n
}

// ToJSON is the canonical JSON form (the documents' values are not part of
// it).
func (b *SpecMajorBaseline) ToJSON() *YamlMap {
	docs := make([]interface{}, len(b.Documents))
	for i, d := range b.Documents {
		docs[i] = d.ToJSON()
	}
	return isetObj("major", b.Major, "release", b.Release, "previous", b.Previous, "tag", b.Tag,
		"deliveryRecord", b.DeliveryRecord,
		"entry", isetObj("id", b.EntryID, "version", b.Version, "date", b.Date, "summary", b.Summary,
			"changeId", b.ChangeID),
		"documents", docs)
}

var mblMajorPattern = regexp.MustCompile(`^\s*(\d+)`)

// ReleaseMajorOf is the major of version (its first number); false when it
// has none.
func ReleaseMajorOf(version *string) (int, bool) {
	v := ""
	if version != nil {
		v = *version
	}
	m := mblMajorPattern.FindStringSubmatch(v)
	if m == nil {
		return 0, false
	}
	n, err := strconv.Atoi(m[1])
	if err != nil {
		return 0, false
	}
	return n, true
}

// RevisionListPath is the path of the revision list (`RVENT` entries) of
// doc's root; false when the root has none.
func RevisionListPath(model *SpecModel, doc *SpecDocument) (string, bool) {
	root := mblRootOf(model, doc)
	if root == nil {
		return "", false
	}
	refl := NewSpecReflection(model)
	for _, p := range SpecSectionPositions(refl, root.Type) {
		if !p.IsMember || p.Member == nil || p.Member.Kind != SpecFieldKindList {
			continue
		}
		if strings.Contains(p.Path, "-*") {
			continue
		}
		if c := refl.ClassNamed(p.Member.ElementType); c == nil || c.SectionID != "RVENT" {
			continue
		}
		return p.Path, true
	}
	return "", false
}

// mblHeaderPath is the path of the document header (`DOCHD`) of root.
func mblHeaderPath(model *SpecModel, root *SpecRoot) (string, bool) {
	refl := NewSpecReflection(model)
	for _, p := range SpecSectionPositions(refl, root.Type) {
		if p.IsMember || strings.Contains(p.Path, "-*") {
			continue
		}
		if c := refl.ClassNamed(p.ClassName); c != nil && c.SectionID == "DOCHD" {
			return p.Path, true
		}
	}
	return "", false
}

func mblRootOf(model *SpecModel, doc *SpecDocument) *SpecRoot {
	r, err := doc.RootToExport(model, "")
	if err != nil {
		return nil
	}
	return r
}

var mblNumbered = regexp.MustCompile(`^(.*)-(\d+)$`)

// SpecItemIDOf is the id a list item is identified by: its stored id, else
// the positional id its list's pattern gives (`<stem>-LST-<n>` →
// `<stem>-<n>`).
func SpecItemIDOf(doc *SpecDocument, itemPath string) string {
	if stored, ok := doc.ItemSectionID(itemPath); ok {
		return stored
	}
	last := itemPath[strings.LastIndex(itemPath, "/")+1:]
	m := mblNumbered.FindStringSubmatch(last)
	if m == nil {
		return last
	}
	list := m[1]
	pattern := ""
	if strings.HasSuffix(list, "-LST") {
		pattern = list[:len(list)-3] + "xxx"
	}
	n, _ := strconv.Atoi(m[2])
	return EffectiveListItemSectionID("", false, pattern, n, list)
}

// SpecMajorBaselineInput are the inputs of MajorBaseline.
type SpecMajorBaselineInput struct {
	// Documents by name, the release document included.
	Documents map[string]*SpecDocument
	// Release is the major release; Previous the last release of the
	// previous major.
	Release, Previous SpecReleasePart
	// Reachable confirms a revision at the previous major's tag (the git
	// check, the caller's).
	Reachable func(revision string) bool
	// DeliveryRecord is the reference to the previous major's delivery record.
	DeliveryRecord string
	// Date of the baseline entry.
	Date string
	// Author of the baseline entry; nil (or blank): the newest dropped
	// entry's, else `release_master`.
	Author *string
}

type mblPlan struct {
	list    string
	hasList bool
	dropped []SpecDroppedRevision
	done    bool
}

func mblDeref(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}

// MajorBaseline is the baseline the major release starts with
// (`tom_specs_release_cycles.md` §RCY-MAJ) over the documents, the previous
// release being the last release of the previous major:
//
//  1. refused (nothing written) when the release is released or not of kind
//     `major`, or the previous is not released or has no tag;
//  2. each document whose revision list holds the baseline entry of this
//     major already is left as it is (`unchanged`); one whose root has no
//     revision list is `noRevisionHistory`;
//  3. every other document's revision entries are dropped — each only when
//     its `changeId` names a revision Reachable confirms at the tag; one that
//     does not (or names none) refuses the whole baseline
//     (`unreachableRevision`, every such entry listed);
//  4. the baseline entry is written as the list's only entry: section id
//     `RVENT-REVS-BASELINE-<major>`, the release's version, the date, the
//     author, a summary naming the release the major starts from, its tag
//     and the delivery record, and the tag as its change; the lists are
//     numbered positionally and the header's derived values follow the new
//     entry. No change mark is written.
//
// A refusal is a *SpecMajorBaselineRefusal.
func MajorBaseline(model *SpecModel, in SpecMajorBaselineInput) (*SpecMajorBaseline, error) {
	version := mblDeref(in.Release.Version)
	strp := func(s string) *string { return &s }
	if in.Release.Status != nil && *in.Release.Status == "released" {
		return nil, &SpecMajorBaselineRefusal{Code: SpecMajorBaselineRefusalReleaseReleased,
			Message: "the release " + version + " is released; its history is final", Concerns: strp(version),
			Entries: []SpecDroppedRevision{}}
	}
	major, hasMajor := ReleaseMajorOf(&version)
	if in.Release.Kind == nil || *in.Release.Kind != "major" || !hasMajor {
		kind := "(none)"
		if in.Release.Kind != nil {
			kind = *in.Release.Kind
		}
		return nil, &SpecMajorBaselineRefusal{Code: SpecMajorBaselineRefusalNotMajor,
			Message:  "the release " + version + " is of kind " + kind + ", not major: only a major starts clean",
			Concerns: strp(version), Entries: []SpecDroppedRevision{}}
	}
	prev := mblDeref(in.Previous.Version)
	if in.Previous.Status == nil || *in.Previous.Status != "released" {
		status := "without a status"
		if in.Previous.Status != nil {
			status = *in.Previous.Status
		}
		return nil, &SpecMajorBaselineRefusal{Code: SpecMajorBaselineRefusalPreviousNotReleased,
			Message: "the previous release " + prev + " is " + status + ", not released", Concerns: strp(prev),
			Entries: []SpecDroppedRevision{}}
	}
	tag := strings.TrimSpace(mblDeref(in.Previous.Tag))
	if tag == "" {
		return nil, &SpecMajorBaselineRefusal{Code: SpecMajorBaselineRefusalPreviousNoTag,
			Message:  "the previous release " + prev + " has no tag: the dropped entries are confirmed at it",
			Concerns: strp(prev), Entries: []SpecDroppedRevision{}}
	}

	entryID := BaselineEntryID(major)
	previousMajor := "?"
	if pm, ok := ReleaseMajorOf(&prev); ok {
		previousMajor = strconv.Itoa(pm)
	}
	summary := "Baseline of major " + strconv.Itoa(major) + ": it starts from " + prev + " (tag " + tag +
		"). The delivery record of major " + previousMajor + ": " + in.DeliveryRecord +
		". The revision entries of major " + previousMajor + " are kept in git at " + tag + "."

	// What each document holds, and what would be dropped.
	plans := map[string]mblPlan{}
	names := make([]string, 0, len(in.Documents))
	for n := range in.Documents {
		names = append(names, n)
	}
	sort.Slice(names, func(i, j int) bool { return lessUTF16(names[i], names[j]) })
	unreachable := []SpecDroppedRevision{}
	reached := map[string]bool{}
	for _, name := range names {
		doc := in.Documents[name]
		list, ok := RevisionListPath(model, doc)
		if !ok {
			plans[name] = mblPlan{}
			continue
		}
		items := doc.ListItems(list)
		done := false
		for _, i := range items {
			if SpecItemIDOf(doc, i) == entryID {
				done = true
			}
		}
		if done {
			plans[name] = mblPlan{list: list, hasList: true, done: true}
			continue
		}
		dropped := []SpecDroppedRevision{}
		for _, item := range items {
			field := func(f string) *string {
				v, ok := doc.FormField(item+"/content", f)
				if !ok || v == "" {
					return nil
				}
				return &v
			}
			change := field("changeId")
			if change != nil {
				t := strings.TrimSpace(*change)
				change = &t
			}
			reach := false
			if change != nil && *change != "" {
				r, seen := reached[*change]
				if !seen {
					r = in.Reachable(*change)
					reached[*change] = r
				}
				reach = r
			}
			d := SpecDroppedRevision{Document: name, Path: item, ID: SpecItemIDOf(doc, item),
				Version: field("version"), Date: field("date"), ChangeID: change, Reachable: reach}
			dropped = append(dropped, d)
			if !reach {
				unreachable = append(unreachable, d)
			}
		}
		plans[name] = mblPlan{list: list, hasList: true, dropped: dropped}
	}
	if len(unreachable) > 0 {
		verb := "ies are"
		if len(unreachable) == 1 {
			verb = "y is"
		}
		parts := make([]string, len(unreachable))
		for i, u := range unreachable {
			c := "no revision"
			if u.ChangeID != nil {
				c = *u.ChangeID
			}
			parts[i] = u.Document + " " + u.ID + " (" + c + ")"
		}
		return nil, &SpecMajorBaselineRefusal{Code: SpecMajorBaselineRefusalUnreachableRevision,
			Message: strconv.Itoa(len(unreachable)) + " revision entr" + verb + " not reachable at " + tag +
				": " + strings.Join(parts, ", "),
			Concerns: strp(tag), Entries: unreachable}
	}

	// The write, on copies.
	results := []SpecBaselineDocument{}
	written := map[string]*SpecDocument{}
	for _, name := range names {
		plan := plans[name]
		doc := in.Documents[name]
		if !plan.hasList {
			results = append(results, SpecBaselineDocument{Name: name, Status: SpecBaselineStatusNoRevisionHistory,
				Dropped: []SpecDroppedRevision{}})
			continue
		}
		if plan.done {
			var entry string
			for _, i := range doc.ListItems(plan.list) {
				if SpecItemIDOf(doc, i) == entryID {
					entry = i
					break
				}
			}
			var author *string
			if a, ok := doc.FormField(entry+"/content", "author"); ok {
				author = &a
			}
			results = append(results, SpecBaselineDocument{Name: name, Status: SpecBaselineStatusUnchanged,
				List: strp(plan.list), Entry: strp(entry), Author: author, Dropped: []SpecDroppedRevision{}})
			continue
		}
		cp := chgCopyOf(doc)
		newest := ""
		if len(plan.dropped) > 0 {
			newest, _ = cp.FormField(plan.dropped[len(plan.dropped)-1].Path+"/content", "author")
		}
		by := "release_master"
		if strings.TrimSpace(mblDeref(in.Author)) != "" {
			by = strings.TrimSpace(*in.Author)
		} else if strings.TrimSpace(newest) != "" {
			by = strings.TrimSpace(newest)
		}
		for _, d := range plan.dropped {
			cp.RemoveListItem(d.Path)
		}
		entry, err := cp.AddListItemWithSectionID(plan.list, entryID)
		if err != nil {
			return nil, err
		}
		for _, fv := range [][2]string{{"version", version}, {"date", in.Date}, {"author", by},
			{"summary", summary}, {"changeId", tag}} {
			cp.SetFormField(entry+"/content", fv[0], fv[1])
		}
		entry = specRenamedPath(specRenumberLists(model, cp, nil), entry)
		if root := mblRootOf(model, cp); root != nil {
			if header, ok := mblHeaderPath(model, root); ok {
				DeriveFields(model, cp, SpecDeriveOptions{Marked: false, Scope: []string{header}})
			}
		}
		written[name] = cp
		results = append(results, SpecBaselineDocument{Name: name, Status: SpecBaselineStatusWritten,
			List: strp(plan.list), Entry: strp(entry), Author: strp(by), Dropped: plan.dropped})
	}
	return &SpecMajorBaseline{Major: major, Release: version, Previous: prev, Tag: tag,
		DeliveryRecord: in.DeliveryRecord, EntryID: entryID, Version: version, Date: in.Date,
		Summary: summary, ChangeID: tag, Documents: results, Written: written}, nil
}

// ---------------------------------------------------------------------------
// The clarification merge
// ---------------------------------------------------------------------------

// ClarificationWorklistFormat is the `format` of a clarification worklist's
// data.
const ClarificationWorklistFormat = "clarification-worklist"

// ClarificationWorklistFormatVersion is its `formatVersion`.
const ClarificationWorklistFormatVersion = 1

// SpecClarification is one clarification: a criterion or example with an
// `origin`.
type SpecClarification struct {
	// Path and SectionID are its path and section id.
	Path, SectionID string
	// Kind is what it is: `criterion`, `example`, else its list's stem.
	Kind string
	// Origin is its origin, `<version>:CHI-ITEM-<n>`.
	Origin string
	// Fields are its form's values, by field (origin included), in field
	// name order (string values).
	Fields *YamlMap
	// Tests are the tests mapped to it.
	Tests []string
}

// ToJSON is the canonical JSON form, as the worklist holds it.
func (c SpecClarification) ToJSON() *YamlMap {
	return isetObj("sectionId", c.SectionID, "path", c.Path, "kind", c.Kind, "origin", c.Origin,
		"fields", c.Fields, "tests", isetStrs(c.Tests), "decision", "fold", "reason", "")
}

// SpecClarificationItem is an item that holds clarifications.
type SpecClarificationItem struct {
	// Document is the document's name.
	Document string
	// Path and SectionID are the item's (the root's segment for a facet
	// directly under the root).
	Path, SectionID string
	// Headline is its headline; nil: none.
	Headline *string
	// MainText is its main text: its own form's values, or `content` for a
	// text (string values).
	MainText *YamlMap
	// Clarifications in document order.
	Clarifications []SpecClarification
	// Overlaps are the clarifications that overlap (same item, same `when`),
	// by section id; each group has two or more.
	Overlaps [][]string
}

// ToJSON is the canonical JSON form.
func (it SpecClarificationItem) ToJSON() *YamlMap {
	cs := make([]interface{}, len(it.Clarifications))
	for i, c := range it.Clarifications {
		cs[i] = c.ToJSON()
	}
	ov := make([]interface{}, len(it.Overlaps))
	for i, g := range it.Overlaps {
		ov[i] = isetStrs(g)
	}
	return isetObj("document", it.Document, "path", it.Path, "sectionId", it.SectionID,
		"headline", isetOptStr(it.Headline), "mainText", it.MainText, "clarifications", cs, "overlaps", ov)
}

// SpecClarificationWorklist is the worklist of the clarification merge.
type SpecClarificationWorklist struct {
	// ChangeItem of the major the merge is written under; nil: not named.
	ChangeItem *string
	// Items by document then document order.
	Items []SpecClarificationItem
}

// ClarificationCount is the clarifications over every item.
func (w *SpecClarificationWorklist) ClarificationCount() int {
	n := 0
	for _, i := range w.Items {
		n += len(i.Clarifications)
	}
	return n
}

// ToJSON is the canonical JSON form: the worklist's data.
func (w *SpecClarificationWorklist) ToJSON() *YamlMap {
	items := make([]interface{}, len(w.Items))
	for i, it := range w.Items {
		items[i] = it.ToJSON()
	}
	return isetObj("format", ClarificationWorklistFormat, "formatVersion", ClarificationWorklistFormatVersion,
		"changeItem", isetOptStr(w.ChangeItem), "items", items)
}

// TestMappingsOfBacklinks is the test mapping a back-link index
// (`codespecs-backlinks`) gives: one mapping per declaration citing section
// ids, named `<package>/<file>#<name>`, its sections its `@DocSpec` tokens
// and the tokens it cites.
func TestMappingsOfBacklinks(backlinks *YamlMap) []SpecImpactTestMapping {
	out := []SpecImpactTestMapping{}
	if backlinks == nil {
		return out
	}
	decls, _ := backlinks.GetOr("declarations").([]interface{})
	for _, raw := range decls {
		d, ok := raw.(*YamlMap)
		if !ok {
			continue
		}
		sections := []string{}
		ds, _ := d.GetOr("docSpec").([]interface{})
		for _, r := range ds {
			if m, ok := r.(*YamlMap); ok {
				if t, ok := m.GetOr("token").(string); ok {
					sections = append(sections, t)
				}
			}
		}
		ts, _ := d.GetOr("tokens").([]interface{})
		for _, t := range ts {
			if s, ok := t.(string); ok && !isetContains(sections, s) {
				sections = append(sections, s)
			}
		}
		if len(sections) == 0 {
			continue
		}
		out = append(out, SpecImpactTestMapping{
			Test:     mblOr(d.GetOr("package")) + "/" + mblOr(d.GetOr("file")) + "#" + mblOr(d.GetOr("name")),
			Sections: sections,
		})
	}
	return out
}

// mblOr is v as Dart interpolates `${v ?? ”}`.
func mblOr(v interface{}) string {
	if v == nil {
		return ""
	}
	return isetDart(v)
}

func mblMaps(t SpecImpactTestMapping, path, sectionID string) bool {
	for _, s := range t.Sections {
		if s == sectionID || s == path || strings.HasPrefix(s, path+"/") {
			return true
		}
	}
	return false
}

var mblListItemSegment = regexp.MustCompile(`-LST-\d+$`)
var mblNumberedEnd = regexp.MustCompile(`-\d+$`)

// mblOwnerOf is the item a clarification at itemPath belongs to: the
// nearest list item above its list, else the root.
func mblOwnerOf(itemPath string) string {
	segments := strings.Split(itemPath, "/")
	for i := len(segments) - 2; i > 0; i-- {
		if mblListItemSegment.MatchString(segments[i]) {
			return strings.Join(segments[:i+1], "/")
		}
	}
	return segments[0]
}

func mblFormOf(doc *SpecDocument, formPath string) *YamlMap {
	out := NewYamlMap()
	names := doc.FormFieldNames(formPath)
	sort.Slice(names, func(i, j int) bool { return lessUTF16(names[i], names[j]) })
	for _, f := range names {
		if v, ok := doc.FormField(formPath, f); ok && v != "" {
			out.Set(f, v)
		}
	}
	return out
}

func mblMainTextOf(doc *SpecDocument, item string) *YamlMap {
	form := mblFormOf(doc, item+"/content")
	if form.Len() > 0 {
		return form
	}
	out := NewYamlMap()
	if text, _ := doc.Content(item + "/content"); text != "" {
		out.Set("content", text)
	}
	return out
}

func mblKindOf(clarificationPath string) string {
	last := clarificationPath[strings.LastIndex(clarificationPath, "/")+1:]
	list := mblListItemSegment.ReplaceAllString(last, "")
	stem := strings.Split(list, "-")[0]
	switch stem {
	case "FACRIT", "ACCRI":
		return "criterion"
	case "FAEXM", "RULEX":
		return "example"
	}
	return stem
}

// mblByDocumentOrder compares paths segment by segment, a list item's number
// numerically, so `X-LST-10` follows `X-LST-9`.
func mblByDocumentOrder(a, b string) int {
	x, y := strings.Split(a, "/"), strings.Split(b, "/")
	for i := 0; i < len(x) && i < len(y); i++ {
		if x[i] == y[i] {
			continue
		}
		mx, my := mblNumbered.FindStringSubmatch(x[i]), mblNumbered.FindStringSubmatch(y[i])
		if mx != nil && my != nil && mx[1] == my[1] {
			return mblCompareDigits(mx[2], my[2])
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

// mblCompareDigits compares two digit strings numerically.
func mblCompareDigits(a, b string) int {
	a, b = strings.TrimLeft(a, "0"), strings.TrimLeft(b, "0")
	return relCompareNumbers(a, b)
}

func mblSortByDocumentOrder(paths []string) {
	sort.SliceStable(paths, func(i, j int) bool { return mblByDocumentOrder(paths[i], paths[j]) < 0 })
}

// mblClarificationsOf is every clarification of doc, by the item it belongs
// to (in first-seen order), in document order: a list item whose form holds
// a non-empty `origin`.
func mblClarificationsOf(doc *SpecDocument, tests []SpecImpactTestMapping) ([]string, map[string][]SpecClarification) {
	owners := []string{}
	out := map[string][]SpecClarification{}
	forms := doc.FormPaths()
	mblSortByDocumentOrder(forms)
	for _, form := range forms {
		if !strings.HasSuffix(form, "/content") {
			continue
		}
		o, _ := doc.FormField(form, "origin")
		origin := strings.TrimSpace(o)
		if origin == "" {
			continue
		}
		item := form[:len(form)-len("/content")]
		if !mblNumberedEnd.MatchString(item) {
			continue
		}
		id := SpecItemIDOf(doc, item)
		mapped := []string{}
		for _, t := range tests {
			if mblMaps(t, item, id) {
				mapped = append(mapped, t.Test)
			}
		}
		owner := mblOwnerOf(item)
		if _, ok := out[owner]; !ok {
			owners = append(owners, owner)
		}
		out[owner] = append(out[owner], SpecClarification{Path: item, SectionID: id, Kind: mblKindOf(item),
			Origin: origin, Fields: mblFormOf(doc, form), Tests: mapped})
	}
	return owners, out
}

// ClarificationWorklist is the worklist of the clarification merge over the
// documents (by name): per item that holds clarifications, its path, section
// id, headline and main text, each clarification with its section id, kind,
// `origin`, values and the tests the mapping maps to it (by its section id
// or its path), and the clarifications that overlap: same item, same
// non-empty `when`. changeItem (nil: none) names the change item of the
// major the merge is written under (`tom_specs_release_cycles.md`
// §RCY-DEF-MRG).
func ClarificationWorklist(documents map[string]*SpecDocument, tests []SpecImpactTestMapping,
	changeItem *string) *SpecClarificationWorklist {
	items := []SpecClarificationItem{}
	names := make([]string, 0, len(documents))
	for n := range documents {
		names = append(names, n)
	}
	sort.Slice(names, func(i, j int) bool { return lessUTF16(names[i], names[j]) })
	for _, name := range names {
		doc := documents[name]
		owners, byItem := mblClarificationsOf(doc, tests)
		mblSortByDocumentOrder(owners)
		for _, owner := range owners {
			cs := byItem[owner]
			whens := []string{}
			byWhen := map[string][]string{}
			for _, c := range cs {
				w, _ := c.Fields.GetOr("when").(string)
				when := strings.TrimSpace(w)
				if when == "" {
					continue
				}
				if _, ok := byWhen[when]; !ok {
					whens = append(whens, when)
				}
				byWhen[when] = append(byWhen[when], c.SectionID)
			}
			overlaps := [][]string{}
			for _, w := range whens {
				if len(byWhen[w]) > 1 {
					overlaps = append(overlaps, byWhen[w])
				}
			}
			isRoot := !strings.Contains(owner, "/")
			it := SpecClarificationItem{Document: name, Path: owner, Clarifications: cs, Overlaps: overlaps}
			if isRoot {
				it.SectionID = owner
				it.MainText = NewYamlMap()
			} else {
				it.SectionID = SpecItemIDOf(doc, owner)
				it.MainText = mblMainTextOf(doc, owner)
			}
			if h, ok := doc.Headline(owner); ok {
				it.Headline = &h
			}
			items = append(items, it)
		}
	}
	return &SpecClarificationWorklist{ChangeItem: changeItem, Items: items}
}

// SpecClarificationFindingCode is what CheckClarifications finds.
type SpecClarificationFindingCode string

const (
	// SpecClarificationFindingTestUnmapped: a test the worklist maps to a
	// clarification is mapped to no existing section id any more.
	SpecClarificationFindingTestUnmapped SpecClarificationFindingCode = "clarificationTestUnmapped"
	// SpecClarificationFindingNotFolded: a clarification is neither folded,
	// combined into an overlapping one, nor listed as kept with a reason.
	SpecClarificationFindingNotFolded SpecClarificationFindingCode = "clarificationNotFolded"
)

// SpecClarificationFinding is one finding of CheckClarifications.
type SpecClarificationFinding struct {
	Code SpecClarificationFindingCode
	// Document and SectionID are the document and the clarification's
	// section id.
	Document, SectionID string
	// Test is the test, for `clarificationTestUnmapped`; nil otherwise.
	Test    *string
	Message string
}

// ToJSON is the canonical JSON form.
func (f SpecClarificationFinding) ToJSON() *YamlMap {
	return isetObj("code", string(f.Code), "document", f.Document, "sectionId", f.SectionID,
		"test", isetOptStr(f.Test), "message", f.Message)
}

// SpecClarificationOutcome is how one clarification of the worklist stands
// after the merge.
type SpecClarificationOutcome string

const (
	// SpecClarificationOutcomeFolded: its entry kept (section id and origin),
	// its item's main text rewritten.
	SpecClarificationOutcomeFolded SpecClarificationOutcome = "folded"
	// SpecClarificationOutcomeCombined: its entry gone into an overlapping
	// clarification that is kept.
	SpecClarificationOutcomeCombined SpecClarificationOutcome = "combined"
	// SpecClarificationOutcomeKept: listed as kept, with a reason.
	SpecClarificationOutcomeKept SpecClarificationOutcome = "kept"
	// SpecClarificationOutcomeNotFolded: none of these: a finding.
	SpecClarificationOutcomeNotFolded SpecClarificationOutcome = "notFolded"
)

// SpecClarificationOutcomeEntry is one clarification's outcome.
type SpecClarificationOutcomeEntry struct {
	Document, SectionID string
	Outcome             SpecClarificationOutcome
}

// SpecClarificationCheck is what CheckClarifications answers.
type SpecClarificationCheck struct {
	// Outcomes per clarification of the worklist.
	Outcomes []SpecClarificationOutcomeEntry
	// Findings; the merge passes without any.
	Findings []SpecClarificationFinding
}

// ToJSON is the canonical JSON form.
func (c *SpecClarificationCheck) ToJSON() *YamlMap {
	os := make([]interface{}, len(c.Outcomes))
	for i, o := range c.Outcomes {
		os[i] = isetObj("document", o.Document, "sectionId", o.SectionID, "outcome", string(o.Outcome))
	}
	fs := make([]interface{}, len(c.Findings))
	for i, f := range c.Findings {
		fs[i] = f.ToJSON()
	}
	return isetObj("clarifications", os, "findings", fs)
}

// mblItemsByID is every list item of doc by its section id (the first, in
// path order).
func mblItemsByID(doc *SpecDocument) map[string]string {
	out := map[string]string{}
	lists := doc.ListPaths()
	mblSortByDocumentOrder(lists)
	for _, list := range lists {
		for _, item := range doc.ListItems(list) {
			id := SpecItemIDOf(doc, item)
			if _, ok := out[id]; !ok {
				out[id] = item
			}
		}
	}
	return out
}

// CheckClarifications checks the documents after the clarification merge
// against the worklist (its data, as SpecClarificationWorklist.ToJSON wrote
// it and the author edited it), with tests the test mapping as it is now:
//
//   - every test the worklist maps to a clarification must still be mapped
//     to a section id (or path) the documents hold
//     (`clarificationTestUnmapped`);
//   - every clarification must be **folded** — its entry still there with
//     its origin, and its item's main text rewritten — **combined** — its
//     entry gone, an overlapping clarification of its group kept — or
//     **kept**, its `decision` `kept` with a `reason`
//     (`clarificationNotFolded` otherwise).
func CheckClarifications(documents map[string]*SpecDocument, worklist *YamlMap,
	tests []SpecImpactTestMapping) *SpecClarificationCheck {
	outcomes := []SpecClarificationOutcomeEntry{}
	findings := []SpecClarificationFinding{}
	index := map[string]map[string]string{}
	allIDs := map[string]bool{}
	allPaths := []string{}
	for name, doc := range documents {
		m := mblItemsByID(doc)
		index[name] = m
		for id, p := range m {
			allIDs[id] = true
			allPaths = append(allPaths, p)
		}
	}
	resolves := func(s string) bool {
		if allIDs[s] {
			return true
		}
		for _, p := range allPaths {
			if p == s || strings.HasPrefix(s, p+"/") {
				return true
			}
		}
		for _, d := range documents {
			if d.HasValuesUnder(s) {
				return true
			}
		}
		return false
	}

	var wItems []interface{}
	if worklist != nil {
		wItems, _ = worklist.GetOr("items").([]interface{})
	}
	for _, raw := range wItems {
		it, ok := raw.(*YamlMap)
		if !ok {
			continue
		}
		name := mblOr(it.GetOr("document"))
		doc := documents[name]
		ids := index[name]
		if ids == nil {
			ids = map[string]string{}
		}
		itemID := mblOr(it.GetOr("sectionId"))
		var itemPath string
		hasItemPath := true
		if strings.Contains(itemID, "-") {
			itemPath, hasItemPath = ids[itemID]
		} else {
			itemPath = itemID
		}
		before := map[string]string{}
		if mt, ok := it.GetOr("mainText").(*YamlMap); ok {
			for _, k := range mt.Keys() {
				before[k] = isetDart(mt.GetOr(k))
			}
		}
		rewritten := false
		if doc != nil && hasItemPath {
			after := NewYamlMap()
			if strings.Contains(itemPath, "/") {
				after = mblMainTextOf(doc, itemPath)
			}
			rewritten = after.Len() != len(before)
			for _, k := range after.Keys() {
				if b, ok := before[k]; !ok || b != after.GetOr(k).(string) {
					rewritten = true
				}
			}
		}
		groups := [][]string{}
		ov, _ := it.GetOr("overlaps").([]interface{})
		for _, g := range ov {
			if gl, ok := g.([]interface{}); ok {
				groups = append(groups, isetStrList(gl))
			}
		}
		present := func(id string) bool {
			p, ok := ids[id]
			if doc == nil || !ok {
				return false
			}
			o, _ := doc.FormField(p+"/content", "origin")
			return strings.TrimSpace(o) != ""
		}

		cs, _ := it.GetOr("clarifications").([]interface{})
		for _, rc := range cs {
			c, ok := rc.(*YamlMap)
			if !ok {
				continue
			}
			id := mblOr(c.GetOr("sectionId"))
			origin := strings.TrimSpace(mblOr(c.GetOr("origin")))
			decision := "fold"
			if d := c.GetOr("decision"); d != nil {
				decision = isetDart(d)
			}
			decision = strings.TrimSpace(decision)
			reason := strings.TrimSpace(mblOr(c.GetOr("reason")))

			// The tests mapped to it.
			ts, _ := c.GetOr("tests").([]interface{})
			for _, tv := range ts {
				t := isetDart(tv)
				var mapping *SpecImpactTestMapping
				for k := range tests {
					if tests[k].Test == t {
						mapping = &tests[k]
						break
					}
				}
				ok := false
				if mapping != nil {
					for _, s := range mapping.Sections {
						if resolves(s) {
							ok = true
							break
						}
					}
				}
				if !ok {
					msg := "the test " + t + " of " + id + " is mapped to nothing any more"
					if mapping != nil {
						msg = "the test " + t + " of " + id + " is mapped to " +
							strings.Join(mapping.Sections, ", ") + ", none of which the documents hold"
					}
					tt := t
					findings = append(findings, SpecClarificationFinding{SpecClarificationFindingTestUnmapped, name,
						id, &tt, msg})
				}
			}

			// Its outcome.
			var outcome SpecClarificationOutcome
			why := ""
			p, hasP := ids[id]
			switch {
			case decision == "kept":
				if reason == "" {
					outcome = SpecClarificationOutcomeNotFolded
					why = id + " is listed as kept without a reason"
				} else {
					outcome = SpecClarificationOutcomeKept
				}
			case doc != nil && hasP:
				n, _ := doc.FormField(p+"/content", "origin")
				now := strings.TrimSpace(n)
				if now != origin {
					outcome = SpecClarificationOutcomeNotFolded
					shown := now
					if now == "" {
						shown = "none"
					}
					why = id + " lost its origin " + origin + " (now " + shown + ")"
				} else if !rewritten {
					outcome = SpecClarificationOutcomeNotFolded
					why = "the main text of " + itemID + " is not rewritten around " + id +
						"; fold it, or list it as kept with a reason"
				} else {
					outcome = SpecClarificationOutcomeFolded
				}
			default:
				combined := false
				for _, g := range groups {
					if !isetContains(g, id) {
						continue
					}
					for _, x := range g {
						if present(x) {
							combined = true
						}
					}
				}
				if combined {
					outcome = SpecClarificationOutcomeCombined
				} else {
					outcome = SpecClarificationOutcomeNotFolded
					why = id + " is gone, and no overlapping clarification it was combined into is kept"
				}
			}
			outcomes = append(outcomes, SpecClarificationOutcomeEntry{name, id, outcome})
			if why != "" {
				findings = append(findings, SpecClarificationFinding{SpecClarificationFindingNotFolded, name, id,
					nil, why})
			}
		}
	}
	return &SpecClarificationCheck{Outcomes: outcomes, Findings: findings}
}
