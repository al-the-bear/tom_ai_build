package tests

// The clarification-merge tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-DEF-MRG): ClarificationWorklist,
// TestMappingsOfBacklinks and CheckClarifications over
// `clarification_cases.json` and the history-reset tier's model and
// documents, replayed as the Dart reference
// (`clarification_case_runner.dart`) replays it: every case's outcome
// against its `expect` (compact JSON, key order included), and the log —
// `golden/clarification/go.log` — against the committed file and byte for
// byte against `dart.log`.
//
// `UPDATE_CLARIFICATION=1` (or `UPDATE_CORPUS=1`) rewrites `go.log`.

import (
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

func clrMappings(list interface{}) []som.SpecImpactTestMapping {
	out := []som.SpecImpactTestMapping{}
	for _, t := range clList(list) {
		out = append(out, som.SpecImpactTestMapping{Test: clStr(t, "test"), Sections: clStrList(clGet(t, "sections"))})
	}
	return out
}

func clrRun(x *mbrCtx, c interface{}) *som.YamlMap {
	backlinks, isMap := clGet(c, "backlinks").(*som.YamlMap)
	var tests []som.SpecImpactTestMapping
	out := som.NewYamlMap()
	if isMap {
		tests = som.TestMappingsOfBacklinks(backlinks)
		ts := []interface{}{}
		for _, t := range tests {
			ts = append(ts, clObj("test", t.Test, "sections", clStrs(t.Sections)))
		}
		out.Set("tests", ts)
	} else {
		tests = clrMappings(clGet(c, "tests"))
	}
	switch kind := clStr(c, "kind"); kind {
	case "worklist":
		out.Set("worklist", som.ClarificationWorklist(x.documents(clGet(c, "edits")), tests,
			isrOptStr(clGet(c, "changeItem"))).ToJSON())
	case "check":
		var wtests []som.SpecImpactTestMapping
		if b, ok := clGet(c, "worklistBacklinks").(*som.YamlMap); ok {
			wtests = som.TestMappingsOfBacklinks(b)
		} else {
			wtests = clrMappings(clGet(c, "worklistTests"))
		}
		data := som.ClarificationWorklist(x.documents(nil), wtests, nil).ToJSON()
		v, err := som.SpecDecodeJSON(clText(data))
		if err != nil {
			x.t.Fatalf("worklist JSON: %v", err)
		}
		worklist := v.(*som.YamlMap)
		for _, d := range clList(clGet(c, "decisions")) {
			for _, it := range clList(worklist.GetOr("items")) {
				for _, cl := range clList(clGet(it, "clarifications")) {
					if clStr(cl, "sectionId") == clStr(d, "sectionId") {
						m := cl.(*som.YamlMap)
						m.Set("decision", clGet(d, "decision"))
						m.Set("reason", clGet(d, "reason"))
					}
				}
			}
		}
		out.Set("check", som.CheckClarifications(x.documents(clGet(c, "edits")), worklist, tests).ToJSON())
	default:
		x.t.Fatalf("unknown kind %s", kind)
	}
	return out
}

func clrJoined(list interface{}) string {
	l := []string{}
	for _, v := range clList(list) {
		l = append(l, clDart(v))
	}
	if len(l) == 0 {
		return "-"
	}
	return clEsc(strings.Join(l, ","))
}

func clrFields(m interface{}) string {
	mm, ok := m.(*som.YamlMap)
	if !ok || mm.Len() == 0 {
		return "-"
	}
	parts := []string{}
	for _, k := range mm.Keys() {
		parts = append(parts, k+"="+clDart(mm.GetOr(k)))
	}
	return clEsc(strings.Join(parts, "; "))
}

func clrLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# TomSpecs SOM clarification merge — corpus/clarification_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		e := outcomes[i]
		w("CASE\t" + isrItoa(i) + "\t" + clStr(c, "kind") + "\t" + clEsc(clStr(c, "name")))
		for _, t := range clList(e.GetOr("tests")) {
			w("TEST\t" + clEsc(clStr(t, "test")) + "\t" + clrJoined(clGet(t, "sections")))
		}
		if wl, ok := e.GetOr("worklist").(*som.YamlMap); ok {
			items := clList(wl.GetOr("items"))
			count := 0
			for _, it := range items {
				count += len(clList(clGet(it, "clarifications")))
			}
			w("WORKLIST\t" + clOpt(wl.GetOr("changeItem")) + "\t" + isrItoa(len(items)) + "\t" + isrItoa(count))
			for _, it := range items {
				w("ITEM\t" + clStr(it, "document") + "\t" + clStr(it, "sectionId") + "\t" + clStr(it, "path") + "\t" +
					clOpt(clGet(it, "headline")) + "\t" + clrFields(clGet(it, "mainText")))
				for _, x := range clList(clGet(it, "clarifications")) {
					w("CLARIFICATION\t" + clStr(x, "sectionId") + "\t" + clStr(x, "kind") + "\t" +
						clEsc(clStr(x, "origin")) + "\t" + clrJoined(clGet(x, "tests")) + "\t" + clrFields(clGet(x, "fields")))
				}
				for _, g := range clList(clGet(it, "overlaps")) {
					w("OVERLAP\t" + clrJoined(g))
				}
			}
		}
		if k, ok := e.GetOr("check").(*som.YamlMap); ok {
			for _, o := range clList(k.GetOr("clarifications")) {
				w("OUTCOME\t" + clStr(o, "document") + "\t" + clStr(o, "sectionId") + "\t" + clStr(o, "outcome"))
			}
			for _, f := range clList(k.GetOr("findings")) {
				w("FINDING\t" + clStr(f, "code") + "\t" + clStr(f, "document") + "\t" + clStr(f, "sectionId") + "\t" +
					clOpt(clGet(f, "test")) + "\t" + clEsc(clStr(f, "message")))
			}
		}
	}
	return b.String()
}

// TestConformanceClarification replays clarification_cases.json.
func TestConformanceClarification(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "clarification_cases.json")
	x := newMbrCtx(t)
	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	for i, cc := range cases {
		outcomes[i] = clrRun(x, cc)
		got, want := clText(outcomes[i]), clText(clGet(cc, "expect"))
		c.check("clarification."+clStr(cc, "name"), got == want, clFirstDiff(got, want)+"\ngot  "+got+"\nwant "+want)
	}
	clCheckLog(c, "clarification", "clarification", clrLog(cases, outcomes), isrUpdate("UPDATE_CLARIFICATION"))
	c.finish()
}
