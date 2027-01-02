package tests

// The round-end tier of the conformance corpus (`tom_specs_release_cycles.md`
// §RCY-MRK-RND; the change report format, `tom_specs_change_report.md`):
// CompareSpecVersions, the views it reads values through, DiffEmbeddedValues
// and RoundEnd — `round_end_cases.json`, replayed as the Dart reference
// (`round_end_case_runner.dart`) replays it: every case's outcome against its
// `expect` (compact JSON, key order included), and the log —
// `golden/round_end/go.log` — against the committed file and byte for byte
// against `golden/round_end/dart.log`. `UPDATE_ROUND_END=1` (or
// `UPDATE_CORPUS=1`) rewrites `go.log`.

import (
	"errors"
	"strconv"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// rerRootType is the root of doc: the first root of the model it holds
// values under.
func rerRootType(x *cmCtx, doc *som.SpecDocument) string {
	for _, r := range x.model.Roots {
		seg := r.SectionID
		if seg == "" {
			seg = r.Type
		}
		if doc.HasValuesUnder(seg) {
			return r.Type
		}
	}
	x.t.Fatalf("document of no root")
	return ""
}

// rerYaml is doc as YAML with its root's tree and no model version stamp.
func rerYaml(x *cmCtx, doc *som.SpecDocument) string {
	y, err := som.EncodeYaml(doc, x.tree(rerRootType(x, doc)), "")
	if err != nil {
		x.t.Fatalf("encode: %v", err)
	}
	return y
}

func rerRunCase(c interface{}, x *cmCtx) *som.YamlMap {
	switch clStr(c, "kind") {
	case "views":
		rows := []interface{}{}
		for _, t := range clStrList(clGet(c, "texts")) {
			rows = append(rows, []interface{}{t, som.SpecCompareViewText(t, som.SpecCompareViewRelease),
				som.SpecRoundOriginalText(t)})
		}
		return clObj("rows", rows)
	case "embeddedDiff":
		key, _ := clStrOpt(c, "itemKey")
		list := []interface{}{}
		for _, e := range som.DiffEmbeddedValues(clGet(c, "from"), clGet(c, "to"), key) {
			list = append(list, e.ToJSON())
		}
		return clObj("changes", list)
	case "compare":
		var model *som.SpecModel
		if clBool(c, "model") {
			model = x.model
		}
		cmp := som.CompareSpecVersions(dfrLoadDoc(x, clGet(c, "from")), dfrLoadDoc(x, clGet(c, "to")), model,
			som.SpecCompareView(clStr(c, "view")), x.schemas)
		return clObj("comparison", cmp.ToJSON())
	case "roundEnd":
		var step *string
		if s, ok := clStrOpt(c, "step"); ok {
			step = &s
		}
		r, err := som.RoundEnd(x.model, som.SpecRoundEndOptions{
			Prm:        dfrLoadDoc(x, clGet(c, "prm")),
			From:       dfrDocs(x, clGet(c, "from")),
			To:         dfrDocs(x, clGet(c, "to")),
			Round:      clStr(c, "round"),
			Step:       step,
			FromCommit: clStr(c, "fromCommit"),
			ToCommit:   clStr(c, "toCommit"),
			ReportOnly: clBool(c, "reportOnly"),
			Schemas:    x.schemas,
		})
		if err != nil {
			var ref *som.SpecRoundEndRefusal
			if errors.As(err, &ref) {
				return clObj("refused", ref.ToJSON(), "result", nil, "report", nil, "documents", nil)
			}
			x.t.Fatalf("roundEnd: %v", err)
		}
		docs := som.NewYamlMap()
		for _, nd := range r.Cleaned {
			docs.Set(nd.Name, rerYaml(x, nd.Document))
		}
		return clObj("refused", nil, "result", r.ToJSON(), "report", r.Report, "documents", docs)
	}
	x.t.Fatalf("unknown case kind %s", clStr(c, "kind"))
	return nil
}

func rerJSON(v interface{}) string { return clEsc(clText(v)) }

func rerList(v interface{}) string {
	l := clList(v)
	if len(l) == 0 {
		return "-"
	}
	parts := make([]string, len(l))
	for i, x := range l {
		parts[i] = clDart(x)
	}
	return clEsc(strings.Join(parts, ","))
}

func rerEmbedded(w func(string), list interface{}) {
	if list == nil {
		return
	}
	for _, e := range clList(list) {
		line := "EMBEDDED\t" + clStr(e, "kind") + "\t" + clOpt(clGet(e, "key")) + "\t" + clOpt(clGet(e, "address")) +
			"\t" + clEsc(clStr(e, "pointer")) + "\t" + rerJSON(clGet(e, "old")) + "\t" + rerJSON(clGet(e, "new"))
		if clBool(e, "planning") {
			line += "\tplanning"
		}
		w(line)
	}
}

func rerLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# TomSpecs SOM round end — corpus/round_end_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		e := outcomes[i]
		kind := clStr(c, "kind")
		w("CASE\t" + strconv.Itoa(i) + "\t" + kind + "\t" + clStr(c, "name"))
		switch kind {
		case "views":
			rows := clList(clGet(e, "rows"))
			for _, r := range rows {
				l := clList(r)
				w("VIEW\t" + clEsc(l[0].(string)) + "\t" + clEsc(l[1].(string)) + "\t" + clEsc(l[2].(string)))
			}
			w("COUNT\t" + strconv.Itoa(len(rows)))
		case "embeddedDiff":
			list := clGet(e, "changes")
			rerEmbedded(w, list)
			w("COUNT\t" + strconv.Itoa(len(clList(list))))
		case "compare":
			cmp := clGet(e, "comparison")
			changes := clList(clGet(cmp, "changes"))
			for _, ch := range changes {
				w("CHANGE\t" + clStr(ch, "kind") + "\t" + clStr(ch, "what") + "\t" + clEsc(clStr(ch, "path")) +
					"\t" + clOpt(clGet(ch, "fromPath")) + "\t" + clOpt(clGet(ch, "field")) + "\t" +
					clEsc(clStr(ch, "section")) + "\t" + clOpt(clGet(ch, "sectionId")) + "\t" +
					clOpt(clGet(ch, "old")) + "\t" + clOpt(clGet(ch, "new")))
				rerEmbedded(w, clGet(ch, "embedded"))
			}
			ren := clGet(cmp, "renamed").(*som.YamlMap)
			for _, k := range ren.Keys() {
				w("RENAMED\t" + k + "\t" + clDart(ren.GetOr(k)))
			}
			w("COUNT\t" + strconv.Itoa(len(changes)))
		case "roundEnd":
			if r := clGet(e, "refused"); r != nil {
				w("REFUSED\t" + clStr(r, "code") + "\t" + clOpt(clGet(r, "concerns")) + "\t" + clOpt(clGet(r, "message")))
				if s := clGet(r, "set"); s != nil {
					w("SET\t" + clText(s))
				}
				continue
			}
			w("REFUSED\t-")
			res := clGet(e, "result")
			rel := clGet(res, "release").(*som.YamlMap)
			for _, k := range rel.Keys() {
				w("RELEASE\t" + k + "\t" + clOpt(rel.GetOr(k)))
			}
			w("ROUND\t" + clStr(res, "round") + "\t" + clOpt(clGet(res, "step")) + "\t" + clStr(res, "fromCommit") +
				"\t" + clStr(res, "toCommit"))
			w("DOCUMENTS\t" + rerList(clGet(res, "documents")))
			changes := clList(clGet(res, "changes"))
			for _, ch := range changes {
				w("ROUNDCHANGE\t" + clStr(ch, "document") + "\t" + clStr(ch, "kind") + "\t" + clStr(ch, "what") + "\t" +
					clEsc(clStr(ch, "path")) + "\t" + clOpt(clGet(ch, "fromPath")) + "\t" + clOpt(clGet(ch, "field")) +
					"\t" + clEsc(clStr(ch, "section")) + "\t" + clEsc(clStr(ch, "chain")) + "\t" +
					clOpt(clGet(ch, "sectionId")) + "\t" + rerList(clGet(ch, "changeItems")) + "\t" +
					clDart(clGet(ch, "unattributed")) + "\t" + clOpt(clGet(ch, "old")) + "\t" + clOpt(clGet(ch, "new")))
				rerEmbedded(w, clGet(ch, "embedded"))
			}
			for _, s := range clList(clGet(res, "sections")) {
				n := clDart(clGet(s, "number"))
				w("SECTION\t" + n + "\t" + clStr(s, "document") + "\t" + clEsc(clStr(s, "path")) + "\t" +
					clEsc(clStr(s, "chain")) + "\t" + rerList(clGet(s, "changes")))
				if v := clGet(s, "start"); v != nil {
					w("START\t" + n + "\t" + clEsc(v.(string)))
				}
				if v := clGet(s, "now"); v != nil {
					w("NOW\t" + n + "\t" + clEsc(v.(string)))
				}
			}
			for _, pw := range clList(clGet(res, "planningWrites")) {
				w("PLANNING\t" + clStr(pw, "document") + "\t" + clEsc(clStr(pw, "path")) + "\t" +
					clOpt(clGet(pw, "address")) + "\t" + clEsc(clStr(pw, "pointer")) + "\t" + clStr(pw, "kind") + "\t" +
					rerJSON(clGet(pw, "old")) + "\t" + rerJSON(clGet(pw, "new")))
			}
			removed := clGet(res, "removed").(*som.YamlMap)
			for _, k := range removed.Keys() {
				for _, m := range clList(removed.GetOr(k)) {
					w("REMOVED\t" + k + "\t" + clEsc(clStr(m, "path")) + "\t" + clOpt(clGet(m, "field")))
				}
			}
			docs := clGet(e, "documents").(*som.YamlMap)
			for _, k := range docs.Keys() {
				w("DOCUMENT\t" + k + "\t" + clEsc(docs.GetOr(k).(string)))
			}
			w("REPORT\t" + clEsc(clStr(e, "report")))
			w("COUNT\t" + strconv.Itoa(len(changes)))
		}
	}
	return b.String()
}

// TestConformanceRoundEnd replays round_end_cases.json.
func TestConformanceRoundEnd(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "round_end_cases.json")
	x := dfrCtx(t, data)
	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	codes := map[string]bool{}
	for i, cc := range cases {
		outcome := rerRunCase(cc, x)
		outcomes[i] = outcome
		if r := clGet(outcome, "refused"); r != nil {
			codes[clStr(r, "code")] = true
		}
		got, want := clText(outcome), clText(clGet(cc, "expect"))
		c.check("round_end."+clStr(cc, "name"), got == want, dfrTextDiff(got, want))
	}
	for _, code := range som.SpecRoundEndRefusalCodes() {
		c.check("round_end refusal "+string(code)+" has a case", codes[string(code)], "")
	}
	clCheckLog(c, "round_end", "round_end", rerLog(cases, outcomes), dfrUpdateSwitch("UPDATE_ROUND_END"))
	c.finish()
}
