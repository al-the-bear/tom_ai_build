package somruntime

// spec_defect_tools.go — the document side of the defect tools
// (`tom_specs_release_cycles.md` §RCY-DEF-CLA, §RCY-DEF-RED): every
// criterion and example of a document set, with its section id, the item it
// belongs to and its `origin` — a criterion or example with an origin is a
// **clarification**.
//
// The places counted are the examples-and-criteria facet (`FACRIT`,
// `FAEXM`) and the places that count as it: a requirement's acceptance
// criteria (`ACE`) and test cases (`RQTSC`), a business rule's examples
// (`RULEXM`), an interface's test scenarios (`INTESC`). Joining them with the
// tests (`tomspecs :spec-derivation-check`, `:spec-suite-check`) is the
// caller's.

import (
	"sort"
	"strings"
)

// CriterionLists are the lists whose items are criteria or examples, by list
// section id, with the kind each item is.
var CriterionLists = map[string]string{
	"FACRIT-CRIT-LST": "criterion",
	"FAEXM-EXAM-LST":  "example",
	"ACE-CRIT-LST":    "criterion",
	"RQTSC-TEST-LST":  "testCase",
	"RULEXM-EXAM-LST": "example",
	"INTESC-TEST-LST": "scenario",
}

// SpecCriterion is one criterion or example.
type SpecCriterion struct {
	// Document is the document's name, Path and SectionID the entry's.
	Document, Path, SectionID string
	// Kind is what it is: `criterion`, `example`, `testCase` or `scenario`.
	Kind string
	// Item and ItemID are the item it belongs to (the root's segment for an
	// entry directly under the root).
	Item, ItemID string
	// Origin is its origin (`<version>:CHI-ITEM-<n>`); nil when it has none.
	Origin *string
}

// IsClarification is whether it is a clarification: it carries an origin.
func (c SpecCriterion) IsClarification() bool { return c.Origin != nil }

// ToJSON is the canonical JSON form.
func (c SpecCriterion) ToJSON() *YamlMap {
	return isetObj("document", c.Document, "path", c.Path, "sectionId", c.SectionID, "kind", c.Kind,
		"item", c.Item, "itemId", c.ItemID, "origin", isetOptStr(c.Origin))
}

// SpecCriteria is every criterion and example of the documents (by name), by
// document name then document order: each item of a list CriterionLists
// names, with the nearest list item above it as its item and the `origin`
// its form holds.
func SpecCriteria(documents map[string]*SpecDocument) []SpecCriterion {
	out := []SpecCriterion{}
	names := make([]string, 0, len(documents))
	for n := range documents {
		names = append(names, n)
	}
	sort.Slice(names, func(i, j int) bool { return lessUTF16(names[i], names[j]) })
	for _, name := range names {
		doc := documents[name]
		lists := []string{}
		for _, l := range doc.ListPaths() {
			if _, ok := CriterionLists[l[strings.LastIndex(l, "/")+1:]]; ok {
				lists = append(lists, l)
			}
		}
		mblSortByDocumentOrder(lists)
		for _, list := range lists {
			kind := CriterionLists[list[strings.LastIndex(list, "/")+1:]]
			segments := strings.Split(list, "/")
			item := segments[0]
			for i := len(segments) - 2; i > 0; i-- {
				if mblNumberedEnd.MatchString(segments[i]) {
					item = strings.Join(segments[:i+1], "/")
					break
				}
			}
			itemID := item
			if strings.Contains(item, "/") {
				itemID = SpecItemIDOf(doc, item)
			}
			for _, entry := range doc.ListItems(list) {
				o, _ := doc.FormField(entry+"/content", "origin")
				c := SpecCriterion{Document: name, Path: entry, SectionID: SpecItemIDOf(doc, entry), Kind: kind,
					Item: item, ItemID: itemID}
				if origin := strings.TrimSpace(o); origin != "" {
					c.Origin = &origin
				}
				out = append(out, c)
			}
		}
	}
	return out
}
