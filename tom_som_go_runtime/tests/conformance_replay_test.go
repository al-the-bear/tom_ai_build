package tests

// The replay tier of the conformance corpus (`tom_specs_release_cycles.md`
// §RCY-PAR-REP): Replay, OweReplay and OwedReplayStates —
// `replay_cases.json` over the release tier's model and documents, replayed
// as the Dart reference (`replay_case_runner.dart`) replays it: every case's
// outcome against its `expect`, and the log of the outcomes —
// `golden/replay/go.log` — against the committed file and byte for byte
// against `golden/replay/dart.log`.
//
// `UPDATE_REPLAY=1` (or `UPDATE_CORPUS=1`) rewrites `go.log`.

import (
	"errors"
	"strconv"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// rprLoad is the document of a case (`{name, file, edits}`), read and
// edited; a null file is an empty document.
func rprLoad(x *relCtx, d interface{}) *som.SpecDocument {
	var doc *som.SpecDocument
	if file, ok := clStrOpt(d, "file"); ok {
		doc = x.load(file)
	} else {
		doc = som.NewSpecDocument()
	}
	for _, e := range clList(clGet(d, "edits")) {
		p := clStr(e, "path")
		switch op := clStr(e, "op"); op {
		case "formField":
			doc.SetFormField(p, clStr(e, "field"), clStr(e, "value"))
		case "embedded":
			if err := doc.SetEmbedded(p, clGet(e, "value"), x.model, nil); err != nil {
				x.t.Fatalf("edit embedded %s: %v", p, err)
			}
		case "raw":
			binding := doc.EmbeddedBinding()
			doc.SetEmbeddedBinding(nil)
			if err := doc.SetContent(p, clStr(e, "value")); err != nil {
				x.t.Fatalf("edit raw %s: %v", p, err)
			}
			doc.SetEmbeddedBinding(binding)
		case "changes":
			doc.SetChanges(p, clStrList(clGet(e, "value")))
		case "clear":
			doc.RemoveValuesUnder(p)
		case "addItem":
			if _, err := doc.AddListItemWithSectionID(p, clStr(e, "sectionId")); err != nil {
				x.t.Fatalf("edit addItem %s: %v", p, err)
			}
		default:
			x.t.Fatalf("unknown edit %s", op)
		}
	}
	return doc
}

func rprYaml(x *relCtx, doc *som.SpecDocument) string {
	for _, r := range x.model.Roots {
		if doc.HasValuesUnder(r.SectionID) {
			return x.encode(doc, x.tree(r.Type))
		}
	}
	x.t.Fatalf("a document without a root")
	return ""
}

func rprRead(x *relCtx, d interface{}) *som.SpecRelease {
	set, err := som.NewSpecDocumentSet(x.model, []som.SpecNamedDocument{{Name: clStr(d, "name"),
		Document: rprLoad(x, d)}})
	if err != nil {
		x.t.Fatalf("set: %v", err)
	}
	r, err := som.ReadSpecRelease(set)
	if err != nil || r == nil {
		x.t.Fatalf("release of %s: %v", clStr(d, "name"), err)
	}
	return r
}

func rprRefused(err error, x *relCtx) *som.YamlMap {
	var rr *som.SpecReplayRefusal
	var fr *som.SpecReleaseFolderRefusal
	var r *som.YamlMap
	source := "replay"
	switch {
	case errors.As(err, &rr):
		r = rr.ToJSON()
	case errors.As(err, &fr):
		r, source = fr.ToJSON(), "folder"
	default:
		x.t.Fatalf("replay: %v", err)
	}
	return clObj("refused", clObj("source", source, "code", r.GetOr("code"), "concerns", r.GetOr("concerns"),
		"message", r.GetOr("message")), "result", nil, "prm", nil)
}

func rprRunCase(c interface{}, x *relCtx) *som.YamlMap {
	switch clStr(c, "kind") {
	case "replay":
		request := clGet(c, "request")
		o := clGet(c, "onto")
		var docs []som.SpecNamedDocument
		for _, d := range clList(clGet(o, "documents")) {
			docs = append(docs, som.SpecNamedDocument{Name: clStr(d, "name"), Document: rprLoad(x, d)})
		}
		var line *string
		if l, ok := clStrOpt(request, "line"); ok {
			line = &l
		}
		var sel []string
		if clGet(request, "select") != nil {
			sel = clStrList(clGet(request, "select"))
			if sel == nil {
				sel = []string{}
			}
		}
		var releases []*som.SpecRelease
		for _, d := range clList(clGet(c, "releases")) {
			releases = append(releases, rprRead(x, d))
		}
		r, err := som.Replay(x.model, som.SpecReplayRequest{
			Items: rprLoad(x, clGet(c, "items")),
			Onto: som.SpecReleaseFolderBase{Documents: docs, PrmName: clStr(clGet(o, "prm"), "name"),
				Prm: rprLoad(x, clGet(o, "prm"))},
			Version:  clStr(request, "version"),
			Line:     line,
			Select:   sel,
			Releases: releases,
		})
		if err != nil {
			return rprRefused(err, x)
		}
		return clObj("refused", nil, "result", r.ToJSON(), "prm", rprYaml(x, r.Folder.Prm))
	case "owe":
		var date *string
		if d, ok := clStrOpt(c, "date"); ok {
			date = &d
		}
		r, err := som.OweReplay(x.model, rprLoad(x, clGet(c, "release")), rprLoad(x, clGet(c, "items")), date)
		if err != nil {
			return rprRefused(err, x)
		}
		return clObj("refused", nil, "result", r.ToJSON(), "prm", rprYaml(x, r.Prm))
	case "states":
		var product []*som.SpecRelease
		for _, d := range clList(clGet(c, "product")) {
			product = append(product, rprRead(x, d))
		}
		states := []interface{}{}
		for _, s := range som.OwedReplayStates(rprRead(x, clGet(c, "release")), product) {
			states = append(states, s.ToJSON())
		}
		return clObj("states", states)
	}
	x.t.Fatalf("unknown case kind %s", clStr(c, "kind"))
	return nil
}

func rprLog(cases []interface{}, outcomes []*som.YamlMap) string {
	var b strings.Builder
	b.WriteString("# TomSpecs SOM replays — corpus/replay_cases.json.\n")
	b.WriteString("# Dart and TypeScript must emit byte-identical output.\n")
	b.WriteString("FORMAT\t1\n")
	for i, c := range cases {
		e := outcomes[i]
		b.WriteString("CASE\t" + strconv.Itoa(i) + "\t" + clStr(c, "kind") + "\t" + clStr(c, "name") + "\n")
		if clStr(c, "kind") == "states" {
			for _, s := range clList(e.GetOr("states")) {
				by := clStrList(clGet(s, "settledBy"))
				settled := "-"
				if len(by) > 0 {
					settled = clEsc(strings.Join(by, ","))
				}
				b.WriteString("STATE\t" + clOpt(clGet(clGet(s, "owed"), "version")) + "\t" +
					clDart(clGet(s, "settled")) + "\t" + settled + "\n")
			}
			continue
		}
		if r := e.GetOr("refused"); r != nil {
			b.WriteString("REFUSED\t" + clStr(r, "source") + "\t" + clStr(r, "code") + "\t" +
				clOpt(clGet(r, "concerns")) + "\t" + clOpt(clGet(r, "message")) + "\n")
			continue
		}
		b.WriteString("RESULT\t" + clEsc(clText(e.GetOr("result"))) + "\n")
		b.WriteString("PRM\t" + clEsc(clStr(e, "prm")) + "\n")
	}
	return b.String()
}

// TestConformanceReplay replays replay_cases.json.
func TestConformanceReplay(t *testing.T) {
	c := &checker{t: t}
	data := clReadCases(t, "replay_cases.json")
	x := &relCtx{t: t, model: clLoadModel(t, clStr(data, "model")), trees: map[string]*som.SomMetaTree{}}
	cases := clList(data.GetOr("cases"))
	outcomes := make([]*som.YamlMap, len(cases))
	for i, cc := range cases {
		outcomes[i] = rprRunCase(cc, x)
		got, want := clText(outcomes[i]), clText(clGet(cc, "expect"))
		c.check("replay."+clStr(cc, "name"), got == want, "got "+got+" want "+want)
	}
	clCheckLog(c, "replay", "replay", rprLog(cases, outcomes), twrUpdate("UPDATE_REPLAY"))
	c.finish()
}
