package tests

// The dependency-update tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-DEP-BAC, §RCY-DEP-UPD; `tomspecs
// :spec-dep-update`): PlanDependencyUpdate and ApplyDependencyUpdate over
// `dep_update_cases.json`, its model `dep_update.meta.json` (documents the
// release tier's Blueprint, `dep_update/dep_update.prm.tomspecs.yaml` and the
// dependency-check tier's integration specification), replayed as the Dart
// reference (`dep_update_case_runner.dart`) replays it: every case's outcome
// against its `expect`, every provider kind filed and every proposal kind
// proposed, and the log — `golden/dep_update/go.log` — against the committed
// file and byte for byte against `golden/dep_update/dart.log`.
// `UPDATE_DEP_UPDATE=1` (or `UPDATE_CORPUS=1`) rewrites `go.log`.

import (
	"errors"
	"strconv"
	"strings"
	"testing"
	"unicode/utf16"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

const (
	dupIis   = "dep_check.iis.tomspecs.yaml"
	dupPrm   = "dep_update.prm.tomspecs.yaml"
	dupDepch = "PRM/dependencyChanges/content"
)

// dupStrings is a JSON object of strings as a map.
func dupStrings(v interface{}) map[string]string {
	out := map[string]string{}
	if m, ok := v.(*som.YamlMap); ok && m != nil {
		for _, k := range m.Keys() {
			out[k] = clDart(m.GetOr(k))
		}
	}
	return out
}

// dupRunCase is the outcome of case c, as its `expect`.
func dupRunCase(c interface{}, x *relCtx) *som.YamlMap {
	docs := x.documents(relStrList(relGet(c, "documents")), relGet(c, "edits"), nil)
	var prm *som.SpecDocument
	for _, d := range docs {
		if d.Name == dupPrm {
			prm = d.Document
		}
	}
	o := relGet(c, "options")
	// A block a person edited that no longer reads: stored as written, past
	// the checks SetContent makes (the Markdown reader keeps such a block).
	if raw, ok := relGet(o, "rawDepch").(string); ok {
		json := prm.ToJSON()
		if json.Content == nil {
			json.Content = map[string]string{}
		}
		json.Content[dupDepch] = raw
		prm.LoadJSON(json)
	}
	set, err := som.NewSpecDocumentSet(x.model, docs)
	if err != nil {
		panic(err.Error())
	}
	release := x.release(set)
	if release == nil {
		panic("a set without a PRM")
	}
	at := map[string]*som.SpecDocument{}
	if m, ok := relGet(o, "integrationAt").(*som.YamlMap); ok && m != nil {
		for _, commit := range m.Keys() {
			side := m.GetOr(commit)
			for _, d := range x.documents(relStrList(relGet(side, "documents")), relGet(side, "edits"), nil) {
				if d.Name == dupIis {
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
	options := som.SpecDepUpdateOptions{
		Todos:            todos,
		OwnerQuest:       relStr(o, "ownerQuest"),
		PrmSource:        relStr(o, "prmSource"),
		InterfaceBodies:  dupStrings(relGet(o, "interfaceBodies")),
		ProviderReleases: dupStrings(relGet(o, "providerReleases")),
		PhaseDates:       dupStrings(relGet(o, "phaseDates")),
		Gate:             relOptStr(o, "gate"),
		IntegrationAt:    at,
	}
	var result *som.SpecDepUpdateResult
	if applied, ok := relGet(o, "applied").(*som.YamlMap); ok && applied != nil {
		result, err = som.ApplyDependencyUpdate(release, applied, options)
	} else {
		result, err = som.PlanDependencyUpdate(release, options)
	}
	if err != nil {
		var refusal *som.SpecDepUpdateRefusal
		if errors.As(err, &refusal) {
			return clObj("refused", clObj("code", refusal.Code))
		}
		panic(err.Error())
	}
	if err := result.WriteTo(prm, x.model, nil); err != nil {
		panic(err.Error())
	}
	var depch interface{}
	if text, ok := prm.Content(release.DependencyChangesPath); ok {
		depch = text
	}
	return clObj("plan", result.Plan.ToJSON(), "depch", depch)
}

// dupShort is a plan entry as the log writes it: a body by its length.
func dupShort(v interface{}) interface{} {
	switch t := v.(type) {
	case *som.YamlMap:
		out := som.NewYamlMap()
		for _, k := range t.Keys() {
			x := t.GetOr(k)
			if s, ok := x.(string); ok && (k == "body" || k == "ours" || k == "theirs") {
				out.Set(k, "<"+strconv.Itoa(len(utf16.Encode([]rune(s))))+" chars>")
			} else if k == "body" || k == "ours" || k == "theirs" {
				out.Set(k, x)
			} else {
				out.Set(k, dupShort(x))
			}
		}
		return out
	case []interface{}:
		out := make([]interface{}, len(t))
		for i, x := range t {
			out[i] = dupShort(x)
		}
		return out
	}
	return v
}

// dupLog is the log of every case, as `depUpdateLog` of the Dart runner
// writes it.
func dupLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# TomSpecs SOM dependency update — corpus/dep_update_cases.json.")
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
		e := outcomes[i]
		if refused := clGet(e, "refused"); refused != nil {
			w("REFUSED\t" + clStr(refused, "code"))
			continue
		}
		plan := clGet(e, "plan")
		for _, tk := range [][2]string{{"C", "create"}, {"U", "update"}, {"P", "place"}, {"PR", "proposals"},
			{"M", "messages"}, {"W", "prmWrites"}} {
			for _, x := range clList(clGet(plan, tk[1])) {
				w(tk[0] + "\t" + clText(dupShort(x)))
			}
		}
		for _, f := range clList(clGet(clGet(plan, "check"), "findings")) {
			w("F\t" + clStr(f, "code") + "\t" + dash(clGet(f, "entry")) + "\t" + dash(clGet(f, "todo")) + "\t" +
				dash(clGet(f, "side")))
		}
		w("D\t" + clText(clGet(plan, "derived")))
		depch := ""
		if v := clGet(e, "depch"); v != nil {
			depch = clDart(v)
		}
		w("T\t" + dckEsc(depch))
	}
	return b.String()
}

// TestConformanceDepUpdate replays dep_update_cases.json.
func TestConformanceDepUpdate(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "dep_update_cases.json")
	x := &relCtx{t: t, model: clLoadModel(t, clStr(data, "model")), trees: map[string]*som.SomMetaTree{}}
	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	for i, cc := range cases {
		name := "depUpdate." + clStr(cc, "name")
		outcome, failure := func() (out *som.YamlMap, failure string) {
			defer func() {
				if r := recover(); r != nil {
					failure = "panicked: " + clDart(r)
					if e, ok := r.(error); ok {
						failure = "panicked: " + e.Error()
					}
				}
			}()
			return dupRunCase(cc, x), ""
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

	roles := map[string]bool{}
	kinds := map[string]bool{}
	for _, cc := range cases {
		plan := clGet(clGet(cc, "expect"), "plan")
		for _, p := range clList(clGet(plan, "create")) {
			roles[clStr(p, "role")] = true
		}
		for _, p := range clList(clGet(plan, "proposals")) {
			kinds[clStr(p, "kind")] = true
		}
	}
	var missingRoles []string
	for _, r := range []string{"candidate", "group", "change", "pullRequest", "recheck", "negotiation", "watch",
		"request"} {
		if !roles[r] {
			missingRoles = append(missingRoles, r)
		}
	}
	c.check("depUpdate.every provider kind is filed", len(missingRoles) == 0,
		"missing "+strings.Join(missingRoles, ", "))
	var missingKinds []string
	for _, k := range som.SpecDepProposalKinds() {
		if !kinds[string(k)] {
			missingKinds = append(missingKinds, string(k))
		}
	}
	c.check("depUpdate.every proposal kind is proposed", len(missingKinds) == 0,
		"missing "+strings.Join(missingKinds, ", "))

	clCheckLog(c, "depUpdate", "dep_update", dupLog(cases, outcomes), dfrUpdateSwitch("UPDATE_DEP_UPDATE"))
	c.finish()
}
