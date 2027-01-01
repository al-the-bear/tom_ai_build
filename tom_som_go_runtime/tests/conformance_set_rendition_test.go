package tests

// A document set rendered together in the conformance suite
// (`set_rendition_cases.json`, SOM §11.11): every member rendered by
// RenderSpecDocumentSet, the renditions by file, against the expectation and
// the case's intent. A port of the Dart test's `setRenditionCase` /
// `_setRenditionIntentHolds`.

import (
	"errors"
	"regexp"
	"sort"
	"strings"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// setRenditionCase is one set rendition case: every member
// `[file, rootSectionId, state]` rendered by RenderSpecDocumentSet.
func setRenditionCase(t *testing.T, models *setModels, fixture *som.SpecModel, cc setCase) (map[string]string, error) {
	model := models.modelOf(fixture, cc)
	raw, _ := cc["members"].([]any)
	var members []som.SpecSetRenditionMember
	for _, e := range raw {
		m, _ := e.([]any)
		if len(m) != 3 {
			return nil, errors.New("a member is no [file, root, state] triple")
		}
		file, _ := m[0].(string)
		rootID, _ := m[1].(string)
		var root *som.SpecRoot
		for _, r := range model.Roots {
			id := r.SectionID
			if id == "" {
				id = r.Type
			}
			if id == rootID {
				root = r
				break
			}
		}
		if root == nil {
			return nil, errors.New("no root " + rootID)
		}
		members = append(members, som.SpecSetRenditionMember{
			File: file, Document: stateDocument(t, m[2]), Root: root,
		})
	}
	return som.RenderSpecDocumentSet(model, members, som.DefaultSpecSetRenditionOptions())
}

var setRenditionForeignLinkRE = regexp.MustCompile(`\]\(([^)#\s]+)#([^)\s]+)\)`)

// setRenditionIntentHolds reports whether the set-rendition intent token
// holds in cc (the Dart test's `_setRenditionIntentHolds`).
func setRenditionIntentHolds(token string, cc setCase) (holds, known bool) {
	expect, _ := cc["expect"].(map[string]any)
	rawR, _ := expect["renditions"].(map[string]any)
	r := map[string]string{}
	for k, v := range rawR {
		r[k], _ = v.(string)
	}
	files := make([]string, 0, len(r))
	for f := range r {
		files = append(files, f)
	}
	sort.Strings(files)
	anchors := map[string]map[string]bool{}
	type link struct{ from, file, anchor string }
	var links []link
	for _, f := range files {
		anchors[f] = som.SpecRenditionAnchors(r[f])
		for _, m := range setRenditionForeignLinkRE.FindAllStringSubmatch(r[f], -1) {
			links = append(links, link{f, m[1], m[2]})
		}
	}
	switch token {
	case "namedFiles":
		if len(links) == 0 {
			return false, true
		}
		for _, l := range links {
			if _, ok := r[l.file]; !ok {
				return false, true
			}
		}
		return true, true
	case "noDeadLinks":
		for _, l := range links {
			if !anchors[l.file][l.anchor] {
				return false, true
			}
		}
		return true, true
	case "crossLinks":
		for _, l := range links {
			if l.from != l.file {
				return true, true
			}
		}
		return false, true
	case "plainWhereMissing":
		blu := r["acme.blu.tomspecs.md"]
		return strings.Contains(blu, "DET REQ-PURGE") && !strings.Contains(blu, "[DET REQ-PURGE]"), true
	case "heldOnlyHere":
		blu := r["acme.blu.tomspecs.md"]
		return strings.Contains(blu, "[Held only here, not in DET") && !strings.Contains(blu, "DET REQ-PURGE"), true
	case "noForeignLinks":
		return len(links) == 0, true
	}
	return false, false
}

// testSetRendition replays set_rendition_cases.json: each case's renditions
// against the expectation, and its intent.
func testSetRendition(c *checker, t *testing.T, models *setModels) {
	table := readSetTable(t, "set_rendition_cases.json")
	modelName, _ := table["model"].(string)
	fixture := modelFromCorpus(t, modelName)
	for _, cc := range setCases(table, "cases") {
		name := "links.setRendition[" + cc.name() + "]"
		var got map[string]string
		_, err := runGuarded(func() any {
			var e error
			got, e = setRenditionCase(t, models, fixture, cc)
			if e != nil {
				panic(e)
			}
			return nil
		})
		if err != nil {
			c.check(name, false, "threw "+err.Error())
		} else {
			expect, _ := cc["expect"].(map[string]any)
			want, _ := expect["renditions"].(map[string]any)
			var gotFiles, wantFiles []string
			for f := range got {
				gotFiles = append(gotFiles, f)
			}
			for f := range want {
				wantFiles = append(wantFiles, f)
			}
			sort.Strings(gotFiles)
			sort.Strings(wantFiles)
			c.check(name+".files", strings.Join(gotFiles, ",") == strings.Join(wantFiles, ","),
				strings.Join(gotFiles, ",")+" vs "+strings.Join(wantFiles, ","))
			for _, f := range wantFiles {
				w, _ := want[f].(string)
				g, ok := got[f]
				c.check(name+"."+f, ok && g == w, "the rendition differs")
			}
		}
		for _, token := range cc.intent() {
			holds, known := setRenditionIntentHolds(token, cc)
			c.check("links.setRendition.intent["+cc.name()+": "+token+"]", holds && known, intentDetail(known))
		}
	}
}
