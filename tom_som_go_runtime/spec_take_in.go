package somruntime

// spec_take_in.go — a take-in: another line's released release merged into a
// release in work, as marked changes, up to the end of its Phase 3
// (`tom_specs_release_cycles.md` §RCY-PAR-TAK): TakeIn. Built on the
// three-way merge (spec_three_way_merge.go): it finds a value's section in
// the released folder through the same paths canonical by section id.

import (
	"encoding/json"
	"regexp"
	"sort"
	"strconv"
	"strings"
)

// SpecTakeInRefusalCode is why TakeIn refuses.
type SpecTakeInRefusalCode string

const (
	// SpecTakeInRefusalNoBase: the release is the initial development; it
	// has no base, so nothing to take in against.
	SpecTakeInRefusalNoBase SpecTakeInRefusalCode = "noBase"
	// SpecTakeInRefusalPastPhase3: the release is past Phase 3; its results
	// are replayed (`tomspecs :spec-replay`), not taken in.
	SpecTakeInRefusalPastPhase3 SpecTakeInRefusalCode = "pastPhase3"
	// SpecTakeInRefusalNotReleased: the release taken in is not released.
	SpecTakeInRefusalNotReleased SpecTakeInRefusalCode = "notReleased"
	// SpecTakeInRefusalWrongDirection: results flow forward only — a patch
	// or emergency into the minor in work of its line, the production line
	// into the major in work.
	SpecTakeInRefusalWrongDirection SpecTakeInRefusalCode = "wrongDirection"
	// SpecTakeInRefusalBaseMismatch: the base given is not in the base chains
	// of both releases.
	SpecTakeInRefusalBaseMismatch SpecTakeInRefusalCode = "baseMismatch"
	// SpecTakeInRefusalPrmInvalid: a document of the release does not hold a
	// release (`PRM`), or the documents do not form a set.
	SpecTakeInRefusalPrmInvalid SpecTakeInRefusalCode = "prmInvalid"
)

// SpecTakeInRefusal is a refused take-in: nothing is written.
type SpecTakeInRefusal struct {
	Code    SpecTakeInRefusalCode
	Message string
}

func (r *SpecTakeInRefusal) Error() string { return string(r.Code) + ": " + r.Message }

// ToJSON is the canonical JSON form: `{code, message}`.
func (r *SpecTakeInRefusal) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("code", string(r.Code))
	m.Set("message", r.Message)
	return m
}

// SpecTakeInSide is one side of a take-in: its documents (one per root;
// fragments are the caller's to assemble), by name, and its release document.
type SpecTakeInSide struct {
	Documents []SpecNamedDocument
	Prm       *SpecDocument
}

// SpecTakeInMark is a taken-in change written as release change marks.
type SpecTakeInMark struct {
	// Document is the document's name; Path the value's path (an item: its
	// path).
	Document, Path string
	// Field is the form field, `headline`, `codeSpec` or `units`; nil for
	// content or an item.
	Field *string
	// Kind is `added`, `removed`, `changed` or `moved`.
	Kind string
	// Items are the qualified items it is attributed to (`1.0.2:CHI-ITEM-1`);
	// empty when the released folder names none for its section (written
	// plain).
	Items []string
}

// ToJSON is the canonical JSON form.
func (m SpecTakeInMark) ToJSON() *YamlMap {
	out := NewYamlMap()
	out.Set("document", m.Document)
	out.Set("path", m.Path)
	out.Set("field", twmOptStr(m.Field))
	out.Set("kind", m.Kind)
	out.Set("items", tkinStrs(m.Items))
	return out
}

// SpecTakeInOverlap is a taken-in change that meets a section of the
// release's impact set.
type SpecTakeInOverlap struct {
	// Path is the taken-in path; Root its document root's section id;
	// Overlap `written` or `reliedOn` (how the impact set lists the section);
	// Section the impact set's section.
	Path, Root, Overlap, Section string
}

// ToJSON is the canonical JSON form.
func (o SpecTakeInOverlap) ToJSON() *YamlMap {
	out := NewYamlMap()
	out.Set("path", o.Path)
	out.Set("root", o.Root)
	out.Set("overlap", o.Overlap)
	out.Set("section", o.Section)
	return out
}

// SpecTakeInMerge is the three-way merge report of one document of a
// take-in.
type SpecTakeInMerge struct {
	Name   string
	Report *SpecThreeWayReport
}

// SpecTakeInPath is a taken-in path: the document's name and the path.
type SpecTakeInPath struct {
	Document, Path string
}

// SpecTakeInResult is what TakeIn answers.
type SpecTakeInResult struct {
	// Version is the version taken in.
	Version string
	// AlreadyTakenIn: the version was taken in already (nothing new; nothing
	// written).
	AlreadyTakenIn bool
	// Documents are the release's documents after the take-in, by name.
	Documents []SpecNamedDocument
	// Prm is the `PRM` with the take-in recorded; nil when nothing was taken.
	Prm *SpecDocument
	// Changed are the names of the documents the take-in changed.
	Changed []string
	// Merges are what the merge did, per document.
	Merges []SpecTakeInMerge
	// Marks are the marks written.
	Marks []SpecTakeInMark
	// Checks are the document-set checks over the merged set (SyncReport),
	// nil when none ran.
	Checks *YamlMap
	// ImpactChecked: an impact set was given.
	ImpactChecked bool
	// ChangedPaths are every taken-in path.
	ChangedPaths []SpecTakeInPath
	// Overlaps are the overlaps with the impact set.
	Overlaps []SpecTakeInOverlap
}

// Document is the document named name of the result, nil when none.
func (r *SpecTakeInResult) Document(name string) *SpecDocument {
	for _, d := range r.Documents {
		if d.Name == name {
			return d.Document
		}
	}
	return nil
}

// ConflictCount is the number of conflicts the take-in left, over every
// document.
func (r *SpecTakeInResult) ConflictCount() int {
	n := 0
	for _, m := range r.Merges {
		n += len(m.Report.Conflicts)
	}
	return n
}

// ToJSON is the canonical JSON form.
func (r *SpecTakeInResult) ToJSON() *YamlMap {
	merges := NewYamlMap()
	for _, m := range r.Merges {
		merges.Set(m.Name, m.Report.ToJSON())
	}
	marks := []interface{}{}
	for _, m := range r.Marks {
		marks = append(marks, m.ToJSON())
	}
	paths := []interface{}{}
	for _, p := range r.ChangedPaths {
		e := NewYamlMap()
		e.Set("document", p.Document)
		e.Set("path", p.Path)
		paths = append(paths, e)
	}
	overlaps := []interface{}{}
	for _, o := range r.Overlaps {
		overlaps = append(overlaps, o.ToJSON())
	}
	overlap := NewYamlMap()
	overlap.Set("impactChecked", r.ImpactChecked)
	overlap.Set("changedPaths", paths)
	overlap.Set("overlaps", overlaps)
	out := NewYamlMap()
	out.Set("version", r.Version)
	out.Set("alreadyTakenIn", r.AlreadyTakenIn)
	out.Set("changed", tkinStrs(r.Changed))
	out.Set("merges", merges)
	out.Set("marks", marks)
	out.Set("conflicts", r.ConflictCount())
	if r.Checks == nil {
		out.Set("checks", nil)
	} else {
		out.Set("checks", r.Checks)
	}
	out.Set("overlap", overlap)
	return out
}

// SpecTakeInRequest is what TakeIn takes in: the release in work, the
// released release taken in and their common base; Others (the product's
// other release documents) the base chains are walked through; Impact (the
// release's impact set data: its `written` and `reliedOn` rows, nil for none);
// Phase (nil: not known); Author and At attribute the marks; Schemas resolve
// the embedded schemas (nil: the bundled copies).
type SpecTakeInRequest struct {
	Release, From, Base SpecTakeInSide
	Date                string
	Others              []*SpecDocument
	Impact              interface{}
	Phase               *int
	Author, At          string
	Schemas             *SpecSchemaResolver
}

// tkinReleaseOfPrm is the release a `PRM` records, or a refusal naming what.
func tkinReleaseOfPrm(model *SpecModel, prm *SpecDocument, what string) (*SpecReleasePart, error) {
	r, err := SpecReleaseOfPrm(model, prm)
	if err != nil {
		if _, ok := err.(*SpecDocumentSetError); !ok {
			return nil, err
		}
		r = nil
	}
	if r == nil {
		return nil, &SpecTakeInRefusal{SpecTakeInRefusalPrmInvalid, what + " holds no release (PRM)"}
	}
	return &r.Release, nil
}

var tkinMajorMinorRE = regexp.MustCompile(`^([0-9]+)\.([0-9]+)\.`)

// tkinMajorMinor is `(major, minor)` of a release version; ok false when it
// has none.
func tkinMajorMinor(v *string) (int, int, bool) {
	if v == nil {
		return 0, 0, false
	}
	m := tkinMajorMinorRE.FindStringSubmatch(*v)
	if m == nil {
		return 0, 0, false
	}
	a, _ := strconv.Atoi(m[1])
	b, _ := strconv.Atoi(m[2])
	return a, b, true
}

func tkinIs(s *string, v string) bool { return s != nil && *s == v }

// TakeInFlowsForward reports whether results may flow from release from into
// release into (`tom_specs_release_cycles.md` §RCY-PAR-FWD): forward only —
// an earlier patch or emergency of the same major into a minor in work, an
// emergency of the same line into a patch in work, an earlier major's line
// into a major in work.
func TakeInFlowsForward(from, into SpecReleasePart) bool {
	fa, fb, ok1 := tkinMajorMinor(from.Version)
	ia, ib, ok2 := tkinMajorMinor(into.Version)
	if !ok1 || !ok2 {
		return false
	}
	if CompareReleaseVersions(*from.Version, *into.Version) >= 0 {
		return false
	}
	switch {
	case tkinIs(into.Kind, "minor"):
		return fa == ia && (tkinIs(from.Kind, "patch") || tkinIs(from.Kind, "emergency"))
	case tkinIs(into.Kind, "patch"):
		return fa == ia && fb == ib && tkinIs(from.Kind, "emergency")
	case tkinIs(into.Kind, "major"):
		return fa < ia
	}
	return false
}

func tkinStrOr(s *string, or string) string {
	if s == nil {
		return or
	}
	return *s
}

var tkinItemTailRE = regexp.MustCompile(`-[0-9]+$`)
var tkinCanonTailRE = regexp.MustCompile(`#([^/#]+)(/.*)?$`)

// TakeIn takes the released release req.From into the release in work
// req.Release, against their common base req.Base
// (`tom_specs_release_cycles.md` §RCY-PAR-TAK):
//
//  1. every document (per root, the `PRM` aside) is merged three-way
//     (MergeThreeWay), compared with the release's own change marks accepted
//     and keeping them, a value both changed differently keeping the
//     release's beside an `X-<n>` block;
//  2. every change taken from From is written as release change marks naming
//     the qualified items of its section's heading change ids in From
//     (`1.0.2:CHI-ITEM-1`; an item From took in from a third release keeps
//     its own qualifier), and those items are added to the heading change
//     ids of the section it belongs to; a section From names no item for
//     takes the nearest ancestor's, else the change is written plain;
//  3. the `PRM`'s `takenIn` gets `{version, date, changeItems, how}`;
//  4. the document-set checks (SyncReport) run over the merged set;
//  5. every taken-in path is set against req.Impact — the overlap report.
//
// Refused (*SpecTakeInRefusal, nothing changed): `noBase`, `pastPhase3`,
// `notReleased`, `wrongDirection`, `baseMismatch` (the base is not in both
// base chains, walked through req.Others), `prmInvalid`. A version taken in
// already answers AlreadyTakenIn.
func TakeIn(model *SpecModel, req SpecTakeInRequest) (*SpecTakeInResult, error) {
	rel, err := tkinReleaseOfPrm(model, req.Release.Prm, "the release")
	if err != nil {
		return nil, err
	}
	frm, err := tkinReleaseOfPrm(model, req.From.Prm, "the release taken in")
	if err != nil {
		return nil, err
	}
	bas, err := tkinReleaseOfPrm(model, req.Base.Prm, "the base")
	if err != nil {
		return nil, err
	}
	version := tkinStrOr(frm.Version, "")

	if tkinIs(rel.Kind, "initial") {
		return nil, &SpecTakeInRefusal{SpecTakeInRefusalNoBase,
			"the initial development has no base release to take in against"}
	}
	if req.Phase != nil && *req.Phase > 3 {
		return nil, &SpecTakeInRefusal{SpecTakeInRefusalPastPhase3, "the release is in Phase " +
			strconv.Itoa(*req.Phase) + ", past Phase 3: replay " + version + " with tomspecs :spec-replay instead"}
	}
	if !tkinIs(frm.Status, "released") {
		return nil, &SpecTakeInRefusal{SpecTakeInRefusalNotReleased,
			version + " is " + tkinStrOr(frm.Status, "without a status") + ", not released"}
	}
	if !TakeInFlowsForward(*frm, *rel) {
		return nil, &SpecTakeInRefusal{SpecTakeInRefusalWrongDirection, "results flow forward only: " +
			tkinStrOr(frm.Kind, "null") + " " + version + " does not flow into the " + tkinStrOr(rel.Kind, "null") +
			" " + tkinStrOr(rel.Version, "null") +
			" (a patch or emergency into the minor of its major, the production line into the major)"}
	}
	byVersion := map[string]*SpecReleasePart{}
	var parts []*SpecReleasePart
	for _, d := range req.Others {
		p, err := tkinReleaseOfPrm(model, d, "a release")
		if err != nil {
			return nil, err
		}
		parts = append(parts, p)
	}
	parts = append(parts, bas, frm, rel)
	for _, p := range parts {
		if p.Version != nil {
			byVersion[*p.Version] = p
		}
	}
	inChain := func(p *SpecReleasePart) bool {
		seen := map[string]bool{}
		for b := p.Base; b != nil && *b != "" && !seen[*b]; {
			seen[*b] = true
			if bas.Version != nil && *b == *bas.Version {
				return true
			}
			next, ok := byVersion[*b]
			if !ok {
				break
			}
			b = next.Base
		}
		return false
	}
	if !inChain(rel) || !inChain(frm) {
		which := version
		if !inChain(rel) {
			which = "the release " + tkinStrOr(rel.Version, "null")
		}
		return nil, &SpecTakeInRefusal{SpecTakeInRefusalBaseMismatch, "the base " + tkinStrOr(bas.Version, "null") +
			" is not in the base chain of " + which}
	}
	for _, t := range rel.TakenIn {
		if tkinIs(t.Version, version) {
			return &SpecTakeInResult{Version: version, AlreadyTakenIn: true}, nil
		}
	}

	refl := NewSpecReflection(model)
	rootOf := func(d *SpecDocument) string {
		for _, r := range model.Roots {
			if d.HasValuesUnder(refl.RootSegment(r)) {
				return r.Type
			}
		}
		return model.Roots[0].Type
	}
	byRoot := func(docs []SpecNamedDocument) map[string]SpecNamedDocument {
		out := map[string]SpecNamedDocument{}
		for _, d := range docs {
			out[rootOf(d.Document)] = d
		}
		return out
	}
	rb, fb, bb := byRoot(req.Release.Documents), byRoot(req.From.Documents), byRoot(req.Base.Documents)

	qualify := func(item string) string {
		if strings.Contains(item, ":") {
			return item
		}
		return version + ":" + item
	}
	out := append([]SpecNamedDocument{}, req.Release.Documents...)
	setOut := func(name string, doc *SpecDocument) {
		for i := range out {
			if out[i].Name == name {
				out[i].Document = doc
				return
			}
		}
		out = append(out, SpecNamedDocument{Name: name, Document: doc})
	}
	result := &SpecTakeInResult{Version: version}
	rootSet := map[string]bool{}
	for r := range rb {
		rootSet[r] = true
	}
	for r := range fb {
		rootSet[r] = true
	}
	roots := make([]string, 0, len(rootSet))
	for r := range rootSet {
		roots = append(roots, r)
	}
	sort.Slice(roots, func(i, j int) bool { return lessUTF16(roots[i], roots[j]) })
	for _, root := range roots {
		name := ""
		ours, theirs, base := NewSpecDocument(), NewSpecDocument(), NewSpecDocument()
		if d, ok := rb[root]; ok {
			name, ours = d.Name, d.Document
		} else {
			name = fb[root].Name
		}
		if d, ok := fb[root]; ok {
			theirs = d.Document
		}
		if d, ok := bb[root]; ok {
			base = d.Document
		}
		r, err := MergeThreeWay(base, ours, theirs, SpecThreeWayOptions{
			Model: model, OursLabel: "release", TheirsLabel: "take_in", View: ReleaseCleanText,
			ConflictKeepsOurs: true, KeepOurChangeIds: true,
		})
		if err != nil {
			return nil, err
		}
		if err := tkinTakeDocument(model, refl, name, ours, theirs, r, qualify, req, result); err != nil {
			return nil, err
		}
		result.Merges = append(result.Merges, SpecTakeInMerge{Name: name, Report: r.Report})
		if !tkinSameDocument(r.Merged, ours) {
			setOut(name, r.Merged)
			result.Changed = append(result.Changed, name)
		}
	}

	// The take-in recorded in the PRM.
	prm := NewSpecDocument()
	prm.LoadJSON(req.Release.Prm.ToJSON())
	kindName := tkinStrOr(frm.Kind, "release")
	if _, err := tkinAddReleaseEntry(model, prm, "takenIn",
		strings.ToUpper(kindName[:1])+kindName[1:]+" "+version+" taken in",
		[]tkinValue{{"version", &version}, {"date", &req.Date}, {"changeItems", tkinItemsOf(result.Marks)},
			{"how", twmStrPtr("tomspecs :spec-take-in")}}); err != nil {
		return nil, err
	}

	// The document-set checks over the merged set.
	set, err := NewSpecDocumentSet(model, append(append([]SpecNamedDocument{}, out...),
		SpecNamedDocument{Name: "prm.tomspecs.yaml", Document: prm}))
	if err != nil {
		if _, ok := err.(*SpecDocumentSetError); ok {
			return nil, &SpecTakeInRefusal{SpecTakeInRefusalPrmInvalid,
				"the merged documents do not form a set: " + err.Error()}
		}
		return nil, err
	}
	result.Checks = SyncReport(set, nil).ToOrderedJSON()

	// The overlap with the impact set.
	if req.Impact != nil {
		impact, _ := req.Impact.(*YamlMap)
		for _, key := range []string{"written", "reliedOn"} {
			var rows []interface{}
			if impact != nil {
				rows, _ = impact.GetOr(key).([]interface{})
			}
			for _, row := range rows {
				rm, ok := row.(*YamlMap)
				if !ok {
					continue
				}
				section, ok := rm.GetOr("path").(string)
				if !ok {
					continue
				}
				for _, p := range result.ChangedPaths {
					if tkinMeets(p.Path, section) {
						result.Overlaps = append(result.Overlaps, SpecTakeInOverlap{p.Path,
							strings.Split(p.Path, "/")[0], key, section})
					}
				}
			}
		}
	}
	result.ImpactChecked = req.Impact != nil
	result.Documents = out
	result.Prm = prm
	return result, nil
}

// tkinSameDocument reports whether a and b hold the same values.
func tkinSameDocument(a, b *SpecDocument) bool {
	x, _ := json.Marshal(a.ToJSON())
	y, _ := json.Marshal(b.ToJSON())
	return string(x) == string(y)
}

// tkinTakeDocument writes the changes the merge r took from theirs into its
// merged document as release change marks, and records them in result.
func tkinTakeDocument(model *SpecModel, refl *SpecReflection, name string, ours, theirs *SpecDocument,
	r *SpecThreeWayResult, qualify func(string) string, req SpecTakeInRequest, result *SpecTakeInResult) error {
	merged := r.Merged
	theirCanon := newMergeCanonicalPaths(theirs, refl)
	theirIDs := newTwmSide(theirs, refl).byID
	oursCanon := newMergeCanonicalPaths(ours, refl)
	oursIDs := newTwmSide(ours, refl).byID
	mergedCanon := newMergeCanonicalPaths(merged, refl)

	// pathIn is the path in a document of the node at merged path.
	pathIn := func(path string, canon *mergeCanonicalPaths, ids map[string]string) (string, bool) {
		c := mergedCanon.of(path)
		if direct, ok := canon.pathOf(c); ok {
			return direct, true
		}
		m := tkinCanonTailRE.FindStringSubmatch(c)
		if m == nil {
			return "", false
		}
		at, ok := ids[m[1]]
		if !ok {
			return "", false
		}
		item, ok := canon.pathOf(at)
		if !ok {
			return "", false
		}
		return item + m[2], true
	}
	// itemsAt is the qualified items of the section at their section path,
	// or its nearest ancestor naming any.
	itemsAt := func(section string, ok bool) []string {
		if !ok {
			return nil
		}
		for s := section; s != ""; {
			if ids, _ := theirs.Changes(s); len(ids) > 0 {
				out := make([]string, len(ids))
				for i, x := range ids {
					out[i] = qualify(x)
				}
				return out
			}
			// An item's parent is its list (`<list>-<n>`), a list's or a
			// section's the section above.
			var parent string
			if tkinItemTailRE.MatchString(s) {
				parent = tkinListOfItem(s)
			} else {
				parent = SpecParentPath(s)
			}
			if parent == s {
				break
			}
			s = parent
		}
		return nil
	}
	writer := func(items []string) (*SpecChangeWriter, error) {
		if len(items) == 0 {
			return nil, nil
		}
		return NewSpecChangeWriter(merged, SpecChangeContext{ChangeItems: items, Author: req.Author, At: req.At},
			model, req.Schemas, nil)
	}
	record := func(items []string, path string) error {
		w, err := writer(items)
		if err != nil {
			return err
		}
		if w != nil {
			w.RecordChange(path)
		}
		return nil
	}
	mark := func(path string, field *string, kind string, items []string) {
		if items == nil {
			items = []string{}
		}
		result.Marks = append(result.Marks, SpecTakeInMark{Document: name, Path: path, Field: field, Kind: kind,
			Items: items})
		result.ChangedPaths = append(result.ChangedPaths, SpecTakeInPath{name, path})
	}

	// Items added from theirs: their heading change ids qualified.
	for _, a := range r.Report.Added {
		if a.From != "theirs" {
			continue
		}
		for _, p := range merged.ChangesPaths() {
			if mergeUnder(p, a.Path) {
				ids, _ := merged.Changes(p)
				q := make([]string, len(ids))
				for i, x := range ids {
					q[i] = qualify(x)
				}
				merged.SetChanges(p, q)
			}
		}
		items := itemsAt(pathIn(a.Path, theirCanon, theirIDs))
		if err := record(items, a.Path); err != nil {
			return err
		}
		mark(a.Path, nil, "added", items)
	}
	// Items removed or moved by theirs: recorded on the list or the item.
	for _, x := range r.Report.Removed {
		if x.From != "theirs" {
			continue
		}
		list := tkinListOfItem(x.Path)
		section, ok := pathIn(list, theirCanon, theirIDs)
		if !ok {
			section, ok = list, true
		}
		items := itemsAt(section, ok)
		at, ok := pathIn(list, mergedCanon, newTwmSide(merged, refl).byID)
		if !ok {
			at = list
		}
		if err := record(items, at); err != nil {
			return err
		}
		mark(x.Path, nil, "removed", items)
	}
	for _, x := range r.Report.Moved {
		if x.From != "theirs" {
			continue
		}
		items := itemsAt(pathIn(x.Path, theirCanon, theirIDs))
		if err := record(items, x.Path); err != nil {
			return err
		}
		mark(x.Path, nil, "moved", items)
	}
	mergedCanon = newMergeCanonicalPaths(merged, refl)
	// Values taken from theirs: written as marks against the release's.
	added := map[string]bool{}
	for _, a := range r.Report.Added {
		if a.From == "theirs" {
			added[a.Path] = true
		}
	}
	for _, v := range r.Report.Merged {
		if v.From != "theirs" || mergeUnderAny(v.Path, added) {
			continue
		}
		field := ""
		if v.Field != nil {
			field = *v.Field
		}
		if field == "headline" {
			field = KSpecHeadlineField
		}
		section := SpecChangeSectionOf(v.Path)
		if field == KSpecHeadlineField {
			section = v.Path
		}
		items := itemsAt(pathIn(section, theirCanon, theirIDs))
		mark(v.Path, v.Field, v.Kind, items)
		w, err := writer(items)
		if err != nil {
			return err
		}
		if w == nil {
			continue
		}
		if field == "codeSpec" || field == "units" || field == "changes" {
			w.RecordChange(section)
			continue
		}
		textual := field == KSpecHeadlineField || mergeIsText(refl, v.Path, field)
		if !textual {
			w.RecordChange(section)
			continue
		}
		read := func(d *SpecDocument, p string, ok bool) string {
			if !ok {
				return ""
			}
			switch field {
			case KSpecHeadlineField:
				return d.HeadlineOr(p)
			case "":
				return d.ContentOr(p)
			}
			return d.FormFieldOr(p, field)
		}
		taken := read(merged, v.Path, true)
		op, ok := pathIn(v.Path, oursCanon, oursIDs)
		earlier := read(ours, op, ok)
		// Back to the release's value, then their value written over it.
		switch field {
		case KSpecHeadlineField:
			merged.SetHeadline(v.Path, earlier)
		case "":
			if err := merged.SetContent(v.Path, earlier); err != nil {
				return err
			}
		default:
			merged.SetFormField(v.Path, field, earlier)
		}
		if _, err := w.SetValue(v.Path, field, taken); err != nil {
			return err
		}
	}
	return nil
}

// tkinItemsOf is the qualified items marks name, each once in the order they
// first appear, comma-separated; nil when they name none.
func tkinItemsOf(marks []SpecTakeInMark) *string {
	var items []string
	seen := map[string]bool{}
	for _, m := range marks {
		for _, i := range m.Items {
			if !seen[i] {
				seen[i] = true
				items = append(items, i)
			}
		}
	}
	if len(items) == 0 {
		return nil
	}
	s := strings.Join(items, ", ")
	return &s
}

// tkinReleaseClass is the class of the `PRM` root's release part.
func tkinReleaseClass(model *SpecModel, refl *SpecReflection) (*SpecRoot, *SpecField, *SpecClass) {
	var root *SpecRoot
	for _, r := range model.Roots {
		if r.SectionID == SpecReleasePrmRootSectionID {
			root = r
			break
		}
	}
	if root == nil {
		return nil, nil, nil
	}
	cls := refl.ClassNamed(root.Type)
	if cls == nil {
		return root, nil, nil
	}
	release := cls.FieldNamed("release")
	if release == nil {
		return root, nil, nil
	}
	return root, release, refl.ClassNamed(release.Type)
}

// tkinReleaseList is the path of the `PRM`'s release part list member
// (`takenIn`, `replays`, `owedReplays`).
func tkinReleaseList(model *SpecModel, member string) string {
	refl := NewSpecReflection(model)
	root, release, relClass := tkinReleaseClass(model, refl)
	segs := []string{"", "release", member}
	if root != nil {
		segs[0] = refl.RootSegment(root)
	}
	if release != nil {
		segs[1] = refl.FieldSegment(release)
	}
	if relClass != nil {
		if list := relClass.FieldNamed(member); list != nil {
			segs[2] = refl.FieldSegment(list)
		}
	}
	return strings.Join(segs, "/")
}

// tkinReleaseEntryForm is the form segment of an entry of the release part's
// list member.
func tkinReleaseEntryForm(model *SpecModel, member string) string {
	refl := NewSpecReflection(model)
	_, _, relClass := tkinReleaseClass(model, refl)
	var entry *SpecClass
	if relClass != nil {
		if list := relClass.FieldNamed(member); list != nil {
			entry = refl.ClassNamed(list.ElementType)
		}
	}
	form := mergeClassField(entry, "content", SpecFieldKindForm)
	if form == nil {
		return "content"
	}
	return refl.FieldSegment(form)
}

// tkinValue is one form value of a release entry; nil Value leaves it out.
type tkinValue struct {
	Field string
	Value *string
}

var (
	tkinLstTailRE     = regexp.MustCompile(`-LST$`)
	tkinPatternTailRE = regexp.MustCompile(`-?x+$`)
)

// tkinAddReleaseEntry adds an entry to the release part's list member of prm:
// its id the next number of the list's pattern, its headline, its form
// values. Answers the entry's path.
func tkinAddReleaseEntry(model *SpecModel, prm *SpecDocument, member, headline string,
	values []tkinValue) (string, error) {
	listPath := tkinReleaseList(model, member)
	pattern := ""
	if res := NewSpecReflection(model).Resolve(listPath); res != nil && res.Field != nil {
		pattern = res.Field.SectionIDPattern
	}
	var stem string
	if pattern == "" {
		segs := strings.Split(listPath, "/")
		stem = tkinLstTailRE.ReplaceAllString(segs[len(segs)-1], "")
	} else {
		stem = tkinPatternTailRE.ReplaceAllString(pattern, "")
	}
	idRE := regexp.MustCompile("^" + regexp.QuoteMeta(stem) + "-([0-9]+)$")
	next := 1
	for _, item := range prm.ListItems(listPath) {
		id, _ := prm.ItemSectionID(item)
		if m := idRE.FindStringSubmatch(id); m != nil {
			if n, _ := strconv.Atoi(m[1]); n >= next {
				next = n + 1
			}
		}
	}
	if count := len(prm.ListItems(listPath)) + 1; count > next {
		next = count
	}
	item, err := prm.AddListItemWithSectionID(listPath, stem+"-"+strconv.Itoa(next))
	if err != nil {
		return "", err
	}
	prm.SetHeadline(item, headline)
	form := item + "/" + tkinReleaseEntryForm(model, member)
	for _, v := range values {
		if v.Value != nil {
			prm.SetFormField(form, v.Field, *v.Value)
		}
	}
	return item, nil
}

// tkinListOfItem is the list path of the item at item (`<list>-<n>`).
func tkinListOfItem(item string) string { return tkinItemTailRE.ReplaceAllString(item, "") }

// tkinMeets reports whether a and b meet: one is the other, or lies under it
// — a list's items (`<list>-<n>`) under the list.
func tkinMeets(a, b string) bool {
	under := func(x, y string) bool {
		if x == y || strings.HasPrefix(x, y+"/") || !strings.HasPrefix(x, y+"-") {
			return x == y || strings.HasPrefix(x, y+"/")
		}
		rest := x[len(y)+1:]
		k := 0
		for k < len(rest) && rest[k] >= '0' && rest[k] <= '9' {
			k++
		}
		return k > 0 && (k == len(rest) || rest[k] == '/')
	}
	return under(a, b) || under(b, a)
}

// tkinStrs is items as a JSON list.
func tkinStrs(items []string) []interface{} {
	out := make([]interface{}, len(items))
	for i, s := range items {
		out[i] = s
	}
	return out
}
