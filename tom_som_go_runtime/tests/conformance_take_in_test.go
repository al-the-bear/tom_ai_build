package tests

// The take-in tier of the conformance corpus (`tom_specs_release_cycles.md`
// §RCY-PAR-TAK): TakeIn — `take_in_cases.json` over the change-marks tier's
// model and documents, replayed as the Dart reference
// (`take_in_case_runner.dart`) replays it: every case's outcome against its
// `expect`, and the log of the outcomes — `golden/take_in/go.log` — against
// the committed file and byte for byte against `golden/take_in/dart.log`.
//
// `UPDATE_TAKE_IN=1` (or `UPDATE_CORPUS=1`) rewrites `go.log`.

import (
	"errors"
	"strconv"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

func tirRunCase(c interface{}, x *cmCtx) *som.YamlMap {
	side := func(s interface{}) som.SpecTakeInSide {
		return som.SpecTakeInSide{
			Documents: []som.SpecNamedDocument{{Name: "a.sbp.tomspecs.yaml", Document: twrLoad(x, clGet(s, "sbp"))}},
			Prm:       twrLoad(x, clGet(s, "prm")),
		}
	}
	var others []*som.SpecDocument
	for _, o := range clList(clGet(c, "others")) {
		others = append(others, twrLoad(x, o))
	}
	var phase *int
	if clGet(c, "phase") != nil {
		p := clInt(c, "phase")
		phase = &p
	}
	r, err := som.TakeIn(x.model, som.SpecTakeInRequest{
		Release: side(clGet(c, "release")),
		From:    side(clGet(c, "from")),
		Base:    side(clGet(c, "base")),
		Others:  others,
		Impact:  clGet(c, "impact"),
		Phase:   phase,
		Date:    "2027-03-01",
		Author:  "alice",
		At:      twrAt,
		Schemas: x.schemas,
	})
	if err != nil {
		var refusal *som.SpecTakeInRefusal
		if !errors.As(err, &refusal) {
			x.t.Fatalf("take-in: %v", err)
		}
		return clObj("refused", refusal.ToJSON(), "result", nil, "documents", nil, "prm", nil)
	}
	docs := clObj()
	for _, n := range r.Changed {
		docs.Set(n, twrYaml(x, r.Document(n)))
	}
	var prm interface{}
	if r.Prm != nil {
		prm = twrYaml(x, r.Prm)
	}
	return clObj("refused", nil, "result", r.ToJSON(), "documents", docs, "prm", prm)
}

func tirLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	b.WriteString("# TomSpecs SOM take-in — corpus/take_in_cases.json.\n")
	b.WriteString("# Dart and TypeScript must emit byte-identical output.\n")
	b.WriteString("FORMAT\t1\n")
	for i, c := range cases {
		e := outcomes[i]
		b.WriteString("CASE\t" + strconv.Itoa(i) + "\t" + clStr(c, "name") + "\n")
		if r := e.GetOr("refused"); r != nil {
			b.WriteString("REFUSED\t" + clStr(r, "code") + "\t" + clEsc(clDart(clGet(r, "message"))) + "\n")
			continue
		}
		b.WriteString("RESULT\t" + clEsc(clText(e.GetOr("result"))) + "\n")
		docs, _ := e.GetOr("documents").(*som.YamlMap)
		for _, k := range docs.Keys() {
			b.WriteString("DOCUMENT\t" + k + "\t" + clEsc(clDart(docs.GetOr(k))) + "\n")
		}
		prm := "-"
		if p := e.GetOr("prm"); p != nil {
			prm = clDart(p)
		}
		b.WriteString("PRM\t" + clEsc(prm) + "\n")
	}
	return b.String()
}

// TestConformanceTakeIn replays take_in_cases.json.
func TestConformanceTakeIn(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "take_in_cases.json")
	x := twrContext(t, data)
	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	for i, cc := range cases {
		outcomes[i] = tirRunCase(cc, x)
		got, want := clText(outcomes[i]), clText(clGet(cc, "expect"))
		c.check("takeIn."+clStr(cc, "name"), got == want, "got "+got+" want "+want)
	}
	clCheckLog(c, "takeIn", "take_in", tirLog(cases, outcomes), twrUpdate("UPDATE_TAKE_IN"))
	c.finish()
}
