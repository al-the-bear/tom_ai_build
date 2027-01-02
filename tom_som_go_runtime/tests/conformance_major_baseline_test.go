package tests

// The history-reset tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-MAJ): MajorBaseline over
// `major_baseline_cases.json`, its model `major_baseline.meta.json` and its
// documents `major_baseline/major_baseline.{sbp,prm}.tomspecs.yaml`, replayed
// as the Dart reference (`major_baseline_case_runner.dart`) replays it: every
// case's outcome against its `expect` (compact JSON, key order included), and
// the log — `golden/major_baseline/go.log` — against the committed file and
// byte for byte against `dart.log`.
//
// `UPDATE_MAJOR_BASELINE=1` (or `UPDATE_CORPUS=1`) rewrites `go.log`.

import (
	"sort"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

const (
	mbrSbpFile = "major_baseline/major_baseline.sbp.tomspecs.yaml"
	mbrPrmFile = "major_baseline/major_baseline.prm.tomspecs.yaml"
	mbrSbp     = "major_baseline.sbp.tomspecs.yaml"
	mbrPrm     = "major_baseline.prm.tomspecs.yaml"
)

// mbrCtx holds the tier's model.
type mbrCtx struct {
	t     *testing.T
	model *som.SpecModel
}

func newMbrCtx(t *testing.T) *mbrCtx {
	return &mbrCtx{t: t, model: clLoadModel(t, "major_baseline.meta.json")}
}

func (x *mbrCtx) load(file, rootType string) *som.SpecDocument {
	tree, err := som.BuildSomMetaTree(x.model, rootType)
	if err != nil {
		x.t.Fatalf("meta tree %s: %v", rootType, err)
	}
	d, err := som.FromYaml(readCorpus(x.t, file), tree)
	if err != nil {
		x.t.Fatalf("%s: %v", file, err)
	}
	return d
}

// documents are the tier's two documents, by name, with edits applied.
func (x *mbrCtx) documents(edits interface{}) map[string]*som.SpecDocument {
	docs := map[string]*som.SpecDocument{
		mbrSbp: x.load(mbrSbpFile, "D00SolutionBlueprint"),
		mbrPrm: x.load(mbrPrmFile, "D14ProductReleaseManagement"),
	}
	for _, e := range clList(edits) {
		d := docs[clStr(e, "document")]
		path := clStr(e, "path")
		switch op := clStr(e, "op"); op {
		case "formField":
			d.SetFormField(path, clStr(e, "field"), clStr(e, "value"))
		case "clear":
			d.RemoveValuesUnder(path)
		case "addItem":
			if _, err := d.AddListItemWithSectionID(path, clStr(e, "sectionId")); err != nil {
				x.t.Fatalf("addItem: %v", err)
			}
		case "removeItem":
			d.RemoveListItem(path)
		default:
			x.t.Fatalf("unknown edit %s", op)
		}
	}
	return docs
}

func mbrPart(r interface{}) som.SpecReleasePart {
	return som.SpecReleasePart{Path: "PRM/release/content", Version: isrOptStr(clGet(r, "version")),
		Kind: isrOptStr(clGet(r, "kind")), Status: isrOptStr(clGet(r, "status")), Tag: isrOptStr(clGet(r, "tag"))}
}

// mbrRevisionEntries are the values of every entry of list in doc: its id
// and form.
func mbrRevisionEntries(doc *som.SpecDocument, list string) []interface{} {
	out := []interface{}{}
	for _, item := range doc.ListItems(list) {
		names := doc.FormFieldNames(item + "/content")
		sort.Strings(names)
		fields := som.NewYamlMap()
		for _, f := range names {
			v, ok := doc.FormField(item+"/content", f)
			fields.Set(f, clOptStr(v, ok))
		}
		out = append(out, clObj("path", item, "id", som.SpecItemIDOf(doc, item), "fields", fields))
	}
	return out
}

func (x *mbrCtx) run(c interface{}) *som.YamlMap {
	docs := x.documents(clGet(c, "edits"))
	reachable := map[string]bool{}
	for _, r := range clStrList(clGet(c, "reachable")) {
		reachable[r] = true
	}
	r, err := som.MajorBaseline(x.model, som.SpecMajorBaselineInput{
		Documents:      docs,
		Release:        mbrPart(clGet(c, "release")),
		Previous:       mbrPart(clGet(c, "previous")),
		Reachable:      func(rev string) bool { return reachable[rev] },
		DeliveryRecord: clStr(c, "deliveryRecord"),
		Date:           clStr(c, "date"),
		Author:         isrOptStr(clGet(c, "author")),
	})
	if err != nil {
		ref, ok := err.(*som.SpecMajorBaselineRefusal)
		if !ok {
			x.t.Fatalf("majorBaseline: %v", err)
		}
		return clObj("refused", ref.ToJSON())
	}
	out := r.ToJSON()
	written := som.NewYamlMap()
	for _, d := range r.Documents {
		if w := r.Written[d.Name]; w != nil {
			written.Set(d.Name, mbrRevisionEntries(w, *d.List))
		}
	}
	out.Set("written", written)
	return out
}

func mbrLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# TomSpecs SOM history reset at a major — corpus/major_baseline_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		e := outcomes[i]
		w("CASE\t" + isrItoa(i) + "\t" + clStr(c, "name"))
		if r, ok := e.GetOr("refused").(*som.YamlMap); ok {
			w("REFUSED\t" + clDart(r.GetOr("code")) + "\t" + clOpt(r.GetOr("concerns")) + "\t" +
				clEsc(clDart(r.GetOr("message"))))
			for _, x := range clList(r.GetOr("entries")) {
				w("UNREACHABLE\t" + clStr(x, "document") + "\t" + clStr(x, "id") + "\t" + clOpt(clGet(x, "changeId")))
			}
			continue
		}
		entry := e.GetOr("entry")
		w("BASELINE\t" + clDart(e.GetOr("major")) + "\t" + clDart(e.GetOr("release")) + "\t" +
			clDart(e.GetOr("previous")) + "\t" + clDart(e.GetOr("tag")) + "\t" + clDart(clGet(entry, "id")))
		w("ENTRY\t" + clDart(clGet(entry, "version")) + "\t" + clDart(clGet(entry, "date")) + "\t" +
			clDart(clGet(entry, "changeId")) + "\t" + clEsc(clDart(clGet(entry, "summary"))))
		written := e.GetOr("written")
		for _, d := range clList(e.GetOr("documents")) {
			w("DOCUMENT\t" + clStr(d, "name") + "\t" + clStr(d, "status") + "\t" + clOpt(clGet(d, "entry")) + "\t" +
				clOpt(clGet(d, "author")))
			for _, x := range clList(clGet(d, "dropped")) {
				w("DROPPED\t" + clStr(x, "id") + "\t" + clOpt(clGet(x, "version")) + "\t" + clOpt(clGet(x, "changeId")))
			}
			for _, x := range clList(clGet(written, clStr(d, "name"))) {
				f := clGet(x, "fields")
				w("KEPT\t" + clStr(x, "id") + "\t" + clOpt(clGet(f, "version")) + "\t" + clOpt(clGet(f, "author")) +
					"\t" + clOpt(clGet(f, "changeId")))
			}
		}
	}
	return b.String()
}

// TestConformanceMajorBaseline replays major_baseline_cases.json.
func TestConformanceMajorBaseline(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "major_baseline_cases.json")
	x := newMbrCtx(t)
	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	for i, cc := range cases {
		outcomes[i] = x.run(cc)
		got, want := clText(outcomes[i]), clText(clGet(cc, "expect"))
		c.check("majorBaseline."+clStr(cc, "name"), got == want, clFirstDiff(got, want)+"\ngot  "+got+"\nwant "+want)
	}
	clCheckLog(c, "majorBaseline", "major_baseline", mbrLog(cases, outcomes), isrUpdate("UPDATE_MAJOR_BASELINE"))
	c.finish()
}
