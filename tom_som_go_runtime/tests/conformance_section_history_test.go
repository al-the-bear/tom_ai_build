package tests

// The section-history tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-MRK-RND; the change report format,
// `tom_specs_change_report.md`): ReleaseChangeMarksOf and ConflictBlocksOf
// (the text readers), ReadSpecChangeReport and SectionHistory —
// `section_history_cases.json`, replayed as the Dart reference
// (`section_history_case_runner.dart`) replays it: every case's outcome
// against its `expect`, and the log — `golden/section_history/go.log` —
// against the committed file and byte for byte against
// `golden/section_history/dart.log`. `UPDATE_SECTION_HISTORY=1` (or
// `UPDATE_CORPUS=1`) rewrites `go.log`.
//
// The case file's round reports are checked too: the scenario of
// `section_history_scenario.dart` (three rounds ended with RoundEnd over the
// change-marks document) writes the first three of them byte for byte.

import (
	"errors"
	"strconv"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

const shrFre = "SBP/requirements/FRE-REQU-LST"

// shrConflict is the conflict block a take-in leaves in the root's content.
const shrConflict = "> ⚖️ **X-1 — Conflicting changes:** SBP, paragraph 0\n" +
	"> - (base) The Tom UAM Solution Blueprint, cut down for the export.\n" +
	"> - (a) **1.0.1:** The Tom UAM Solution Blueprint, cut down for the patch.\n" +
	">\n" +
	"> **Decision:**"

// shrNamedText is a round report: its name and text.
type shrNamedText struct{ name, text string }

// shrScenario is the three round reports of the release, in round order
// (section_history_scenario.dart); documents receives the Blueprint as each
// round left it.
func shrScenario(x *cmCtx, documents *[]*som.SpecDocument) []shrNamedText {
	sbp := x.load(cmSbpFile, nil)
	prm := x.load(cmPrmFile, nil)
	writer := func(d *som.SpecDocument, item string) *som.SpecChangeWriter {
		w, err := som.NewSpecChangeWriter(d, som.SpecChangeContext{ChangeItems: []string{item}, Author: "alice",
			At: dfrAt}, x.model, x.schemas, nil)
		if err != nil {
			x.t.Fatalf("writer: %v", err)
		}
		return w
	}
	must := func(_ interface{}, err error) {
		if err != nil {
			x.t.Fatalf("scenario edit: %v", err)
		}
	}
	copyOf := func(d *som.SpecDocument) *som.SpecDocument {
		c := som.NewSpecDocument()
		c.LoadJSON(d.ToJSON())
		return c
	}
	var reports []shrNamedText
	current := sbp
	end := func(n int, to *som.SpecDocument) {
		ns := strconv.Itoa(n)
		step := "03_review/" + ns
		r, err := som.RoundEnd(x.model, som.SpecRoundEndOptions{
			Prm:        prm,
			From:       []som.SpecNamedDocument{{Name: "a.sbp.tomspecs.yaml", Document: current}},
			To:         []som.SpecNamedDocument{{Name: "a.sbp.tomspecs.yaml", Document: to}},
			Round:      "round-" + ns,
			Step:       &step,
			FromCommit: strings.Repeat(ns, 8) + "a",
			ToCommit:   strings.Repeat(strconv.Itoa(n+1), 8) + "a",
			Schemas:    x.schemas,
		})
		if err != nil {
			x.t.Fatalf("roundEnd %d: %v", n, err)
		}
		reports = append(reports, shrNamedText{"phase3/03_review/" + ns + "/round-" + ns + ".change-report.md",
			r.Report})
		if c := r.CleanedDocument("a.sbp.tomspecs.yaml"); c != nil {
			current = c
		} else {
			current = to
		}
		if documents != nil {
			*documents = append(*documents, current)
		}
	}

	// round-1
	d := copyOf(current)
	must(writer(d, "CHI-ITEM-3").SetFormField(shrFre+"-1/content", "statement", "Tenant export with audit"))
	d.SetFormField(shrFre+"-1/content", "description", "A tenant administrator exports the whole tenant.")
	must(writer(d, "CHI-ITEM-3").SetFormField("SBP/EXTINT-ITEM-LST-1/content", "name", "Tenant export API v2"))
	must(writer(d, "CHI-ITEM-1").SetFormField("SBP/STAGE-STAG-LST-1/content", "name", "Stage 1: pilot"))
	must(writer(d, "CHI-ITEM-3").SetContent("SBP/content", "The Tom UAM Solution Blueprint, cut down for the export."))
	end(1, d)

	// round-2
	d = copyOf(current)
	must(writer(d, "CHI-ITEM-5").MoveListItem(x.model, shrFre+"-2", 0, ""))
	must(nil, writer(d, "CHI-ITEM-5").SetItemSectionID("SBP/EXTINT-ITEM-LST-1", "EXTINT-ITEM-9"))
	must(writer(d, "CHI-ITEM-5").SetFormField(shrFre+"-1/content", "statement", "Delegation expiry at midnight"))
	end(2, d)

	// round-3
	d = copyOf(current)
	must(writer(d, "CHI-ITEM-5").SetFormField(shrFre+"-2/content", "statement", "Tenant export with signed audit"))
	writer(d, "CHI-ITEM-1").RemoveListItem("SBP/STAGE-STAG-LST-1")
	must(writer(d, "CHI-ITEM-3").SetContent("SBP/content",
		"The Tom UAM Solution Blueprint, cut down for the export of tenants."))
	content, _ := d.Content("SBP/content")
	must(nil, d.SetContent("SBP/content", content+"\n\n"+shrConflict))
	end(3, d)
	return reports
}

func shrRunCase(c interface{}, reports []interface{}) *som.YamlMap {
	report := func(i int) (*som.SpecChangeReport, error) {
		r := reports[i]
		return som.ReadSpecChangeReport(clStr(r, "text"), clStr(r, "name"), nil)
	}
	switch clStr(c, "kind") {
	case "marks":
		rows := []interface{}{}
		for _, t := range clStrList(clGet(c, "texts")) {
			marks := []interface{}{}
			for _, m := range som.ReleaseChangeMarksOf(t) {
				marks = append(marks, m.ToJSON())
			}
			rows = append(rows, []interface{}{t, marks, clStrs(som.ConflictBlocksOf(t))})
		}
		return clObj("rows", rows)
	case "read":
		r, err := report(clInt(c, "report"))
		if err != nil {
			var ref *som.SpecSectionHistoryRefusal
			if errors.As(err, &ref) {
				return clObj("refused", ref.ToJSON(), "report", nil)
			}
			panic(err)
		}
		sections := []interface{}{}
		for _, s := range r.Sections {
			sections = append(sections, s.ToJSON())
		}
		return clObj("refused", nil, "report", clObj("name", r.Name, "data", r.Data, "sections", sections))
	case "history":
		var read []*som.SpecChangeReport
		var err error
		for _, i := range clList(clGet(c, "reports")) {
			n := 0
			switch v := i.(type) {
			case int:
				n = v
			case float64:
				n = int(v)
			}
			var r *som.SpecChangeReport
			r, err = report(n)
			if err != nil {
				break
			}
			read = append(read, r)
		}
		var h *som.SpecSectionHistory
		if err == nil {
			var chain, document *string
			if s, ok := clStrOpt(c, "chain"); ok {
				chain = &s
			}
			if s, ok := clStrOpt(c, "document"); ok {
				document = &s
			}
			h, err = som.SectionHistory(read, clStr(c, "section"), chain, document)
		}
		if err != nil {
			var ref *som.SpecSectionHistoryRefusal
			if errors.As(err, &ref) {
				return clObj("refused", ref.ToJSON(), "result", nil, "markdown", nil)
			}
			panic(err)
		}
		return clObj("refused", nil, "result", h.ToJSON(), "markdown", clPtr(h.Markdown))
	}
	panic("unknown case kind " + clStr(c, "kind"))
}

func shrLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# TomSpecs SOM section history — corpus/section_history_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		e := outcomes[i]
		kind := clStr(c, "kind")
		w("CASE\t" + strconv.Itoa(i) + "\t" + kind + "\t" + clStr(c, "name"))
		switch kind {
		case "marks":
			for _, r := range clList(clGet(e, "rows")) {
				l := clList(r)
				w("ROW\t" + clEsc(l[0].(string)) + "\t" + clEsc(clText(l[1])) + "\t" + clEsc(clText(l[2])))
			}
		case "read":
			w("REFUSED\t" + clEsc(clText(clGet(e, "refused"))))
			if r := clGet(e, "report"); r != nil {
				w("DATA\t" + clEsc(clText(clGet(r, "data"))))
				w("SECTIONS\t" + clEsc(clText(clGet(r, "sections"))))
			}
		case "history":
			w("REFUSED\t" + clEsc(clText(clGet(e, "refused"))))
			w("RESULT\t" + clEsc(clText(clGet(e, "result"))))
			md := "-"
			if m, ok := clGet(e, "markdown").(string); ok {
				md = clEsc(m)
			}
			w("MARKDOWN\t" + md)
		}
	}
	return b.String()
}

// TestConformanceSectionHistory replays section_history_cases.json.
func TestConformanceSectionHistory(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "section_history_cases.json")
	reports := clList(data.GetOr("reports"))

	// The scenario writes the case file's first three reports.
	x := dfrCtx(t, clObj("model", "change_marks.meta.json"))
	for i, r := range shrScenario(x, nil) {
		c.check("section_history.scenario report "+strconv.Itoa(i)+" name", r.name == clStr(reports[i], "name"), r.name)
		c.check("section_history.scenario report "+strconv.Itoa(i)+" text", r.text == clStr(reports[i], "text"),
			dfrTextDiff(r.text, clStr(reports[i], "text")))
	}

	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	codes := map[string]bool{}
	for i, cc := range cases {
		outcome := shrRunCase(cc, reports)
		outcomes[i] = outcome
		if r := clGet(outcome, "refused"); r != nil {
			codes[clStr(r, "code")] = true
		}
		got, want := clText(outcome), clText(clGet(cc, "expect"))
		c.check("section_history."+clStr(cc, "name"), got == want, dfrTextDiff(got, want))
	}
	for _, code := range som.SpecSectionHistoryRefusalCodes() {
		c.check("section_history refusal "+string(code)+" has a case", codes[string(code)], "")
	}
	clCheckLog(c, "section_history", "section_history", shrLog(cases, outcomes),
		dfrUpdateSwitch("UPDATE_SECTION_HISTORY"))
	c.finish()
}
