package tests

// The release-views tier of the conformance corpus: ReleaseView (the view
// filter over feature membership) and SpecTraceOf (from a change item or a
// section to its sections, areas, code and tests, with the trace strip),
// over `release_views_cases.json`, its model `release_views.meta.json` and
// its document `release_views/release_views.sbp.tomspecs.yaml`, replayed as
// the Dart reference (`release_views_case_runner.dart`) replays it: every
// case's outcome against its `expect` (compact JSON, key order included),
// and the log — `golden/release_views/go.log` — against the committed file
// and byte for byte against `dart.log`.
//
// `UPDATE_RELEASE_VIEWS=1` (or `UPDATE_CORPUS=1`) rewrites `go.log`.

import (
	"sort"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

func rvrOptStr(v interface{}, k string) *string {
	if s, ok := clStrOpt(v, k); ok {
		return &s
	}
	return nil
}

// rvrKept is the items doc keeps, in path order, with their headlines.
func rvrKept(doc *som.SpecDocument) []interface{} {
	out := []interface{}{}
	lists := doc.ListPaths()
	sort.Strings(lists)
	for _, list := range lists {
		for _, item := range doc.ListItems(list) {
			var headline interface{}
			if h, ok := doc.Headline(item); ok {
				headline = h
			}
			out = append(out, clObj("path", item, "id", som.SpecItemIDOf(doc, item), "headline", headline))
		}
	}
	return out
}

func rvrRun(t *testing.T, model *som.SpecModel, file string, c interface{}) *som.YamlMap {
	tree, err := som.BuildSomMetaTree(model, "D00SolutionBlueprint")
	if err != nil {
		t.Fatalf("meta tree: %v", err)
	}
	d, err := som.FromYaml(readCorpus(t, file), tree)
	if err != nil {
		t.Fatalf("%s: %v", file, err)
	}
	docs := map[string]*som.SpecDocument{"release_views.sbp.tomspecs.yaml": d}
	if clStr(c, "kind") == "view" {
		v := som.ReleaseView(docs, clStrList(clGet(c, "features")),
			som.SpecReleaseViewLater(clStr(c, "later")), rvrOptStr(c, "path"))
		out := v.ToJSON()
		names := []string{}
		for n := range v.Documents {
			names = append(names, n)
		}
		sort.Strings(names)
		documents := som.NewYamlMap()
		for _, n := range names {
			documents.Set(n, rvrKept(v.Documents[n]))
		}
		out.Set("documents", documents)
		return out
	}
	opts := som.SpecTraceOptions{Item: rvrOptStr(c, "item"), Section: rvrOptStr(c, "section")}
	if l := clGet(c, "routes"); l != nil {
		opts.Routes = []som.SpecTraceRoute{}
		for _, r := range clList(l) {
			opts.Routes = append(opts.Routes, som.SpecTraceRoute{Path: clStr(r, "path"), Area: clStr(r, "area"),
				IrDocument: clStr(r, "irDocument")})
		}
	}
	if l := clGet(c, "extracts"); l != nil {
		opts.Extracts = []som.SpecTraceExtractEntry{}
		for _, e := range clList(l) {
			opts.Extracts = append(opts.Extracts, som.SpecTraceExtractEntry{Area: clStr(e, "area"),
				Path: clStr(e, "path"), SectionID: clStr(e, "sectionId")})
		}
	}
	if b, ok := clGet(c, "backlinks").(*som.YamlMap); ok {
		opts.Backlinks = b
	}
	if l := clGet(c, "tests"); l != nil {
		opts.Tests = []som.SpecImpactTestMapping{}
		for _, x := range clList(l) {
			opts.Tests = append(opts.Tests, som.SpecImpactTestMapping{Test: clStr(x, "test"),
				Sections: clStrList(clGet(x, "sections"))})
		}
	}
	if l := clGet(c, "runs"); l != nil {
		opts.Runs = []som.SpecTraceRun{}
		for _, r := range clList(l) {
			opts.Runs = append(opts.Runs, som.SpecTraceRun{Test: clStr(r, "test"), Result: clStr(r, "result")})
		}
	}
	if clGet(c, "phase") != nil {
		p := clInt(c, "phase")
		opts.Phase = &p
	}
	for _, i := range clList(clGet(c, "changeItems")) {
		ev := []som.SpecEvidenceRun{}
		for _, e := range clList(clGet(i, "evidence")) {
			ev = append(ev, som.SpecEvidenceRun{Side: rvrOptStr(e, "side"), Result: rvrOptStr(e, "result")})
		}
		opts.ChangeItems = append(opts.ChangeItems, som.SpecChangeItem{ID: clStr(i, "id"),
			Category: rvrOptStr(i, "category"), Defect: &som.SpecDefectDetail{Evidence: ev}})
	}
	trace, err := som.SpecTraceOf(docs, opts)
	if err != nil {
		t.Fatalf("trace: %v", err)
	}
	return trace.ToJSON()
}

func rvrIDs(v interface{}) string {
	l, ok := v.([]interface{})
	if !ok {
		return clDart(v)
	}
	if len(l) == 0 {
		return "-"
	}
	return strings.Join(clStrList(l), ",")
}

func rvrLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# TomSpecs SOM release views and traces — corpus/release_views_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		e := outcomes[i]
		kind := clStr(c, "kind")
		w("CASE\t" + isrItoa(i) + "\t" + kind + "\t" + clStr(c, "name"))
		if kind == "view" {
			w("FEATURES\t" + rvrIDs(e.GetOr("features")))
			w("DEFERRED\t" + rvrIDs(e.GetOr("deferred")))
			for _, x := range clList(e.GetOr("items")) {
				w("ITEM\t" + clStr(x, "document") + "\t" + clStr(x, "id") + "\t" + clStr(x, "state") + "\t" +
					rvrIDs(clGet(x, "features")))
			}
			docs := e.GetOr("documents").(*som.YamlMap)
			for _, k := range docs.Keys() {
				for _, x := range clList(docs.GetOr(k)) {
					w("KEPT\t" + k + "\t" + clStr(x, "id") + "\t" + clOpt(clGet(x, "headline")))
				}
			}
			continue
		}
		for _, s := range clList(e.GetOr("sections")) {
			w("SECTION\t" + clStr(s, "document") + "\t" + clStr(s, "path") + "\t" + clStr(s, "sectionId") + "\t" +
				rvrIDs(clGet(s, "changeItems")))
		}
		areas := e.GetOr("areas")
		areasText := clDart(areas)
		if l, ok := areas.([]interface{}); ok {
			if len(l) == 0 {
				areasText = "-"
			} else {
				parts := []string{}
				for _, a := range l {
					parts = append(parts, clStr(a, "area")+":"+clStr(a, "irDocument"))
				}
				areasText = strings.Join(parts, ",")
			}
		}
		w("ITEMS\t" + rvrIDs(e.GetOr("items")))
		w("AREAS\t" + areasText)
		w("EXTRACTS\t" + rvrIDs(e.GetOr("extractAreas")))
		w("CODE\t" + rvrIDs(e.GetOr("code")))
		w("TESTS\t" + rvrIDs(e.GetOr("tests")))
		strip := e.GetOr("strip")
		parts := []string{}
		for _, k := range som.TraceStripColumns() {
			parts = append(parts, k+"="+clDart(clGet(strip, k)))
		}
		w("STRIP\t" + strings.Join(parts, ","))
	}
	return b.String()
}

// TestConformanceReleaseViews replays release_views_cases.json.
func TestConformanceReleaseViews(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "release_views_cases.json")
	model := clLoadModel(t, clStr(data, "model"))
	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	for i, cc := range cases {
		outcomes[i] = rvrRun(t, model, clStr(data, "document"), cc)
		got, want := clText(outcomes[i]), clText(clGet(cc, "expect"))
		c.check("releaseViews."+clStr(cc, "name"), got == want, clFirstDiff(got, want)+"\ngot  "+got+"\nwant "+want)
	}
	clCheckLog(c, "releaseViews", "release_views", rvrLog(cases, outcomes), isrUpdate("UPDATE_RELEASE_VIEWS"))
	c.finish()
}
