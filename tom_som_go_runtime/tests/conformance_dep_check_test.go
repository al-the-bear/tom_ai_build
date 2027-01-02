package tests

// The dependency double-check tier of the conformance corpus
// (`tom_specs_release_cycles.md`, the dependency changes; `tomspecs
// :spec-dep-check`): CheckDependencies over `dep_check_cases.json`, its model
// `dep_check.meta.json` (documents the release tier's Blueprint and `PRM`
// and `dep_check/dep_check.iis.tomspecs.yaml`), replayed as the Dart
// reference (`dep_check_case_runner.dart`) replays it: every case's outcome
// against its `expect`, every finding code covered by a case, and the log —
// `golden/dep_check/go.log` — against the committed file and byte for byte
// against `golden/dep_check/dart.log`. `UPDATE_DEP_CHECK=1` (or
// `UPDATE_CORPUS=1`) rewrites `go.log`.

import (
	"sort"
	"strconv"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

const dckIis = "dep_check.iis.tomspecs.yaml"

// dckRelease is the release of the case side s (`documents`, `edits`).
func dckRelease(x *relCtx, s interface{}) *som.SpecRelease {
	return x.release(x.set(relStrList(relGet(s, "documents")), relGet(s, "edits"), nil))
}

// dckRunCase is the outcome of case c, as its `expect`.
func dckRunCase(c interface{}, x *relCtx) *som.YamlMap {
	release := dckRelease(x, c)
	o := relGet(c, "options")
	at := map[string]*som.SpecDocument{}
	if m, ok := relGet(o, "integrationAt").(*som.YamlMap); ok && m != nil {
		for _, commit := range m.Keys() {
			side := m.GetOr(commit)
			for _, d := range x.documents(relStrList(relGet(side, "documents")), relGet(side, "edits"), nil) {
				if d.Name == dckIis {
					at[commit] = d.Document
				}
			}
		}
	}
	todos := []som.SpecDepTodo{}
	for _, t := range relList(relGet(c, "todos")) {
		m, _ := t.(*som.YamlMap)
		todos = append(todos, som.SpecDepTodoFromJSON(m))
	}
	others := []*som.SpecRelease{}
	for _, s := range relList(relGet(o, "otherReleases")) {
		others = append(others, dckRelease(x, s))
	}
	excused := map[string]bool{}
	for _, e := range relStrList(relGet(o, "excused")) {
		excused[e] = true
	}
	result := som.CheckDependencies(release, som.SpecDepCheckOptions{
		Todos:          todos,
		Unreadable:     relStrList(relGet(o, "unreadable")),
		OtherReleases:  others,
		ExcusedEntries: excused,
		Gate:           relOptStr(o, "gate"),
		PrmFile:        relOptStr(o, "prmFile"),
		IntegrationAt:  at,
	})
	return clObj("findings", clGet(result.ToJSON(), "findings"))
}

// dckLog is the log of every case, as `depCheckLog` of the Dart runner
// writes it.
func dckLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# TomSpecs SOM dependency double check — corpus/dep_check_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	dash := func(v interface{}) string {
		if v == nil {
			return "-"
		}
		return clDart(v)
	}
	for i, c := range cases {
		w("CASE\t" + strconv.Itoa(i) + "\t" + clStr(c, "name"))
		findings := clList(clGet(outcomes[i], "findings"))
		for _, f := range findings {
			w("F\t" + clStr(f, "code") + "\t" + dash(clGet(f, "entry")) + "\t" + dash(clGet(f, "item")) + "\t" +
				dash(clGet(f, "todo")) + "\t" + dash(clGet(f, "side")) + "\t" + dckEsc(clDart(clGet(f, "detail"))))
		}
		w("COUNT\t" + strconv.Itoa(len(findings)))
	}
	return b.String()
}

// dckEsc escapes `\`, line breaks and tabs, as the Dart runner's log does.
func dckEsc(s string) string {
	return strings.NewReplacer(`\`, `\\`, "\n", `\n`, "\t", `\t`).Replace(s)
}

// TestConformanceDepCheck replays dep_check_cases.json.
func TestConformanceDepCheck(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "dep_check_cases.json")
	x := &relCtx{t: t, model: clLoadModel(t, clStr(data, "model")), trees: map[string]*som.SomMetaTree{}}
	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	for i, cc := range cases {
		outcome := dckRunCase(cc, x)
		outcomes[i] = outcome
		got, want := clText(outcome), clText(clGet(cc, "expect"))
		c.check("depCheck."+clStr(cc, "name"), got == want, dfrTextDiff(got, want))
	}

	covered := map[string]bool{}
	for _, cc := range cases {
		for _, f := range clList(clGet(clGet(cc, "expect"), "findings")) {
			covered[clStr(f, "code")] = true
		}
	}
	var missing []string
	known := map[string]bool{}
	for _, code := range som.SpecDepCheckCodes() {
		known[string(code)] = true
		if !covered[string(code)] {
			missing = append(missing, string(code))
		}
	}
	var unknown []string
	for code := range covered {
		if !known[code] {
			unknown = append(unknown, code)
		}
	}
	sort.Strings(unknown)
	c.check("depCheck.every finding code has a case", len(missing) == 0 && len(unknown) == 0,
		"missing "+strings.Join(missing, ", ")+"; unknown "+strings.Join(unknown, ", "))

	clCheckLog(c, "depCheck", "dep_check", dckLog(cases, outcomes), dfrUpdateSwitch("UPDATE_DEP_CHECK"))
	c.finish()
}
