package tests

// The semantic-diff tier of the conformance corpus (RC-T1,
// `tom_specs_release_cycles.md`): SpecDiffOf — two document sets compared
// document by document, every change `added`, `removed`, `moved` or
// `changed` with its old and new value, its text diff and its section's
// heading change ids, embedded values by entry, the marks modes, a subtree —
// and SpecDiffMarkdown, the report; `diff_cases.json`, replayed as the Dart
// reference (`diff_case_runner.dart`) replays it: every case's outcome
// against its `expect` (compact JSON, key order included), and the log —
// `golden/diff/go.log` — against the committed file and byte for byte
// against `golden/diff/dart.log`. `UPDATE_DIFF=1` (or `UPDATE_CORPUS=1`)
// rewrites `go.log`.

import (
	"errors"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// dfrAt is the change time of the marked edits (round_end_case_runner.dart).
const dfrAt = "2027-03-01T10:00+01:00"

// dfrLoadDoc is the case document d (`{name, file, edits}`, file null for an
// empty start), as `loadCaseDocument` of the Dart round-end runner builds it.
func dfrLoadDoc(x *cmCtx, d interface{}) *som.SpecDocument {
	var doc *som.SpecDocument
	if file, ok := clStrOpt(d, "file"); ok {
		doc = x.load(file, nil)
	} else {
		doc = som.NewSpecDocument()
	}
	writer := func(e interface{}) *som.SpecChangeWriter {
		items := []string{"CHI-ITEM-3"}
		if clHas(e, "items") && clGet(e, "items") != nil {
			items = clStrList(clGet(e, "items"))
		}
		w, err := som.NewSpecChangeWriter(doc, som.SpecChangeContext{ChangeItems: items, Author: "alice", At: dfrAt},
			x.model, x.schemas, nil)
		if err != nil {
			x.t.Fatalf("writer: %v", err)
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
		value := clGet(e, "value")
		sid, hasSid := clStrOpt(e, "sectionId")
		switch op := clStr(e, "op"); op {
		case "content":
			must(doc.SetContent(p, value.(string)))
		case "formField":
			doc.SetFormField(p, clStr(e, "field"), value.(string))
		case "headline":
			doc.SetHeadline(p, value.(string))
		case "codeSpec":
			doc.SetCodeSpec(p, value.(string))
		case "units":
			doc.SetUnits(p, value.(string))
		case "changes":
			doc.SetChanges(p, clStrList(value))
		case "embedded":
			must(doc.SetEmbedded(p, value, x.model, x.schemas))
		case "addItem":
			if hasSid {
				_, err := doc.AddListItemWithSectionID(p, sid)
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
			must(doc.SetItemSectionID(p, sid))
		case "clear":
			doc.RemoveValuesUnder(p)
		case "markContent":
			_, err := writer(e).SetContent(p, value.(string))
			must(err)
		case "markFormField":
			_, err := writer(e).SetFormField(p, clStr(e, "field"), value.(string))
			must(err)
		case "markHeadline":
			_, err := writer(e).SetHeadline(p, value.(string))
			must(err)
		case "markAddItem":
			_, err := writer(e).AddListItem(p, sid)
			must(err)
		case "markRemoveItem":
			writer(e).RemoveListItem(p)
		case "markMoveItem":
			_, err := writer(e).MoveListItem(x.model, p, clInt(e, "toIndex"), "")
			must(err)
		case "markItemId":
			must(writer(e).SetItemSectionID(p, sid))
		case "markEmbedded":
			must(writer(e).SetEmbedded(p, value))
		default:
			x.t.Fatalf("unknown edit %s", op)
		}
	}
	return doc
}

// dfrCtx is the change-marks context of a case file (its model and the
// corpus's change_schemas/).
func dfrCtx(t *testing.T, data interface{}) *cmCtx {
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

// dfrUpdateSwitch is the update switch that is on: UPDATE_CORPUS when set,
// else the table's own.
func dfrUpdateSwitch(own string) string {
	if os.Getenv("UPDATE_CORPUS") == "1" {
		return "UPDATE_CORPUS"
	}
	return own
}

func dfrDocs(x *cmCtx, list interface{}) []som.SpecNamedDocument {
	out := []som.SpecNamedDocument{}
	for _, d := range clList(list) {
		out = append(out, som.SpecNamedDocument{Name: clStr(d, "name"), Document: dfrLoadDoc(x, d)})
	}
	return out
}

func dfrRunCase(c interface{}, x *cmCtx) *som.YamlMap {
	path, _ := clStrOpt(c, "path")
	diff, err := som.SpecDiffOf(x.model, dfrDocs(x, clGet(c, "from")), dfrDocs(x, clGet(c, "to")),
		som.SpecDiffOptions{Marks: som.SpecDiffMarks(clStr(c, "marks")), Path: path, Schemas: x.schemas})
	if err != nil {
		var r *som.SpecDiffRefusal
		if errors.As(err, &r) {
			return clObj("refused", r.ToJSON(), "result", nil, "markdown", nil)
		}
		x.t.Fatalf("diff: %v", err)
	}
	return clObj("refused", nil, "result", diff.ToJSON(), "markdown", som.SpecDiffMarkdown(diff))
}

func dfrLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# TomSpecs SOM semantic diff — corpus/diff_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		e := outcomes[i]
		w("CASE\t" + strconv.Itoa(i) + "\t" + clStr(c, "name"))
		if r := clGet(e, "refused"); r != nil {
			w("REFUSED\t" + clStr(r, "code") + "\t" + clEsc(clStr(r, "message")))
			continue
		}
		result := clGet(e, "result")
		for _, d := range clList(clGet(result, "documents")) {
			w("DOCUMENT\t" + clStr(d, "document") + "\t" + clStr(d, "root"))
			for _, ch := range clList(clGet(d, "changes")) {
				w("CHANGE\t" + clEsc(clText(ch)))
			}
		}
		w("COUNTS\t" + clText(clGet(result, "counts")))
		w("MARKDOWN\t" + clEsc(clStr(e, "markdown")))
	}
	return b.String()
}

// TestConformanceDiff replays diff_cases.json.
func TestConformanceDiff(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "diff_cases.json")
	x := dfrCtx(t, data)
	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	for i, cc := range cases {
		outcome := dfrRunCase(cc, x)
		outcomes[i] = outcome
		got, want := clText(outcome), clText(clGet(cc, "expect"))
		c.check("diff."+clStr(cc, "name"), got == want, dfrTextDiff(got, want))
	}
	clCheckLog(c, "diff", "diff", dfrLog(cases, outcomes), dfrUpdateSwitch("UPDATE_DIFF"))
	c.finish()
}

// dfrTextDiff names the first character where got and want differ, with
// some context.
func dfrTextDiff(got, want string) string {
	i := 0
	for i < len(got) && i < len(want) && got[i] == want[i] {
		i++
	}
	if i == len(got) && i == len(want) {
		return ""
	}
	from := i - 120
	if from < 0 {
		from = 0
	}
	cut := func(s string) string {
		end := i + 200
		if end > len(s) {
			end = len(s)
		}
		if from > len(s) {
			return ""
		}
		return s[from:end]
	}
	return "at " + strconv.Itoa(i) + ":\n got  " + cut(got) + "\n want " + cut(want)
}
