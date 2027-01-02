package tests

// The release-report tier of the conformance corpus (BP-9,
// `tom_specs_release_cycles.md` §RCY-MRK-REP): ReleaseReport — the round
// reports in the order given, the base-to-release report
// (BaseToReleaseReport), the completeness check (`escapedChange`) and the
// index — `release_report_cases.json`, replayed as the Dart reference
// (`release_report_case_runner.dart`) replays it: every case's outcome
// against its `expect`, and the log — `golden/release_report/go.log` —
// against the committed file and byte for byte against
// `golden/release_report/dart.log`. `UPDATE_RELEASE_REPORT=1` (or
// `UPDATE_CORPUS=1`) rewrites `go.log`. The release document
// `release_report/release.sbp.tomspecs.yaml` is checked against the
// section-history scenario's third round.

import (
	"errors"
	"strconv"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

const rrrReleaseFile = "release_report/release.sbp.tomspecs.yaml"

func rrrRunCase(c interface{}, x *cmCtx, reports []interface{}) *som.YamlMap {
	var rounds []som.SpecReleaseReportFile
	for _, i := range clList(clGet(c, "rounds")) {
		n := 0
		switch v := i.(type) {
		case int:
			n = v
		case float64:
			n = int(v)
		}
		rounds = append(rounds, som.SpecReleaseReportFile{File: clStr(reports[n], "name"),
			Text: clStr(reports[n], "text")})
	}
	var base []som.SpecNamedDocument
	if clGet(c, "base") != nil {
		base = dfrDocs(x, clGet(c, "base"))
	}
	var kind, baseVersion *string
	if s, ok := clStrOpt(c, "kind"); ok {
		kind = &s
	}
	if s, ok := clStrOpt(c, "baseVersion"); ok {
		baseVersion = &s
	}
	notCovered := clStrList(clGet(c, "notCovered"))
	r, err := som.ReleaseReport(x.model, som.SpecReleaseReportOptions{
		Rounds:      rounds,
		Base:        base,
		Release:     dfrDocs(x, clGet(c, "release")),
		Product:     "tom_uam",
		Version:     "1.1.0",
		Kind:        kind,
		BaseVersion: baseVersion,
		Artefacts: []som.SpecReleaseArtefactPart{
			{Part: "extracts", Given: false, Summary: "no --extracts given"},
			{Part: "ir", Given: true, Summary: "1 file(s), +3 -1 lines"},
		},
		Schemas:    x.schemas,
		NotCovered: notCovered,
	})
	if err != nil {
		var sh *som.SpecSectionHistoryRefusal
		var re *som.SpecRoundEndRefusal
		switch {
		case errors.As(err, &sh):
			return rrrRefused(string(sh.Code), sh.Message)
		case errors.As(err, &re):
			return rrrRefused(string(re.Code), re.Message)
		}
		x.t.Fatalf("releaseReport: %v", err)
	}
	files := []interface{}{}
	for _, f := range r.Rounds {
		files = append(files, f.File)
	}
	return clObj("refused", nil, "result", r.ToJSON(), "files", files, "baseToRelease", r.BaseToRelease.Report,
		"index", r.Index)
}

func rrrRefused(code, message string) *som.YamlMap {
	return clObj("refused", clObj("code", code, "message", message), "result", nil, "files", nil,
		"baseToRelease", nil, "index", nil)
}

func rrrLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# TomSpecs SOM release report — corpus/release_report_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		e := outcomes[i]
		w("CASE\t" + strconv.Itoa(i) + "\t" + clStr(c, "name"))
		if r := clGet(e, "refused"); r != nil {
			w("REFUSED\t" + clStr(r, "code") + "\t" + clEsc(clStr(r, "message")))
			continue
		}
		w("RESULT\t" + clEsc(clText(clGet(e, "result"))))
		w("FILES\t" + strings.Join(clStrList(clGet(e, "files")), ","))
		w("BASE-TO-RELEASE\t" + clEsc(clStr(e, "baseToRelease")))
		w("INDEX\t" + clEsc(clStr(e, "index")))
	}
	return b.String()
}

// TestConformanceReleaseReport replays release_report_cases.json.
func TestConformanceReleaseReport(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "release_report_cases.json")
	x := dfrCtx(t, data)
	reports := clList(clReadCases(t, "section_history_cases.json").GetOr("reports"))

	// The release document is the Blueprint as the scenario's third round
	// left it.
	var states []*som.SpecDocument
	shrScenario(x, &states)
	y, err := som.EncodeYaml(states[len(states)-1], x.tree("D00SolutionBlueprint"), "")
	if err != nil {
		t.Fatalf("encode: %v", err)
	}
	c.check("release_report release document", y == readCorpus(t, rrrReleaseFile),
		dfrTextDiff(y, readCorpus(t, rrrReleaseFile)))

	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	for i, cc := range cases {
		outcome := rrrRunCase(cc, x, reports)
		outcomes[i] = outcome
		got, want := clText(outcome), clText(clGet(cc, "expect"))
		c.check("release_report."+clStr(cc, "name"), got == want, dfrTextDiff(got, want))
	}
	clCheckLog(c, "release_report", "release_report", rrrLog(cases, outcomes),
		dfrUpdateSwitch("UPDATE_RELEASE_REPORT"))
	c.finish()
}
