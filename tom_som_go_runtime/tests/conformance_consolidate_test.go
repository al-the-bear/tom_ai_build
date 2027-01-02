package tests

// The consolidation tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ): Consolidate over
// `consolidate_cases.json` (model `release.meta.json`), replayed as the Dart
// reference (`consolidate_case_runner.dart`) replays it: every case's
// outcome against its `expect`, and the log — `golden/consolidate/go.log` —
// against the committed file and byte for byte against
// `golden/consolidate/dart.log`.
//
// `UPDATE_CONSOLIDATE=1` (or `UPDATE_CORPUS=1`) rewrites `go.log`.

import (
	"fmt"
	"os"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// cnrRun is the outcome of the case c, as its `expect`.
func cnrRun(c interface{}, ctx *relCtx) *som.YamlMap {
	releases := []*som.SpecRelease{}
	for _, r := range clList(clGet(c, "releases")) {
		prm := rfrLoad(ctx, clObj("file", "release/release.prm.tomspecs.yaml", "edits", clGet(r, "edits")))
		set, err := som.NewSpecDocumentSet(ctx.model, []som.SpecNamedDocument{
			{Name: clStr(r, "name"), Document: prm},
			{Name: "release.sbp.tomspecs.yaml", Document: ctx.load("release/release.sbp.tomspecs.yaml")},
		})
		if err != nil {
			panic(err.Error())
		}
		rel, err := som.ReadSpecRelease(set)
		if err != nil || rel == nil {
			panic("a release of the case does not read")
		}
		releases = append(releases, rel)
	}
	return som.Consolidate(releases).ToJSON()
}

// cnrLog is the log of every case's outcome.
func cnrLog(cases, outcomes []interface{}) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	ids := func(v interface{}) string {
		l := clStrList(v)
		if len(l) == 0 {
			return "-"
		}
		return strings.Join(l, ",")
	}
	w("# TomSpecs SOM consolidation — corpus/consolidate_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		e := outcomes[i]
		w(fmt.Sprintf("CASE\t%d\t%s", i, clStr(c, "name")))
		w("MAJOR\t" + clOpt(clGet(e, "product")) + "\t" + clOpt(clGet(e, "major")))
		w("RELEASES\t" + ids(clGet(e, "releases")))
		w("LEFTOUT\t" + ids(clGet(e, "leftOut")))
		for _, tk := range [][2]string{{"FEATURE", "features"}, {"REQUIREMENT", "requirements"}, {"STAGE", "stages"}} {
			for _, x := range clList(clGet(e, tk[1])) {
				w(tk[0] + "\t" + clDart(clGet(x, "id")) + "\t" + clOpt(clGet(x, "deliveredBy")) + "\t" +
					ids(clGet(x, "deliveredIn")) + "\t" + ids(clGet(x, "switchedOffIn")) + "\t" +
					clDart(clGet(x, "planned")))
			}
		}
		for _, x := range clList(clGet(e, "items")) {
			w("ITEM\t" + clDart(clGet(x, "item")) + "\t" + clOpt(clGet(x, "status")) + "\t" +
				clOpt(clGet(x, "replaces")) + "\t" + ids(clGet(x, "deliveredIn")) + "\t" +
				ids(clGet(x, "lines")) + "\t" + ids(clGet(x, "replayedBy")))
		}
		nd := clGet(e, "notDelivered")
		for _, x := range clList(clGet(nd, "items")) {
			w("NOTITEM\t" + clDart(clGet(x, "item")) + "\t" + clOpt(clGet(x, "status")) + "\t" +
				clDart(clGet(x, "recorded")))
		}
		for _, x := range clList(clGet(nd, "switchedOff")) {
			w("NOTFEATURE\t" + clDart(clGet(x, "feature")) + "\t" + clDart(clGet(x, "release")) + "\t" +
				clOpt(clGet(x, "dependency")))
		}
		for _, s := range clList(clGet(nd, "stages")) {
			w("NOTSTAGE\t" + clDart(s))
		}
		for _, x := range clList(clGet(e, "openDependencyChanges")) {
			w("OPEN\t" + clDart(clGet(x, "release")) + "\t" + clDart(clGet(x, "id")) + "\t" +
				clOpt(clGet(x, "status")) + "\t" + clOpt(clGet(x, "title")))
		}
		for _, f := range clList(clGet(e, "findings")) {
			w("FINDING\t" + clDart(clGet(f, "code")) + "\t" + clDart(clGet(f, "release")) + "\t" +
				clOpt(clGet(f, "concerns")) + "\t" + clEsc(clDart(clGet(f, "message"))))
		}
	}
	return b.String()
}

// TestConformanceConsolidate replays consolidate_cases.json.
func TestConformanceConsolidate(t *testing.T) {
	c := &checker{t: t}
	file := clReadCases(t, "consolidate_cases.json")
	ctx := &relCtx{t: t, model: clLoadModel(t, clStr(file, "model")), trees: map[string]*som.SomMetaTree{}}
	cases := clList(file.GetOr("cases"))
	outcomes := make([]interface{}, len(cases))
	for i, cc := range cases {
		name := "consolidate." + clStr(cc, "name")
		out, failure := func() (out *som.YamlMap, failure string) {
			defer func() {
				if r := recover(); r != nil {
					failure = fmt.Sprint(r)
				}
			}()
			return cnrRun(cc, ctx), ""
		}()
		if failure != "" {
			c.check(name, false, "threw "+failure)
			outcomes[i] = som.NewYamlMap()
			continue
		}
		outcomes[i] = out
		got, want := clText(out), clText(clGet(cc, "expect"))
		c.check(name, got == want, clFirstDiff(got, want))
	}
	t.Logf("consolidate: %d cases replayed", len(cases))
	update := "UPDATE_CONSOLIDATE"
	if os.Getenv("UPDATE_CORPUS") == "1" {
		update = "UPDATE_CORPUS"
	}
	clCheckLog(c, "consolidate", "consolidate", cnrLog(cases, outcomes), update)
	c.finish()
}
