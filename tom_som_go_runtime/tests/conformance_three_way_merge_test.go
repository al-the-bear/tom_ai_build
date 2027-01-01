package tests

// The three-way merge tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-PAR-TAK): MergeThreeWay and
// SplitIntoFragments — `three_way_merge_cases.json` over the change-marks
// tier's model and document, replayed as the Dart reference
// (`three_way_merge_case_runner.dart`) replays it: every case's outcome
// against its `expect`, and the log of the outcomes —
// `golden/three_way_merge/go.log` — against the committed file and byte for
// byte against `golden/three_way_merge/dart.log`.
//
// `UPDATE_THREE_WAY_MERGE=1` (or `UPDATE_CORPUS=1`) rewrites `go.log`.

import (
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// twrAt is the change time the case documents' marks record.
const twrAt = "2027-03-01T10:00+01:00"

// twrContext is the change-marks context of a case file: its model, the
// corpus's change schemas first.
func twrContext(t *testing.T, data *som.YamlMap) *cmCtx {
	corpus, err := filepath.Abs(corpusRel)
	if err != nil {
		t.Fatalf("corpus dir: %v", err)
	}
	return &cmCtx{
		t:       t,
		model:   clLoadModel(t, clStr(data, "model")),
		schemas: som.NewSpecSchemaResolver([]string{filepath.Join(corpus, "change_schemas")}, corpus, nil),
		trees:   map[string]*som.SomMetaTree{},
	}
}

// twrLoad is the document of a case (`{file, edits}`), as the round-end
// tier builds it: a null file is an empty document.
func twrLoad(x *cmCtx, d interface{}) *som.SpecDocument {
	var doc *som.SpecDocument
	if file, ok := clStrOpt(d, "file"); ok {
		doc = x.load(file, nil)
	} else {
		doc = som.NewSpecDocument()
	}
	writer := func(e interface{}) *som.SpecChangeWriter {
		items := []string{"CHI-ITEM-3"}
		if clHas(e, "items") {
			items = clStrList(clGet(e, "items"))
		}
		w, err := som.NewSpecChangeWriter(doc, som.SpecChangeContext{ChangeItems: items, Author: "alice", At: twrAt},
			x.model, x.schemas, nil)
		if err != nil {
			x.t.Fatalf("change writer: %v", err)
		}
		return w
	}
	must := func(err error) {
		if err != nil {
			x.t.Fatalf("edit: %v", err)
		}
	}
	for _, e := range clList(clGet(d, "edits")) {
		p := clStr(e, "path")
		v := clStr(e, "value")
		switch op := clStr(e, "op"); op {
		case "content":
			must(doc.SetContent(p, v))
		case "formField":
			doc.SetFormField(p, clStr(e, "field"), v)
		case "headline":
			doc.SetHeadline(p, v)
		case "codeSpec":
			doc.SetCodeSpec(p, v)
		case "units":
			doc.SetUnits(p, v)
		case "changes":
			doc.SetChanges(p, clStrList(clGet(e, "value")))
		case "embedded":
			must(doc.SetEmbedded(p, clGet(e, "value"), x.model, x.schemas))
		case "addItem":
			if id, ok := clStrOpt(e, "sectionId"); ok {
				_, err := doc.AddListItemWithSectionID(p, id)
				must(err)
			} else {
				doc.AddListItem(p)
			}
		case "removeItem":
			doc.RemoveListItem(p)
		case "moveItem":
			_, err := doc.MoveListItem(x.model, p, clInt(e, "toIndex"), "")
			must(err)
		case "itemId":
			must(doc.SetItemSectionID(p, clStr(e, "sectionId")))
		case "clear":
			doc.RemoveValuesUnder(p)
		case "markContent":
			_, err := writer(e).SetContent(p, v)
			must(err)
		case "markFormField":
			_, err := writer(e).SetFormField(p, clStr(e, "field"), v)
			must(err)
		case "markHeadline":
			_, err := writer(e).SetHeadline(p, v)
			must(err)
		case "markAddItem":
			_, err := writer(e).AddListItem(p, clStr(e, "sectionId"))
			must(err)
		case "markRemoveItem":
			writer(e).RemoveListItem(p)
		case "markMoveItem":
			_, err := writer(e).MoveListItem(x.model, p, clInt(e, "toIndex"), "")
			must(err)
		case "markItemId":
			must(writer(e).SetItemSectionID(p, clStr(e, "sectionId")))
		case "markEmbedded":
			must(writer(e).SetEmbedded(p, clGet(e, "value")))
		default:
			x.t.Fatalf("unknown edit %s", op)
		}
	}
	return doc
}

// twrYaml is doc as YAML, under the tree of the root it populates.
func twrYaml(x *cmCtx, doc *som.SpecDocument) string {
	root := ""
	for _, r := range x.model.Roots {
		id := r.SectionID
		if id == "" {
			id = r.Type
		}
		if doc.HasValuesUnder(id) {
			root = r.Type
			break
		}
	}
	y, err := som.EncodeYaml(doc, x.tree(root), "")
	if err != nil {
		x.t.Fatalf("encode: %v", err)
	}
	return y
}

func twrRunCase(c interface{}, x *cmCtx) *som.YamlMap {
	base := twrLoad(x, clGet(c, "base"))
	theirs := twrLoad(x, clGet(c, "theirs"))
	path, _ := clStrOpt(c, "path")
	options := som.SpecThreeWayOptions{Model: x.model, Path: path}
	result := func(r *som.SpecThreeWayResult) *som.YamlMap {
		m := clObj("clean", r.Clean())
		j := r.Report.ToJSON()
		for _, k := range j.Keys() {
			m.Set(k, j.GetOr(k))
		}
		return m
	}
	if clStr(c, "kind") == "split" {
		var fragments []som.SpecNamedDocument
		var parts []som.SpecAssemblyFragment
		for _, f := range clList(clGet(c, "ours")) {
			d := twrLoad(x, f)
			fragments = append(fragments, som.SpecNamedDocument{Name: clStr(f, "name"), Document: d})
			parts = append(parts, som.SpecAssemblyFragment{Name: clStr(f, "name"), Document: d})
		}
		ours := som.SpecDocumentAssemble(parts).Document
		r, err := som.MergeThreeWay(base, ours, theirs, options)
		if err != nil {
			x.t.Fatalf("merge: %v", err)
		}
		back := clObj()
		for _, f := range som.SplitIntoFragments(x.model, r.Merged, fragments) {
			back.Set(f.Name, twrYaml(x, f.Document))
		}
		return clObj("result", result(r), "fragments", back)
	}
	ours := twrLoad(x, clGet(c, "ours"))
	r, err := som.MergeThreeWay(base, ours, theirs, options)
	if err != nil {
		x.t.Fatalf("merge: %v", err)
	}
	return clObj("result", result(r), "yaml", twrYaml(x, r.Merged))
}

func twrLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	b.WriteString("# TomSpecs SOM three-way merge — corpus/three_way_merge_cases.json.\n")
	b.WriteString("# Dart and TypeScript must emit byte-identical output.\n")
	b.WriteString("FORMAT\t1\n")
	for i, c := range cases {
		e := outcomes[i]
		b.WriteString("CASE\t" + strconv.Itoa(i) + "\t" + clStr(c, "name") + "\n")
		b.WriteString("RESULT\t" + clEsc(clText(e.GetOr("result"))) + "\n")
		if f, ok := e.GetOr("fragments").(*som.YamlMap); ok {
			for _, k := range f.Keys() {
				b.WriteString("FRAGMENT\t" + k + "\t" + clEsc(clDart(f.GetOr(k))) + "\n")
			}
		} else {
			b.WriteString("YAML\t" + clEsc(clStr(e, "yaml")) + "\n")
		}
	}
	return b.String()
}

// twrUpdate is the update switch of a table: `1` when its own variable or
// UPDATE_CORPUS is set to 1.
func twrUpdate(own string) string {
	if os.Getenv("UPDATE_CORPUS") == "1" {
		_ = os.Setenv(own, "1")
	}
	return own
}

// TestConformanceThreeWayMerge replays three_way_merge_cases.json.
func TestConformanceThreeWayMerge(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "three_way_merge_cases.json")
	x := twrContext(t, data)
	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	for i, cc := range cases {
		outcomes[i] = twrRunCase(cc, x)
		got, want := clText(outcomes[i]), clText(clGet(cc, "expect"))
		c.check("threeWayMerge."+clStr(cc, "name"), got == want, "got "+got+" want "+want)
	}
	clCheckLog(c, "threeWayMerge", "three_way_merge", twrLog(cases, outcomes), twrUpdate("UPDATE_THREE_WAY_MERGE"))
	c.finish()
}
