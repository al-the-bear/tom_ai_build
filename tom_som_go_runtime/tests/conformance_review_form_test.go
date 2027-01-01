package tests

import (
	"reflect"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// review_form_cases.json — review annotations in the YAML form behave exactly
// as in the Markdown rendition (SOM §11.9, §12): each case runs its ops once
// on the document read from the YAML form of its state and once on the
// document read from its Markdown rendition; a team-round case merges copies
// built in either form.

// reviewFormCase is one case of review_form_cases.json.
type reviewFormCase struct {
	Name  string           `json:"name"`
	State som.DocumentJson `json:"state"`
	Ops   []map[string]any `json:"ops"`
	Team  []struct {
		MemberID    string `json:"memberId"`
		DisplayName string `json:"displayName"`
		Role        string `json:"role"`
	} `json:"team"`
	Copies []struct {
		MemberID    string           `json:"memberId"`
		DisplayName string           `json:"displayName"`
		Role        string           `json:"role"`
		Ops         []map[string]any `json:"ops"`
	} `json:"copies"`
	Expect any `json:"expect"`
}

// runReviewFormCase is a port of the Dart harness's `_runReviewFormCase`; it
// answers the expect form.
func runReviewFormCase(t *testing.T, model *som.SpecModel, tree *som.SomMetaTree, cc reviewFormCase) any {
	root := model.Roots[0]
	stateDoc := func() *som.SpecDocument {
		var state som.DocumentJson
		mustUnmarshal(t, []byte(canonJSON(t, cc.State)), &state)
		return docFromState(&state)
	}
	yamlOf := func(d *som.SpecDocument) string {
		y, err := som.EncodeYaml(d, tree, modelVersion)
		if err != nil {
			t.Fatalf("reviewForm[%s]: yaml encode: %v", cc.Name, err)
		}
		return y
	}
	renditionOf := func(d *som.SpecDocument) string {
		md, err := som.NewSpecDocumentMarkdown(model, d).ExportRoot(root)
		if err != nil {
			t.Fatalf("reviewForm[%s]: markdown export: %v", cc.Name, err)
		}
		return md
	}
	fromYaml := func(d *som.SpecDocument) *som.SpecDocument {
		back, err := som.DecodeYaml(yamlOf(d), tree)
		if err != nil {
			t.Fatalf("reviewForm[%s]: yaml decode: %v", cc.Name, err)
		}
		return back.Document
	}
	fromRendition := func(d *som.SpecDocument) *som.SpecDocument {
		back, err := som.SpecDocumentFromMarkdown(renditionOf(d), model)
		if err != nil {
			t.Fatalf("reviewForm[%s]: markdown import: %v", cc.Name, err)
		}
		if len(back.Rejections()) > 0 {
			t.Fatalf("reviewForm[%s]: the fixture does not read back from its rendition", cc.Name)
		}
		return back.Document
	}
	apply := func(d *som.SpecDocument, ops []map[string]any) []any {
		// The edits a reviewer types into a copy, beside the annotation ops.
		var annotation []map[string]any
		out := []any{}
		flush := func() {
			if len(annotation) == 0 {
				return
			}
			out = append(out, applyAnnotationOps(t, model, tree, d, annotation, corpusNow, "", false, cc.Name)...)
			annotation = nil
		}
		for _, op := range ops {
			switch opString(op, "op") {
			case "setContent":
				flush()
				if err := d.SetContent(opString(op, "path"), opString(op, "text")); err != nil {
					t.Fatalf("reviewForm[%s]: setContent: %v", cc.Name, err)
				}
				out = append(out, nil)
			case "setFormField":
				flush()
				d.SetFormField(opString(op, "path"), opString(op, "field"), opString(op, "text"))
				out = append(out, nil)
			default:
				annotation = append(annotation, op)
			}
		}
		flush()
		return out
	}

	if cc.Copies == nil {
		y := fromYaml(stateDoc())
		m := fromRendition(stateDoc())
		ry := apply(y, cc.Ops)
		rm := apply(m, cc.Ops)
		rendition := renditionOf(fromYaml(y))
		return toGenericJSON(t, map[string]any{
			"results":   ry,
			"yaml":      yamlOf(y),
			"rendition": rendition,
			"sameAsMarkdown": canonJSON(t, toGenericJSON(t, ry)) == canonJSON(t, toGenericJSON(t, rm)) &&
				rendition == renditionOf(m),
		})
	}

	options := som.SpecReviewMergeOptions{Date: "2026-11-07", Author: "alice"}
	for _, x := range cc.Team {
		options.Team = append(options.Team, som.SpecReviewMember{
			MemberID: x.MemberID, DisplayName: x.DisplayName, Role: x.Role,
		})
	}
	type merged struct {
		rendition, yaml string
		report          any
	}
	merge := func(read func(*som.SpecDocument) *som.SpecDocument) merged {
		base := read(stateDoc())
		var copies []som.SpecReviewedCopy[*som.SpecDocument]
		for _, x := range cc.Copies {
			d := read(stateDoc())
			apply(d, x.Ops)
			copies = append(copies, som.SpecReviewedCopy[*som.SpecDocument]{
				SpecReviewMember: som.SpecReviewMember{
					MemberID: x.MemberID, DisplayName: x.DisplayName, Role: x.Role,
				},
				// A returned copy arrives as a file in its own form.
				Document: read(d),
			})
		}
		r, err := som.MergeReviews(model, base, copies, options)
		if err != nil {
			t.Fatalf("reviewForm[%s]: merge: %v", cc.Name, err)
		}
		return merged{renditionOf(r.Merged), yamlOf(r.Merged), toGenericJSON(t, r.Report.ToJSON())}
	}
	y := merge(fromYaml)
	m := merge(fromRendition)
	return toGenericJSON(t, map[string]any{
		"yaml":           y.yaml,
		"rendition":      y.rendition,
		"report":         y.report,
		"sameAsMarkdown": y.rendition == m.rendition && canonJSON(t, y.report) == canonJSON(t, m.report),
	})
}

// testReviewForm replays review_form_cases.json.
func testReviewForm(c *checker, t *testing.T, model *som.SpecModel, tree *som.SomMetaTree) {
	var table struct {
		Cases []reviewFormCase `json:"cases"`
	}
	readJSON(t, "review_form_cases.json", &table)
	c.check("reviewForm.cases", len(table.Cases) > 0, "no cases in review_form_cases.json")
	for _, cc := range table.Cases {
		name := "reviewForm[" + cc.Name + "]"
		got := runReviewFormCase(t, model, tree, cc)
		same, _ := got.(map[string]any)["sameAsMarkdown"].(bool)
		c.check(name+" sameAsMarkdown", same, "the YAML and Markdown forms differ")
		want := toGenericJSON(t, cc.Expect)
		c.check(name, reflect.DeepEqual(got, want), "got "+canonJSON(t, got)+" want "+canonJSON(t, want))
	}
}
