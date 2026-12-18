package tests

// The table row every Markdown writer emits, the rendition's last line and its
// lint scope — a port of the Dart runtime's spec_markdown_table_test.dart and
// its spec_document_markdown_test.dart "a rendition ends in one newline" and
// "a rendition declares its lint scope after the header, and parse skips it".

import (
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

func TestSpecMarkdownTableRow(t *testing.T) {
	cases := []struct {
		cells []string
		want  string
	}{
		{[]string{"a", "b"}, "| a | b |"},
		{[]string{"Id", "", "Note"}, "| Id | | Note |"},
		{[]string{"", ""}, "| | |"},
		{[]string{"---", "---"}, "| --- | --- |"},
	}
	for _, c := range cases {
		if got := som.SpecMarkdownTableRow(c.cells); got != c.want {
			t.Errorf("SpecMarkdownTableRow(%q) = %q, want %q", c.cells, got, c.want)
		}
	}
}

func TestMarkdownRenditionEndsInOneNewline(t *testing.T) {
	md := mdExport(t, populatedDemoDoc())
	if !strings.HasSuffix(md, "\n") || strings.HasSuffix(md, "\n\n") {
		t.Errorf("the rendition does not end in exactly one newline: %q", md[max(0, len(md)-40):])
	}
}

func TestMarkdownRenditionDeclaresItsLintScope(t *testing.T) {
	md := mdExport(t, populatedDemoDoc())
	if got := strings.Split(md, "\n")[1]; got != som.SpecMarkdownLintScopeComment {
		t.Errorf("line 2 of the rendition is %q, want the lint scope", got)
	}
	if report := mdParse(t, md); len(report.Rejections) != 0 {
		t.Errorf("parse rejects the rendition: %s", mdRejStr(report))
	}
}
