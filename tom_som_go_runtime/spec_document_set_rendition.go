package somruntime

// spec_document_set_rendition.go — renditions of a document set (SOM §11.11):
// every document rendered with the file names of the others and, where a link
// would point into another document, only when that document holds the
// target. A port of
// `tom_som_dart_runtime/lib/src/spec_document_set_rendition.dart`.

import "regexp"

// SpecSetRenditionMember is one document of a set to render: the file name of
// its rendition (no path: the documents of a set lie in one folder, e.g.
// `tom_uam.rsp.tomspecs.md`), the document, and the root it populates.
type SpecSetRenditionMember struct {
	File     string
	Document *SpecDocument
	Root     *SpecRoot
}

var specRenditionAnchorRE = regexp.MustCompile(`<a id="([^"]+)"></a>`)

// SpecRenditionAnchors returns every `<a id="…"></a>` anchor of a rendition.
func SpecRenditionAnchors(markdown string) map[string]bool {
	out := map[string]bool{}
	for _, m := range specRenditionAnchorRE.FindAllStringSubmatch(markdown, -1) {
		out[m[1]] = true
	}
	return out
}

// SpecSetRenditionOptions are the options of RenderSpecDocumentSet. Render
// (file names, nil: every member) limits the second pass, and the answer, to
// those documents; the others are rendered once, for their anchors. The other
// fields are the renderer's (SpecDocumentMarkdown).
type SpecSetRenditionOptions struct {
	Render         map[string]bool
	LinkedMarkers  bool
	GeneratedParts bool
	HeadingDivs    bool
}

// DefaultSpecSetRenditionOptions are the renderer's defaults: linked markers
// and generated parts written, no heading divs, every member rendered.
func DefaultSpecSetRenditionOptions() SpecSetRenditionOptions {
	return SpecSetRenditionOptions{LinkedMarkers: true, GeneratedParts: true}
}

// RenderSpecDocumentSet returns the renditions of members, keyed by their
// file names.
//
// Each document is rendered with the others' file names
// (SpecDocumentMarkdown.DocumentFiles) and with every document's anchors
// (SpecDocumentMarkdown.LinkTargets), so a link into another document is
// written only when the set holds that document and its rendition has the
// anchor: a document alone links to nothing outside itself. Two passes: the
// first collects the anchors each rendition writes, the second writes the
// links against them.
func RenderSpecDocumentSet(model *SpecModel, members []SpecSetRenditionMember, options SpecSetRenditionOptions) (map[string]string, error) {
	key := func(r *SpecRoot) string {
		if r.SectionID != "" {
			return r.SectionID
		}
		return r.Type
	}
	files := map[string]string{}
	for _, m := range members {
		files[key(m.Root)] = m.File
	}
	codec := func(doc *SpecDocument) *SpecDocumentMarkdown {
		c := NewSpecDocumentMarkdown(model, doc)
		c.DocumentFiles = files
		c.LinkedMarkers = options.LinkedMarkers
		c.GeneratedParts = options.GeneratedParts
		c.HeadingDivs = options.HeadingDivs
		return c
	}
	targets := map[string]map[string]bool{}
	for _, m := range members {
		first, err := codec(m.Document).ExportRoot(m.Root)
		if err != nil {
			return nil, err
		}
		targets[key(m.Root)] = SpecRenditionAnchors(first)
	}
	out := map[string]string{}
	for _, m := range members {
		if options.Render != nil && !options.Render[m.File] {
			continue
		}
		c := codec(m.Document)
		c.LinkTargets = targets
		md, err := c.ExportRoot(m.Root)
		if err != nil {
			return nil, err
		}
		out[m.File] = md
	}
	return out, nil
}
