package tests

// value_markdown_cases.json — the canonical form of value Markdown (SOM
// §11.3, *Markdown inside a value*): `cases` pin SpecNormalizeValueMarkdown
// (the expected text, the fixed point, `unchanged`); `urlCases` pin a `url`
// field's stored form (SpecNormalizeURLValue) and the form a rendition writes
// (SpecURLAutolink, SOM §11.3, §11.4); `renditionCases` render
// a document, read the rendition back (its Markdown values staged in their
// canonical form) and read it again after edits that change only the form of
// a value. Mirrors the Dart harness's `_runValueMarkdownRenditionCase`.

import (
	"encoding/json"
	"reflect"
	"strconv"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

type valueMarkdownCaseTable struct {
	Cases []struct {
		Name      string `json:"name"`
		Input     string `json:"input"`
		Expect    string `json:"expect"`
		Unchanged bool   `json:"unchanged"`
	} `json:"cases"`
	URLCases []struct {
		Value    string `json:"value"`
		Stored   string `json:"stored"`
		Rendered string `json:"rendered"`
	} `json:"urlCases"`
	RenditionCases []struct {
		Name   string           `json:"name"`
		State  som.DocumentJson `json:"state"`
		Edits  [][2]string      `json:"edits"`
		Expect json.RawMessage  `json:"expect"`
	} `json:"renditionCases"`
}

func testValueMarkdown(c *checker, t *testing.T, model *som.SpecModel) {
	var table valueMarkdownCaseTable
	readJSON(t, "value_markdown_cases.json", &table)
	c.check("valueMarkdown.cases", len(table.Cases) > 0, "no cases in value_markdown_cases.json")
	c.check("valueMarkdown.renditionCases", len(table.RenditionCases) > 0,
		"no renditionCases in value_markdown_cases.json")
	for _, vc := range table.Cases {
		label := "valueMarkdown[" + vc.Name + "]"
		got := som.SpecNormalizeValueMarkdown(vc.Input)
		c.check(label, got == vc.Expect, "got "+strconv.Quote(got)+" want "+strconv.Quote(vc.Expect))
		again := som.SpecNormalizeValueMarkdown(vc.Expect)
		c.check(label+".fixedPoint", again == vc.Expect, "got "+strconv.Quote(again))
		c.check(label+".unchanged", (vc.Expect == vc.Input) == vc.Unchanged,
			"unchanged "+strconv.FormatBool(vc.Unchanged))
	}
	c.check("valueMarkdown.urlCases", len(table.URLCases) > 0, "no urlCases in value_markdown_cases.json")
	for _, uc := range table.URLCases {
		label := "urlValue[" + strconv.Quote(uc.Value) + "]"
		stored := som.SpecNormalizeURLValue(uc.Value)
		c.check(label+".stored", stored == uc.Stored, "got "+strconv.Quote(stored)+" want "+strconv.Quote(uc.Stored))
		rendered := som.SpecURLAutolink(uc.Stored)
		c.check(label+".rendered", rendered == uc.Rendered,
			"got "+strconv.Quote(rendered)+" want "+strconv.Quote(uc.Rendered))
		back := som.SpecNormalizeURLValue(uc.Rendered)
		c.check(label+".readsBack", back == uc.Stored, "got "+strconv.Quote(back))
		again := som.SpecNormalizeURLValue(uc.Stored)
		c.check(label+".fixedPoint", again == uc.Stored, "got "+strconv.Quote(again))
	}
	for _, rc := range table.RenditionCases {
		label := "valueMarkdown.rendition[" + rc.Name + "]"
		state := rc.State
		doc := docFromState(&state)
		codec := som.NewSpecDocumentMarkdown(model, doc)
		rendition, err := codec.ExportRoot(model.Roots[0])
		if err != nil {
			c.check(label+".export", false, err.Error())
			continue
		}
		staged := func(text string) map[string]any {
			r := codec.Parse(text)
			content := map[string]any{}
			for k, v := range r.Content {
				content[k] = v
			}
			forms := map[string]any{}
			for k, fields := range r.Forms {
				f := map[string]any{}
				for name, v := range fields {
					f[name] = v
				}
				forms[k] = f
			}
			return map[string]any{
				"content":    content,
				"forms":      forms,
				"rejections": len(r.Rejections),
			}
		}
		read := staged(rendition)
		edited := rendition
		for _, e := range rc.Edits {
			edited = strings.Replace(edited, e[0], e[1], 1)
		}
		readJSONText, _ := json.Marshal(read)
		editedJSONText, _ := json.Marshal(staged(edited))
		again, err := codec.ExportRoot(model.Roots[0])
		if err != nil {
			c.check(label+".export", false, err.Error())
			continue
		}
		got := toGenericJSON(t, map[string]any{
			"rendition":           again,
			"staged":              read,
			"editedStagesTheSame": string(readJSONText) == string(editedJSONText),
		})
		var want any
		if err := json.Unmarshal(rc.Expect, &want); err != nil {
			t.Fatalf("%s: decode expect: %v", label, err)
		}
		c.check(label, reflect.DeepEqual(got, want),
			"got "+canonJSON(t, got)+" want "+canonJSON(t, want))
	}
}
