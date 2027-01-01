package tests

// The cross-product check tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-SYN-CHK, `tom_specs_model_rules.md`
// §9.7.1): SyncCheck over `sync_check_cases.json`, its models
// `release.meta.json` and `sync_partner.meta.json`, replayed as the Dart
// reference (`sync_check_case_runner.dart`) replays it: every case's outcome
// against its `expect`, and the log — `golden/sync_check/go.log` — against
// the committed file and byte for byte against `golden/sync_check/dart.log`.
// `UPDATE_SYNC_CHECK=1` (or `UPDATE_CORPUS=1`) rewrites `go.log`.

import (
	"strconv"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// scrModels are the models of the tier: `release` and `partner`.
type scrModels struct {
	release, partner *relCtx
}

func (m *scrModels) ctx(name string) *relCtx {
	if name == "partner" {
		return m.partner
	}
	return m.release
}

// scrLoad is the case document d (`{name, file, edits}`).
func scrLoad(x *relCtx, d interface{}) *som.SpecDocument {
	var doc *som.SpecDocument
	if file, ok := clStrOpt(d, "file"); ok {
		doc = x.load(file)
	} else {
		doc = som.NewSpecDocument()
	}
	for _, e := range clList(clGet(d, "edits")) {
		p := clStr(e, "path")
		var err error
		switch op := clStr(e, "op"); op {
		case "formField":
			doc.SetFormField(p, clStr(e, "field"), clStr(e, "value"))
		case "clear":
			doc.RemoveValuesUnder(p)
		case "addItem":
			_, err = doc.AddListItemWithSectionID(p, clStr(e, "sectionId"))
		case "itemId":
			err = doc.SetItemSectionID(p, clStr(e, "value"))
		case "changes":
			doc.SetChanges(p, clStrList(clGet(e, "value")))
		default:
			x.t.Fatalf("unknown edit %s", op)
		}
		if err != nil {
			x.t.Fatalf("edit %s: %v", p, err)
		}
	}
	return doc
}

func scrSide(m *scrModels, s interface{}) som.SpecSyncSide {
	x := m.ctx(clStr(s, "model"))
	docs := []som.SpecNamedDocument{}
	for _, d := range clList(clGet(s, "documents")) {
		docs = append(docs, som.SpecNamedDocument{Name: clStr(d, "name"), Document: scrLoad(m.release, d)})
	}
	set, err := som.NewSpecDocumentSet(x.model, docs)
	if err != nil {
		x.t.Fatalf("set: %v", err)
	}
	return som.SpecSyncSide{Product: clStr(s, "product"), Set: set}
}

func scrRunCase(c interface{}, m *scrModels) *som.YamlMap {
	var partner *som.SpecSyncSide
	if p := clGet(c, "partner"); p != nil {
		side := scrSide(m, p)
		partner = &side
	}
	agreed := map[string]som.SpecSyncAgreed{}
	if a, ok := clGet(c, "agreed").(*som.YamlMap); ok {
		for _, k := range a.Keys() {
			v := a.GetOr(k)
			agreed[k] = som.SpecSyncAgreed{Document: scrLoad(m.release, clGet(v, "document")), Path: clStr(v, "path")}
		}
	}
	var only []string
	if o := clGet(c, "only"); o != nil {
		only = clStrList(o)
		if only == nil {
			only = []string{}
		}
	}
	return som.SyncCheck(scrSide(m, clGet(c, "ours")), partner, clStr(c, "partnerProduct"), agreed, only).ToJSON()
}

func scrOpt(v interface{}) string {
	if v == nil {
		return "-"
	}
	return clEsc(clDart(v))
}

func scrLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# TomSpecs SOM cross-product check — corpus/sync_check_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		e := outcomes[i]
		w("CASE\t" + strconv.Itoa(i) + "\t" + clStr(c, "name"))
		for _, s := range clList(clGet(e, "sections")) {
			w("SECTION\t" + clStr(s, "section") + "\t" + clStr(s, "side") + "\t" + clStr(s, "verdict") + "\t" +
				scrOpt(clGet(s, "reason")))
			for _, x := range clList(clGet(s, "entries")) {
				w("ENTRY\t" + clEsc(clStr(x, "path")) + "\t" + scrOpt(clGet(x, "old")) + "\t" + scrOpt(clGet(x, "new")))
			}
			if nc := clStrList(clGet(s, "notComparable")); len(nc) > 0 {
				w("NOTCOMPARABLE\t" + clEsc(strings.Join(nc, ",")))
			}
			ours := clStrList(clGet(s, "ourChangeItems"))
			theirs := clStrList(clGet(s, "partnerChangeItems"))
			if len(ours) > 0 || len(theirs) > 0 {
				o, t := "-", "-"
				if len(ours) > 0 {
					o = strings.Join(ours, ",")
				}
				if len(theirs) > 0 {
					t = strings.Join(theirs, ",")
				}
				w("ITEMS\t" + o + "\t" + t)
			}
		}
		w("CLEAN\t" + clDart(clGet(e, "clean")))
	}
	return b.String()
}

// TestConformanceSyncCheck replays sync_check_cases.json.
func TestConformanceSyncCheck(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "sync_check_cases.json")
	m := &scrModels{
		release: &relCtx{t: t, model: clLoadModel(t, clStr(data, "model")), trees: map[string]*som.SomMetaTree{}},
		partner: &relCtx{t: t, model: clLoadModel(t, clStr(data, "partnerModel")), trees: map[string]*som.SomMetaTree{}},
	}
	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	for i, cc := range cases {
		outcome := scrRunCase(cc, m)
		outcomes[i] = outcome
		got, want := clText(outcome), clText(clGet(cc, "expect"))
		c.check("syncCheck."+clStr(cc, "name"), got == want, dfrTextDiff(got, want))
	}
	clCheckLog(c, "syncCheck", "sync_check", scrLog(cases, outcomes), dfrUpdateSwitch("UPDATE_SYNC_CHECK"))
	c.finish()
}
