package tests

// Where the canonical form of value Markdown applies (SOM §11.3, *Markdown
// inside a value*): reading a rendition, writing a value through the editor
// and the review tools — a reformatting is never an edit or a change mark.
// A port of the parts of the Dart runtime's spec_value_markdown_apply_test.dart
// this runtime has (it has no release change writer, version compare or
// round end). The rendition tier itself is value_markdown_cases.json
// (`renditionCases`).

import (
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

const vmdAt = "2027-03-01T10:00+01:00"

func TestValueMarkdownReadingARendition(t *testing.T) {
	model := loadModel(t)

	// Stages Markdown values canonically, a code field as written.
	doc := som.NewSpecDocument()
	doc.SetContent("DEMO/SUM", "_x_ at https://a.b")
	doc.SetFormField("DEMO/DET", "contact", "__desk__")
	doc.SetFormField("DEMO/DET", "pattern", "^a_b_$")
	codec := som.NewSpecDocumentMarkdown(model, doc)
	md, err := codec.ExportRoot(model.Roots[0])
	if err != nil {
		t.Fatal(err)
	}
	r := codec.Parse(md)
	if got := r.Content["DEMO/SUM"]; got != "*x* at <https://a.b>" {
		t.Errorf("content staged as %q", got)
	}
	if got := r.Forms["DEMO/DET"]["contact"]; got != "**desk**" {
		t.Errorf("contact staged as %q", got)
	}
	if got := r.Forms["DEMO/DET"]["pattern"]; got != "^a_b_$" {
		t.Errorf("code field staged as %q", got)
	}

	// A stored [ID] is written as a link to its heading and read back.
	doc = som.NewSpecDocument()
	doc.SetContent("DEMO/SUM", "See [DET] and [NOPE].")
	doc.SetFormField("DEMO/DET", "owner", "Bob")
	codec = som.NewSpecDocumentMarkdown(model, doc)
	md, err = codec.ExportRoot(model.Roots[0])
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(md, "See [DET](#DET) and [NOPE].") {
		t.Errorf("no link in %q", md)
	}
	if got := codec.Parse(md).Content["DEMO/SUM"]; got != "See [DET] and [NOPE]." {
		t.Errorf("read back as %q", got)
	}
}

// A form preamble is Markdown too; SpecCanonicalValues agrees with what
// reading the rendition stages.
func TestValueMarkdownAFormPreambleIsMarkdown(t *testing.T) {
	model := loadModel(t)
	doc := som.NewSpecDocument()
	doc.SetContent("DEMO/DET", "Captured _today_.")
	doc.SetFormField("DEMO/DET", "owner", "Bob")
	reflection := som.NewSpecReflection(model)
	if !som.SpecValueIsMarkdown(reflection, "DEMO/DET", "") {
		t.Error("a form preamble is no Markdown")
	}
	if som.SpecValueIsMarkdown(reflection, "DEMO/CNT", "") {
		t.Error("DEMO/CNT is Markdown")
	}
	codec := som.NewSpecDocumentMarkdown(model, doc)
	md, err := codec.ExportRoot(model.Roots[0])
	if err != nil {
		t.Fatal(err)
	}
	if got := codec.Parse(md).Content["DEMO/DET"]; got != "Captured *today*." {
		t.Errorf("preamble staged as %q", got)
	}
	canonical := som.SpecCanonicalValues(model, doc)
	if got := canonical.ContentOr("DEMO/DET"); got != "Captured *today*." {
		t.Errorf("canonical preamble %q", got)
	}
	if got := canonical.FormFieldOr("DEMO/DET", "owner"); got != "Bob" {
		t.Errorf("canonical owner %q", got)
	}
	if got := doc.ContentOr("DEMO/DET"); got != "Captured _today_." {
		t.Errorf("the document itself changed: %q", got)
	}
}

func TestValueMarkdownTheEditorStoresCanonically(t *testing.T) {
	model := loadModel(t)
	doc := som.NewSpecDocument()
	editor := som.NewSpecEditorForModel(doc, model)
	for _, err := range []error{
		editor.SetValue("DEMO/SUM", "_x_\n\n\ny"),
		editor.SetFormValue("DEMO/DET", "contact", "<owner> desk"),
		editor.SetFormValue("DEMO/DET", "pattern", "^a_b_$"),
	} {
		if err != nil {
			t.Fatal(err)
		}
	}
	if got := doc.ContentOr("DEMO/SUM"); got != "*x*\n\ny" {
		t.Errorf("content stored as %q", got)
	}
	if got := doc.FormFieldOr("DEMO/DET", "contact"); got != "{owner} desk" {
		t.Errorf("contact stored as %q", got)
	}
	if got := doc.FormFieldOr("DEMO/DET", "pattern"); got != "^a_b_$" {
		t.Errorf("code field stored as %q", got)
	}
}

func TestValueMarkdownSetMarkedWithTheModel(t *testing.T) {
	model := loadModel(t)
	doc := som.NewSpecDocument()
	doc.SetContent("DEMO/SUM", "Tokens _expire_.")
	api := som.NewSpecReviewAnnotations(doc, "")
	api.Model = model
	r, err := api.SetMarked("DEMO/SUM", "", "Tokens *expire*.", "bob", vmdAt)
	if err != nil {
		t.Fatal(err)
	}
	if r.Text != "Tokens *expire*." || doc.ContentOr("DEMO/SUM") != "Tokens *expire*." {
		t.Errorf("a reformatting was marked: %q", r.Text)
	}
	edit, err := api.SetMarked("DEMO/SUM", "", "Tokens _expire_ soon.", "bob", vmdAt)
	if err != nil {
		t.Fatal(err)
	}
	// The edit is marked against the value's canonical form: the change
	// holds the added word and never the emphasis written with `_`.
	if want := "Tokens {~~ *expire*. ~> *expire* soon. ~~}{@bob " + vmdAt + "}"; edit.Text != want {
		t.Errorf("edit marked as %q, want %q", edit.Text, want)
	}
}

func TestValueMarkdownSetMarkedWithoutTheModel(t *testing.T) {
	doc := som.NewSpecDocument()
	doc.SetContent("DEMO/SUM", "Tokens _expire_.")
	r, err := som.NewSpecReviewAnnotations(doc, "").SetMarked("DEMO/SUM", "", "Tokens *expire*.", "bob", vmdAt)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(r.Text, "{~~") {
		t.Errorf("the text as written was not marked: %q", r.Text)
	}
}

func TestValueMarkdownMarkAgainstWithTheModel(t *testing.T) {
	model := loadModel(t)
	doc := som.NewSpecDocument()
	doc.SetContent("DEMO/SUM", "Tokens *expire*.")
	api := som.NewSpecReviewAnnotations(doc, "")
	api.Model = model
	r, err := api.MarkAgainst("DEMO/SUM", "", "Tokens _expire_.", "bob", vmdAt)
	if err != nil {
		t.Fatal(err)
	}
	if r.Text != "Tokens *expire*." {
		t.Errorf("a reformatting was marked: %q", r.Text)
	}
}
