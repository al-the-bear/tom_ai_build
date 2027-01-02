package somruntime

// spec_impact_set.go — the impact set of a release's change set (RC-T4,
// `tom_specs_release_cycles.md` §RCY-PTH-P0): the impact walk's rows with
// the change analyst's verdicts, turned into the sections a release
// **writes** and **relies on**, the CodeSpecs areas and IR documents they
// route to, the tests mapped to them and the code citing them — per change
// item and in total, with the size measure.
//
// The verdicts are given **per subtree** (TD-21): a verdict on a path
// applies to everything below it unless a deeper path overrides it, for the
// change items it names (all of the file's when it names none). They live in
// the release folder's `impact/verdicts.yaml` (ReadSpecImpactVerdicts);
// `impact/evaluation.md` is generated from them (ImpactEvaluationMarkdown).
//
// ImpactSet is pure: the walk, the verdicts, the area catalogue and — where
// the release has reached them — the extracts, the back-link index and the
// test mapping are given to it. Reading and writing files is the caller's
// (`tomspecs :spec-impact-set`).

import (
	"regexp"
	"strings"
)

// ImpactSetFormat is the format of the impact set file.
const ImpactSetFormat = "impact-set"

// ImpactSetFormatVersion is the impact set file's format version.
const ImpactSetFormatVersion = 1

// SpecImpactVerdictKind is a verdict of the change analyst.
type SpecImpactVerdictKind string

const (
	// SpecImpactVerdictAffected: the change items write the section.
	SpecImpactVerdictAffected SpecImpactVerdictKind = "affected"
	// SpecImpactVerdictNeeded: the change items read the section without
	// writing it.
	SpecImpactVerdictNeeded SpecImpactVerdictKind = "needed"
	// SpecImpactVerdictUnaffected: the change items do not touch the section.
	SpecImpactVerdictUnaffected SpecImpactVerdictKind = "unaffected"
)

// SpecImpactSetRefusalCode is why verdicts or a test mapping are not read.
type SpecImpactSetRefusalCode string

const (
	// SpecImpactSetRefusalVerdictsInvalid: the verdicts file does not read as
	// the verdicts shape.
	SpecImpactSetRefusalVerdictsInvalid SpecImpactSetRefusalCode = "verdictsInvalid"
	// SpecImpactSetRefusalTestsMapInvalid: the test mapping does not read as
	// its shape.
	SpecImpactSetRefusalTestsMapInvalid SpecImpactSetRefusalCode = "testsMapInvalid"
)

// SpecImpactSetRefusal is input ReadSpecImpactVerdicts or ReadImpactTestsMap
// does not take.
type SpecImpactSetRefusal struct {
	Code    SpecImpactSetRefusalCode
	Message string
}

func (e *SpecImpactSetRefusal) Error() string {
	return "SpecImpactSetRefusal(" + string(e.Code) + "): " + e.Message
}

// ToJSON is the canonical JSON form.
func (e *SpecImpactSetRefusal) ToJSON() *YamlMap {
	return isetObj("code", string(e.Code), "message", e.Message)
}

// SpecImpactVerdict is one verdict: a path and everything below it, for some
// change items.
type SpecImpactVerdict struct {
	// Path is the document path the verdict is given on.
	Path string
	// Verdict as written (`affected`, `needed`, `unaffected`); anything else
	// is the finding `invalidVerdict`.
	Verdict string
	// ChangeItems it is given for; nil: every change item of the file.
	ChangeItems []string
	// Reason is why, in words (carried into `evaluation.md`); nil: none.
	Reason *string
}

// ToJSON is the canonical JSON form.
func (v SpecImpactVerdict) ToJSON() *YamlMap {
	m := isetObj("path", v.Path, "verdict", v.Verdict)
	if v.ChangeItems != nil {
		m.Set("changeItems", isetStrs(v.ChangeItems))
	}
	if v.Reason != nil {
		m.Set("reason", *v.Reason)
	}
	return m
}

// SpecImpactVerdicts are the change analyst's verdicts
// (`impact/verdicts.yaml`): `changeItems` (the change set judged) and
// `verdicts` (`path`, `verdict`, optional `changeItems` and `reason`).
type SpecImpactVerdicts struct {
	// ChangeItems are the change items judged, in order.
	ChangeItems []string
	// Verdicts in the file's order.
	Verdicts []SpecImpactVerdict
}

// ToJSON is the canonical JSON form.
func (v *SpecImpactVerdicts) ToJSON() *YamlMap {
	out := make([]interface{}, len(v.Verdicts))
	for i, x := range v.Verdicts {
		out[i] = x.ToJSON()
	}
	return isetObj("changeItems", isetStrs(v.ChangeItems), "verdicts", out)
}

// isetParseLine is the refusal text of a YAML text that does not parse: the
// parser's message is its own and differs between runtimes; the line is the
// contract.
func isetParseLine(p *SpecEmbeddedParse) string {
	line := p.Errors[0].Line
	if line == 0 {
		return "the YAML does not parse"
	}
	return "the YAML does not parse at line " + itoa(line)
}

// isetStringList reads v as a list of strings (nil for none); ok false when
// it is no list of strings.
func isetStringList(v interface{}) ([]string, bool) {
	if v == nil {
		return []string{}, true
	}
	l, ok := v.([]interface{})
	if !ok {
		return nil, false
	}
	out := make([]string, 0, len(l))
	for _, e := range l {
		s, ok := e.(string)
		if !ok {
			return nil, false
		}
		out = append(out, s)
	}
	return out, true
}

// ReadSpecImpactVerdicts reads the verdicts of the YAML text. A
// *SpecImpactSetRefusal (`verdictsInvalid`) when it does not read.
func ReadSpecImpactVerdicts(text string) (*SpecImpactVerdicts, error) {
	invalid := func(why string) error {
		return &SpecImpactSetRefusal{SpecImpactSetRefusalVerdictsInvalid, "the verdicts do not read: " + why}
	}
	parsed := ParseEmbeddedYaml(text)
	if len(parsed.Errors) > 0 {
		return nil, invalid(isetParseLine(parsed))
	}
	value, ok := parsed.Value.(*YamlMap)
	if !ok {
		return nil, invalid("the file is no map")
	}
	items, ok := isetStringList(value.GetOr("changeItems"))
	if !ok {
		return nil, invalid("changeItems is no list of strings")
	}
	list, ok := value.GetOr("verdicts").([]interface{})
	if !ok {
		return nil, invalid("verdicts is no list")
	}
	verdicts := []SpecImpactVerdict{}
	for i, raw := range list {
		n := itoa(i + 1)
		e, ok := raw.(*YamlMap)
		if !ok {
			return nil, invalid("verdict " + n + " has no path or no verdict")
		}
		path, ok1 := e.GetOr("path").(string)
		verdict, ok2 := e.GetOr("verdict").(string)
		if !ok1 || !ok2 {
			return nil, invalid("verdict " + n + " has no path or no verdict")
		}
		v := SpecImpactVerdict{Path: path, Verdict: verdict}
		if r := e.GetOr("reason"); r != nil {
			s, ok := r.(string)
			if !ok {
				return nil, invalid("verdict " + n + ": reason is no text")
			}
			v.Reason = &s
		}
		if ci := e.GetOr("changeItems"); ci != nil {
			l, ok := isetStringList(ci)
			if !ok {
				return nil, invalid("verdict " + n + ": changeItems is no list of strings")
			}
			v.ChangeItems = l
		}
		verdicts = append(verdicts, v)
	}
	return &SpecImpactVerdicts{ChangeItems: items, Verdicts: verdicts}, nil
}

// SpecImpactTestMapping is one test of the Phase 5 test mapping and the
// sections it tests.
type SpecImpactTestMapping struct {
	// Test is the test (its name or file).
	Test string
	// Sections it tests: document paths or section ids.
	Sections []string
}

// ReadImpactTestsMap reads the test mapping of the YAML (or JSON) text
// (`tests:` a list of `{test, sections}`). A *SpecImpactSetRefusal
// (`testsMapInvalid`) when it does not read.
func ReadImpactTestsMap(text string) ([]SpecImpactTestMapping, error) {
	invalid := func(why string) error {
		return &SpecImpactSetRefusal{SpecImpactSetRefusalTestsMapInvalid, "the test mapping does not read: " + why}
	}
	parsed := ParseEmbeddedYaml(text)
	if len(parsed.Errors) > 0 {
		return nil, invalid(isetParseLine(parsed))
	}
	value, ok := parsed.Value.(*YamlMap)
	var tests []interface{}
	if ok {
		tests, ok = value.GetOr("tests").([]interface{})
	}
	if !ok {
		return nil, invalid("it has no tests list")
	}
	out := []SpecImpactTestMapping{}
	for _, raw := range tests {
		e, ok := raw.(*YamlMap)
		var test string
		var sections []string
		if ok {
			test, ok = e.GetOr("test").(string)
		}
		if ok {
			_, isList := e.GetOr("sections").([]interface{})
			sections, ok = isetStringList(e.GetOr("sections"))
			ok = ok && isList
		}
		if !ok {
			return nil, invalid("a test has no name or no list of sections")
		}
		out = append(out, SpecImpactTestMapping{Test: test, Sections: sections})
	}
	return out, nil
}

// SpecImpactFindingCode is what is wrong with the verdicts against the walk.
type SpecImpactFindingCode string

const (
	// SpecImpactFindingMissingVerdict: a section of the walk without a
	// verdict for a change item (the topmost such section is named).
	SpecImpactFindingMissingVerdict SpecImpactFindingCode = "missingVerdict"
	// SpecImpactFindingUnknownPath: a verdict on a path the walk does not hold.
	SpecImpactFindingUnknownPath SpecImpactFindingCode = "unknownPath"
	// SpecImpactFindingInvalidVerdict: a verdict that is none of `affected`,
	// `needed`, `unaffected`.
	SpecImpactFindingInvalidVerdict SpecImpactFindingCode = "invalidVerdict"
	// SpecImpactFindingUnknownChangeItem: a verdict naming a change item the
	// file does not judge.
	SpecImpactFindingUnknownChangeItem SpecImpactFindingCode = "unknownChangeItem"
	// SpecImpactFindingDuplicateVerdict: two verdicts on one path for one
	// change item.
	SpecImpactFindingDuplicateVerdict SpecImpactFindingCode = "duplicateVerdict"
	// SpecImpactFindingNoChangeItems: no change item is judged.
	SpecImpactFindingNoChangeItems SpecImpactFindingCode = "noChangeItems"
)

// SpecImpactFinding is one finding of ImpactSet: the set is not written
// while there is one.
type SpecImpactFinding struct {
	Code SpecImpactFindingCode
	// Path it concerns; nil for the file as a whole.
	Path        *string
	ChangeItems []string
	Message     string
}

// ToJSON is the canonical JSON form.
func (f SpecImpactFinding) ToJSON() *YamlMap {
	var path interface{}
	if f.Path != nil {
		path = *f.Path
	}
	return isetObj("code", string(f.Code), "path", path, "changeItems", isetStrs(f.ChangeItems),
		"message", f.Message)
}

// SpecImpactSet is what ImpactSet answers.
type SpecImpactSet struct {
	// Findings; the set is written only without any.
	Findings []SpecImpactFinding
	// Data is the impact set (the file's value); nil with findings.
	Data *YamlMap
}

// ToJSON is the canonical JSON form.
func (s *SpecImpactSet) ToJSON() *YamlMap {
	f := make([]interface{}, len(s.Findings))
	for i, x := range s.Findings {
		f[i] = x.ToJSON()
	}
	var data interface{}
	if s.Data != nil {
		data = s.Data
	}
	return isetObj("findings", f, "set", data)
}

// isetCovers reports whether the path section holds path: the path itself,
// a path below it, or (a list) one of its items and below.
func isetCovers(section, path string) bool {
	if path == section || strings.HasPrefix(path, section+"/") {
		return true
	}
	if !strings.HasPrefix(path, section+"-") {
		return false
	}
	k := len(section) + 1
	start := k
	for k < len(path) && path[k] >= '0' && path[k] <= '9' {
		k++
	}
	return k > start && (k == len(path) || path[k] == '/')
}

var isetCamelBoundary = regexp.MustCompile(`([a-z0-9])([A-Z])`)

// CodeSpecsIrDocument is the IR document of area:
// `<CE-CODE>_<canonical id in snake case>.ir.yaml` (`CE-DB_data_access.ir.yaml`).
func CodeSpecsIrDocument(area *CodeSpecsArea) string {
	snake := strings.ToLower(isetCamelBoundary.ReplaceAllString(area.CanonicalID, "${1}_${2}"))
	return area.Code + "_" + snake + ".ir.yaml"
}

type isetRow struct {
	row      SpecImpactRow
	root     string
	verdicts map[string]SpecImpactVerdictKind
}

func (r *isetRow) ownID() string {
	parts := strings.Split(r.row.Chain, " > ")
	return parts[len(parts)-1]
}

func (r *isetRow) identified() bool {
	return r.row.Kind == SpecImpactRowKindItem || r.row.Kind == SpecImpactRowKindRoot
}

func (r *isetRow) itemsWith(kind SpecImpactVerdictKind, order []string) []string {
	out := []string{}
	for _, i := range order {
		if v, ok := r.verdicts[i]; ok && v == kind {
			out = append(out, i)
		}
	}
	return out
}

// SpecImpactSetInput are the inputs of ImpactSet.
type SpecImpactSetInput struct {
	// Walk is the impact walk (SpecImpactWalk).
	Walk []SpecImpactRootWalk
	// Verdicts are the change analyst's verdicts.
	Verdicts *SpecImpactVerdicts
	// Catalog is the CodeSpecs area catalogue.
	Catalog *CodeSpecsAreaCatalog
	// Extracts are the release's CodeSpecs extracts; nil: not reached yet
	// (an empty non-nil slice is extracts without entries).
	Extracts []*CodeSpecsExtract
	// Backlinks is the back-link index (`codespecs-backlinks`); nil: none.
	Backlinks *YamlMap
	// Tests is the test mapping; nil: none (an empty non-nil slice is a
	// mapping without tests).
	Tests []SpecImpactTestMapping
	// Product and Version name the release; nil: none.
	Product, Version *string
}

type isetValid struct {
	v     SpecImpactVerdict
	kind  SpecImpactVerdictKind
	items []string
}

// isetOrdered is an insertion-ordered map of names to rows.
type isetOrdered struct {
	keys []string
	rows map[string][]*isetRow
}

func (o *isetOrdered) put(k string, rows []*isetRow) {
	if o.rows == nil {
		o.rows = map[string][]*isetRow{}
	}
	if _, ok := o.rows[k]; !ok {
		o.keys = append(o.keys, k)
	}
	o.rows[k] = rows
}

func isetContains(list []string, s string) bool {
	for _, x := range list {
		if x == s {
			return true
		}
	}
	return false
}

func isetHasRow(list []*isetRow, r *isetRow) bool {
	for _, x := range list {
		if x == r {
			return true
		}
	}
	return false
}

// ImpactSet is the impact set of the walk under the verdicts:
//
//  1. the verdicts are checked against the walk (`unknownPath`,
//     `invalidVerdict`, `unknownChangeItem`, `duplicateVerdict`,
//     `noChangeItems`), and every row gets, per change item, the verdict of
//     the deepest verdict path above it (a verdict on a list covers its
//     items); a row without one is `missingVerdict` (the topmost such row);
//     with any finding nothing else is answered;
//  2. **written**: the rows some change item gives `affected`; **relied
//     on**: the rows some gives `needed` and none `affected`;
//  3. **areas**: the CodeSpecs areas the rows route to, with their IR
//     documents;
//  4. **tests**: the mapped tests whose sections name a row;
//  5. **code**: the declarations of the back-link index citing a row;
//  6. per change item the same;
//  7. the size measure (`measure`): the subtrees written — one per
//     `affected` verdict —, the sections and documents written, and the new
//     documents (written, but absent from the project).
func ImpactSet(in SpecImpactSetInput) *SpecImpactSet {
	findings := []SpecImpactFinding{}
	rows := []*isetRow{}
	for _, w := range in.Walk {
		for _, r := range w.Rows {
			rows = append(rows, &isetRow{row: r, root: w.SectionID, verdicts: map[string]SpecImpactVerdictKind{}})
		}
	}
	paths := map[string]bool{}
	for _, r := range rows {
		paths[r.row.Path] = true
	}
	strp := func(s string) *string { return &s }

	// 1. The verdicts.
	items := append([]string{}, in.Verdicts.ChangeItems...)
	if len(items) == 0 {
		for _, v := range in.Verdicts.Verdicts {
			for _, i := range v.ChangeItems {
				if !isetContains(items, i) {
					items = append(items, i)
				}
			}
		}
	}
	if len(items) == 0 {
		findings = append(findings, SpecImpactFinding{SpecImpactFindingNoChangeItems, nil, []string{},
			"the verdicts judge no change item"})
	}
	valid := []isetValid{}
	seen := map[string]map[string]bool{}
	for _, v := range in.Verdicts.Verdicts {
		var kind SpecImpactVerdictKind
		known := false
		for _, k := range []SpecImpactVerdictKind{SpecImpactVerdictAffected, SpecImpactVerdictNeeded,
			SpecImpactVerdictUnaffected} {
			if string(k) == v.Verdict {
				kind, known = k, true
			}
		}
		its := v.ChangeItems
		if its == nil {
			its = items
		}
		ok := true
		if !paths[v.Path] {
			findings = append(findings, SpecImpactFinding{SpecImpactFindingUnknownPath, strp(v.Path), its,
				"the walk holds no section " + v.Path})
			ok = false
		}
		if !known {
			findings = append(findings, SpecImpactFinding{SpecImpactFindingInvalidVerdict, strp(v.Path), its,
				"\"" + v.Verdict + "\" is none of affected, needed, unaffected"})
			ok = false
		}
		unknown := []string{}
		for _, i := range its {
			if !isetContains(items, i) {
				unknown = append(unknown, i)
			}
		}
		if len(unknown) > 0 {
			findings = append(findings, SpecImpactFinding{SpecImpactFindingUnknownChangeItem, strp(v.Path), unknown,
				"the verdict on " + v.Path + " names " + strings.Join(unknown, ", ") +
					", which the file does not judge"})
			ok = false
		}
		before := seen[v.Path]
		if before == nil {
			before = map[string]bool{}
			seen[v.Path] = before
		}
		twice := []string{}
		for _, i := range its {
			if before[i] {
				twice = append(twice, i)
			}
		}
		for _, i := range its {
			before[i] = true
		}
		if len(twice) > 0 {
			findings = append(findings, SpecImpactFinding{SpecImpactFindingDuplicateVerdict, strp(v.Path), twice,
				v.Path + " has two verdicts for " + strings.Join(twice, ", ")})
			ok = false
		}
		if ok {
			valid = append(valid, isetValid{v, kind, its})
		}
	}

	missing := []string{}
	for _, r := range rows {
		lacking := []string{}
		for _, i := range items {
			var best *isetValid
			for k := range valid {
				e := &valid[k]
				if !isetContains(e.items, i) || !isetCovers(e.v.Path, r.row.Path) {
					continue
				}
				if best == nil || len(e.v.Path) > len(best.v.Path) {
					best = e
				}
			}
			if best == nil {
				lacking = append(lacking, i)
			} else {
				r.verdicts[i] = best.kind
			}
		}
		if len(lacking) == 0 {
			continue
		}
		covered := false
		for _, m := range missing {
			if isetCovers(m, r.row.Path) {
				covered = true
				break
			}
		}
		if covered {
			continue
		}
		missing = append(missing, r.row.Path)
		findings = append(findings, SpecImpactFinding{SpecImpactFindingMissingVerdict, strp(r.row.Path), lacking,
			r.row.Path + " and the sections below it have no verdict for " + strings.Join(lacking, ", ")})
	}
	if len(findings) > 0 {
		return &SpecImpactSet{Findings: findings}
	}

	// 2. Written and relied on.
	written, relied := []*isetRow{}, []*isetRow{}
	for _, r := range rows {
		if len(r.itemsWith(SpecImpactVerdictAffected, items)) > 0 {
			written = append(written, r)
		}
	}
	for _, r := range rows {
		if len(r.itemsWith(SpecImpactVerdictAffected, items)) == 0 &&
			len(r.itemsWith(SpecImpactVerdictNeeded, items)) > 0 {
			relied = append(relied, r)
		}
	}
	scopedList := append(append([]*isetRow{}, written...), relied...)
	scoped := map[string]bool{}
	for _, r := range scopedList {
		scoped[r.row.Path] = true
	}
	rowItems := func(r *isetRow) []string {
		w := r.itemsWith(SpecImpactVerdictAffected, items)
		if len(w) > 0 {
			return w
		}
		return r.itemsWith(SpecImpactVerdictNeeded, items)
	}
	rowJSON := func(r *isetRow) *YamlMap {
		return isetObj("path", r.row.Path, "root", r.root, "chain", r.row.Chain, "kind", r.row.Kind,
			"routing", r.row.Routing, "routingValues", isetStrs(r.row.RoutingValues),
			"changeItems", isetStrs(rowItems(r)))
	}
	byPath := map[string]*isetRow{}
	for _, r := range rows {
		byPath[r.row.Path] = r
	}
	sectionOf := func(path string) *isetRow {
		p := path
		for {
			if r, ok := byPath[p]; ok {
				return r
			}
			slash := strings.LastIndex(p, "/")
			if slash <= 0 {
				return nil
			}
			p = p[:slash]
		}
	}

	// 3. Areas.
	areaRows := map[string][]*isetRow{}
	areaHit := func(code string, r *isetRow) {
		if !isetHasRow(areaRows[code], r) {
			areaRows[code] = append(areaRows[code], r)
		}
	}
	for _, r := range scopedList {
		if r.row.Routing != "feedsCode" {
			continue
		}
		for _, part := range r.row.RoutingValues {
			for _, a := range in.Catalog.Areas {
				if a.Part == part {
					areaHit(a.Code, r)
				}
			}
		}
	}
	type entryRow struct {
		e *CodeSpecsExtractEntry
		r *isetRow
	}
	entryRows := []entryRow{}
	for _, x := range in.Extracts {
		for k := range x.Entries {
			e := &x.Entries[k]
			r := sectionOf(e.Path)
			if r == nil {
				continue
			}
			entryRows = append(entryRows, entryRow{e, r})
			if scoped[r.row.Path] {
				areaHit(x.Area.Code, r)
			}
		}
	}
	pathsOf := func(hit, among []*isetRow) []interface{} {
		out := []interface{}{}
		for _, r := range among {
			if isetHasRow(hit, r) {
				out = append(out, r.row.Path)
			}
		}
		return out
	}
	itemsOf := func(hit []*isetRow) []interface{} {
		out := []interface{}{}
		for _, i := range items {
			for _, r := range hit {
				if isetContains(rowItems(r), i) {
					out = append(out, i)
					break
				}
			}
		}
		return out
	}

	areas := []interface{}{}
	for _, a := range in.Catalog.Areas {
		hit, ok := areaRows[a.Code]
		if !ok {
			continue
		}
		areas = append(areas, isetObj("area", a.Code, "part", a.Part, "ir", "irspecs/"+CodeSpecsIrDocument(a),
			"written", pathsOf(hit, written), "reliedOn", pathsOf(hit, relied), "changeItems", itemsOf(hit)))
	}

	// 4. Tests.
	testList := []interface{}{}
	testRows := &isetOrdered{}
	for _, t := range in.Tests {
		hit := []*isetRow{}
		for _, r := range scopedList {
			for _, s := range t.Sections {
				if isetCovers(s, r.row.Path) || (r.identified() && r.ownID() == s) {
					hit = append(hit, r)
					break
				}
			}
		}
		if len(hit) == 0 {
			continue
		}
		testRows.put(t.Test, hit)
		testList = append(testList, isetObj("test", t.Test, "written", pathsOf(hit, written),
			"reliedOn", pathsOf(hit, relied), "changeItems", itemsOf(hit)))
	}

	// 5. Code.
	codeList := []interface{}{}
	codeRows := &isetOrdered{}
	var declarations []interface{}
	if in.Backlinks != nil {
		declarations, _ = in.Backlinks.GetOr("declarations").([]interface{})
	}
	for _, raw := range declarations {
		d, _ := raw.(*YamlMap)
		if d == nil {
			d = NewYamlMap()
		}
		tokens := []string{}
		if tl, ok := d.GetOr("tokens").([]interface{}); ok {
			for _, t := range tl {
				tokens = append(tokens, isetDart(t))
			}
		}
		hit := []*isetRow{}
		for _, er := range entryRows {
			if !scoped[er.r.row.Path] || isetHasRow(hit, er.r) {
				continue
			}
			if isetContains(tokens, er.e.SectionID) || isetContains(tokens, er.e.InstanceID) {
				hit = append(hit, er.r)
			}
		}
		for _, r := range scopedList {
			if r.identified() && isetContains(tokens, r.ownID()) && !isetHasRow(hit, r) {
				hit = append(hit, r)
			}
		}
		if len(hit) == 0 {
			continue
		}
		place := isetDart(d.GetOr("file")) + ":" + isetDart(d.GetOr("line"))
		codeRows.put(place, hit)
		codeList = append(codeList, isetObj("locus", d.GetOr("locus"), "package", d.GetOr("package"),
			"name", d.GetOr("name"), "file", d.GetOr("file"), "line", d.GetOr("line"),
			"written", pathsOf(hit, written), "reliedOn", pathsOf(hit, relied), "changeItems", itemsOf(hit)))
	}

	// 6. Per change item.
	byItem := NewYamlMap()
	for _, i := range items {
		has := func(r *isetRow, k SpecImpactVerdictKind) bool {
			v, ok := r.verdicts[i]
			return ok && v == k
		}
		touches := func(hit []*isetRow) bool {
			for _, r := range hit {
				if has(r, SpecImpactVerdictAffected) || has(r, SpecImpactVerdictNeeded) {
					return true
				}
			}
			return false
		}
		w, n, ar, ts, cs := []interface{}{}, []interface{}{}, []interface{}{}, []interface{}{}, []interface{}{}
		for _, r := range rows {
			if has(r, SpecImpactVerdictAffected) {
				w = append(w, r.row.Path)
			}
			if has(r, SpecImpactVerdictNeeded) {
				n = append(n, r.row.Path)
			}
		}
		for _, a := range in.Catalog.Areas {
			if hit, ok := areaRows[a.Code]; ok && touches(hit) {
				ar = append(ar, a.Code)
			}
		}
		for _, k := range testRows.keys {
			if touches(testRows.rows[k]) {
				ts = append(ts, k)
			}
		}
		for _, k := range codeRows.keys {
			if touches(codeRows.rows[k]) {
				cs = append(cs, k)
			}
		}
		byItem.Set(i, isetObj("written", w, "reliedOn", n, "areas", ar, "tests", ts, "code", cs))
	}

	// 7. The size measure.
	subtrees := []string{}
	for _, e := range valid {
		if e.kind == SpecImpactVerdictAffected && !isetContains(subtrees, e.v.Path) {
			subtrees = append(subtrees, e.v.Path)
		}
	}
	absent := map[string]bool{}
	for _, w := range in.Walk {
		if !w.Present {
			absent[w.SectionID] = true
		}
	}
	documents := []string{}
	for _, r := range written {
		if !isetContains(documents, r.root) {
			documents = append(documents, r.root)
		}
	}
	newDocuments := []string{}
	for _, d := range documents {
		if absent[d] {
			newDocuments = append(newDocuments, d)
		}
	}
	notes := []interface{}{}
	if in.Extracts == nil {
		notes = append(notes, "no CodeSpecs extracts: the areas come from the walk's routing only")
	}
	if in.Tests == nil {
		notes = append(notes, "no test mapping: the tests are left empty")
	}
	if in.Backlinks == nil {
		notes = append(notes, "no back-link index: the code is left empty")
	}
	writtenJSON, reliedJSON := []interface{}{}, []interface{}{}
	for _, r := range written {
		writtenJSON = append(writtenJSON, rowJSON(r))
	}
	for _, r := range relied {
		reliedJSON = append(reliedJSON, rowJSON(r))
	}
	return &SpecImpactSet{Findings: []SpecImpactFinding{}, Data: isetObj(
		"format", ImpactSetFormat,
		"formatVersion", ImpactSetFormatVersion,
		"product", isetOptStr(in.Product),
		"version", isetOptStr(in.Version),
		"changeItems", isetStrs(items),
		"written", writtenJSON,
		"reliedOn", reliedJSON,
		"areas", areas,
		"tests", testList,
		"code", codeList,
		"byChangeItem", byItem,
		"measure", isetObj(
			"subtrees", len(subtrees),
			"subtreePaths", isetStrs(subtrees),
			"sections", len(written),
			"documents", isetStrs(documents),
			"newDocuments", isetStrs(newDocuments),
		),
		"notes", notes,
	)}
}

// ImpactEvaluationMarkdown is `impact/evaluation.md`, generated from the
// verdicts and the set computed from them: the verdicts with their reasons,
// then per change item what it writes and relies on and the size measure,
// and the findings when there are any.
func ImpactEvaluationMarkdown(verdicts *SpecImpactVerdicts, set *SpecImpactSet, product, version *string) string {
	cell := func(s string) string {
		return strings.ReplaceAll(strings.ReplaceAll(s, "|", `\|`), "\n", " ")
	}
	var b strings.Builder
	ln := func(s string) { b.WriteString(s + "\n") }
	ln("# Impact Evaluation")
	ln("")
	ln("Generated from `impact/verdicts.yaml`; edit the verdicts, not this part. The evaluation of record " +
		"follows it.")
	ln("")
	if product != nil || version != nil {
		p, v := "", ""
		if product != nil {
			p = *product
		}
		if version != nil {
			v = *version
		}
		ln(strings.TrimRight("Release: "+p+" "+v, " \t\n\r"))
	}
	data := set.Data
	items := verdicts.ChangeItems
	if data != nil {
		items = isetStrList(data.GetOr("changeItems"))
	}
	if len(items) == 0 {
		ln("Change items: -")
	} else {
		ln("Change items: " + strings.Join(items, ", "))
	}
	ln("")
	ln("## Verdicts")
	ln("")
	ln("| Path | Verdict | Change items | Reason |")
	ln("| --- | --- | --- | --- |")
	for _, v := range verdicts.Verdicts {
		its := v.ChangeItems
		if its == nil {
			its = items
		}
		reason := ""
		if v.Reason != nil {
			reason = *v.Reason
		}
		ln(SpecMarkdownTableRow([]string{"`" + cell(v.Path) + "`", cell(v.Verdict), strings.Join(its, ", "),
			cell(reason)}))
	}
	if data == nil {
		ln("")
		ln("## Findings")
		ln("")
		ln("The impact set is not written until these are resolved.")
		ln("")
		for _, f := range set.Findings {
			ln("- `" + string(f.Code) + "`: " + f.Message)
		}
		return b.String()
	}
	byItem, _ := data.GetOr("byChangeItem").(*YamlMap)
	ln("")
	ln("## Per Change Item")
	for _, i := range items {
		e, _ := byItem.GetOr(i).(*YamlMap)
		n := func(k string) string { return itoa(len(isetStrList(e.GetOr(k)))) }
		list := func(k string) string {
			l := isetStrList(e.GetOr(k))
			if len(l) == 0 {
				return "-"
			}
			return strings.Join(l, ", ")
		}
		ln("")
		ln("### " + i)
		ln("")
		ln("- Written: " + n("written") + " section(s)")
		ln("- Relied on: " + n("reliedOn") + " section(s)")
		ln("- CodeSpecs areas: " + list("areas"))
		ln("- Tests: " + list("tests"))
		ln("- Code: " + list("code"))
	}
	measure, _ := data.GetOr("measure").(*YamlMap)
	names := func(k string) string {
		l := isetStrList(measure.GetOr(k))
		if len(l) == 0 {
			return "none"
		}
		return strings.Join(l, ", ")
	}
	ln("")
	ln("## Size Measure")
	ln("")
	ln("- Subtrees written: " + isetDart(measure.GetOr("subtrees")) + " (the `affected` verdicts)")
	ln("- Sections written: " + isetDart(measure.GetOr("sections")))
	ln("- Documents written: " + names("documents"))
	ln("- New documents: " + names("newDocuments"))
	notes := isetStrList(data.GetOr("notes"))
	if len(notes) > 0 {
		ln("")
		ln("## Notes")
		ln("")
		for _, note := range notes {
			ln("- " + note)
		}
	}
	return b.String()
}

// --- JSON helpers -----------------------------------------------------------

// isetObj is an ordered JSON object of the key/value pairs kv.
func isetObj(kv ...interface{}) *YamlMap {
	m := NewYamlMap()
	for i := 0; i+1 < len(kv); i += 2 {
		m.Set(kv[i].(string), kv[i+1])
	}
	return m
}

// isetStrs is items as a JSON list.
func isetStrs(items []string) []interface{} {
	out := make([]interface{}, len(items))
	for i, s := range items {
		out[i] = s
	}
	return out
}

// isetStrList is the JSON list v as strings (Dart's string interpolation of
// each item).
func isetStrList(v interface{}) []string {
	l, _ := v.([]interface{})
	out := make([]string, len(l))
	for i, x := range l {
		out[i] = isetDart(x)
	}
	return out
}

// isetOptStr is *s, or JSON null for nil.
func isetOptStr(s *string) interface{} {
	if s == nil {
		return nil
	}
	return *s
}

// isetDart is v as Dart's string interpolation prints a JSON value: a string
// as itself, null as `null`, anything else as compact JSON.
func isetDart(v interface{}) string {
	switch t := v.(type) {
	case nil:
		return "null"
	case string:
		return t
	}
	return specJSONEncode(v)
}
