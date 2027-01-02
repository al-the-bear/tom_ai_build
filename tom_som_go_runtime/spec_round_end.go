package somruntime

// spec_round_end.go — the end of a review round of a release
// (`tom_specs_release_cycles.md` §RCY-MRK-RND; the change report format,
// `tom_specs_change_report.md`): the round change report, then every release
// change mark removed.
//
// RoundEnd is pure: it takes the release document `PRM`, the release's
// documents as they were at the round start and as they are now (each a list
// of named documents; the files of one root are fragments), and answers the
// round's changes with their change items and attribution, the changed
// sections as they stood and stand, the report (a DocSpecs Markdown document
// `change-report/1.0` with its embedded YAML section) and the documents with
// their release change marks removed. Reading the documents at the round
// start (`git show`), validating the report and writing the files are the
// caller's (`tomspecs :spec-round-end`).

import (
	"errors"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"unicode"
)

// KChangeReportDocSpec is the DocSpecs schema of a change report
// (`<!-- docspec: … -->`).
const KChangeReportDocSpec = "change-report/1.0"

// KChangeReportPlanningDocSpec is the DocSpecs schema of a change report that
// lists the dependency update's planning writes (its section `PLANNING`):
// `change-report/1.2`. A report without planning writes declares
// KChangeReportDocSpec.
const KChangeReportPlanningDocSpec = "change-report/1.2"

// KChangeReportSchemaID is the `$id` of the JSON Schema of a change report's
// embedded section (1.1 adds the planning writes to 1.0).
const KChangeReportSchemaID = "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/" +
	"change-report/1.1/change-report.schema.json"

// KChangeReportMediaType is the media type of a change report's embedded
// section.
const KChangeReportMediaType = "application/vnd.tom.tomspecs.change-report+yaml"

// SpecRoundEndRefusalCode is why a round is not ended.
type SpecRoundEndRefusalCode string

const (
	// SpecRoundEndRefusalPrmInvalid: the release document holds no release.
	SpecRoundEndRefusalPrmInvalid SpecRoundEndRefusalCode = "prmInvalid"
	// SpecRoundEndRefusalNotInWork: the release is not in work.
	SpecRoundEndRefusalNotInWork SpecRoundEndRefusalCode = "notInWork"
	// SpecRoundEndRefusalFromDocuments: the documents at the round start do
	// not form a document set.
	SpecRoundEndRefusalFromDocuments SpecRoundEndRefusalCode = "fromDocuments"
	// SpecRoundEndRefusalToDocuments: the documents as they are now do not
	// form a document set.
	SpecRoundEndRefusalToDocuments SpecRoundEndRefusalCode = "toDocuments"
)

// SpecRoundEndRefusalCodes lists every SpecRoundEndRefusalCode, in
// declaration order.
func SpecRoundEndRefusalCodes() []SpecRoundEndRefusalCode {
	return []SpecRoundEndRefusalCode{SpecRoundEndRefusalPrmInvalid, SpecRoundEndRefusalNotInWork,
		SpecRoundEndRefusalFromDocuments, SpecRoundEndRefusalToDocuments}
}

// SpecRoundEndRefusal is a round RoundEnd does not end; nothing is answered.
type SpecRoundEndRefusal struct {
	Code SpecRoundEndRefusalCode
	// Concerns is what it concerns, when one thing (a release's label).
	Concerns *string
	// Set is the refusal of a document set, for fromDocuments and
	// toDocuments.
	Set *YamlMap
	// Message is what is wrong, in words.
	Message string
}

// Error implements the error interface.
func (r *SpecRoundEndRefusal) Error() string {
	return "SpecRoundEndRefusal(" + string(r.Code) + "): " + r.Message
}

// ToJSON is the canonical JSON form.
func (r *SpecRoundEndRefusal) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("code", string(r.Code))
	m.Set("concerns", vcmpOptStr(r.Concerns))
	if r.Set == nil {
		m.Set("set", nil)
	} else {
		m.Set("set", r.Set)
	}
	m.Set("message", r.Message)
	return m
}

// SpecRoundEndRelease is the release a round of prm ends in: read and in
// work. Refused (a *SpecRoundEndRefusal) `prmInvalid`, `notInWork`, in that
// order. The initial development ends its rounds too.
func SpecRoundEndRelease(model *SpecModel, prm *SpecDocument) (*SpecRelease, error) {
	release, err := SpecReleaseOfPrm(model, prm)
	if err != nil {
		var setErr *SpecDocumentSetError
		if !errors.As(err, &setErr) {
			return nil, err
		}
		release = nil
	}
	if release == nil {
		return nil, &SpecRoundEndRefusal{Code: SpecRoundEndRefusalPrmInvalid,
			Message: "the release document holds no release (PRM)"}
	}
	status := release.Release.Status
	if status == nil || *status != "inWork" {
		s := "without a status"
		if status != nil {
			s = *status
		}
		label := release.Label()
		return nil, &SpecRoundEndRefusal{Code: SpecRoundEndRefusalNotInWork, Concerns: &label,
			Message: label + " is " + s + ", not in work: only a release in work ends review rounds"}
	}
	return release, nil
}

// SpecRoundChange is one change of the round: a SpecVersionChange of a
// document with its attribution.
type SpecRoundChange struct {
	// Document is the document (its set name).
	Document string
	// Change is the change.
	Change SpecVersionChange
	// Chain is the section-id chain of the change's section.
	Chain string
	// ChangeItems are the change items it serves.
	ChangeItems []string
	// Unattributed is whether it was made without a mark (DP-part-prm-2).
	Unattributed bool
	// EmbeddedSection is the section-id address of the embedded member, for
	// its entries (`DEPCH`); nil for any other value.
	EmbeddedSection *string
	// Planning are the dependency update's planning writes among the
	// embedded changes, by index (SpecPlanningWrites).
	Planning map[int]bool
}

// ToReportEntry is the entry of the report's embedded section
// (`change-report.schema.json`, `$defs/change`): every key, null where it
// has no value.
func (c SpecRoundChange) ToReportEntry() *YamlMap {
	ch := c.Change
	m := NewYamlMap()
	m.Set("document", c.Document)
	m.Set("path", ch.Path)
	m.Set("fromPath", vcmpOptStr(ch.FromPath))
	m.Set("section", ch.Section)
	m.Set("chain", c.Chain)
	m.Set("kind", string(ch.Kind))
	m.Set("what", string(ch.What))
	m.Set("field", vcmpOptStr(ch.Field))
	m.Set("sectionId", vcmpOptStr(ch.SectionID))
	m.Set("changeItems", rendStrs(c.ChangeItems))
	m.Set("unattributed", c.Unattributed)
	m.Set("old", vcmpOptStr(ch.OldValue))
	m.Set("new", vcmpOptStr(ch.NewValue))
	if ch.Embedded != nil {
		list := make([]interface{}, len(ch.Embedded))
		for i, e := range ch.Embedded {
			em := NewYamlMap()
			em.Set("kind", string(e.Kind))
			em.Set("key", vcmpOptStr(e.Key))
			if e.Key == nil || c.EmbeddedSection == nil {
				em.Set("address", nil)
			} else {
				em.Set("address", SpecEmbeddedEntryAddress(*c.EmbeddedSection, *e.Key))
			}
			em.Set("pointer", e.Pointer)
			em.Set("old", e.OldValue)
			em.Set("new", e.NewValue)
			if c.Planning[i] {
				em.Set("planning", true)
			}
			list[i] = em
		}
		m.Set("embedded", list)
	}
	return m
}

// ToJSON is the canonical JSON form (the report entry).
func (c SpecRoundChange) ToJSON() *YamlMap { return c.ToReportEntry() }

// SpecRoundSection is a section the round changed, as it stood and as it
// stands.
type SpecRoundSection struct {
	// Number is its number in the report (`CS-<n>`), from 1.
	Number int
	// Document is the document.
	Document string
	// Path is the section's path (in the later version; the earlier one for
	// a removed item).
	Path string
	// Chain is its section-id chain.
	Chain string
	// Start is its own part of the rendition at the round start; nil when it
	// did not exist then.
	Start *string
	// Now is the same as it stands now; nil when it was removed.
	Now *string
	// Changes are its changes, by their index in SpecRoundEnd.Changes.
	Changes []int
}

// ToJSON is the canonical JSON form.
func (s *SpecRoundSection) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("number", s.Number)
	m.Set("document", s.Document)
	m.Set("path", s.Path)
	m.Set("chain", s.Chain)
	m.Set("start", vcmpOptStr(s.Start))
	m.Set("now", vcmpOptStr(s.Now))
	list := make([]interface{}, len(s.Changes))
	for i, n := range s.Changes {
		list[i] = n
	}
	m.Set("changes", list)
	return m
}

// SpecRemovedMarks is a value whose release change marks RoundEnd removed.
type SpecRemovedMarks struct {
	// Path is the value's path.
	Path string
	// Field is a form field's name, `@headline` for a headline, nil for
	// content.
	Field *string
}

// ToJSON is the canonical JSON form.
func (r SpecRemovedMarks) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("path", r.Path)
	m.Set("field", vcmpOptStr(r.Field))
	return m
}

// SpecRemovedMarksOfFile is the values of one file whose marks were removed.
type SpecRemovedMarksOfFile struct {
	File   string
	Values []SpecRemovedMarks
}

// SpecPlanningWrite is one planning write of the dependency update
// (`tom_specs_release_cycles.md` §RCY-DEP-UPD): one planning place of a
// dependency change entry, listed apart from the specification's changes.
type SpecPlanningWrite struct {
	// Document and Path are the document and the path of the embedded member.
	Document, Path string
	// Section is the member's section id (`DEPCH`), or nil.
	Section *string
	// Change is the embedded change.
	Change SpecEmbeddedChange
}

// Address is the entry's address (`DEPCH#DEP-2`), or nil without a section.
func (w SpecPlanningWrite) Address() *string {
	if w.Section == nil || w.Change.Key == nil {
		return nil
	}
	a := SpecEmbeddedEntryAddress(*w.Section, *w.Change.Key)
	return &a
}

// ToJSON is the entry of the report's `planningWrites`.
func (w SpecPlanningWrite) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("document", w.Document)
	m.Set("path", w.Path)
	m.Set("section", vcmpOptStr(w.Section))
	m.Set("key", vcmpOptStr(w.Change.Key))
	m.Set("address", vcmpOptStr(w.Address()))
	m.Set("pointer", w.Change.Pointer)
	m.Set("kind", string(w.Change.Kind))
	m.Set("old", w.Change.OldValue)
	m.Set("new", w.Change.NewValue)
	return m
}

// SpecRoundEndReleasePart is the release part a report names.
type SpecRoundEndReleasePart struct {
	Product, Version, Kind *string
}

// ToJSON is the canonical JSON form.
func (p SpecRoundEndReleasePart) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("product", vcmpOptStr(p.Product))
	m.Set("version", vcmpOptStr(p.Version))
	m.Set("kind", vcmpOptStr(p.Kind))
	return m
}

// SpecRoundEnd is what RoundEnd answers.
type SpecRoundEnd struct {
	// Release is the release part the report names.
	Release SpecRoundEndReleasePart
	// Round is the round's name (`round-2`).
	Round string
	// Step is the review's step, or nil.
	Step *string
	// FromCommit and ToCommit are the commits the round started and ends at.
	FromCommit, ToCommit string
	// Documents are the documents compared, by name.
	Documents []string
	// Changes are every change, document by document.
	Changes []SpecRoundChange
	// Sections are the changed sections, in the order of their first change.
	Sections []*SpecRoundSection
	// PlanningWrites are the dependency update's planning writes.
	PlanningWrites []SpecPlanningWrite
	// Data is the report's embedded value (`change-report.schema.json`).
	Data *YamlMap
	// Report is the report, ending with a line break.
	Report string
	// Cleaned are the files whose release change marks were removed, with
	// their documents, in the order given; empty with reportOnly.
	Cleaned []SpecNamedDocument
	// Removed are, per file of Cleaned, the values whose marks were removed.
	Removed []SpecRemovedMarksOfFile
}

// CleanedDocument is the cleaned document of the file name, or nil.
func (r *SpecRoundEnd) CleanedDocument(name string) *SpecDocument {
	for _, c := range r.Cleaned {
		if c.Name == name {
			return c.Document
		}
	}
	return nil
}

// UnattributedCount is how many changes were made without a mark.
func (r *SpecRoundEnd) UnattributedCount() int {
	n := 0
	for _, c := range r.Changes {
		if c.Unattributed {
			n++
		}
	}
	return n
}

// ToJSON is the canonical JSON form (without the report's text and the
// documents).
func (r *SpecRoundEnd) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("release", r.Release.ToJSON())
	m.Set("round", r.Round)
	m.Set("step", vcmpOptStr(r.Step))
	m.Set("fromCommit", r.FromCommit)
	m.Set("toCommit", r.ToCommit)
	m.Set("documents", rendStrs(r.Documents))
	changes := make([]interface{}, len(r.Changes))
	for i, c := range r.Changes {
		changes[i] = c.ToJSON()
	}
	m.Set("changes", changes)
	sections := make([]interface{}, len(r.Sections))
	for i, s := range r.Sections {
		sections[i] = s.ToJSON()
	}
	m.Set("sections", sections)
	if len(r.PlanningWrites) > 0 {
		m.Set("planningWrites", rendPlanningJSON(r.PlanningWrites))
	}
	m.Set("unattributed", r.UnattributedCount())
	removed := NewYamlMap()
	for _, f := range r.Removed {
		list := make([]interface{}, len(f.Values))
		for i, v := range f.Values {
			list[i] = v.ToJSON()
		}
		removed.Set(f.File, list)
	}
	m.Set("removed", removed)
	return m
}

// SpecRoundEndOptions are the inputs of RoundEnd.
type SpecRoundEndOptions struct {
	// Prm is the release document.
	Prm *SpecDocument
	// From and To are the release's documents at the round start and now.
	From, To []SpecNamedDocument
	// Round is the round's name; Step the review's step (nil: none).
	Round string
	Step  *string
	// FromCommit and ToCommit are the two commits.
	FromCommit, ToCommit string
	// ReportOnly writes the report and removes no mark.
	ReportOnly bool
	// Schemas finds the embedded members' schemas (nil: the bundled copies).
	Schemas *SpecSchemaResolver
}

// RoundEnd ends the round of the release o.Prm (`tom_specs_release_cycles.md`
// §RCY-MRK-RND): the release checked (SpecRoundEndRelease); From and To
// assembled per root and each document compared with its earlier version;
// each change with its change items and attribution; the report; unless
// ReportOnly, every release change mark of To's files accepted (review
// marks and heading change ids left as they are). Refused with a
// *SpecRoundEndRefusal.
func RoundEnd(model *SpecModel, o SpecRoundEndOptions) (*SpecRoundEnd, error) {
	release, err := SpecRoundEndRelease(model, o.Prm)
	if err != nil {
		return nil, err
	}
	fromSet, err := rendAssemble(model, o.From, SpecRoundEndRefusalFromDocuments, "the documents at the round start")
	if err != nil {
		return nil, err
	}
	toSet, err := rendAssemble(model, o.To, SpecRoundEndRefusalToDocuments, "the documents now")
	if err != nil {
		return nil, err
	}
	resolver := o.Schemas
	if resolver == nil {
		resolver = NewSpecSchemaResolver(nil, "", nil)
	}
	kind := release.Release.Kind
	compared := rendCompareSets(model, resolver, fromSet, toSet, kind == nil || *kind != "initial", false)

	var cleaned []SpecNamedDocument
	var removed []SpecRemovedMarksOfFile
	if !o.ReportOnly {
		for _, nd := range o.To {
			values := rendMarkedValues(nd.Document)
			if len(values) == 0 {
				continue
			}
			view := SpecReleaseView(nd.Document, model, resolver)
			view.SetEmbeddedBinding(nd.Document.EmbeddedBinding())
			cleaned = append(cleaned, SpecNamedDocument{Name: nd.Name, Document: view})
			removed = append(removed, SpecRemovedMarksOfFile{File: nd.Name, Values: values})
		}
	}

	rel := release.Release
	part := SpecRoundEndReleasePart{Product: rel.Product, Version: rel.Version, Kind: rel.Kind}
	data := NewYamlMap()
	data.Set("kind", "round")
	data.Set("product", rendOr(rel.Product))
	data.Set("version", rendOr(rel.Version))
	data.Set("round", o.Round)
	data.Set("step", vcmpOptStr(o.Step))
	data.Set("fromCommit", o.FromCommit)
	data.Set("toCommit", o.ToCommit)
	data.Set("documents", rendStrs(compared.documents))
	data.Set("summary", rendSummary(compared))
	data.Set("changes", rendReportEntries(compared.changes))
	if len(compared.planningWrites) > 0 {
		data.Set("planningWrites", rendPlanningJSON(compared.planningWrites))
	}
	round := o.Round
	report := rendReport(part, rendReportArgs{kind: "round", round: &round, step: o.Step,
		fromCommit: &o.FromCommit, toCommit: &o.ToCommit, documents: compared.documents,
		changes: compared.changes, sections: compared.sections, planningWrites: compared.planningWrites, data: data})
	return &SpecRoundEnd{
		Release:        part,
		Round:          o.Round,
		Step:           o.Step,
		FromCommit:     o.FromCommit,
		ToCommit:       o.ToCommit,
		Documents:      compared.documents,
		Changes:        compared.changes,
		Sections:       compared.sections,
		PlanningWrites: compared.planningWrites,
		Data:           data,
		Report:         report,
		Cleaned:        cleaned,
		Removed:        removed,
	}, nil
}

// SpecBaseToReleaseOptions are the inputs of BaseToReleaseReport.
type SpecBaseToReleaseOptions struct {
	// Base and Release are the base release's and the release's documents
	// (Base empty for an initial development).
	Base, Release []SpecNamedDocument
	// Product and Version name the release, Kind its kind (nil: none),
	// BaseVersion its base (nil: none).
	Product, Version  string
	Kind, BaseVersion *string
	// Schemas finds the embedded members' schemas (nil: the bundled copies).
	Schemas *SpecSchemaResolver
}

// BaseToReleaseReport is the base-to-release report of a release
// (`tom_specs_release_cycles.md` §RCY-MRK-REP; `kind: base-to-release` of
// `change-report/1.0`): the release's documents compared with its base's,
// each change with the change items its section's heading change ids name,
// unattributed when it names none (never in the initial development).
// Refused with a *SpecRoundEndRefusal (`fromDocuments` for the base,
// `toDocuments` for the release).
func BaseToReleaseReport(model *SpecModel, o SpecBaseToReleaseOptions) (*SpecRoundEnd, error) {
	baseSet, err := rendAssemble(model, o.Base, SpecRoundEndRefusalFromDocuments, "the documents of the base")
	if err != nil {
		return nil, err
	}
	releaseSet, err := rendAssemble(model, o.Release, SpecRoundEndRefusalToDocuments, "the documents of the release")
	if err != nil {
		return nil, err
	}
	resolver := o.Schemas
	if resolver == nil {
		resolver = NewSpecSchemaResolver(nil, "", nil)
	}
	compared := rendCompareSets(model, resolver, baseSet, releaseSet, o.Kind == nil || *o.Kind != "initial", true)
	product, version := o.Product, o.Version
	part := SpecRoundEndReleasePart{Product: &product, Version: &version, Kind: o.Kind}
	data := NewYamlMap()
	data.Set("kind", "base-to-release")
	data.Set("product", o.Product)
	data.Set("version", o.Version)
	if o.BaseVersion != nil {
		data.Set("base", *o.BaseVersion)
	}
	data.Set("documents", rendStrs(compared.documents))
	data.Set("summary", rendSummary(compared))
	data.Set("changes", rendReportEntries(compared.changes))
	if len(compared.planningWrites) > 0 {
		data.Set("planningWrites", rendPlanningJSON(compared.planningWrites))
	}
	return &SpecRoundEnd{
		Release:        part,
		Round:          "base-to-release",
		Documents:      compared.documents,
		Changes:        compared.changes,
		Sections:       compared.sections,
		PlanningWrites: compared.planningWrites,
		Data:           data,
		Report: rendReport(part, rendReportArgs{kind: "base-to-release", base: o.BaseVersion,
			documents: compared.documents, changes: compared.changes, sections: compared.sections,
			planningWrites: compared.planningWrites, data: data}),
	}, nil
}

// rendAssemble is the set of docs, or the refusal code.
func rendAssemble(model *SpecModel, docs []SpecNamedDocument, code SpecRoundEndRefusalCode,
	what string) (*SpecDocumentSet, error) {
	if docs == nil {
		docs = []SpecNamedDocument{}
	}
	set, err := SpecDocumentSetFromFragments(model, docs)
	if err != nil {
		var e *SpecDocumentSetError
		if errors.As(err, &e) {
			return nil, &SpecRoundEndRefusal{Code: code,
				Message: what + " do not form a document set: " + e.Message, Set: SpecDocumentSetErrorJSON(e)}
		}
		return nil, err
	}
	return set, nil
}

func rendOr(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}

func rendStrs(items []string) []interface{} {
	out := make([]interface{}, len(items))
	for i, s := range items {
		out[i] = s
	}
	return out
}

func rendPlanningJSON(ws []SpecPlanningWrite) []interface{} {
	out := make([]interface{}, len(ws))
	for i, w := range ws {
		out[i] = w.ToJSON()
	}
	return out
}

func rendReportEntries(changes []SpecRoundChange) []interface{} {
	out := make([]interface{}, len(changes))
	for i, c := range changes {
		out[i] = c.ToReportEntry()
	}
	return out
}

func rendSummary(c *rendCompared) *YamlMap {
	m := NewYamlMap()
	m.Set("changes", len(c.changes))
	m.Set("sections", len(c.sections))
	n := 0
	for _, x := range c.changes {
		if x.Unattributed {
			n++
		}
	}
	m.Set("unattributed", n)
	if len(c.planningWrites) > 0 {
		m.Set("planningWrites", len(c.planningWrites))
	}
	return m
}

type rendCompared struct {
	documents      []string
	changes        []SpecRoundChange
	sections       []*SpecRoundSection
	planningWrites []SpecPlanningWrite
}

type rendPair struct {
	name, root    string
	before, after *SpecDocument
}

// rendCompareSets is the changes and changed sections of toSet against
// fromSet, documents matched by root, with the planning writes.
func rendCompareSets(model *SpecModel, resolver *SpecSchemaResolver, fromSet, toSet *SpecDocumentSet,
	attributing, byHeadingIDs bool) *rendCompared {
	refl := NewSpecReflection(model)
	var pairs []rendPair
	for _, name := range toSet.Names() {
		root := toSet.RootOf(name)
		before := NewSpecDocument()
		if old, ok := fromSet.NameOf(root); ok {
			before = fromSet.Get(old)
		}
		pairs = append(pairs, rendPair{name, root, before, toSet.Get(name)})
	}
	for _, name := range fromSet.Names() {
		root := fromSet.RootOf(name)
		if _, ok := toSet.NameOf(root); ok {
			continue
		}
		pairs = append(pairs, rendPair{name, root, fromSet.Get(name), NewSpecDocument()})
	}

	out := &rendCompared{changes: []SpecRoundChange{}, sections: []*SpecRoundSection{},
		planningWrites: []SpecPlanningWrite{}}
	for _, p := range pairs {
		comparison := CompareSpecVersions(p.before, p.after, model, SpecCompareViewRelease, resolver)
		if comparison.IsEmpty() {
			continue
		}
		root, _ := model.RootByType(p.root)
		var fromView, toView *SpecMarkdownRendition
		if !p.before.IsEmpty() {
			fromView, _ = NewSpecDocumentMarkdown(model, p.before).ExportRootWithMap(root)
		}
		if !p.after.IsEmpty() {
			toView, _ = NewSpecDocumentMarkdown(model, p.after).ExportRootWithMap(root)
		}
		fromChunks := newRendChunks(fromView, refl.RootSegment(root))
		toChunks := newRendChunks(toView, refl.RootSegment(root))

		bySection := map[string]int{}
		for _, c := range comparison.Changes {
			removed := c.Kind == SpecVersionChangeRemoved
			holder := p.after
			if removed {
				holder = p.before
			}
			embedded := c.Embedded
			planning := map[int]bool{}
			if embedded != nil {
				planning = SpecPlanningWrites(SpecEmbeddedContentAt(model, c.Path), embedded)
			}
			if len(planning) > 0 {
				section := SpecEmbeddedSectionID(model, holder, c.Path)
				idx := make([]int, 0, len(planning))
				for i := range planning {
					idx = append(idx, i)
				}
				sort.Ints(idx)
				for _, i := range idx {
					s := section
					out.planningWrites = append(out.planningWrites, SpecPlanningWrite{Document: p.name, Path: c.Path,
						Section: &s, Change: embedded[i]})
				}
				if len(planning) == len(embedded) {
					continue
				}
			}
			var items []string
			var unattributed bool
			if byHeadingIDs && rendIsValue(c) {
				items, unattributed = rendAttributeByHeading(c, holder)
			} else {
				items, unattributed = rendAttribute(model, resolver, c, p.before, p.after, comparison.Renamed)
			}
			chunks := toChunks
			if removed {
				chunks = fromChunks
			}
			chain := chunks.chain(c.Section, c.SectionID)
			index := len(out.changes)
			var embeddedSection *string
			if c.Embedded != nil {
				s := SpecEmbeddedSectionID(model, holder, c.Path)
				embeddedSection = &s
			}
			out.changes = append(out.changes, SpecRoundChange{Document: p.name, Change: c, Chain: chain,
				ChangeItems: items, Unattributed: attributing && unattributed,
				EmbeddedSection: embeddedSection, Planning: planning})
			key := c.Section
			if at, ok := bySection[key]; ok {
				out.sections[at].Changes = append(out.sections[at].Changes, index)
				continue
			}
			bySection[key] = len(out.sections)
			fromSection := rendFromSectionOf(c)
			isItem := c.What == SpecVersionValueItem
			nowPath := key
			if removed {
				nowPath = rendNewPath(comparison.Renamed, key)
			}
			existedBefore := !(isItem && c.Kind == SpecVersionChangeAdded) && fromSection != nil &&
				p.before.HasValuesUnder(*fromSection)
			existsNow := !(isItem && removed) && p.after.HasValuesUnder(nowPath)
			var start, now *string
			if existedBefore {
				start = fromChunks.chunk(*fromSection)
			}
			if existsNow {
				now = toChunks.chunk(nowPath)
			}
			out.sections = append(out.sections, &SpecRoundSection{Number: len(out.sections) + 1,
				Document: p.name, Path: key, Chain: chain, Start: start, Now: now, Changes: []int{index}})
		}
	}
	for _, p := range pairs {
		out.documents = append(out.documents, p.name)
	}
	if out.documents == nil {
		out.documents = []string{}
	}
	return out
}

// rendNewPath is the later path of the earlier path (renamed).
func rendNewPath(renamed map[string]string, path string) string {
	best, found := "", false
	for _, old := range vcmpSortedKeys(renamed) {
		if (path == old || strings.HasPrefix(path, old+"/")) && (!found || len(old) > len(best)) {
			best, found = old, true
		}
	}
	if !found {
		return path
	}
	return renamed[best] + path[len(best):]
}

// rendFromSectionOf is the section of c in the earlier version; nil when it
// has none there.
func rendFromSectionOf(c SpecVersionChange) *string {
	if c.FromPath == nil {
		return nil
	}
	from := *c.FromPath
	switch c.What {
	case SpecVersionValueContent, SpecVersionValueFormField:
		s := SpecChangeSectionOf(from)
		return &s
	}
	return &from
}

// rendMarkedValues is the values of doc holding a release change mark, in
// path order.
func rendMarkedValues(doc *SpecDocument) []SpecRemovedMarks {
	var out []SpecRemovedMarks
	for _, p := range doc.ContentPaths() {
		if HasReleaseChangeMarks(doc.ContentOr(p)) {
			out = append(out, SpecRemovedMarks{Path: p})
		}
	}
	for _, p := range doc.FormPaths() {
		for _, f := range doc.FormFieldNames(p) {
			if HasReleaseChangeMarks(doc.FormFieldOr(p, f)) {
				field := f
				out = append(out, SpecRemovedMarks{Path: p, Field: &field})
			}
		}
	}
	for _, p := range doc.HeadlinePaths() {
		if HasReleaseChangeMarks(doc.HeadlineOr(p)) {
			field := KSpecHeadlineField
			out = append(out, SpecRemovedMarks{Path: p, Field: &field})
		}
	}
	sort.SliceStable(out, func(i, j int) bool {
		if out[i].Path != out[j].Path {
			return lessUTF16(out[i].Path, out[j].Path)
		}
		return lessUTF16(rendOr(out[i].Field), rendOr(out[j].Field))
	})
	return out
}

// rendTokens is the change items of text's release change marks, in order,
// each once.
func rendTokens(text *string) []string {
	out := []string{}
	if text == nil || !strings.Contains(*text, "{#") {
		return out
	}
	for _, m := range annParse(*text).marks {
		if !m.release {
			continue
		}
		for _, i := range m.changeItems {
			if !vcmpContains(out, i) {
				out = append(out, i)
			}
		}
	}
	return out
}

func rendIsValue(c SpecVersionChange) bool {
	return c.What == SpecVersionValueContent || c.What == SpecVersionValueFormField ||
		c.What == SpecVersionValueHeadline
}

// rendAttributeByHeading is a value change of a base-to-release report: the
// release change marks still in it and the heading change ids of its
// section in holder; unattributed when it has none.
func rendAttributeByHeading(c SpecVersionChange, holder *SpecDocument) ([]string, bool) {
	items := rendTokens(c.NewValue)
	ids, _ := holder.Changes(c.Section)
	for _, i := range ids {
		if !vcmpContains(items, i) {
			items = append(items, i)
		}
	}
	return items, len(items) == 0
}

func rendMerged(a, b []string) []string {
	out := append([]string{}, a...)
	for _, x := range b {
		if !vcmpContains(a, x) {
			out = append(out, x)
		}
	}
	return out
}

func rendAttribute(model *SpecModel, resolver *SpecSchemaResolver, c SpecVersionChange,
	before, after *SpecDocument, renamed map[string]string) ([]string, bool) {
	_ = before
	ids := func(path string) []string {
		items, _ := after.Changes(path)
		return append([]string{}, items...)
	}
	switch c.What {
	case SpecVersionValueContent, SpecVersionValueFormField, SpecVersionValueHeadline:
		tokens := rendTokens(c.NewValue)
		var def *SpecEmbeddedContent
		if c.What == SpecVersionValueContent {
			def = SpecEmbeddedContentAt(model, c.Path)
		}
		origNew := SpecRoundOriginalText(rendOr(c.NewValue))
		origOld := SpecRoundOriginalText(rendOr(c.OldValue))
		if def != nil && origNew != "" && origOld != "" {
			pn, po := ParseEmbeddedYaml(origNew), ParseEmbeddedYaml(origOld)
			if pn.OK() && po.OK() {
				all := DiffEmbeddedValues(po.Value, pn.Value, def.ItemKey)
				planning := SpecPlanningWrites(def, all)
				var rest []SpecEmbeddedChange
				for i, x := range all {
					if !planning[i] {
						rest = append(rest, x)
					}
				}
				heading := ids(c.Section)
				items := rendMerged(tokens, heading)
				if len(rest) == 0 {
					return items, false
				}
				view := EmbeddedSchemaView(def, resolver)
				unmarkedProse, recordedOnly := false, false
				for _, r := range rest {
					_, os := r.OldValue.(string)
					_, ns := r.NewValue.(string)
					if r.Kind == SpecVersionChangeChanged && os && ns &&
						rendIsProseAt(view, r.Pointer, def.ItemKey != "") {
						unmarkedProse = true
					} else {
						recordedOnly = true
					}
				}
				return items, unmarkedProse || (recordedOnly && len(heading) == 0)
			}
		}
		return tokens, origNew != origOld
	case SpecVersionValueCodeSpec, SpecVersionValueUnits, SpecVersionValueItemID:
		items := ids(c.Section)
		return items, len(items) == 0
	case SpecVersionValueItem:
		if c.Kind == SpecVersionChangeAdded {
			items := ids(c.Path)
			return items, len(items) == 0
		}
		items := []string{}
		if list, ok := SpecListOfItem(c.Path); ok {
			items = ids(rendNewPath(renamed, list))
		}
		return items, len(items) == 0
	case SpecVersionValueOrder:
		items := ids(c.Path)
		for _, i := range after.ListItems(c.Path) {
			items = rendMerged(items, ids(i))
		}
		return items, len(items) == 0
	}
	return []string{}, false
}

// rendIsProseAt reports whether the place pointer of an embedded value
// (inside one entry when keyed) is prose by its schema.
func rendIsProseAt(view *SpecSchemaView, pointer string, keyed bool) bool {
	v := view
	if keyed {
		v = view.Items()
	}
	if pointer == "" {
		return false
	}
	for _, raw := range strings.Split(pointer[1:], "/") {
		key := strings.ReplaceAll(strings.ReplaceAll(raw, "~1", "/"), "~0", "~")
		v = v.Child(key)
		if v == nil {
			return false
		}
	}
	return v.IsProse()
}

// SpecSectionChain is the section-id chain of the section of document (a
// document of model) as a round report names a changed section; false when
// no root of model has section's first segment.
func SpecSectionChain(model *SpecModel, document *SpecDocument, section string) (string, bool) {
	refl := NewSpecReflection(model)
	root := refl.RootForSegment(strings.Split(section, "/")[0])
	if root == nil {
		return "", false
	}
	var view *SpecMarkdownRendition
	if !document.IsEmpty() {
		view, _ = NewSpecDocumentMarkdown(model, document).ExportRootWithMap(root)
	}
	var sid *string
	if s, ok := SpecListItemSectionID(model, document, section); ok {
		sid = &s
	}
	return newRendChunks(view, refl.RootSegment(root)).chain(section, sid), true
}

// rendChunks is a document's rendition cut into its sections' parts.
type rendChunks struct {
	rendition    *SpecMarkdownRendition
	rootSegment  string
	lines        []string
	headingLines []int
}

var (
	rendHeadingID = regexp.MustCompile(`<!--\[([^\]]+)\]`)
	rendHashes    = regexp.MustCompile(`^(#+) `)
	rendDiv       = regexp.MustCompile(`^<div class="heading([0-9]+)"`)
)

func newRendChunks(r *SpecMarkdownRendition, rootSegment string) *rendChunks {
	c := &rendChunks{rendition: r, rootSegment: rootSegment}
	if r != nil {
		c.lines = strings.Split(r.Markdown, "\n")
		for l := range r.HeadingPaths {
			c.headingLines = append(c.headingLines, l)
		}
		sort.Ints(c.headingLines)
	}
	return c
}

// lineOf is the heading line of the heading whose path is the longest
// prefix of path (the first on equal length); 0 when none.
func (c *rendChunks) lineOf(path string) int {
	if c.rendition == nil {
		return 0
	}
	best, bestLen := 0, -1
	for _, l := range c.headingLines {
		hp := c.rendition.HeadingPaths[l]
		if rendCovers(hp, path) && len(hp) > bestLen {
			best, bestLen = l, len(hp)
		}
	}
	return best
}

// rendCovers reports whether the heading of heading holds path.
func rendCovers(heading, path string) bool {
	if path == heading || strings.HasPrefix(path, heading+"/") {
		return true
	}
	if !strings.HasPrefix(path, heading+"-") {
		return false
	}
	k := len(heading) + 1
	start := k
	for k < len(path) && path[k] >= '0' && path[k] <= '9' {
		k++
	}
	return k > start && (k == len(path) || path[k] == '/')
}

func rendLevel(line string) int {
	if h := rendHashes.FindStringSubmatch(line); h != nil {
		return len(h[1])
	}
	if d := rendDiv.FindStringSubmatch(line); d != nil {
		n, _ := strconv.Atoi(d[1])
		return n
	}
	return 0
}

func rendIDOf(line string) string {
	if m := rendHeadingID.FindStringSubmatch(line); m != nil {
		return m[1]
	}
	return ""
}

// chain is the section-id chain of path.
func (c *rendChunks) chain(path string, sectionID *string) string {
	line := c.lineOf(path)
	if line == 0 {
		if sectionID != nil {
			return *sectionID
		}
		return c.rootSegment
	}
	level := rendLevel(c.lines[line-1])
	ids := []string{rendIDOf(c.lines[line-1])}
	for l := line - 1; l >= 1 && level > 1; l-- {
		if _, ok := c.rendition.HeadingPaths[l]; !ok {
			continue
		}
		lv := rendLevel(c.lines[l-1])
		if lv > 0 && lv < level {
			ids = append([]string{rendIDOf(c.lines[l-1])}, ids...)
			level = lv
		}
	}
	if own := c.rendition.HeadingPaths[line]; own != path && sectionID != nil {
		ids = append(ids, *sectionID)
	}
	return strings.Join(ids, " > ")
}

// chunk is the section's own part: its heading line and the lines up to the
// next heading, trailing blank lines dropped.
func (c *rendChunks) chunk(path string) *string {
	line := c.lineOf(path)
	if line == 0 {
		return nil
	}
	next := 0
	for _, l := range c.headingLines {
		if l > line {
			next = l
			break
		}
	}
	end := len(c.lines)
	if next != 0 {
		end = next - 1
	}
	part := append([]string{}, c.lines[line-1:end]...)
	for len(part) > 0 && strings.TrimSpace(part[len(part)-1]) == "" {
		part = part[:len(part)-1]
	}
	s := strings.Join(part, "\n")
	return &s
}

// ---------------------------------------------------------------------------
// The planning writes (the dependency update)
// ---------------------------------------------------------------------------

// rendDepChangesMediaType is the media type of a release's dependency
// changes.
const rendDepChangesMediaType = "application/vnd.tom.tomspecs.dependency-changes+yaml"

// rendDepPlanningPlaces are the places of a dependency change entry the
// dependency update writes on its own, as JSON Pointers into the entry.
var rendDepPlanningPlaces = []string{
	"/spec/generated",
	"/spec/state",
	"/spec/plannedAvailability",
	"/spec/providerRelease",
	"/spec/providerReleaseStatus",
}

// SpecPlanningWrites is the planning writes among changes, the changes of an
// embedded value of the content def (DiffEmbeddedValues): by index, the
// changes of every entry of the dependency changes whose changes are all at
// or below a planning place. An entry added or removed whole, or one with any
// other change, contributes none. Empty for any other value.
func SpecPlanningWrites(def *SpecEmbeddedContent, changes []SpecEmbeddedChange) map[int]bool {
	out := map[int]bool{}
	if def == nil || def.MediaType != rendDepChangesMediaType {
		return out
	}
	atPlace := func(pointer string) bool {
		for _, p := range rendDepPlanningPlaces {
			if pointer == p || strings.HasPrefix(pointer, p+"/") {
				return true
			}
		}
		return false
	}
	byEntry := map[string][]int{}
	mixed := map[string]bool{}
	for i, c := range changes {
		if c.Key == nil {
			continue
		}
		byEntry[*c.Key] = append(byEntry[*c.Key], i)
		if !atPlace(c.Pointer) {
			mixed[*c.Key] = true
		}
	}
	for k, idx := range byEntry {
		if mixed[k] {
			continue
		}
		for _, i := range idx {
			out[i] = true
		}
	}
	return out
}

// ---------------------------------------------------------------------------
// The report
// ---------------------------------------------------------------------------

// rendFenced is a fenced block of language around text.
func rendFenced(language, text string) string {
	longest := 0
	for _, line := range strings.Split(text, "\n") {
		t := strings.TrimLeftFunc(line, unicode.IsSpace)
		n := 0
		for n < len(t) && t[n] == '`' {
			n++
		}
		if n > longest {
			longest = n
		}
	}
	size := longest + 1
	if size < 3 {
		size = 3
	}
	fence := strings.Repeat("`", size)
	return fence + language + "\n" + text + "\n" + fence
}

// rendDescribe is how a change reads in a section's `Changes:` field.
func rendDescribe(rc SpecRoundChange) string {
	c := rc.Change
	var what string
	switch c.What {
	case SpecVersionValueContent:
		what = "content"
	case SpecVersionValueFormField:
		what = "form field " + rendOr(c.Field)
		if c.Field == nil {
			what = "form field null"
		}
	case SpecVersionValueHeadline:
		what = "headline"
	case SpecVersionValueCodeSpec:
		what = "codeSpec"
	case SpecVersionValueUnits:
		what = "units"
	case SpecVersionValueItem:
		if c.SectionID != nil {
			what = "item " + *c.SectionID
		} else {
			what = "item " + c.Path
		}
	case SpecVersionValueItemID:
		what = "section id"
	case SpecVersionValueOrder:
		what = "order"
	}
	items := ""
	if len(rc.ChangeItems) > 0 {
		items = " (" + strings.Join(rc.ChangeItems, ", ") + ")"
	}
	un := ""
	if rc.Unattributed {
		un = ", unattributed"
	}
	return string(c.Kind) + " " + what + items + un
}

type rendReportArgs struct {
	kind                 string
	base, round, step    *string
	fromCommit, toCommit *string
	documents            []string
	changes              []SpecRoundChange
	sections             []*SpecRoundSection
	planningWrites       []SpecPlanningWrite
	data                 *YamlMap
}

func rendReport(release SpecRoundEndReleasePart, a rendReportArgs) string {
	unattributed := 0
	for _, c := range a.changes {
		if c.Unattributed {
			unattributed++
		}
	}
	isRound := a.kind == "round"
	planning := len(a.planningWrites) > 0
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	spec := KChangeReportDocSpec
	if planning {
		spec = KChangeReportPlanningDocSpec
	}
	w("<!-- docspec: " + spec + " -->")
	title := a.kind
	if isRound {
		title = rendOr(a.round)
		if a.round == nil {
			title = "null"
		}
	}
	w("# <!--[CHANGE-REPORT]--> Change Report " + title + ": " + rendOr(release.Product) + " " + rendOr(release.Version))
	w("")
	w("## <!--[REPORT]--> Report")
	w("")
	w("Kind: " + a.kind)
	w("Product: " + rendOr(release.Product))
	w("Version: " + rendOr(release.Version))
	if !isRound {
		if a.base != nil {
			w("Base: " + *a.base)
		} else {
			w("Base: -")
		}
	}
	if a.round != nil {
		w("Round: " + *a.round)
	}
	if a.step != nil {
		w("Step: " + *a.step)
	}
	if a.fromCommit != nil {
		w("FromCommit: " + *a.fromCommit)
	}
	if a.toCommit != nil {
		w("ToCommit: " + *a.toCommit)
	}
	if len(a.documents) == 0 {
		w("Documents: -")
	} else {
		w("Documents: " + strings.Join(a.documents, ", "))
	}
	summary := "Summary: " + strconv.Itoa(len(a.changes)) + " change(s) in " + strconv.Itoa(len(a.sections)) +
		" section(s), " + strconv.Itoa(unattributed) + " unattributed"
	if planning {
		summary += ", " + strconv.Itoa(len(a.planningWrites)) + " planning write(s)"
	}
	w(summary)
	w("")
	w("## <!--[SECTIONS]--> Changed Sections")
	w("")
	switch {
	case len(a.sections) == 0 && isRound:
		w("The round changed no section.")
	case len(a.sections) == 0:
		w("The release changed no section of its base.")
	case isRound:
		w("Every section the round changed, as it stood at the round start and as it stands now, with all its markers.")
	default:
		w("Every section the release changed, as it stood in the base and as it stands in the release, with its heading change ids.")
	}
	for _, s := range a.sections {
		var own []SpecRoundChange
		for _, i := range s.Changes {
			own = append(own, a.changes[i])
		}
		items := []string{}
		un := 0
		descs := make([]string, len(own))
		for k, c := range own {
			for _, i := range c.ChangeItems {
				if !vcmpContains(items, i) {
					items = append(items, i)
				}
			}
			if c.Unattributed {
				un++
			}
			descs[k] = rendDescribe(c)
		}
		n := strconv.Itoa(s.Number)
		w("")
		w("### <!--[CS-" + n + "]--> " + s.Document + ": " + s.Chain)
		w("")
		w("Document: " + s.Document)
		w("Path: " + s.Path)
		if len(items) == 0 {
			w("ChangeItems: -")
		} else {
			w("ChangeItems: " + strings.Join(items, ", "))
		}
		w("Unattributed: " + strconv.Itoa(un))
		w("Changes: " + strings.Join(descs, "; "))
		if s.Start != nil {
			w("")
			if isRound {
				w("#### <!--[START-" + n + "]--> At the Round Start")
			} else {
				w("#### <!--[START-" + n + "]--> In the Base")
			}
			w("")
			w(rendFenced("markdown", *s.Start))
		}
		if s.Now != nil {
			w("")
			if isRound {
				w("#### <!--[NOW-" + n + "]--> Now")
			} else {
				w("#### <!--[NOW-" + n + "]--> In the Release")
			}
			w("")
			w(rendFenced("markdown", *s.Now))
		}
	}
	if planning {
		w("")
		w("## <!--[PLANNING]--> Planning Writes")
		w("")
		w("The dependency update's planning writes, apart from the specification's changes: never change marks, never unattributed.")
		w("")
		for _, pw := range a.planningWrites {
			c := pw.Change
			addr := pw.Address()
			at := "null"
			if addr != nil {
				at = *addr
			} else if c.Key != nil {
				at = *c.Key
			}
			w("- " + pw.Document + ": " + at + " `" + c.Pointer + "` " + string(c.Kind) + ": " +
				SpecJSONEncode(c.OldValue) + " → " + SpecJSONEncode(c.NewValue))
		}
	}
	w("")
	w("## <!--[CHANGES]--> Changes")
	w("")
	w(EmbeddedYamlFence(WriteEmbeddedYaml(a.data, nil)))
	return b.String()
}
