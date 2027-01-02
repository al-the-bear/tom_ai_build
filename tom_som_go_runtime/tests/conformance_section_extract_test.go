package tests

// The section-extract tier of the conformance corpus (SOM §12.9;
// `tom_specs_model_rules.md` §9.7.1; tom_specs rcyfin2):
// SectionExtractInSet over `section_extract_cases.json`, its model
// `section_extract.meta.json` (documents the release tier's Blueprint and
// `section_extract/section_extract.iis.tomspecs.yaml`), replayed as the Dart
// reference (`section_extract_case_runner.dart`) replays it: every case's
// outcome against its `expect`.

import (
	"reflect"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// sxRunCase is the outcome of case c, as its `expect`.
func sxRunCase(c interface{}, x *relCtx) *som.YamlMap {
	set := x.set(relStrList(relGet(c, "documents")), nil, nil)
	file := relStr(c, "document")
	name := file
	for i := len(file) - 1; i >= 0; i-- {
		if file[i] == '/' {
			name = file[i+1:]
			break
		}
	}
	doc := set.Get(name)
	var with *som.SpecDocumentSet
	if b, _ := relGet(c, "set").(bool); b {
		with = set
	}
	ex := som.SectionExtractInSet(x.model, doc, relStr(c, "path"), with)
	render := func(d *som.SpecDocument, root string) string {
		md, err := d.ToMarkdown(x.model, root)
		if err != nil {
			panic(err.Error())
		}
		return md
	}
	fragments := []interface{}{}
	mds := som.NewYamlMap()
	for _, f := range ex.Fragments {
		var root interface{}
		if f.RootType != "" {
			root = f.RootType
		}
		fragments = append(fragments, clObj("name", f.Name, "rootType", root, "referenced", clStrs(f.Referenced)))
		mds.Set(f.Name, render(f.Document, f.RootType))
	}
	return clObj(
		"referenced", clStrs(ex.Referenced),
		"external", clStrs(ex.External),
		"fragments", fragments,
		"markdown", clObj("document", render(ex.Document, set.RootOf(name)), "fragments", mds),
	)
}

// TestConformanceSectionExtract replays section_extract_cases.json.
func TestConformanceSectionExtract(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "section_extract_cases.json")
	x := &relCtx{t: t, model: clLoadModel(t, clStr(data, "model")), trees: map[string]*som.SomMetaTree{}}
	withFragment := false
	for _, cc := range clList(data.GetOr("cases")) {
		got, want := clText(sxRunCase(cc, x)), clText(clGet(cc, "expect"))
		c.check("sectionExtract."+clStr(cc, "name"), got == want, dfrTextDiff(got, want))
		if len(clList(clGet(clGet(cc, "expect"), "fragments"))) > 0 {
			withFragment = true
		}
	}
	c.check("sectionExtract.a case takes an entry from another document", withFragment, "")
	c.finish()
}

const sxIis = "section_extract/section_extract.iis.tomspecs.yaml"
const sxItem = "IIS/externalInterfaces/EIE-INTE-LST-1"

// TestSectionExtractSetLookup covers the set lookup: an id of another
// document gives a fragment, the Blueprint is looked in last, and an id no
// document holds is external.
func TestSectionExtractSetLookup(t *testing.T) {
	data := clReadCases(t, "section_extract_cases.json")
	x := &relCtx{t: t, model: clLoadModel(t, clStr(data, "model")), trees: map[string]*som.SomMetaTree{}}
	files := []string{"release/release.sbp.tomspecs.yaml", "release/release.prm.tomspecs.yaml", sxIis}
	docs := x.documents(files, nil, nil)
	var prm *som.SpecDocument
	for _, d := range docs {
		if d.Name == "release.prm.tomspecs.yaml" {
			prm = d.Document
		}
	}

	// The Blueprint's feature, found in the Blueprint only.
	set, err := som.SpecDocumentSetFromFragments(x.model, docs)
	if err != nil {
		t.Fatal(err)
	}
	if set.Get("release.sbp.tomspecs.yaml") == nil {
		t.Fatal("no Blueprint in the set")
	}
	ex := som.SectionExtractInSet(x.model, set.Get("section_extract.iis.tomspecs.yaml"), sxItem, set)
	if len(ex.Fragments) != 1 || ex.Fragments[0].Name != "release.sbp.tomspecs.yaml" ||
		!reflect.DeepEqual(ex.Fragments[0].Referenced, []string{"SBP/FPE-ITEM-LST-1"}) {
		t.Fatalf("fragments %+v", ex.Fragments)
	}
	if !reflect.DeepEqual(ex.External, []string{"ERR-EXPORT-LIMIT"}) {
		t.Fatalf("external %v", ex.External)
	}

	// A PRM item carrying the feature's id: the PRM gives it, the Blueprint
	// last is not looked in.
	var item string
	for _, l := range prm.ListPaths() {
		if items := prm.ListItems(l); len(items) > 0 {
			item = items[0]
			break
		}
	}
	if item == "" {
		t.Fatal("the PRM holds no list item")
	}
	if err := prm.SetItemSectionID(item, "FPE-ITEM-1"); err != nil {
		t.Fatal(err)
	}
	set, err = som.SpecDocumentSetFromFragments(x.model, docs)
	if err != nil {
		t.Fatal(err)
	}
	ex = som.SectionExtractInSet(x.model, set.Get("section_extract.iis.tomspecs.yaml"), sxItem, set)
	if len(ex.Fragments) != 1 || ex.Fragments[0].Name != "release.prm.tomspecs.yaml" ||
		!reflect.DeepEqual(ex.Fragments[0].Referenced, []string{item}) {
		t.Fatalf("fragments %+v, want the PRM's %s", ex.Fragments, item)
	}
	if !reflect.DeepEqual(ex.External, []string{"ERR-EXPORT-LIMIT"}) {
		t.Fatalf("external %v", ex.External)
	}

	// Without the set, nothing is looked up.
	ex = som.SectionExtract(x.model, set.Get("section_extract.iis.tomspecs.yaml"), sxItem)
	if len(ex.Fragments) != 0 || !reflect.DeepEqual(ex.External, []string{"FPE-ITEM-1", "ERR-EXPORT-LIMIT"}) {
		t.Fatalf("without the set: fragments %+v, external %v", ex.Fragments, ex.External)
	}
}

// TestExtractBodyDocuments covers the split of an extract's text.
func TestExtractBodyDocuments(t *testing.T) {
	for _, tc := range []struct {
		text string
		want []string
	}{
		{"a: 1\n", []string{"a: 1\n"}},
		{"a: 1\n---\nb: 2\n", []string{"a: 1\n", "b: 2\n"}},
		{"a: 1\n---\n\n  \n---\nb: 2", []string{"a: 1\n", "b: 2"}},
		{"---\na: 1\n", []string{"", "a: 1\n"}},
		{"a: 1\n--- x\n----\n", []string{"a: 1\n--- x\n----\n"}},
		{"a: 1\n---", []string{"a: 1\n"}},
	} {
		if got := som.ExtractBodyDocuments(tc.text); !reflect.DeepEqual(got, tc.want) {
			t.Errorf("ExtractBodyDocuments(%q) = %q, want %q", tc.text, got, tc.want)
		}
	}
}
