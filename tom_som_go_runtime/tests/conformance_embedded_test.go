package tests

// The embedded-sections tier of the conformance corpus (SOM §11.3 rule 7;
// DocSpecs specification, Embedded YAML): `embedded_cases.json`, replayed as
// the Dart runner `tom_som_dart_runtime/test/embedded_case_runner.dart` and the
// TypeScript runner `tests/embedded_case_runner.ts` replay it — each case's
// outcome against its `expect`, key order aside.
//
// This runtime ports the DocSpecs side of embedded sections: the kinds
// `parse`, `check`, `resolve`, `docspecs` and `docspecsSchema` run. The SOM
// embedded API (write, rewrite, setEmbedded, embedded, entry, validate, yaml,
// markdown, yamlMarkdown, boundWrite, review) is not ported yet, and this
// runtime bundles no schema copies: those cases are skipped, each with its
// reason printed.

import (
	"encoding/json"
	"path/filepath"
	"reflect"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

const (
	embeddedSkipAPI     = "SOM embedded API: 14_rcy2"
	embeddedSkipBundled = "bundled schema copies: 14_rcy2"
	embeddedParserText  = "the YAML does not parse: "
	// embeddedBundledHost is where the schemas the Dart and TypeScript
	// runtimes bundle are published; this runtime holds no copy of them.
	embeddedBundledHost = "https://raw.githubusercontent.com/al-the-bear/tom_binaries/"
)

type embeddedCaseFile struct {
	OverrideDirs   []string                 `json:"overrideDirs"`
	BaseDir        string                   `json:"baseDir"`
	DocSpecsSchema string                   `json:"docspecsSchema"`
	Cases          []map[string]interface{} `json:"cases"`
}

// testEmbedded replays the DocSpecs-side cases of embedded_cases.json.
func testEmbedded(c *checker, t *testing.T) {
	var file embeddedCaseFile
	readJSON(t, "embedded_cases.json", &file)
	corpusDir, err := filepath.Abs(corpusRel)
	if err != nil {
		t.Fatalf("corpus dir: %v", err)
	}
	baseDir := filepath.Join(corpusDir, file.BaseDir)
	ran, skipped := 0, 0
	for _, cc := range file.Cases {
		name, _ := cc["name"].(string)
		kind, _ := cc["kind"].(string)
		dirs := file.OverrideDirs
		if list, ok := cc["overrideDirs"].([]interface{}); ok {
			dirs = nil
			for _, d := range list {
				dirs = append(dirs, d.(string))
			}
		}
		var overrideDirs []string
		for _, d := range dirs {
			overrideDirs = append(overrideDirs, filepath.Join(corpusDir, d))
		}
		resolver := som.NewSpecSchemaResolver(overrideDirs, baseDir, nil)
		if reason := embeddedSkip(t, cc, kind, resolver, file.DocSpecsSchema); reason != "" {
			t.Logf("embedded[%s]: skipped (%s)", name, reason)
			skipped++
			continue
		}
		ran++
		got := embeddedPlain(runEmbeddedCase(t, cc, kind, resolver, corpusDir, file.DocSpecsSchema))
		want := embeddedPlain(cc["expect"])
		c.check("embedded["+name+"]", reflect.DeepEqual(got, want),
			canonJSON(t, got)+" != "+canonJSON(t, want))
	}
	t.Logf("embedded: %d cases replayed, %d skipped", ran, skipped)
	c.check("embedded.cases", ran > 0, "no embedded case replayed")
}

// embeddedSkip is why case cc is not replayed here; "" when it is.
func embeddedSkip(
	t *testing.T, cc map[string]interface{}, kind string,
	resolver *som.SpecSchemaResolver, docSpecsSchema string,
) string {
	needsBundled := func(schema string) bool {
		return som.SpecSchemaIsID(schema) && strings.HasPrefix(schema, embeddedBundledHost) &&
			resolver.Resolve(schema) == nil
	}
	switch kind {
	case "parse", "docspecsSchema":
		return ""
	case "resolve":
		if expect, ok := cc["expect"].(map[string]interface{}); ok && expect["source"] == "bundled" {
			return embeddedSkipBundled
		}
		return ""
	case "check":
		content, _ := cc["content"].(map[string]interface{})
		if schema, ok := content["schema"].(string); ok && needsBundled(schema) {
			return embeddedSkipBundled
		}
		return ""
	case "docspecs":
		schema, err := som.DocSpecsSchemaFromYamlText(docSpecsSchema)
		if err != nil {
			t.Fatalf("embedded docspecs schema: %v", err)
		}
		markdown, _ := cc["markdown"].(string)
		for _, st := range schema.SectionTypes {
			if st.Content != nil && needsBundled(st.Content.Schema) &&
				strings.Contains(markdown, "<!--["+st.Prefix) {
				return embeddedSkipBundled
			}
		}
		return ""
	}
	return embeddedSkipAPI
}

func embeddedContent(v interface{}) *som.SpecEmbeddedContent {
	m, _ := v.(map[string]interface{})
	str := func(k string) string {
		s, _ := m[k].(string)
		return s
	}
	return &som.SpecEmbeddedContent{
		MediaType: str("mediaType"),
		Schema:    str("schema"),
		Shape:     str("shape"),
		ItemKey:   str("itemKey"),
	}
}

func embeddedLine(n int) interface{} {
	if n == 0 {
		return nil
	}
	return n
}

func embeddedMessage(m string) interface{} {
	if strings.HasPrefix(m, embeddedParserText) {
		return nil
	}
	return m
}

// runEmbeddedCase is the outcome of case cc, in the shape of its `expect`.
func runEmbeddedCase(
	t *testing.T, cc map[string]interface{}, kind string,
	resolver *som.SpecSchemaResolver, corpusDir, docSpecsSchema string,
) interface{} {
	switch kind {
	case "parse":
		text, _ := cc["text"].(string)
		p := som.ParseEmbeddedYaml(text)
		out := map[string]interface{}{"ok": p.OK(), "commentLine": embeddedLine(p.CommentLine)}
		if p.OK() {
			out["value"] = p.Value
			if cc["lines"] == true {
				lines := map[string]interface{}{}
				for k, v := range p.Lines {
					lines[k] = v
				}
				out["lines"] = lines
			}
		} else {
			errs := []interface{}{}
			for _, e := range p.Errors {
				errs = append(errs, embeddedLine(e.Line))
			}
			out["errors"] = errs
		}
		return out
	case "check":
		text, _ := cc["text"].(string)
		sectionID, _ := cc["sectionId"].(string)
		firstLine := 1
		if n, ok := cc["firstLine"].(float64); ok {
			firstLine = int(n)
		}
		findings := []interface{}{}
		for _, f := range som.CheckEmbeddedYaml(text, embeddedContent(cc["content"]), resolver,
			sectionID, firstLine) {
			findings = append(findings, map[string]interface{}{
				"code": f.Code, "line": embeddedLine(f.Line), "message": embeddedMessage(f.Message),
			})
		}
		return map[string]interface{}{"findings": findings}
	case "docspecs":
		schema, err := som.DocSpecsSchemaFromYamlText(docSpecsSchema)
		if err != nil {
			t.Fatalf("embedded docspecs schema: %v", err)
		}
		markdown, _ := cc["markdown"].(string)
		violations := []interface{}{}
		for _, v := range som.NewDocSpecsValidatorWithSchemas(schema, resolver).ValidateMarkdown(markdown) {
			if !strings.HasPrefix(v.Rule, "embedded") {
				continue
			}
			var sectionID interface{}
			if v.SectionID != "" {
				sectionID = v.SectionID
			}
			violations = append(violations, map[string]interface{}{
				"rule": v.Rule, "sectionId": sectionID, "line": v.Line,
				"message": embeddedMessage(v.Message), "warning": v.IsWarning(),
			})
		}
		return map[string]interface{}{"violations": violations}
	case "docspecsSchema":
		text, _ := cc["schema"].(string)
		if _, err := som.DocSpecsSchemaFromYamlText(text); err != nil {
			return map[string]interface{}{"error": err.Error()}
		}
		return map[string]interface{}{"error": nil}
	case "resolve":
		schema, _ := cc["schema"].(string)
		found := resolver.Resolve(schema)
		if found == nil {
			return map[string]interface{}{"found": false}
		}
		out := map[string]interface{}{"found": true, "source": found.Source}
		relative := func(file string) string {
			rel, err := filepath.Rel(corpusDir, file)
			if err != nil {
				return file
			}
			return filepath.ToSlash(rel)
		}
		if strings.HasPrefix(found.URI, "file:") {
			out["file"] = relative(found.File)
		} else {
			out["uri"] = found.URI
		}
		if found.Source == "override" {
			out["file"] = relative(found.File)
		}
		return out
	}
	t.Fatalf("unknown embedded case kind %s", kind)
	return nil
}

// embeddedPlain is v in encoding/json's model (objects map[string]interface{},
// numbers float64), so an outcome compares with an `expect` key order aside.
func embeddedPlain(v interface{}) interface{} {
	switch t := v.(type) {
	case *som.YamlMap:
		out := map[string]interface{}{}
		for _, k := range t.Keys() {
			out[k] = embeddedPlain(t.GetOr(k))
		}
		return out
	case map[string]interface{}:
		out := map[string]interface{}{}
		for k, e := range t {
			out[k] = embeddedPlain(e)
		}
		return out
	case []interface{}:
		out := make([]interface{}, len(t))
		for i, e := range t {
			out[i] = embeddedPlain(e)
		}
		return out
	case int:
		return float64(t)
	case int64:
		return float64(t)
	case json.Number:
		f, _ := t.Float64()
		return f
	}
	return v
}

// embeddedDocSpecsRules are the rules the `docspecs` cases of
// embedded_cases.json expect: the DocSpecs tier's coverage of the embedded
// rules.
func embeddedDocSpecsRules(t *testing.T) []string {
	var file embeddedCaseFile
	readJSON(t, "embedded_cases.json", &file)
	var rules []string
	for _, cc := range file.Cases {
		if cc["kind"] != "docspecs" {
			continue
		}
		expect, _ := cc["expect"].(map[string]interface{})
		list, _ := expect["violations"].([]interface{})
		for _, v := range list {
			if m, ok := v.(map[string]interface{}); ok {
				if r, ok := m["rule"].(string); ok {
					rules = append(rules, r)
				}
			}
		}
	}
	return rules
}
