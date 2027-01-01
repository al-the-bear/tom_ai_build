package tests

// The change-set tier of the conformance corpus (`tom_specs_release_cycles.md`
// §RCY-MOD): ApplyChangeSetOps over the release tier's documents —
// `change_set_cases.json`, model `release.meta.json` — replayed as the Dart
// reference (`change_set_case_runner.dart`) replays it: every case's outcome
// against its `expect`, and the log — `golden/change_set/go.log` — against
// the committed file and byte for byte against `golden/change_set/dart.log`.
//
// `UPDATE_CHANGE_SET=1` (or `UPDATE_CORPUS=1`) rewrites `go.log`.

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

const csrPrm = "release.prm.tomspecs.yaml"

// csrRun is the outcome of the case c, as its `expect`.
func csrRun(c interface{}, ctx *relCtx) *som.YamlMap {
	docs := ctx.documents([]string{"release/release.prm.tomspecs.yaml", "release/release.sbp.tomspecs.yaml"},
		clGet(c, "edits"), nil)
	var prm, sbp *som.SpecDocument
	for _, d := range docs {
		switch d.Name {
		case csrPrm:
			prm = d.Document
		case "release.sbp.tomspecs.yaml":
			sbp = d.Document
		}
	}
	before := csrJSON(prm)
	ops := []som.SpecChangeSetOp{}
	for _, o := range clList(clGet(c, "ops")) {
		ops = append(ops, som.SpecChangeSetOpFromJSON(o.(*som.YamlMap)))
	}
	var blueprint *som.SpecDocument
	if clBool(c, "blueprint") {
		blueprint = sbp
	}
	r, err := som.ApplyChangeSetOps(ctx.model, prm, ops, blueprint)
	if err != nil {
		var e *som.SpecChangeSetError
		if !errors.As(err, &e) {
			panic(err.Error())
		}
		return clObj("refused", e.ToJSON(), "result", nil, "changeSet", nil)
	}
	if csrJSON(prm) != before {
		panic("ApplyChangeSetOps changed its input")
	}
	var changeSet interface{}
	if r.Prm != nil {
		set, err := som.NewSpecDocumentSet(ctx.model, []som.SpecNamedDocument{{Name: csrPrm, Document: r.Prm}})
		if err != nil {
			panic(err.Error())
		}
		rel, err := som.ReadSpecRelease(set)
		if err != nil || rel == nil {
			panic("the new PRM holds no release")
		}
		items := []interface{}{}
		for _, i := range rel.ChangeItems {
			v, err := som.SpecDecodeJSON(i.ToJSON())
			if err != nil {
				panic(err.Error())
			}
			m := v.(*som.YamlMap)
			out := som.NewYamlMap()
			for _, k := range m.Keys() {
				if k != "defect" && k != "path" {
					out.Set(k, m.GetOr(k))
				}
			}
			items = append(items, out)
		}
		changeSet = items
	}
	return clObj("refused", nil, "result", r.ToJSON(), "changeSet", changeSet)
}

// csrLog is the golden log of the cases' outcomes.
func csrLog(cases, outcomes []interface{}) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# TomSpecs SOM change set — corpus/change_set_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		e := outcomes[i]
		w(fmt.Sprintf("CASE\t%d\t%s", i, clStr(c, "name")))
		if r := clGet(e, "refused"); r != nil {
			w("REFUSED\t" + clDart(clGet(r, "code")) + "\t" + clEsc(clDart(clGet(r, "message"))))
			continue
		}
		result := clGet(e, "result")
		w("RESULT\t" + clDart(clGet(result, "applied")) + "\t" + clDart(clGet(result, "featureCheck")))
		for _, o := range clList(clGet(result, "ops")) {
			w("OP\t" + clEsc(clText(o)))
		}
		cs := "-"
		if v := clGet(e, "changeSet"); v != nil {
			cs = clEsc(clText(v))
		}
		w("CHANGESET\t" + cs)
	}
	return b.String()
}

// TestConformanceChangeSet replays change_set_cases.json.
func TestConformanceChangeSet(t *testing.T) {
	c := &checker{t: t}
	file := clReadCases(t, "change_set_cases.json")
	ctx := &relCtx{t: t, model: clLoadModel(t, clStr(file, "model")), trees: map[string]*som.SomMetaTree{}}
	cases := clList(file.GetOr("cases"))
	outcomes := make([]interface{}, len(cases))
	for i, cc := range cases {
		name := "change_set." + clStr(cc, "name")
		out, failure := func() (out *som.YamlMap, failure string) {
			defer func() {
				if r := recover(); r != nil {
					failure = fmt.Sprint(r)
				}
			}()
			return csrRun(cc, ctx), ""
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
	t.Logf("change_set: %d cases replayed", len(cases))
	update := "UPDATE_CHANGE_SET"
	if os.Getenv("UPDATE_CORPUS") == "1" {
		update = "UPDATE_CORPUS"
	}
	clCheckLog(c, "change_set", "change_set", csrLog(cases, outcomes), update)
	c.finish()
}

func csrJSON(d *som.SpecDocument) string {
	b, err := json.Marshal(d.ToJSON())
	if err != nil {
		panic(err.Error())
	}
	return string(b)
}
