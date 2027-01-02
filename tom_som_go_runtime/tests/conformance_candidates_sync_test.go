package tests

// The candidates-sync tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs
// :spec-candidates-sync`): PlanCandidatesSync over
// `candidates_sync_cases.json`, its model `candidates_sync.meta.json`
// (documents under `candidates_sync/`: the Blueprint, the released `PRM`
// 1.0.0 and the `PRM` 1.1.0 still in work), replayed as the Dart reference
// (`candidates_sync_case_runner.dart`) replays it: every case's outcome
// against its `expect`, and the log — `golden/candidates_sync/go.log` —
// against the committed file and byte for byte against
// `golden/candidates_sync/dart.log`. `UPDATE_CANDIDATES_SYNC=1` (or
// `UPDATE_CORPUS=1`) rewrites `go.log`.
//
// A case: `name`; `documents` and `edits` (the Blueprint); `releases`
// [{documents, edits}]; `todos`; `options` (`quest`, `product`,
// `blueprintSource`); `expect` `{plan}`.

import (
	"strconv"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

const csyncSbp = "candidates_sync.sbp.tomspecs.yaml"

// csyncRunCase is the outcome of case c, as its `expect`.
func csyncRunCase(c interface{}, x *relCtx) *som.YamlMap {
	var sbp *som.SpecDocument
	for _, d := range x.documents(relStrList(relGet(c, "documents")), relGet(c, "edits"), nil) {
		if d.Name == csyncSbp {
			sbp = d.Document
		}
	}
	if sbp == nil {
		panic("a case without the Blueprint")
	}
	releases := []*som.SpecRelease{}
	for _, r := range relList(relGet(c, "releases")) {
		release := x.release(x.set(relStrList(relGet(r, "documents")), relGet(r, "edits"), nil))
		if release == nil {
			panic("a release without a PRM")
		}
		releases = append(releases, release)
	}
	todos := []som.SpecDepTodo{}
	for _, t := range relList(relGet(c, "todos")) {
		m, _ := t.(*som.YamlMap)
		todos = append(todos, som.SpecDepTodoFromJSON(m))
	}
	o := relGet(c, "options")
	plan := som.PlanCandidatesSync(sbp, x.model, som.CandidatesSyncOptions{
		Quest:           relStr(o, "quest"),
		Product:         relStr(o, "product"),
		BlueprintSource: relStr(o, "blueprintSource"),
		Releases:        releases,
		Todos:           todos,
	})
	return clObj("plan", plan.ToJSON())
}

// csyncLog is the log of every case, as `candidatesSyncLog` of the Dart
// runner writes it.
func csyncLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# TomSpecs SOM candidates sync — corpus/candidates_sync_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		w("CASE\t" + strconv.Itoa(i) + "\t" + clStr(c, "name"))
		plan := clGet(outcomes[i], "plan")
		group := "-"
		if g := clGet(plan, "candidatesGroup"); g != nil {
			group = clDart(g)
		}
		releases := []string{}
		for _, r := range clList(clGet(plan, "releases")) {
			releases = append(releases, clDart(r))
		}
		w("R\t" + strings.Join(releases, ",") + "\t" + group)
		for _, tk := range [][2]string{{"G", "ensureGroups"}, {"C", "create"}, {"U", "update"}, {"MV", "move"},
			{"X", "cancel"}, {"F", "findings"}} {
			for _, x := range clList(clGet(plan, tk[1])) {
				w(tk[0] + "\t" + clText(x))
			}
		}
	}
	return b.String()
}

// TestConformanceCandidatesSync replays candidates_sync_cases.json.
func TestConformanceCandidatesSync(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "candidates_sync_cases.json")
	x := &relCtx{t: t, model: clLoadModel(t, clStr(data, "model")), trees: map[string]*som.SomMetaTree{}}
	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	for i, cc := range cases {
		name := "candidatesSync." + clStr(cc, "name")
		outcome, failure := func() (out *som.YamlMap, failure string) {
			defer func() {
				if r := recover(); r != nil {
					failure = "panicked: " + clDart(r)
					if e, ok := r.(error); ok {
						failure = "panicked: " + e.Error()
					}
				}
			}()
			return csyncRunCase(cc, x), ""
		}()
		if failure != "" {
			c.check(name, false, failure)
			outcomes[i] = som.NewYamlMap()
			continue
		}
		outcomes[i] = outcome
		got, want := clText(outcome), clText(clGet(cc, "expect"))
		c.check(name, got == want, dfrTextDiff(strings.ReplaceAll(got, `,"`, ",\n\""),
			strings.ReplaceAll(want, `,"`, ",\n\"")))
	}
	if len(cases) == 0 {
		c.check("candidatesSync.the corpus holds cases", false, "no case")
	}
	clCheckLog(c, "candidatesSync", "candidates_sync", csyncLog(cases, outcomes),
		dfrUpdateSwitch("UPDATE_CANDIDATES_SYNC"))
	c.finish()
}
