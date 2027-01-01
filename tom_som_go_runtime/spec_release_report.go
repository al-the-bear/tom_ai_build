package somruntime

// spec_release_report.go — a release's change report (BP-9,
// `tom_specs_release_cycles.md` §RCY-MRK-REP): the round reports of the
// release in order, the base-to-release report, the check that every change
// from the base is covered by some round report, and the index naming the
// files.
//
// ReleaseReport is pure: the round reports (as texts, in the order the
// caller found them), the base's and the release's documents and what part
// two — the generated artefacts, which need git — covers are given to it.
// Finding and ordering the reports, reading the base, writing the folder and
// part two itself are the caller's (`tomspecs :spec-release-report`).

import (
	"fmt"
	"regexp"
	"strconv"
	"strings"
)

// KReleaseReportIndexDocSpec is the DocSpecs schema of a release report's
// index: `change-report/1.1`, which adds the release's index (`Kind:
// release`) to `change-report/1.0`. The index and the base-to-release report
// declare it alike — KChangeReportPlanningDocSpec when the base-to-release
// report lists planning writes.
const KReleaseReportIndexDocSpec = "change-report/1.1"

// rrepIsReleaseFact reports whether path lies in the release document's own
// facts (`PRM/release`), which no round covers.
func rrepIsReleaseFact(path string) bool {
	return path == "PRM/release" || strings.HasPrefix(path, "PRM/release/")
}

// SpecEscapedChange is one change from the base that no round report covers
// (`escapedChange`).
type SpecEscapedChange struct {
	// Change is the change, as the base-to-release report lists it.
	Change SpecRoundChange
}

// Message is the finding in words.
func (e SpecEscapedChange) Message() string {
	c := e.Change.Change
	field := ""
	if c.Field != nil {
		field = " (" + *c.Field + ")"
	}
	return "the " + string(c.Kind) + " " + string(c.What) + " at " + c.Path + field + " in " +
		e.Change.Document + " is in no round report"
}

// ToJSON is the canonical JSON form.
func (e SpecEscapedChange) ToJSON() *YamlMap {
	c := e.Change.Change
	m := NewYamlMap()
	m.Set("code", "escapedChange")
	m.Set("document", e.Change.Document)
	m.Set("path", c.Path)
	m.Set("field", vcmpOptStr(c.Field))
	m.Set("kind", string(c.Kind))
	m.Set("what", string(c.What))
	m.Set("message", e.Message())
	return m
}

// SpecReleaseArtefactPart is one part of the generated artefacts (part two)
// as the caller rendered it: `extracts`, `ir`, `code`, `tests`.
type SpecReleaseArtefactPart struct {
	// Part is which part.
	Part string
	// Given is whether its folder was given.
	Given bool
	// Summary is one line on what it holds, or why it was not given.
	Summary string
}

// ToJSON is the canonical JSON form.
func (p SpecReleaseArtefactPart) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("part", p.Part)
	m.Set("given", p.Given)
	m.Set("summary", p.Summary)
	return m
}

// SpecReleaseReportFile is a round report of a release report: its file
// `rounds/<nn>_<round>.change-report.md` and its text as the round wrote it.
type SpecReleaseReportFile struct {
	File, Text string
}

// SpecReleaseReport is what ReleaseReport answers.
type SpecReleaseReport struct {
	// Rounds are the round reports, in order.
	Rounds []SpecReleaseReportFile
	// BaseToRelease is the base-to-release report.
	BaseToRelease *SpecRoundEnd
	// Diff is the semantic diff from the base to the release.
	Diff *SpecDiff
	// Escaped are the changes from the base that no round report covers.
	Escaped []SpecEscapedChange
	// Checked is whether the completeness check ran.
	Checked bool
	// Artefacts is part two's coverage, as given.
	Artefacts []SpecReleaseArtefactPart
	// Index is the index (`index.md`), stamped like BaseToRelease's report.
	Index string
	// NotCovered are the documents the report does not cover, as given.
	NotCovered []string
}

// ToJSON is the canonical JSON form (without the texts).
func (r *SpecReleaseReport) ToJSON() *YamlMap {
	m := NewYamlMap()
	m.Set("release", r.BaseToRelease.Release.ToJSON())
	files := make([]interface{}, len(r.Rounds))
	for i, f := range r.Rounds {
		files[i] = f.File
	}
	m.Set("rounds", files)
	b := NewYamlMap()
	b.Set("changes", len(r.BaseToRelease.Changes))
	b.Set("sections", len(r.BaseToRelease.Sections))
	b.Set("unattributed", r.BaseToRelease.UnattributedCount())
	if len(r.BaseToRelease.PlanningWrites) > 0 {
		b.Set("planningWrites", len(r.BaseToRelease.PlanningWrites))
	}
	m.Set("baseToRelease", b)
	m.Set("diff", r.Diff.Counts())
	c := NewYamlMap()
	c.Set("checked", r.Checked)
	escaped := make([]interface{}, len(r.Escaped))
	for i, e := range r.Escaped {
		escaped[i] = e.ToJSON()
	}
	c.Set("escaped", escaped)
	m.Set("completeness", c)
	artefacts := make([]interface{}, len(r.Artefacts))
	for i, a := range r.Artefacts {
		artefacts[i] = a.ToJSON()
	}
	m.Set("artefacts", artefacts)
	if len(r.NotCovered) > 0 {
		m.Set("notCovered", rendStrs(r.NotCovered))
	}
	return m
}

// SpecReleaseReportOptions are the inputs of ReleaseReport.
type SpecReleaseReportOptions struct {
	// Rounds are the round reports (name, text), in the order found.
	Rounds []SpecReleaseReportFile
	// Base is the base's documents; nil for an initial development.
	Base []SpecNamedDocument
	// Release is the release's documents.
	Release []SpecNamedDocument
	// Product and Version name the release, Kind its kind, BaseVersion its
	// base (nil: none).
	Product, Version  string
	Kind, BaseVersion *string
	// Artefacts is part two's coverage.
	Artefacts []SpecReleaseArtefactPart
	// Schemas finds the schemas (nil: the bundled copies).
	Schemas *SpecSchemaResolver
	// NotCovered names the documents the caller could not read.
	NotCovered []string
}

// ReleaseReport is the change report of a release: the round reports, each
// read (ReadSpecChangeReport; another kind `notRound`) and named
// `rounds/<nn>_<round>.change-report.md`; the base-to-release report
// (BaseToReleaseReport; Base nil is an initial development); the
// completeness check (every change of the base-to-release report covered by
// a change of some round report of the same document, path and field, or by
// its section-id chain; else a SpecEscapedChange; an initial development is
// not checked); the index. Refused with a *SpecSectionHistoryRefusal for a
// round report and a *SpecRoundEndRefusal for documents that do not form a
// set.
func ReleaseReport(model *SpecModel, o SpecReleaseReportOptions) (*SpecReleaseReport, error) {
	var read []*SpecChangeReport
	files := []SpecReleaseReportFile{}
	for _, rt := range o.Rounds {
		r, err := ReadSpecChangeReport(rt.Text, rt.File, o.Schemas)
		if err != nil {
			return nil, err
		}
		if r.Kind() != "round" {
			n := rt.File
			return nil, &SpecSectionHistoryRefusal{Code: SpecSectionHistoryRefusalNotRound, Concerns: &n,
				Message: rt.File + " is a " + r.Kind() + " report, not a round report"}
		}
		read = append(read, r)
		files = append(files, SpecReleaseReportFile{
			File: fmt.Sprintf("rounds/%02d_%s.change-report.md", len(read), shistOpt(r.Round())), Text: rt.Text})
	}

	initial := o.Base == nil
	base := o.Base
	if base == nil {
		base = []SpecNamedDocument{}
	}
	written, err := BaseToReleaseReport(model, SpecBaseToReleaseOptions{Base: base, Release: o.Release,
		Product: o.Product, Version: o.Version, Kind: o.Kind, BaseVersion: o.BaseVersion, Schemas: o.Schemas})
	if err != nil {
		return nil, err
	}
	stamp := KReleaseReportIndexDocSpec
	if len(written.PlanningWrites) > 0 {
		stamp = KChangeReportPlanningDocSpec
	}
	b2r := rrepStamped(written, stamp)
	fromLabel := "(empty)"
	if o.BaseVersion != nil {
		fromLabel = *o.BaseVersion
	}
	diff, err := SpecDiffOf(model, base, o.Release, SpecDiffOptions{FromLabel: fromLabel, ToLabel: o.Version,
		Schemas: o.Schemas})
	if err != nil {
		return nil, err
	}

	escaped := []SpecEscapedChange{}
	if !initial {
		covered := map[string]bool{}
		for _, r := range read {
			for _, c := range r.Changes() {
				for _, key := range []string{"path", "fromPath"} {
					if p, ok := c.GetOr(key).(string); ok {
						covered[shistDart(c.GetOr("document"))+"\x00"+p+"\x00"+shistDart(c.GetOr("field"))] = true
					}
				}
				if k, ok := rrepIDKey(c.GetOr("document"), c.GetOr("chain"), c.GetOr("section"), c.GetOr("path"),
					c.GetOr("field")); ok {
					covered[k] = true
				}
			}
		}
		for _, c := range b2r.Changes {
			if rrepIsReleaseFact(c.Change.Path) {
				continue
			}
			var field interface{}
			if c.Change.Field != nil {
				field = *c.Change.Field
			}
			hit := false
			paths := []string{c.Change.Path}
			if c.Change.FromPath != nil {
				paths = append(paths, *c.Change.FromPath)
			}
			for _, p := range paths {
				if covered[c.Document+"\x00"+p+"\x00"+shistDart(field)] {
					hit = true
				}
			}
			if k, ok := rrepIDKey(c.Document, c.Chain, c.Change.Section, c.Change.Path, field); ok && covered[k] {
				hit = true
			}
			if !hit {
				escaped = append(escaped, SpecEscapedChange{Change: c})
			}
		}
	}

	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("<!-- docspec: " + stamp + " -->")
	w("# <!--[CHANGE-REPORT]--> Change Report release: " + o.Product + " " + o.Version)
	w("")
	w("## <!--[REPORT]--> Report")
	w("")
	w("Kind: release")
	w("Product: " + o.Product)
	w("Version: " + o.Version)
	baseName := "?"
	switch {
	case o.BaseVersion != nil:
		baseName = *o.BaseVersion
	case initial:
		baseName = "-"
	}
	w("Base: " + baseName)
	if len(b2r.Documents) == 0 {
		w("Documents: -")
	} else {
		w("Documents: " + strings.Join(b2r.Documents, ", "))
	}
	summary := "Summary: " + strconv.Itoa(len(files)) + " round report(s), " + strconv.Itoa(len(b2r.Changes)) +
		" change(s) from the base in " + strconv.Itoa(len(b2r.Sections)) + " section(s), "
	if initial {
		summary += "not checked (initial development)"
	} else {
		summary += strconv.Itoa(len(escaped)) + " escaped"
	}
	if len(o.NotCovered) > 0 {
		summary += "; not covered, no YAML of record: " + strings.Join(o.NotCovered, ", ")
	}
	w(summary)
	w("")
	w("## <!--[FILES]--> Files")
	w("")
	w("The files of the report, in order.")
	w("")
	for k, r := range read {
		step := ""
		if r.Step() != nil {
			step = ", step " + *r.Step()
		}
		w("- [" + files[k].File + "](" + files[k].File + "): " + shistOpt(r.Round()) + step + ", " +
			shistOpt(r.FromCommit()) + " → " + shistOpt(r.ToCommit()) + ", " + strconv.Itoa(len(r.Changes())) +
			" change(s)" + rrepPlanning(len(r.PlanningWrites())))
	}
	counts := diff.Counts()
	baseLabel := "nothing"
	if o.BaseVersion != nil {
		baseLabel = *o.BaseVersion
	}
	w("- [base-to-release.change-report.md](base-to-release.change-report.md): " + baseLabel + " → " + o.Version +
		", " + strconv.Itoa(len(b2r.Changes)) + " change(s) (" + shistDart(counts.GetOr("added")) + " added, " +
		shistDart(counts.GetOr("removed")) + " removed, " + shistDart(counts.GetOr("moved")) + " moved, " +
		shistDart(counts.GetOr("changed")) + " changed)" + rrepPlanning(len(b2r.PlanningWrites)))
	w("- [generated-artefacts.md](generated-artefacts.md): the generated artefacts")
	w("")
	w("## <!--[COMPLETENESS]--> Completeness")
	w("")
	switch {
	case initial:
		w("Not checked: an initial development has no base, and its documents were written before its first round.")
	case len(escaped) == 0:
		w("Every change from the base is covered by a round report (" + strconv.Itoa(len(b2r.Changes)) + " change(s)).")
	default:
		w(strconv.Itoa(len(escaped)) + " of " + strconv.Itoa(len(b2r.Changes)) +
			" change(s) from the base are in no round report (escapedChange):")
		w("")
		for _, e := range escaped {
			w("- " + e.Message())
		}
	}
	w("")
	w("## <!--[ARTEFACTS]--> Generated Artefacts")
	w("")
	if len(o.Artefacts) == 0 {
		w("No part of the generated artefacts was given.")
	} else {
		w("What `generated-artefacts.md` covers:")
		w("")
		for _, a := range o.Artefacts {
			if a.Given {
				w("- " + a.Part + ": " + a.Summary)
			} else {
				w("- " + a.Part + ": not given — " + a.Summary)
			}
		}
	}
	artefacts := o.Artefacts
	if artefacts == nil {
		artefacts = []SpecReleaseArtefactPart{}
	}
	return &SpecReleaseReport{Rounds: files, BaseToRelease: b2r, Diff: diff, Escaped: escaped, Checked: !initial,
		Artefacts: artefacts, Index: b.String(), NotCovered: append([]string{}, o.NotCovered...)}, nil
}

// rrepIDKey is the section-id key of a change: its document, its section's
// section-id chain, its path below the section and its field; false when the
// change names no chain or its path is not below its section.
func rrepIDKey(document, chain, section, path, field interface{}) (string, bool) {
	ch, ok := chain.(string)
	if !ok || ch == "" {
		return "", false
	}
	sec, ok1 := section.(string)
	p, ok2 := path.(string)
	if !ok1 || !ok2 {
		return "", false
	}
	if p != sec && !strings.HasPrefix(p, sec+"/") {
		return "", false
	}
	return shistDart(document) + "\x01" + ch + "\x01" + p[len(sec):] + "\x01" + shistDart(field), true
}

var rrepDocSpec = regexp.MustCompile(`^<!-- docspec: change-report/[0-9.]+ -->`)

// rrepStamped is r with its report declaring docSpec.
func rrepStamped(r *SpecRoundEnd, docSpec string) *SpecRoundEnd {
	c := *r
	if loc := rrepDocSpec.FindStringIndex(r.Report); loc != nil {
		c.Report = "<!-- docspec: " + docSpec + " -->" + r.Report[loc[1]:]
	}
	return &c
}

// rrepPlanning is the planning writes of a report in the index's file list.
func rrepPlanning(n int) string {
	if n == 0 {
		return ""
	}
	return ", " + strconv.Itoa(n) + " planning write(s)"
}
