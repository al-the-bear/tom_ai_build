package tests

// The impact-set tier of the conformance corpus (RC-T4,
// `tom_specs_release_cycles.md` §RCY-PTH-P0): ReadSpecImpactVerdicts,
// ReadImpactTestsMap, ImpactSet and ImpactEvaluationMarkdown over
// `impact_set_cases.json`, replayed as the Dart reference
// (`impact_set_case_runner.dart`) replays it: every case over the walk of the
// shared Demo document (`model.meta.json`, `state.json` as `Demo`, the absent
// `Sidecar`), the area catalogue and extracts of
// `codespecs_extract_cases.json`; each outcome against its `expect` (compact
// JSON, key order included), and the log — `golden/impact_set/go.log` —
// against the committed file and byte for byte against `dart.log`.
//
// `UPDATE_IMPACT_SET=1` (or `UPDATE_CORPUS=1`) rewrites `go.log`.

import (
	"os"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// isrUpdate is the update switch set (the table's own, else
// UPDATE_CORPUS); the table's own name when neither is.
func isrUpdate(own string) string {
	if os.Getenv(own) != "1" && os.Getenv("UPDATE_CORPUS") == "1" {
		return "UPDATE_CORPUS"
	}
	return own
}

func isrOptStr(v interface{}) *string {
	if s, ok := v.(string); ok {
		return &s
	}
	return nil
}

func isrRun(c interface{}, walk []som.SpecImpactRootWalk, catalog *som.CodeSpecsAreaCatalog,
	extracts []*som.CodeSpecsExtract) *som.YamlMap {
	refused := func(err error) *som.YamlMap {
		r, ok := err.(*som.SpecImpactSetRefusal)
		if !ok {
			panic(err)
		}
		return clObj("refused", r.ToJSON(), "result", nil, "evaluation", nil)
	}
	verdicts, err := som.ReadSpecImpactVerdicts(clStr(c, "verdicts"))
	if err != nil {
		return refused(err)
	}
	var tests []som.SpecImpactTestMapping
	if t, ok := clStrOpt(c, "tests"); ok {
		tests, err = som.ReadImpactTestsMap(t)
		if err != nil {
			return refused(err)
		}
	}
	in := som.SpecImpactSetInput{Walk: walk, Verdicts: verdicts, Catalog: catalog, Tests: tests,
		Product: isrOptStr(clGet(c, "product")), Version: isrOptStr(clGet(c, "version"))}
	if clBool(c, "extracts") {
		in.Extracts = extracts
	}
	if b, ok := clGet(c, "backlinks").(*som.YamlMap); ok {
		in.Backlinks = b
	}
	set := som.ImpactSet(in)
	return clObj("refused", nil, "result", set.ToJSON(),
		"evaluation", som.ImpactEvaluationMarkdown(verdicts, set, in.Product, in.Version))
}

func isrLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# TomSpecs SOM impact set — corpus/impact_set_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		e := outcomes[i]
		w("CASE\t" + isrItoa(i) + "\t" + clStr(c, "name"))
		if r, ok := e.GetOr("refused").(*som.YamlMap); ok {
			w("REFUSED\t" + clDart(r.GetOr("code")) + "\t" + clEsc(clDart(r.GetOr("message"))))
			continue
		}
		result := e.GetOr("result").(*som.YamlMap)
		for _, f := range clList(result.GetOr("findings")) {
			w("FINDING\t" + clEsc(clText(f)))
		}
		set := result.GetOr("set")
		if set == nil {
			w("SET\t-")
		} else {
			w("SET\t" + clEsc(som.WriteEmbeddedYaml(set, nil)))
		}
		w("EVALUATION\t" + clEsc(clStr(e, "evaluation")))
	}
	return b.String()
}

func isrItoa(i int) string {
	return clText(i)
}

// TestConformanceImpactSet replays impact_set_cases.json.
func TestConformanceImpactSet(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "impact_set_cases.json")
	model := clLoadModel(t, clStr(data, "model"))
	var state som.DocumentJson
	readJSON(t, clStr(data, "state"), &state)
	walk, err := som.SpecImpactWalk(model, map[string]*som.SpecDocument{"Demo": docFromState(&state)})
	if err != nil {
		t.Fatalf("impact walk: %v", err)
	}
	var table codeSpecsExtractTable
	readJSON(t, clStr(data, "codespecs"), &table)
	catalog, err := som.CodeSpecsAreaCatalogFromJSON(table.Catalog)
	if err != nil {
		t.Fatalf("catalog: %v", err)
	}
	extracts := []*som.CodeSpecsExtract{}
	for _, x := range table.Extracts {
		e, err := som.CodeSpecsExtractFromYaml(x.Yaml, "")
		if err != nil {
			t.Fatalf("extract %s: %v", x.Area, err)
		}
		extracts = append(extracts, e)
	}
	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	for i, cc := range cases {
		outcomes[i] = isrRun(cc, walk, catalog, extracts)
		got, want := clText(outcomes[i]), clText(clGet(cc, "expect"))
		c.check("impactSet."+clStr(cc, "name"), got == want, clFirstDiff(got, want)+"\ngot  "+got+"\nwant "+want)
	}
	clCheckLog(c, "impactSet", "impact_set", isrLog(cases, outcomes), isrUpdate("UPDATE_IMPACT_SET"))
	c.finish()
}
