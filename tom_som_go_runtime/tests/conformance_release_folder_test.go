package tests

// The release-folder tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-FLD-INI, §RCY-PAR-ONE):
// CreateReleaseFolder over `release_folder_cases.json` (model
// `release.meta.json`), replayed as the Dart reference
// (`release_folder_case_runner.dart`) replays it: every case's outcome
// against its `expect`, and the log of the outcomes — `golden/release_folder/
// go.log` — against the committed file and byte for byte against
// `golden/release_folder/dart.log`.
//
// `UPDATE_RELEASE_FOLDER=1` (or `UPDATE_CORPUS=1`) rewrites `go.log`.

import (
	"errors"
	"fmt"
	"os"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// rfrLoad is the document d (`{name, file, edits}`) of a case, read and
// edited.
func rfrLoad(ctx *relCtx, d interface{}) *som.SpecDocument {
	doc := ctx.load(clStr(d, "file"))
	for _, e := range clList(clGet(d, "edits")) {
		path := clStr(e, "path")
		switch op := clStr(e, "op"); op {
		case "formField":
			doc.SetFormField(path, clStr(e, "field"), clStr(e, "value"))
		case "embedded":
			if err := som.SpecSetEmbedded(doc, path, clGet(e, "value"), ctx.model, nil); err != nil {
				panic(err.Error())
			}
		case "raw":
			binding := doc.EmbeddedBinding()
			doc.SetEmbeddedBinding(nil)
			if err := doc.SetContent(path, clStr(e, "value")); err != nil {
				panic(err.Error())
			}
			doc.SetEmbeddedBinding(binding)
		case "changes":
			doc.SetChanges(path, clStrList(clGet(e, "value")))
		case "clear":
			doc.RemoveValuesUnder(path)
		case "addItem":
			if _, err := doc.AddListItemWithSectionID(path, clStr(e, "sectionId")); err != nil {
				panic(err.Error())
			}
		default:
			panic("unknown edit " + op)
		}
	}
	return doc
}

// rfrYaml is doc as YAML, with its root's tree and no model version stamp.
func rfrYaml(ctx *relCtx, doc *som.SpecDocument) string {
	for _, r := range ctx.model.Roots {
		if doc.HasValuesUnder(r.SectionID) {
			return ctx.encode(doc, ctx.tree(r.Type))
		}
	}
	panic("a document without a root")
}

func rfrOptStr(v interface{}, key string) *string {
	if s, ok := clGet(v, key).(string); ok {
		return &s
	}
	return nil
}

// rfrRun is the outcome of the case c, as its `expect`.
func rfrRun(c interface{}, ctx *relCtx) *som.YamlMap {
	switch kind := clStr(c, "kind"); kind {
	case "versions":
		rows := []interface{}{}
		for _, p := range clList(clGet(c, "pairs")) {
			pair := clStrList(p)
			order := "above"
			switch cmp := som.CompareReleaseVersions(pair[1], pair[0]); {
			case cmp < 0:
				order = "below"
			case cmp == 0:
				order = "equal"
			}
			var bump interface{}
			if b, ok := som.ReleaseVersionBump(pair[0], pair[1]); ok {
				bump = b
			}
			rows = append(rows, []interface{}{pair[0], pair[1], order, bump})
		}
		return clObj("rows", rows)
	case "create":
		request := clGet(c, "request")
		var base *som.SpecReleaseFolderBase
		if b := clGet(c, "base"); b != nil {
			docs := []som.SpecNamedDocument{}
			for _, d := range clList(clGet(b, "documents")) {
				docs = append(docs, som.SpecNamedDocument{Name: clStr(d, "name"), Document: rfrLoad(ctx, d)})
			}
			prm := clGet(b, "prm")
			base = &som.SpecReleaseFolderBase{Documents: docs, PrmName: clStr(prm, "name"), Prm: rfrLoad(ctx, prm)}
		}
		releases := []*som.SpecRelease{}
		for _, r := range clList(clGet(c, "releases")) {
			set, err := som.NewSpecDocumentSet(ctx.model,
				[]som.SpecNamedDocument{{Name: clStr(r, "name"), Document: rfrLoad(ctx, r)}})
			if err != nil {
				panic(err.Error())
			}
			rel, err := som.ReadSpecRelease(set)
			if err != nil || rel == nil {
				panic("a release of the case does not read")
			}
			releases = append(releases, rel)
		}
		folder, err := som.CreateReleaseFolder(ctx.model, som.SpecReleaseFolderRequest{
			Product: clStr(request, "product"), Version: clStr(request, "version"),
			Kind: clStr(request, "kind"), Line: rfrOptStr(request, "line"),
			PrmName: rfrOptStr(request, "prmName"), Date: rfrOptStr(request, "date"),
			Author: rfrOptStr(request, "author"), Base: base, Releases: releases,
		})
		if err != nil {
			var refusal *som.SpecReleaseFolderRefusal
			if !errors.As(err, &refusal) {
				panic(err.Error())
			}
			return clObj("refused", refusal.ToJSON(), "folder", nil, "documents", nil, "prm", nil)
		}
		docs := som.NewYamlMap()
		for _, d := range folder.Documents {
			docs.Set(d.Name, rfrYaml(ctx, d.Document))
		}
		return clObj("refused", nil, "folder", folder.ToJSON(), "documents", docs, "prm", rfrYaml(ctx, folder.Prm))
	default:
		panic("unknown case kind " + kind)
	}
}

// TestConformanceReleaseFolder replays release_folder_cases.json.
func TestConformanceReleaseFolder(t *testing.T) {
	c := &checker{t: t}
	file := clReadCases(t, "release_folder_cases.json")
	ctx := &relCtx{t: t, model: clLoadModel(t, clStr(file, "model")), trees: map[string]*som.SomMetaTree{}}
	cases := clList(file.GetOr("cases"))
	outcomes := make([]interface{}, len(cases))
	for i, cc := range cases {
		name := "release_folder." + clStr(cc, "name")
		out, failure := func() (out *som.YamlMap, failure string) {
			defer func() {
				if r := recover(); r != nil {
					failure = fmt.Sprint(r)
				}
			}()
			return rfrRun(cc, ctx), ""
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
	t.Logf("release_folder: %d cases replayed", len(cases))
	update := "UPDATE_RELEASE_FOLDER"
	if os.Getenv("UPDATE_CORPUS") == "1" {
		update = "UPDATE_CORPUS"
	}
	clCheckLog(c, "release_folder", "release_folder", rfrLogOf(cases, outcomes), update)
	c.finish()
}

// rfrLogOf is the log of every case: a header, then per case a `CASE` line
// and the lines of its outcome.
func rfrLogOf(cases []interface{}, outcomes []interface{}) string {
	var b strings.Builder
	w := func(s string) { b.WriteString(s + "\n") }
	w("# TomSpecs SOM release folders — corpus/release_folder_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	ids := func(v interface{}) string {
		l := clStrList(v)
		if len(l) == 0 {
			return "-"
		}
		return strings.Join(l, ",")
	}
	for i, c := range cases {
		e := outcomes[i]
		kind := clStr(c, "kind")
		w(fmt.Sprintf("CASE\t%d\t%s\t%s", i, kind, clStr(c, "name")))
		switch kind {
		case "versions":
			rows := clList(clGet(e, "rows"))
			for _, r := range rows {
				l := clList(r)
				w("VERSION\t" + clDart(l[0]) + "\t" + clDart(l[1]) + "\t" + clDart(l[2]) + "\t" + clOpt(l[3]))
			}
			w(fmt.Sprintf("COUNT\t%d", len(rows)))
		case "create":
			if r := clGet(e, "refused"); r != nil {
				w("REFUSED\t" + clDart(clGet(r, "code")) + "\t" + clOpt(clGet(r, "concerns")) + "\t" +
					clOpt(clGet(r, "message")))
				if s := clGet(r, "set"); s != nil {
					w("SET\t" + clText(s))
				}
				continue
			}
			w("REFUSED\t-")
			f := clGet(e, "folder")
			if rel, ok := clGet(f, "release").(*som.YamlMap); ok {
				for _, k := range rel.Keys() {
					w("RELEASE\t" + k + "\t" + clOpt(rel.GetOr(k)))
				}
			}
			for _, k := range []string{"carried", "left"} {
				if m, ok := clGet(f, k).(*som.YamlMap); ok {
					for _, key := range m.Keys() {
						w(strings.ToUpper(k) + "\t" + key + "\t" + ids(m.GetOr(key)))
					}
				}
			}
			if m, ok := clGet(f, "stripped").(*som.YamlMap); ok {
				for _, key := range m.Keys() {
					w("STRIPPED\t" + key + "\t" + ids(m.GetOr(key)))
				}
			}
			docs, _ := clGet(e, "documents").(*som.YamlMap)
			n := 0
			if docs != nil {
				for _, key := range docs.Keys() {
					s, _ := docs.GetOr(key).(string)
					w("DOCUMENT\t" + key + "\t" + clEsc(s))
				}
				n = docs.Len()
			}
			w(fmt.Sprintf("COUNT\t%d", n))
			w("PRM\t" + clStr(f, "prm") + "\t" + clEsc(clStr(e, "prm")))
		}
	}
	return b.String()
}
