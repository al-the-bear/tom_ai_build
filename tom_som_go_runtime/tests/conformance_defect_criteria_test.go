package tests

// The defect-tools tier of the conformance corpus: SpecCriteria, the
// document side of `tomspecs :spec-derivation-check` and `:spec-suite-check`,
// over `defect_criteria_cases.json`, its model `defect_criteria.meta.json`
// and its document `defect_criteria/defect_criteria.sbp.tomspecs.yaml`,
// replayed as the Dart reference (`defect_criteria_case_runner.dart`)
// replays it: every case's outcome against its `expect` (compact JSON, key
// order included), and the log — `golden/defect_criteria/go.log` — against
// the committed file and byte for byte against `dart.log`.
//
// `UPDATE_DEFECT_CRITERIA=1` (or `UPDATE_CORPUS=1`) rewrites `go.log`.

import (
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

func dcrRun(t *testing.T, model *som.SpecModel, file string, c interface{}) *som.YamlMap {
	tree, err := som.BuildSomMetaTree(model, "D00SolutionBlueprint")
	if err != nil {
		t.Fatalf("meta tree: %v", err)
	}
	d, err := som.FromYaml(readCorpus(t, file), tree)
	if err != nil {
		t.Fatalf("%s: %v", file, err)
	}
	for _, e := range clList(clGet(c, "edits")) {
		path := clStr(e, "path")
		switch op := clStr(e, "op"); op {
		case "formField":
			d.SetFormField(path, clStr(e, "field"), clStr(e, "value"))
		case "clear":
			d.RemoveValuesUnder(path)
		default:
			t.Fatalf("unknown edit %s", op)
		}
	}
	criteria := som.SpecCriteria(map[string]*som.SpecDocument{"defect_criteria.sbp.tomspecs.yaml": d})
	cs, cl := []interface{}{}, []interface{}{}
	for _, x := range criteria {
		cs = append(cs, x.ToJSON())
		if x.IsClarification() {
			cl = append(cl, x.SectionID)
		}
	}
	return clObj("criteria", cs, "clarifications", cl)
}

func dcrLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# TomSpecs SOM defect tools, the document side — corpus/defect_criteria_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		e := outcomes[i]
		w("CASE\t" + isrItoa(i) + "\t" + clStr(c, "name"))
		for _, x := range clList(e.GetOr("criteria")) {
			origin := "-"
			if o := clGet(x, "origin"); o != nil {
				origin = clDart(o)
			}
			w("CRITERION\t" + clStr(x, "document") + "\t" + clStr(x, "sectionId") + "\t" + clStr(x, "kind") + "\t" +
				clStr(x, "itemId") + "\t" + origin)
		}
		cl := clStrList(e.GetOr("clarifications"))
		if len(cl) == 0 {
			w("CLARIFICATIONS\t-")
		} else {
			w("CLARIFICATIONS\t" + strings.Join(cl, ","))
		}
	}
	return b.String()
}

// TestConformanceDefectCriteria replays defect_criteria_cases.json.
func TestConformanceDefectCriteria(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "defect_criteria_cases.json")
	model := clLoadModel(t, clStr(data, "model"))
	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	for i, cc := range cases {
		outcomes[i] = dcrRun(t, model, clStr(data, "document"), cc)
		got, want := clText(outcomes[i]), clText(clGet(cc, "expect"))
		c.check("defectCriteria."+clStr(cc, "name"), got == want, clFirstDiff(got, want)+"\ngot  "+got+"\nwant "+want)
	}
	clCheckLog(c, "defectCriteria", "defect_criteria", dcrLog(cases, outcomes), isrUpdate("UPDATE_DEFECT_CRITERIA"))
	c.finish()
}
