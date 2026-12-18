package somruntime

// spec_markdown_table.go — the table row every Markdown writer of the runtime
// emits (SOM §11.4), a port of the Dart runtime's `spec_markdown_table.dart`.

import "strings"

// SpecMarkdownTableRow returns one table row of cells in the compact style the
// workspace's Markdown lint asks for (markdownlint MD060 `compact`): one space
// either side of a cell, `| |` for an empty one.
//
//	SpecMarkdownTableRow([]string{"Id", "", "Note"}) // "| Id | | Note |"
func SpecMarkdownTableRow(cells []string) string {
	var b strings.Builder
	b.WriteString("|")
	for _, c := range cells {
		if c == "" {
			b.WriteString(" |")
		} else {
			b.WriteString(" " + c + " |")
		}
	}
	return b.String()
}
