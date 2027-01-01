package tests

// The release-checks tier of the conformance corpus
// (`tom_specs_model_rules.md` §2.7, the release document `PRM` and its
// checks; SOM §11.2 and SOM §12.3, the heading change ids `changes`):
// `release_check_cases.json`, its model `release.meta.json`, its documents
// `release/release.sbp.tomspecs.yaml` and `release/release.prm.tomspecs.yaml`,
// replayed as the Dart reference (`release_case_runner.dart`) replays them:
// every case's outcome against its `expect` (compact JSON, key order
// included), and the log of the outcomes — `golden/release/go.log` — against
// the committed file and byte for byte against `golden/release/dart.log`.
//
// `UPDATE_RELEASE=1` rewrites `go.log` from the outcomes.

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// relCtx holds the model of the case file and its meta trees.
type relCtx struct {
	t     *testing.T
	model *som.SpecModel
	trees map[string]*som.SomMetaTree
}

func (x *relCtx) tree(rootType string) *som.SomMetaTree {
	if tr, ok := x.trees[rootType]; ok {
		return tr
	}
	tr, err := som.BuildSomMetaTree(x.model, rootType)
	if err != nil {
		panic(fmt.Sprintf("meta tree %s: %v", rootType, err))
	}
	x.trees[rootType] = tr
	return tr
}

// rootOf is the root type of the YAML text: the root whose `<id> <type>:`
// key it holds at the start of a line.
func (x *relCtx) rootOf(text string) string {
	for _, r := range x.model.Roots {
		key := r.SectionID + " " + r.Type + ":"
		from := 0
		for {
			at := strings.Index(text[from:], key)
			if at < 0 {
				break
			}
			at += from
			s := at
			for s > 0 && (text[s-1] == ' ' || text[s-1] == '\t') {
				s--
			}
			if s == 0 || text[s-1] == '\n' {
				return r.Type
			}
			from = at + 1
		}
	}
	panic("no root of the model")
}

// load is the document of the corpus file, read from YAML.
func (x *relCtx) load(file string) *som.SpecDocument {
	text := readCorpus(x.t, file)
	d, err := som.FromYaml(text, x.tree(x.rootOf(text)))
	if err != nil {
		panic(file + ": " + err.Error())
	}
	return d
}

func relGet(v interface{}, key string) interface{} {
	if m, ok := v.(*som.YamlMap); ok && m != nil {
		return m.GetOr(key)
	}
	return nil
}

func relStr(v interface{}, key string) string {
	s, _ := relGet(v, key).(string)
	return s
}

func relOptStr(v interface{}, key string) *string {
	if s, ok := relGet(v, key).(string); ok {
		return &s
	}
	return nil
}

func relBool(v interface{}, key string) bool {
	b, _ := relGet(v, key).(bool)
	return b
}

func relList(v interface{}) []interface{} {
	l, _ := v.([]interface{})
	return l
}

func relStrList(v interface{}) []string {
	out := []string{}
	for _, x := range relList(v) {
		if s, ok := x.(string); ok {
			out = append(out, s)
		}
	}
	return out
}

// documents are the documents of files, each named by its file name, with
// edits applied; name, given for one file, renames its document.
func (x *relCtx) documents(files []string, edits interface{}, name *string) []som.SpecNamedDocument {
	docs := []som.SpecNamedDocument{}
	for _, f := range files {
		docs = append(docs, som.SpecNamedDocument{Name: f[strings.LastIndex(f, "/")+1:], Document: x.load(f)})
	}
	for _, e := range relList(edits) {
		var d *som.SpecDocument
		for _, nd := range docs {
			if nd.Name == relStr(e, "document") {
				d = nd.Document
			}
		}
		if d == nil {
			panic("edit of an unknown document " + relStr(e, "document"))
		}
		p := relStr(e, "path")
		switch op := relStr(e, "op"); op {
		case "formField":
			d.SetFormField(p, relStr(e, "field"), relStr(e, "value"))
		case "content":
			if err := d.SetContent(p, relStr(e, "value")); err != nil {
				panic(err.Error())
			}
		case "embedded":
			if err := som.SpecSetEmbedded(d, p, relGet(e, "value"), x.model, nil); err != nil {
				panic(err.Error())
			}
		case "changes":
			d.SetChanges(p, relStrList(relGet(e, "value")))
		case "clear":
			d.RemoveValuesUnder(p)
		case "removeItem":
			d.RemoveListItem(p)
		default:
			panic("unknown edit " + op)
		}
	}
	if name != nil {
		if len(docs) != 1 {
			panic("a renamed release holds one document")
		}
		docs[0].Name = *name
	}
	return docs
}

func (x *relCtx) set(files []string, edits interface{}, name *string) *som.SpecDocumentSet {
	s, err := som.SpecDocumentSetFromFragments(x.model, x.documents(files, edits, name))
	if err != nil {
		panic(err.Error())
	}
	return s
}

func (x *relCtx) release(set *som.SpecDocumentSet) *som.SpecRelease {
	r, err := som.ReadSpecRelease(set)
	if err != nil {
		panic(err.Error())
	}
	return r
}

// --- compact JSON -------------------------------------------------------------

func relJStr(s string) string { return som.SpecJSONEncode(s) }

func relJOptStr(s *string) string {
	if s == nil {
		return "null"
	}
	return relJStr(*s)
}

func relJArr(items []string) string { return "[" + strings.Join(items, ",") + "]" }

func relJStrs(items []string) string {
	enc := make([]string, len(items))
	for i, s := range items {
		enc[i] = relJStr(s)
	}
	return relJArr(enc)
}

type relKV struct{ k, v string }

func relJObj(kv []relKV) string {
	parts := make([]string, len(kv))
	for i, p := range kv {
		parts[i] = relJStr(p.k) + ":" + p.v
	}
	return "{" + strings.Join(parts, ",") + "}"
}

func relFindingsJSON(f []som.SpecReleaseFinding) string {
	out := make([]string, len(f))
	for i, x := range f {
		out[i] = x.ToJSON()
	}
	return relJArr(out)
}

func relChangesOf(doc *som.SpecDocument) string {
	kv := []relKV{}
	for _, p := range doc.ChangesPaths() {
		items, _ := doc.Changes(p)
		if items == nil {
			items = []string{}
		}
		kv = append(kv, relKV{p, relJStrs(items)})
	}
	return relJObj(kv)
}

func (x *relCtx) encode(doc *som.SpecDocument, tree *som.SomMetaTree) string {
	y, err := som.EncodeYaml(doc, tree, "")
	if err != nil {
		panic("encode: " + err.Error())
	}
	return y
}

func (x *relCtx) fromMarkdown(text string) *som.SpecDocument {
	imp, err := som.SpecDocumentFromMarkdown(text, x.model)
	if err != nil {
		panic("markdown: " + err.Error())
	}
	return imp.Document
}

// runCase is the outcome of the case c as compact JSON.
func (x *relCtx) runCase(c interface{}) string {
	kind := relStr(c, "kind")
	out := []relKV{}
	switch kind {
	case "categoryTable":
		cells := []string{}
		for _, k := range som.SpecReleaseKinds() {
			for _, g := range som.SpecChangeCategories() {
				cond := "null"
				if v, ok := som.ReleaseCategoryCondition(k, g); ok {
					cond = relJStr(v)
				}
				cells = append(cells, relJArr([]string{relJStr(k), relJStr(g), cond}))
			}
		}
		out = append(out, relKV{"kinds", relJStrs(som.SpecReleaseKinds())},
			relKV{"categories", relJStrs(som.SpecChangeCategories())},
			relKV{"cells", relJArr(cells)})
	case "read":
		r := x.release(x.set(relStrList(relGet(c, "documents")), relGet(c, "edits"), nil))
		v := "null"
		if r != nil {
			v = r.ToJSON()
		}
		out = append(out, relKV{"release", v})
	case "checks":
		f, err := som.ReleaseChecks(x.set(relStrList(relGet(c, "documents")), relGet(c, "edits"), nil),
			relBool(c, "atGate"))
		if err != nil {
			panic(err.Error())
		}
		out = append(out, relKV{"findings", relFindingsJSON(f)})
	case "line":
		releases := []*som.SpecRelease{}
		for _, r := range relList(relGet(c, "releases")) {
			release := x.release(x.set(relStrList(relGet(r, "documents")), relGet(r, "edits"),
				relOptStr(r, "name")))
			if release == nil {
				panic("a line release without a PRM")
			}
			releases = append(releases, release)
		}
		out = append(out, relKV{"findings", relFindingsJSON(som.ReleaseLineFindings(releases))})
	case "set":
		docs := []som.SpecNamedDocument{}
		for _, d := range relList(relGet(c, "documents")) {
			docs = append(docs, som.SpecNamedDocument{Name: relStr(d, "name"), Document: x.load(relStr(d, "file"))})
		}
		var err error
		if relBool(c, "assemble") {
			_, err = som.SpecDocumentSetFromFragments(x.model, docs)
		} else {
			_, err = som.NewSpecDocumentSet(x.model, docs)
		}
		refused := "null"
		if err != nil {
			var se *som.SpecDocumentSetError
			if !errors.As(err, &se) {
				panic(err.Error())
			}
			kv := []relKV{{"refusal", relJStr(se.Refusal)}, {"documents", relJStrs(se.Documents)}}
			if se.ClassName != "" {
				kv = append(kv, relKV{"className", relJStr(se.ClassName)})
			}
			refused = relJObj(kv)
		}
		out = append(out, relKV{"refused", refused})
	case "changes":
		file := relStr(c, "document")
		doc := x.documents([]string{file}, relGet(c, "edits"), nil)[0].Document
		var root *som.SpecRoot
		for _, r := range x.model.Roots {
			if doc.HasValuesUnder(r.SectionID) {
				root = r
				break
			}
		}
		if root == nil {
			panic(file + ": no root holds a value")
		}
		yaml := x.encode(doc, x.tree(root.Type))
		markdown, err := doc.ToMarkdown(x.model, root.Type)
		if err != nil {
			panic(err.Error())
		}
		again := x.encode(x.fromMarkdown(markdown), x.tree(root.Type))
		out = append(out, relKV{"yaml", relJStr(yaml)}, relKV{"markdown", relJStr(markdown)},
			relKV{"changes", relChangesOf(doc)}, relKV{"again", strconv.FormatBool(again == yaml)})
	case "parseChanges":
		doc := x.fromMarkdown(relStr(c, "markdown"))
		out = append(out, relKV{"changes", relChangesOf(doc)},
			relKV{"yaml", relJStr(x.encode(doc, x.tree("D00SolutionBlueprint")))})
	case "validate":
		doc := x.documents([]string{relStr(c, "document")}, relGet(c, "edits"), nil)[0].Document
		errs := []string{}
		for _, e := range som.ValidateDocument(x.model, doc) {
			if e.Code != som.SpecValidationCodeChangesMalformed {
				continue
			}
			errs = append(errs, relJObj([]relKV{{"path", relJStr(e.Path)}, {"code", relJStr(e.Code)},
				{"message", relJStr(e.Message)}}))
		}
		out = append(out, relKV{"errors", relJArr(errs)})
	default:
		panic("unknown case kind " + kind)
	}
	return relJObj(out)
}

// --- the log ------------------------------------------------------------------

// relEsc is s with `\`, line feed, carriage return and tab escaped.
func relEsc(s string) string {
	var b strings.Builder
	for i := 0; i < len(s); i++ {
		switch c := s[i]; c {
		case '\\':
			b.WriteString(`\\`)
		case '\n':
			b.WriteString(`\n`)
		case '\r':
			b.WriteString(`\r`)
		case '\t':
			b.WriteString(`\t`)
		default:
			b.WriteByte(c)
		}
	}
	return b.String()
}

// relDart is a value as Dart's string interpolation prints it.
func relDart(v interface{}) string {
	switch t := v.(type) {
	case nil:
		return "null"
	case string:
		return t
	case bool:
		return strconv.FormatBool(t)
	}
	return som.SpecJSONEncode(v)
}

// relOpt is `-` for null, else the escaped Dart text.
func relOpt(v interface{}) string {
	if v == nil {
		return "-"
	}
	return relEsc(relDart(v))
}

func relAt(v interface{}, i int) interface{} {
	l := relList(v)
	if i < len(l) {
		return l[i]
	}
	return nil
}

// relLog is the log of every case, as `releaseLog` of the Dart runner
// writes it.
func relLog(cases []interface{}, outcomes []interface{}) string {
	var b strings.Builder
	w := func(line string) { b.WriteString(line + "\n") }
	w("# TomSpecs SOM release checks — corpus/release_check_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		e := outcomes[i]
		kind := relStr(c, "kind")
		g := func(k string) interface{} { return relGet(e, k) }
		w("CASE\t" + strconv.Itoa(i) + "\t" + kind + "\t" + relStr(c, "name"))
		switch kind {
		case "categoryTable":
			for _, l := range relList(g("cells")) {
				w("CELL\t" + relDart(relAt(l, 0)) + "\t" + relDart(relAt(l, 1)) + "\t" + relOpt(relAt(l, 2)))
			}
		case "read":
			w("RELEASE\t" + som.SpecJSONEncode(g("release")))
		case "checks", "line":
			findings := relList(g("findings"))
			for _, f := range findings {
				w("F\t" + relDart(relGet(f, "code")) + "\t" + relDart(relGet(f, "severity")) + "\t" +
					relOpt(relGet(f, "document")) + "\t" + relOpt(relGet(f, "path")) + "\t" +
					relOpt(relGet(f, "field")) + "\t" + relOpt(relGet(f, "concerns")) + "\t" +
					relOpt(relGet(f, "message")))
			}
			w("COUNT\t" + strconv.Itoa(len(findings)))
		case "set":
			r := g("refused")
			if r == nil {
				w("REFUSED\t-")
			} else {
				w("REFUSED\t" + relDart(relGet(r, "refusal")) + "\t" +
					strings.Join(relStrList(relGet(r, "documents")), ","))
			}
		case "changes", "parseChanges":
			if changes, ok := g("changes").(*som.YamlMap); ok && changes != nil {
				for _, k := range changes.Keys() {
					w("CHANGES\t" + k + "\t" + relEsc(strings.Join(relStrList(changes.GetOr(k)), ",")))
				}
			}
			w("YAML\t" + relEsc(relStr(e, "yaml")))
			if kind == "changes" {
				w("MARKDOWN\t" + relEsc(relStr(e, "markdown")))
				w("AGAIN\t" + relDart(g("again")))
			}
		case "validate":
			for _, f := range relList(g("errors")) {
				w("E\t" + relDart(relGet(f, "path")) + "\t" + relDart(relGet(f, "code")) + "\t" +
					relOpt(relGet(f, "message")))
			}
		}
	}
	return b.String()
}

// relCheckLog checks log against golden/<dir>/go.log (rewritten first when
// the environment variable update is `1`) and byte for byte against
// golden/<dir>/dart.log.
func relCheckLog(c *checker, prefix, dir, log, update string) {
	golden := filepath.Join(corpusRel, "..", "golden", dir)
	own := filepath.Join(golden, "go.log")
	if os.Getenv(update) == "1" {
		if err := os.MkdirAll(golden, 0o755); err != nil {
			c.check(prefix+".log written", false, err.Error())
		}
		if err := os.WriteFile(own, []byte(log), 0o644); err != nil {
			c.check(prefix+".log written", false, err.Error())
		}
	}
	mine, err := os.ReadFile(own)
	detail := "go.log is missing (" + update + "=1 writes it)"
	if err == nil {
		detail = byteDiff("go.log", log, string(mine))
	}
	c.check(prefix+".log == golden/"+dir+"/go.log", err == nil && string(mine) == log, detail)
	dartLog, err := os.ReadFile(filepath.Join(golden, "dart.log"))
	detail = "dart.log missing"
	if err == nil {
		detail = byteDiff("dart.log", log, string(dartLog))
	}
	c.check(prefix+".log == golden/"+dir+"/dart.log", err == nil && string(dartLog) == log, detail)
}

// TestConformanceRelease replays release_check_cases.json, every case kind.
func TestConformanceRelease(t *testing.T) {
	c := &checker{t: t}
	fileValue, err := som.SpecDecodeJSON(readCorpus(t, "release_check_cases.json"))
	if err != nil {
		t.Fatalf("parse release_check_cases.json: %v", err)
	}
	model, err := som.SpecModelFromJSON([]byte(readCorpus(t, relStr(fileValue, "model"))))
	if err != nil {
		t.Fatalf("load model: %v", err)
	}
	ctx := &relCtx{t: t, model: model, trees: map[string]*som.SomMetaTree{}}

	table := som.ReleaseCategoryTableJSON()
	fileTable := som.SpecJSONEncode(relGet(fileValue, "categoryTable"))
	c.check("release.categoryTable == ReleaseCategoryTable", table == fileTable,
		"got "+table+" want "+fileTable)

	cases := relList(relGet(fileValue, "cases"))
	outcomes := make([]interface{}, len(cases))
	for i, cc := range cases {
		name := "release." + relStr(cc, "name")
		text, failure := func() (text string, failure string) {
			defer func() {
				if r := recover(); r != nil {
					failure = fmt.Sprint(r)
				}
			}()
			return ctx.runCase(cc), ""
		}()
		if failure != "" {
			c.check(name, false, "threw "+failure)
			outcomes[i] = som.NewYamlMap()
			continue
		}
		outcome, err := som.SpecDecodeJSON(text)
		if err != nil {
			c.check(name, false, "outcome is no JSON: "+err.Error())
			outcomes[i] = som.NewYamlMap()
			continue
		}
		outcomes[i] = outcome
		got := som.SpecJSONEncode(outcome)
		want := som.SpecJSONEncode(relGet(cc, "expect"))
		c.check(name, got == want, "got "+got+" want "+want)
	}
	t.Logf("release: %d cases replayed", len(cases))
	relCheckLog(c, "release", "release", relLog(cases, outcomes), "UPDATE_RELEASE")
	c.finish()
}
