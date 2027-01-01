package tests

// The embedded-sections tier of the conformance corpus (SOM §11.3 rule 7, SOM
// §12.3 rule 8; the DocSpecs specification, Embedded YAML):
// `embedded_cases.json`, its model `embedded.meta.json`, its schemas
// (`embedded_schemas/`, the override folder of every case, and
// `embedded_override/`, one case's), replayed as the Dart reference
// (`tom_som_dart_runtime/test/embedded_case_runner.dart`) replays them: every
// case's outcome against its `expect` (key order aside), and the log of the
// outcomes — `golden/embedded/go.log` — against the committed file and byte
// for byte against `golden/embedded/dart.log`.
//
// `UPDATE_EMBEDDED=1` rewrites `go.log` from the outcomes.

import (
	"errors"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// embeddedParserText starts a message the YAML parser words, whose text
// differs between runtimes (its line does not).
const embeddedParserText = "the YAML does not parse: "

// embeddedCtx is the context every case of the file shares.
type embeddedCtx struct {
	corpusDir      string
	model          *som.SpecModel
	overrideDirs   []string
	docSpecsSchema string
	tree           *som.SomMetaTree
}

func (x *embeddedCtx) resolver(cc interface{}) *som.SpecSchemaResolver {
	dirs := x.overrideDirs
	if own, ok := clGet(cc, "overrideDirs").([]interface{}); ok {
		dirs = clStrList(own)
	}
	var abs []string
	for _, d := range dirs {
		abs = append(abs, filepath.Join(x.corpusDir, d))
	}
	return som.NewSpecSchemaResolver(abs, x.corpusDir, nil)
}

func embeddedContent(v interface{}) *som.SpecEmbeddedContent {
	if v == nil {
		return nil
	}
	shape := clStr(v, "shape")
	if shape == "" {
		shape = "value"
	}
	return &som.SpecEmbeddedContent{
		MediaType: clStr(v, "mediaType"),
		Schema:    clStr(v, "schema"),
		Shape:     shape,
		ItemKey:   clStr(v, "itemKey"),
	}
}

func embeddedMessage(m string) interface{} {
	if strings.HasPrefix(m, embeddedParserText) {
		return nil
	}
	return m
}

func embeddedFindings(fs []som.SpecEmbeddedFinding) []interface{} {
	out := []interface{}{}
	for _, f := range fs {
		out = append(out, clObj("code", f.Code, "line", clOptInt(f.Line), "message", embeddedMessage(f.Message)))
	}
	return out
}

// embeddedContentOf is the content store of doc, sorted by path.
func embeddedContentOf(doc *som.SpecDocument) *som.YamlMap {
	out := som.NewYamlMap()
	for _, p := range doc.SortedContentPaths() {
		out.Set(p, doc.ContentOr(p))
	}
	return out
}

func embeddedWithContent(cc interface{}) *som.SpecDocument {
	doc := som.NewSpecDocument()
	if m, ok := clGet(cc, "content").(*som.YamlMap); ok {
		for _, k := range m.Keys() {
			doc.SetContent(k, clDart(m.GetOr(k)))
		}
	}
	return doc
}

func embeddedStored(cc interface{}) *som.SpecDocument {
	doc := som.NewSpecDocument()
	if text, ok := clStrOpt(cc, "stored"); ok {
		doc.SetContent(clStr(cc, "path"), text)
	}
	return doc
}

func embeddedStoredAt(doc *som.SpecDocument, path string) interface{} {
	s, ok := doc.Content(path)
	return clOptStr(s, ok)
}

// embeddedLinePointers are the JSON Pointers of value in pre-order.
func embeddedLinePointers(value interface{}) []string {
	var out []string
	var walk func(v interface{}, pointer string)
	walk = func(v interface{}, pointer string) {
		out = append(out, pointer)
		switch t := v.(type) {
		case *som.YamlMap:
			for _, k := range t.Keys() {
				walk(t.GetOr(k), pointer+"/"+strings.ReplaceAll(strings.ReplaceAll(k, "~", "~0"), "/", "~1"))
			}
		case []interface{}:
			for i, e := range t {
				walk(e, pointer+"/"+strconv.Itoa(i))
			}
		}
	}
	walk(value, "")
	return out
}

// runEmbeddedCase is the outcome of case cc, in the shape of its `expect`.
func runEmbeddedCase(t *testing.T, cc interface{}, x *embeddedCtx) interface{} {
	res := x.resolver(cc)
	path := clStr(cc, "path")
	kind := clStr(cc, "kind")
	switch kind {
	case "parse":
		p := som.ParseEmbeddedYaml(clStr(cc, "text"))
		out := clObj("ok", p.OK())
		if p.OK() {
			out.Set("value", p.Value)
		} else {
			lines := []interface{}{}
			for _, e := range p.Errors {
				lines = append(lines, clOptInt(e.Line))
			}
			out.Set("errors", lines)
		}
		out.Set("commentLine", clOptInt(p.CommentLine))
		if clBool(cc, "lines") && p.OK() {
			lines := som.NewYamlMap()
			for _, pointer := range embeddedLinePointers(p.Value) {
				if n, ok := p.Lines[pointer]; ok {
					lines.Set(pointer, n)
				}
			}
			out.Set("lines", lines)
		}
		return out
	case "write", "rewrite":
		def := embeddedContent(clGet(cc, "content"))
		if kind == "write" {
			value := clGet(cc, "value")
			text := som.WriteEmbeddedYaml(value, som.EmbeddedSchemaView(def, res))
			back := som.ParseEmbeddedYaml(text)
			if !back.OK() || !clSame(back.Value, value) {
				t.Fatalf("%s: the written text does not read back", clStr(cc, "name"))
			}
			return clObj("text", text)
		}
		text := clStr(cc, "text")
		written := som.WriteEmbeddedYaml(som.ParseEmbeddedYaml(text).Value, som.EmbeddedSchemaView(def, res))
		return clObj("text", written, "unchanged", written == text)
	case "check":
		first := 1
		if clHas(cc, "firstLine") {
			first = clInt(cc, "firstLine")
		}
		return clObj("findings", embeddedFindings(som.CheckEmbeddedYaml(clStr(cc, "text"),
			embeddedContent(clGet(cc, "content")), res, clStr(cc, "sectionId"), first)))
	case "setEmbedded":
		doc := embeddedStored(cc)
		err := som.SpecSetEmbedded(doc, path, clGet(cc, "value"), x.model, res)
		var refused *som.SpecEmbeddedException
		if errors.As(err, &refused) {
			return clObj("refused", refused.Code, "findings", embeddedFindings(refused.Findings),
				"stored", embeddedStoredAt(doc, path))
		}
		if err != nil {
			t.Fatalf("%s: %v", clStr(cc, "name"), err)
		}
		return clObj("text", embeddedStoredAt(doc, path))
	case "embedded":
		value, _, err := som.SpecEmbedded(embeddedStored(cc), path)
		var refused *som.SpecEmbeddedException
		if errors.As(err, &refused) {
			return clObj("error", refused.Code)
		}
		return clObj("value", value)
	case "entry":
		entry, err := som.SpecEmbeddedEntry(embeddedStored(cc), path, clStr(cc, "key"), x.model)
		if err != nil {
			t.Fatalf("%s: %v", clStr(cc, "name"), err)
		}
		if entry == nil {
			return clObj("entry", nil)
		}
		return clObj("entry", entry)
	case "validate":
		doc := embeddedWithContent(cc)
		errs := []interface{}{}
		for _, e := range som.ValidateDocumentWithSchemas(x.model, doc, res) {
			errs = append(errs, clObj("path", e.Path, "code", e.Code, "line", clOptInt(e.Line),
				"message", embeddedMessage(e.Message), "warning", e.IsWarning()))
		}
		return clObj("errors", errs)
	case "yaml", "yamlMarkdown":
		yaml := clStr(cc, "yaml")
		decoded, err := som.DecodeYamlWithSchemas(yaml, x.tree, res)
		if err != nil {
			t.Fatalf("decode: %v", err)
		}
		if kind == "yaml" {
			encoded, err := som.EncodeYamlWithSchemas(decoded.Document, x.tree, "", nil, res)
			if err != nil {
				t.Fatalf("encode: %v", err)
			}
			return clObj("content", embeddedContentOf(decoded.Document), "encoded", encoded)
		}
		markdown, err := som.NewSpecDocumentMarkdown(x.model, decoded.Document).ExportRoot(x.model.Roots[0])
		if err != nil {
			t.Fatalf("export: %v", err)
		}
		back := som.NewSpecDocument()
		if err := back.ApplyMarkdownResult(som.NewSpecDocumentMarkdown(x.model, back).Parse(markdown), false); err != nil {
			t.Fatalf("apply: %v", err)
		}
		again, err := som.EncodeYamlWithSchemas(back, x.tree, decoded.ModelVersion, nil, res)
		if err != nil {
			t.Fatalf("encode: %v", err)
		}
		return clObj("markdown", markdown, "yaml", again, "unchanged", again == yaml)
	case "markdown":
		doc := som.NewSpecDocument()
		if err := doc.ApplyMarkdownResult(som.NewSpecDocumentMarkdown(x.model, doc).Parse(clStr(cc, "markdown")), true); err != nil {
			t.Fatalf("apply: %v", err)
		}
		exported, err := som.NewSpecDocumentMarkdown(x.model, doc).ExportRoot(x.model.Roots[0])
		if err != nil {
			t.Fatalf("export: %v", err)
		}
		return clObj("content", embeddedContentOf(doc), "exported", exported)
	case "docspecs":
		schema, err := som.DocSpecsSchemaFromYamlText(x.docSpecsSchema)
		if err != nil {
			t.Fatalf("embedded docspecs schema: %v", err)
		}
		violations := []interface{}{}
		for _, v := range som.NewDocSpecsValidatorWithSchemas(schema, res).ValidateMarkdown(clStr(cc, "markdown")) {
			if !strings.HasPrefix(v.Rule, "embedded") {
				continue
			}
			var sectionID interface{}
			if v.SectionID != "" {
				sectionID = v.SectionID
			}
			violations = append(violations, clObj("rule", v.Rule, "sectionId", sectionID, "line", v.Line,
				"message", embeddedMessage(v.Message), "warning", v.IsWarning()))
		}
		return clObj("violations", violations)
	case "docspecsSchema":
		if _, err := som.DocSpecsSchemaFromYamlText(clStr(cc, "schema")); err != nil {
			return clObj("error", err.Error())
		}
		return clObj("error", nil)
	case "boundWrite":
		doc := embeddedWithContent(cc)
		doc.SetEmbeddedBinding(som.NewSpecEmbeddedBinding(x.model, res))
		results := []interface{}{}
		for _, w := range clList(clGet(cc, "writes")) {
			p := clStr(w, "path")
			err := doc.SetContent(p, clStr(w, "text"))
			var refused *som.SpecEmbeddedException
			if errors.As(err, &refused) {
				results = append(results, clObj("refused", refused.Code, "message", embeddedMessage(refused.Message)))
				continue
			}
			results = append(results, clObj("text", embeddedStoredAt(doc, p)))
		}
		return clObj("results", results)
	case "review":
		doc := embeddedWithContent(cc)
		doc.SetEmbeddedBinding(som.NewSpecEmbeddedBinding(x.model, res))
		review := som.NewSpecReviewAnnotations(doc, "")
		var report som.SpecMarkReport
		switch clStr(cc, "op") {
		case "acceptAll":
			report = review.AcceptAllMarks("")
		case "rejectAll":
			report = review.RejectAllMarks("")
		default:
			r, err := review.RemoveAllAnnotations()
			if err != nil {
				t.Fatalf("removeAll: %v", err)
			}
			report = r
		}
		applied := []interface{}{}
		for _, a := range report.Applied {
			applied = append(applied, a.Path)
		}
		refused := []interface{}{}
		for _, r := range report.Refused {
			refused = append(refused, clObj("path", r.Path, "code", r.Code, "message", r.Message))
		}
		return clObj("applied", applied, "refused", refused, "content", embeddedContentOf(doc))
	case "resolve":
		found := res.Resolve(clStr(cc, "schema"))
		if found == nil {
			return clObj("found", false)
		}
		out := clObj("found", true, "source", found.Source)
		relative := func(file string) string {
			rel, err := filepath.Rel(x.corpusDir, file)
			if err != nil {
				return file
			}
			return filepath.ToSlash(rel)
		}
		if strings.HasPrefix(found.URI, "file:") {
			out.Set("file", relative(found.File))
		} else {
			out.Set("uri", found.URI)
		}
		if found.Source == "override" {
			out.Set("file", relative(found.File))
		}
		return out
	}
	t.Fatalf("unknown embedded case kind %s", kind)
	return nil
}

func embeddedFindingLines(b *strings.Builder, tag string, list interface{}) {
	for _, f := range clList(list) {
		code := clGet(f, "code")
		if code == nil {
			code = clGet(f, "rule")
		}
		b.WriteString(tag + "\t" + clDart(code) + "\t" + clOpt(clGet(f, "line")) + "\t" +
			clOpt(clGet(f, "message")) + "\n")
	}
}

// embeddedLog is the log of every case, as `embeddedLog` of the Dart runner
// writes it.
func embeddedLog(cases []interface{}, outcomes []interface{}) string {
	var b strings.Builder
	w := func(line string) { b.WriteString(line + "\n") }
	w("# TomSpecs SOM embedded sections — corpus/embedded_cases.json.")
	w("# Dart and TypeScript must emit byte-identical output.")
	w("FORMAT\t1")
	for i, c := range cases {
		e := outcomes[i]
		kind := clStr(c, "kind")
		g := func(k string) interface{} { return clGet(e, k) }
		w("CASE\t" + strconv.Itoa(i) + "\t" + kind + "\t" + clStr(c, "name"))
		switch kind {
		case "parse":
			w("OK\t" + clDart(g("ok")))
			if clBool(e, "ok") {
				w("VALUE\t" + clText(g("value")))
			}
			for _, err := range clList(g("errors")) {
				w("ERROR\t" + clOpt(err))
			}
			w("COMMENT\t" + clOpt(g("commentLine")))
			if lines, ok := g("lines").(*som.YamlMap); ok {
				for _, k := range lines.Keys() {
					key := k
					if key == "" {
						key = "/"
					}
					w("LINE\t" + key + "\t" + clDart(lines.GetOr(k)))
				}
			}
		case "write":
			w("TEXT\t" + clEsc(clStr(e, "text")))
		case "rewrite":
			w("TEXT\t" + clEsc(clStr(e, "text")))
			w("UNCHANGED\t" + clDart(g("unchanged")))
		case "check":
			embeddedFindingLines(&b, "F", g("findings"))
		case "setEmbedded":
			if clHas(e, "refused") {
				w("REFUSED\t" + clDart(g("refused")))
				embeddedFindingLines(&b, "F", g("findings"))
				w("STORED\t" + clOpt(g("stored")))
			} else {
				w("TEXT\t" + clOpt(g("text")))
			}
		case "embedded":
			if clHas(e, "error") {
				w("ERROR\t" + clDart(g("error")))
			} else {
				w("VALUE\t" + clText(g("value")))
			}
		case "entry":
			w("ENTRY\t" + clText(g("entry")))
		case "validate":
			for _, f := range clList(g("errors")) {
				w("E\t" + clDart(clGet(f, "path")) + "\t" + clDart(clGet(f, "code")) + "\t" +
					clOpt(clGet(f, "line")) + "\t" + clDart(clGet(f, "warning")) + "\t" + clOpt(clGet(f, "message")))
			}
		case "yaml", "markdown":
			if content, ok := g("content").(*som.YamlMap); ok {
				for _, k := range content.Keys() {
					w("C\t" + k + "\t" + clEsc(clDart(content.GetOr(k))))
				}
			}
			if kind == "yaml" {
				w("ENCODED\t" + clEsc(clStr(e, "encoded")))
			} else {
				w("EXPORTED\t" + clEsc(clStr(e, "exported")))
			}
		case "yamlMarkdown":
			w("MARKDOWN\t" + clEsc(clStr(e, "markdown")))
			w("YAML\t" + clEsc(clStr(e, "yaml")))
			w("UNCHANGED\t" + clDart(g("unchanged")))
		case "docspecs":
			for _, f := range clList(g("violations")) {
				w("V\t" + clDart(clGet(f, "rule")) + "\t" + clOpt(clGet(f, "sectionId")) + "\t" +
					clDart(clGet(f, "line")) + "\t" + clDart(clGet(f, "warning")) + "\t" + clOpt(clGet(f, "message")))
			}
		case "docspecsSchema":
			w("ERROR\t" + clOpt(g("error")))
		case "boundWrite":
			for k, r := range clList(g("results")) {
				if clGet(r, "refused") != nil {
					w("W\t" + strconv.Itoa(k) + "\tREFUSED\t" + clDart(clGet(r, "refused")) + "\t" +
						clOpt(clGet(r, "message")))
				} else {
					w("W\t" + strconv.Itoa(k) + "\tTEXT\t" + clOpt(clGet(r, "text")))
				}
			}
		case "review":
			for _, a := range clList(g("applied")) {
				w("APPLIED\t" + clDart(a))
			}
			for _, r := range clList(g("refused")) {
				w("REFUSED\t" + clDart(clGet(r, "path")) + "\t" + clDart(clGet(r, "code")) + "\t" +
					clOpt(clGet(r, "message")))
			}
			if content, ok := g("content").(*som.YamlMap); ok {
				for _, k := range content.Keys() {
					w("C\t" + k + "\t" + clEsc(clDart(content.GetOr(k))))
				}
			}
		case "resolve":
			w("FOUND\t" + clDart(g("found")) + "\t" + clOpt(g("source")) + "\t" + clOpt(g("uri")) + "\t" +
				clOpt(g("file")))
		}
	}
	return b.String()
}

// testEmbedded replays every case of embedded_cases.json.
func testEmbedded(c *checker, t *testing.T) {
	file := clReadCases(t, "embedded_cases.json")
	corpusDir, err := filepath.Abs(corpusRel)
	if err != nil {
		t.Fatalf("corpus dir: %v", err)
	}
	x := &embeddedCtx{
		corpusDir:      corpusDir,
		model:          clLoadModel(t, clStr(file, "model")),
		overrideDirs:   clStrList(file.GetOr("overrideDirs")),
		docSpecsSchema: clStr(file, "docspecsSchema"),
	}
	x.tree, err = som.BuildSomMetaTree(x.model, "")
	if err != nil {
		t.Fatalf("meta tree: %v", err)
	}
	cases := clList(file.GetOr("cases"))
	outcomes := make([]interface{}, len(cases))
	for i, cc := range cases {
		name := "embedded." + clStr(cc, "name")
		outcome := runEmbeddedCase(t, cc, x)
		outcomes[i] = outcome
		want := clGet(cc, "expect")
		c.check(name, clSame(outcome, want), "got "+clText(outcome)+" want "+clText(want))
	}
	t.Logf("embedded: %d cases replayed", len(cases))
	clCheckLog(c, "embedded", "embedded", embeddedLog(cases, outcomes), "UPDATE_EMBEDDED")
}

// embeddedDocSpecsRules are the rules the `docspecs` cases of
// embedded_cases.json expect: the DocSpecs tier's coverage of the embedded
// rules.
func embeddedDocSpecsRules(t *testing.T) []string {
	file := clReadCases(t, "embedded_cases.json")
	var rules []string
	for _, cc := range clList(file.GetOr("cases")) {
		if clStr(cc, "kind") != "docspecs" {
			continue
		}
		for _, v := range clList(clGet(clGet(cc, "expect"), "violations")) {
			if r, ok := clGet(v, "rule").(string); ok {
				rules = append(rules, r)
			}
		}
	}
	return rules
}
